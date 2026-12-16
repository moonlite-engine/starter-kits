// MoonLite Luau web runner for the Roguelike starter-kit "EMBERDEEP".
// Boots the embedded starter-kits scripts/ directory at /web_project and lets the Luau
// game own every frame. The HTML shell talks to the game through the exported C hooks below.

#include "moonlite/platform/platform_host.hpp"
#include "moonlite/runtime/engine.hpp"

#include <cstdio>
#include <memory>

#if defined(__EMSCRIPTEN__)
#include <emscripten/emscripten.h>
#endif

namespace {

using namespace moonlite;

#if defined(__EMSCRIPTEN__)
struct WebApp {
    platform::WebPlatformHost host{platform::ViewportConfig{1280, 720, 1.0f, "EMBERDEEP"}};
    std::unique_ptr<MoonLiteEngine> engine;
    double last_ms{0.0};
    bool surface_configured{false};
    bool ready_notified{false};
};

WebApp* g_app = nullptr;

void web_frame(void* arg) {
    auto* app = static_cast<WebApp*>(arg);
    if (!app || !app->engine) return;
    const double now_ms = emscripten_get_now();
    float dt = (app->last_ms > 0.0) ? static_cast<float>((now_ms - app->last_ms) * 0.001) : (1.0f / 60.0f);
    app->last_ms = now_ms;
    if (dt > 0.05f) dt = 0.05f;
    app->host.poll_events();
    if (!app->surface_configured && app->engine->rhi().has_graphics_device()) {
        (void)app->engine->rhi().configure_surface(1280, 720);
        app->surface_configured = true;
    }
    app->engine->tick(dt);
    if (!app->ready_notified && app->engine->rhi().has_graphics_device()) {
        app->ready_notified = true;
        const auto backend = app->engine->rhi().active_backend();
        const int backend_code = backend == rhi::GraphicsBackend::WebGL2 ? 2
                                : (backend == rhi::GraphicsBackend::WebGPU ? 1 : 0);
        EM_ASM({
            window.__emberBackend = $0 === 2 ? 'webgl2' : ($0 === 1 ? 'webgpu' : 'none');
            if (window.__emberReady) window.__emberReady();
        }, backend_code);
    }
}
#endif

} // namespace

extern "C" {

// Called from index.html once the user clicks DESCEND / starts audio.
EMSCRIPTEN_KEEPALIVE void ember_start() {
#if defined(__EMSCRIPTEN__)
    if (g_app && g_app->engine) {
        (void)g_app->engine->luau().call_module_function("kits/roguelike/main", "web_start", 0.0);
    }
#endif
}

// Shell shortcut: start a fresh run after victory / death.
EMSCRIPTEN_KEEPALIVE void ember_restart() {
#if defined(__EMSCRIPTEN__)
    if (g_app && g_app->engine) {
        (void)g_app->engine->luau().call_module_function("kits/roguelike/main", "web_restart", 0.0);
    }
#endif
}

EMSCRIPTEN_KEEPALIVE void ember_toggle_pause() {
#if defined(__EMSCRIPTEN__)
    if (g_app && g_app->engine) {
        (void)g_app->engine->luau().call_module_function("kits/roguelike/main", "web_toggle_pause", 0.0);
    }
#endif
}

EMSCRIPTEN_KEEPALIVE void ember_toggle_mute() {
#if defined(__EMSCRIPTEN__)
    if (g_app && g_app->engine) {
        (void)g_app->engine->luau().call_module_function("kits/roguelike/main", "web_toggle_mute", 0.0);
    }
#endif
}

// Updates the engine's active locale; Luau redraws every localized label on the next frame.
EMSCRIPTEN_KEEPALIVE void ember_set_locale(const char* locale) {
#if defined(__EMSCRIPTEN__)
    if (g_app && g_app->engine && locale) {
        (void)g_app->engine->localization().set_locale(locale);
    }
#else
    (void)locale;
#endif
}

} // extern "C"

int main(int argc, char** argv) {
    (void)argc;
    (void)argv;

#if defined(__EMSCRIPTEN__)
    const int in_browser = EM_ASM_INT({
        return (typeof window !== 'undefined' && typeof document !== 'undefined') ? 1 : 0;
    });
    if (in_browser) {
        const int has_gpu = EM_ASM_INT({
            if (typeof navigator !== 'undefined' && !!navigator.gpu) return 1;
            try {
                var c = document.createElement('canvas');
                if (c && c.getContext && c.getContext('webgl2')) return 1;
            } catch (e) {}
            return 0;
        });
        if (!has_gpu) {
            EM_ASM({
                if (window.__emberFatal) window.__emberFatal('Neither WebGPU nor WebGL2 is available in this browser.');
            });
            return 0;
        }

        auto* app = new WebApp();
        EngineConfig cfg{};
        cfg.single_threaded = (MOONLITE_SINGLE_THREADED != 0);
        cfg.enable_webgpu = false; // Device initializes asynchronously through the task graph.
        cfg.render_to_surface = true;
        cfg.enable_native_audio = false;
        cfg.enable_profiler = false;
        cfg.script_config.default_cpu_deadline_ms = 24.0; // pooled scene + room rebuilds are chunky
        const int autoplay = EM_ASM_INT({
            try { return new URLSearchParams(location.search).has('autoplay') ? 1 : 0; } catch (e) { return 0; }
        });
        cfg.dev_flags = {{"web", "1"}};
        if (autoplay) cfg.dev_flags.emplace_back("autoplay", "1");
        const int want_zh = EM_ASM_INT({
            try {
                var l = (typeof window !== 'undefined' && window.__mlLocale) ? String(window.__mlLocale) : String();
                if (!l && typeof navigator !== 'undefined' && navigator.language) l = navigator.language;
                return l.toLowerCase().indexOf('zh') === 0 ? 1 : 0;
            } catch (e) { return 0; }
        });
        cfg.default_locale = want_zh ? "zh-CN" : "en-US";
        app->engine = std::make_unique<MoonLiteEngine>(app->host, cfg);
        if (!app->engine->initialize()) {
            std::fprintf(stderr, "[Emberdeep] Engine initialization failed\n");
            EM_ASM({
                if (window.__emberFatal) window.__emberFatal('Engine initialization failed.');
            });
            delete app;
            return 1;
        }
        app->engine->rhi().register_async_init(app->engine->task_graph(), app->host.native_surface());
        if (auto r = app->engine->boot_project_dir("/web_project", "kits/roguelike/main"); !r) {
            std::fprintf(stderr, "[Emberdeep] Project boot failed: %.*s\n",
                         static_cast<int>(r.error().message.size()), r.error().message.data());
            EM_ASM({
                if (window.__emberFatal) window.__emberFatal('Failed to load the Luau project scripts.');
            });
            delete app;
            return 1;
        }
        g_app = app;
        emscripten_set_main_loop_arg(web_frame, app, 0, 0);
        return 0;
    }

    // Node.js headless smoke path: run the Luau autoplay selftest inside the embedded FS.
    // A full three-depth descent needs ~115 s of game time, hence 9000 fixed-step frames.
    platform::HeadlessPlatformHost host(
        platform::ViewportConfig{1280, 720, 1.0f, "EMBERDEEP Headless"});
    EngineConfig cfg{};
    cfg.single_threaded = (MOONLITE_SINGLE_THREADED != 0);
    cfg.enable_webgpu = false;
    cfg.render_to_surface = false;
    cfg.enable_native_audio = false;
    cfg.enable_profiler = false;
    cfg.script_config.default_cpu_deadline_ms = 24.0;
    cfg.dev_flags = {{"autoplay", "1"}};
    MoonLiteEngine engine(host, cfg);
    if (!engine.initialize()) {
        std::fprintf(stderr, "[Emberdeep] Headless engine init failed\n");
        return 1;
    }
    if (auto r = engine.boot_project_dir("/web_project", "kits/roguelike/main"); !r) {
        std::fprintf(stderr, "[Emberdeep] Headless boot failed: %.*s\n",
                     static_cast<int>(r.error().message.size()), r.error().message.data());
        return 1;
    }
    for (int f = 0; f < 9000; ++f) {
        engine.tick(1.0 / 60.0);
    }
    std::printf("[Emberdeep] WASM headless smoke finished\n");
    return 0;
#else
    return 0;
#endif
}
