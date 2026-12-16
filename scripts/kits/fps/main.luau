-- FIRST-PERSON SHOOTER (FPS) starter-kit: "STARFORGE PROTOCOL" (星炉协议)
--
-- A first-person wave arena shooter set on an orbital forge platform above a
-- ringed planet. Pure Luau: first-person pointer-lock look, two weapons
-- (pulse rifle / scatter cannon), bullet-time FOCUS, dash with i-frames,
-- OVERDRIVE ultimate, four escalating waves and the two-phase WARDEN-OS boss.
--
-- Controls: WASD move · Mouse look · LMB fire · RMB Focus bullet-time
--           Space/Shift dash · E reload · 1/2 switch weapon · B Overdrive
--           Tab pause · R restart (after victory/death)
-- Web hooks: M.web_start / web_restart / web_toggle_pause / web_toggle_mute.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")
local fx = require("kits/fps/fx")

local M = {}

local STEP = 1.0 / 60.0
local EYE_HEIGHT = 1.68
local ARENA_HALF = 13.55
local VISUAL_HALF = 14.0
local PLAYER_RADIUS = 0.42
local PILLAR_RADIUS = 0.84
local PILLAR_HEIGHT = 2.05
local PILLAR_RING = 8.4
local PILLAR_COUNT = 6
local FOV_Y = 1.04719755
local LOOK_SENS = 1.0
local WATCHDOG_SECONDS = 57.0

local MOVE_SPEED = 7.0
local ACCEL = 80.0
local DASH_SPEED = 21.5
local DASH_TIME = 0.17
local DASH_CD = 0.82
local FOCUS_SCALE = 0.36
local FOCUS_DRAIN = 34.0
local FOCUS_REGEN = 15.0
local OVERDRIVE_TIME = 8.0
local OVERDRIVE_DAMAGE = 1.5
local OVERDRIVE_RATE = 0.58

local BULLET_MAX = 44
local PICKUP_MAX = 6
local BOSS_HP = 820.0

local C_CYAN = { 0.25, 0.80, 1.00 }
local C_ICE = { 0.58, 0.93, 1.00 }
local C_AMBER = { 1.00, 0.60, 0.20 }
local C_ORANGE = { 1.00, 0.42, 0.14 }
local C_MAGENTA = { 0.95, 0.28, 0.74 }
local C_RED = { 1.00, 0.20, 0.24 }
local C_CRIMSON = { 0.95, 0.10, 0.16 }
local C_GOLD = { 1.00, 0.82, 0.35 }
local C_MINT = { 0.32, 0.95, 0.62 }
local C_WHITE = { 0.94, 0.97, 1.00 }
local C_STEEL = { 0.15, 0.18, 0.26 }
local C_DARK = { 0.05, 0.065, 0.105 }

local WEAPON_DEFS = {
    {
        id = "rifle", name = "PULSE RIFLE", tag = "PULSE",
        interval = 0.095, mag = 32, reload = 1.10,
        pellets = 1, damage = 15.0,
        spread = 0.0035, spread_move = 0.010, spread_step = 0.0024, spread_max = 0.030,
        recoil = 0.009, yaw_kick = 0.006, kick = 0.85, range = 48.0,
        tracer_w = 0.040, tracer_life = 0.055,
        color = { 0.42, 0.90, 1.00 }, sfx = "rifle",
    },
    {
        id = "scatter", name = "SCATTER CANNON", tag = "SCATTER",
        interval = 0.68, mag = 6, reload = 1.30,
        pellets = 9, damage = 11.0,
        spread = 0.100, spread_move = 0.018, spread_step = 0.0, spread_max = 0.12,
        recoil = 0.042, yaw_kick = 0.020, kick = 2.6, range = 26.0,
        tracer_w = 0.034, tracer_life = 0.045,
        color = { 1.00, 0.62, 0.24 }, sfx = "scatter",
    },
}

local ENEMY_DEFS = {
    mote = { hp = 36.0, radius = 0.62, score = 100, hp_top = 0.95 },
    stalker = { hp = 62.0, radius = 0.58, score = 160, hp_top = 1.25 },
    sentinel = { hp = 150.0, radius = 0.92, score = 260, hp_top = 2.35 },
}

local WAVES = {
    {
        title = "WAVE 01 // MOTES", sub = "RECON DRONES INBOUND",
        accent = { 0.25, 0.80, 1.00 },
        spawns = {
            { "mote", -5.0, -8.5, 0.00 },
            { "mote", 5.0, -8.5, 0.55 },
            { "mote", -9.0, -1.5, 1.10 },
            { "mote", 9.0, -1.5, 1.65 },
        },
    },
    {
        title = "WAVE 02 // PACK HUNTERS", sub = "PACK HUNTERS INBOUND",
        accent = { 1.00, 0.62, 0.20 },
        spawns = {
            { "mote", 0.0, -10.0, 0.00 },
            { "mote", -7.5, -6.0, 0.45 },
            { "mote", 7.5, -6.0, 0.90 },
            { "stalker", -7.0, 1.2, 1.45 },
            { "stalker", 7.0, 1.2, 1.95 },
        },
    },
    {
        title = "WAVE 03 // SENTINEL", sub = "HEAVY SENTINEL INBOUND",
        accent = { 0.95, 0.28, 0.72 },
        spawns = {
            { "sentinel", 0.0, -9.5, 0.00 },
            { "mote", -4.5, -7.0, 0.45 },
            { "mote", 4.5, -7.0, 0.85 },
            { "stalker", -7.6, -2.2, 1.40 },
            { "stalker", 7.6, -2.2, 1.90 },
        },
    },
}
local WAVE_COUNT = #WAVES

-- ---------------------------------------------------------------------------
-- state
-- ---------------------------------------------------------------------------

local state = {
    is_web = false,
    autoplay = false,
    mode = "title", -- title | playing | victory | dead
    paused = false,
    time = 0.0,
    play_time = 0.0,
    end_t = 0.0,
    wave = 0,
    wave_state = "idle", -- idle | combat | clear_delay | boss_intro | boss | boss_dying | victory
    wave_timer = 0.0,
    pending = {},
    banner = nil,
    accent = { 0.25, 0.80, 1.00 },
    accent_target = { 0.25, 0.80, 1.00 },
    chroma = 0.0,
    shake = 0.0,
    shock_r = 0.4,
    shock_s = 0.0,
    shock_dirty = false,
    hitmarker_t = 0.0,
    hitmarker_kill = false,
    hurt_dir_t = 0.0,
    hurt_dir_ang = 0.0,
    muzzle_t = 0.0,
    ambient_t = 0.0,
    accent_t = 0.0,
    debug_t = 0.0,
    rng = 20261216,
    pillars = {},
    enemies = { mote = {}, stalker = {}, sentinel = {} },
    bullets = {},
    pickups = {},
    boss = nil,
    beam = {},
    weapon_models = {},
    world = {},
    player = nil,
    cam = {
        ex = 0.0, ey = 1.68, ez = 10.0,
        fx = 0.0, fy = 0.0, fz = -1.0,
        rx = 1.0, ry = 0.0, rz = 0.0,
        ux = 0.0, uy = 1.0, uz = 0.0,
        qx = 0.0, qy = 0.0, qz = 0.0, qw = 1.0,
    },
    start_requested = false,
    restart_requested = false,
    last_result = nil,
}

local sfx_hook = function(name) end

local function sfx(name)
    if state.is_web then
        moonlite.log("[sfx] " .. tostring(name))
    end
end

-- ---------------------------------------------------------------------------
-- small math helpers
-- ---------------------------------------------------------------------------

local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end

local function approach(cur, target, max_step)
    if cur < target then
        return math.min(cur + max_step, target)
    end
    return math.max(cur - max_step, target)
end

local function wrap_angle(a)
    while a > math.pi do a -= math.pi * 2.0 end
    while a < -math.pi do a += math.pi * 2.0 end
    return a
end

local function rand()
    state.rng = (state.rng * 1664525 + 1013904223) % 4294967296
    return state.rng / 4294967296.0
end

local function rand_range(a, b)
    return a + (b - a) * rand()
end

local function col_copy(c)
    return { c[1], c[2], c[3] }
end

local function dir_from_angles(yaw, pitch)
    local cp = math.cos(pitch)
    return math.sin(yaw) * cp, math.sin(pitch), -math.cos(yaw) * cp
end

-- Quaternion helpers ---------------------------------------------------------

local function qmul(ax, ay, az, aw, bx, by, bz, bw)
    return aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz
end

local function qrot(qx, qy, qz, qw, vx, vy, vz)
    local tx = 2.0 * (qy * vz - qz * vy)
    local ty = 2.0 * (qz * vx - qx * vz)
    local tz = 2.0 * (qx * vy - qy * vx)
    return vx + qw * tx + (qy * tz - qz * ty),
        vy + qw * ty + (qz * tx - qx * tz),
        vz + qw * tz + (qx * ty - qy * tx)
end

-- Quaternion rotating a model whose local forward is -Z toward world yaw.
local function quat_look_yaw(yaw)
    local h = yaw * 0.5
    return 0.0, -math.sin(h), 0.0, math.cos(h)
end

local function quat_x(angle)
    local h = angle * 0.5
    return math.sin(h), 0.0, 0.0, math.cos(h)
end

local function quat_y(angle)
    local h = angle * 0.5
    return 0.0, math.sin(h), 0.0, math.cos(h)
end

local function quat_z(angle)
    local h = angle * 0.5
    return 0.0, 0.0, math.sin(h), math.cos(h)
end

local function add_chroma(v)
    if v > state.chroma then
        state.chroma = v
    end
end

local function add_shake(v)
    if v > state.shake then
        state.shake = v
    end
end

local function add_shock(radius, strength)
    if strength > state.shock_s then
        state.shock_s = strength
        state.shock_r = radius
        state.shock_dirty = true
    end
end

-- Applies material color/emissive/alpha to an already created gfx box.
local function paint_box(box, r, g, b, em, alpha)
    em = em or 1.6
    if alpha == nil then
        alpha = box._pa or box.alpha or 1.0
    end
    if box._pr == r and box._pg == g and box._pb == b and box._pem == em and box._pa == alpha then
        return
    end
    box._pr, box._pg, box._pb, box._pem, box._pa = r, g, b, em, alpha
    box.em = em
    box.r, box.g, box.b = r, g, b
    box.er, box.eg, box.eb = r * em, g * em, b * em
    box.alpha = alpha
    if box.scaled then
        moonlite.set_material(box.e, r, g, b, box.rough, box.metal, box.er, box.eg, box.eb, alpha)
    end
end

local function set_box_size(box, sx, sy, sz)
    if box._sx == sx and box._sy == sy and box._sz == sz then
        return
    end
    box._sx, box._sy, box._sz = sx, sy, sz
    box.sx, box.sy, box.sz = sx, sy, sz
    if box.scaled then
        pcall(moonlite.set_scale, box.e, sx, sy, sz)
    end
end

-- ---------------------------------------------------------------------------
-- world construction
-- ---------------------------------------------------------------------------

local function add_glow(x, y, z, sx, sy, sz, c, em, opts)
    opts = opts or {}
    opts.emissive = em or 1.6
    opts.roughness = opts.roughness or 0.45
    return gfx.box(x, y, z, sx, sy, sz, c[1], c[2], c[3], opts)
end

-- tint multiplier + emissive for each accent-tinted box created in build_world (order-sensitive).
local ACCENT_SPEC = {
    { 0.55, 0.80 }, { 0.55, 0.80 }, { 0.55, 0.80 }, { 0.55, 0.80 },
    { 0.65, 1.30 }, { 0.65, 1.30 }, { 0.65, 1.30 }, { 0.65, 1.30 }, { 0.65, 1.30 }, { 0.65, 1.30 },
    { 0.10, 0.14 }, { 0.15, 0.24 },
    { 0.62, 1.00 }, { 0.62, 1.00 },
    { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 },
    { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 }, { 0.48, 0.80 },
    { 0.62, 1.05 }, { 0.62, 1.05 }, { 0.62, 1.05 },
}

local function build_world()
    local W = state.world
    W.accent_boxes = {}
    W.spokes = {}

    -- Main deck: dark brushed alloy with cool reflections (SSR picks up the glow).
    gfx.box(0.0, -0.25, 0.0, 30.0, 0.5, 30.0, 0.026, 0.036, 0.064,
        { roughness = 0.22, metallic = 0.68, emissive = 0.10 })
    -- Lower hull skirt so the platform reads as a thick orbital slab.
    gfx.box(0.0, -0.72, 0.0, 31.4, 0.5, 31.4, 0.016, 0.022, 0.040,
        { roughness = 0.55, metallic = 0.4, emissive = 0.06 })
    gfx.box(0.0, -1.12, 0.0, 25.0, 0.36, 25.0, 0.018, 0.024, 0.042,
        { roughness = 0.6, metallic = 0.4, emissive = 0.05 })

    -- Floor grid inlay lines.
    for i = -3, 3 do
        if i ~= 0 then
            local p = i * 3.5
            gfx.box(p, 0.012, 0.0, 0.040, 0.025, 27.0, 0.06, 0.15, 0.27,
                { roughness = 0.45, metallic = 0.3, emissive = 0.42 })
            gfx.box(0.0, 0.012, p, 27.0, 0.025, 0.040, 0.06, 0.15, 0.27,
                { roughness = 0.45, metallic = 0.3, emissive = 0.42 })
        end
    end

    -- Perimeter guard rail + floating barrier glow.
    local rail_h = 1.0
    local rail_t = 0.42
    local rh = VISUAL_HALF + 0.22
    local rails = {
        { 0.0, -rh, 30.6, rail_t },
        { 0.0, rh, 30.6, rail_t },
        { -rh, 0.0, rail_t, 30.6 },
        { rh, 0.0, rail_t, 30.6 },
    }
    for _, r in ipairs(rails) do
        gfx.box(r[1], rail_h * 0.5, r[2], r[3], rail_h, r[4], 0.040, 0.052, 0.088,
            { roughness = 0.52, metallic = 0.4, emissive = 0.09 })
    end
    -- Glowing rail strips (accent tinted every wave) + floating energy lip.
    local strips = {
        { 0.0, -rh + 0.30, 30.2, 0.05, 0.05 },
        { 0.0, rh - 0.30, 30.2, 0.05, 0.05 },
        { -rh + 0.30, 0.0, 0.05, 0.05, 30.2 },
        { rh - 0.30, 0.0, 0.05, 0.05, 30.2 },
    }
    for _, s in ipairs(strips) do
        local b = add_glow(s[1], rail_h + 0.03, s[2], s[3], s[4], s[5],
            { state.accent[1] * 0.7, state.accent[2] * 0.7, state.accent[3] * 0.7 }, 1.3)
        W.accent_boxes[#W.accent_boxes + 1] = b
    end
    -- Rail posts every 4.4m.
    for i = 0, 6 do
        local p = -13.2 + i * 4.4
        local post_c = { 0.09, 0.11, 0.17 }
        for _, sgn in ipairs({ -1.0, 1.0 }) do
            gfx.box(p, 0.72, sgn * (rh + 0.05), 0.20, 1.44, 0.20, post_c[1], post_c[2], post_c[3],
                { roughness = 0.4, metallic = 0.65, emissive = 0.18 })
            gfx.box(sgn * (rh + 0.05), 0.72, p, 0.20, 1.44, 0.20, post_c[1], post_c[2], post_c[3],
                { roughness = 0.4, metallic = 0.65, emissive = 0.18 })
            -- tiny cap light
            add_glow(p, 1.50, sgn * (rh + 0.05), 0.10, 0.08, 0.10,
                (i % 2 == 0) and C_CYAN or C_AMBER, 1.4)
            add_glow(sgn * (rh + 0.05), 1.50, p, 0.10, 0.08, 0.10,
                (i % 2 == 0) and C_AMBER or C_CYAN, 1.4)
        end
    end

    -- Corner forge towers.
    local corner_data = {
        { -12.7, -12.7, C_CYAN },
        { 12.7, -12.7, C_AMBER },
        { -12.7, 12.7, C_AMBER },
        { 12.7, 12.7, C_CYAN },
    }
    for _, t in ipairs(corner_data) do
        local cx, cz, tc = t[1], t[2], t[3]
        gfx.box(cx, 0.45, cz, 2.9, 0.9, 2.9, 0.034, 0.044, 0.075,
            { roughness = 0.55, metallic = 0.4, emissive = 0.09 })
        gfx.box(cx, 3.2, cz, 1.85, 4.7, 1.85, 0.044, 0.056, 0.092,
            { roughness = 0.5, metallic = 0.42, emissive = 0.10 })
        gfx.box(cx, 5.9, cz, 2.25, 0.42, 2.25, 0.058, 0.072, 0.115,
            { roughness = 0.45, metallic = 0.5, emissive = 0.11 })
        gfx.box(cx, 6.9, cz, 0.42, 1.7, 0.42, 0.046, 0.058, 0.096,
            { roughness = 0.48, metallic = 0.45, emissive = 0.10 })
        -- beacon on top
        add_glow(cx, 7.95, cz, 0.42, 0.42, 0.42, tc, 1.15)
        -- vertical glow slits facing the arena on both inner faces
        local inward = (cx < 0) and 1.0 or -1.0
        local inz = (cz < 0) and 1.0 or -1.0
        add_glow(cx + inward * 0.95, 3.3, cz, 0.06, 3.2, 0.22, tc, 0.98)
        add_glow(cx, 3.3, cz + inz * 0.95, 0.22, 3.2, 0.06, tc, 0.98)
        -- base vents
        add_glow(cx + inward * 1.5, 0.45, cz, 0.08, 0.5, 1.0, tc, 0.92)
        add_glow(cx, 0.45, cz + inz * 1.5, 1.0, 0.5, 0.08, tc, 0.92)
    end

    -- Cover pillars around the arena (collision handled separately).
    for i = 1, PILLAR_COUNT do
        local ang = (i - 1) / PILLAR_COUNT * math.pi * 2.0
        local px = math.cos(ang) * PILLAR_RING
        local pz = math.sin(ang) * PILLAR_RING
        state.pillars[#state.pillars + 1] = { x = px, z = pz }
        gfx.box(px, 0.16, pz, 1.78, 0.32, 1.78, 0.044, 0.055, 0.092,
            { roughness = 0.55, metallic = 0.38, emissive = 0.08 })
        -- octagonal shaft from two overlapped rotated prisms
        gfx.box(px, 1.18, pz, 1.15, 1.72, 1.15, 0.048, 0.060, 0.100,
            { roughness = 0.5, metallic = 0.4, emissive = 0.10 })
        gfx.box(px, 1.18, pz, 1.15, 1.72, 1.15, 0.048, 0.060, 0.100,
            { yaw = math.pi * 0.25, roughness = 0.5, metallic = 0.4, emissive = 0.10 })
        -- cap + accent lamp
        gfx.box(px, 2.12, pz, 1.42, 0.16, 1.42, 0.062, 0.076, 0.122,
            { yaw = math.pi * 0.25, roughness = 0.48, metallic = 0.45, emissive = 0.10 })
        local lamp = add_glow(px, 2.24, pz, 0.62, 0.10, 0.62,
            { state.accent[1] * 0.75, state.accent[2] * 0.75, state.accent[3] * 0.75 }, 1.7)
        W.accent_boxes[#W.accent_boxes + 1] = lamp
        -- vertical glow slit facing the center
        local dx, dz = -math.cos(ang), -math.sin(ang)
        add_glow(px + dx * 0.57, 1.25, pz + dz * 0.57, 0.09, 1.0, 0.09,
            { 0.30, 0.50, 0.80 }, 0.95)
    end

    -- Central reactor emblem (floor plates, accent tinted).
    local diamond_big = add_glow(0.0, 0.026, 0.0, 6.4, 0.03, 6.4,
        { state.accent[1] * 0.10, state.accent[2] * 0.10, state.accent[3] * 0.10 }, 0.14,
        { yaw = math.pi * 0.25, roughness = 0.35, metallic = 0.5, alpha = 0.5 })
    W.accent_boxes[#W.accent_boxes + 1] = diamond_big
    local diamond_mid = add_glow(0.0, 0.034, 0.0, 4.6, 0.03, 4.6,
        { state.accent[1] * 0.15, state.accent[2] * 0.15, state.accent[3] * 0.15 }, 0.24,
        { yaw = math.pi * 0.25, roughness = 0.3, metallic = 0.5, alpha = 0.62 })
    W.accent_boxes[#W.accent_boxes + 1] = diamond_mid
    -- central core disc (two overlapped squares -> octagon)
    local core_a = add_glow(0.0, 0.043, 0.0, 1.5, 0.035, 1.5,
        { state.accent[1] * 0.62, state.accent[2] * 0.62, state.accent[3] * 0.62 }, 1.0,
        { roughness = 0.3, metallic = 0.4 })
    local core_b = add_glow(0.0, 0.045, 0.0, 1.5, 0.035, 1.5,
        { state.accent[1] * 0.62, state.accent[2] * 0.62, state.accent[3] * 0.62 }, 1.0,
        { yaw = math.pi * 0.25, roughness = 0.3, metallic = 0.4 })
    W.accent_boxes[#W.accent_boxes + 1] = core_a
    W.accent_boxes[#W.accent_boxes + 1] = core_b
    -- halo ring segments (12 short bars around radius 2.5, static)
    for i = 0, 11 do
        local a = i / 12.0 * math.pi * 2.0
        local hb = add_glow(math.cos(a) * 2.5, 0.05, math.sin(a) * 2.5, 0.40, 0.03, 0.09,
            { state.accent[1] * 0.48, state.accent[2] * 0.48, state.accent[3] * 0.48 }, 0.8,
            { yaw = -a + math.pi * 0.5, roughness = 0.35, metallic = 0.4 })
        W.accent_boxes[#W.accent_boxes + 1] = hb
    end
    -- Three slowly rotating reactor spokes (dynamic).
    for i = 1, 3 do
        local b = add_glow(0.0, 0.055, 0.0, 0.13, 0.03, 7.2,
            { state.accent[1] * 0.62, state.accent[2] * 0.62, state.accent[3] * 0.62 }, 1.05,
            { roughness = 0.3, metallic = 0.4 })
        W.accent_boxes[#W.accent_boxes + 1] = b
        W.spokes[i] = b
    end

    -- Gas giant + ring system far to the north.
    local PX, PY, PZ = 0.0, 19.5, -66.0
    local function sky_plate(dx, dy, w, h, c, em, angle, depth)
        return gfx.box(PX + dx, PY + dy, PZ + depth, w, h, 0.5, c[1], c[2], c[3], {
            emissive = em, roughness = 1.0, metallic = 0.0,
            qx = 0.0, qy = 0.0, qz = math.sin(angle * 0.5), qw = math.cos(angle * 0.5),
        })
    end
    sky_plate(0.0, 0.0, 17.5, 17.5, { 0.08, 0.12, 0.24 }, 0.55, math.pi * 0.25, -0.6)
    sky_plate(0.0, 0.0, 14.6, 14.6, { 0.14, 0.24, 0.46 }, 0.72, math.pi * 0.125, -0.4)
    sky_plate(0.0, 0.0, 12.4, 12.4, { 0.22, 0.40, 0.68 }, 0.85, math.pi * 0.25, -0.2)
    -- lit crescent band + amber storm bands
    sky_plate(-0.9, -0.8, 10.6, 2.1, { 0.48, 0.72, 0.96 }, 1.05, math.pi * 0.25, 0.0)
    sky_plate(0.6, 1.2, 9.4, 1.2, { 0.86, 0.56, 0.30 }, 0.95, math.pi * 0.25, 0.05)
    sky_plate(-0.4, 2.6, 8.0, 0.7, { 0.95, 0.68, 0.36 }, 0.9, math.pi * 0.25, 0.05)
    -- planet night-side shadow cap
    sky_plate(2.4, 2.6, 8.2, 8.2, { 0.05, 0.075, 0.16 }, 0.28, math.pi * 0.25, 0.1)
    -- tilted ring system
    local ring_c = { 0.42, 0.66, 0.95 }
    local ring_w = { 0.92, 0.70, 0.42 }
    local function ring_bar(len, thick, off, c, em, tilt, depth, dz)
        local h = tilt * 0.5
        return gfx.box(PX, PY + off, PZ + depth, len, thick, 0.45, c[1], c[2], c[3], {
            emissive = em, roughness = 1.0,
            qx = 0.0, qy = 0.0, qz = math.sin(h), qw = math.cos(h),
        })
    end
    ring_bar(46.0, 0.34, -0.5, ring_c, 0.85, -0.32, 0.4, 0)
    ring_bar(40.0, 0.46, -0.1, ring_w, 0.75, -0.32, 0.35, 0)
    ring_bar(34.0, 0.26, 0.4, ring_c, 0.65, -0.32, 0.3, 0)
    ring_bar(28.0, 0.32, 0.8, ring_w, 0.7, -0.32, 0.25, 0)

    -- Star field scattered across the far hemisphere.
    for i = 1, 30 do
        local a = (i * 2.399963) % (math.pi * 2.0)
        local el = 0.10 + ((i * 0.6180339) % 1.0) * 0.62
        local rad = 120.0
        local x = math.cos(a) * math.cos(el) * rad
        local y = math.sin(el) * rad * 0.72 + 4.0
        local z = math.sin(a) * math.cos(el) * rad
        local s = 0.22 + ((i * 0.37) % 1.0) * 0.34
        local c = (i % 5 == 0) and { 0.95, 0.75, 0.45 } or ((i % 3 == 0) and { 0.6, 0.75, 1.0 } or { 0.85, 0.92, 1.0 })
        gfx.box(x, y, z, s, s, s, c[1], c[2], c[3], {
            emissive = 1.35, roughness = 1.0, yaw = a * 0.7,
        })
    end

    -- Distant derelict pylons on both flanks for depth.
    local pylons = {
        { -36.0, 4.0, -34.0 },
        { 38.0, 2.5, -28.0 },
    }
    for _, p in ipairs(pylons) do
        gfx.box(p[1], p[2], p[3], 5.5, 1.2, 5.5, 0.045, 0.06, 0.10, { emissive = 0.4, roughness = 0.7 })
        gfx.box(p[1], p[2] + 5.5, p[3], 1.2, 9.0, 1.2, 0.05, 0.065, 0.11, { emissive = 0.45, roughness = 0.7 })
        gfx.box(p[1], p[2] + 10.4, p[3], 2.6, 0.6, 2.6, 0.06, 0.08, 0.13, { emissive = 0.5, roughness = 0.7 })
        add_glow(p[1], p[2] + 11.1, p[3], 0.5, 0.5, 0.5, (p[1] < 0) and C_CYAN or C_AMBER, 1.6)
    end

    for i = 1, #W.accent_boxes do
        local sp = ACCENT_SPEC[i]
        if sp then
            local box = W.accent_boxes[i]
            paint_box(box, state.accent[1] * sp[1], state.accent[2] * sp[1], state.accent[3] * sp[1], sp[2])
        end
    end
end

-- ---------------------------------------------------------------------------
-- pools and models
-- ---------------------------------------------------------------------------

local function make_part(x, y, z, sx, sy, sz, r, g, b, em, opts)
    opts = opts or {}
    opts.emissive = em or 0.5
    opts.roughness = opts.roughness or 0.45
    opts.metallic = opts.metallic or 0.55
    local box = gfx.box(x, -600.0, z, sx, sy, sz, r, g, b, opts)
    box._pr, box._pg, box._pb, box._pem, box._pa = r, g, b, em, opts.alpha or 1.0
    box._sx, box._sy, box._sz = sx, sy, sz
    return box
end

local function init_weapons()
    state.weapon_models = {}
    local PX, PY = 0.92, 0.86
    local function gz(oz)
        return oz * 1.05 + 0.07
    end
    local function add_gun_part(list, ox, oy, oz, sx, sy, sz, r, g, b, em, rough, metal)
        list[#list + 1] = {
            box = make_part(0.0, 0.0, 0.0, sx * 0.72, sy * 0.72, sz * 0.72, r, g, b, em,
                { roughness = rough or 0.48, metallic = metal or 0.42 }),
            ox = ox * PX, oy = oy * PY, oz = gz(oz),
        }
    end

    -- [1] Pulse rifle
    local rifle = {}
    local function rp(ox, oy, oz, sx, sy, sz, r, g, b, em, rough, metal)
        add_gun_part(rifle, ox, oy, oz, sx, sy, sz, r, g, b, em, rough, metal)
    end
    rp(0.26, -0.235, 0.72, 0.105, 0.125, 0.46, 0.085, 0.100, 0.150, 0.30, 0.4, 0.55)
    rp(0.26, -0.153, 0.76, 0.042, 0.038, 0.36, 0.055, 0.065, 0.100, 0.22, 0.4, 0.5)
    rp(0.222, -0.170, 0.76, 0.020, 0.014, 0.32, 0.25, 0.75, 0.95, 1.0, 0.3, 0.2)
    rp(0.26, -0.212, 1.00, 0.046, 0.046, 0.30, 0.100, 0.115, 0.160, 0.25)
    rp(0.26, -0.212, 1.16, 0.058, 0.058, 0.065, 0.25, 0.75, 0.95, 1.05, 0.3, 0.2)
    rp(0.196, -0.228, 0.74, 0.020, 0.032, 0.30, 0.25, 0.75, 0.95, 1.1, 0.3, 0.2)
    rp(0.285, -0.355, 0.55, 0.078, 0.15, 0.11, 0.060, 0.070, 0.100, 0.20)
    rp(0.26, -0.345, 0.76, 0.068, 0.13, 0.11, 0.075, 0.088, 0.125, 0.22)
    state.weapon_models[1] = {
        parts = rifle,
        muzzle_lx = 0.26 * PX,
        muzzle_ly = -0.212 * PY,
        muzzle_lz = gz(1.16) + 0.035,
    }

    -- [2] Scatter cannon
    local scatter = {}
    local function sp(ox, oy, oz, sx, sy, sz, r, g, b, em, rough, metal)
        add_gun_part(scatter, ox, oy, oz, sx, sy, sz, r, g, b, em, rough, metal)
    end
    sp(0.28, -0.26, 0.64, 0.145, 0.145, 0.40, 0.090, 0.085, 0.115, 0.28, 0.4, 0.55)
    sp(0.235, -0.180, 0.68, 0.022, 0.015, 0.28, 1.0, 0.58, 0.22, 1.0, 0.3, 0.2)
    sp(0.28, -0.225, 0.92, 0.115, 0.056, 0.28, 0.115, 0.105, 0.135, 0.22)
    sp(0.28, -0.288, 0.90, 0.095, 0.050, 0.24, 0.095, 0.088, 0.115, 0.22)
    sp(0.28, -0.255, 1.06, 0.100, 0.058, 0.055, 1.0, 0.55, 0.20, 1.05, 0.3, 0.2)
    sp(0.198, -0.252, 0.66, 0.020, 0.038, 0.24, 1.0, 0.58, 0.22, 1.05, 0.3, 0.2)
    sp(0.30, -0.375, 0.50, 0.082, 0.15, 0.12, 0.060, 0.070, 0.100, 0.20)
    sp(0.28, -0.345, 0.80, 0.125, 0.07, 0.15, 0.075, 0.078, 0.105, 0.22)
    state.weapon_models[2] = {
        parts = scatter,
        muzzle_lx = 0.28 * PX,
        muzzle_ly = -0.255 * PY,
        muzzle_lz = gz(1.06) + 0.03,
    }
end

local function init_enemy_pools()
    state.enemies = { mote = {}, stalker = {}, sentinel = {} }

    -- Motes: floating orbs with spinning wings and a single eye.
    for i = 1, 8 do
        local core = make_part(0, 0, 0, 0.62, 0.62, 0.62, 0.85, 0.22, 0.66, 1.15, { roughness = 0.3, metallic = 0.5 })
        local ring_a = make_part(0, 0, 0, 1.30, 0.065, 0.15, 0.90, 0.36, 0.78, 1.6, { roughness = 0.35, metallic = 0.3 })
        local ring_b = make_part(0, 0, 0, 1.02, 0.06, 0.13, 0.90, 0.36, 0.78, 1.6, { roughness = 0.35, metallic = 0.3 })
        local eye = make_part(0, 0, 0, 0.24, 0.24, 0.24, 0.98, 0.94, 1.0, 2.0, { roughness = 0.2, metallic = 0.1 })
        state.enemies.mote[i] = {
            kind = "mote", active = false,
            core = core, ring_a = ring_a, ring_b = ring_b, eye = eye,
            x = 0.0, y = 1.85, z = 0.0, hp = ENEMY_DEFS.mote.hp, max_hp = ENEMY_DEFS.mote.hp,
            radius = ENEMY_DEFS.mote.radius, hit_y = 1.85, hit_r = 0.68,
            orbit_a = 0.0, orbit_r = 7.0, orbit_dir = (i % 2 == 0) and 1.0 or -1.0,
            orb_speed = 0.5 + (i % 3) * 0.08, bob_p = i * 1.7, yaw = 0.0,
            think = 1.4 + (i % 4) * 0.35, windup = 0.0, flash = 0.0,
            hpbar_t = 0.0, death_t = 0.0, kx = 0.0, kz = 0.0,
        }
    end

    -- Stalkers: low quadruped hunters.
    local sc_body = { 0.17, 0.11, 0.25 }
    for i = 1, 6 do
        local body = make_part(0, 0, 0, 0.62, 0.42, 0.98, sc_body[1], sc_body[2], sc_body[3], 0.45, { roughness = 0.42, metallic = 0.55 })
        local head = make_part(0, 0, 0, 0.38, 0.30, 0.40, 0.21, 0.14, 0.31, 0.5, { roughness = 0.4, metallic = 0.5 })
        local fin = make_part(0, 0, 0, 0.10, 0.28, 0.54, 0.95, 0.28, 0.74, 1.8, { roughness = 0.35, metallic = 0.3 })
        local eye = make_part(0, 0, 0, 0.30, 0.055, 0.06, 0.98, 0.94, 1.0, 2.8, { roughness = 0.2, metallic = 0.1 })
        local tail = make_part(0, 0, 0, 0.14, 0.14, 0.46, 0.08, 0.07, 0.13, 0.35, { roughness = 0.45, metallic = 0.5 })
        state.enemies.stalker[i] = {
            kind = "stalker", active = false,
            body = body, head = head, fin = fin, eye = eye, tail = tail,
            x = 0.0, z = 0.0, hp = ENEMY_DEFS.stalker.hp, max_hp = ENEMY_DEFS.stalker.hp,
            radius = ENEMY_DEFS.stalker.radius, hit_y = 0.55, hit_r = 0.74,
            yaw = 0.0, state = "chase", state_t = 0.0, lunge_cd = 0.0,
            lunge_dx = 0.0, lunge_dz = -1.0, flash = 0.0, hpbar_t = 0.0,
            kx = 0.0, kz = 0.0, leg_p = i * 0.9,
        }
    end

    -- Sentinels: heavy bipedal gunners.
    for i = 1, 2 do
        local torso = make_part(0, 0, 0, 1.05, 1.15, 0.72, 0.15, 0.14, 0.20, 0.38, { roughness = 0.4, metallic = 0.62 })
        local chest = make_part(0, 0, 0, 0.60, 0.40, 0.08, 1.00, 0.60, 0.20, 1.15, { roughness = 0.35, metallic = 0.4 })
        local head = make_part(0, 0, 0, 0.40, 0.32, 0.40, 0.11, 0.11, 0.16, 0.32, { roughness = 0.4, metallic = 0.6 })
        local eye = make_part(0, 0, 0, 0.26, 0.07, 0.05, 1.00, 0.48, 0.16, 2.8, { roughness = 0.2, metallic = 0.1 })
        local sh_l = make_part(0, 0, 0, 0.38, 0.44, 0.52, 0.13, 0.12, 0.18, 0.36, { roughness = 0.4, metallic = 0.6 })
        local sh_r = make_part(0, 0, 0, 0.38, 0.44, 0.52, 0.13, 0.12, 0.18, 0.36, { roughness = 0.4, metallic = 0.6 })
        local leg_l = make_part(0, 0, 0, 0.30, 0.72, 0.40, 0.11, 0.10, 0.15, 0.30, { roughness = 0.45, metallic = 0.55 })
        local leg_r = make_part(0, 0, 0, 0.30, 0.72, 0.40, 0.11, 0.10, 0.15, 0.30, { roughness = 0.45, metallic = 0.55 })
        local cannon = make_part(0, 0, 0, 0.26, 0.26, 0.86, 0.12, 0.11, 0.16, 0.35, { roughness = 0.4, metallic = 0.65 })
        local muzzle = make_part(0, 0, 0, 0.16, 0.16, 0.08, 1.00, 0.48, 0.16, 2.5, { roughness = 0.25, metallic = 0.1 })
        state.enemies.sentinel[i] = {
            kind = "sentinel", active = false,
            torso = torso, chest = chest, head = head, eye = eye,
            sh_l = sh_l, sh_r = sh_r, leg_l = leg_l, leg_r = leg_r,
            cannon = cannon, muzzle = muzzle,
            x = 0.0, z = 0.0, hp = ENEMY_DEFS.sentinel.hp, max_hp = ENEMY_DEFS.sentinel.hp,
            radius = ENEMY_DEFS.sentinel.radius, hit_y = 1.22, hit_r = 1.02,
            yaw = 0.0, think = 2.0, windup = 0.0, volley = 0, volley_t = 0.0,
            flash = 0.0, hpbar_t = 0.0, kx = 0.0, kz = 0.0, stride = i * 1.3,
        }
    end
end

local function init_bullets_and_pickups()
    state.bullets = {}
    for i = 1, BULLET_MAX do
        local b = make_part(0.0, -600.0, 0.0, 0.26, 0.26, 0.26, 1.0, 0.3, 0.4, 2.4, { roughness = 0.25, metallic = 0.1 })
        state.bullets[i] = {
            box = b, active = false,
            x = 0.0, y = 1.3, z = 0.0, vx = 0.0, vy = 0.0, vz = 0.0,
            size = 0.26, damage = 8.0, life = 8.0, spin = i * 0.7,
        }
    end
    state.pickups = {}
    for i = 1, PICKUP_MAX do
        local box = make_part(0.0, -600.0, 0.0, 0.22, 0.22, 0.22, 0.14, 0.68, 0.40, 1.05, { roughness = 0.3, metallic = 0.2 })
        local cap = make_part(0.0, -600.0, 0.0, 0.28, 0.06, 0.28, 0.22, 0.82, 0.52, 1.0, { roughness = 0.35, metallic = 0.2 })
        state.pickups[i] = { box = box, cap = cap, active = false, x = 0.0, z = 0.0, t = 0.0, life = 12.0 }
    end
end

local function init_boss()
    local parts = {}
    local function bp(x, y, z, sx, sy, sz, r, g, b, em, opts)
        parts[#parts + 1] = {
            box = make_part(x, -600.0, y, sx, sy, sz, r, g, b, em, opts),
            ox = x, oy = y, oz = z,
        }
        return parts[#parts].box
    end
    local core = bp(0, 0, 0, 1.55, 1.55, 1.55, 0.055, 0.060, 0.100, 0.35, { roughness = 0.42, metallic = 0.5 })
    local inner = bp(0, 0, 0, 0.88, 0.88, 0.52, 0.50, 0.88, 1.00, 1.2, { roughness = 0.3, metallic = 0.35 })
    local eye = make_part(0.0, -600.0, 0.0, 0.46, 0.46, 0.16, 1.00, 0.78, 0.34, 1.5, { roughness = 0.25, metallic = 0.2 })
    state.boss = {
        active = false, dying = false,
        x = 0.0, y = 3.25, z = 0.0,
        hp = BOSS_HP, max_hp = BOSS_HP, phase = 1,
        state = "idle", state_t = 0.0, idle_t = 1.0,
        cycle = 0, spin = 0.0, spin_speed = 0.65,
        flash = 0.0, face_yaw = 0.0,
        hit_r = 1.52,
        ring_shots = 0, aimed_shots = 0, spiral_emit = 0.0, spiral_ang = 0.0,
        laser_ang = 0.0, laser_dir = 1.0, laser_on = false, laser_warn = false, laser_cd = 0.0,
        intro_t = 0.0, death_t = 0.0, death_emit = 0.0,
        phase_shift = 0.0, summoned = 0,
        core = core, inner = inner, eye = eye,
        shell_boxes = {}, arm_boxes = {}, turret_boxes = {}, vent_boxes = {},
    }
    local b = state.boss
    for i = 1, 4 do
        b.arm_boxes[i] = make_part(0, -600, 0, 0.22, 0.16, 2.35, 0.075, 0.085, 0.14, 0.3,
            { roughness = 0.45, metallic = 0.45 })
        b.shell_boxes[i] = make_part(0, -600, 0, 0.82, 0.82, 0.19, 0.062, 0.072, 0.122, 0.3,
            { roughness = 0.48, metallic = 0.42 })
        b.vent_boxes[i] = make_part(0, -600, 0, 0.40, 0.10, 0.22, 1.0, 0.62, 0.24, 1.0,
            { roughness = 0.35, metallic = 0.2 })
    end
    for i = 1, 2 do
        b.turret_boxes[i] = make_part(0, -600, 0, 0.30, 0.30, 0.30, 1.00, 0.60, 0.20, 1.2,
            { roughness = 0.3, metallic = 0.3 })
    end
    b.crown = make_part(0, -600, 0, 0.24, 0.8, 0.24, 0.060, 0.070, 0.115, 0.3, { roughness = 0.45, metallic = 0.45 })
    b.crown_light = make_part(0, -600, 0, 0.15, 0.15, 0.15, 1.00, 0.78, 0.34, 1.5, { roughness = 0.25, metallic = 0.2 })

    -- Boss sweep laser (warning + active shares two boxes).
    state.beam = {
        outer = make_part(0, -600, 0, 0.16, 0.16, 1.0, 1.0, 0.2, 0.24, 1.6, { roughness = 0.5, metallic = 0.0 }),
        inner = make_part(0, -600, 0, 0.06, 0.06, 1.0, 1.0, 0.92, 0.85, 2.0, { roughness = 0.5, metallic = 0.0 }),
        on = false,
    }
end

local function init_pools()
    fx.init()
    init_weapons()
    init_enemy_pools()
    init_bullets_and_pickups()
    init_boss()
end

-- ---------------------------------------------------------------------------
-- forward declarations for mutually recursive gameplay functions
-- ---------------------------------------------------------------------------

local emit_state
local set_banner
local start_run
local finish_run
local damage_player
local damage_enemy
local kill_enemy
local spawn_bullet
local spawn_pickup
local damage_boss
local start_wave
local start_boss_wave
local begin_boss_death
local on_player_dead
local fire_weapon
local step_reload

-- ---------------------------------------------------------------------------
-- collision / ray helpers
-- ---------------------------------------------------------------------------

local function resolve_pillars(x, z, radius)
    for i = 1, #state.pillars do
        local pl = state.pillars[i]
        local dx, dz = x - pl.x, z - pl.z
        local d2 = dx * dx + dz * dz
        local min_d = PILLAR_RADIUS + radius
        if d2 < min_d * min_d then
            local d = math.sqrt(d2)
            if d < 1e-4 then
                dx, dz, d = 1.0, 0.0, 1.0
            end
            x = pl.x + dx / d * min_d
            z = pl.z + dz / d * min_d
        end
    end
    return x, z
end

local function alive_enemy_count()
    local n = 0
    for _, pool in pairs(state.enemies) do
        for i = 1, #pool do
            if pool[i].active then n += 1 end
        end
    end
    return n
end

-- Ray-sphere intersection, direction assumed normalized. Returns t or nil.
local function ray_sphere(ox, oy, oz, dx, dy, dz, cx, cy, cz, r)
    local mx, my, mz = ox - cx, oy - cy, oz - cz
    local b = mx * dx + my * dy + mz * dz
    local c = mx * mx + my * my + mz * mz - r * r
    local disc = b * b - c
    if disc < 0.0 then return nil end
    local sq = math.sqrt(disc)
    local t = -b - sq
    if t < 0.0 then t = -b + sq end
    if t < 0.0 then return nil end
    return t
end

-- Segment (0..1) against cover pillar cylinders; returns smallest blocking t or nil.
local function ray_pillar_block(ox, oy, oz, tx, ty, tz)
    local dx, dz = tx - ox, tz - oz
    local dy = ty - oy
    local a = dx * dx + dz * dz
    if a < 1e-8 then return nil end
    local best = nil
    for i = 1, #state.pillars do
        local pl = state.pillars[i]
        local cxp, czp = pl.x - ox, pl.z - oz
        local r = PILLAR_RADIUS + 0.03
        local c = cxp * cxp + czp * czp - r * r
        local b = dx * cxp + dz * czp
        local disc = b * b - a * c
        if disc >= 0.0 then
            local sq = math.sqrt(disc)
            local t0 = (-b - sq) / a
            local t1 = (-b + sq) / a
            if t1 > 0.0 and t0 < 1.0 then
                local tt = math.max(t0, 0.0)
                if tt <= 1.0 then
                    local hy = oy + dy * tt
                    if hy <= PILLAR_HEIGHT + 0.04 and hy >= -0.3 then
                        if best == nil or tt < best then
                            best = tt
                        end
                    end
                end
            end
        end
    end
    return best
end

local function los_blocked_2d(ax, az, bx, bz)
    local dx, dz = bx - ax, bz - az
    local a = dx * dx + dz * dz
    if a < 1e-8 then return false end
    for i = 1, #state.pillars do
        local pl = state.pillars[i]
        local cx, cz = pl.x - ax, pl.z - az
        local c = cx * cx + cz * cz - PILLAR_RADIUS * PILLAR_RADIUS
        local b = dx * cx + dz * cz
        local disc = b * b - a * c
        if disc >= 0.0 then
            local sq = math.sqrt(disc)
            local t0 = (-b - sq) / a
            local t1 = (-b + sq) / a
            if t1 > 0.0 and t0 < 1.0 then
                return true
            end
        end
    end
    return false
end

local function bound_segment_t(ox, oz, dx, dz, max_t, half)
    local t = max_t
    if dx > 1e-5 then
        t = math.min(t, (half - ox) / dx)
    elseif dx < -1e-5 then
        t = math.min(t, (-half - ox) / dx)
    end
    if dz > 1e-5 then
        t = math.min(t, (half - oz) / dz)
    elseif dz < -1e-5 then
        t = math.min(t, (-half - oz) / dz)
    end
    return math.max(t, 0.0)
end

local function set_cam_basis(ex, ey, ez, yaw, pitch)
    local cy, sy = math.cos(yaw), math.sin(yaw)
    local cp, sp = math.cos(pitch), math.sin(pitch)
    local fx_, fy_, fz_ = sy * cp, sp, -cy * cp
    local rx_, rz_ = cy, sy
    local ux_ = -rz_ * fy_
    local uy_ = rz_ * fx_ - rx_ * fz_
    local uz_ = rx_ * fy_
    local cam = state.cam
    cam.ex, cam.ey, cam.ez = ex, ey, ez
    cam.fx, cam.fy, cam.fz = fx_, fy_, fz_
    cam.rx, cam.ry, cam.rz = rx_, 0.0, rz_
    cam.ux, cam.uy, cam.uz = ux_, uy_, uz_
    local hy, hp = yaw * 0.5, pitch * 0.5
    local ch, sh = math.cos(hy), math.sin(hy)
    local cp2, sp2 = math.cos(hp), math.sin(hp)
    cam.qx, cam.qy, cam.qz, cam.qw = ch * sp2, sh * cp2, 0.0, ch * cp2
    moonlite.set_camera(ex, ey, ez, ex + fx_ * 4.0, ey + fy_ * 4.0, ez + fz_ * 4.0)
end

-- World point -> screen (sx, sy, depth) or nil when behind / far outside view.
local function project_point(wx, wy, wz)
    local cam = state.cam
    local vx, vy, vz = wx - cam.ex, wy - cam.ey, wz - cam.ez
    local x = vx * cam.rx + vz * cam.rz
    local y = vx * cam.ux + vy * cam.uy + vz * cam.uz
    local z = vx * cam.fx + vy * cam.fy + vz * cam.fz
    if z <= 0.15 then return nil end
    local th = math.tan(FOV_Y * 0.5)
    local aspect = ui.W / math.max(1.0, ui.H)
    local nx = x / (z * th * aspect)
    local ny = y / (z * th)
    if nx < -1.4 or nx > 1.4 or ny < -1.4 or ny > 1.4 then return nil end
    return (nx * 0.5 + 0.5) * ui.W, (1.0 - (ny * 0.5 + 0.5)) * ui.H, z
end

-- ---------------------------------------------------------------------------
-- player + weapons
-- ---------------------------------------------------------------------------

local function reset_player()
    state.player = {
        x = 0.0, z = 10.2, yaw = 0.0, pitch = 0.0,
        vx = 0.0, vz = 0.0,
        hp = 100.0, max_hp = 100.0,
        focus = 100.0, focus_active = false,
        overdrive = 0.0, od_time = 0.0,
        dash_cd = 0.0, dash_t = 0.0, dash_dx = 0.0, dash_dz = -1.0, invuln = 0.0,
        weapon = 1, ammo = { WEAPON_DEFS[1].mag, WEAPON_DEFS[2].mag },
        fire_cd = 0.0, reloading = false, reload_t = 0.0, reload_dur = 0.0,
        switch_t = 0.0,
        spread = 0.0, recoil_p = 0.0, recoil_yaw = 0.0, kick = 0.0,
        bob_t = 0.0, bob_amp = 0.0,
        flash_t = 0.0, hurt_t = 0.0,
        muzzle_x = 0.28, muzzle_y = 1.46, muzzle_z = 9.2,
        shots = 0, hits = 0, kills = 0,
        streak = 0, streak_t = 0.0, best_streak = 0,
        score = 0, damage_taken = 0.0,
        ai_orbit_dir = 1.0, ai_side = 1.0,
        was_fire_down = false,
    }
end

step_reload = function()
    local p = state.player
    if p.reloading then return end
    local def = WEAPON_DEFS[p.weapon]
    if p.ammo[p.weapon] >= def.mag then return end
    p.reloading = true
    p.reload_dur = def.reload
    p.reload_t = def.reload
    sfx("reload")
end

local function park_enemy(e)
    if e.kind == "mote" then
        gfx.park(e.core); gfx.park(e.ring_a); gfx.park(e.ring_b); gfx.park(e.eye)
    elseif e.kind == "stalker" then
        gfx.park(e.body); gfx.park(e.head); gfx.park(e.fin); gfx.park(e.eye); gfx.park(e.tail)
    elseif e.kind == "sentinel" then
        gfx.park(e.torso); gfx.park(e.chest); gfx.park(e.head); gfx.park(e.eye)
        gfx.park(e.sh_l); gfx.park(e.sh_r); gfx.park(e.leg_l); gfx.park(e.leg_r)
        gfx.park(e.cannon); gfx.park(e.muzzle)
    end
end

local function park_boss()
    local b = state.boss
    gfx.park(b.core); gfx.park(b.inner); gfx.park(b.eye)
    for i = 1, #b.arm_boxes do gfx.park(b.arm_boxes[i]) end
    for i = 1, #b.shell_boxes do gfx.park(b.shell_boxes[i]) end
    for i = 1, #b.turret_boxes do gfx.park(b.turret_boxes[i]) end
    for i = 1, #b.vent_boxes do gfx.park(b.vent_boxes[i]) end
    gfx.park(b.crown); gfx.park(b.crown_light)
end

local function clear_pools()
    for _, pool in pairs(state.enemies) do
        for i = 1, #pool do
            local e = pool[i]
            if e.active then
                e.active = false
                park_enemy(e)
            end
        end
    end
    for i = 1, BULLET_MAX do
        local b = state.bullets[i]
        if b.active then
            b.active = false
            gfx.park(b.box)
        end
    end
    for i = 1, PICKUP_MAX do
        local pk = state.pickups[i]
        if pk.active then
            pk.active = false
            gfx.park(pk.box)
            gfx.park(pk.cap)
        end
    end
    local boss = state.boss
    if boss.active then
        boss.active = false
        boss.dying = false
        park_boss()
    end
    local beam = state.beam
    if beam.on then
        beam.on = false
        gfx.park(beam.outer)
        gfx.park(beam.inner)
    end
    state.pending = {}
    state.wave_state = "idle"
    state.wave = 0
    state.wave_timer = 0.0
    state.banner = nil
end

on_player_dead = function()
    if state.mode ~= "playing" then return end
    state.mode = "dead"
    state.end_t = 0.0
    state.paused = false
    state.pending = {}
    local p = state.player
    p.reloading = false
    p.focus_active = false
    add_chroma(0.75)
    add_shake(0.6)
    sfx("death")
    if state.is_web and not state.autoplay then
        moonlite.set_mouse_capture(false)
    end
    if state.autoplay then
        test.fail("autoplay player died")
    end
    emit_state(true)
end

damage_player = function(amount, src_x, src_z)
    local p = state.player
    if state.mode ~= "playing" then return end
    if p.invuln > 0.0 or p.dash_t > 0.0 then return end
    p.hp -= amount
    p.damage_taken += amount
    p.hurt_t = 0.55
    p.invuln = 0.15
    state.hurt_dir_ang = math.atan2(src_x - p.x, -(src_z - p.z))
    state.hurt_dir_t = 1.0
    add_shake(0.34 + amount * 0.010)
    add_chroma(0.42 + amount * 0.008)
    fx.add_flash(p.x + rand_range(-0.3, 0.3), 1.35, p.z + rand_range(-0.3, 0.3), 0.22, 1.0, 0.25, 0.25, 0.14)
    sfx("hurt")
    if p.hp <= 0.0 then
        p.hp = 0.0
        on_player_dead()
    end
end

spawn_pickup = function(x, z)
    if math.abs(x) > ARENA_HALF - 0.6 or math.abs(z) > ARENA_HALF - 0.6 then
        x = clamp(x, -ARENA_HALF + 0.8, ARENA_HALF - 0.8)
        z = clamp(z, -ARENA_HALF + 0.8, ARENA_HALF - 0.8)
    end
    x, z = resolve_pillars(x, z, 0.6)
    for i = 1, PICKUP_MAX do
        local pk = state.pickups[i]
        if not pk.active then
            pk.active = true
            pk.x, pk.z = x, z
            pk.t = 0.0
            pk.life = 12.0
            return pk
        end
    end
    return nil
end

spawn_bullet = function(x, y, z, dx, dz, speed, damage, size, color, life)
    local l = math.sqrt(dx * dx + dz * dz)
    if l < 1e-5 then dx, dz, l = 0.0, -1.0, 1.0 end
    for i = 1, BULLET_MAX do
        local b = state.bullets[i]
        if not b.active then
            b.active = true
            b.x, b.y, b.z = x, y, z
            b.vx, b.vz = dx / l * speed, dz / l * speed
            b.damage = damage
            b.size = size
            b.life = life or 9.0
            paint_box(b.box, color[1], color[2], color[3], 2.5)
            set_box_size(b.box, size, size, size)
            return b
        end
    end
    return nil
end

fire_weapon = function(raw_dt)
    local p = state.player
    local def = WEAPON_DEFS[p.weapon]
    local eye_x, eye_y, eye_z = p.x, EYE_HEIGHT, p.z
    local aim_yaw = p.yaw
    local aim_pitch = p.pitch + p.recoil_p
    local move_k = clamp(math.sqrt(p.vx * p.vx + p.vz * p.vz) / MOVE_SPEED, 0.0, 1.0)
    local total_spread = def.spread + p.spread + def.spread_move * move_k
    local dmg_mul = (p.od_time > 0.0) and OVERDRIVE_DAMAGE or 1.0
    local mx0, my0, mz0 = p.muzzle_x, p.muzzle_y, p.muzzle_z
    local hits_this = 0

    for i = 1, def.pellets do
        local r = total_spread * math.sqrt(rand())
        local ang = rand() * math.pi * 2.0
        local sy = aim_yaw + math.cos(ang) * r
        local sp = aim_pitch + math.sin(ang) * r
        local dx, dy, dz = dir_from_angles(sy, sp)

        -- nearest hostile hit
        local best_t = def.range
        local best_kind = nil
        local best_e = nil
        for kind, pool in pairs(state.enemies) do
            for j = 1, #pool do
                local e = pool[j]
                if e.active then
                    local t = ray_sphere(eye_x, eye_y, eye_z, dx, dy, dz, e.x, e.hit_y, e.z, e.hit_r)
                    if t and t < best_t then
                        best_t = t
                        best_kind = kind
                        best_e = e
                    end
                end
            end
        end
        local b = state.boss
        if b.active and not b.dying and b.state ~= "intro" then
            local t = ray_sphere(eye_x, eye_y, eye_z, dx, dy, dz, b.x, b.y, b.z, b.hit_r)
            if t and t < best_t then
                best_t = t
                best_kind = "boss"
                best_e = b
            end
        end

        -- bound to arena / ground / cover
        local end_t = best_t
        local wall_t = bound_segment_t(eye_x, eye_z, dx, dz, def.range, VISUAL_HALF - 0.12)
        if wall_t < end_t then end_t = wall_t end
        if dy < -1e-4 then
            local ground_t = -eye_y / dy
            if ground_t > 0.0 and ground_t < end_t then end_t = ground_t end
        end
        local hit_x, hit_y, hit_z = eye_x + dx * end_t, eye_y + dy * end_t, eye_z + dz * end_t
        local t_p = ray_pillar_block(eye_x, eye_y, eye_z, hit_x, hit_y, hit_z)
        local hit_pillar = false
        if t_p and t_p < 1.0 then
            -- cover column stands between the eye and the previous target
            local d_p = end_t * t_p
            hit_x = eye_x + dx * d_p
            hit_y = eye_y + dy * d_p
            hit_z = eye_z + dz * d_p
            hit_pillar = true
            best_kind = nil
            best_e = nil
        end

        if best_kind == "boss" then
            hits_this += 1
            damage_boss(def.damage * dmg_mul, hit_x, hit_y, hit_z)
            if def.pellets > 1 then
                fx.add_flash(hit_x, hit_y, hit_z, 0.14, 1.0, 0.8, 0.45, 0.11)
            end
        elseif best_kind ~= nil then
            hits_this += 1
            damage_enemy(best_e, def.damage * dmg_mul, hit_x, hit_y, hit_z, dx, dz)
        elseif hit_pillar then
            fx.add_flash(hit_x, hit_y, hit_z, 0.13, 0.85, 0.9, 1.0, 0.1,
                rand_range(-1.5, 1.5), rand_range(0.5, 2.0), rand_range(-1.5, 1.5), 5.0)
        end

        -- tracer from muzzle (fallback slightly ahead of the eye if not ready)
        local tx0, ty0, tz0 = mx0, my0, mz0
        if math.abs(tx0) < 1e-4 and math.abs(tz0) < 1e-4 then
            tx0, ty0, tz0 = eye_x + dx * 0.9, eye_y - 0.12, eye_z + dz * 0.9
        end
        local c = def.color
        fx.add_tracer(tx0, ty0, tz0, hit_x, hit_y, hit_z, c[1], c[2], c[3], def.tracer_w, def.tracer_life)
    end

    p.shots += def.pellets
    p.hits += hits_this

    -- muzzle flash + recoil + feedback
    local col = def.color
    fx.add_flash(mx0, my0, mz0, 0.16 + 0.07 * def.kick, col[1], col[2], col[3], 0.055, 0, 0, 0, 0)
    fx.add_flash(mx0, my0, mz0, 0.09 + 0.04 * def.kick, 1.0, 0.95, 0.82, 0.04, 0, 0, 0, 0)
    state.muzzle_t = 0.06
    p.flash_t = 0.06
    p.recoil_p = math.min(0.28, p.recoil_p + def.recoil)
    p.recoil_yaw += (rand() * 2.0 - 1.0) * def.yaw_kick
    p.kick = math.min(2.0, p.kick + def.kick)
    p.spread = math.min(def.spread_max, p.spread + def.spread_step)
    add_shake(0.05 * def.kick + 0.03)
    sfx(def.sfx)
end

damage_enemy = function(e, dmg, hx, hy, hz, dirx, dirz)
    if not e.active then return end
    e.hp -= dmg
    e.flash = 0.09
    e.hpbar_t = 2.6
    state.hitmarker_t = 0.13
    state.hitmarker_kill = false
    local p = state.player
    p.overdrive = math.min(100.0, p.overdrive + dmg * 0.05)
    local col = (e.kind == "mote") and C_MAGENTA or ((e.kind == "stalker") and C_MAGENTA or C_ORANGE)
    fx.add_flash(hx, hy, hz, 0.15, 1.0, 0.92, 0.78, 0.1,
        rand_range(-2.0, 2.0), rand_range(0.6, 2.4), rand_range(-2.0, 2.0), 6.0)
    fx.add_flash(hx, hy, hz, 0.11, col[1], col[2], col[3], 0.12,
        dirx * 1.5, rand_range(0.2, 1.2), dirz * 1.5, 3.0)
    gfx.emit(hx, hy, hz, 3, col[1], col[2], col[3], 1.0, 3.0, 0.09, 0.3)
    local kb = (e.kind == "mote") and 2.6 or ((e.kind == "stalker") and 1.5 or 0.45)
    e.kx += dirx * kb
    e.kz += dirz * kb
    if (state.hit_sfx_t or 0.0) <= 0.0 then
        state.hit_sfx_t = 0.055
        sfx("hit")
    end
    if e.hp <= 0.0 then
        kill_enemy(e, hx, hy, hz)
    end
end

kill_enemy = function(e, hx, hy, hz)
    if not e.active then return end
    e.active = false
    e.hpbar_t = 0.0
    local ex = e.x
    local ez = e.z
    local ey = (e.kind == "mote") and e.y or ((e.kind == "stalker") and 0.6 or 1.3)
    local col = (e.kind == "sentinel") and C_ORANGE or C_MAGENTA
    park_enemy(e)
    fx.add_ring(ex, 0.07, ez, 1.35, col[1], col[2], col[3], 0.34, 0.45, 0.06)
    fx.add_ring(ex, 0.08, ez, 0.72, 1.0, 0.82, 0.66, 0.22, 0.5, 0.05)
    for i = 1, 6 do
        fx.add_flash(ex + rand_range(-0.45, 0.45), ey + rand_range(-0.3, 0.45), ez + rand_range(-0.45, 0.45),
            rand_range(0.11, 0.24), col[1], col[2], col[3], rand_range(0.22, 0.42),
            rand_range(-3.0, 3.0), rand_range(0.6, 3.6), rand_range(-3.0, 3.0), 7.0)
    end
    gfx.emit(ex, ey, ez, 14, col[1], col[2], col[3], 1.5, 5.0, 0.14, 0.5)
    gfx.shock(ex, ey, ez, 2.6, 0.7)
    add_chroma(0.22)
    add_shake(0.22)

    local p = state.player
    p.kills += 1
    p.streak += 1
    p.streak_t = 3.2
    if p.streak > p.best_streak then
        p.best_streak = p.streak
    end
    local mult = 1.0 + math.min(p.streak - 1, 10) * 0.1
    p.score += math.floor(ENEMY_DEFS[e.kind].score * mult)
    p.overdrive = math.min(100.0, p.overdrive + ((e.kind == "sentinel") and 16.0 or 11.0))
    state.hitmarker_t = 0.22
    state.hitmarker_kill = true
    sfx("kill")

    local chance = (p.hp < 65.0) and 0.30 or 0.12
    if rand() < chance then
        spawn_pickup(ex, ez)
    end
end

-- ---------------------------------------------------------------------------
-- enemy spawning & AI
-- ---------------------------------------------------------------------------

local function spawn_enemy(kind, x, z)
    local pool = state.enemies[kind]
    local def = ENEMY_DEFS[kind]
    local e = nil
    for i = 1, #pool do
        if not pool[i].active then
            e = pool[i]
            break
        end
    end
    if not e then return nil end
    x = clamp(x, -ARENA_HALF + 0.4, ARENA_HALF - 0.4)
    z = clamp(z, -ARENA_HALF + 0.4, ARENA_HALF - 0.4)
    x, z = resolve_pillars(x, z, (kind == "mote") and 0.2 or (def.radius + 0.4))
    e.active = true
    e.x, e.z = x, z
    e.hp = def.hp
    e.max_hp = def.hp
    e.flash = 0.0
    e.hpbar_t = 0.0
    e.kx, e.kz = 0.0, 0.0
    e._pv = -1
    if kind == "mote" then
        e.y = 1.85
        e.think = 1.15 + rand() * 0.75
        e.windup = 0.0
        e.orbit_dir = (rand() < 0.5) and 1.0 or -1.0
        e.move_speed = 2.1
        e.yaw = math.atan2(state.player.x - x, -(state.player.z - z))
    elseif kind == "stalker" then
        e.state = "chase"
        e.state_t = 0.0
        e.lunge_cd = 1.0 + rand() * 0.5
        e.yaw = math.atan2(state.player.x - x, -(state.player.z - z))
    elseif kind == "sentinel" then
        e.think = 1.7 + rand() * 0.6
        e.windup = 0.0
        e.volley = 0
        e.volley_t = 0.0
    end
    local c = (kind == "sentinel") and C_ORANGE or C_MAGENTA
    fx.add_ring(x, 0.07, z, 1.25, c[1], c[2], c[3], 0.4, 0.7, 0.05)
    fx.add_flash(x, (kind == "stalker") and 0.6 or 1.3, z, 0.3, c[1], c[2], c[3], 0.18)
    gfx.emit(x, 1.0, z, 8, c[1], c[2], c[3], 1.0, 3.5, 0.1, 0.4)
    if (state.portal_sfx_t or 0.0) <= 0.0 then
        state.portal_sfx_t = 0.12
        sfx("portal")
    end
    return e
end

local function find_boss_add_spot(base_ang, radius)
    local bx, bz = state.boss.x, state.boss.z
    local best_x, best_z = 0.0, 0.0
    for k = 0, 7 do
        local a = base_ang + k * 0.785
        local x = clamp(bx + math.cos(a) * radius, -ARENA_HALF + 0.6, ARENA_HALF - 0.6)
        local z = clamp(bz + math.sin(a) * radius, -ARENA_HALF + 0.6, ARENA_HALF - 0.6)
        local x2, z2 = resolve_pillars(x, z, 1.2)
        if math.abs(x2 - x) < 0.02 and math.abs(z2 - z) < 0.02 then
            return x, z
        end
        best_x, best_z = x2, z2
    end
    return best_x, best_z
end

local function update_mote(e, sim_dt)
    local p = state.player
    local dx, dz = e.x - p.x, e.z - p.z
    local dist = math.sqrt(dx * dx + dz * dz)
    if dist < 1e-3 then
        dx, dz, dist = 1.0, 0.0, 1.0
    end
    local nx, nz = dx / dist, dz / dist
    local tx_, tz_ = -nz * e.orbit_dir, nx * e.orbit_dir
    local radial = 0.0
    local want = 7.2
    if dist < want - 0.7 then
        radial = 1.0
    elseif dist > want + 0.9 then
        radial = -1.0
    end
    local vx = (tx_ + nx * radial * 0.8) * e.move_speed
    local vz = (tz_ + nz * radial * 0.8) * e.move_speed
    -- keep inside the arena
    local edge = 12.4
    if e.x > edge then vx -= (e.x - edge) * 3.0 end
    if e.x < -edge then vx -= (e.x + edge) * 3.0 end
    if e.z > edge then vz -= (e.z - edge) * 3.0 end
    if e.z < -edge then vz -= (e.z + edge) * 3.0 end
    -- drift away from cover pillars
    for i = 1, #state.pillars do
        local pl = state.pillars[i]
        local px, pz = e.x - pl.x, e.z - pl.z
        local d2 = px * px + pz * pz
        local rr = PILLAR_RADIUS + 1.15
        if d2 < rr * rr and d2 > 1e-4 then
            local d = math.sqrt(d2)
            local push = (rr - d) * 4.0
            vx += px / d * push
            vz += pz / d * push
        end
    end
    e.kx = approach(e.kx, 0.0, 11.0 * sim_dt)
    e.kz = approach(e.kz, 0.0, 11.0 * sim_dt)
    e.x += (vx + e.kx) * sim_dt
    e.z += (vz + e.kz) * sim_dt
    e.x = clamp(e.x, -ARENA_HALF + 0.3, ARENA_HALF - 0.3)
    e.z = clamp(e.z, -ARENA_HALF + 0.3, ARENA_HALF - 0.3)
    e.y = 1.85 + math.sin(state.time * 2.1 + e.bob_p) * 0.28
    e.yaw = math.atan2(p.x - e.x, -(p.z - e.z))
    e.flash = math.max(0.0, e.flash - sim_dt)
    e.hpbar_t = math.max(0.0, e.hpbar_t - sim_dt)

    if e.windup > 0.0 then
        e.windup -= sim_dt
        if e.windup <= 0.0 then
            local ax, az = p.x - e.x, p.z - e.z
            local al = math.sqrt(ax * ax + az * az)
            if al < 1e-3 then ax, az, al = 0.0, -1.0, 1.0 end
            spawn_bullet(e.x, e.y - 0.35, e.z, ax / al, az / al, 7.2, 8.0, 0.24, C_MAGENTA, 8.0)
            e.think = 2.2 + rand() * 0.85
        end
    else
        e.think -= sim_dt
        if e.think <= 0.0 then
            e.windup = 0.62
        end
    end
end

local function update_stalker(e, sim_dt)
    local p = state.player
    local dx, dz = p.x - e.x, p.z - e.z
    local dist = math.sqrt(dx * dx + dz * dz)
    if dist < 1e-3 then dx, dz, dist = 0.0, -1.0, 1.0 end
    local nx, nz = dx / dist, dz / dist
    if e.state == "chase" or e.state == "windup" then
        e.yaw = math.atan2(dx, -dz)
    end
    e.lunge_cd = math.max(0.0, e.lunge_cd - sim_dt)
    e.flash = math.max(0.0, e.flash - sim_dt)
    e.hpbar_t = math.max(0.0, e.hpbar_t - sim_dt)
    local speed = 0.0
    if e.state == "chase" then
        speed = 5.3
        if dist < 3.5 and e.lunge_cd <= 0.0 then
            e.state = "windup"
            e.state_t = 0.5
        end
    elseif e.state == "windup" then
        e.state_t -= sim_dt
        speed = 0.9
        if e.state_t <= 0.0 then
            e.state = "lunge"
            e.state_t = 0.34
            e.lunge_dx, e.lunge_dz = nx, nz
            e.yaw = math.atan2(nx, -nz)
            sfx("stalker")
        end
    elseif e.state == "lunge" then
        e.state_t -= sim_dt
        speed = 13.5
        if dist < 1.15 then
            damage_player(14.0, e.x, e.z)
            e.state = "recover"
            e.state_t = 0.62
            e.lunge_cd = 1.25
        end
        if e.state == "lunge" and e.state_t <= 0.0 then
            e.state = "recover"
            e.state_t = 0.5
            e.lunge_cd = 1.1
        end
    elseif e.state == "recover" then
        e.state_t -= sim_dt
        speed = 0.3
        if e.state_t <= 0.0 then
            e.state = "chase"
        end
    end
    local mx, mz
    if e.state == "lunge" then
        mx, mz = e.lunge_dx * speed, e.lunge_dz * speed
    else
        mx, mz = nx * speed, nz * speed
    end
    e.kx = approach(e.kx, 0.0, 14.0 * sim_dt)
    e.kz = approach(e.kz, 0.0, 14.0 * sim_dt)
    e.x = clamp(e.x + (mx + e.kx) * sim_dt, -ARENA_HALF + 0.5, ARENA_HALF - 0.5)
    e.z = clamp(e.z + (mz + e.kz) * sim_dt, -ARENA_HALF + 0.5, ARENA_HALF - 0.5)
    e.x, e.z = resolve_pillars(e.x, e.z, e.radius)
end

local function update_sentinel(e, sim_dt)
    local p = state.player
    local dx, dz = p.x - e.x, p.z - e.z
    local dist = math.sqrt(dx * dx + dz * dz)
    if dist < 1e-3 then dx, dz, dist = 0.0, -1.0, 1.0 end
    local nx, nz = dx / dist, dz / dist
    e.yaw = math.atan2(dx, -dz)
    e.flash = math.max(0.0, e.flash - sim_dt)
    e.hpbar_t = math.max(0.0, e.hpbar_t - sim_dt)
    local speed = (e.hp < e.max_hp * 0.5) and 2.35 or 1.7
    local mx, mz = 0.0, 0.0
    if dist > 7.0 then
        mx, mz = nx * speed, nz * speed
    elseif dist < 4.4 then
        mx, mz = -nx * speed * 0.6, -nz * speed * 0.6
    end
    e.kx = approach(e.kx, 0.0, 10.0 * sim_dt)
    e.kz = approach(e.kz, 0.0, 10.0 * sim_dt)
    e.x = clamp(e.x + (mx + e.kx) * sim_dt, -ARENA_HALF + 0.7, ARENA_HALF - 0.7)
    e.z = clamp(e.z + (mz + e.kz) * sim_dt, -ARENA_HALF + 0.7, ARENA_HALF - 0.7)
    e.x, e.z = resolve_pillars(e.x, e.z, e.radius)
    if math.abs(mx) + math.abs(mz) > 0.2 then
        e.stride += sim_dt * 4.2
    end

    if e.windup > 0.0 then
        e.windup -= sim_dt
        if e.windup <= 0.0 then
            e.volley = 3
            e.volley_t = 0.0
        end
    elseif e.volley > 0 then
        e.volley_t -= sim_dt
        if e.volley_t <= 0.0 then
            local a0 = math.atan2(dz, dx)
            local k = e.volley
            local off = (k == 3) and -0.18 or ((k == 2) and 0.0 or 0.18)
            local a = a0 + off
            spawn_bullet(e.x, 1.32, e.z, math.cos(a), math.sin(a), 8.6, 10.0, 0.30, C_ORANGE, 8.5)
            e.volley -= 1
            e.volley_t = 0.17
            sfx("sentinel_fire")
        end
        if e.volley <= 0 then
            e.think = 2.3 + rand() * 0.7
        end
    else
        e.think -= sim_dt
        if e.think <= 0.0 and dist < 24.0 then
            e.windup = 0.95
        end
    end
end

local function update_enemy_pool(kind, fn, sim_dt)
    local pool = state.enemies[kind]
    for i = 1, #pool do
        local e = pool[i]
        if e.active then
            fn(e, sim_dt)
        end
    end
end

-- ---------------------------------------------------------------------------
-- projectiles / pickups
-- ---------------------------------------------------------------------------

local function update_bullets(sim_dt)
    local p = state.player
    for i = 1, BULLET_MAX do
        local b = state.bullets[i]
        if b.active then
            b.life -= sim_dt
            b.x += b.vx * sim_dt
            b.z += b.vz * sim_dt
            b.y += (1.35 - b.y) * math.min(1.0, sim_dt * 5.0)
            local hit = false
            for j = 1, #state.pillars do
                local pl = state.pillars[j]
                local dx, dz = b.x - pl.x, b.z - pl.z
                local rr = PILLAR_RADIUS * 0.95 + b.size * 0.3
                if dx * dx + dz * dz < rr * rr then
                    hit = true
                    fx.add_flash(b.x, b.y, b.z, 0.2, 0.85, 0.86, 0.95, 0.13, 0.0, 1.0, 0.0, 0.0)
                    gfx.emit(b.x, b.y, b.z, 4, 0.85, 0.8, 0.9, 0.5, 2.2, 0.08, 0.28)
                    break
                end
            end
            if not hit then
                local dx, dz = b.x - p.x, b.z - p.z
                local rr = PLAYER_RADIUS + b.size * 0.42
                if dx * dx + dz * dz < rr * rr then
                    hit = true
                    damage_player(b.damage, b.x - b.vx * 0.1, b.z - b.vz * 0.1)
                end
            end
            if not hit and (math.abs(b.x) > VISUAL_HALF + 0.5 or math.abs(b.z) > VISUAL_HALF + 0.5 or b.life <= 0.0) then
                hit = true
            end
            if hit then
                b.active = false
                gfx.park(b.box)
            end
        end
    end
end

local function update_pickups(raw_dt)
    local p = state.player
    for i = 1, PICKUP_MAX do
        local pk = state.pickups[i]
        if pk.active then
            pk.t += raw_dt
            if pk.t >= pk.life then
                pk.active = false
                gfx.park(pk.box)
                gfx.park(pk.cap)
            else
                local dx, dz = pk.x - p.x, pk.z - p.z
                if dx * dx + dz * dz < 1.4 * 1.4 and p.hp < p.max_hp then
                    p.hp = math.min(p.max_hp, p.hp + 18.0)
                    pk.active = false
                    gfx.park(pk.box)
                    gfx.park(pk.cap)
                    fx.add_ring(pk.x, 0.08, pk.z, 1.1, 0.32, 0.95, 0.62, 0.35, 0.7, 0.05)
                    fx.add_flash(p.x, 1.3, p.z, 0.2, 0.35, 1.0, 0.65, 0.16)
                    gfx.emit(pk.x, 0.7, pk.z, 10, 0.32, 0.95, 0.62, 1.0, 3.0, 0.09, 0.4)
                    sfx("heal")
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- WARDEN-OS boss
-- ---------------------------------------------------------------------------

local function boss_enter_phase2(b)
    b.phase = 2
    b.spin_speed = 2.15
    b.state = "idle"
    b.state_t = 0.0
    b.idle_t = 0.9
    b.laser_on = false
    b.laser_warn = false
    b.hp = math.min(b.hp, b.max_hp * 0.5)
    set_banner("CORE EXPOSED // PHASE II", "ARMOR DEPLOYED // CORE EXPOSED", C_RED, 2.3)
    fx.add_ring(b.x, 0.08, b.z, 6.0, 1.0, 0.35, 0.3, 0.6, 0.8, 0.07)
    fx.add_ring(b.x, 0.09, b.z, 2.8, 1.0, 0.75, 0.4, 0.45, 0.85, 0.06)
    for i = 1, 12 do
        local a = i / 12.0 * math.pi * 2.0
        fx.add_flash(b.x + math.cos(a) * 1.6, b.y + rand_range(-0.7, 0.7), b.z + math.sin(a) * 1.6,
            0.35, 1.0, 0.5, 0.25, 0.35, math.cos(a) * 4.0, rand_range(0.5, 2.5), math.sin(a) * 4.0, 3.0)
    end
    gfx.shock(b.x, b.y, b.z, 6.5, 1.0)
    gfx.emit(b.x, b.y, b.z, 30, 1.0, 0.45, 0.25, 2.0, 7.0, 0.15, 0.75)
    add_shake(0.75)
    add_chroma(0.65)
    sfx("boss_phase")
    emit_state(true)
end

begin_boss_death = function(b)
    b.hp = 0.0
    b.dying = true
    b.death_t = 1.7
    b.death_emit = 0.0
    b.laser_on = false
    b.laser_warn = false
    state.wave_state = "boss_dying"
    state.pending = {}
    for i = 1, BULLET_MAX do
        local bl = state.bullets[i]
        if bl.active then
            bl.active = false
            gfx.park(bl.box)
            fx.add_flash(bl.x, bl.y, bl.z, 0.16, 0.8, 0.9, 1.0, 0.1)
        end
    end
    local p = state.player
    p.kills += 1
    p.score += 1000
    p.overdrive = 100.0
    state.hitmarker_t = 0.25
    state.hitmarker_kill = true
    add_shake(0.9)
    add_chroma(0.8)
    sfx("boss_die")
    set_banner("WARDEN-OS DOWN", "WARDEN-OS CORE COLLAPSED", C_GOLD, 2.4)
    fx.add_ring(0.0, 0.08, 0.0, 9.5, 1.0, 0.8, 0.4, 0.75, 0.85, 0.08)
    gfx.shock(0.0, 3.2, 0.0, 8.0, 1.0)
    emit_state(true)
end

damage_boss = function(dmg, hx, hy, hz)
    local b = state.boss
    if not b.active or b.dying then return end
    if b.state == "intro" then
        fx.add_flash(hx, hy, hz, 0.16, 1.0, 0.8, 0.5, 0.1)
        return
    end
    b.hp -= dmg
    b.flash = 0.08
    state.hitmarker_t = 0.12
    state.hitmarker_kill = false
    fx.add_flash(hx, hy, hz, 0.19, 1.0, 0.82, 0.5, 0.12,
        rand_range(-2.5, 2.5), rand_range(0.8, 2.6), rand_range(-2.5, 2.5), 5.0)
    local p = state.player
    p.overdrive = math.min(100.0, p.overdrive + dmg * 0.06)
    if (state.hit_sfx_t or 0.0) <= 0.0 then
        state.hit_sfx_t = 0.055
        sfx("hit")
    end
    if b.phase == 1 and b.hp <= b.max_hp * 0.5 then
        boss_enter_phase2(b)
    end
    if b.hp <= 0.0 then
        begin_boss_death(b)
    end
end

local function update_boss(sim_dt)
    local b = state.boss
    if not b.active then return end
    local p = state.player
    b.flash = math.max(0.0, b.flash - sim_dt)

    if b.dying then
        b.death_t -= sim_dt
        b.death_emit -= sim_dt
        b.spin += sim_dt * 5.0
        b.y = approach(b.y, 1.4, sim_dt * 1.9)
        if b.death_emit <= 0.0 then
            b.death_emit = 0.12
            local ex = b.x + rand_range(-1.8, 1.8)
            local ey = b.y + rand_range(-1.2, 1.4)
            local ez = b.z + rand_range(-1.8, 1.8)
            fx.add_flash(ex, ey, ez, rand_range(0.32, 0.72), 1.0, rand_range(0.5, 0.85), 0.3, 0.3,
                rand_range(-2.5, 2.5), rand_range(0.5, 3.0), rand_range(-2.5, 2.5), 4.0)
            fx.add_ring(ex, 0.08, ez, rand_range(1.0, 2.3), 1.0, 0.62, 0.25, 0.34, 0.75, 0.06)
            gfx.emit(ex, ey, ez, 10, 1.0, 0.55, 0.25, 2.0, 6.0, 0.14, 0.55)
            gfx.shock(ex, ey, ez, 2.4, 0.75)
            add_shake(0.4)
            add_chroma(0.4)
        end
        if b.death_t <= 0.0 then
            fx.add_ring(0.0, 0.09, 0.0, 12.0, 1.0, 0.85, 0.5, 0.8, 0.85, 0.09)
            gfx.emit(0.0, 2.2, 0.0, 56, 1.0, 0.65, 0.3, 3.0, 9.0, 0.2, 1.1)
            gfx.shock(0.0, 2.4, 0.0, 9.0, 1.0)
            add_shake(1.0)
            add_chroma(0.85)
            b.active = false
            park_boss()
            finish_run(true)
        end
        return
    end

    if b.state == "intro" then
        b.intro_t += sim_dt
        local k = clamp(b.intro_t / 1.8, 0.0, 1.0)
        local ease = 1.0 - (1.0 - k) * (1.0 - k)
        b.y = 16.0 + (3.25 - 16.0) * ease
        b.x, b.z = 0.0, 0.0
        b.spin += sim_dt * 2.4
        b.face_yaw = math.atan2(p.x - b.x, -(p.z - b.z))
        if k >= 1.0 then
            b.y = 3.25
            b.state = "idle"
            b.state_t = 0.0
            b.idle_t = 1.0
            fx.add_ring(0.0, 0.07, 0.0, 6.5, 1.0, 0.32, 0.3, 0.62, 0.8, 0.07)
            fx.add_ring(0.0, 0.08, 0.0, 3.2, 1.0, 0.8, 0.5, 0.45, 0.85, 0.06)
            gfx.shock(0.0, 0.5, 0.0, 5.5, 1.0)
            gfx.emit(0.0, 0.6, 0.0, 32, 1.0, 0.45, 0.3, 2.0, 7.0, 0.16, 0.8)
            add_shake(0.85)
            add_chroma(0.6)
            sfx("boss_slam")
            state.wave_state = "boss"
            emit_state(true)
        end
        return
    end

    -- slow drift around the reactor + face the player
    local drift = (b.phase == 2) and 0.9 or 0.5
    b.x = math.sin(state.time * 0.33) * drift
    b.z = math.cos(state.time * 0.27) * drift
    b.face_yaw = math.atan2(p.x - b.x, -(p.z - b.z))
    b.spin += sim_dt * b.spin_speed
    b.state_t += sim_dt

    if b.state == "idle" then
        if b.state_t >= b.idle_t then
            local list
            if b.phase == 2 then
                list = { "laser", "spiral", "aimed", "summon", "spiral", "ring", "laser", "aimed" }
            else
                list = { "ring", "aimed", "summon", "ring", "aimed" }
            end
            b.cycle += 1
            local pick = list[(b.cycle - 1) % #list + 1]
            if pick == "summon" and alive_enemy_count() >= 4 then
                pick = (b.phase == 2) and "aimed" or "ring"
            end
            b.state = pick
            b.state_t = 0.0
            b.sub = 0.0
            b.ring_shots = 0
            b.aimed_shots = 0
            b.spiral_emit = 0.0
            b.laser_on = false
            b.laser_warn = false
            if pick == "ring" then
                b.sub = 0.7
            elseif pick == "aimed" then
                b.sub = 0.35
            elseif pick == "summon" then
                b.sub = 0.55
                b.summoned = 0
            elseif pick == "spiral" then
                b.spiral_ang = rand() * 6.283
                sfx("boss_spiral")
            elseif pick == "laser" then
                local pang = math.atan2(p.z - b.z, p.x - b.x)
                b.laser_dir = (rand() < 0.5) and 1.0 or -1.0
                b.laser_ang = pang - b.laser_dir * 1.75
                b.laser_warn = true
                b.laser_cd = 0.0
                sfx("boss_laser")
            end
        end
    elseif b.state == "ring" then
        b.sub -= sim_dt
        if b.ring_shots < 2 and b.sub <= 0.0 then
            local count = 14
            local offset = (b.ring_shots == 0) and 0.0 or (math.pi / count)
            for i = 0, count - 1 do
                local a = offset + i / count * math.pi * 2.0
                spawn_bullet(b.x, b.y - 0.4, b.z, math.cos(a), math.sin(a), 5.3, 9.0, 0.30, C_RED, 8.0)
            end
            b.ring_shots += 1
            b.sub = 0.34
            add_shake(0.14)
            sfx("boss_ring")
        end
        if b.ring_shots >= 2 and b.sub <= -0.25 then
            b.state = "idle"
            b.state_t = 0.0
            b.idle_t = 0.75
        end
    elseif b.state == "aimed" then
        b.sub -= sim_dt
        if b.aimed_shots < 3 and b.sub <= 0.0 then
            local dx, dz = p.x - b.x, p.z - b.z
            local l = math.sqrt(dx * dx + dz * dz)
            if l < 1e-4 then dx, dz, l = 0.0, 1.0, 1.0 end
            spawn_bullet(b.x, b.y - 0.5, b.z, dx / l, dz / l, 11.0, 11.0, 0.28, C_ORANGE, 6.0)
            b.aimed_shots += 1
            b.sub = 0.23
            sfx("boss_shot")
        end
        if b.aimed_shots >= 3 and b.sub <= -0.2 then
            b.state = "idle"
            b.state_t = 0.0
            b.idle_t = 0.55
        end
    elseif b.state == "summon" then
        b.sub -= sim_dt
        if b.summoned == 0 and b.sub <= 0.0 then
            b.summoned = 1
            local kind = (b.phase == 2) and "stalker" or "mote"
            for i = 1, 2 do
                local ang = rand() * 6.283
                local sx, sz = find_boss_add_spot(ang, 4.8)
                spawn_enemy(kind, sx, sz)
            end
            sfx("portal")
        end
        if b.state_t >= 1.05 then
            b.state = "idle"
            b.state_t = 0.0
            b.idle_t = 1.0
        end
    elseif b.state == "spiral" then
        b.spiral_emit -= sim_dt
        while b.spiral_emit <= 0.0 do
            b.spiral_emit += 0.072
            local a = b.spiral_ang
            spawn_bullet(b.x, b.y - 0.3, b.z, math.cos(a), math.sin(a), 6.0, 8.0, 0.24, C_MAGENTA, 9.0)
            spawn_bullet(b.x, b.y - 0.3, b.z, -math.cos(a), -math.sin(a), 6.0, 8.0, 0.24, C_MAGENTA, 9.0)
            b.spiral_ang += 0.33
        end
        if b.state_t >= 2.3 then
            b.state = "idle"
            b.state_t = 0.0
            b.idle_t = 0.85
        end
    elseif b.state == "laser" then
        if not b.laser_on then
            if b.state_t >= 1.2 then
                b.laser_on = true
                b.laser_warn = false
                b.laser_cd = 0.05
                add_shake(0.45)
                add_chroma(0.35)
                sfx("boss_laser_fire")
            end
        else
            b.laser_ang += b.laser_dir * 1.05 * sim_dt
            b.laser_cd -= sim_dt
            if b.laser_cd <= 0.0 then
                local pang = math.atan2(p.z - b.z, p.x - b.x)
                local pdx, pdz = p.x - b.x, p.z - b.z
                local pd = math.sqrt(pdx * pdx + pdz * pdz)
                local d = wrap_angle(pang - b.laser_ang)
                if math.abs(d) < 0.062 and pd > 1.4 and not los_blocked_2d(b.x, b.z, p.x, p.z) then
                    damage_player(11.0, b.x, b.z)
                    b.laser_cd = 0.30
                end
            end
            if b.state_t >= 3.05 then
                b.laser_on = false
                b.state = "idle"
                b.state_t = 0.0
                b.idle_t = 1.05
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- waves / run flow
-- ---------------------------------------------------------------------------

set_banner = function(title, sub, color, life)
    state.banner = {
        title = title, sub = sub,
        color = { color[1], color[2], color[3] },
        t = 0.0, life = life or 2.2,
    }
end

emit_state = function(force)
    if not state.is_web then return end
    local boss_tag = 0
    if state.boss and state.boss.active then
        boss_tag = state.boss.phase or 1
    end
    local tag = state.mode .. "|" .. tostring(state.paused) .. "|" .. tostring(state.wave) .. "|" .. tostring(boss_tag)
    if force or tag ~= state._last_state_tag then
        state._last_state_tag = tag
        moonlite.log("[state] " .. tag)
    end
end

start_wave = function(i)
    local w = WAVES[i]
    state.wave = i
    state.wave_state = "combat"
    state.accent_target = col_copy(w.accent)
    state.pending = {}
    state.wave_timer = 0.0
    for k = 1, #w.spawns do
        local s = w.spawns[k]
        state.pending[#state.pending + 1] = { kind = s[1], x = s[2], z = s[3], t = s[4] + 0.55, tele = false }
    end
    set_banner(w.title, w.sub, w.accent, 2.3)
    sfx("wave")
    if state.is_web then
        moonlite.log("[wave] " .. tostring(i))
    end
    emit_state(true)
end

start_boss_wave = function()
    local b = state.boss
    state.wave = WAVE_COUNT + 1
    state.wave_state = "boss_intro"
    state.accent_target = { 1.0, 0.20, 0.24 }
    state.pending = {}
    b.active = true
    b.dying = false
    b.hp = BOSS_HP
    b.max_hp = BOSS_HP
    b.phase = 1
    b.x, b.y, b.z = 0.0, 16.0, 0.0
    b.state = "intro"
    b.intro_t = 0.0
    b.spin = 0.0
    b.spin_speed = 0.65
    b.flash = 0.0
    b.face_yaw = 0.0
    b.laser_on = false
    b.laser_warn = false
    b.cycle = 0
    b.idle_t = 1.0
    b.state_t = 0.0
    b._vflash = nil
    b._vphase = nil
    set_banner("WARNING // WARDEN-OS", "WARDEN-OS BREACHES THE CORE", { 1.0, 0.30, 0.30 }, 2.6)
    sfx("boss_warn")
    add_chroma(0.5)
    add_shake(0.4)
    if state.is_web then
        moonlite.log("[wave] 4")
    end
    emit_state(true)
end

local function update_pending(sim_dt)
    for i = #state.pending, 1, -1 do
        local sp = state.pending[i]
        sp.t -= sim_dt
        if not sp.tele and sp.t <= 0.42 then
            sp.tele = true
            local c = (sp.kind == "sentinel") and C_ORANGE or C_MAGENTA
            fx.add_ring(sp.x, 0.07, sp.z, 1.2, c[1], c[2], c[3], 0.42, 0.6, 0.05)
        end
        if sp.t <= 0.0 then
            table.remove(state.pending, i)
            spawn_enemy(sp.kind, sp.x, sp.z)
        end
    end
end

local function update_waves(sim_dt)
    if state.mode ~= "playing" then return end
    if state.wave_state == "combat" then
        if #state.pending == 0 and alive_enemy_count() == 0 then
            local p = state.player
            p.hp = math.min(p.max_hp, p.hp + 18.0)
            state.wave_state = "clear_delay"
            state.wave_timer = (state.wave >= WAVE_COUNT) and 2.6 or 1.85
            if state.wave >= WAVE_COUNT then
                set_banner("FORGE BREACH // CORE ALERT", "MASSIVE SIGNATURE INBOUND", { 1.0, 0.35, 0.32 }, 2.2)
            else
                set_banner(string.format("WAVE %02d CLEAR", state.wave), "+18 INTEGRITY // NEXT WAVE INBOUND", { 0.55, 0.95, 0.75 }, 1.7)
            end
            sfx("clear")
        end
    elseif state.wave_state == "clear_delay" then
        state.wave_timer -= sim_dt
        if state.wave_timer <= 0.0 then
            if state.wave >= WAVE_COUNT then
                start_boss_wave()
            else
                start_wave(state.wave + 1)
            end
        end
    end
end

finish_run = function(won)
    if state.mode ~= "playing" then return end
    local p = state.player
    state.mode = won and "victory" or "dead"
    state.end_t = 0.0
    state.paused = false
    p.focus_active = false
    if state.is_web and not state.autoplay then
        moonlite.set_mouse_capture(false)
    end
    if won then
        local acc = (p.shots > 0) and (p.hits / p.shots) or 0.0
        local acc_bonus = math.floor(acc * 1000.0)
        local time_bonus = math.floor(math.max(0.0, 48.0 - state.play_time) * 30.0)
        local dmg_bonus = (p.damage_taken <= 0.5) and 800 or ((p.damage_taken <= 25.0) and 320 or 0)
        local total = p.score + acc_bonus + time_bonus + dmg_bonus
        local rank = "C"
        if total >= 4600 and acc >= 0.45 then
            rank = "S"
        elseif total >= 3600 then
            rank = "A"
        elseif total >= 2500 then
            rank = "B"
        end
        state.last_result = {
            rank = rank, score = total, kills = p.kills, accuracy = acc,
            time = state.play_time, damage = p.damage_taken, best_streak = p.best_streak,
            acc_bonus = acc_bonus, time_bonus = time_bonus, dmg_bonus = dmg_bonus,
        }
        state.wave_state = "victory"
        add_chroma(0.5)
        sfx("victory")
        test.pass(string.format("rank=%s score=%d kills=%d acc=%.0f%% time=%.1fs dmg=%.0f",
            rank, total, p.kills, acc * 100.0, state.play_time, p.damage_taken))
    end
    emit_state(true)
end

start_run = function()
    clear_pools()
    fx.reset()
    reset_player()
    state.mode = "playing"
    state.paused = false
    state.play_time = 0.0
    state.end_t = 0.0
    state.hitmarker_t = 0.0
    state.hitmarker_kill = false
    state.hurt_dir_t = 0.0
    state.chroma = 0.0
    state.shake = 0.0
    state.shock_s = 0.0
    state.muzzle_t = 0.0
    state.portal_sfx_t = 0.0
    state.hit_sfx_t = 0.0
    state.debug_t = 0.0
    state.rng = 20261216
    local a = col_copy(WAVES[1].accent)
    state.accent = col_copy(a)
    state.accent_target = col_copy(a)
    state.accent_t = 0.0
    if state.is_web and not state.autoplay then
        moonlite.set_mouse_capture(true)
    end
    start_wave(1)
    test.started = true
    emit_state(true)
end

-- ---------------------------------------------------------------------------
-- controls (manual + autopilot)
-- ---------------------------------------------------------------------------

local function manual_controls(inp)
    local p = state.player
    p.yaw += (inp.look_dx or 0.0) * LOOK_SENS
    p.pitch = clamp(p.pitch - (inp.look_dy or 0.0) * LOOK_SENS, -1.30, 1.30)
    local num = input.number(inp)
    return {
        forward = input.axis_y(inp),
        strafe = input.axis_x(inp),
        fire = input.down(inp, input.PRIMARY),
        focus = input.down(inp, input.SECONDARY),
        dash = input.pressed(inp, input.JUMP) or input.pressed(inp, input.ABILITY),
        reload = input.pressed(inp, input.INTERACT),
        od = input.pressed(inp, input.ULT),
        num = num,
    }
end

local function autopilot_controls(raw_dt)
    local p = state.player
    local ctl = { forward = 0.0, strafe = 0.0, fire = false, focus = false, dash = false, reload = false, od = false, num = nil }
    local eye_y = EYE_HEIGHT

    -- pick a target: prefer close trash, then the boss
    local tx, ty, tz = nil, nil, nil
    local best_score = 1e9
    local tkind = nil
    local tdist = 1e9
    local boss_dist = 1e9
    for kind, pool in pairs(state.enemies) do
        for i = 1, #pool do
            local e = pool[i]
            if e.active then
                local ex = e.x
                local ey = (kind == "mote") and e.y or ((kind == "stalker") and 0.55 or 1.22)
                local ez = e.z
                local dx, dy, dz = ex - p.x, ey - eye_y, ez - p.z
                local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                local score = dist - ((kind == "stalker") and 3.0 or 1.5)
                if score < best_score then
                    best_score = score
                    tx, ty, tz = ex, ey, ez
                    tkind = kind
                    tdist = dist
                end
            end
        end
    end
    local b = state.boss
    if b.active and not b.dying and b.state ~= "intro" then
        local dx, dy, dz = b.x - p.x, b.y - eye_y, b.z - p.z
        local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        boss_dist = dist
        local score = dist * 0.72 + ((tkind ~= nil) and 5.0 or 0.0)
        if score < best_score then
            best_score = score
            tx, ty, tz = b.x, b.y, b.z
            tkind = "boss"
            tdist = dist
        end
    end

    -- face the target
    local yaw_err, pitch_err = 0.0, 0.0
    if tkind ~= nil then
        local dx, dy, dz = tx - p.x, ty - eye_y, tz - p.z
        local desired_yaw = math.atan2(dx, -dz)
        local desired_pitch = math.asin(clamp(dy / math.max(tdist, 1e-4), -1.0, 1.0))
        yaw_err = wrap_angle(desired_yaw - p.yaw)
        pitch_err = desired_pitch - (p.pitch + p.recoil_p * 0.9)
        local max_turn = 15.0 * raw_dt
        p.yaw += clamp(yaw_err, -max_turn, max_turn)
        p.pitch = clamp(p.pitch + clamp(pitch_err, -max_turn, max_turn), -1.30, 1.30)
        local aimed = math.abs(yaw_err) < 0.045 and math.abs(pitch_err) < 0.045
        ctl.fire = aimed
        -- weapon choice
        local want = 1
        if (tkind == "stalker" or tkind == "sentinel") and tdist < 8.0 then
            want = 2
        elseif tkind == "boss" and tdist < 7.0 then
            want = 2
        end
        if want ~= p.weapon and p.switch_t <= 0.0 and not p.reloading and p.ammo[want] > 0 then
            ctl.num = want
        end
    end

    -- overdrive & focus usage
    if p.overdrive >= 100.0 and p.od_time <= 0.0 and tkind ~= nil then
        ctl.od = true
    end
    if b.active and not b.dying and tkind == "boss" and p.focus > 38.0 then
        ctl.focus = true
    end

    -- movement: orbit the arena + dodge bullets + stalkers + laser
    local move_x, move_z = 0.0, 0.0
    local pang = math.atan2(p.z, p.x)
    local pr = math.sqrt(p.x * p.x + p.z * p.z)
    -- orbit direction
    local orbit_dir = p.ai_orbit_dir
    local tang_x, tang_z = -math.sin(pang) * orbit_dir, math.cos(pang) * orbit_dir
    move_x += tang_x * 0.85
    move_z += tang_z * 0.85
    -- keep a comfortable ring radius
    local want_r = 6.4
    if pr > want_r + 0.8 then
        move_x -= math.cos(pang) * 0.7
        move_z -= math.sin(pang) * 0.7
    elseif pr < want_r - 0.8 then
        move_x += math.cos(pang) * 0.7
        move_z += math.sin(pang) * 0.7
    end

    -- avoid cover pillars
    for i = 1, #state.pillars do
        local pl = state.pillars[i]
        local dx, dz = p.x - pl.x, p.z - pl.z
        local d = math.sqrt(dx * dx + dz * dz)
        if d < 2.5 and d > 1e-3 then
            local push = (2.5 - d) * 1.1
            move_x += dx / d * push
            move_z += dz / d * push
        end
    end

    -- dodge incoming bullets
    local want_dash = false
    local dash_x, dash_z = 0.0, 0.0
    for i = 1, BULLET_MAX do
        local bl = state.bullets[i]
        if bl.active then
            local rx, rz = p.x - bl.x, p.z - bl.z
            local sp = math.sqrt(bl.vx * bl.vx + bl.vz * bl.vz)
            if sp > 0.1 then
                local nx, nz = bl.vx / sp, bl.vz / sp
                local along = rx * nx + rz * nz
                if along > 0.0 and along < sp * 0.75 + 1.0 then
                    local perp_d = rx * (-nz) + rz * nx
                    if math.abs(perp_d) < 1.15 then
                        local side = (perp_d >= 0.0) and 1.0 or -1.0
                        local ex_, ez_ = -nz * side, nx * side
                        move_x += ex_ * 1.9
                        move_z += ez_ * 1.9
                        local t_hit = along / sp
                        if t_hit < 0.34 and p.dash_cd <= 0.0 and p.dash_t <= 0.0 then
                            want_dash = true
                            dash_x, dash_z = ex_, ez_
                        end
                    end
                end
            end
        end
    end

    -- evade lunging stalkers
    local pool_s = state.enemies.stalker
    for i = 1, #pool_s do
        local e = pool_s[i]
        if e.active then
            local dx, dz = p.x - e.x, p.z - e.z
            local d = math.sqrt(dx * dx + dz * dz)
            if e.state == "windup" or e.state == "lunge" then
                if d < 3.2 and d > 1e-3 then
                    move_x += dx / d * 1.7
                    move_z += dz / d * 1.7
                    if d < 2.0 and p.dash_cd <= 0.0 and p.dash_t <= 0.0 then
                        want_dash = true
                        dash_x, dash_z = dz / d, -dx / d
                    end
                end
            end
        end
    end

    -- sidestep the boss laser with a dash through the beam
    if b.active and not b.dying and b.laser_on then
        local pd = math.sqrt((p.x - b.x) * (p.x - b.x) + (p.z - b.z) * (p.z - b.z))
        if pd > 1.2 then
            local p_ang = math.atan2(p.z - b.z, p.x - b.x)
            local rel = wrap_angle(p_ang - b.laser_ang) * b.laser_dir -- >0 means beam approaching
            if rel > 0.0 and rel < 0.9 then
                local t_hit = rel / 1.05
                if t_hit < 0.24 and p.dash_cd <= 0.0 and p.dash_t <= 0.0 then
                    want_dash = true
                    -- dash perpendicular to the laser beam
                    local lx, lz = math.cos(b.laser_ang), math.sin(b.laser_ang)
                    dash_x, dash_z = -lz, lx
                end
            end
        end
    end

    -- move toward nearby heal pickups when hurt
    if p.hp < 78.0 then
        for i = 1, PICKUP_MAX do
            local pk = state.pickups[i]
            if pk.active then
                local dx, dz = pk.x - p.x, pk.z - p.z
                local d = math.sqrt(dx * dx + dz * dz)
                if d < 9.0 and d > 0.05 then
                    move_x += dx / d * 1.8
                    move_z += dz / d * 1.8
                end
            end
        end
    end

    if want_dash then
        ctl.dash = true
        local fwd_x, fwd_z = math.sin(p.yaw), -math.cos(p.yaw)
        local rgt_x, rgt_z = math.cos(p.yaw), math.sin(p.yaw)
        ctl.forward = clamp(dash_x * fwd_x + dash_z * fwd_z, -1.0, 1.0)
        ctl.strafe = clamp(dash_x * rgt_x + dash_z * rgt_z, -1.0, 1.0)
        if math.abs(ctl.forward) + math.abs(ctl.strafe) < 0.2 then
            ctl.forward = 1.0
        end
        return ctl
    end

    local fwd_x, fwd_z = math.sin(p.yaw), -math.cos(p.yaw)
    local rgt_x, rgt_z = math.cos(p.yaw), math.sin(p.yaw)
    ctl.forward = clamp(move_x * fwd_x + move_z * fwd_z, -1.0, 1.0)
    ctl.strafe = clamp(move_x * rgt_x + move_z * rgt_z, -1.0, 1.0)
    return ctl
end

-- ---------------------------------------------------------------------------
-- simulation step
-- ---------------------------------------------------------------------------

local function update_sim(raw_dt, ctl)
    local p = state.player
    state.play_time += raw_dt

    -- player-clock timers
    p.fire_cd = math.max(0.0, p.fire_cd - raw_dt)
    p.dash_cd = math.max(0.0, p.dash_cd - raw_dt)
    p.invuln = math.max(0.0, p.invuln - raw_dt)
    p.switch_t = math.max(0.0, p.switch_t - raw_dt)
    p.recoil_p = approach(p.recoil_p, 0.0, (2.5 + p.recoil_p * 16.0) * raw_dt)
    p.recoil_yaw = approach(p.recoil_yaw, 0.0, 7.0 * raw_dt)
    p.kick = approach(p.kick, 0.0, 9.0 * raw_dt)
    p.spread = approach(p.spread, 0.0, 0.085 * raw_dt)
    local speed_now = math.sqrt(p.vx * p.vx + p.vz * p.vz)
    p.bob_amp = approach(p.bob_amp, clamp(speed_now / MOVE_SPEED, 0.0, 1.0), 5.0 * raw_dt)
    if p.bob_amp > 0.01 and p.dash_t <= 0.0 then
        p.bob_t += raw_dt * 9.5 * (0.5 + 0.5 * p.bob_amp)
    end

    -- focus bullet-time
    local want_focus = ctl.focus and p.focus > 0.5
    if want_focus and not p.focus_active then
        sfx("focus")
    end
    p.focus_active = want_focus
    if p.focus_active then
        p.focus = math.max(0.0, p.focus - FOCUS_DRAIN * raw_dt)
    else
        p.focus = math.min(100.0, p.focus + FOCUS_REGEN * raw_dt)
    end

    -- overdrive
    if p.od_time > 0.0 then
        p.od_time = math.max(0.0, p.od_time - raw_dt)
    elseif ctl.od and p.overdrive >= 100.0 then
        p.overdrive = 0.0
        p.od_time = OVERDRIVE_TIME
        add_chroma(0.6)
        add_shake(0.3)
        fx.add_ring(p.x, 0.06, p.z, 2.9, 1.0, 0.82, 0.35, 0.5, 0.8, 0.06)
        gfx.emit(p.x, 1.2, p.z, 20, 1.0, 0.78, 0.32, 1.5, 4.5, 0.12, 0.6)
        gfx.shock(p.x, 1.2, p.z, 3.0, 0.7)
        sfx("overdrive")
        set_banner("OVERDRIVE", "OVERCLOCK CORE ENGAGED", C_GOLD, 1.4)
    end

    -- weapon switch
    if ctl.num and (ctl.num == 1 or ctl.num == 2) and ctl.num ~= p.weapon and p.switch_t <= 0.0 then
        p.weapon = ctl.num
        p.switch_t = 0.26
        p.reloading = false
        p.reload_t = 0.0
        p.spread = 0.0
        sfx("switch")
    end

    -- reload
    if p.reloading then
        p.reload_t -= raw_dt
        if p.reload_t <= 0.0 then
            p.reloading = false
            p.ammo[p.weapon] = WEAPON_DEFS[p.weapon].mag
            sfx("reload_done")
        end
    elseif ctl.reload and p.switch_t <= 0.0 then
        step_reload()
    end
    if not p.reloading and p.ammo[p.weapon] <= 0 and p.switch_t <= 0.0 then
        step_reload()
    end

    -- fire
    local def = WEAPON_DEFS[p.weapon]
    if ctl.fire and p.fire_cd <= 0.0 and not p.reloading and p.switch_t <= 0.0 then
        if p.ammo[p.weapon] > 0 then
            fire_weapon(raw_dt)
            p.ammo[p.weapon] -= 1
            p.fire_cd = def.interval * ((p.od_time > 0.0) and OVERDRIVE_RATE or 1.0)
        end
    end

    -- dash
    if ctl.dash and p.dash_cd <= 0.0 and p.dash_t <= 0.0 then
        local fwd_x, fwd_z = math.sin(p.yaw), -math.cos(p.yaw)
        local rgt_x, rgt_z = math.cos(p.yaw), math.sin(p.yaw)
        local wish_f, wish_s = ctl.forward or 0.0, ctl.strafe or 0.0
        local dx = fwd_x * wish_f + rgt_x * wish_s
        local dz = fwd_z * wish_f + rgt_z * wish_s
        local dl = math.sqrt(dx * dx + dz * dz)
        if dl < 0.1 then
            dx, dz, dl = fwd_x, fwd_z, 1.0
        end
        p.dash_dx, p.dash_dz = dx / dl, dz / dl
        p.dash_t = DASH_TIME
        p.dash_cd = DASH_CD
        p.invuln = math.max(p.invuln, DASH_TIME + 0.13)
        add_chroma(0.45)
        add_shake(0.16)
        fx.add_ring(p.x, 0.06, p.z, 1.5, 0.4, 0.86, 1.0, 0.3, 0.6, 0.05)
        for i = 1, 5 do
            gfx.emit(p.x - p.dash_dx * 1.0 + rand_range(-0.4, 0.4),
                1.0 + rand_range(-0.4, 0.6),
                p.z - p.dash_dz * 1.0 + rand_range(-0.4, 0.4),
                1, 0.55, 0.9, 1.0, 0.6, 1.8, 0.07, 0.28)
        end
        sfx("dash")
    end

    -- movement
    local wish_f, wish_s = ctl.forward or 0.0, ctl.strafe or 0.0
    local fwd_x, fwd_z = math.sin(p.yaw), -math.cos(p.yaw)
    local rgt_x, rgt_z = math.cos(p.yaw), math.sin(p.yaw)
    local wx = fwd_x * wish_f + rgt_x * wish_s
    local wz = fwd_z * wish_f + rgt_z * wish_s
    local wlen = math.sqrt(wx * wx + wz * wz)
    if wlen > 1e-4 then
        wx, wz = wx / wlen, wz / wlen
    end
    local wmag = math.min(1.0, wlen)
    if p.dash_t > 0.0 then
        p.dash_t -= raw_dt
        local k = clamp(p.dash_t / DASH_TIME, 0.0, 1.0)
        local spd = DASH_SPEED * (0.55 + 0.45 * k)
        p.vx, p.vz = p.dash_dx * spd, p.dash_dz * spd
        p.x += p.vx * raw_dt
        p.z += p.vz * raw_dt
        if p.dash_t <= 0.0 then
            p.vx, p.vz = p.vx * 0.12, p.vz * 0.12
        end
    else
        local speed = MOVE_SPEED * (p.focus_active and 0.72 or 1.0) * ((p.od_time > 0.0) and 1.14 or 1.0)
        local tvx, tvz = wx * wmag * speed, wz * wmag * speed
        p.vx = approach(p.vx, tvx, ACCEL * raw_dt)
        p.vz = approach(p.vz, tvz, ACCEL * raw_dt)
        p.x += p.vx * raw_dt
        p.z += p.vz * raw_dt
    end
    p.x = clamp(p.x, -ARENA_HALF, ARENA_HALF)
    p.z = clamp(p.z, -ARENA_HALF, ARENA_HALF)
    p.x, p.z = resolve_pillars(p.x, p.z, PLAYER_RADIUS)

    -- hostiles run on the focus-scaled clock
    local sim_dt = raw_dt * (p.focus_active and FOCUS_SCALE or 1.0)
    update_pending(sim_dt)
    update_enemy_pool("mote", update_mote, sim_dt)
    update_enemy_pool("stalker", update_stalker, sim_dt)
    update_enemy_pool("sentinel", update_sentinel, sim_dt)
    update_boss(sim_dt)
    update_bullets(sim_dt)
    update_pickups(raw_dt)
    update_waves(sim_dt)
end

-- ---------------------------------------------------------------------------
-- per-frame visuals
-- ---------------------------------------------------------------------------

local function update_post_fx(raw_dt)
    local p = state.player
    local target = 0.0
    if state.mode == "playing" then
        if p.focus_active then target = 0.28 end
        if p.dash_t > 0.0 then target = math.max(target, 0.40) end
        if p.hp < 32.0 then target = math.max(target, 0.14 + 0.08 * math.sin(state.time * 6.0)) end
        if p.od_time > 0.0 then target = math.max(target, 0.20) end
    end
    state.chroma = math.max(state.chroma - raw_dt * 2.4, target)
    moonlite.set_chromatic(state.chroma)
    if state.shock_dirty then
        state.shock_dirty = false
        moonlite.set_shockwave_fx(0.5, 0.5, state.shock_r, 1.0)
        state.shock_live = true
    end
    if state.shock_s > 0.002 then
        state.shock_s = math.max(0.0, state.shock_s - raw_dt * 3.2)
        local rr = state.shock_r * (0.65 + (1.0 - state.shock_s) * 0.55)
        moonlite.set_shockwave_fx(0.5, 0.5, rr, state.shock_s)
    elseif state.shock_live then
        state.shock_live = false
        moonlite.set_shockwave_fx(0.5, 0.5, 0.0, 0.0)
    end
    state.shake = math.max(0.0, state.shake - raw_dt * (2.6 + state.shake * 3.4))
    state.hitmarker_t = math.max(0.0, state.hitmarker_t - raw_dt)
    state.hurt_dir_t = math.max(0.0, state.hurt_dir_t - raw_dt)
    state.muzzle_t = math.max(0.0, state.muzzle_t - raw_dt)
    if p then
        p.hurt_t = math.max(0.0, p.hurt_t - raw_dt)
        p.flash_t = math.max(0.0, p.flash_t - raw_dt)
        if p.streak_t > 0.0 then
            p.streak_t = math.max(0.0, p.streak_t - raw_dt)
            if p.streak_t <= 0.0 then
                p.streak = 0
            end
        end
    end
    if state.banner then
        state.banner.t += raw_dt
        if state.banner.t >= state.banner.life then
            state.banner = nil
        end
    end
end

local function update_scene_anim(raw_dt)
    local W = state.world
    local t = state.time
    for i = 1, #W.spokes do
        local a = t * 0.20 + (i - 1) * math.pi / 3.0
        gfx.move_q(W.spokes[i], 0.0, 0.055, 0.0, 0.0, math.sin(a * 0.5), 0.0, math.cos(a * 0.5))
    end
    local a = state.accent
    local at = state.accent_target
    local k = math.min(1.0, raw_dt * 2.4)
    local dr = (at[1] - a[1]) * k
    local dg = (at[2] - a[2]) * k
    local db = (at[3] - a[3]) * k
    a[1] += dr; a[2] += dg; a[3] += db
    if math.abs(dr) + math.abs(dg) + math.abs(db) > 0.0006 then
        state.accent_t -= raw_dt
        if state.accent_t <= 0.0 then
            state.accent_t = 0.10
            for i = 1, #W.accent_boxes do
                local box = W.accent_boxes[i]
                local spec = ACCENT_SPEC[i]
                local mul = spec and spec[1] or 0.7
                local em = spec and spec[2] or 1.3
                paint_box(box, a[1] * mul, a[2] * mul, a[3] * mul, em)
            end
        end
    end
end

local function update_camera(raw_dt)
    if state.mode ~= "playing" then
        local t = state.time
        local spd = (state.mode == "title") and 0.14 or 0.10
        local ang = t * spd
        local ex = math.sin(ang) * 10.6
        local ez = math.cos(ang) * 10.6
        local ey = 3.8 + math.sin(t * 0.23) * 0.5
        local tx, ty, tz = 0.0, 2.0, 0.0
        local dx, dy, dz = tx - ex, ty - ey, tz - ez
        local dl = math.sqrt(dx * dx + dy * dy + dz * dz)
        local yaw = math.atan2(dx, -dz)
        local pitch = math.asin(clamp(dy / math.max(dl, 1e-4), -1.0, 1.0))
        set_cam_basis(ex, ey, ez, yaw, pitch)
        return
    end
    local p = state.player
    local yaw = p.yaw + p.recoil_yaw * 0.35
    local pitch = clamp(p.pitch + p.recoil_p, -1.35, 1.35)
    local bob_y = math.abs(math.sin(p.bob_t)) * 0.03 * p.bob_amp
    local dash_dip = (p.dash_t > 0.0) and (0.10 * clamp(p.dash_t / DASH_TIME, 0.0, 1.0)) or 0.0
    local focus_dip = p.focus_active and 0.02 or 0.0
    local ex, ey, ez = p.x, EYE_HEIGHT + bob_y - dash_dip - focus_dip, p.z
    local s = state.shake
    if s > 0.001 then
        ex += math.sin(state.time * 67.0) * s * 0.10
        ey += math.sin(state.time * 53.0 + 1.7) * s * 0.08
        ez += math.cos(state.time * 59.0 + 0.6) * s * 0.10
    end
    set_cam_basis(ex, ey, ez, yaw, pitch)
end

local function render_mote(e, t)
    local x, y, z = e.x, e.y, e.z
    local q1x, q1y, q1z, q1w = quat_x(0.62)
    local q3x, q3y, q3z, q3w = quat_y(math.pi * 0.25)
    local ax, ay, az, aw = qmul(q1x, q1y, q1z, q1w, q3x, q3y, q3z, q3w)
    local bqx, bqy, bqz, bqw = quat_y(t * 1.2 + e.bob_p)
    local cx, cy, cz, cw = qmul(bqx, bqy, bqz, bqw, ax, ay, az, aw)
    gfx.move_q(e.core, x, y, z, cx, cy, cz, cw)
    local r1 = t * 2.2 + e.bob_p
    gfx.move_q(e.ring_a, x, y, z, 0.0, math.sin(r1 * 0.5), 0.0, math.cos(r1 * 0.5))
    local r2 = -t * 1.75 + e.bob_p
    local tqx, tqy, tqz, tqw = quat_x(0.42)
    local y2x, y2y, y2z, y2w = quat_y(r2)
    local dx_, dy_, dz_, dw_ = qmul(y2x, y2y, y2z, y2w, tqx, tqy, tqz, tqw)
    gfx.move_q(e.ring_b, x, y, z, dx_, dy_, dz_, dw_)
    local fqx, fqy, fqz, fqw = quat_look_yaw(e.yaw)
    local ex, ey, ez = qrot(fqx, fqy, fqz, fqw, 0.0, 0.0, -0.34)
    gfx.move_q(e.eye, x + ex, y + ey, z + ez, fqx, fqy, fqz, fqw)
    local pv = (e.flash > 0.0) and 2 or ((e.windup > 0.0) and 1 or 0)
    if e._pv ~= pv then
        e._pv = pv
        if pv == 2 then
            paint_box(e.core, 1.0, 0.72, 0.94, 2.0)
            paint_box(e.eye, 1.0, 0.94, 1.0, 2.4)
        elseif pv == 1 then
            paint_box(e.core, 0.95, 0.42, 0.80, 1.75)
            paint_box(e.eye, 1.0, 0.50, 0.68, 2.3)
        else
            paint_box(e.core, 0.85, 0.22, 0.66, 1.15)
            paint_box(e.eye, 0.98, 0.94, 1.0, 2.0)
        end
    end
end

local function render_stalker(e, t)
    local qx, qy, qz, qw = quat_look_yaw(e.yaw)
    local tilt = 0.0
    if e.state == "lunge" then
        tilt = -0.24
    elseif e.state == "windup" then
        tilt = 0.20
    end
    if tilt ~= 0.0 then
        local tx, ty, tz, tw = quat_x(tilt)
        qx, qy, qz, qw = qmul(qx, qy, qz, qw, tx, ty, tz, tw)
    end
    local bob = (e.state == "chase") and (math.abs(math.sin(t * 9.0 + e.leg_p)) * 0.05) or 0.0
    local crouch = (e.state == "windup") and -0.08 or 0.0
    local function place(box, lx, ly, lz)
        local wx, wy, wz = qrot(qx, qy, qz, qw, lx, ly, lz)
        gfx.move_q(box, e.x + wx, wy + bob + crouch, e.z + wz, qx, qy, qz, qw)
    end
    place(e.body, 0.0, 0.52, 0.0)
    place(e.head, 0.0, 0.68, -0.52)
    place(e.fin, 0.0, 0.86, 0.04)
    place(e.eye, 0.0, 0.70, -0.73)
    place(e.tail, 0.0, 0.62, 0.66)
    local pv = (e.flash > 0.0) and 2 or ((e.state == "windup" or e.state == "lunge") and 1 or 0)
    if e._pv ~= pv then
        e._pv = pv
        if pv == 2 then
            paint_box(e.body, 0.52, 0.34, 0.62, 1.05)
            paint_box(e.fin, 1.0, 0.58, 0.86, 2.0)
        elseif pv == 1 then
            paint_box(e.body, 0.22, 0.12, 0.28, 0.55)
            paint_box(e.fin, 0.98, 0.40, 0.80, 1.95)
        else
            paint_box(e.body, 0.11, 0.07, 0.17, 0.35)
            paint_box(e.fin, 0.88, 0.22, 0.68, 1.25)
        end
    end
end

local function render_sentinel(e, t)
    local qx, qy, qz, qw = quat_look_yaw(e.yaw)
    local bob = math.abs(math.sin(t * 4.6 + e.stride)) * 0.045
    local function place(box, lx, ly, lz)
        local wx, _, wz = qrot(qx, qy, qz, qw, lx, ly, lz)
        gfx.move_q(box, e.x + wx, ly + bob, e.z + wz, qx, qy, qz, qw)
    end
    place(e.torso, 0.0, 1.30, 0.0)
    place(e.chest, 0.0, 1.45, -0.40)
    place(e.head, 0.0, 2.05, -0.06)
    place(e.eye, 0.0, 2.06, -0.28)
    place(e.sh_l, -0.70, 1.68, 0.0)
    place(e.sh_r, 0.70, 1.68, 0.0)
    place(e.leg_l, -0.27, 0.38, 0.0)
    place(e.leg_r, 0.27, 0.38, 0.0)
    place(e.cannon, 0.76, 1.40, -0.34)
    place(e.muzzle, 0.76, 1.40, -0.80)
    local pv = (e.flash > 0.0) and 2 or ((e.windup > 0.0) and 1 or 0)
    if e._pv ~= pv then
        e._pv = pv
        if pv == 2 then
            paint_box(e.torso, 0.46, 0.42, 0.56, 1.0)
            paint_box(e.chest, 1.0, 0.78, 0.45, 2.0)
        elseif pv == 1 then
            paint_box(e.torso, 0.17, 0.15, 0.21, 0.55)
            paint_box(e.chest, 1.0, 0.62, 0.26, 1.7)
            paint_box(e.eye, 1.0, 0.68, 0.3, 2.3)
        else
            paint_box(e.torso, 0.10, 0.095, 0.14, 0.30)
            paint_box(e.chest, 1.0, 0.56, 0.18, 0.95)
            paint_box(e.eye, 1.0, 0.45, 0.15, 1.95)
        end
    end
end

local function render_boss(t)
    local b = state.boss
    if not b.active then return end
    local bx, by, bz = b.x, b.y, b.z
    -- spun octahedron core
    local q0x, q0y, q0z, q0w = quat_x(0.62)
    local q1x, q1y, q1z, q1w = quat_y(math.pi * 0.25)
    local m1x, m1y, m1z, m1w = qmul(q0x, q0y, q0z, q0w, q1x, q1y, q1z, q1w)
    local q2x, q2y, q2z, q2w = quat_y(b.spin)
    local qx, qy, qz, qw = qmul(q2x, q2y, q2z, q2w, m1x, m1y, m1z, m1w)
    gfx.move_q(b.core, bx, by, bz, qx, qy, qz, qw)

    -- glowing face core + eye along the facing direction
    local fqx, fqy, fqz, fqw = quat_look_yaw(b.face_yaw)
    local ix, iy, iz = qrot(fqx, fqy, fqz, fqw, 0.0, 0.0, -0.74)
    local s2x, s2y, s2z, s2w = quat_y(b.spin * 2.0 + 0.4)
    local f2x, f2y, f2z, f2w = qmul(s2x, s2y, s2z, s2w, q0x, q0y, q0z, q0w)
    gfx.move_q(b.inner, bx + ix, by + iy, bz + iz, f2x, f2y, f2z, f2w)
    local ex, ey, ez = qrot(fqx, fqy, fqz, fqw, 0.0, 0.0, -1.08)
    gfx.move_q(b.eye, bx + ex, by + ey, bz + ez, fqx, fqy, fqz, fqw)

    -- four spinning rotor arms
    local arm_ang = b.spin * 1.15
    local arm_scale = (b.phase == 2) and 1.18 or 1.0
    for i = 1, 4 do
        local a = arm_ang + (i - 1) * math.pi * 0.5
        local adx, adz = math.sin(a), math.cos(a)
        gfx.move_q(b.arm_boxes[i], bx + adx * 1.48 * arm_scale, by, bz + adz * 1.48 * arm_scale,
            0.0, math.sin(a * 0.5), 0.0, math.cos(a * 0.5))
    end
    -- four armour shells + glowing vents between them
    local sh_rad = (b.phase == 2) and 2.08 or 1.42
    for i = 1, 4 do
        local a = arm_ang + (i - 1) * math.pi * 0.5 + math.pi * 0.25
        local sx_ = bx + math.cos(a) * sh_rad
        local sz_ = bz + math.sin(a) * sh_rad
        local sy_ = by + ((b.phase == 2) and math.sin(t * 2.0 + i * 1.3) * 0.16 or 0.0)
        local yaw = -a + math.pi * 0.5
        gfx.move_q(b.shell_boxes[i], sx_, sy_, sz_, 0.0, math.sin(yaw * 0.5), 0.0, math.cos(yaw * 0.5))
        local vr = sh_rad + 0.30
        local vx = bx + math.cos(a) * vr
        local vz = bz + math.sin(a) * vr
        gfx.move_q(b.vent_boxes[i], vx, by, vz, 0.0, math.sin(-a * 0.5), 0.0, math.cos(-a * 0.5))
    end
    -- two turret nodes on opposite rotor tips
    for i = 1, 2 do
        local a = arm_ang + (i - 1) * math.pi
        local ta = a + t * 2.0
        gfx.move_q(b.turret_boxes[i], bx + math.sin(a) * 2.58 * arm_scale, by + 0.36, bz + math.cos(a) * 2.58 * arm_scale,
            0.0, math.sin(ta * 0.5), 0.0, math.cos(ta * 0.5))
    end
    gfx.move_q(b.crown, bx, by + 1.26, bz, 0.0, 0.0, 0.0, 1.0)
    gfx.move_q(b.crown_light, bx, by + 1.76, bz, 0.0, 0.0, 0.0, 1.0)

    local want_flash = b.flash > 0.0
    if b._vflash ~= want_flash or b._vphase ~= b.phase then
        b._vflash, b._vphase = want_flash, b.phase
        local glow, accent
        if b.phase == 2 then
            glow = { 0.90, 0.30, 0.14 }
            accent = { 1.00, 0.24, 0.22 }
        else
            glow = { 0.22, 0.62, 0.92 }
            accent = { 1.00, 0.74, 0.30 }
        end
        local boost = want_flash and 1.0 or 0.0
        paint_box(b.core, want_flash and 0.35 or 0.055, want_flash and 0.35 or 0.060, want_flash and 0.46 or 0.100,
            want_flash and 1.3 or 0.35)
        paint_box(b.inner, glow[1], glow[2], glow[3], 0.98 + boost)
        paint_box(b.eye, accent[1], accent[2], accent[3], 1.5 + boost)
        paint_box(b.crown_light, accent[1], accent[2], accent[3], 1.2 + boost)
        for i = 1, 4 do
            paint_box(b.vent_boxes[i], accent[1], accent[2], accent[3], 0.92 + boost * 0.8)
        end
        for i = 1, 2 do
            paint_box(b.turret_boxes[i], accent[1], accent[2], accent[3], 1.15 + boost)
        end
    end
end

local function render_beam()
    local b = state.boss
    local beam = state.beam
    if b.active and not b.dying and (b.laser_warn or b.laser_on) then
        local ang = b.laser_ang
        local dx, dz = math.cos(ang), math.sin(ang)
        local length = 15.4
        local r0 = 1.05
        local mx = b.x + dx * (r0 + length * 0.5)
        local mz = b.z + dz * (r0 + length * 0.5)
        local y = 1.38
        if b.laser_warn then
            paint_box(beam.outer, 1.0, 0.22, 0.24, 1.6, 0.34)
            paint_box(beam.inner, 1.0, 0.35, 0.3, 2.0, 0.62)
            set_box_size(beam.outer, 0.07, 0.07, length)
            set_box_size(beam.inner, 0.03, 0.03, length)
        else
            paint_box(beam.outer, 1.0, 0.14, 0.18, 2.6, 0.95)
            paint_box(beam.inner, 1.0, 0.92, 0.82, 3.2, 1.0)
            set_box_size(beam.outer, 0.20, 0.20, length)
            set_box_size(beam.inner, 0.075, 0.075, length)
        end
        local qx, qy, qz, qw = fx.quat_from_z(dx, 0.0, dz)
        gfx.move_q(beam.outer, mx, y, mz, qx, qy, qz, qw)
        gfx.move_q(beam.inner, mx, y, mz, qx, qy, qz, qw)
        beam.on = true
    elseif beam.on then
        beam.on = false
        gfx.park(beam.outer)
        gfx.park(beam.inner)
    end
end

local function render_models(raw_dt)
    local p = state.player
    local cam = state.cam
    local t = state.time

    -- first-person weapon models
    local show = (state.mode == "playing")
    local bob_x = math.sin(p.bob_t) * 0.016 * p.bob_amp
    local bob_y = math.abs(math.cos(p.bob_t)) * 0.018 * p.bob_amp
    local focus_k = p.focus_active and 1.0 or 0.0
    local reload_k = 0.0
    if p.reloading then
        local f = clamp(1.0 - p.reload_t / math.max(0.01, p.reload_dur), 0.0, 1.0)
        reload_k = math.sin(f * math.pi)
    end
    local switch_k = math.sin(clamp(p.switch_t / 0.26, 0.0, 1.0) * math.pi)
    local dash_k = (p.dash_t > 0.0) and clamp(p.dash_t / DASH_TIME, 0.0, 1.0) or 0.0
    local offx = bob_x - focus_k * 0.105
    local offy = -0.012 - bob_y - reload_k * 0.24 - switch_k * 0.22 - dash_k * 0.16 - focus_k * 0.06 - p.kick * 0.02
    local offz = -p.kick * 0.075 - focus_k * 0.085
    local muzzle_set = false
    for wi = 1, 2 do
        local wm = state.weapon_models[wi]
        local active = show and p.weapon == wi
        local parts = wm.parts
        for j = 1, #parts do
            local part = parts[j]
            if active then
                local lx, ly, lz = part.ox + offx, part.oy + offy, part.oz + offz
                local wx = cam.ex + cam.rx * lx + cam.ux * ly + cam.fx * lz
                local wy = cam.ey + cam.uy * ly + cam.fy * lz
                local wz = cam.ez + cam.rz * lx + cam.uz * ly + cam.fz * lz
                gfx.move_q(part.box, wx, wy, wz, cam.qx, cam.qy, cam.qz, cam.qw)
                part._shown = true
            elseif part._shown then
                part._shown = false
                gfx.park(part.box)
            end
        end
        if active and not muzzle_set then
            muzzle_set = true
            local lx, ly, lz = wm.muzzle_lx + offx, wm.muzzle_ly + offy, wm.muzzle_lz + offz
            p.muzzle_x = cam.ex + cam.rx * lx + cam.ux * ly + cam.fx * lz
            p.muzzle_y = cam.ey + cam.uy * ly + cam.fy * lz
            p.muzzle_z = cam.ez + cam.rz * lx + cam.uz * ly + cam.fz * lz
        end
    end

    -- hostile models
    local motes = state.enemies.mote
    for i = 1, #motes do
        if motes[i].active then render_mote(motes[i], t) end
    end
    local stalkers = state.enemies.stalker
    for i = 1, #stalkers do
        if stalkers[i].active then render_stalker(stalkers[i], t) end
    end
    local sentinels = state.enemies.sentinel
    for i = 1, #sentinels do
        if sentinels[i].active then render_sentinel(sentinels[i], t) end
    end
    render_boss(t)
    render_beam()

    -- bullets
    for i = 1, BULLET_MAX do
        local b = state.bullets[i]
        if b.active then
            local a = b.spin + t * 5.0
            local by1x, by1y, by1z, by1w = quat_y(a)
            local bx1x, bx1y, bx1z, bx1w = quat_x(a * 0.6)
            local qx1, qy1, qz1, qw1 = qmul(by1x, by1y, by1z, by1w, bx1x, bx1y, bx1z, bx1w)
            gfx.move_q(b.box, b.x, b.y, b.z, qx1, qy1, qz1, qw1)
        end
    end
    -- pickups
    for i = 1, PICKUP_MAX do
        local pk = state.pickups[i]
        if pk.active then
            local y = 0.55 + math.sin(pk.t * 3.2 + i) * 0.10
            local a = pk.t * 2.2 + i
            gfx.move_q(pk.box, pk.x, y, pk.z, 0.0, math.sin(a * 0.5), 0.0, math.cos(a * 0.5))
            local a2 = -a * 0.7
            gfx.move_q(pk.cap, pk.x, y + 0.20, pk.z, 0.0, math.sin(a2 * 0.5), 0.0, math.cos(a2 * 0.5))
        end
    end
end

local function update_lights(raw_dt)
    local a = state.accent
    local pulse = 0.88 + 0.12 * math.sin(state.time * 2.2)
    gfx.light(0.0, 2.6, 0.0, 18.0, a[1], a[2], a[3], 1.05 * pulse)
    gfx.light(-12.7, 7.6, -12.7, 20.0, 0.30, 0.62, 1.0, 0.80)
    gfx.light(12.7, 7.6, 12.7, 20.0, 1.0, 0.45, 0.18, 0.70)
    local p = state.player
    if p.focus_active then
        gfx.light(p.x, 2.4, p.z, 9.0, 0.35, 0.80, 1.0, 0.6)
    end
    if state.muzzle_t > 0.0 then
        local k = state.muzzle_t / 0.06
        gfx.light(p.muzzle_x, p.muzzle_y, p.muzzle_z, 8.0, 1.0, 0.82, 0.55, 2.0 * k)
    end
    local b = state.boss
    if b.active then
        local pc = (b.phase == 2) and C_RED or C_AMBER
        gfx.light(b.x, b.y + 0.4, b.z, 15.0, pc[1], pc[2], pc[3], 1.15)
    end
end

local function update_ambient_fx(raw_dt)
    state.ambient_t -= raw_dt
    if state.ambient_t <= 0.0 then
        state.ambient_t = 0.16
        local a = state.accent
        local ang = rand() * 6.283
        local r = rand_range(0.5, 5.5)
        gfx.emit(math.cos(ang) * r, 0.15, math.sin(ang) * r, 1, a[1], a[2], a[3], 0.3, 1.1, 0.07, 1.9)
        if rand() < 0.4 then
            local ex = rand_range(-12.0, 12.0)
            local ez = ((rand() < 0.5) and -1.0 or 1.0) * rand_range(11.5, 13.2)
            gfx.emit(ex, 0.3, ez, 1, a[1] * 0.8, a[2] * 0.8, a[3] * 0.8, 0.4, 1.4, 0.06, 1.6)
        end
    end
end

-- ---------------------------------------------------------------------------
-- HUD / overlays
-- ---------------------------------------------------------------------------

local function text_center_at(cx, y, scale, text, r, g, b, a)
    local x = cx - ui.text_width(text, scale) * 0.5
    if x < 0.0 then x = 0.0 end
    ui.text_shadow(x, y, scale, text, r, g, b, a)
end

local function draw_crosshair()
    local p = state.player
    if not p then return end
    local cx, cy = ui.W * 0.5, ui.H * 0.5
    local gap = 7.0 + p.spread * 520.0 + p.bob_amp * 2.5 + p.kick * 3.5
    if p.focus_active then
        gap = gap * 0.55 + 1.5
    end
    if p.reloading then
        gap = gap + math.sin(state.time * 18.0) * 1.5
    end
    local len = 6.0
    local alpha = (p.dash_t > 0.0) and 0.4 or 0.95
    local r, g, b = 0.90, 0.97, 1.0
    if p.focus_active then
        r, g, b = 0.45, 0.92, 1.0
    end
    ui.rect(cx - gap - len, cy - 1, len, 2, r, g, b, alpha)
    ui.rect(cx + gap, cy - 1, len, 2, r, g, b, alpha)
    ui.rect(cx - 1, cy - gap - len, 2, len, r, g, b, alpha)
    ui.rect(cx - 1, cy + gap, 2, len, r, g, b, alpha)
    ui.rect(cx - 1.5, cy - 1.5, 3, 3, 1.0, 1.0, 1.0, alpha)

    if p.focus_active then
        local d = 48.0
        local fr, fg, fb, fa = 0.45, 0.92, 1.0, 0.75
        ui.rect(cx - d, cy - d, 11, 2, fr, fg, fb, fa)
        ui.rect(cx - d, cy - d, 2, 11, fr, fg, fb, fa)
        ui.rect(cx + d - 11, cy - d, 11, 2, fr, fg, fb, fa)
        ui.rect(cx + d - 2, cy - d, 2, 11, fr, fg, fb, fa)
        ui.rect(cx - d, cy + d - 2, 11, 2, fr, fg, fb, fa)
        ui.rect(cx - d, cy + d - 11, 2, 11, fr, fg, fb, fa)
        ui.rect(cx + d - 11, cy + d - 2, 11, 2, fr, fg, fb, fa)
        ui.rect(cx + d - 2, cy + d - 11, 2, 11, fr, fg, fb, fa)
    end

    if state.hitmarker_t > 0.0 then
        local k = clamp(state.hitmarker_t / 0.13, 0.0, 1.0)
        local kill = state.hitmarker_kill
        local m = 11.0 + (1.0 - k) * 6.0 + (kill and 4.0 or 0.0)
        local l = kill and 8.0 or 6.0
        local th = kill and 3.0 or 2.0
        local mr, mg, mb = 1.0, 1.0, 1.0
        if kill then
            mr, mg, mb = 1.0, 0.28, 0.30
        end
        local function corner(sx, sy)
            ui.rect(cx + sx * m - ((sx > 0.0) and 0.0 or l), cy + sy * m - th * 0.5, l, th, mr, mg, mb, 0.95)
            ui.rect(cx + sx * m - th * 0.5, cy + sy * m - ((sy > 0.0) and 0.0 or l), th, l, mr, mg, mb, 0.95)
        end
        corner(-1.0, -1.0)
        corner(1.0, -1.0)
        corner(-1.0, 1.0)
        corner(1.0, 1.0)
    end
end

local function draw_world_bars()
    for kind, pool in pairs(state.enemies) do
        for i = 1, #pool do
            local e = pool[i]
            if e.active and (e.hpbar_t > 0.0 or e.flash > 0.0) then
                local top_y = (kind == "mote") and (e.y + 0.82) or ((kind == "stalker") and 1.30 or 2.55)
                local sx, sy, depth = project_point(e.x, top_y, e.z)
                if sx and depth < 42.0 then
                    local w = (kind == "sentinel") and 68.0 or 52.0
                    local frac = clamp(e.hp / e.max_hp, 0.0, 1.0)
                    local c = (kind == "sentinel") and C_ORANGE or C_MAGENTA
                    ui.rect(sx - w * 0.5 - 1, sy - 1, w + 2, 7, 0.0, 0.0, 0.0, 0.62)
                    ui.rect(sx - w * 0.5, sy, w * frac, 5, c[1], c[2], c[3], 0.95)
                    if frac < 1.0 then
                        ui.rect(sx - w * 0.5 + w * frac, sy, 1.5, 5, 1.0, 1.0, 1.0, 0.8)
                    end
                end
            end
        end
    end
end

local function draw_banner()
    local bn = state.banner
    if not bn then return end
    local k = bn.t / math.max(0.01, bn.life)
    local alpha = 1.0
    if k < 0.10 then
        alpha = k / 0.10
    elseif k > 0.76 then
        alpha = (1.0 - k) / 0.24
    end
    alpha = clamp(alpha, 0.0, 1.0)
    local W = ui.W
    local y = 116.0
    local c = bn.color
    ui.rect(W * 0.5 - 250, y - 10, 500, 68, 0.01, 0.02, 0.05, 0.55 * alpha)
    ui.rect(W * 0.5 - 250, y - 10, 500, 2, c[1], c[2], c[3], 0.95 * alpha)
    text_center_at(W * 0.5, y + 2, 1.5, bn.title, c[1], c[2], c[3], alpha)
    text_center_at(W * 0.5, y + 36, 0.82, bn.sub, 0.86, 0.90, 0.98, 0.9 * alpha)
end

local function draw_hud()
    local p = state.player
    if not p then return end
    local W, H = ui.W, ui.H
    local a = state.accent

    -- top-left suit status
    local lx, ly = 24.0, 22.0
    ui.rect(lx, ly, 262, 96, 0.02, 0.035, 0.065, 0.72)
    ui.rect(lx, ly, 3, 96, a[1], a[2], a[3], 0.95)
    local hp_frac = clamp(p.hp / p.max_hp, 0.0, 1.0)
    local low = (p.hp < 32.0) and (0.55 + 0.45 * math.sin(state.time * 9.0)) or 0.0
    ui.text(lx + 14, ly + 8, 0.74, "INTEGRITY", 0.70, 0.82, 0.92, 0.95)
    ui.text_right(lx + 252, ly + 8, 0.95, string.format("%d", math.ceil(p.hp)), 0.94, 0.97, 1.0, 1.0)
    ui.rect(lx + 14, ly + 24, 238, 12, 0.09, 0.11, 0.16, 0.9)
    if hp_frac > 0.0 then
        ui.rect(lx + 14, ly + 24, 238 * hp_frac, 12, 0.92 + 0.08 * low, 0.28 - 0.10 * low, 0.32 - 0.10 * low, 1.0)
    end
    -- focus bar
    local f_frac = clamp(p.focus / 100.0, 0.0, 1.0)
    ui.text(lx + 14, ly + 44, 0.68, "FOCUS", 0.62, 0.84, 0.94, 0.9)
    ui.rect(lx + 70, ly + 47, 182, 7, 0.07, 0.10, 0.15, 0.9)
    if f_frac > 0.0 then
        ui.rect(lx + 70, ly + 47, 182 * f_frac, 7, 0.30, 0.82, 1.0, 1.0)
    end
    -- overdrive bar
    local o_frac = clamp(p.overdrive / 100.0, 0.0, 1.0)
    ui.text(lx + 14, ly + 62, 0.68, "OVERDRIVE", 0.86, 0.76, 0.42, 0.9)
    ui.rect(lx + 94, ly + 65, 158, 7, 0.10, 0.09, 0.06, 0.9)
    if p.od_time > 0.0 then
        ui.rect(lx + 94, ly + 65, 158 * clamp(p.od_time / OVERDRIVE_TIME, 0.0, 1.0), 7, 1.0, 0.80, 0.32, 1.0)
    elseif o_frac > 0.0 then
        local pulse = (p.overdrive >= 100.0) and (0.72 + 0.28 * math.sin(state.time * 8.0)) or 1.0
        ui.rect(lx + 94, ly + 65, 158 * o_frac, 7, 1.0 * pulse, 0.68 * pulse, 0.22 * pulse, 1.0)
    end
    if p.overdrive >= 100.0 and p.od_time <= 0.0 then
        ui.text_right(lx + 252, ly + 74, 0.62, "READY [B]", 1.0, 0.86, 0.4, 0.65 + 0.35 * math.sin(state.time * 10.0))
    end

    -- top-right score panel (sits below the web shell utility bar)
    local rx = W - 24.0
    local ry = 62.0
    ui.rect(rx - 202, ry, 202, 106, 0.012, 0.022, 0.042, 0.82)
    ui.rect(rx - 3, ry, 3, 106, a[1], a[2], a[3], 0.95)
    ui.text_right(rx - 12, ry + 8, 0.72, "SCORE", 0.70, 0.82, 0.92, 0.95)
    ui.text_right(rx - 12, ry + 20, 1.45, string.format("%06d", p.score), 0.96, 0.98, 1.0, 1.0)
    local acc = (p.shots > 0) and (p.hits / p.shots * 100.0) or 0.0
    ui.text_right(rx - 12, ry + 52, 0.64, string.format("KILLS %d   STREAK x%d", p.kills, p.streak), 0.82, 0.88, 0.95, 0.95)
    ui.text_right(rx - 12, ry + 68, 0.64, string.format("ACC %d%%   TIME %.1f", math.floor(acc), state.play_time), 0.82, 0.88, 0.95, 0.95)
    local wlabel
    if state.wave > WAVE_COUNT then
        wlabel = "BOSS // WARDEN-OS"
    else
        wlabel = "WAVE " .. string.format("%02d", math.max(1, state.wave)) .. " / " .. string.format("%02d", WAVE_COUNT)
    end
    ui.text_right(rx - 12, ry + 86, 0.64, wlabel, a[1], a[2], a[3], 0.95)

    -- boss integrity bar
    local b = state.boss
    if b.active and b.state ~= "intro" then
        local bw = 520.0
        local bx = (W - bw) * 0.5
        local by = 30.0
        local frac = clamp(b.hp / b.max_hp, 0.0, 1.0)
        local pc = (b.phase == 2) and C_RED or C_GOLD
        text_center_at(W * 0.5, by - 6, 0.86,
            (b.phase == 2) and "WARDEN-OS // PHASE II" or "WARDEN-OS // PHASE I",
            pc[1], pc[2], pc[3], 1.0)
        ui.rect(bx - 2, by + 14, bw + 4, 18, 0.0, 0.0, 0.0, 0.65)
        ui.rect(bx, by + 16, bw, 14, 0.10, 0.07, 0.10, 0.9)
        if frac > 0.0 then
            ui.rect(bx, by + 16, bw * frac, 14, pc[1], pc[2], pc[3], 1.0)
            ui.rect(bx, by + 16, bw * frac, 4, 1.0, 1.0, 1.0, 0.32)
        end
        ui.rect(bx + bw * 0.5 - 1, by + 14, 2, 18, 1.0, 1.0, 1.0, 0.6)
    end

    -- bottom-right weapon panel
    local wx, wy = W - 302.0, H - 132.0
    local def = WEAPON_DEFS[p.weapon]
    ui.rect(wx, wy, 278, 104, 0.02, 0.035, 0.065, 0.74)
    ui.rect(wx, wy, 278, 3, def.color[1], def.color[2], def.color[3], 0.95)
    ui.text(wx + 14, wy + 12, 0.76, def.name, 0.82, 0.90, 0.98, 0.95)
    local ammo = p.ammo[p.weapon]
    local ar, ag, ab = 0.96, 0.98, 1.0
    if p.reloading then
        ar, ag, ab = 0.6, 0.66, 0.76
    elseif ammo <= math.max(1, math.floor(def.mag * 0.25)) then
        ar, ag, ab = 1.0, 0.38, 0.35
    end
    ui.text_right(wx + 252, wy + 32, 2.3, string.format("%d", ammo), ar, ag, ab, 1.0)
    ui.text(wx + 16, wy + 58, 0.95, "/ " .. tostring(def.mag), 0.62, 0.70, 0.82, 0.9)
    if p.reloading then
        local f = 1.0 - clamp(p.reload_t / math.max(0.01, p.reload_dur), 0.0, 1.0)
        ui.rect(wx + 14, wy + 74, 250, 6, 0.09, 0.11, 0.16, 0.9)
        ui.rect(wx + 14, wy + 74, 250 * f, 6, 1.0, 0.72, 0.32, 1.0)
    end
    for i = 1, 2 do
        local wd = WEAPON_DEFS[i]
        local on = (p.weapon == i)
        local lr, lg, lb, la = 0.5, 0.58, 0.7, 0.7
        if on then
            lr, lg, lb, la = wd.color[1], wd.color[2], wd.color[3], 1.0
        end
        ui.text(wx + 14 + (i - 1) * 118, wy + 83, 0.66, "[" .. i .. "] " .. wd.tag, lr, lg, lb, la)
    end

    -- hurt vignette
    if p.hurt_t > 0.0 then
        local k = clamp(p.hurt_t / 0.55, 0.0, 1.0)
        ui.rect(0, 0, W, 46, 1.0, 0.12, 0.16, 0.45 * k)
        ui.rect(0, H - 46, W, 46, 1.0, 0.12, 0.16, 0.45 * k)
        ui.rect(0, 0, 46, H, 1.0, 0.12, 0.16, 0.45 * k)
        ui.rect(W - 46, 0, 46, H, 1.0, 0.12, 0.16, 0.45 * k)
    end
    if p.hp < 32.0 and state.mode == "playing" then
        local k = 0.16 + 0.10 * math.sin(state.time * 7.0)
        ui.rect(0, 0, W, 26, 1.0, 0.10, 0.14, k)
        ui.rect(0, H - 26, W, 26, 1.0, 0.10, 0.14, k)
        ui.rect(0, 0, 26, H, 1.0, 0.10, 0.14, k)
        ui.rect(W - 26, 0, 26, H, 1.0, 0.10, 0.14, k)
    end
    if p.focus_active then
        ui.rect(0, 0, W, 4, 0.35, 0.86, 1.0, 0.65)
        ui.rect(0, H - 4, W, 4, 0.35, 0.86, 1.0, 0.65)
        ui.rect(0, 0, 4, H, 0.35, 0.86, 1.0, 0.65)
        ui.rect(W - 4, 0, 4, H, 0.35, 0.86, 1.0, 0.65)
    end
    if p.od_time > 0.0 then
        local k = 0.45 + 0.25 * math.sin(state.time * 9.0)
        ui.rect(0, 0, W, 5, 1.0, 0.78, 0.32, k)
        ui.rect(0, H - 5, W, 5, 1.0, 0.78, 0.32, k)
    end

    -- directional damage indicator
    if state.hurt_dir_t > 0.0 then
        local rel = wrap_angle(state.hurt_dir_ang - p.yaw)
        local cx, cy = W * 0.5, H * 0.5
        local sx = cx + math.sin(rel) * 185.0
        local sy = cy - math.cos(rel) * 108.0
        local k = clamp(state.hurt_dir_t, 0.0, 1.0)
        ui.rect(sx - 17, sy - 4, 34, 8, 1.0, 0.22, 0.25, 0.85 * k)
        ui.rect(sx - 4, sy - 17, 8, 34, 1.0, 0.22, 0.25, 0.85 * k)
    end

    -- focus / overdrive countdown text near crosshair
    if p.od_time > 0.0 then
        text_center_at(W * 0.5, H * 0.5 + 108, 0.72, string.format("OVERDRIVE %.1fs", p.od_time), 1.0, 0.84, 0.4, 0.9)
    end

    draw_banner()
end

local function draw_pause()
    local W, H = ui.W, ui.H
    ui.rect(0, 0, W, H, 0.005, 0.010, 0.030, 0.62)
    local bw, bh = 600.0, 310.0
    local bx, by = (W - bw) * 0.5, (H - bh) * 0.5
    ui.panel(bx, by, bw, bh, 0.92, 0.02, 0.035, 0.07)
    ui.rect(bx, by, bw, 4, 0.25, 0.80, 1.0, 1.0)
    text_center_at(W * 0.5, by + 26, 1.85, "SYSTEM PAUSED", 0.72, 0.94, 1.0, 1.0)
    text_center_at(W * 0.5, by + 70, 0.88, "REACTOR STANDBY // SYSTEMS HOLDING", 0.75, 0.84, 0.92, 0.9)
    local lines = {
        "WASD MOVE  -  MOUSE AIM / LMB FIRE  -  RMB FOCUS BULLET-TIME",
        "SPACE / SHIFT DASH  -  E RELOAD  -  1 / 2 SWITCH WEAPON",
        "B OVERDRIVE  -  TAB / ESC RESUME  -  M MUTE",
    }
    for i = 1, #lines do
        text_center_at(W * 0.5, by + 116 + (i - 1) * 28, 0.84, lines[i], 0.82, 0.88, 0.96, 0.95)
    end
    local a = 0.7 + 0.3 * math.sin(state.time * 5.0)
    text_center_at(W * 0.5, by + 246, 0.82, "PRESS TAB / ESC OR CLICK RESUME TO CONTINUE", 1.0, 0.82, 0.36, a)
end

local function draw_end_card(won)
    local W, H = ui.W, ui.H
    ui.rect(0, 0, W, H, 0.005, 0.010, 0.030, won and 0.42 or 0.58)
    local res = state.last_result
    local bw, bh = 680.0, 356.0
    local bx, by = (W - bw) * 0.5, (H - bh) * 0.5
    ui.panel(bx, by, bw, bh, 0.94, 0.015, 0.028, 0.06)
    local c = won and C_GOLD or C_RED
    ui.rect(bx, by, bw, 4, c[1], c[2], c[3], 1.0)
    ui.rect(bx, by + bh - 4, bw, 4, c[1], c[2], c[3], 0.85)
    if won and res then
        ui.text(bx + 34, by + 24, 2.0, "FORGE SECURED", 1.0, 0.90, 0.62, 1.0)
        ui.text(bx + 36, by + 68, 0.84, "WARDEN-OS DESTROYED // FORGE PURIFIED", 0.78, 0.86, 0.94, 0.9)
        local rank = res.rank
        local rc = (rank == "S") and C_GOLD or ((rank == "A") and C_MINT or ((rank == "B") and C_CYAN or C_WHITE))
        ui.rect(bx + 36, by + 108, 172, 176, 0.03, 0.05, 0.09, 0.9)
        ui.rect(bx + 36, by + 108, 172, 4, rc[1], rc[2], rc[3], 1.0)
        text_center_at(bx + 36 + 86, by + 120, 0.72, "RANK", rc[1], rc[2], rc[3], 0.85)
        text_center_at(bx + 36 + 86, by + 150, 3.5, rank, rc[1], rc[2], rc[3], 1.0)
        local lines = {
            { "TIME", string.format("%.1fs", res.time) },
            { "KILLS", tostring(res.kills) },
            { "ACCURACY", string.format("%.0f%%", res.accuracy * 100.0) },
            { "BEST STREAK", "x" .. tostring(res.best_streak) },
            { "DAMAGE TAKEN", string.format("%.0f", res.damage) },
            { "FINAL SCORE", tostring(res.score) },
        }
        for i = 1, #lines do
            local y = by + 108 + (i - 1) * 29
            ui.text(bx + 240, y, 0.82, lines[i][1], 0.66, 0.76, 0.88, 0.9)
            ui.text_right(bx + bw - 32, y, 0.95, lines[i][2], 0.94, 0.97, 1.0, 1.0)
        end
        if state.end_t > 0.5 then
            local a = 0.7 + 0.3 * math.sin(state.time * 5.0)
            text_center_at(W * 0.5, by + bh - 48, 0.86, "PRESS R / SPACE OR CLICK TO DEPLOY AGAIN", 1.0, 0.88, 0.5, a)
        end
    else
        local p = state.player
        ui.text(bx + 34, by + 24, 2.0, "SIGNAL LOST", 1.0, 0.42, 0.42, 1.0)
        ui.text(bx + 36, by + 68, 0.88, "GUARDIAN OFFLINE // FORGE OVERRUN", 0.8, 0.82, 0.9, 0.9)
        text_center_at(W * 0.5, by + 150, 1.05,
            string.format("WAVE %02d   KILLS %d   SCORE %d", math.max(1, math.min(state.wave, WAVE_COUNT)), p.kills, p.score),
            0.86, 0.9, 0.98, 1.0)
        if state.end_t > 0.5 then
            local a = 0.7 + 0.3 * math.sin(state.time * 5.0)
            text_center_at(W * 0.5, by + bh - 88, 0.9, "PRESS R / SPACE OR CLICK TO RETRY", 1.0, 0.62, 0.56, a)
        end
    end
end

local function draw_title_canvas()
    local W, H = ui.W, ui.H
    ui.rect(0, 0, W, H, 0.005, 0.012, 0.030, 0.42)
    ui.rect(0, 0, W, 3, 0.25, 0.80, 1.0, 0.9)
    ui.text(48, 38, 0.88, "MOONLITE ENGINE // FIRST-PERSON SHOOTER STARTER KIT", 0.55, 0.82, 0.95, 0.95)
    ui.text(44, 72, 4.5, "STARFORGE", 0.62, 0.92, 1.0, 1.0)
    ui.text(52, 198, 1.66, "P R O T O C O L", 1.0, 0.82, 0.40, 1.0)
    ui.text(52, 248, 0.94, "HOLD THE ORBITAL FORGE AGAINST FOUR WAVES AND BREAK WARDEN-OS.", 0.85, 0.90, 0.97, 0.95)
    local lines = {
        "WASD MOVE  -  MOUSE LOOK  -  LMB FIRE  -  RMB FOCUS BULLET-TIME",
        "SPACE / SHIFT DASH  -  E RELOAD  -  1 / 2 WEAPONS  -  B OVERDRIVE  -  TAB PAUSE",
    }
    for i = 1, #lines do
        ui.text(52, 290 + (i - 1) * 26, 0.80, lines[i], 0.70, 0.82, 0.94, 0.9)
    end
    local a = 0.62 + 0.38 * math.sin(state.time * 4.0)
    ui.text(52, H - 96, 1.22, "CLICK OR PRESS ANY KEY TO DEPLOY", 1.0, 0.84, 0.42, a)
end

local function draw_ui(raw, inp)
    if state.mode == "title" then
        if not state.is_web then
            draw_title_canvas()
        end
        return
    end
    draw_world_bars()
    draw_crosshair()
    draw_hud()
    if state.mode == "playing" and state.paused then
        draw_pause()
    elseif state.mode == "victory" then
        draw_end_card(true)
    elseif state.mode == "dead" then
        draw_end_card(false)
    end
end

-- ---------------------------------------------------------------------------
-- engine hooks
-- ---------------------------------------------------------------------------

function M.on_init()
    test.init("fps")
    state.is_web = moonlite.dev_flag("web") == "1"
    state.autoplay = input.autoplay() or moonlite.dev_flag("autoplay") == "1"
    state.mode = "title"
    state.paused = false
    state.time = 0.0
    state.play_time = 0.0
    state.end_t = 0.0
    state.wave = 0
    state.wave_state = "idle"
    state.wave_timer = 0.0
    state.pending = {}
    state.banner = nil
    state.chroma = 0.0
    state.shake = 0.0
    state.shock_r = 0.4
    state.shock_s = 0.0
    state.shock_dirty = false
    state.shock_live = false
    state.hitmarker_t = 0.0
    state.hitmarker_kill = false
    state.hurt_dir_t = 0.0
    state.hurt_dir_ang = 0.0
    state.muzzle_t = 0.0
    state.ambient_t = 0.0
    state.accent_t = 0.0
    state.portal_sfx_t = 0.0
    state.hit_sfx_t = 0.0
    state.debug_t = 0.0
    state.rng = 20261216
    state.accent = col_copy(C_CYAN)
    state.accent_target = col_copy(C_CYAN)
    state.start_requested = false
    state.restart_requested = false
    state.last_result = nil
    state._last_state_tag = nil
    state.pillars = {}

    gfx.setup({
        clear = { 0.008, 0.012, 0.032 },
        dir = { 0.16, -1.0, 0.30 },
        dir_color = { 0.42, 0.56, 0.95 },
        dir_intensity = 0.55,
        exposure = 1.04,
        bloom = 0.46,
        ssr = 0.38,
        ibl = 0.42,
    })

    reset_player()
    build_world()
    init_pools()
    if state.autoplay then
        -- Deferred to the first update so pool parking happens inside a gfx batch.
        state.start_requested = true
    end
    return true
end

function M.on_update(dt)
    local inp = input.poll()
    local raw = clamp(dt or STEP, 0.0, 0.05)
    if raw <= 0.0 then raw = STEP end

    gfx.update()
    gfx.begin()

    if state.start_requested then
        state.start_requested = false
        if state.mode == "title" then
            start_run()
        end
    end
    if state.restart_requested then
        state.restart_requested = false
        if (state.mode == "victory" or state.mode == "dead") and state.end_t > 0.45 then
            start_run()
        end
    end

    if state.mode == "playing" and not state.autoplay and input.pressed(inp, input.UI) then
        state.paused = not state.paused
        if state.is_web then
            moonlite.set_mouse_capture(not state.paused)
        end
        emit_state(true)
    end

    state.time += raw
    if state.mode == "playing" and not state.paused then
        state.portal_sfx_t = math.max(0.0, state.portal_sfx_t - raw)
        state.hit_sfx_t = math.max(0.0, state.hit_sfx_t - raw)
    end

    if state.mode == "title" then
        if not state.is_web and not state.autoplay then
            if input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP) or input.pressed(inp, input.UI) then
                state.start_requested = true
            end
        end
    elseif state.mode == "playing" then
        if not state.paused then
            local ctl
            if state.autoplay then
                ctl = autopilot_controls(raw)
            else
                ctl = manual_controls(inp)
            end
            update_sim(raw, ctl)
        end
    elseif state.mode == "victory" or state.mode == "dead" then
        state.end_t += raw
        if not state.autoplay then
            local confirm = input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP)
            if confirm and state.end_t > 0.45 then
                state.restart_requested = true
            end
        end
    end

    update_post_fx(raw)
    update_scene_anim(raw)
    update_camera(raw)
    render_models(raw)
    fx.update(raw)
    update_lights(raw)
    update_ambient_fx(raw)
    gfx.commit()

    ui.begin(inp)
    draw_ui(raw, inp)

    if state.autoplay then
        test.watchdog(WATCHDOG_SECONDS)
        if moonlite.dev_flag("debugkit") == "1" then
            state.debug_t += raw
            if state.debug_t >= 0.75 then
                state.debug_t = 0.0
                local p = state.player
                local b = state.boss
                test.log(string.format(
                    "auto %.1fs wave=%d/%s mode=%s pos=(%.1f,%.1f) hp=%.0f foe=%d boss=%.0f/ph%d score=%d kills=%d shots=%d hits=%d",
                    state.play_time, state.wave, state.wave_state, state.mode, p.x, p.z, p.hp,
                    alive_enemy_count(), b.active and b.hp or -1.0, b.phase, p.score, p.kills, p.shots, p.hits))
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
        if state.is_web then
            moonlite.set_mouse_capture(not state.paused and not state.autoplay)
        end
        emit_state(true)
    end
    return state.paused
end

function M.web_toggle_mute()
    state.muted = not state.muted
    moonlite.set_bus_volume(0, state.muted and 0.0 or 1.0)
    return state.muted
end

return M
