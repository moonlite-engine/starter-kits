-- Shared engine-backed localization helpers for MoonLite starter-kits.
--
-- The engine owns the active locale + string catalogs (moonlite.register_locale /
-- moonlite.load_catalog / moonlite.set_locale / moonlite.tr). This module wraps them with
-- named-variable interpolation, printf-style formatting and a small clickable toggle button.
--
-- Usage:
--   local i18n = require("common/i18n")
--   i18n.setup(require("kits/<kit>/locales"))
--   local tr, tf = i18n.t, i18n.format
--   draw_text(tr("hud.score"))
--   draw_text(tf("hud.wave", wave, total))

local ui = require("common/ui")

local M = {}

local order = {}
local supported = {}
local listeners = {}

local function format_vars(text, vars)
    if not vars then
        return text
    end
    return (string.gsub(text, "{(%w+)}", function(name)
        local v = vars[name]
        if v == nil then
            return nil
        end
        return tostring(v)
    end))
end

-- Registers the kit's locales + catalogs in the engine and normalizes the active locale.
-- cfg = { locales = { { code = "zh-CN", name = "简体中文" }, ... }, catalogs = { ... } }
function M.setup(cfg)
    order = {}
    supported = {}
    for _, loc in ipairs(cfg.locales or {}) do
        supported[loc.code] = true
        order[#order + 1] = loc.code
        moonlite.register_locale(loc.code, loc.name or loc.code)
    end
    for code, catalog in pairs(cfg.catalogs or {}) do
        moonlite.load_catalog(code, catalog)
        if not supported[code] then
            supported[code] = true
            order[#order + 1] = code
        end
    end
    -- Now that catalogs exist, re-resolve the engine locale; unsupported tags fall back to the
    -- first registered language sharing the base language, then to the first listed locale.
    local cur = moonlite.get_locale()
    if not supported[cur] then
        local base = string.sub(string.lower(cur or ""), 1, 2)
        local target = nil
        for _, code in ipairs(order) do
            if string.sub(string.lower(code), 1, 2) == base then
                target = code
                break
            end
        end
        if not target then
            target = order[1] or "en-US"
        end
        if target ~= cur then
            moonlite.set_locale(target)
        end
    end
end

function M.locale()
    return moonlite.get_locale()
end

function M.is_zh()
    return string.sub(string.lower(M.locale() or ""), 1, 2) == "zh"
end

function M.set_locale(code)
    if not code or code == "" then
        return false
    end
    local ok = moonlite.set_locale(code)
    if ok then
        local now = moonlite.get_locale()
        for _, fn in ipairs(listeners) do
            pcall(fn, now)
        end
    end
    return ok
end

-- Cycles to the next registered locale (two languages: zh-CN <-> en-US).
function M.toggle()
    if #order < 2 then
        return false
    end
    local cur = M.locale()
    for i = 1, #order do
        if order[i] == cur then
            return M.set_locale(order[i % #order + 1])
        end
    end
    return M.set_locale(order[1])
end

-- Translates `key` and interpolates {name} placeholders from `vars`.
function M.t(key, vars)
    local s = moonlite.tr(key)
    if s == key then
        return key
    end
    return format_vars(s, vars)
end

-- Translates a printf-style format string and applies string.format arguments.
function M.format(key, ...)
    local fmt = moonlite.tr(key)
    if fmt == key then
        return key
    end
    local ok, out = pcall(string.format, fmt, ...)
    if ok then
        return out
    end
    return fmt
end

function M.on_change(fn)
    listeners[#listeners + 1] = fn
end

function M.toggle_label()
    if M.is_zh() then
        return "EN"
    end
    return "中文"
end

-- Compact clickable language switch drawn with the shared immediate-mode UI.
-- Must be called after ui.begin(inp). Returns true on the frame it was clicked.
function M.draw_toggle_button(x, y, w, h, opts)
    opts = opts or {}
    local hover = ui.mx >= x and ui.mx <= x + w and ui.my >= y and ui.my <= y + h
    local r, g, b = 0.08, 0.12, 0.21
    if hover then
        r, g, b = 0.16, 0.26, 0.40
    end
    ui.rect(x, y, w, h, r, g, b, opts.a or 0.92)
    ui.rect(x, y, w, 2, opts.accent_r or 1.0, opts.accent_g or 0.80, opts.accent_b or 0.42, 0.95)
    local scale = opts.scale or 0.82
    local label = M.toggle_label()
    local tx = x + (w - ui.text_width(label, scale)) * 0.5
    local ty = y + (h - 10.0 * scale) * 0.5
    ui.text(tx, ty, scale, label, 0.92, 0.95, 1.0, 1.0)
    if hover and ui.clicked then
        M.toggle()
        return true
    end
    return false
end

return M
