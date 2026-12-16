-- PLATFORMER starter-kit: "LANTERN SKYWAY" (灯月天阶)
--
-- A cozy twilight side-scrolling platformer: guide Lumi the lantern fox across three floating
-- shrine skyways. Tight movement with coyote time, jump buffering, double jump, paper-kite
-- glide, air dash + wisp-banishing dash, bounce pads, moving ferries/lifts, checkpoints,
-- 8 starlight shards per stage and a moon gate finale - all rendered with cube art + bloom.
--
-- Controls: A/D or arrows move · Space/W/Up jump (double jump, hold to glide)
--           Shift/F/Q or RMB/click dash · Esc/P pause · M mute · R return to last lantern
-- Web hooks: M.web_start / web_restart / web_toggle_pause / web_toggle_mute.

local gfx = require("common/gfx")
local input = require("common/input")
local levels = require("kits/platformer/levels")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")
local i18n = require("common/i18n")
local locales = require("kits/platformer/locales")
local fx = require("kits/platformer/fx")

local tr = i18n.t
local tf = i18n.format

local function stage_title(stage)
    return tr("stage." .. stage.id .. ".title")
end

local function stage_subtitle(stage)
    return tr("stage." .. stage.id .. ".subtitle")
end

local M = {}

-- ---- tuning ----
local PH = 0.52
local PW = 0.32
local GRAVITY = 31.0
local RUN_SPEED = 8.0
local ACCEL = 72.0
local DECEL = 60.0
local AIR_ACCEL = 46.0
local AIR_DRAG = 12.0
local JUMP_V = 11.6
local DOUBLE_V = 10.4
local MAX_FALL = 21.0
local GLIDE_FALL = 2.8
local COYOTE_TIME = 0.11
local JUMP_BUFFER = 0.13
local DASH_SPEED = 17.5
local DASH_TIME = 0.16
local DASH_CD = 0.26
local KILL_Y = -8.0
local MAX_HEARTS = 3
local SHARD_TOTAL = 8
local WATCHDOG_SECONDS = 55.0
local STAGE_STEP = 1.0 / 60.0

local C_WARM = { 0.95, 0.58, 0.22 }
local C_GOLD = { 0.95, 0.62, 0.22 }
local C_CORAL = { 0.92, 0.28, 0.20 }
local C_ROSE = { 0.95, 0.16, 0.24 }
local C_MINT = { 0.30, 0.85, 0.58 }
local C_CYAN = { 0.30, 0.72, 0.92 }
local C_VIOLET = { 0.50, 0.34, 0.88 }
local C_WHITE = { 0.95, 0.96, 0.98 }

local state = {
    mode = "title",
    paused = false,
    autoplay = false,
    is_web = false,
    muted = false,
    stage_index = 1,
    stage = nil,
    time = 0.0,
    stage_time = 0.0,
    visual_time = 0.0,
    entities = {},
    platforms = {},
    movers = {},
    spikes = {},
    pads = {},
    shards = {},
    wisps = {},
    checkpoints = {},
    checkpoints_total = 0,
    goal = nil,
    clouds = {},
    motes = {},
    sky_lanterns = {},
    moon = nil,
    pv = nil,
    cam = { x = 4.0, y = 2.2, tx = 6.0, ty = 2.4, tz = 0.0, fx = 4.0, fy = 2.2, fov = 1.04719755 },
    player = {},
    score = 0,
    total_shards = 0,
    total_deaths = 0,
    total_wisps = 0,
    total_time = 0.0,
    stage_deaths = 0,
    stage_shards = 0,
    stage_wisps = 0,
    stage_score_start = 0,
    checkpoint_index = 0,
    hearts = MAX_HEARTS,
    banner = nil,
    toast = nil,
    clear_timer = 0.0,
    end_timer = 0.0,
    stage_results = {},
    final_result = nil,
    slowmo = 0.0,
    chroma = 0.0,
    shake = 0.0,
    start_requested = false,
    restart_requested = false,
    respawn_requested = false,
    goal_flash = 0.0,
    title_cam_t = 0.0,
    prev_up = false,
    auto_debug_t = 0.0,
}

-- ---- small helpers ----

local function hash01(n)
    local v = math.sin(n * 127.1 + 311.7) * 43758.5453
    return v - math.floor(v)
end

local function col_mul(c, m)
    return { c[1] * m, c[2] * m, c[3] * m }
end

local function col_lerp(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local function qz(angle)
    local h = angle * 0.5
    return math.sin(h), math.cos(h)
end

local function rot_opts(angle, opts)
    opts = opts or {}
    local o = {}
    for k, v in pairs(opts) do o[k] = v end
    o.qx, o.qy = 0.0, 0.0
    o.qz, o.qw = qz(angle)
    return o
end

local function scale_box(box, sx, sy, sz)
    if box._vx == sx and box._vy == sy and box._vz == sz then
        return
    end
    if pcall(moonlite.set_scale, box.e, sx, sy, sz) then
        box._vx, box._vy, box._vz = sx, sy, sz
    end
end

local function add_box(x, y, z, sx, sy, sz, r, g, b, opts)
    local b = gfx.box(x, y, z, sx, sy, sz, r, g, b, opts)
    state.entities[#state.entities + 1] = b
    return b
end

local function add_boxc(x, y, z, sx, sy, sz, c, opts)
    return add_box(x, y, z, sx, sy, sz, c[1], c[2], c[3], opts)
end

local function add_rot(x, y, z, sx, sy, sz, r, g, b, angle, opts)
    return add_box(x, y, z, sx, sy, sz, r, g, b, rot_opts(angle, opts))
end

-- Emissive box with exact HDR emissive color (sky bands, stars, lantern glass).
local function add_emit(x, y, z, sx, sy, sz, c, opts)
    opts = opts or {}
    opts.er, opts.eg, opts.eb = opts.er or c[1], opts.eg or c[2], opts.eb or c[3]
    opts.emissive = 1.0
    return add_box(x, y, z, sx, sy, sz, 0.02, 0.02, 0.03, opts)
end

local function add_emit_rot(x, y, z, sx, sy, sz, c, angle, opts)
    opts = opts or {}
    opts.er, opts.eg, opts.eb = c[1], c[2], c[3]
    opts.emissive = 1.0
    return add_rot(x, y, z, sx, sy, sz, 0.02, 0.02, 0.03, angle, opts)
end

-- Glow box: base color + scaled emissive.
local function glow_box(x, y, z, sx, sy, sz, c, em, opts)
    opts = opts or {}
    local base = opts.base_mul or 0.32
    opts.er, opts.eg, opts.eb = c[1] * em, c[2] * em, c[3] * em
    opts.emissive = 1.0
    opts.roughness = opts.roughness or 0.28
    return add_box(x, y, z, sx, sy, sz, c[1] * base, c[2] * base, c[3] * base, opts)
end

local function glow_rot(x, y, z, sx, sy, sz, c, em, angle, opts)
    return glow_box(x, y, z, sx, sy, sz, c, em, rot_opts(angle, opts))
end

local function set_glow_color(box, c, em, alpha)
    box.r, box.g, box.b = c[1] * 0.32, c[2] * 0.32, c[3] * 0.32
    box.er, box.eg, box.eb = c[1] * em, c[2] * em, c[3] * em
    if box.scaled then
        moonlite.set_material(box.e, box.r, box.g, box.b, box.rough, box.metal,
                              box.er, box.eg, box.eb, alpha or box.alpha)
    end
end

local function sfx(name)
    if state.is_web then
        moonlite.log("[sfx] " .. tostring(name))
    end
end

local function add_chroma(v)
    if v > (state.chroma or 0.0) then state.chroma = v end
end

local function add_shake(v)
    if v > (state.shake or 0.0) then state.shake = v end
end

local function park_box(b)
    if b then gfx.park(b) end
end

-- ============================ scene construction ============================

local SKY_STOP_TOP = 16.85
local SKY_STOP_STEP = 1.9

-- Smooth vertical gradient sampled from the 14 authored sky stops (top -> bottom).
local function sky_color_at(T, y)
    local n = #T.sky
    local t = (SKY_STOP_TOP - y) / SKY_STOP_STEP + 1.0
    if t <= 1.0 then return T.sky[1] end
    if t >= n then return T.sky[n] end
    local i = math.floor(t)
    local f = t - i
    local a, b = T.sky[i], T.sky[i + 1]
    return { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f }
end

local function build_moon(stage)
    local T = stage.theme
    local mx, my, mz = 0.0, 15.0, -46.0
    local r = stage.moon.r
    local moon_c = T.moon
    local cut_c = sky_color_at(T, 14.6)
    local body = {}
    local function moon_part(box, ox, oy, oz, spin)
        body[#body + 1] = { box = box, ox = ox, oy = oy, oz = oz, spin = spin or 0.0 }
    end
    -- Subdued outer diamonds read as halo against the dark zenith.
    moon_part(add_emit_rot(mx, my, mz - 0.6, r * 2.0, r * 2.0, 0.25, col_lerp(cut_c, moon_c, 0.07), math.pi * 0.25), 0.0, 0.0, mz - 0.6)
    moon_part(add_emit_rot(mx, my, mz - 0.3, r * 1.65, r * 1.65, 0.25, col_lerp(cut_c, moon_c, 0.13), math.pi * 0.25), 0.0, 0.0, mz - 0.3)
    -- Bright moon body with a sky-coloured bite -> crescent.
    moon_part(add_emit_rot(mx, my, mz, r * 1.30, r * 1.30, 0.35, moon_c, math.pi * 0.25), 0.0, 0.0, mz)
    moon_part(add_emit_rot(mx + r * 0.27, my + r * 0.07, mz + 0.3, r * 1.07, r * 1.07, 0.35, cut_c, math.pi * 0.25), r * 0.27, r * 0.07, mz + 0.3)
    -- Rotating orbit ring + satellites.
    local ring = {}
    local segs = 20
    local ring_col = col_lerp(moon_c, T.trim, 0.35)
    for i = 1, segs do
        local a = (i - 1) / segs * math.pi * 2.0
        local b = glow_rot(mx + math.cos(a) * r * 1.55, my + math.sin(a) * r * 1.55, mz + 0.4,
                           r * 0.22, 0.07, 0.12, ring_col, 0.85, a + math.pi * 0.5)
        ring[#ring + 1] = { box = b, angle = a, radius = r * 1.55, speed = 0.055, z = mz + 0.4 }
    end
    local sats = {}
    for i = 1, 3 do
        local b = glow_rot(mx, my, mz + 0.5, 0.16, 0.16, 0.12, T.accent2, 1.25, math.pi * 0.25)
        sats[#sats + 1] = { box = b, angle = i * 2.1, radius = r * 2.0 + i * 0.22, speed = -0.22 - i * 0.03, z = mz + 0.5 }
    end
    state.moon = { body = body, ring = ring, sats = sats, r = r }
end

local function build_sky(stage)
    local T = stage.theme
    local mid = stage.length * 0.5
    local width = stage.length + 280.0
    -- 44 thin interpolated bands give a smooth twilight gradient with cube art.
    local sky_top, sky_bottom, sky_n = 18.8, -8.8, 44
    local band_h = (sky_top - sky_bottom) / sky_n
    for i = 1, sky_n do
        local cy = sky_top - (i - 0.5) * band_h
        add_emit(mid, cy, -58.0, width, band_h + 0.04, 0.5, sky_color_at(T, cy),
                 { roughness = 1.0, metallic = 0.0 })
    end
    add_emit(mid, sky_top + (70.0 - sky_top) * 0.5, -58.0, width, 70.0 - sky_top, 0.5, T.sky[1],
             { roughness = 1.0 })
    add_emit(mid, (sky_bottom - 46.0) * 0.5, -58.0, width, sky_bottom + 46.0, 0.5, T.sky[#T.sky],
             { roughness = 1.0 })

    -- Stars
    for i = 1, 30 do
        local x = -25.0 + hash01(i * 3.11) * (stage.length + 55.0)
        local y = 11.0 + hash01(i * 7.37) * 34.0
        local s = 0.055 + hash01(i * 1.91) * 0.085
        local cc = (i % 5 == 0) and col_lerp(C_GOLD, T.accent2, 0.45) or col_lerp(C_WHITE, T.accent2, 0.45)
        local k = 0.45 + hash01(i * 4.7) * 0.55
        add_emit(x, y, -52.0, s, s, 0.06, col_mul(cc, k), { roughness = 1.0 })
        if i % 8 == 0 then
            add_emit(x, y, -51.8, s * 3.0, 0.04, 0.05, col_mul(cc, k * 0.75), { roughness = 1.0 })
            add_emit(x, y, -51.8, 0.04, s * 3.0, 0.05, col_mul(cc, k * 0.75), { roughness = 1.0 })
        end
    end

    build_moon(stage)

    -- Far mountain silhouettes.
    local far_col = T.far
    for i = 0, 6 do
        local x = -14.0 + i * (stage.length + 24.0) / 6.0 + hash01(i * 5.3 + 1.0) * 5.0
        local h = 7.0 + hash01(i * 2.9 + 2.0) * 7.0
        local base_y = -9.0
        add_emit(x, base_y + h * 0.19, -31.0, h * 1.55, h * 0.38, 2.6, col_mul(far_col, 0.9), { roughness = 1.0 })
        add_emit(x, base_y + h * 0.55, -31.0, h * 1.10, h * 0.38, 2.4, col_mul(far_col, 1.0), { roughness = 1.0 })
        add_emit(x + 0.2, base_y + h * 0.86, -31.0, h * 0.62, h * 0.26, 2.2, col_mul(far_col, 1.08), { roughness = 1.0 })
        add_emit(x + 0.3, base_y + h * 1.0, -30.9, h * 0.24, h * 0.10, 2.0,
                 col_mul(col_lerp(T.accent2, T.trim, 0.5), 0.42), { roughness = 1.0 })
    end

    -- Low drifting clouds: soft three-box puffs tinted toward the local sky glow.
    state.clouds = {}
    local cloud_n = 7
    for i = 1, cloud_n do
        local w = 5.0 + hash01(i * 6.1) * 5.5
        local h = 0.26 + hash01(i * 3.7) * 0.28
        local x = -22.0 + hash01(i * 1.3 + 5.0) * (stage.length + 44.0)
        local y = 3.0 + hash01(i * 4.9 + 3.0) * 12.0
        local z = -43.0 + hash01(i * 2.1) * 6.0
        local speed = 0.16 + hash01(i * 8.3) * 0.30
        local basec = sky_color_at(T, y + 1.0)
        local cc = col_lerp(T.cloud, basec, 0.50 + hash01(i * 9.1) * 0.18)
        local b1 = add_emit(x, y, z, w, h, 1.6, cc, { roughness = 1.0, alpha = 0.62 })
        local b2 = add_emit(x - w * 0.20, y + h * 0.85, z + 0.1, w * 0.52, h * 0.90, 1.4,
                            col_lerp(cc, T.mist, 0.18), { roughness = 1.0, alpha = 0.52 })
        local b3 = add_emit(x + w * 0.22, y + h * 0.55, z + 0.15, w * 0.40, h * 0.72, 1.3,
                            col_lerp(cc, T.mist, 0.10), { roughness = 1.0, alpha = 0.48 })
        state.clouds[#state.clouds + 1] = { x = x, y = y, z = z, w = w, h = h, speed = speed, b1 = b1, b2 = b2, b3 = b3 }
    end

    -- Floating sky lanterns drifting behind the play space.
    state.sky_lanterns = {}
    local lantern_cols = { C_GOLD, C_CORAL, C_WARM, col_lerp(C_GOLD, T.accent2, 0.35) }
    for i = 1, 12 do
        local c = lantern_cols[(i - 1) % #lantern_cols + 1]
        local s = 0.14 + hash01(i * 2.7) * 0.10
        local core = glow_box(0.0, -90.0, 0.0, s, s * 1.45, s, c, 1.0, { base_mul = 0.45 })
        local cap_top = add_box(0.0, -90.0, 0.0, s * 1.16, s * 0.20, s * 1.16, 0.045, 0.032, 0.045,
                                { emissive = 0.35, roughness = 0.5 })
        local cap_bot = add_box(0.0, -90.0, 0.0, s * 1.06, s * 0.18, s * 1.06, 0.045, 0.032, 0.045,
                                { emissive = 0.35, roughness = 0.5 })
        state.sky_lanterns[i] = {
            core = core, cap_top = cap_top, cap_bot = cap_bot,
            x = hash01(i * 1.7 + 2.0) * (stage.length + 30.0) - 15.0,
            y = 2.0 + hash01(i * 4.2) * 13.0,
            z = -17.0 + hash01(i * 6.6) * 10.0,
            speed = 0.15 + hash01(i * 5.5) * 0.28,
            sway = 0.5 + hash01(i * 7.1) * 0.8,
            phase = hash01(i * 9.3) * 6.28,
            size = s,
        }
    end

    -- Petals and firefly motes orbiting the camera view.
    state.motes = {}
    for i = 1, 18 do
        local warm = (i % 3 ~= 0)
        local c = warm and col_lerp(C_GOLD, C_WARM, hash01(i * 2.3)) or col_lerp(C_CORAL, T.accent2, hash01(i * 3.9))
        local s = 0.032 + hash01(i * 5.1) * 0.045
        local half = 0.5 + hash01(i * 9.7) * 0.5
        local b = glow_box(0.0, -90.0, 0.0, s * ((i % 4 == 0) and 1.9 or 1.0), s, s, col_mul(c, half),
                           0.80, { base_mul = 0.45, alpha = 0.8 })
        state.motes[i] = {
            box = b,
            ox = -15.0 + hash01(i * 1.9) * 30.0,
            oy = -6.0 + hash01(i * 7.3) * 16.0,
            z = -4.5 + hash01(i * 3.1) * 9.0,
            drift = 0.25 + hash01(i * 6.7) * 0.55,
            fall = 0.22 + hash01(i * 8.1) * 0.36,
            sway = 0.4 + hash01(i * 4.3) * 0.9,
            phase = hash01(i * 9.7) * 6.28,
            size = s,
            petal = (i % 4 == 0),
        }
    end
end

local function add_pagoda(x, base_y, z, tiers, sc, T)
    local body = col_lerp(T.mid, T.sky[6], 0.28)
    local roof = col_lerp(T.mid, T.trim, 0.18)
    local win = col_mul(C_GOLD, 0.65)
    local y = base_y
    local w = 2.7 * sc
    add_box(x, y + 0.45 * sc, z, w * 1.45, 0.9 * sc, 2.0 * sc, body[1] * 0.8, body[2] * 0.8, body[3] * 0.8,
            { emissive = 0.2, roughness = 0.85 })
    y += 0.9 * sc
    for t = 1, tiers do
        local bw = w * (1.0 - (t - 1) * 0.14)
        local bh = 1.55 * sc
        add_box(x, y + bh * 0.5, z, bw, bh, bw * 0.68, body[1] * 1.15, body[2] * 1.15, body[3] * 1.15,
                { emissive = 0.24, roughness = 0.78, metallic = 0.12 })
        add_emit(x, y + bh * 0.56, z + bw * 0.34 + 0.06, 0.28 * sc, 0.38 * sc, 0.05, win, { roughness = 1.0 })
        y += bh
        local rw = bw * 1.58
        add_box(x, y + 0.18 * sc, z, rw, 0.30 * sc, bw * 0.9, roof[1], roof[2], roof[3],
                { emissive = 0.32, roughness = 0.6 })
        add_rot(x - rw * 0.5, y + 0.40 * sc, z, 0.78 * sc, 0.14 * sc, bw * 0.5,
                roof[1] * 0.92, roof[2] * 0.92, roof[3] * 0.92, 0.42, { emissive = 0.34 })
        add_rot(x + rw * 0.5, y + 0.40 * sc, z, 0.78 * sc, 0.14 * sc, bw * 0.5,
                roof[1] * 0.92, roof[2] * 0.92, roof[3] * 0.92, -0.42, { emissive = 0.34 })
        y += 0.58 * sc
    end
    add_box(x, y + 1.05 * sc, z, 0.13 * sc, 1.9 * sc, 0.13 * sc, roof[1], roof[2], roof[3],
            { emissive = 0.35, roughness = 0.45, metallic = 0.4 })
    glow_box(x, y + 2.1 * sc, z + 0.05, 0.26 * sc, 0.26 * sc, 0.26 * sc, C_GOLD, 1.0)
end

local function build_midground(stage)
    local T = stage.theme
    local style = T.decor_style
    local len = stage.length
    -- Distant pagodas on the skyline (three, small and hazy).
    local pag_spots = { { -3.0, -8.0, 4, 0.82 }, { len * 0.34, -9.0, 5, 0.95 }, { len * 0.78, -9.0, 4, 0.9 } }
    for _, p in ipairs(pag_spots) do
        add_pagoda(p[1], p[2], -27.0, p[3], p[4], T)
    end
    if style == 1 then
        -- Torii gates in the mist.
        for i = 0, 2 do
            local gx = 12.0 + i * (len - 14.0) / 2.2
            local z = -17.0
            local base = -7.5
            local gc = col_lerp(T.mid, T.sky[6], 0.35)
            add_box(gx - 2.3, base + 4.0, z, 0.42, 8.0, 0.7, gc[1], gc[2], gc[3], { emissive = 0.26 })
            add_box(gx + 2.3, base + 4.0, z, 0.42, 8.0, 0.7, gc[1], gc[2], gc[3], { emissive = 0.26 })
            add_box(gx, base + 7.7, z, 6.1, 0.34, 0.9, gc[1] * 1.1, gc[2] * 1.1, gc[3] * 1.1, { emissive = 0.3 })
            add_rot(gx - 3.2, base + 7.95, z, 0.95, 0.2, 0.85, gc[1], gc[2], gc[3], 0.3, { emissive = 0.3 })
            add_rot(gx + 3.2, base + 7.95, z, 0.95, 0.2, 0.85, gc[1], gc[2], gc[3], -0.3, { emissive = 0.3 })
            glow_box(gx, base + 7.15, z + 0.4, 0.24, 0.34, 0.16, C_GOLD, 0.95)
        end
    elseif style == 2 then
        -- Giant lantern trees: slender trunks + two hazy canopy tiers.
        for i = 0, 3 do
            local tx = 6.0 + i * (len - 10.0) / 3.0 + hash01(i * 3.3) * 3.0
            local tz = -21.0 - (i % 2) * 3.0
            local base = -8.0
            local height = 7.5 + hash01(i * 5.1) * 3.2
            local trunk = col_lerp(T.mid, T.sky[7], 0.35)
            add_box(tx, base + height * 0.5, tz, 0.55, height, 1.3, trunk[1], trunk[2], trunk[3],
                    { emissive = 0.2, roughness = 0.9 })
            local can = col_lerp(T.mid, T.trim, 0.16)
            for k = 1, 2 do
                local cw = 5.2 - k * 1.1
                local cy = base + height + 0.9 + k * 1.7
                add_box(tx + (k - 2) * 0.5, cy, tz, cw, 1.35, cw * 0.55,
                        can[1], can[2], can[3], { emissive = 0.24, roughness = 0.85 })
                glow_box(tx + (k == 1 and -0.9 or 0.8), cy - 0.1, tz + cw * 0.29, 0.22, 0.22, 0.15, C_GOLD, 1.05)
            end
        end
    else
        -- Crystal spires and floating rings.
        for i = 0, 4 do
            local tx = 6.0 + i * (len - 12.0) / 4.0 + hash01(i * 2.7) * 4.0
            local tz = -22.0 - (i % 2) * 3.0
            local base = -8.0
            local h = 6.0 + hash01(i * 4.4) * 4.5
            local body = col_lerp(T.mid, T.sky[7], 0.25)
            add_box(tx, base + h * 0.5, tz, 0.9, h, 1.4, body[1], body[2], body[3],
                    { emissive = 0.22, roughness = 0.75, metallic = 0.25 })
            add_box(tx + 0.5, base + h * 0.38, tz + 0.2, 0.55, h * 0.75, 1.1, body[1] * 1.15, body[2] * 1.15, body[3] * 1.15,
                    { emissive = 0.22, roughness = 0.75, metallic = 0.25 })
            local cc = (i % 2 == 0) and T.accent or T.trim
            glow_rot(tx - 0.55, base + h + 0.55, tz + 0.45, 0.34, 2.3, 0.38, cc, 0.85, -0.24)
            glow_rot(tx + 0.45, base + h * 0.78, tz + 0.55, 0.24, 1.55, 0.3, col_lerp(cc, T.accent2, 0.45), 0.75, 0.28)
            glow_box(tx, base + h + 1.65, tz + 0.55, 0.22, 0.3, 0.24, col_lerp(cc, C_WHITE, 0.3), 1.0)
        end
        for i = 0, 1 do
            local rx = 32.0 + i * (len - 52.0)
            local ry = 15.0 + i * 2.5
            for k = 1, 14 do
                local a = k / 14.0 * math.pi * 2.0
                glow_rot(rx + math.cos(a) * 2.5, ry + math.sin(a) * 2.5, -28.0, 0.72, 0.08, 0.12,
                         T.accent, 0.34, a + math.pi * 0.5)
            end
        end
    end

    -- Midground floating islands below/between the main route.
    local islands = math.floor(len / 14.0) + 1
    for i = 0, islands - 1 do
        local ix = 7.0 + i * 14.2 + hash01(i * 7.7 + 1.5) * 3.0
        local iz = -12.0 - hash01(i * 2.6) * 3.0
        local top_y = -4.6 + hash01(i * 4.4 + 2.0) * 2.4
        local w = 4.2 + hash01(i * 5.6) * 2.4
        local body = T.plat_body
        local edge = T.trim
        add_box(ix, top_y - 0.16, iz, w, 0.36, 1.9, body[1] * 1.25, body[2] * 1.25, body[3] * 1.25,
                { emissive = 0.22, roughness = 0.7 })
        add_box(ix, top_y - 0.02, iz + 0.2, w * 0.94, 0.08, 0.09, edge[1] * 0.7, edge[2] * 0.7, edge[3] * 0.7,
                { emissive = 0.55, roughness = 0.3 })
        add_box(ix + 0.25, top_y - 0.68, iz, w * 0.58, 0.68, 1.4, body[1] * 0.85, body[2] * 0.85, body[3] * 0.85,
                { emissive = 0.18, roughness = 0.8 })
        add_box(ix + 0.1, top_y - 1.18, iz, w * 0.28, 0.4, 0.95, body[1] * 0.7, body[2] * 0.7, body[3] * 0.7,
                { emissive = 0.16, roughness = 0.85 })
        local kind = (i + style) % 3
        if kind == 0 then
            add_box(ix - w * 0.16, top_y + 0.32, iz, 0.62, 0.64, 0.68, body[1] * 1.3, body[2] * 1.3, body[3] * 1.3,
                    { emissive = 0.26, roughness = 0.6 })
            glow_box(ix - w * 0.16, top_y + 0.86, iz + 0.1, 0.24, 0.30, 0.24, C_GOLD, 1.05)
            add_box(ix - w * 0.16, top_y + 1.05, iz, 0.52, 0.1, 0.6, edge[1] * 0.5, edge[2] * 0.5, edge[3] * 0.5,
                    { emissive = 0.35 })
        elseif kind == 1 then
            glow_rot(ix - w * 0.12, top_y + 0.52, iz + 0.1, 0.26, 0.92, 0.28, T.accent2, 0.72, 0.12)
            glow_rot(ix + w * 0.06, top_y + 0.38, iz, 0.18, 0.58, 0.22, col_lerp(T.accent2, C_CORAL, 0.4), 0.62, -0.2)
        else
            add_box(ix - w * 0.18, top_y + 0.46, iz, 0.18, 0.92, 0.2, edge[1] * 0.5, edge[2] * 0.5, edge[3] * 0.5,
                    { emissive = 0.3, roughness = 0.5 })
            glow_box(ix - w * 0.18, top_y + 1.05, iz + 0.05, 0.3, 0.2, 0.32, C_CORAL, 1.0)
        end
    end

    -- Tiny far-away drifting islets in the cloud sea (depth specks below the route).
    local sea_col = col_lerp(T.plat_under, T.sky[#T.sky], 0.35)
    for i = 0, 5 do
        local rx = 9.0 + i * (len - 14.0) / 5.0 + hash01(i * 4.3 + 1.0) * 4.0
        local ry = -5.8 - hash01(i * 6.7 + 2.0) * 2.4
        local rz = -22.0 - hash01(i * 2.1) * 4.0
        local rw = 2.6 + hash01(i * 3.3) * 2.4
        add_emit(rx, ry, rz, rw, 0.36, 1.2, col_mul(sea_col, 1.5), { roughness = 1.0 })
        add_emit(rx + rw * 0.1, ry - 0.30, rz, rw * 0.55, 0.30, 0.9, col_mul(sea_col, 1.1), { roughness = 1.0 })
        glow_box(rx - rw * 0.18, ry + 0.28, rz + 0.35, 0.16, 0.24, 0.16,
                 (i % 2 == 0) and C_GOLD or T.accent2, 0.55, { base_mul = 0.4 })
    end
end

local function build_platform(stage, data)
    local T = stage.theme
    local top_col = T.plat_top
    local body = T.plat_body
    local under = T.plat_under
    local trim = T.trim
    local x0, x1, top = data.x0, data.x1, data.top
    local w = x1 - x0
    local cx = (x0 + x1) * 0.5
    local thick = 0.9
    local rec = { kind = "static", x0 = x0, x1 = x1, top = top, thick = thick, dx = 0.0, dy = 0.0 }

    add_box(cx, top - thick * 0.5, -0.05, w, thick, 2.6, body[1], body[2], body[3],
            { emissive = 0.17, roughness = 0.55, metallic = 0.26 })
    add_box(cx, top - 0.06, -0.02, w, 0.12, 2.74, top_col[1], top_col[2], top_col[3],
            { emissive = 0.26, roughness = 0.34, metallic = 0.34 })
    -- glowing front/side lips for crisp silhouettes
    glow_box(cx, top - 0.045, 1.35, w - 0.16, 0.075, 0.08, trim, 0.82, { base_mul = 0.3 })
    add_box(cx, top - 0.10, -1.35, w - 0.2, 0.05, 0.06, trim[1] * 0.5, trim[2] * 0.5, trim[3] * 0.5,
            { emissive = 0.45, roughness = 0.3 })
    -- end caps
    for _, ex in ipairs({ x0 + 0.14, x1 - 0.14 }) do
        add_box(ex, top - thick * 0.5, 0.0, 0.28, thick + 0.14, 2.76, body[1] * 1.4, body[2] * 1.4, body[3] * 1.4,
                { emissive = 0.2, roughness = 0.4, metallic = 0.35 })
    end
    -- underside taper
    if w > 2.4 then
        add_box(cx, top - thick - 0.27, -0.05, w * 0.66, 0.56, 1.9, under[1], under[2], under[3],
                { emissive = 0.14, roughness = 0.7 })
        add_box(cx, top - thick - 0.74, -0.05, w * 0.34, 0.44, 1.3, under[1] * 0.8, under[2] * 0.8, under[3] * 0.8,
                { emissive = 0.12, roughness = 0.75 })
    end
    -- small corner gems + occasional hanging lantern
    glow_box(x0 + 0.18, top + 0.015, 1.35, 0.18, 0.05, 0.1, T.accent2, 0.95)
    glow_box(x1 - 0.18, top + 0.015, 1.35, 0.18, 0.05, 0.1, T.accent2, 0.95)
    if w > 4.0 then
        local lx = x0 + 0.85
        add_box(lx, top - 0.42, 1.24, 0.07, 0.62, 0.07, body[1] * 1.5, body[2] * 1.5, body[3] * 1.5, { emissive = 0.3 })
        glow_box(lx, top - 0.88, 1.24, 0.24, 0.32, 0.24, C_GOLD, 0.85)
        add_box(lx, top - 1.07, 1.24, 0.30, 0.07, 0.30, body[1], body[2], body[3], { emissive = 0.3 })
    end
    if T.decor_style == 2 and w > 3.0 then
        add_box(x1 - 0.95, top + 0.07, 0.45, 0.55, 0.14, 0.62, 0.12, 0.30, 0.26, { emissive = 0.3, roughness = 0.8 })
        glow_box(x1 - 0.74, top + 0.18, 0.6, 0.18, 0.16, 0.18, C_MINT, 0.9)
    elseif T.decor_style == 3 and w > 3.0 then
        glow_rot(x1 - 0.62, top + 0.16, 0.3, 0.26, 0.46, 0.26, T.accent2, 0.95, 0.22)
    end
    return rec
end

local function mover_visual(m, T)
    local half = m.half
    local body = col_lerp(T.plat_body, T.trim, 0.10)
    local topc = col_lerp(T.plat_top, T.trim, 0.08)
    local trim = T.trim
    local parts = {}
    local function part(box, ox, oy, oz)
        parts[#parts + 1] = { box = box, ox = ox, oy = oy, oz = oz }
        return box
    end
    local y0 = m.base_top or m.top
    -- main slab (local y=0 is the top surface)
    part(add_box(m.cx, y0 - 0.27, -0.05, half * 2.0, 0.54, 2.35, body[1], body[2], body[3],
                 { emissive = 0.2, roughness = 0.45, metallic = 0.35 }), 0.0, -0.27, -0.05)
    part(add_box(m.cx, y0 - 0.055, 0.0, half * 2.0 + 0.08, 0.11, 2.5, topc[1], topc[2], topc[3],
                 { emissive = 0.28, roughness = 0.34, metallic = 0.35 }), 0.0, -0.055, 0.0)
    part(glow_box(m.cx, y0 - 0.045, 1.22, half * 2.0 - 0.06, 0.075, 0.08, trim, 0.82, { base_mul = 0.3 }), 0.0, -0.045, 1.22)
    part(add_box(m.cx, y0 - 0.045, -1.22, half * 2.0 - 0.06, 0.06, 0.07, trim[1], trim[2], trim[3],
                 { emissive = 0.6, roughness = 0.3 }), 0.0, -0.045, -1.22)
    -- glowing thruster pods below
    part(add_box(m.cx - half * 0.56, y0 - 0.68, 0.0, 0.52, 0.28, 0.9, body[1] * 1.3, body[2] * 1.3, body[3] * 1.3,
                 { emissive = 0.24, roughness = 0.4 }), -half * 0.56, -0.68, 0.0)
    part(add_box(m.cx + half * 0.56, y0 - 0.68, 0.0, 0.52, 0.28, 0.9, body[1] * 1.3, body[2] * 1.3, body[3] * 1.3,
                 { emissive = 0.24, roughness = 0.4 }), half * 0.56, -0.68, 0.0)
    part(glow_box(m.cx - half * 0.56, y0 - 0.86, 0.2, 0.34, 0.11, 0.5, T.accent2, 1.05), -half * 0.56, -0.86, 0.2)
    part(glow_box(m.cx + half * 0.56, y0 - 0.86, 0.2, 0.34, 0.11, 0.5, T.accent2, 1.05), half * 0.56, -0.86, 0.2)
    -- end caps with lanterns
    part(add_box(m.cx - half + 0.08, y0 - 0.34, 0.0, 0.16, 0.72, 2.46, body[1] * 1.25, body[2] * 1.25, body[3] * 1.25,
                 { emissive = 0.24, roughness = 0.4 }), -half + 0.08, -0.34, 0.0)
    part(add_box(m.cx + half - 0.08, y0 - 0.34, 0.0, 0.16, 0.72, 2.46, body[1] * 1.25, body[2] * 1.25, body[3] * 1.25,
                 { emissive = 0.24, roughness = 0.4 }), half - 0.08, -0.34, 0.0)
    part(glow_box(m.cx, y0 - 0.62, 1.0, 0.26, 0.3, 0.26, trim, 1.0), 0.0, -0.62, 1.0)
    part(glow_box(m.cx, y0 - 0.62, -1.0, 0.26, 0.3, 0.26, trim, 1.0), 0.0, -0.62, -1.0)
    return parts
end

local function build_mover(stage, m)
    local T = stage.theme
    local rec = {
        kind = "mover", cx = m.cx, half = m.half, base_top = m.top,
        dx_amp = m.dx, dy_amp = m.dy, speed = m.speed, phase = m.phase,
        thick = 0.62, x0 = m.cx - m.half, x1 = m.cx + m.half, top = m.top,
        dx = 0.0, dy = 0.0, parts = {},
    }
    rec.parts = mover_visual(m, T)
    return rec
end

local function build_spike(stage, s)
    local T = stage.theme
    local rec = { x0 = s.x0, x1 = s.x1, top = s.top }
    local cx = (s.x0 + s.x1) * 0.5
    local w = s.x1 - s.x0
    add_box(cx, s.top + 0.055, 0.35, w + 0.06, 0.11, 1.45, 0.055, 0.022, 0.042,
            { emissive = 0.22, roughness = 0.6 })
    glow_box(cx, s.top + 0.072, 1.06, w, 0.045, 0.06, C_ROSE, 0.9)
    local n = math.max(1, math.floor(w / 0.34))
    for i = 1, n do
        local x = s.x0 + (i - 0.5) * w / n
        local tip_col = col_lerp(C_ROSE, T.trim, 0.15)
        glow_rot(x, s.top + 0.26, 0.35 + (i % 2) * 0.18, 0.22, 0.22, 0.22, tip_col, 0.78, math.pi * 0.25,
                 { roughness = 0.3 })
        add_box(x, s.top + 0.12, 0.35 + (i % 2) * 0.18, 0.26, 0.18, 0.28, 0.07, 0.03, 0.06, { emissive = 0.2 })
    end
    return rec
end

local function build_pad(stage, p)
    local rec = { x = p.x, top = p.top, power = p.power, bounce = 0.0, cd = 0.0 }
    local cx = p.x
    add_box(cx, p.top + 0.075, 0.35, 0.96, 0.15, 1.15, 0.075, 0.06, 0.10, { emissive = 0.25, roughness = 0.45 })
    add_box(cx, p.top + 0.155, 1.02, 0.78, 0.05, 0.07, C_WARM[1], C_WARM[2], C_WARM[3], { emissive = 0.95 })
    rec.leaf = glow_box(cx, p.top + 0.23, 0.35, 0.78, 0.13, 0.95, C_WARM, 1.15, { base_mul = 0.5 })
    rec.wing_l = glow_rot(cx - 0.46, p.top + 0.26, 0.35, 0.34, 0.09, 0.82, col_lerp(C_WARM, C_CORAL, 0.4), 0.9, 0.42)
    rec.wing_r = glow_rot(cx + 0.46, p.top + 0.26, 0.35, 0.34, 0.09, 0.82, col_lerp(C_WARM, C_CORAL, 0.4), 0.9, -0.42)
    rec.core = glow_box(cx, p.top + 0.305, 0.35, 0.32, 0.08, 0.5, C_WHITE, 1.45, { base_mul = 0.4 })
    return rec
end

local function build_shard(stage, s, index)
    local T = stage.theme
    local c = { 0.95, 0.54, 0.15 }
    local outer = glow_rot(s.x, s.y, 0.35, 0.40, 0.40, 0.20, c, 0.95, math.pi * 0.25)
    local core = glow_rot(s.x, s.y, 0.48, 0.17, 0.17, 0.24, col_lerp(C_CYAN, C_WHITE, 0.25), 1.20, math.pi * 0.25)
    return { x = s.x, base_y = s.y, y = s.y, phase = index * 0.83, taken = false, outer = outer, core = core }
end

local function build_wisp(stage, w, index)
    local rec = {
        x0 = w.x0, x1 = w.x1, base_y = w.y, y = w.y, speed = w.speed, phase = w.phase,
        x = (w.x0 + w.x1) * 0.5, alive = true,
    }
    rec.shell = add_rot(rec.x, rec.y, 0.25, 0.72, 0.72, 0.55, 0.035, 0.018, 0.062, math.pi * 0.25,
                        { emissive = 0.35, roughness = 0.45, metallic = 0.2 })
    rec.core = glow_rot(rec.x, rec.y, 0.52, 0.34, 0.34, 0.26, C_ROSE, 1.45, math.pi * 0.25)
    rec.orb1 = glow_rot(rec.x, rec.y, 0.42, 0.15, 0.15, 0.16, C_VIOLET, 1.2, 0.0)
    rec.orb2 = glow_rot(rec.x, rec.y, 0.42, 0.13, 0.13, 0.16, col_lerp(C_ROSE, C_VIOLET, 0.45), 1.15, 0.0)
    rec.boxes = { rec.shell, rec.core, rec.orb1, rec.orb2 }
    return rec
end

local function build_checkpoint(stage, c, index)
    local T = stage.theme
    local rec = { x = c.x, top = c.top, active = false, index = index, pulse = 0.0 }
    local cx, top = c.x, c.top
    add_box(cx, top + 0.11, 0.28, 0.64, 0.22, 1.05, 0.07, 0.062, 0.11, { emissive = 0.24, roughness = 0.55 })
    add_box(cx, top + 1.02, 0.28, 0.12, 1.85, 0.12, 0.085, 0.08, 0.14, { emissive = 0.28, roughness = 0.4, metallic = 0.3 })
    add_box(cx, top + 1.63, 0.28, 0.46, 0.08, 0.46, 0.09, 0.075, 0.12, { emissive = 0.3 })
    add_box(cx, top + 2.24, 0.28, 0.52, 0.10, 0.52, 0.09, 0.075, 0.12, { emissive = 0.3 })
    add_box(cx, top + 2.34, 0.28, 0.26, 0.09, 0.26, T.trim[1] * 0.6, T.trim[2] * 0.6, T.trim[3] * 0.6, { emissive = 0.45 })
    glow_box(cx, top + 2.50, 0.28, 0.12, 0.18, 0.12, T.trim, 0.95)
    rec.glow = glow_box(cx, top + 1.93, 0.28, 0.32, 0.50, 0.32, { 0.30, 0.50, 0.80 }, 0.45, { base_mul = 0.35 })
    rec.halo = glow_rot(cx, top + 1.93, 0.42, 0.58, 0.58, 0.08, { 0.30, 0.50, 0.80 }, 0.22, math.pi * 0.25,
                        { alpha = 0.5 })
    return rec
end

local function build_goal(stage)
    local T = stage.theme
    local g = stage.goal
    local cx, top = g.x, g.top
    local body = col_lerp(T.plat_body, T.trim, 0.12)
    local trim = T.trim
    -- stepped dais
    add_box(cx, top + 0.05, 0.35, 3.5, 0.10, 1.75, body[1] * 1.2, body[2] * 1.2, body[3] * 1.2,
            { emissive = 0.25, roughness = 0.5 })
    glow_box(cx, top + 0.115, 1.2, 3.2, 0.04, 0.08, trim, 0.9)
    -- pillars
    for _, sx in ipairs({ -1.42, 1.42 }) do
        add_box(cx + sx, top + 1.78, 0.15, 0.36, 3.35, 1.15, body[1], body[2], body[3],
                { emissive = 0.22, roughness = 0.45, metallic = 0.28 })
        glow_box(cx + sx * 0.86, top + 1.78, 0.75, 0.09, 3.3, 0.10, trim, 0.85)
        add_box(cx + sx, top + 0.30, 0.15, 0.62, 0.35, 1.32, body[1] * 1.3, body[2] * 1.3, body[3] * 1.3,
                { emissive = 0.24, roughness = 0.45 })
        glow_box(cx + sx, top + 3.55, 0.72, 0.30, 0.42, 0.30, T.accent2, 1.1)
    end
    -- lintel + sweeping eaves
    add_box(cx, top + 3.62, 0.22, 4.3, 0.34, 1.3, body[1] * 1.15, body[2] * 1.15, body[3] * 1.15,
            { emissive = 0.24, roughness = 0.45, metallic = 0.25 })
    add_box(cx, top + 3.86, 0.30, 3.1, 0.20, 1.2, col_mul(body, 1.3)[1], col_mul(body, 1.3)[2], col_mul(body, 1.3)[3],
            { emissive = 0.26, roughness = 0.4 })
    glow_box(cx, top + 4.0, 0.8, 4.2, 0.08, 0.1, trim, 0.9)
    add_rot(cx - 2.48, top + 4.02, 0.28, 1.25, 0.2, 1.24, body[1] * 1.3, body[2] * 1.3, body[3] * 1.3, 0.36,
            { emissive = 0.24 })
    add_rot(cx + 2.48, top + 4.02, 0.28, 1.25, 0.2, 1.24, body[1] * 1.3, body[2] * 1.3, body[3] * 1.3, -0.36,
            { emissive = 0.24 })
    add_rot(cx - 3.02, top + 4.28, 0.28, 0.55, 0.12, 1.0, trim[1] * 0.8, trim[2] * 0.8, trim[3] * 0.8, 0.66,
            { emissive = 0.65 })
    add_rot(cx + 3.02, top + 4.28, 0.28, 0.55, 0.12, 1.0, trim[1] * 0.8, trim[2] * 0.8, trim[3] * 0.8, -0.66,
            { emissive = 0.65 })
    glow_box(cx, top + 4.22, 0.72, 0.34, 0.34, 0.3, T.accent2, 1.2)

    -- Dynamic portal ring + satellites + soft center glow.
    local rec = { x = cx, top = top, ring = {}, sats = {}, pulse = 0.0 }
    local cy = top + 1.72
    local segs = 14
    local ring_col = col_lerp(T.accent2, C_WHITE, 0.25)
    for i = 1, segs do
        local a = (i - 1) / segs * math.pi * 2.0
        local b = glow_rot(cx + math.cos(a) * 1.02, cy + math.sin(a) * 1.02, 0.58,
                           0.50, 0.11, 0.12, ring_col, 1.35, a + math.pi * 0.5)
        rec.ring[#rec.ring + 1] = { box = b, angle = a, radius = 1.02, len = 0.50 }
    end
    rec.disc = glow_rot(cx, cy, 0.36, 1.34, 1.34, 0.10, T.accent2, 0.42, math.pi * 0.25, { alpha = 0.18 })
    rec.disc2 = glow_box(cx, cy, 0.46, 0.46, 0.46, 0.14, C_WHITE, 1.0, { alpha = 0.7 })
    for i = 1, 3 do
        local b = glow_rot(cx, cy, 0.7, 0.18, 0.18, 0.14, trim, 1.3, math.pi * 0.25)
        rec.sats[#rec.sats + 1] = { box = b, angle = i * 2.09, radius = 1.46, speed = 0.9 }
    end
    return rec
end

local update_movers -- assigned below

local function build_stage_scene(stage)
    local T = stage.theme
    gfx.setup({
        clear = { T.sky[1][1] * 0.6, T.sky[1][2] * 0.6, T.sky[1][3] * 0.6 },
        dir = { -0.34, -0.86, -0.36 },
        dir_color = { 1.0, 0.84, 0.70 },
        dir_intensity = 0.78,
        exposure = 1.0,
        bloom = 0.36,
        ssr = 0.16,
        ibl = 0.36,
    })
    state.platforms = {}
    state.movers = {}
    state.spikes = {}
    state.pads = {}
    state.shards = {}
    state.wisps = {}
    state.checkpoints = {}
    state.checkpoints_total = #stage.checkpoints
    state.goal = nil
    state.moon = nil

    build_sky(stage)
    build_midground(stage)
    for _, data in ipairs(stage.platforms) do
        state.platforms[#state.platforms + 1] = build_platform(stage, data)
    end
    for _, m in ipairs(stage.movers) do
        state.movers[#state.movers + 1] = build_mover(stage, m)
    end
    for _, s in ipairs(stage.spikes) do
        state.spikes[#state.spikes + 1] = build_spike(stage, s)
    end
    for _, p in ipairs(stage.pads) do
        state.pads[#state.pads + 1] = build_pad(stage, p)
    end
    for i, s in ipairs(stage.shards) do
        state.shards[#state.shards + 1] = build_shard(stage, s, i)
    end
    for i, w in ipairs(stage.wisps) do
        state.wisps[#state.wisps + 1] = build_wisp(stage, w, i)
    end
    for i, c in ipairs(stage.checkpoints) do
        state.checkpoints[#state.checkpoints + 1] = build_checkpoint(stage, c, i)
    end
    state.goal = build_goal(stage)
    fx.init()
    update_movers(0.0, true)
end

-- ============================ player visuals ============================

local function pv_box(x, y, z, sx, sy, sz, r, g, b, opts)
    return add_box(x, y, z, sx, sy, sz, r, g, b, opts)
end

local function build_player_visuals()
    local pv = { parts = {} }
    local function part(name, box, sx, sy, sz, alpha)
        box._vx, box._vy, box._vz = sx, sy, sz
        local rec = { box = box, sx = sx, sy = sy, sz = sz, base_alpha = alpha or 1.0, cur_alpha = alpha or 1.0 }
        pv.parts[#pv.parts + 1] = rec
        pv[name] = rec
        return rec
    end
    local navy = { 0.045, 0.060, 0.16 }
    local navy_hi = { 0.085, 0.11, 0.27 }
    local cream = { 0.92, 0.78, 0.58 }
    local gold = { 0.95, 0.58, 0.20 }
    local coral = { 0.92, 0.24, 0.20 }
    local ink = { 0.028, 0.026, 0.060 }

    -- tail (behind body, trailing left / behind facing via offsets)
    part("tail1", pv_box(0, 0.45, -0.10, 0.34, 0.24, 0.34, navy_hi[1], navy_hi[2], navy_hi[3],
                         { emissive = 0.22, roughness = 0.5 }), 0.34, 0.24, 0.34)
    part("tail2", pv_box(0, 0.45, -0.10, 0.30, 0.24, 0.30, navy[1], navy[2], navy[3],
                         { emissive = 0.22, roughness = 0.5 }), 0.30, 0.24, 0.30)
    part("tail3", glow_box(0, 0.45, -0.10, 0.20, 0.26, 0.24, C_GOLD, 1.05, { base_mul = 0.55 }), 0.20, 0.26, 0.24)
    -- feet
    part("foot_l", pv_box(0, 0.0, 0.10, 0.20, 0.15, 0.30, ink[1], ink[2], ink[3],
                          { emissive = 0.15, roughness = 0.6 }), 0.20, 0.15, 0.30)
    part("foot_r", pv_box(0, 0.0, 0.10, 0.20, 0.15, 0.30, ink[1], ink[2], ink[3],
                          { emissive = 0.15, roughness = 0.6 }), 0.20, 0.15, 0.30)
    -- coat / body
    part("body", pv_box(0, 0.45, 0.0, 0.56, 0.52, 0.44, navy[1], navy[2], navy[3],
                        { emissive = 0.26, roughness = 0.5, metallic = 0.1 }), 0.56, 0.52, 0.44)
    part("belly", pv_box(0, 0.40, 0.22, 0.30, 0.30, 0.08, cream[1], cream[2], cream[3],
                         { emissive = 0.38, roughness = 0.55 }), 0.30, 0.30, 0.08)
    part("collar", pv_box(0, 0.66, 0.04, 0.62, 0.12, 0.48, coral[1], coral[2], coral[3],
                          { emissive = 0.5, roughness = 0.5 }), 0.62, 0.12, 0.48)
    -- scarf flying behind
    part("scarf1", pv_box(0, 0.66, 0.10, 0.34, 0.11, 0.34, coral[1], coral[2], coral[3],
                          { emissive = 0.45, roughness = 0.5 }), 0.34, 0.11, 0.34)
    part("scarf2", pv_box(0, 0.66, 0.08, 0.29, 0.10, 0.30, coral[1] * 1.1, coral[2] * 1.05, coral[3] * 0.95,
                          { emissive = 0.45, roughness = 0.5 }), 0.29, 0.10, 0.30)
    -- head + muzzle
    part("head", pv_box(0, 0.95, 0.10, 0.46, 0.40, 0.44, cream[1], cream[2], cream[3],
                        { emissive = 0.34, roughness = 0.55 }), 0.46, 0.40, 0.44)
    part("snout", pv_box(0, 0.89, 0.30, 0.22, 0.16, 0.14, cream[1] * 1.03, cream[2] * 1.02, cream[3],
                         { emissive = 0.4, roughness = 0.55 }), 0.22, 0.16, 0.14)
    part("nose", pv_box(0, 0.92, 0.38, 0.09, 0.07, 0.06, ink[1], ink[2], ink[3], { emissive = 0.1 }), 0.09, 0.07, 0.06)
    part("eye", pv_box(0, 0.99, 0.32, 0.075, 0.085, 0.05, ink[1], ink[2], ink[3], { emissive = 0.2 }), 0.075, 0.085, 0.05)
    -- fox ears
    part("ear1", pv_box(0, 1.22, 0.06, 0.20, 0.26, 0.20, navy_hi[1], navy_hi[2], navy_hi[3],
                        { emissive = 0.3, roughness = 0.5 }), 0.20, 0.26, 0.20)
    part("ear2", pv_box(0, 1.22, 0.02, 0.18, 0.23, 0.18, navy[1], navy[2], navy[3],
                        { emissive = 0.3, roughness = 0.5 }), 0.18, 0.23, 0.18)
    -- lantern + arm
    part("arm", pv_box(0, 0.58, 0.24, 0.24, 0.10, 0.14, navy_hi[1], navy_hi[2], navy_hi[3],
                       { emissive = 0.25, roughness = 0.5 }), 0.24, 0.10, 0.14)
    part("lantern", glow_box(0, 0.57, 0.40, 0.25, 0.31, 0.25, gold, 1.45, { base_mul = 0.55 }), 0.25, 0.31, 0.25)
    part("lantern_cap", pv_box(0, 0.75, 0.40, 0.31, 0.07, 0.31, ink[1], ink[2], ink[3],
                               { emissive = 0.2, roughness = 0.4 }), 0.31, 0.07, 0.31)
    part("lantern_base", pv_box(0, 0.39, 0.40, 0.29, 0.06, 0.29, ink[1], ink[2], ink[3],
                                { emissive = 0.2, roughness = 0.4 }), 0.29, 0.06, 0.29)
    -- paper kite glider (hidden until gliding)
    local kite_col = col_lerp(C_WARM, C_WHITE, 0.25)
    part("kite_l", glow_rot(0, 0.9, 0.0, 0.72, 0.10, 0.24, kite_col, 0.8, 0.42), 0.72, 0.10, 0.24, 0.9)
    part("kite_r", glow_rot(0, 0.9, 0.0, 0.72, 0.10, 0.24, kite_col, 0.8, -0.42), 0.72, 0.10, 0.24, 0.9)
    part("kite_c", glow_rot(0, 0.9, 0.0, 0.62, 0.12, 0.26, col_lerp(kite_col, C_CORAL, 0.25), 0.9, 0.0),
         0.62, 0.12, 0.26, 0.92)
    state.pv = pv
end

local function set_pv_alpha(alpha)
    local pv = state.pv
    if not pv then return end
    for _, rec in ipairs(pv.parts) do
        if math.abs(rec.cur_alpha - alpha) > 0.02 then
            rec.cur_alpha = alpha
            local b = rec.box
            moonlite.set_material(b.e, b.r, b.g, b.b, b.rough, b.metal, b.er, b.eg, b.eb, alpha)
        end
    end
end

-- ============================ movers / stage lifecycle ============================

update_movers = function(dt, snap)
    local t = state.stage_time or 0.0
    for _, m in ipairs(state.movers) do
        local ph = t * m.speed + m.phase
        local nc = m.cx + math.sin(ph) * m.dx_amp
        local nt = m.base_top + math.sin(ph) * m.dy_amp
        if snap then
            m.prev_cx, m.prev_top = nc, nt
            m.dx, m.dy = 0.0, 0.0
        else
            m.dx = nc - (m.prev_cx or nc)
            m.dy = nt - (m.prev_top or nt)
            m.prev_cx, m.prev_top = nc, nt
        end
        m.x0, m.x1, m.top = nc - m.half, nc + m.half, nt
        for _, part in ipairs(m.parts) do
            gfx.move(part.box, nc + part.ox, nt + part.oy, part.oz)
        end
    end
end

local function teardown_scene()
    fx.destroy()
    for _, b in ipairs(state.entities) do
        gfx.forget(b)
        pcall(moonlite.destroy, b.e)
    end
    state.entities = {}
    state.moon = nil
    state.clouds = {}
    state.motes = {}
    state.sky_lanterns = {}
    state.pv = nil
    state.goal = nil
    state.solids = {}
end

local function reset_player_state(x, y)
    local p = {
        x = x, y = y, vx = 0.0, vy = 0.0,
        on_ground = false, ground_ref = nil,
        coyote = 0.0, jump_buffer = 0.0, air_jumps = 1, air_dash = 1,
        dash_time = 0.0, dash_dir = 1.0, dash_cd = 0.0, dash_ghost_t = 0.0,
        invuln = 0.0, flash = 0.0, hearts = MAX_HEARTS,
        facing = 1.0, run_t = 0.0, gliding = false, jump_cut_ready = false,
        auto_hold = 0.0, respawn_lock = 0.0,
    }
    state.player = p
    return p
end

local function calc_stage_rank(stage, res)
    if res.shards >= SHARD_TOTAL and res.deaths == 0 and res.time <= stage.target_time + 8.0 then
        return "S"
    end
    if res.shards >= 6 and res.deaths <= 1 then
        return "A"
    end
    if res.shards >= 4 or res.deaths <= 2 then
        return "B"
    end
    return "C"
end

local function calc_final_rank()
    local shards = state.total_shards or 0
    local deaths = state.total_deaths or 0
    if shards >= 20 and deaths <= 1 then return "S" end
    if shards >= 16 and deaths <= 3 then return "A" end
    if shards >= 10 then return "B" end
    return "C"
end

local function load_stage(index, preview)
    teardown_scene()
    local stage = levels.get(index)
    state.stage_index = index
    state.stage = stage
    state.stage_time = 0.0
    state.stage_deaths = 0
    state.stage_shards = 0
    state.stage_wisps = 0
    state.stage_score_start = state.score or 0
    state.checkpoint_index = 0
    state.clear_timer = 0.0
    state.end_timer = 0.0
    state.slowmo = 0.0
    state.chroma = 0.0
    state.shake = 0.0
    state.goal_flash = 0.0
    state.banner = nil
    state.toast = nil
    state.prev_up = false
    state.title_cam_t = 0.0

    build_stage_scene(stage)
    state.solids = {}
    for _, p in ipairs(state.platforms) do state.solids[#state.solids + 1] = p end
    for _, m in ipairs(state.movers) do state.solids[#state.solids + 1] = m end
    build_player_visuals()

    local start_x = stage.start.x
    local start_y = stage.start.y
    if preview then
        start_x = math.min(stage.platforms[1].x1 - 1.5, stage.start.x + 4.0)
        start_y = stage.platforms[1].top + PH + 0.02
    end
    local p = reset_player_state(start_x, start_y)
    p.facing = 1.0
    state.cam.fx = start_x - 1.0
    state.cam.fy = start_y + 2.0
    state.cam_snap = true
    state.cam_snap_frame = true

    -- run post fx defaults for the theme
    moonlite.set_chromatic(0.0)
    moonlite.set_shockwave_fx(0.5, 0.5, 0.0, 0.0)
    if preview then
        state.banner = nil
    end
end

local function begin_stage(index)
    load_stage(index, false)
    local stage = state.stage
    local T = stage.theme
    state.mode = "playing"
    state.paused = false
    state.banner = { title = stage_title(stage), sub = stage_subtitle(stage), color = T.trim, t = 0.0, life = 2.3 }
    if state.is_web then
        moonlite.log("[stage] " .. tostring(index))
    end
    sfx("stage")
end

local function start_run()
    state.score = 0
    state.total_shards = 0
    state.total_deaths = 0
    state.total_wisps = 0
    state.total_time = 0.0
    state.stage_results = {}
    state.final_result = nil
    state.test_done = false
    begin_stage(1)
end

local function conclude_victory()
    if state.mode == "victory" then return end
    state.mode = "victory"
    state.end_timer = 0.0
    local rank = calc_final_rank()
    state.final_result = {
        rank = rank,
        score = state.score or 0,
        shards = state.total_shards or 0,
        deaths = state.total_deaths or 0,
        wisps = state.total_wisps or 0,
        time = state.total_time or 0.0,
    }
    sfx("victory")
    fx.add_ring(state.goal.x, state.goal.top + 1.8, 0.4, 4.2, state.stage.theme.trim, { life = 0.9, thick = 0.14, segs = 22 })
    fx.add_ring(state.goal.x, state.goal.top + 1.8, 0.2, 3.0, state.stage.theme.accent2, { life = 0.7, thick = 0.10, segs = 18, delay = 0.12 })
    fx.burst(state.goal.x, state.goal.top + 2.0, 26, state.stage.theme.trim, { speed = 6.2, up = 3.0, life = 0.9 })
    add_chroma(0.5)
    test.pass(string.format("rank=%s score=%d shards=%d/%d time=%.1fs deaths=%d",
        rank, state.final_result.score, state.final_result.shards, levels.COUNT * SHARD_TOTAL,
        state.final_result.time, state.final_result.deaths))
end

local function finish_stage()
    if state.mode ~= "playing" then return end
    local stage = state.stage
    local result = {
        time = state.stage_time,
        shards = state.stage_shards,
        deaths = state.stage_deaths,
        wisps = state.stage_wisps,
        score = (state.score or 0) - state.stage_score_start,
    }
    result.rank = calc_stage_rank(stage, result)
    state.stage_results[state.stage_index] = result
    state.total_shards = (state.total_shards or 0) + state.stage_shards
    state.total_deaths = (state.total_deaths or 0) + state.stage_deaths
    state.total_wisps = (state.total_wisps or 0) + state.stage_wisps
    state.total_time = (state.total_time or 0.0) + state.stage_time
    state.mode = "clear"
    state.clear_timer = 0.0
    state.goal_flash = 1.0
    state.last_result = result
    local p = state.player
    p.vx = 0.0
    p.vy = 0.0
    p.dash_time = 0.0
    p.dash_cd = 0.0
    local T = stage.theme
    local g = state.goal
    fx.add_ring(g.x, g.top + 1.7, 0.35, 3.4, T.trim, { life = 0.65, thick = 0.12, segs = 20 })
    fx.add_ring(g.x, g.top + 1.7, 0.2, 2.2, T.accent2, { life = 0.5, thick = 0.09, segs = 16, delay = 0.06 })
    fx.burst(g.x, g.top + 1.8, 22, T.trim, { speed = 5.2, up = 2.6, life = 0.85 })
    add_chroma(0.4)
    add_shake(0.12)
    sfx("clear")
end

local function confirm_clear()
    if state.mode ~= "clear" then return end
    if state.stage_index < levels.COUNT then
        begin_stage(state.stage_index + 1)
    else
        conclude_victory()
    end
end

-- ---- gameplay events ----

local function respawn_at_checkpoint(count_death, silent)
    local p = state.player
    local stage = state.stage
    -- world-space dissolve at the old spot
    fx.burst(p.x, p.y, 16, C_CORAL, { speed = 4.6, up = 1.4, life = 0.55 })
    fx.add_ring(p.x, p.y, 0.2, 1.35, C_CORAL, { life = 0.38, thick = 0.085, segs = 16 })

    local sx, sy
    if state.checkpoint_index > 0 and state.checkpoints[state.checkpoint_index] then
        local cp = state.checkpoints[state.checkpoint_index]
        sx = cp.x
        sy = cp.top + PH + 0.05
    else
        sx = stage.start.x
        sy = stage.start.y + 0.04
    end
    if count_death then
        state.stage_deaths = (state.stage_deaths or 0) + 1
    end
    local hearts = MAX_HEARTS
    p = reset_player_state(sx, sy)
    p.hearts = hearts
    p.invuln = 1.5
    p.facing = 1.0
    p.auto_hold = 0.0
    state.cam_snap = true
    fx.burst(sx, sy, 18, C_WARM, { speed = 3.8, up = 1.8, life = 0.55 })
    fx.add_ring(sx, sy, 0.2, 1.3, C_WARM, { life = 0.36, thick = 0.085, segs = 16 })
    add_chroma(0.5)
    add_shake(0.2)
    if not silent then
        sfx("respawn")
    end
end

local function hurt_player(amount, src_x)
    local p = state.player
    if state.mode ~= "playing" or p.invuln > 0 or p.dash_time > 0 then return end
    p.hearts -= amount
    p.invuln = 1.35
    p.flash = 0.26
    add_chroma(0.55)
    add_shake(0.28)
    sfx("hurt")
    fx.burst(p.x, p.y, 14, C_CORAL, { speed = 4.8, up = 1.6, life = 0.5 })
    fx.add_ring(p.x, p.y, 0.2, 1.25, C_CORAL, { life = 0.32, thick = 0.09, segs = 16 })
    fx.add_popup(p.x, p.y + 0.95, "-1", C_CORAL, 1.1)
    local dir = (p.x >= (src_x or p.x)) and 1.0 or -1.0
    p.vx = dir * 6.2
    p.vy = 6.4
    p.on_ground = false
    p.ground_ref = nil
    p.coyote = 0.0
    p.dash_time = 0.0
    p.air_jumps = math.max(p.air_jumps, 1)
    p.jump_cut_ready = false
    if p.hearts <= 0 then
        p.hearts = 0
        add_chroma(0.9)
        add_shake(0.38)
        fx.burst(p.x, p.y, 28, C_WARM, { speed = 6.2, up = 2.2, life = 0.7 })
        fx.add_ring(p.x, p.y, 0.25, 2.1, C_WARM, { life = 0.45, thick = 0.11, segs = 18 })
        fx.add_popup(p.x, p.y + 1.15, tr("popup.light_shattered"), C_WARM, 1.2)
        respawn_at_checkpoint(true, true)
    end
end

local function bounce_pad(pad)
    local p = state.player
    if pad.cd > 0 then return end
    pad.cd = 0.25
    pad.bounce = 0.26
    p.y = pad.top + PH + 0.14
    p.vy = pad.power
    p.on_ground = false
    p.ground_ref = nil
    p.air_jumps = 1
    p.air_dash = 1
    p.coyote = 0.0
    p.jump_buffer = 0.0
    p.auto_hold = 0.0
    p.jump_cut_ready = false
    p.gliding = false
    fx.add_ring(pad.x, pad.top + 0.28, 0.18, 1.15, C_WARM, { life = 0.34, thick = 0.085, segs = 16, sy = 0.55 })
    fx.burst(pad.x, pad.top + 0.4, 10, C_WARM, { speed = 3.2, up = 2.6, life = 0.45 })
    fx.add_popup(pad.x, pad.top + 1.5, tr("popup.boost"), C_WARM, 0.95)
    add_shake(0.10)
    sfx("pad")
end

local function collect_shard(s, idx)
    if s.taken then return end
    s.taken = true
    gfx.park(s.outer)
    gfx.park(s.core)
    state.stage_shards += 1
    state.score += 150
    local c = C_GOLD
    fx.burst(s.x, s.y, 10, c, { speed = 3.2, up = 1.3, life = 0.5 })
    fx.add_ring(s.x, s.y, 0.18, 0.82, c, { life = 0.26, thick = 0.06, segs = 14, alpha = 0.8 })
    fx.add_popup(s.x, s.y + 0.55, "+150", c, 1.0)
    sfx("shard")
    if state.stage_shards >= SHARD_TOTAL then
        state.score += 800
        fx.add_popup(s.x, s.y + 1.25, tr("popup.sigil"), C_GOLD, 1.12)
        fx.add_ring(s.x, s.y, 0.2, 2.0, C_GOLD, { life = 0.6, thick = 0.1, segs = 18 })
        fx.burst(s.x, s.y, 18, C_GOLD, { speed = 5.0, up = 2.0, life = 0.75 })
        state.toast = { text = tr("toast.all_shards"), t = 0.0, life = 2.2, color = C_GOLD }
        add_chroma(0.28)
        sfx("shard_all")
    end
end

local function activate_checkpoint(cp)
    cp.active = true
    state.checkpoint_index = cp.index
    set_glow_color(cp.glow, C_GOLD, 1.65)
    set_glow_color(cp.halo, C_GOLD, 0.65, 0.5)
    cp.pulse = 0.8
    fx.add_ring(cp.x, cp.top + 1.9, 0.25, 1.65, C_GOLD, { life = 0.5, thick = 0.1, segs = 18 })
    fx.burst(cp.x, cp.top + 1.9, 16, C_GOLD, { speed = 3.6, up = 2.4, life = 0.65 })
    fx.add_popup(cp.x, cp.top + 2.85, tr("popup.lantern_lit"), C_GOLD, 1.0)
    state.toast = { text = tr("toast.checkpoint"), t = 0.0, life = 1.8, color = C_GOLD }
    state.score += 100
    add_chroma(0.18)
    sfx("checkpoint")
end

local function banish_wisp(w)
    if not w.alive then return end
    w.alive = false
    for _, b in ipairs(w.boxes) do gfx.park(b) end
    state.stage_wisps += 1
    state.score += 250
    fx.burst(w.x, w.y, 18, C_VIOLET, { speed = 5.0, up = 1.2, life = 0.55 })
    fx.burst(w.x, w.y, 8, C_WHITE, { speed = 3.0, up = 0.6, life = 0.35 })
    fx.add_ring(w.x, w.y, 0.2, 1.7, C_VIOLET, { life = 0.4, thick = 0.095, segs = 18 })
    fx.add_popup(w.x, w.y + 0.9, tr("popup.banished"), C_VIOLET, 1.05)
    add_chroma(0.32)
    add_shake(0.16)
    state.slowmo = 0.18
    sfx("banish")
end

-- ============================ player physics / autopilot ============================

local function solid_support_at(x, feet, min_top, max_top)
    local best = nil
    for _, pl in ipairs(state.solids) do
        if x >= pl.x0 - 0.12 and x <= pl.x1 + 0.12 and pl.top >= min_top and pl.top <= max_top then
            if not best or pl.top > best then best = pl.top end
        end
    end
    return best
end

local function autopilot_controls(dt)
    local p = state.player
    local ctl = { move = 1.0, jump_pressed = false, jump_held = false, dash_pressed = false }
    local feet = p.y - PH
    local lead = math.max(0.0, p.vx) * 0.05

    local wall_ahead = false
    for _, pl in ipairs(state.solids) do
        if pl.x0 > p.x + PW - 0.05 and pl.x0 < p.x + PW + 0.62 then
            if pl.top > feet + 0.28 and pl.top < feet + 2.7 then
                wall_ahead = true
            end
        end
    end
    local spike_ahead = false
    for _, s in ipairs(state.spikes) do
        if s.x0 > p.x - 0.25 and s.x0 < p.x + 2.35 and math.abs(feet - s.top) < 0.85 then
            spike_ahead = true
        end
    end
    local wisp_near = false
    for _, w in ipairs(state.wisps) do
        if w.alive then
            local dx = w.x - p.x
            local dy = w.y - p.y
            if dx > 0.15 and dx < 2.05 and math.abs(dy) < 1.05 then
                wisp_near = true
            end
        end
    end
    local edge_ahead = false
    if p.on_ground and p.ground_ref then
        local gr = p.ground_ref
        if p.x + lead + PW * 0.95 >= gr.x1 then
            edge_ahead = true
        end
    end

    if p.on_ground then
        if edge_ahead or spike_ahead or wall_ahead then
            ctl.jump_pressed = true
            p.auto_hold = 0.25
        end
    end
    if (p.auto_hold or 0.0) > 0.0 then
        p.auto_hold -= dt
        ctl.jump_held = true
        if p.on_ground and not ctl.jump_pressed then p.auto_hold = 0.0 end
    end

    if not p.on_ground and state.mode == "playing" then
        local landing = solid_support_at(p.x + math.max(0.9, p.vx * 0.22), feet, feet - 4.6, feet + 0.35)
        local spike_path = false
        for _, s in ipairs(state.spikes) do
            if s.x0 > p.x - 0.35 and s.x0 < p.x + 2.7 and s.top > feet - 2.2 and s.top < feet + 1.0 then
                spike_path = true
            end
        end
        if p.air_jumps > 0 and not ctl.jump_pressed and p.vy < 1.1 then
            if landing == nil or spike_path then
                ctl.jump_pressed = true
                p.auto_hold = 0.22
            elseif wall_ahead and p.vy < 0.2 then
                ctl.jump_pressed = true
                p.auto_hold = 0.22
            end
        end
        if ctl.jump_pressed and not p.on_ground then
            p.auto_hold = math.max(p.auto_hold or 0.0, 0.22)
            ctl.jump_held = true
        end
        if p.air_jumps <= 0 and p.vy < -0.6 then
            -- Glide only over open air; release the kite when a landing platform is underfoot.
            local below1 = solid_support_at(p.x + 0.5, feet, feet - 10.0, feet + 0.05)
            local below2 = solid_support_at(p.x + 1.1, feet, feet - 10.0, feet + 0.05)
            if below1 == nil and below2 == nil and not spike_path then
                ctl.jump_held = true
            end
        end
        if wisp_near and not ctl.jump_pressed and p.dash_cd <= 0 and p.dash_time <= 0 and p.air_dash > 0 then
            ctl.dash_pressed = true
        end
        -- Rescue dash over a pit once the double jump is gone.
        if p.air_jumps == 0 and p.air_dash > 0 and p.dash_cd <= 0 and p.dash_time <= 0 and p.vy < -2.2 then
            local below = solid_support_at(p.x + 0.35, feet, -1000.0, feet + 0.05)
            if below == nil then
                ctl.dash_pressed = true
            end
        end
    else
        if p.on_ground and wisp_near and not ctl.jump_pressed and p.dash_cd <= 0 and p.dash_time <= 0 then
            ctl.dash_pressed = true
        end
    end
    return ctl
end

local function manual_controls(inp)
    local up_held = (inp.move_y or 0.0) > 0.5
    local jump_btn_down = input.down(inp, input.JUMP)
    local jump_down = jump_btn_down or up_held
    local jump_pressed = input.pressed(inp, input.JUMP) or (up_held and not state.prev_up)
    state.prev_up = up_held
    local dash_pressed = input.pressed(inp, input.ABILITY) or input.pressed(inp, input.SECONDARY)
        or input.pressed(inp, input.PRIMARY)
    return {
        move = input.axis_x(inp),
        jump_pressed = jump_pressed,
        jump_held = jump_down,
        dash_pressed = dash_pressed,
    }
end

local function step_player(ctl, dt)
    local p = state.player
    p.invuln = math.max(0.0, p.invuln - dt)
    p.flash = math.max(0.0, p.flash - dt)
    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.respawn_lock = math.max(0.0, p.respawn_lock - dt)

    -- Ride moving platforms before resolving this frame's input.
    if p.on_ground and p.ground_ref and p.ground_ref.kind == "mover" then
        local m = p.ground_ref
        p.x += m.dx
        p.y += m.dy
    end

    local move = ctl.move or 0.0
    if math.abs(move) > 0.25 then
        p.facing = move > 0 and 1.0 or -1.0
    end

    -- Dash start.
    if ctl.dash_pressed and p.dash_time <= 0.0 and p.dash_cd <= 0.0 and (p.on_ground or p.air_dash > 0) then
        local d = (math.abs(move) > 0.25) and (move > 0 and 1.0 or -1.0) or p.facing
        p.dash_dir = d
        p.facing = d
        p.dash_time = DASH_TIME
        p.dash_cd = DASH_CD
        p.air_dash = p.on_ground and 1 or (p.air_dash - 1)
        p.invuln = math.max(p.invuln, DASH_TIME + 0.08)
        p.dash_ghost_t = 0.0
        p.jump_cut_ready = false
        p.gliding = false
        fx.add_ring(p.x, p.y, 0.15, 0.85, C_WARM, { life = 0.24, thick = 0.075, segs = 14 })
        fx.burst(p.x, p.y, 7, C_WARM, { speed = 2.8, up = 0.4, life = 0.3 })
        add_shake(0.06)
        sfx("dash")
    end

    if ctl.jump_pressed then
        p.jump_buffer = JUMP_BUFFER
    end
    if p.jump_buffer > 0.0 then
        p.jump_buffer -= dt
    end

    local was_ground = p.on_ground
    local gliding = false

    if p.dash_time > 0.0 then
        p.dash_time -= dt
        p.vx = p.dash_dir * DASH_SPEED
        p.vy = 0.0
        p.gliding = false
        p.dash_ghost_t -= dt
        if p.dash_ghost_t <= 0.0 then
            p.dash_ghost_t = 0.045
            fx.add_ghost(p.x, p.y, p.facing, col_lerp(C_WARM, C_WHITE, 0.25), { life = 0.24, alpha = 0.42 })
            fx.dash_streak(p.x, p.y, p.facing, C_WARM)
        end
        if p.dash_time <= 0.0 then
            p.vx = p.dash_dir * RUN_SPEED * 0.92
            p.dash_time = 0.0
        end
    else
        local target = 0.0
        local accel = DECEL
        if math.abs(move) > 0.1 then
            target = move * RUN_SPEED
            accel = p.on_ground and ACCEL or AIR_ACCEL
        else
            accel = p.on_ground and DECEL or AIR_DRAG
        end
        p.vx = mathx.approach(p.vx, target, accel * dt)

        -- Jump buffering + coyote + double jump.
        if p.jump_buffer > 0.0 then
            if p.on_ground or p.coyote > 0.0 then
                p.vy = JUMP_V
                p.on_ground = false
                p.ground_ref = nil
                p.coyote = 0.0
                p.jump_buffer = 0.0
                p.jump_cut_ready = true
                p.air_jumps = math.max(p.air_jumps, 1)
                fx.add_ring(p.x, p.y - PH + 0.05, 0.15, 0.62, C_WARM, { life = 0.22, thick = 0.06, segs = 12, sy = 0.38 })
                sfx("jump")
            elseif p.air_jumps > 0 then
                p.air_jumps -= 1
                p.vy = DOUBLE_V
                p.jump_buffer = 0.0
                p.jump_cut_ready = true
                p.gliding = false
                fx.add_ring(p.x, p.y - 0.15, 0.14, 0.88, C_WARM, { life = 0.28, thick = 0.075, segs = 14, sy = 0.9 })
                fx.burst(p.x, p.y - 0.25, 8, C_WARM, { speed = 2.4, up = 0.9, life = 0.38, gravity = 5.0 })
                sfx("double")
            end
        end

        gliding = (not p.on_ground) and ctl.jump_held and p.air_jumps <= 0 and p.vy < -0.5
        p.gliding = gliding
        if gliding then
            p.vy -= GRAVITY * 0.75 * dt
            if p.vy < -GLIDE_FALL then
                p.vy = -GLIDE_FALL
            end
        else
            p.vy = math.max(p.vy - GRAVITY * dt, -MAX_FALL)
        end
        if gliding and math.random and (math.floor(state.visual_time * 60.0) % 7 == 0) then
            if (p.glide_emit or 0.0) <= 0.0 then
                p.glide_emit = 0.09
                fx.spark(p.x - p.facing * 0.35 + (hash01(state.visual_time * 3.1) - 0.5) * 0.4, p.y + 0.35, 0.18,
                        -p.facing * 0.8, -0.4, C_WARM, { life = 0.35, sx = 0.08, sy = 0.08, gravity = 0.0, em = 1.8 })
            end
        end
        p.glide_emit = math.max(0.0, (p.glide_emit or 0.0) - dt)

        if p.jump_cut_ready and not ctl.jump_held and p.vy > 4.2 then
            p.vy *= 0.55
            p.jump_cut_ready = false
        end
        if p.vy <= 0.0 then
            p.jump_cut_ready = false
        end
    end

    -- Horizontal collision against solid bodies.
    local feet = p.y - PH
    local head = p.y + PH
    local nx = p.x + p.vx * dt
    if p.vx ~= 0.0 then
        for _, pl in ipairs(state.solids) do
            local body_bottom = pl.top - pl.thick
            if head > body_bottom + 0.001 and feet < pl.top - 0.025 then
                if p.vx > 0.0 and p.x + PW <= pl.x0 + 0.02 and nx + PW > pl.x0 then
                    nx = pl.x0 - PW
                    p.vx = 0.0
                elseif p.vx < 0.0 and p.x - PW >= pl.x1 - 0.02 and nx - PW < pl.x1 then
                    nx = pl.x1 + PW
                    p.vx = 0.0
                end
            end
        end
    end
    p.x = nx

    -- Vertical collision.
    local prev_bottom = p.y - PH
    local prev_head = p.y + PH
    local ny = p.y + p.vy * dt
    p.on_ground = false
    local landed_ref = nil
    local best_top = -1e9
    if p.vy <= 0.0 then
        local new_bottom = ny - PH
        for _, pl in ipairs(state.solids) do
            if p.x + PW > pl.x0 + 0.03 and p.x - PW < pl.x1 - 0.03 then
                local top = pl.top
                if prev_bottom >= top - 0.09 and new_bottom <= top + 0.001 and top > best_top then
                    best_top = top
                    landed_ref = pl
                end
            end
        end
        if landed_ref then
            ny = best_top + PH
            p.on_ground = true
            p.ground_ref = landed_ref
            if p.vy < -4.5 then
                local impact = -p.vy
                fx.add_ring(p.x, best_top + 0.06, 0.15, 0.5 + impact * 0.035, C_WARM,
                            { life = 0.22, thick = 0.06, segs = 12, sy = 0.35, alpha = 0.62 })
                if impact > 9.0 then
                    fx.burst(p.x, best_top + 0.08, 5, C_WARM, { speed = 2.0, up = 0.7, gravity = 7.0, life = 0.32 })
                    add_shake(0.045)
                    sfx("land")
                end
            end
            p.vy = 0.0
            p.air_jumps = 1
            p.air_dash = 1
            p.gliding = false
            p.jump_cut_ready = false
        else
            p.ground_ref = nil
        end
    else
        local new_head = ny + PH
        for _, pl in ipairs(state.solids) do
            local body_bottom = pl.top - pl.thick
            if p.x + PW > pl.x0 + 0.04 and p.x - PW < pl.x1 - 0.04 then
                if prev_head <= body_bottom + 0.02 and new_head >= body_bottom then
                    ny = body_bottom - PH
                    p.vy = 0.0
                    break
                end
            end
        end
    end
    p.y = ny

    if p.on_ground then
        p.coyote = COYOTE_TIME
    else
        if was_ground and p.vy <= 0.0 then
            p.coyote = COYOTE_TIME
        else
            p.coyote = math.max(0.0, p.coyote - dt)
        end
    end
end

local function update_wisp_kinematics()
    local t = state.stage_time
    for _, w in ipairs(state.wisps) do
        if w.alive then
            local mid = (w.x0 + w.x1) * 0.5
            local half = (w.x1 - w.x0) * 0.5
            w.x = mid + math.cos(t * w.speed + w.phase) * half
            w.y = w.base_y + math.sin(t * 2.1 + w.phase * 1.7) * 0.24
        end
    end
end

local function update_interactions(dt)
    local p = state.player
    local feet = p.y - PH
    local head = p.y + PH

    for _, pad in ipairs(state.pads) do
        pad.cd = math.max(0.0, pad.cd - dt)
        pad.bounce = math.max(0.0, pad.bounce - dt)
        if p.dash_time <= 0.0 and math.abs(p.x - pad.x) < 0.55 and p.vy <= 0.8 then
            if feet <= pad.top + 0.20 and feet >= pad.top - 0.28 then
                bounce_pad(pad)
            end
        end
    end

    for i, s in ipairs(state.shards) do
        if not s.taken then
            local dx = p.x - s.x
            local dy = p.y - s.y
            if dx * dx + dy * dy < 1.2 * 1.2 then
                collect_shard(s, i)
            end
        end
    end

    for _, cp in ipairs(state.checkpoints) do
        if not cp.active then
            if math.abs(p.x - cp.x) < 0.88 and feet > cp.top - 0.35 and feet < cp.top + 1.9 then
                activate_checkpoint(cp)
            end
        end
    end

    for _, s in ipairs(state.spikes) do
        if p.x + PW > s.x0 + 0.02 and p.x - PW < s.x1 - 0.02 and feet < s.top + 0.32 and head > s.top then
            if p.invuln <= 0 then
                hurt_player(1, (s.x0 + s.x1) * 0.5)
            end
        end
    end

    for _, w in ipairs(state.wisps) do
        if w.alive then
            local cx = mathx.clamp(w.x, p.x - PW, p.x + PW)
            local cy = mathx.clamp(w.y, p.y - PH, p.y + PH)
            local dx = w.x - cx
            local dy = w.y - cy
            if dx * dx + dy * dy <= 0.54 * 0.54 then
                if p.dash_time > 0.0 then
                    banish_wisp(w)
                elseif p.invuln <= 0.0 then
                    hurt_player(1, w.x)
                end
            end
        end
    end

    -- Goal gate check.
    local g = state.goal
    if g and state.mode == "playing" then
        if math.abs(p.x - g.x) < 0.95 and feet >= g.top - 0.25 and feet <= g.top + 2.6 then
            finish_stage()
        end
    end
end

-- ============================ visual updates ============================

local function update_moon_visual(vtime)
    local m = state.moon
    local stage = state.stage
    local cam = state.cam
    if not m or not stage then return end
    local mx = cam.fx + 4.0 + stage.moon.x * 0.08
    local my = stage.moon.y * 0.72 - 1.2 + cam.fy * 0.18
    local qzz, qw = qz(math.pi * 0.25)
    for _, b in ipairs(m.body) do
        gfx.move_q(b.box, mx + b.ox, my + b.oy, b.oz, 0.0, 0.0, qzz, qw)
    end
    local spin = vtime * 0.06
    for _, r in ipairs(m.ring) do
        local a = r.angle + spin
        local qzr, qwr = qz(a + math.pi * 0.5)
        gfx.move_q(r.box, mx + math.cos(a) * r.radius, my + math.sin(a) * r.radius, r.z, 0.0, 0.0, qzr, qwr)
    end
    for _, s in ipairs(m.sats) do
        local a = s.angle + vtime * s.speed
        gfx.move_q(s.box, mx + math.cos(a) * s.radius, my + math.sin(a) * s.radius, s.z, 0.0, 0.0, qzz, qw)
    end
end

local function update_sky_visuals(dt, vtime)
    local cam = state.cam
    local stage = state.stage
    if not stage then return end
    local span_x = stage.length + 96.0
    for _, c in ipairs(state.clouds) do
        c.x += c.speed * dt
        if c.x < cam.fx - 48.0 then c.x += span_x end
        gfx.move(c.b1, c.x, c.y, c.z)
        gfx.move(c.b2, c.x - c.w * 0.20, c.y + c.h * 0.85, c.z + 0.1)
        gfx.move(c.b3, c.x + c.w * 0.22, c.y + c.h * 0.55, c.z + 0.15)
    end
    local bottom = cam.fy - 5.5
    local span_y = 18.0
    for _, l in ipairs(state.sky_lanterns) do
        l.y += l.speed * dt
        if l.y < bottom - 1.5 then l.y += span_y + 3.0 end
        if l.y > bottom + span_y + 1.5 then l.y -= span_y + 3.0 end
        if l.x < cam.fx - 17.0 then l.x += 34.0 elseif l.x > cam.fx + 17.0 then l.x -= 34.0 end
        local sway = math.sin(vtime * 0.65 + l.phase) * l.sway
        local lx = l.x + sway
        gfx.move_q(l.core, lx, l.y, l.z, 0.0, 0.0, 0.0, 1.0)
        gfx.move_q(l.cap_top, lx, l.y + l.size * 0.80, l.z, 0.0, 0.0, 0.0, 1.0)
        gfx.move_q(l.cap_bot, lx, l.y - l.size * 0.78, l.z, 0.0, 0.0, 0.0, 1.0)
    end
    for _, m in ipairs(state.motes) do
        local wx = cam.fx + ((m.ox + vtime * m.drift + 15.0) % 30.0) - 15.0
        local wy = cam.fy + ((m.oy - vtime * m.fall + 6.0) % 16.0) - 6.0
        local roll = m.petal and (vtime * 1.8 + m.phase) or (vtime * 0.7 + m.phase)
        local qzm, qwm = qz(roll)
        gfx.move_q(m.box, wx, wy, m.z, 0.0, 0.0, qzm, qwm)
    end
end

local function update_shards_visual(vtime)
    for _, s in ipairs(state.shards) do
        if not s.taken then
            local y = s.base_y + math.sin(vtime * 2.3 + s.phase) * 0.14
            s.y = y
            local qzo, qwo = qz(vtime * 1.7 + s.phase)
            gfx.move_q(s.outer, s.x, y, 0.35, 0.0, 0.0, qzo, qwo)
            local qzc, qwc = qz(-vtime * 2.35 + s.phase * 1.6 + math.pi * 0.25)
            gfx.move_q(s.core, s.x, y, 0.48, 0.0, 0.0, qzc, qwc)
        end
    end
end

local function update_wisps_visual(vtime)
    for i, w in ipairs(state.wisps) do
        if w.alive then
            local rot = vtime * 1.35
            local qzs, qws = qz(rot + math.pi * 0.25)
            gfx.move_q(w.shell, w.x, w.y, 0.25, 0.0, 0.0, qzs, qws)
            local qzc, qwc = qz(-rot * 1.55 + math.pi * 0.25)
            gfx.move_q(w.core, w.x, w.y, 0.52, 0.0, 0.0, qzc, qwc)
            local a1 = vtime * 2.9 + i * 1.3
            local qz1, qw1 = qz(a1 * 1.7)
            gfx.move_q(w.orb1, w.x + math.cos(a1) * 0.58, w.y + math.sin(a1) * 0.46, 0.42, 0.0, 0.0, qz1, qw1)
            local a2 = -vtime * 2.5 + i * 0.7
            local qz2, qw2 = qz(a2 * 1.3)
            gfx.move_q(w.orb2, w.x + math.cos(a2) * 0.52, w.y + math.sin(a2) * 0.52, 0.42, 0.0, 0.0, qz2, qw2)
        end
    end
end

local function update_pads_visual(vtime)
    for i, pad in ipairs(state.pads) do
        local b = pad.bounce > 0.0 and (pad.bounce / 0.26) or 0.0
        local lift = math.sin(mathx.clamp(b, 0.0, 1.0) * math.pi) * 0.15
        local idle = math.sin(vtime * 3.2 + i) * 0.012
        gfx.move(pad.leaf, pad.x, pad.top + 0.23 + lift + idle, 0.35)
        scale_box(pad.leaf, 0.78, 0.13 + lift * 1.1, 0.95)
        gfx.move(pad.core, pad.x, pad.top + 0.305 + lift * 1.05 + idle, 0.35)
        scale_box(pad.core, 0.32, 0.08 + lift * 0.7, 0.5)
        set_glow_color(pad.leaf, C_WARM, 1.05 + lift * 2.6 + 0.08 * math.sin(vtime * 4.0 + i))
    end
end

local function update_checkpoint_visuals(vtime)
    for _, cp in ipairs(state.checkpoints) do
        if cp.active then
            local em = 1.55 + 0.25 * math.sin(vtime * 4.2 + cp.index)
            set_glow_color(cp.glow, C_GOLD, em)
            set_glow_color(cp.halo, C_GOLD, 0.55 + 0.16 * math.sin(vtime * 4.2 + cp.index), 0.5)
        else
            local em = 0.42 + 0.10 * math.sin(vtime * 2.2 + cp.index)
            set_glow_color(cp.glow, { 0.30, 0.50, 0.80 }, em)
        end
        local qzh, qwh = qz(vtime * 0.45 + cp.index * 0.7 + math.pi * 0.25)
        gfx.move_q(cp.halo, cp.x, cp.top + 1.93, 0.42, 0.0, 0.0, qzh, qwh)
    end
end

local function update_goal_visual(vtime)
    local g = state.goal
    if not g then return end
    local cy = g.top + 1.72
    local spin = vtime * 0.55 + (g.pulse or 0.0) * 1.5
    for _, r in ipairs(g.ring) do
        local a = r.angle + spin
        local qzr, qwr = qz(a + math.pi * 0.5)
        gfx.move_q(r.box, g.x + math.cos(a) * r.radius, cy + math.sin(a) * r.radius, 0.58, 0.0, 0.0, qzr, qwr)
    end
    local pulse = 1.0 + 0.04 * math.sin(vtime * 2.2)
    local qzd, qwd = qz(vtime * 0.35 + math.pi * 0.25)
    gfx.move_q(g.disc, g.x, cy, 0.36, 0.0, 0.0, qzd, qwd)
    scale_box(g.disc, 1.34 * pulse, 1.34 * pulse, 0.10)
    local qzd2, qwd2 = qz(-vtime * 0.85 + math.pi * 0.25)
    gfx.move_q(g.disc2, g.x, cy, 0.46, 0.0, 0.0, qzd2, qwd2)
    for i, s in ipairs(g.sats) do
        local a = s.angle + vtime * s.speed
        local qzs, qws = qz(a * 1.7 + math.pi * 0.25)
        gfx.move_q(s.box, g.x + math.cos(a) * s.radius, cy + math.sin(a) * s.radius, 0.7, 0.0, 0.0, qzs, qws)
    end
end

local function update_player_visuals(dt, vtime)
    local p = state.player
    local pv = state.pv
    if not p or not pv then return end
    local dir = p.facing >= 0 and 1.0 or -1.0
    local moving = math.abs(p.vx) > 0.6
    local grounded = p.on_ground or state.mode == "title"
    local celebrate = (state.mode == "clear" or state.mode == "victory")
    local run_t = p.run_t or 0.0
    local bob = 0.0
    local stride = 0.0
    if celebrate then
        local t = vtime * 6.0
        bob = math.abs(math.sin(t)) * 0.16
        stride = math.sin(t) * 0.12
    elseif grounded and moving then
        run_t = run_t + dt * (6.5 + math.abs(p.vx) * 1.0)
        p.run_t = run_t
        bob = math.abs(math.sin(run_t)) * 0.07
        stride = math.sin(run_t) * 0.24
    else
        bob = 0.02 + math.sin(vtime * 2.3) * 0.018
    end
    local airborne = (not grounded) and not celebrate
    local gliding = p.gliding and airborne and not celebrate
    local dashing = p.dash_time > 0.0
    local lean = 0.0
    if dashing then
        lean = -0.34
    elseif airborne then
        lean = mathx.clamp(-p.vy * 0.015 + p.vx * 0.008, -0.16, 0.20)
    elseif moving then
        lean = -mathx.clamp(math.abs(p.vx) * 0.018, 0.03, 0.14)
    end
    if celebrate then lean = 0.12 end
    local sx, sy = 1.0, 1.0
    if dashing then
        sx, sy = 1.18, 0.86
    elseif airborne then
        if p.vy > 2.0 then sx, sy = 0.94, 1.08
        elseif p.vy < -4.0 then sx, sy = 1.04, 0.95 end
    end
    local alpha = 1.0
    if p.invuln > 0.0 and state.mode == "playing" then
        alpha = 0.58 + 0.27 * math.sin(vtime * 32.0)
    end
    set_pv_alpha(alpha)
    local base_y = p.y - PH + bob
    local base_x = p.x

    local function put(rec, ox, oy, z, roll, msx, msy, msz)
        local qzz, qw = qz((roll or 0.0) * dir)
        gfx.move_q(rec.box, base_x + ox * dir, base_y + oy, z, 0.0, 0.0, qzz, qw)
        if msx or msy or msz then
            scale_box(rec.box, rec.sx * (msx or 1.0), rec.sy * (msy or 1.0), rec.sz * (msz or 1.0))
        end
    end

    -- Tail
    local wag = math.sin(vtime * 4.2 + (grounded and run_t * 0.45 or 0.0))
    local tail_lift = airborne and 0.18 or 0.0
    if gliding then tail_lift = 0.28 end
    put(pv.tail1, -0.30, 0.44 + wag * 0.02 + tail_lift * 0.4, -0.10, 0.28 + wag * 0.16)
    put(pv.tail2, -0.53, 0.49 + wag * 0.04 + tail_lift * 0.8, -0.12, 0.48 + wag * 0.20)
    put(pv.tail3, -0.74, 0.55 + wag * 0.06 + tail_lift * 1.1, -0.14, 0.70 + wag * 0.24)

    -- Feet
    local flx, fly, frx, fry
    if grounded then
        flx = -0.12 + stride
        frx = 0.14 - stride
        fly = 0.075 + math.max(0.0, math.sin(run_t)) * 0.09
        fry = 0.075 + math.max(0.0, -math.sin(run_t)) * 0.09
    else
        local tuck = gliding and 0.24 or 0.14
        flx, frx = -0.10, 0.16
        fly, fry = tuck, tuck + 0.04
    end
    put(pv.foot_l, flx, fly, 0.10, 0.0)
    put(pv.foot_r, frx, fry, 0.10, 0.0)

    -- Torso
    local body_roll = dashing and -0.22 or (airborne and lean * 0.55 or 0.0)
    put(pv.body, -0.02, 0.45, 0.0, body_roll, sx, sy, 1.0)
    put(pv.belly, 0.03, 0.41, 0.22, body_roll * 0.5, sx, sy, 1.0)
    put(pv.collar, 0.0, 0.68, 0.04, body_roll * 0.6, sx, sy, 1.0)

    -- Scarf
    local flut = math.sin(vtime * 7.0 + run_t * 0.5) * 0.12
    local trail_boost = (airborne and -0.35 or 0.0) + (dashing and -0.35 or 0.0) + (gliding and -0.25 or 0.0)
    local sc1_ox = -0.32 + trail_boost * 0.3
    local sc2_ox = -0.55 + trail_boost * 0.75
    local sc1_oy = 0.68 + math.sin(vtime * 5.2) * 0.04 + (airborne and 0.07 or 0.0)
    local sc2_oy = 0.71 + math.sin(vtime * 5.2 + 0.8) * 0.07 + (airborne and 0.12 or 0.0)
    put(pv.scarf1, sc1_ox, sc1_oy, 0.10, 0.15 + flut)
    put(pv.scarf2, sc2_ox, sc2_oy, 0.08, 0.26 + flut * 1.4)

    -- Head + fox ears
    local head_oy = 0.95
    local ear_flop = (airborne and mathx.clamp(-p.vy * 0.015, -0.18, 0.22) or math.sin(run_t * 0.9) * 0.04)
    if gliding then ear_flop = ear_flop + 0.16 end
    put(pv.head, 0.03, head_oy, 0.10, body_roll * 0.7, sx, sy, 1.0)
    put(pv.snout, 0.15, head_oy - 0.07, 0.30, body_roll * 0.6, sx, sy, 1.0)
    put(pv.nose, 0.28, head_oy - 0.03, 0.38, 0.0)
    put(pv.eye, 0.15, head_oy + 0.035, 0.32, 0.0)
    put(pv.ear1, -0.08, head_oy + 0.27, 0.06, -0.10 + ear_flop, sx, sy, 1.0)
    put(pv.ear2, 0.10, head_oy + 0.25, 0.02, 0.12 + ear_flop * 0.8, sx, sy, 1.0)

    -- Lantern arm
    local lantern_oy = 0.60 + math.sin(vtime * 3.1) * 0.03 + (dashing and 0.04 or 0.0)
    if celebrate then lantern_oy = lantern_oy + 0.24 + math.sin(vtime * 8.0) * 0.05 end
    local arm_roll = 0.22 + (gliding and -0.1 or 0.0) + (celebrate and 0.28 or 0.0)
    local lantern_roll = math.sin(vtime * 2.7) * 0.08
    put(pv.arm, 0.21, 0.58, 0.24, arm_roll)
    put(pv.lantern, 0.40, lantern_oy, 0.40, lantern_roll)
    put(pv.lantern_cap, 0.40, lantern_oy + 0.18, 0.40, lantern_roll)
    put(pv.lantern_base, 0.40, lantern_oy - 0.18, 0.40, lantern_roll)

    -- Paper kite glider
    if gliding then
        local flutter = math.sin(vtime * 8.5) * 0.05
        put(pv.kite_c, 0.02, 1.52, 0.02, flutter * 0.5)
        put(pv.kite_l, -0.40, 1.43 + flutter, 0.02, 0.46 + flutter)
        put(pv.kite_r, 0.44, 1.43 - flutter, 0.02, -0.46 - flutter)
    else
        gfx.park(pv.kite_c.box)
        gfx.park(pv.kite_l.box)
        gfx.park(pv.kite_r.box)
    end
end

local function update_lights()
    local p = state.player
    local cam = state.cam
    local stage = state.stage
    if not p or not stage then return end
    local T = stage.theme
    local lx = p.x + p.facing * 0.38
    local ly = p.y + 0.35
    local boost = 1.0 + (p.flash > 0.0 and 0.7 or 0.0) + (p.dash_time > 0.0 and 0.25 or 0.0)
    gfx.light(lx, ly, 0.9, 5.8, 1.0, 0.62, 0.30, 1.65 * boost)
    if state.goal and math.abs(state.goal.x - cam.fx) < 18.0 then
        gfx.light(state.goal.x, state.goal.top + 1.9, 0.7, 7.5, T.accent2[1], T.accent2[2], T.accent2[3], 1.5)
    end
    local l1, l2, d1, d2 = nil, nil, 1e9, 1e9
    for _, l in ipairs(state.sky_lanterns) do
        local d = math.abs(l.x - cam.fx) + math.abs(l.y - cam.fy) * 0.4
        if d < d1 then
            l2, d2 = l1, d1
            l1, d1 = l, d
        elseif d < d2 then
            l2, d2 = l, d
        end
    end
    if l1 and d1 < 20.0 then
        gfx.light(l1.x, l1.y, l1.z + 1.5, 4.8, 1.0, 0.56, 0.24, 0.65)
    end
    if l2 and d2 < 20.0 then
        gfx.light(l2.x, l2.y, l2.z + 1.5, 4.0, 1.0, 0.50, 0.24, 0.45)
    end
end

local function update_camera(dt)
    local cam = state.cam
    local stage = state.stage
    if not stage then return end
    local p = state.player
    local vtime = state.visual_time
    if state.mode == "title" then
        state.title_cam_t += dt
        local t = state.title_cam_t
        local cx = 1.8 + math.sin(t * 0.20) * 1.0
        cam.x = cx
        cam.y = 3.95 + math.sin(t * 0.27) * 0.28
        cam.z = 10.9
        cam.tx = cx - 2.15
        cam.ty = 2.35
        cam.tz = 0.0
        cam.fx = cx
        cam.fy = 2.35
        cam.fov = 1.04719755
    else
        local lead = 1.8 + mathx.clamp(p.vx * 0.15, -0.8, 1.4) + (p.facing > 0 and 0.22 or -0.12)
        local tx = mathx.clamp(p.x + lead, 5.0, stage.length - 2.0)
        local ty = p.y + 1.15 + mathx.clamp(p.vy * 0.04, -0.6, 0.85)
        if state.cam_snap then
            cam.fx, cam.fy = tx, ty
            state.cam_snap = false
        elseif dt > 0.0 then
            cam.fx = mathx.damp(cam.fx, tx, 4.5, dt)
            cam.fy = mathx.damp(cam.fy, ty, 3.8, dt)
        end
        local sh = state.shake or 0.0
        if dt > 0.0 then
            state.shake = math.max(0.0, sh - dt * (2.2 + sh * 3.8))
        end
        local shx = (math.sin(vtime * 71.0) + math.sin(vtime * 43.0) * 0.5) * sh * 0.42
        local shy = (math.cos(vtime * 67.0) + math.sin(vtime * 37.0) * 0.5) * sh * 0.36
        cam.x = cam.fx + shx
        cam.y = cam.fy + 2.78 + shy
        cam.z = 10.4
        cam.tx = cam.fx + 1.85 + shx * 0.4
        cam.ty = cam.fy + 0.32 + shy * 0.4
        cam.tz = 0.0
        cam.fov = 1.04719755
    end
    moonlite.set_camera(cam.x, cam.y, cam.z, cam.tx, cam.ty, cam.tz)
end

local function update_timers(dt)
    if state.chroma and state.chroma > 0.001 then
        state.chroma = math.max(0.0, state.chroma - dt * 2.4)
        moonlite.set_chromatic(state.chroma)
    elseif state.chroma and state.chroma > 0.0 then
        state.chroma = 0.0
        moonlite.set_chromatic(0.0)
    end
    if state.banner then
        state.banner.t += dt
        if state.banner.t >= state.banner.life then state.banner = nil end
    end
    if state.toast then
        state.toast.t += dt
        if state.toast.t >= state.toast.life then state.toast = nil end
    end
    if state.slowmo and state.slowmo > 0.0 then
        state.slowmo = math.max(0.0, state.slowmo - dt)
    end
    if state.goal and state.goal_flash > 0.0 then
        state.goal_flash = math.max(0.0, state.goal_flash - dt * 1.5)
        state.goal.pulse = 0.35 * state.goal_flash
    end
end

-- ============================ HUD / screens ============================

local function fmt_time(t)
    local m = math.floor(t / 60.0)
    local s = t - m * 60.0
    return string.format("%02d:%04.1f", m, s)
end

local function draw_lantern_icon(x, y, lit, color)
    ui.rect(x, y, 20, 24, 0.02, 0.025, 0.05, 0.85)
    ui.rect(x + 2, y + 17, 16, 5, 0.05, 0.05, 0.09, 1.0)
    ui.rect(x + 4, y + 1, 12, 4, 0.05, 0.05, 0.09, 1.0)
    if lit then
        local c = color or C_WARM
        ui.rect(x + 4, y + 5, 12, 12, c[1], c[2], c[3], 1.0)
        ui.rect(x + 7, y + 7, 6, 8, 1.0, 0.96, 0.82, 0.9)
    else
        ui.rect(x + 4, y + 5, 12, 12, 0.10, 0.12, 0.18, 0.85)
    end
end

local function draw_rank_letter(rank, cx, y, scale)
    local rc = rank == "S" and C_GOLD or (rank == "A" and C_MINT or (rank == "B" and C_CYAN or { 0.80, 0.84, 0.94 }))
    local tw = ui.text_width(rank, scale)
    ui.text(cx - tw * 0.5 + 3, y + 3, scale, rank, 0.0, 0.0, 0.0, 0.55)
    ui.text(cx - tw * 0.5, y, scale, rank, rc[1], rc[2], rc[3], 1.0)
end

local function draw_hud(inp)
    local w, h = ui.W, ui.H
    local stage = state.stage
    local p = state.player
    local T = stage.theme
    local vtime = state.visual_time
    local trim = T.trim

    -- ---- top-left: stage plate + lantern light + shard pips ----
    local lx, ly, lw, lh = 24, 22, 328, 102
    ui.rect(lx, ly, lw, lh, 0.022, 0.026, 0.062, 0.66)
    ui.rect(lx, ly, 3, lh, trim[1], trim[2], trim[3], 0.9)
    ui.rect(lx, ly, lw, 1, trim[1], trim[2], trim[3], 0.45)
    ui.text(lx + 16, ly + 10, 0.72, tf("hud.stage", state.stage_index, levels.COUNT),
            trim[1], trim[2], trim[3], 0.95)
    ui.text(lx + 16, ly + 28, 1.02, stage_title(stage), 0.94, 0.96, 1.0, 1.0)
    ui.rect(lx + 16, ly + 52, lw - 32, 1, 1.0, 1.0, 1.0, 0.12)
    ui.text(lx + 16, ly + 61, 0.72, tr("hud.light"), 0.74, 0.82, 0.94, 0.9)
    for i = 1, MAX_HEARTS do
        draw_lantern_icon(lx + 66 + (i - 1) * 27, ly + 58, i <= p.hearts, C_WARM)
    end
    ui.text(lx + 160, ly + 61, 0.72, tf("hud.shards", state.stage_shards, SHARD_TOTAL),
            trim[1], trim[2], trim[3], 0.95)
    ui.text(lx + 16, ly + 85, 0.62, stage_subtitle(stage), 0.62, 0.72, 0.86, 0.8)

    -- ---- top-center: stage progress rail ----
    local bw = 300
    local bx = (w - bw) * 0.5
    local by = 28
    ui.rect(bx - 10, by - 10, bw + 20, 34, 0.02, 0.024, 0.052, 0.52)
    local fraction = mathx.clamp(p.x / stage.goal.x, 0.0, 1.0)
    ui.rect(bx, by + 6, bw, 4, 0.10, 0.12, 0.20, 0.9)
    ui.rect(bx, by + 6, bw * fraction, 4, trim[1], trim[2], trim[3], 0.95)
    for i, cp in ipairs(state.checkpoints) do
        local cf = mathx.clamp(cp.x / stage.goal.x, 0.0, 1.0)
        local col = cp.active and C_GOLD or { 0.36, 0.48, 0.64 }
        ui.rect(bx + bw * cf - 1.5, by + 3, 3, 10, col[1], col[2], col[3], cp.active and 1.0 or 0.75)
    end
    ui.rect(bx + bw * fraction - 3, by + 1, 6, 14, trim[1], trim[2], trim[3], 1.0)
    ui.rect(bx + bw * fraction - 6, by + 4, 12, 8, 1.0, 0.96, 0.86, 0.9)
    -- goal diamond marker
    local gr = 5.0 + 1.2 * math.sin(vtime * 3.0)
    ui.rect(bx + bw - 2, by + 8 - 4, 4, 4, T.accent2[1], T.accent2[2], T.accent2[3], 0.95)
    ui.text(bx - 10, by + 22, 0.55, tr("hud.ascent"), 0.62, 0.70, 0.82, 0.8)
    ui.text_right(bx + bw + 10, by + 22, 0.55, tr("hud.moon_gate"), 0.62, 0.70, 0.82, 0.8)

    -- ---- top-right: score + clock ----
    local sw, sh = 274, 100
    local sx0, sy0 = w - sw - 24, 58
    ui.rect(sx0, sy0, sw, sh, 0.022, 0.026, 0.062, 0.62)
    ui.rect(sx0, sy0, sw, 2, trim[1], trim[2], trim[3], 0.8)
    ui.text(sx0 + 14, sy0 + 10, 0.68, tr("hud.score"), 0.68, 0.78, 0.90, 1.0)
    ui.text_right(sx0 + sw - 14, sy0 + 8, 1.42, string.format("%06d", state.score or 0), 0.98, 0.95, 0.84, 1.0)
    ui.text(sx0 + 14, sy0 + 54, 0.86, tf("hud.time", fmt_time(state.stage_time)), 0.86, 0.92, 1.0, 1.0)
    ui.text_right(sx0 + sw - 14, sy0 + 58, 0.72, tf("hud.wisps", state.stage_wisps), 0.78, 0.70, 0.96, 0.95)
    local q = "C"
    if state.stage_shards >= SHARD_TOTAL then q = "S" elseif state.stage_shards >= 6 then q = "A" elseif state.stage_shards >= 4 then q = "B" end
    ui.text(sx0 + 14, sy0 + 76, 0.6, tf("hud.pace", q), 0.58, 0.66, 0.80, 0.8)

    -- ---- bottom control strip ----
    if state.mode == "playing" then
        ui.rect(0, h - 36, w, 36, 0.012, 0.014, 0.04, 0.60)
        ui.rect(0, h - 36, w, 1, trim[1], trim[2], trim[3], 0.32)
        ui.text(24, h - 26, 0.82,
                tr("hud.controls"),
                0.76, 0.84, 0.95, 0.94)
        ui.text_right(w - 24, h - 26, 0.78, tr("hud.footer_right"), 0.62, 0.72, 0.86, 0.85)
    end

    -- ---- toast ----
    if state.toast then
        local t = state.toast
        local k = t.t / t.life
        local a = mathx.clamp(k * 7.0, 0.0, 1.0) * mathx.clamp((1.0 - k) * 4.0, 0.0, 1.0)
        local c = t.color or trim
        local tw = ui.text_width(t.text, 0.98)
        local tx = (w - tw) * 0.5
        ui.rect(tx - 20, 142, tw + 40, 32, 0.02, 0.024, 0.05, 0.66 * a)
        ui.rect(tx - 20, 142, tw + 40, 2, c[1], c[2], c[3], 0.85 * a)
        ui.text(tx, 150, 0.98, t.text, c[1], c[2], c[3], a)
    end

    -- ---- banner ----
    if state.banner then
        local b = state.banner
        local k = b.t / b.life
        local alpha = mathx.clamp(k * 6.0, 0.0, 1.0) * mathx.clamp((1.0 - k) * 3.2, 0.0, 1.0)
        local slide = (1.0 - mathx.ease_out(math.min(1.0, k * 4.0))) * 34.0
        local by0 = 200.0 - slide
        local c = b.color or trim
        ui.rect(0, by0 - 16, w, 110, 0.012, 0.014, 0.04, 0.58 * alpha)
        ui.rect(0, by0 - 16, w, 2, c[1], c[2], c[3], 0.85 * alpha)
        ui.rect(0, by0 + 92, w, 2, c[1], c[2], c[3], 0.85 * alpha)
        ui.text_center(by0 + 4, 2.05, b.title, 0.96, 0.97, 1.0, alpha)
        ui.text_center(by0 + 52, 0.92, b.sub, c[1], c[2], c[3], alpha)
    end
end

local function draw_title_canvas()
    if state.is_web then return end
    local w, h = ui.W, ui.H
    ui.rect(0, 0, w, h, 0.012, 0.014, 0.045, 0.30)
    ui.center_panel(tr("title.name"), {
        tr("title.tagline"),
        tr("title.line1"),
        tr("title.line2"),
        tr("title.line3"),
    }, { w = 700, h = 268, r = 1.0, g = 0.76, b = 0.34 })
end

local function draw_pause_overlay()
    local w, h = ui.W, ui.H
    ui.rect(0, 0, w, h, 0.012, 0.014, 0.04, 0.72)
    local bw, bh = 640, 232
    local bx, by = (w - bw) * 0.5, (h - bh) * 0.5
    ui.panel(bx, by, bw, bh, 0.93, 0.022, 0.027, 0.064)
    ui.rect(bx, by, bw, 3, C_WARM[1], C_WARM[2], C_WARM[3], 0.95)
    ui.rect(bx, by + bh - 3, bw, 3, C_WARM[1], C_WARM[2], C_WARM[3], 0.45)
    ui.text_center(by + 26, 1.75, tr("pause.title"), 0.98, 0.94, 0.84, 1.0)
    ui.text_center(by + 74, 0.92, tr("pause.line1"), 0.82, 0.88, 0.96, 0.95)
    ui.text_center(by + 112, 0.82, tr("pause.line2"), 0.72, 0.80, 0.92, 0.95)
    ui.text_center(by + 152, 0.78, tr("pause.line3"),
                   0.62, 0.72, 0.86, 0.9)
    if not state.is_web then
        i18n.draw_toggle_button(bx + (bw - 140) * 0.5, by + 182, 140, 28, { scale = 0.86 })
    end
end

local function draw_clear_overlay()
    if state.clear_timer < 0.25 then return end
    local w, h = ui.W, ui.H
    local stage = state.stage
    local T = stage.theme
    local res = state.last_result or { time = 0.0, shards = 0, deaths = 0, wisps = 0, score = 0, rank = "C" }
    local fade = mathx.clamp((state.clear_timer - 0.25) / 0.35, 0.0, 1.0)
    ui.rect(0, 0, w, h, 0.010, 0.012, 0.038, 0.66 * fade)
    local bw, bh = 660, 396
    local bx, by = (w - bw) * 0.5, (h - bh) * 0.5
    ui.panel(bx, by, bw, bh, 0.93 * fade, 0.022, 0.028, 0.066)
    local c = T.trim
    ui.rect(bx, by, bw, 3, c[1], c[2], c[3], 0.95 * fade)
    ui.rect(bx, by + bh - 3, bw, 3, c[1], c[2], c[3], 0.5 * fade)
    ui.text_center(by + 20, 0.76, tr("clear.kicker"), c[1], c[2], c[3], fade)
    ui.text_center(by + 44, 1.95, tr("clear.title"), 0.96, 0.97, 1.0, fade)
    ui.text_center(by + 96, 0.85, stage_title(stage), T.accent2[1], T.accent2[2], T.accent2[3], fade * 0.95)

    draw_rank_letter(res.rank, bx + bw * 0.5, by + 128, 3.35)
    local rc = res.rank == "S" and C_GOLD or (res.rank == "A" and C_MINT or (res.rank == "B" and C_CYAN or C_WHITE))
    ui.text_center(by + 236, 0.78, tr("clear.rank_label"), rc[1], rc[2], rc[3], fade * 0.95)

    local col1, col2 = bx + 86, bx + bw * 0.5 + 26
    local sy = by + 272
    local left = {
        tf("clear.time", fmt_time(res.time)),
        tf("clear.shards", res.shards, SHARD_TOTAL),
    }
    local right = {
        tf("clear.score", res.score),
        tf("clear.falls_wisps", res.deaths, res.wisps),
    }
    for i = 1, 2 do
        ui.text(col1, sy + (i - 1) * 26, 0.84, left[i], 0.82, 0.90, 0.98, fade)
        ui.text(col2, sy + (i - 1) * 26, 0.84, right[i], 0.82, 0.90, 0.98, fade)
    end
    local blink = 0.72 + 0.28 * math.sin(state.visual_time * 5.5)
    if state.clear_timer > 0.55 then
        local final_stage = state.stage_index >= levels.COUNT
        local prompt
        if state.autoplay then
            prompt = final_stage and tr("clear.claim_auto") or tr("clear.next_auto")
        else
            prompt = final_stage and tr("clear.claim_prompt") or tr("clear.next_prompt")
        end
        ui.text_center(by + bh - 46, 0.86, prompt, 0.92, 0.94, 1.0, blink * fade)
    end
end

local function draw_victory_overlay()
    if state.end_timer < 0.2 then return end
    local w, h = ui.W, ui.H
    local res = state.final_result
    if not res then return end
    local fade = mathx.clamp((state.end_timer - 0.2) / 0.45, 0.0, 1.0)
    ui.rect(0, 0, w, h, 0.010, 0.012, 0.038, 0.68 * fade)
    local bw, bh = 680, 430
    local bx, by = (w - bw) * 0.5, (h - bh) * 0.5
    ui.panel(bx, by, bw, bh, 0.94 * fade, 0.022, 0.028, 0.066)
    ui.rect(bx, by, bw, 3, C_GOLD[1], C_GOLD[2], C_GOLD[3], 0.95 * fade)
    ui.rect(bx, by + bh - 3, bw, 3, C_GOLD[1], C_GOLD[2], C_GOLD[3], 0.5 * fade)
    ui.text_center(by + 20, 0.78, tr("victory.kicker"), C_GOLD[1], C_GOLD[2], C_GOLD[3], fade)
    ui.text_center(by + 44, 1.95, tr("victory.title"), 0.97, 0.96, 0.88, fade)
    ui.text_center(by + 98, 0.85, tr("victory.sub"), C_WARM[1], C_WARM[2], C_WARM[3], fade * 0.95)

    draw_rank_letter(res.rank, bx + bw * 0.5, by + 132, 3.55)
    local rc = res.rank == "S" and C_GOLD or (res.rank == "A" and C_MINT or (res.rank == "B" and C_CYAN or C_WHITE))
    local label = res.rank == "S" and tr("victory.rank_s") or (res.rank == "A" and tr("victory.rank_a") or (res.rank == "B" and tr("victory.rank_b") or tr("victory.rank_c")))
    ui.text_center(by + 246, 0.82, tr("victory.rank_line", { label = label }), rc[1], rc[2], rc[3], fade)

    local col1, col2 = bx + 82, bx + bw * 0.5 + 26
    local sy = by + 284
    local left = {
        tf("victory.score", res.score),
        tf("victory.shards", res.shards, levels.COUNT * SHARD_TOTAL),
        tf("victory.wisps", res.wisps),
    }
    local right = {
        tf("victory.time", fmt_time(res.time)),
        tf("victory.falls", res.deaths),
        tf("victory.stages", levels.COUNT, levels.COUNT),
    }
    for i = 1, 3 do
        ui.text(col1, sy + (i - 1) * 25, 0.8, left[i], 0.82, 0.90, 0.98, fade)
        ui.text(col2, sy + (i - 1) * 25, 0.8, right[i], 0.82, 0.90, 0.98, fade)
    end
    local blink = 0.72 + 0.28 * math.sin(state.visual_time * 5.5)
    if state.end_timer > 0.85 then
        local prompt = state.autoplay and tr("victory.thanks") or tr("victory.again")
        ui.text_center(by + bh - 44, 0.86, prompt, 0.92, 0.94, 1.0, blink * fade)
    end
end

local function render_all(dt, inp)
    update_camera(dt)
    update_moon_visual(state.visual_time)
    update_sky_visuals(dt, state.visual_time)
    update_shards_visual(state.visual_time)
    update_wisps_visual(state.visual_time)
    update_pads_visual(state.visual_time)
    update_checkpoint_visuals(state.visual_time)
    update_goal_visual(state.visual_time)
    update_player_visuals(dt, state.visual_time)
    update_lights()
    fx.update(dt)
    gfx.commit()
    ui.begin(inp)
    if state.mode == "title" then
        draw_title_canvas()
        return
    end
    draw_hud(inp)
    fx.draw_popups(ui, state.cam)
    if state.mode == "playing" and state.paused then
        draw_pause_overlay()
    elseif state.mode == "clear" then
        draw_clear_overlay()
    elseif state.mode == "victory" then
        draw_victory_overlay()
    end
end

-- ============================ state machine / engine hooks ============================

local last_state_tag = nil

local function emit_state(force)
    if not state.is_web then return end
    local tag = state.mode .. "|" .. tostring(state.paused)
    if force or tag ~= last_state_tag then
        last_state_tag = tag
        moonlite.log("[state] " .. tag)
    end
end

local function update_sim(raw, inp)
    if state.mode == "playing" and not state.paused then
        local sim_dt = raw
        if (state.slowmo or 0.0) > 0.0 then
            sim_dt = raw * 0.38
        end
        state.stage_time += sim_dt
        update_wisp_kinematics()
        update_movers(sim_dt, false)
        local ctl
        if state.autoplay then
            ctl = autopilot_controls(sim_dt)
        else
            ctl = manual_controls(inp)
        end
        step_player(ctl, sim_dt)
        if state.mode == "playing" then
            update_interactions(sim_dt)
        end
        if state.mode == "playing" and state.player.y < KILL_Y then
            state.toast = { text = tr("toast.fell"), t = 0.0, life = 1.6, color = C_CORAL }
            respawn_at_checkpoint(true, false)
        end
    elseif state.mode == "clear" then
        state.clear_timer += raw
        local confirm = input.pressed(inp, input.JUMP) or input.pressed(inp, input.PRIMARY)
        if state.clear_timer > 0.55 then
            if state.autoplay then
                if state.clear_timer > 1.10 then confirm_clear() end
            elseif confirm then
                confirm_clear()
            end
        end
    elseif state.mode == "victory" then
        state.end_timer += raw
        if (not state.autoplay) and state.end_timer > 0.85 then
            if input.pressed(inp, input.JUMP) or input.pressed(inp, input.PRIMARY) then
                state.restart_requested = true
            end
        end
    end
end

function M.on_init()
    i18n.setup(locales)
    state.is_web = moonlite.dev_flag("web") == "1"
    state.autoplay = input.autoplay()
    state.mode = "title"
    state.paused = false
    state.visual_time = 0.0
    state.time = 0.0
    state.score = 0
    state.total_shards = 0
    state.total_deaths = 0
    state.total_wisps = 0
    state.total_time = 0.0
    state.stage_results = {}
    state.test_done = false
    test.init("platformer")
    load_stage(1, true)
    state.player.on_ground = true
    state.player.facing = 1.0
    state.cam_snap = false
    update_camera(0.0)
    if state.autoplay then
        state.start_requested = true
    end
    emit_state(true)
    return true
end

function M.on_update(dt)
    local inp = input.poll()
    local raw = math.min(math.max(dt or STAGE_STEP, 0.0), 0.05)
    if raw <= 0.0 then raw = STAGE_STEP end
    local paused_now = (state.mode == "playing" and state.paused)
    if not paused_now then
        state.visual_time += raw
        state.time = state.visual_time
    end

    gfx.update()
    gfx.begin()

    if state.start_requested then
        state.start_requested = false
        start_run()
        test.started = true
    end
    if state.restart_requested then
        state.restart_requested = false
        if state.mode == "victory" then
            start_run()
            test.started = true
        elseif state.mode == "playing" then
            respawn_at_checkpoint(false, true)
        end
    end

    if state.mode == "title" then
        if not state.autoplay and not state.is_web and (input.pressed(inp, input.JUMP) or input.pressed(inp, input.PRIMARY)) then
            state.start_requested = true
        end
        update_timers(raw)
        render_all(raw, inp)
        if state.autoplay then test.watchdog(WATCHDOG_SECONDS) end
        emit_state(false)
        return
    end

    if state.mode == "playing" and not state.autoplay and input.pressed(inp, input.UI) then
        state.paused = not state.paused
        if state.paused then sfx("click") end
    end

    paused_now = (state.mode == "playing" and state.paused)
    if paused_now then
        update_timers(0.0)
        render_all(0.0, inp)
        if state.autoplay then test.watchdog(WATCHDOG_SECONDS) end
        emit_state(false)
        return
    end

    update_sim(raw, inp)
    update_timers(raw)
    render_all(raw, inp)

    if state.autoplay then
        test.watchdog(WATCHDOG_SECONDS)
        if moonlite.dev_flag("debugkit") == "1" then
            state.auto_debug_t = (state.auto_debug_t or 0.0) + raw
            if state.auto_debug_t >= 0.75 then
                state.auto_debug_t = 0.0
                local p = state.player
                test.log(string.format("auto %.1fs stage=%d x=%.2f y=%.2f vx=%.1f vy=%.1f ground=%s aj=%d ad=%d hearts=%d shards=%d deaths=%d mode=%s",
                    state.stage_time, state.stage_index, p.x, p.y, p.vx, p.vy, tostring(p.on_ground), p.air_jumps, p.air_dash, p.hearts, state.stage_shards, state.stage_deaths, state.mode))
            end
        end
    end
    emit_state(false)
end

-- ---- hooks called from the web shell via exported C functions ----

function M.web_start()
    if state.mode == "title" then
        state.start_requested = true
    end
end

function M.web_restart()
    state.restart_requested = true
end

function M.web_toggle_pause()
    if state.mode == "playing" then
        state.paused = not state.paused
        emit_state(true)
    end
end

function M.web_toggle_mute()
    state.muted = not state.muted
    moonlite.set_bus_volume(0, state.muted and 0.0 or 1.0)
    return state.muted
end

function M.web_set_locale(locale)
    i18n.set_locale(locale)
    return i18n.locale()
end

return M
