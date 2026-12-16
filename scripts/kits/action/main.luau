-- ACTION (ACT) starter-kit: "BLADE ECHO"
--
-- A fast neon-shrine arena brawler: read enemy telegraphs, weave a 3-hit iaido combo,
-- cyclone crowds with the heavy spin, dash through attacks for i-frames and PERFECT DODGE
-- slow-motion, collect emerald life motes, fill the Echo gauge and unleash ECHO STORM.
-- Four waves culminate in the two-phase Eclipse Shogun boss.
--
-- Controls: WASD move, Mouse aim, LMB slash (hold auto-chain), RMB cyclone,
-- SPACE dash (i-frames), B Echo Storm (full gauge), E not used.
-- Web APIs used by the HTML shell: M.web_start / web_toggle_pause / web_toggle_mute.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")
local i18n = require("common/i18n")
local locales = require("kits/action/locales")
local fx = require("kits/action/fx")

local tr = i18n.t
local tf = i18n.format

local M = {}

local ARENA_HALF = 9.9
local FLOOR_Y = 0.14
local PLAYER_RADIUS = 0.44
local PLAYER_SPEED = 8.2
local DASH_SPEED = 27.0
local DASH_TIME = 0.15
local DASH_CD = 0.62
local HEAVY_CD = 1.05
local FORCE_MAX = 100.0
local WATCHDOG_SECONDS = 55.0

local PLAYER_COL = { 0.30, 0.80, 1.0 }
local GOLD_COL = { 1.0, 0.80, 0.35 }
local CRIMSON_COL = { 1.0, 0.30, 0.34 }
local EMERALD_COL = { 0.35, 1.0, 0.65 }

local LIGHT_CHAIN = {
    { duration = 0.20, hit = 0.060, damage = 15, range = 2.65, arc_dot = 0.02, push = 2.4,
      fx_radius = 2.95, fx_width = 2.15, fx_life = 0.22, fx_thick = 0.34, fx_segments = 10,
      fx_color = { 0.22, 0.72, 1.0 }, lunge = 2.6, shake = 0.06, freeze = 0.020, chroma = 0.12 },
    { duration = 0.20, hit = 0.060, damage = 17, range = 2.85, arc_dot = 0.0, push = 2.8,
      fx_radius = 3.05, fx_width = 2.35, fx_life = 0.22, fx_thick = 0.34, fx_segments = 10,
      fx_color = { 0.30, 0.82, 1.0 }, lunge = 2.8, shake = 0.07, freeze = 0.022, chroma = 0.14 },
    { duration = 0.32, hit = 0.105, damage = 31, range = 3.15, arc_dot = -0.30, push = 7.2,
      fx_radius = 3.35, fx_width = 3.65, fx_life = 0.30, fx_thick = 0.44, fx_segments = 14,
      fx_color = { 0.58, 0.90, 1.0 }, lunge = 2.2, shake = 0.15, freeze = 0.050, chroma = 0.30 },
}

local HEAVY_DEF = {
    duration = 0.46, hit = 0.115, damage = 30, radius = 3.65, push = 8.0,
    fx_life = 0.42, fx_thick = 0.36, fx_color = { 0.28, 0.76, 1.0 },
    shake = 0.22, freeze = 0.060, chroma = 0.36,
}

local ULT_DEF = {
    duration = 0.82, radius = 6.4, pulse_damage = 26, pulses = { 0.14, 0.30, 0.46 }, push = 4.0,
}

local ENEMY_DEFS = {
    ronin = {
        name = "ASHEN RONIN", hp = 38, speed = 3.9, radius = 0.52, size = 1.0,
        color = { 0.96, 0.30, 0.30 }, core = { 1.0, 0.78, 0.45 }, damage = 10,
        windup = 0.56, recover = 0.34, cd = 1.05, attack_radius = 2.30,
        trigger = 2.55, preferred = 1.45, score = 120, drop_chance = 0.85,
    },
    skitter = {
        name = "CINDER SKITTER", hp = 25, speed = 5.5, radius = 0.40, size = 0.76,
        color = { 1.0, 0.62, 0.22 }, core = { 1.0, 0.96, 0.62 }, damage = 7,
        windup = 0.38, recover = 0.26, cd = 0.82, attack_radius = 1.85,
        trigger = 2.1, preferred = 1.05, score = 95, drop_chance = 0.65,
    },
    brute = {
        name = "IRON BRUTE", hp = 96, speed = 2.35, radius = 0.82, size = 1.34,
        color = { 0.66, 0.34, 1.0 }, core = { 1.0, 0.72, 0.95 }, damage = 18,
        windup = 0.95, recover = 0.52, cd = 1.55, attack_radius = 3.15,
        trigger = 3.35, preferred = 2.4, score = 260, drop_chance = 1.0,
    },
    orbiter = {
        name = "PRISM ORBITER", hp = 30, speed = 3.2, radius = 0.44, size = 0.86,
        color = { 0.22, 0.88, 0.80 }, core = { 0.85, 1.0, 0.95 }, damage = 9,
        windup = 0.52, recover = 0.26, cd = 1.65, attack_radius = 0.0,
        trigger = 9.0, preferred = 6.2, score = 150, drop_chance = 0.8,
    },
    boss = {
        name = "ECLIPSE SHOGUN", hp = 560, speed = 2.7, radius = 1.18, size = 2.0,
        color = { 0.82, 0.24, 0.62 }, core = { 1.0, 0.82, 0.55 }, damage = 22,
        windup = 0.9, recover = 0.42, cd = 1.25, attack_radius = 4.0,
        trigger = 10.0, preferred = 3.6, score = 1500, drop_chance = 0.0, boss = true,
    },
}

local WAVES = {
    { name = "wave.1.name", sub = "wave.1.sub",
      color = { 1.0, 0.38, 0.32 },
      spawns = { { kind = "ronin", count = 4 } } },
    { name = "wave.2.name", sub = "wave.2.sub",
      color = { 1.0, 0.66, 0.30 },
      spawns = { { kind = "ronin", count = 2 }, { kind = "skitter", count = 3 }, { kind = "orbiter", count = 1 } } },
    { name = "wave.3.name", sub = "wave.3.sub",
      color = { 0.72, 0.44, 1.0 },
      spawns = { { kind = "brute", count = 2 }, { kind = "orbiter", count = 2 }, { kind = "skitter", count = 2 } } },
    { name = "wave.4.name", sub = "wave.4.sub",
      color = { 1.0, 0.28, 0.55 }, boss = true,
      spawns = { { kind = "boss", count = 1 } } },
}

local POOL_COUNTS = { ronin = 10, skitter = 10, brute = 5, orbiter = 5, boss = 1 }
local PROJ_MAX = 32
local PICKUP_MAX = 26

local state = {}

local function rnd()
    state.rng = (state.rng * 1664525 + 1013904223) % 4294967296
    return state.rng / 4294967296
end

local function rnd_range(a, b)
    return a + (b - a) * rnd()
end

local function hash01(n)
    local v = math.sin(n * 12.9898 + 4.1414) * 43758.5453
    return v - math.floor(v)
end

local function clamp_arena(o, r)
    local lim = ARENA_HALF - r
    if o.x < -lim then o.x = -lim elseif o.x > lim then o.x = lim end
    if o.z < -lim then o.z = -lim elseif o.z > lim then o.z = lim end
end

local function z_quat(angle)
    local h = angle * 0.5
    return 0.0, 0.0, math.sin(h), math.cos(h)
end

local function set_mat(box, r, g, b, rough, metal, em, alpha)
    moonlite.set_material(box.e, r, g, b, rough or 0.35, metal or 0.05,
                          r * em, g * em, b * em, alpha or 1.0)
end

-- ============================ world / arena ============================

local function build_world()
    -- Deep void floor and a glossy arena slab.
    gfx.box(0.0, -0.5, 0.0, 34.0, 0.9, 34.0, 0.008, 0.011, 0.026,
            { roughness = 0.55, metallic = 0.45, emissive = 0.04 })
    gfx.box(0.0, -0.02, 0.0, 21.0, 0.32, 21.0, 0.022, 0.030, 0.062,
            { roughness = 0.28, metallic = 0.62, emissive = 0.09 })

    -- Inlaid grid lines.
    local line_col = { 0.07, 0.26, 0.42 }
    for i = -2, 2 do
        local t = i * 4.0
        if i ~= 0 then
            gfx.box(t, FLOOR_Y + 0.008, 0.0, 0.036, 0.022, 20.2, line_col[1], line_col[2], line_col[3],
                    { emissive = 0.50, roughness = 0.3 })
            gfx.box(0.0, FLOOR_Y + 0.008, t, 20.2, 0.022, 0.036, line_col[1], line_col[2], line_col[3],
                    { emissive = 0.50, roughness = 0.3 })
        end
    end

    -- Perimeter rails with alternating neon strips.
    local rail_colors = {
        { 0.20, 0.68, 0.95 }, { 0.92, 0.22, 0.42 }, { 0.95, 0.60, 0.20 }, { 0.48, 0.32, 0.92 },
    }
    local sides = {
        { 0.0, -(ARENA_HALF + 0.55), 21.4, 0.5, 0.44, 1 },
        { 0.0, (ARENA_HALF + 0.55), 21.4, 0.5, 0.44, 3 },
        { -(ARENA_HALF + 0.55), 0.0, 0.44, 0.5, 21.4, 4 },
        { (ARENA_HALF + 0.55), 0.0, 0.44, 0.5, 21.4, 2 },
    }
    for _, s in ipairs(sides) do
        gfx.box(s[1], 0.42, s[2], s[3], s[4], s[5], 0.038, 0.048, 0.092,
                { roughness = 0.42, metallic = 0.45, emissive = 0.10 })
        local c = rail_colors[s[6]]
        local sx = s[3] > s[5] and (s[3] - 1.2) or 0.10
        local sz = s[3] > s[5] and 0.10 or (s[5] - 1.2)
        gfx.box(s[1], 0.70, s[2], sx, 0.055, sz, c[1], c[2], c[3],
                { emissive = 0.85, roughness = 0.25 })
    end

    -- Four corner pylons with crystals + point lights.
    local corners = {
        { -9.65, -9.65, { 0.30, 0.82, 1.0 }, 0.16 },
        { 9.65, -9.65, { 1.0, 0.34, 0.52 }, 1.07 },
        { 9.65, 9.65, { 1.0, 0.72, 0.30 }, 2.03 },
        { -9.65, 9.65, { 0.62, 0.46, 1.0 }, 2.92 },
    }
    state.corner_lanterns = {}
    for i, c in ipairs(corners) do
        gfx.box(c[1], 2.0, c[2], 1.15, 3.7, 1.15, 0.035, 0.045, 0.085,
                { roughness = 0.38, metallic = 0.5, emissive = 0.12 })
        gfx.box(c[1], 3.95, c[2], 1.35, 0.22, 1.35, 0.06, 0.075, 0.13,
                { roughness = 0.4, metallic = 0.4, emissive = 0.16 })
        gfx.box(c[1], 2.35, c[2] - 0.6, 0.18, 2.0, 0.10, c[3][1], c[3][2], c[3][3],
                { emissive = 1.05, roughness = 0.2, light = { c[3][1], c[3][2], c[3][3], 1.0, 10.0 } })
        local lantern = gfx.box(c[1], 4.85, c[2], 0.46, 0.46, 0.46, c[3][1] * 0.9, c[3][2] * 0.9, c[3][3] * 0.9,
                                { emissive = 1.35, roughness = 0.25 })
        state.corner_lanterns[i] = { box = lantern, x = c[1], y = 4.85, z = c[2], phase = c[4] }
    end

    -- Rear torii gate (z = -11.0) plus side braziers.
    gfx.box(-2.35, 2.0, -11.0, 0.62, 3.9, 0.62, 0.14, 0.05, 0.075,
            { roughness = 0.4, metallic = 0.35, emissive = 0.35 })
    gfx.box(2.35, 2.0, -11.0, 0.62, 3.9, 0.62, 0.14, 0.05, 0.075,
            { roughness = 0.4, metallic = 0.35, emissive = 0.35 })
    gfx.box(0.0, 4.22, -11.0, 7.2, 0.34, 0.66, 0.15, 0.055, 0.08,
            { roughness = 0.35, metallic = 0.4, emissive = 0.45 })
    gfx.box(0.0, 3.65, -11.0, 5.7, 0.20, 0.52, 0.10, 0.04, 0.06,
            { roughness = 0.4, metallic = 0.4, emissive = 0.35 })
    gfx.box(0.0, 4.45, -10.62, 5.2, 0.07, 0.07, 0.95, 0.66, 0.26, { emissive = 1.0, roughness = 0.2 })
    for _, lx in ipairs({ -1.9, 0.0, 1.9 }) do
        gfx.box(lx, 3.18, -11.0, 0.24, 0.42, 0.24, 0.95, 0.54, 0.20,
                { emissive = 1.25, roughness = 0.25 })
    end

    state.braziers = {}
    for i, bx in ipairs({ -10.85, 10.85 }) do
        gfx.box(bx, 0.95, 0.0, 0.72, 1.7, 0.72, 0.07, 0.08, 0.14,
                { roughness = 0.45, metallic = 0.4, emissive = 0.22 })
        gfx.box(bx, 1.86, 0.0, 0.95, 0.16, 0.95, 0.10, 0.11, 0.18,
                { roughness = 0.4, metallic = 0.35, emissive = 0.3 })
        local flame = gfx.box(bx, 2.28, 0.0, 0.52, 0.74, 0.52, 0.95, 0.46, 0.18,
                              { emissive = 1.6, roughness = 0.2, light = { 1.0, 0.5, 0.22, 1.25, 8.0 } })
        state.braziers[i] = { box = flame, x = bx, z = 0.0, phase = i * 1.7 }
    end

    -- Distant obelisks and floating shards.
    for i = 0, 9 do
        local a = i / 10.0 * math.pi * 2.0 + 0.31
        local r = 14.5 + (i % 3) * 2.2
        local x, z = math.cos(a) * r, math.sin(a) * r - 2.0
        local h = 4.5 + (i % 4) * 2.2
        gfx.box(x, h * 0.5 - 0.4, z, 1.25, h, 1.25, 0.016, 0.022, 0.052,
                { roughness = 0.55, emissive = 0.10 })
        local c = rail_colors[(i % 4) + 1]
        gfx.box(x, h + 0.15, z, 0.26, 0.5, 0.26, c[1] * 0.9, c[2] * 0.9, c[3] * 0.9, { emissive = 1.0 })
    end

    -- Eclipse moon billboard far behind the shrine.
    local mx, my, mz = 0.0, 10.8, -24.0
    gfx.box(mx, my, mz, 8.2, 8.2, 0.4, 0.008, 0.010, 0.03, { emissive = 0.02, roughness = 0.8 })
    local ring_n = 22
    for i = 1, ring_n do
        local a = (i - 1) / ring_n * math.pi * 2.0
        local seg_len = 2.0 * math.pi * 5.1 / ring_n * 1.18
        local qx, qy, qz, qw = z_quat(a + math.pi * 0.5)
        local warm = (i % 3 == 0)
        local c1 = warm and { 0.95, 0.60, 0.24 } or { 0.56, 0.26, 0.92 }
        gfx.box(mx + math.cos(a) * 5.1, my + math.sin(a) * 5.1, mz + 0.35,
                seg_len, 0.14, 0.24, c1[1], c1[2], c1[3],
                { qx = qx, qy = qy, qz = qz, qw = qw, emissive = 1.05, roughness = 0.25 })
    end
    gfx.box(mx - 1.5, my + 1.2, mz + 0.6, 5.6, 5.6, 0.3, 0.018, 0.015, 0.045, { emissive = 0.04 })

    -- Static floating debris outside the arena.
    for i = 1, 10 do
        local a = hash01(i * 3.1) * math.pi * 2.0
        local r = 12.0 + hash01(i * 7.7) * 5.5
        local y = 1.6 + hash01(i * 5.3) * 5.5
        local s = 0.5 + hash01(i * 1.9) * 0.8
        local c = rail_colors[(i % 4) + 1]
        gfx.box(math.cos(a) * r, y, math.sin(a) * r - 1.0, s, s, s, c[1] * 0.15, c[2] * 0.15, c[3] * 0.15,
                { yaw = a * 2.0, roughness = 0.4, metallic = 0.4, emissive = 0.35 })
    end

    -- Dynamic decor: rotating rune rings.
    state.sigils = {}
    local function add_ring(radius, count, len, height, thick, y, color, speed, em)
        for i = 1, count do
            local base_a = (i - 1) / count * math.pi * 2.0
            local box = gfx.box(math.sin(base_a) * radius, y, math.cos(base_a) * radius,
                                len, height, thick, color[1], color[2], color[3],
                                { emissive = em, roughness = 0.25 })
            state.sigils[#state.sigils + 1] = {
                box = box, radius = radius, angle = base_a, speed = speed, y = y,
            }
        end
    end
    add_ring(3.15, 20, 0.42, 0.05, 0.11, FLOOR_Y + 0.05, { 0.18, 0.62, 0.92 }, 0.24, 0.8)
    add_ring(1.72, 12, 0.34, 0.05, 0.10, FLOOR_Y + 0.08, { 0.92, 0.58, 0.20 }, -0.42, 0.75)
    add_ring(4.85, 28, 0.32, 0.04, 0.09, FLOOR_Y + 0.035, { 0.42, 0.28, 0.88 }, -0.13, 0.6)

    -- Dynamic floating lanterns around the arena.
    state.lanterns = {}
    local lantern_cols = {
        { 0.35, 0.85, 1.0 }, { 1.0, 0.72, 0.32 }, { 1.0, 0.36, 0.55 }, { 0.62, 0.46, 1.0 },
    }
    for i = 1, 8 do
        local c = lantern_cols[(i - 1) % 4 + 1]
        local box = gfx.box(0.0, 3.0, 0.0, 0.26, 0.44, 0.26, c[1], c[2], c[3],
                            { emissive = 1.8, roughness = 0.25 })
        state.lanterns[i] = {
            box = box, radius = 11.6 + (i % 2) * 1.4, angle = i * 0.785,
            speed = 0.07 + (i % 3) * 0.02, height = 3.0 + (i % 4) * 0.85, phase = i * 1.3,
        }
    end

    -- Player visuals.
    local pv = {}
    pv.body = gfx.box(0.0, 0.84, 4.2, 0.72, 1.30, 0.72, 0.08, 0.16, 0.30,
                      { emissive = 0.42, roughness = 0.3, metallic = 0.5 })
    pv.core = gfx.box(0.0, 1.05, 4.2, 0.26, 0.26, 0.26, 0.42, 0.92, 1.0,
                      { emissive = 2.0, roughness = 0.2 })
    pv.head = gfx.box(0.0, 1.58, 4.2, 0.40, 0.34, 0.40, 0.72, 0.90, 1.0,
                      { emissive = 0.9, roughness = 0.28 })
    pv.hat = gfx.box(0.0, 1.84, 4.2, 1.06, 0.10, 0.94, 0.05, 0.085, 0.18,
                     { emissive = 0.28, roughness = 0.35, metallic = 0.45 })
    pv.blade = gfx.box(0.0, 1.0, 5.0, 0.11, 0.09, 2.2, 0.65, 0.95, 1.0,
                       { emissive = 2.3, roughness = 0.15, metallic = 0.35 })
    pv.fox_a = gfx.box(0.0, 1.4, 4.2, 0.17, 0.17, 0.17, 1.0, 0.82, 0.38,
                       { emissive = 2.0, roughness = 0.25 })
    pv.fox_b = gfx.box(0.0, 1.4, 4.2, 0.14, 0.14, 0.14, 0.42, 0.88, 1.0,
                       { emissive = 2.0, roughness = 0.25 })
    state.player_vis = pv

    -- Aim reticle (3D).
    state.reticle = {}
    for i = 1, 4 do
        state.reticle[i] = gfx.box(0.0, -80.0, 0.0, 0.30, 0.06, 0.075, 0.78, 0.95, 1.0,
                                   { emissive = 2.0, roughness = 0.2 })
    end
    state.reticle_dot = gfx.box(0.0, -80.0, 0.0, 0.11, 0.07, 0.11, 1.0, 0.95, 0.62,
                                { emissive = 2.4, roughness = 0.2 })
end

local function init_pools()
    state.pools = {}
    for kind, def in pairs(ENEMY_DEFS) do
        local count = POOL_COUNTS[kind] or 1
        local pool = { def = def, bodies = {}, cores = {}, extras = {}, free = {} }
        local s = def.size
        local extra_style = {
            ronin = { 0.11 * s, 0.08 * s, 1.5 * s },
            skitter = { 0.46 * s, 0.15 * s, 0.18 * s },
            brute = { 0.30 * s, 0.30 * s, 1.55 * s },
            orbiter = { 0.46 * s, 0.11 * s, 0.13 * s },
            boss = { 0.85 * s, 0.22 * s, 0.20 * s },
        }
        local es = extra_style[kind] or { 0.3, 0.2, 0.6 }
        for i = 1, count do
            local body = gfx.box(0.0, -80.0, 0.0, 0.95 * s, 1.15 * s, 0.95 * s,
                                 def.color[1] * 0.55, def.color[2] * 0.55, def.color[3] * 0.55,
                                 { emissive = 0.5, roughness = 0.38, metallic = 0.25 })
            local core = gfx.box(0.0, -80.0, 0.0, 0.42 * s, 0.42 * s, 0.42 * s,
                                 def.core[1], def.core[2], def.core[3],
                                 { emissive = 2.0, roughness = 0.2 })
            local extra = gfx.box(0.0, -80.0, 0.0, es[1], es[2], es[3],
                                  def.color[1] * 0.7, def.color[2] * 0.7, def.color[3] * 0.7,
                                  { emissive = 0.7, roughness = 0.3, metallic = 0.35 })
            pool.bodies[i] = body
            pool.cores[i] = core
            pool.extras[i] = extra
            pool.free[i] = i
        end
        state.pools[kind] = pool
    end
    -- Boss rotating halo blades.
    state.boss_blades = {
        gfx.box(0.0, -80.0, 0.0, 2.6, 0.14, 0.20, 1.0, 0.40, 0.72, { emissive = 1.8, roughness = 0.2 }),
        gfx.box(0.0, -80.0, 0.0, 2.6, 0.14, 0.20, 1.0, 0.65, 0.85, { emissive = 1.8, roughness = 0.2 }),
    }
    state.projectiles = {}
    state.projectile_free = {}
    for i = 1, PROJ_MAX do
        local box = gfx.box(0.0, -80.0, 0.0, 0.34, 0.34, 0.34, 1.0, 0.52, 0.22,
                            { emissive = 2.4, roughness = 0.2 })
        state.projectiles[i] = { alive = false, x = 0.0, z = 0.0, vx = 0.0, vz = 0.0,
                                 life = 0.0, damage = 0.0, radius = 0.30, box = box, phase = i * 0.7 }
        state.projectile_free[i] = i
    end
    state.pickups = {}
    state.pickup_free = {}
    for i = 1, PICKUP_MAX do
        local box = gfx.box(0.0, -80.0, 0.0, 0.28, 0.28, 0.28, 0.35, 1.0, 0.65,
                            { emissive = 2.2, roughness = 0.2 })
        state.pickups[i] = { alive = false, x = 0.0, z = 0.0, vx = 0.0, vz = 0.0,
                             t = 0.0, box = box }
        state.pickup_free[i] = i
    end
    fx.init()
    fx.reset()
end

-- ============================ forward declarations ============================

local damage_enemy, kill_enemy, spawn_wave, start_run, player_take_damage
local spawn_projectile, trigger_perfect_dodge, start_dash, start_light, start_heavy, start_ult
local spawn_enemy, spawn_pickup, add_chroma, trigger_shockwave, add_shake, update_flow

-- ============================ camera / post fx ============================

local function trigger_post_fx(chroma, shock_strength, shock_radius)
    if chroma and chroma > (state.chroma or 0.0) then
        state.chroma = chroma
    end
    if shock_strength and shock_strength > (state.shock_strength or 0.0) then
        state.shock_strength = shock_strength
        state.shock_radius = shock_radius or 0.5
    end
end

add_chroma = function(amount)
    trigger_post_fx(amount, nil, nil)
end

trigger_shockwave = function(radius, strength)
    trigger_post_fx(nil, strength, radius)
end

add_shake = function(amount)
    state.shake = math.max(state.shake or 0.0, amount)
end

local function update_post_fx(dt)
    if state.chroma and state.chroma > 0.001 then
        state.chroma = math.max(0.0, state.chroma - dt * 2.8)
        moonlite.set_chromatic(state.chroma)
    elseif state.chroma then
        state.chroma = nil
        moonlite.set_chromatic(0.0)
    end
    if state.shock_strength and state.shock_strength > 0.001 then
        state.shock_strength = math.max(0.0, state.shock_strength - dt * 3.4)
        local r = (state.shock_radius or 0.5) * (0.65 + (1.0 - state.shock_strength) * 0.4)
        moonlite.set_shockwave_fx(0.5, 0.5, r, state.shock_strength)
    elseif state.shock_strength then
        state.shock_strength = nil
        moonlite.set_shockwave_fx(0.5, 0.5, 0.0, 0.0)
    end
end

local function screen_to_ground(mx, my, cam, w, h)
    local fx0, fy0, fz0 = cam.tx - cam.x, cam.ty - cam.y, cam.tz - cam.z
    local fl = math.sqrt(fx0 * fx0 + fy0 * fy0 + fz0 * fz0)
    if fl < 1e-5 then return nil end
    fx0, fy0, fz0 = fx0 / fl, fy0 / fl, fz0 / fl
    local rx, rz = -fz0, fx0
    local rl = math.sqrt(rx * rx + rz * rz)
    if rl < 1e-5 then return nil end
    rx, rz = rx / rl, rz / rl
    local ux, uy, uz = -rz * fy0, rz * fx0 - rx * fz0, rx * fy0
    local aspect = w / math.max(1.0, h)
    local th = math.tan((cam.fov or 1.04719755) * 0.5)
    local nx, ny = mx * 2.0 - 1.0, 1.0 - my * 2.0
    local dx = fx0 + rx * nx * th * aspect + ux * ny * th
    local dy = fy0 + uy * ny * th
    local dz = fz0 + rz * nx * th * aspect + uz * ny * th
    if math.abs(dy) < 1e-5 then return nil end
    local t = (0.92 - cam.y) / dy
    if t <= 0.0 then return nil end
    return cam.x + dx * t, cam.z + dz * t
end

local function update_camera(dt, force_title)
    local cam = state.cam
    local vtime = state.visual_time
    if state.mode == "title" or force_title then
        local a = vtime * 0.11
        local px = math.sin(a) * 2.2 - 1.8
        local pz = math.cos(a) * 1.9 + 11.8
        cam.x, cam.y, cam.z = px, 9.6 + math.sin(vtime * 0.27) * 0.35, pz
        cam.tx, cam.ty, cam.tz = -1.8, 1.25, -0.9
        cam.fov = 1.04719755
    else
        local p = state.player
        local aim_x = state.aim_x or p.x
        local aim_z = state.aim_z or p.z
        local bias_x = mathx.clamp((aim_x - p.x) * 0.10, -1.1, 1.1)
        local bias_z = mathx.clamp((aim_z - p.z) * 0.10, -1.1, 1.1)
        cam.fx = mathx.damp(cam.fx or 0.0, p.x + bias_x, 4.8, dt)
        cam.fz = mathx.damp(cam.fz or 0.0, p.z + bias_z, 4.8, dt)
        local zoom = state.zoom or 0.0
        state.zoom = mathx.damp(zoom, 0.0, 6.0, dt)
        local height = 11.2 + zoom
        local back = 6.9 + zoom * 0.45
        local sh = state.shake or 0.0
        state.shake = math.max(0.0, sh - dt * (1.8 + sh * 3.0))
        local shx = math.sin(vtime * 73.0) * sh * 0.55 + math.sin(vtime * 41.0) * sh * 0.25
        local shz = math.cos(vtime * 67.0) * sh * 0.55
        cam.x = cam.fx + shx
        cam.y = height
        cam.z = cam.fz + back + shz
        cam.tx = cam.fx + shx * 0.35
        cam.ty = 0.45
        cam.tz = cam.fz - 0.95 + shz * 0.35
        cam.fov = 1.04719755
    end
    moonlite.set_camera(cam.x, cam.y, cam.z, cam.tx, cam.ty, cam.tz)
end

-- ============================ run / wave lifecycle ============================

local function park_pool_boxes()
    for kind, pool in pairs(state.pools) do
        for i = 1, #pool.bodies do
            gfx.park(pool.bodies[i])
            gfx.park(pool.cores[i])
            gfx.park(pool.extras[i])
        end
        pool.free = {}
        for i = 1, #pool.bodies do
            pool.free[i] = i
        end
    end
    for _, b in ipairs(state.boss_blades) do gfx.park(b) end
    for i, pr in ipairs(state.projectiles) do
        pr.alive = false
        gfx.park(pr.box)
        state.projectile_free[i] = i
    end
    for i, pk in ipairs(state.pickups) do
        pk.alive = false
        gfx.park(pk.box)
        state.pickup_free[i] = i
    end
end

local function reset_player()
    local p = state.player
    p.x, p.z = 0.0, 4.2
    p.vx, p.vz = 0.0, 0.0
    p.yaw = math.pi
    p.hp, p.max_hp = 120.0, 120.0
    p.force = 0.0
    p.invuln = 0.0
    p.dash_cd = 0.0
    p.dash_time = 0.0
    p.dash_dx, p.dash_dz = 0.0, -1.0
    p.perfect_dodge_this_dash = false
    p.ghost_timer = 0.0
    p.attack = nil
    p.buffer_light = false
    p.last_step = 0
    p.combo_timer = 0.0
    p.ult_time = 0.0
    p.ult_pulses = {}
    p.heavy_cd = 0.0
    p.flash = 0.0
    p.damage_taken = 0.0
    p.ready_announced = false
end

local function clear_world_entities()
    state.enemies = {}
    state.enemies_alive = 0
    state.boss = nil
    state.wave_clear_timer = 0.0
    state.boss_defeat_timer = 0.0
    state.pending_spawn = nil
    fx.reset()
    park_pool_boxes()
end

start_run = function()
    state.rng = 20261216
    state.mode = "playing"
    state.paused = false
    state.game_time = 0.0
    state.score = 0
    state.kills = 0
    state.combo = 0
    state.combo_timer = 0.0
    state.max_combo = 0
    state.wave = 0
    state.freeze = 0.0
    state.slowmo = 0.0
    state.shake = 0.0
    state.zoom = 0.0
    state.chroma = nil
    state.shock_strength = nil
    state.banner = nil
    state.rank = nil
    state.victory_timer = 0.0
    state.end_timer = 0.0
    state.hit_flash = 0.0
    state.aim_x, state.aim_z = 0.0, 0.0
    state.cam.fx = 0.0
    state.cam.fz = 4.2
    reset_player()
    clear_world_entities()
    moonlite.set_chromatic(0.0)
    moonlite.set_shockwave_fx(0.5, 0.5, 0.0, 0.0)
    spawn_wave(1)
end

spawn_enemy = function(kind, x, z, hp_mult)
    local def = ENEMY_DEFS[kind]
    local pool = state.pools[kind]
    if not pool or #pool.free == 0 then
        return nil
    end
    local slot = table.remove(pool.free)
    local body = pool.bodies[slot]
    local core = pool.cores[slot]
    local extra = pool.extras[slot]
    local hp = def.hp * (hp_mult or 1.0)
    local s = def.size
    local e = {
        kind = kind, def = def, pool = pool, slot = slot, body = body, core = core, extra = extra,
        x = x, z = z, y = FLOOR_Y + 0.58 * s, base_y = FLOOR_Y + 0.58 * s,
        yaw = mathx.yaw_to(x, z, state.player.x, state.player.z),
        hp = hp, max_hp = hp, radius = def.radius, size = s,
        state = "spawn", spawn_max = (kind == "boss") and 0.95 or 0.46,
        spawn_t = (kind == "boss") and 0.95 or 0.46,
        timer = 0.0, windup_max = 0.0, attack_kind = nil, attack_angle = 0.0,
        attack_radius = def.attack_radius or 2.0,
        attack_cd = 0.55 + rnd() * 0.55, recover_time = def.recover or 0.3,
        flash = 0.0, kx = 0.0, kz = 0.0, bob = rnd() * 6.28,
        orbit_dir = rnd() < 0.5 and -1 or 1, shoot_cd = 1.1 + rnd() * 0.6,
        alive = true, boss = def.boss or false, phase = 1,
        phase2_done = false, dashing = 0.0, dash_dx = 0.0, dash_dz = 0.0,
        dash_hit = false, next_attack = 1, summon_done = false,
    }
    state.enemies[#state.enemies + 1] = e
    state.enemies_alive += 1
    if e.boss then
        state.boss = e
        state.boss_blades_active = true
    end
    return e
end

spawn_wave = function(index)
    local wave = WAVES[index]
    if not wave then return end
    state.wave = index
    state.wave_clear_timer = 0.0
    state.pending_spawn = nil
    local list = {}
    for _, group in ipairs(wave.spawns) do
        for _ = 1, group.count do
            list[#list + 1] = group.kind
        end
    end
    local n = #list
    local base_angle = index * 0.62
    for i, kind in ipairs(list) do
        local x, z
        if kind == "boss" then
            x, z = 0.0, -4.6
        else
            local a = base_angle + (i - 1) / n * math.pi * 2.0
            local r = 7.2 + (i % 2) * 0.9
            x, z = math.sin(a) * r, math.cos(a) * r
        end
        local e = spawn_enemy(kind, x, z, 1.0)
        if e then
            e.spawn_t = e.spawn_max + (kind == "boss" and 0.0 or (i - 1) * 0.06)
        end
    end
    local sub = tr(wave.sub)
    if wave.boss then
        sub = tr("wave.4.sub")
        moonlite.set_clear_color(0.035, 0.012, 0.032, 1.0)
        gfx.tone(0.0, 1.2, -2.0, 90.0, 0.9, 0.55)
    else
        moonlite.set_clear_color(0.012, 0.014, 0.032, 1.0)
        gfx.tone(0.0, 1.0, 0.0, 240.0 + index * 55.0, 0.35, 0.35)
    end
    state.banner = {
        title = tr(wave.name), sub = sub, t = 0.0, life = 2.25,
        color = wave.color or { 0.7, 0.9, 1.0 },
    }
end

-- ============================ damage / kills / pickups ============================

spawn_pickup = function(x, z, kind)
    if #state.pickup_free == 0 then return end
    local idx = table.remove(state.pickup_free)
    local pk = state.pickups[idx]
    pk.alive = true
    pk.x, pk.z = x, z
    local a = rnd() * math.pi * 2.0
    pk.vx, pk.vz = math.sin(a) * 2.4, math.cos(a) * 2.4
    pk.t = rnd() * 3.0
    pk.kind = kind or "life"
end

local function damage_apply_popup(e, dmg, crit)
    local col = crit and GOLD_COL or { 0.92, 0.97, 1.0 }
    fx.add_popup(e.x, e.y + e.size * 1.05, e.z, tostring(math.floor(dmg + 0.5)), col, crit and 1.55 or 1.18)
end

damage_enemy = function(e, dmg, dx, dz, push, kind, crit)
    if not e or not e.alive or e.state == "spawn" then return false end
    local p = state.player
    e.hp -= dmg
    e.flash = 0.14
    local dist = math.max(0.01, mathx.len2(dx, dz))
    local kb = push or 0.0
    if e.boss then kb = kb * 0.22 end
    e.kx += dx / dist * kb
    e.kz += dz / dist * kb
    state.combo += 1
    state.combo_timer = 2.5
    state.max_combo = math.max(state.max_combo, state.combo)
    local mult = 1.0 + math.min(2.0, state.combo * 0.045)
    local gain = math.floor(dmg * mult * (crit and 1.25 or 1.0))
    state.score += gain
    local force_gain = (crit and 7.0 or 4.2) + math.min(3.0, state.combo * 0.12)
    local before_force = p.force
    p.force = math.min(FORCE_MAX, p.force + force_gain)
    if p.force >= FORCE_MAX and before_force < FORCE_MAX and not p.ready_announced then
        p.ready_announced = true
        fx.add_popup(p.x, 2.25, p.z, tr("popup.echo_ready"), GOLD_COL, 1.15)
        gfx.tone(p.x, 1.6, p.z, 880.0, 0.28, 0.35)
    end
    damage_apply_popup(e, dmg, crit)
    local c = e.def.color
    local corec = e.def.core
    gfx.emit(e.x, e.y + 0.2, e.z, crit and 18 or 10, 1.0, 0.86, 0.58, 1.4, crit and 6.0 or 4.2, 0.14, 0.34)
    gfx.emit(e.x, e.y + 0.2, e.z, 6, corec[1], corec[2], corec[3], 1.0, 3.0, 0.11, 0.28)
    gfx.light(e.x, 1.5, e.z, 5.5, 1.0, 0.72, 0.42, crit and 3.2 or 2.0)
    gfx.tone(e.x, e.y, e.z, crit and 160.0 or 320.0 + math.min(220.0, state.combo * 12.0), crit and 0.14 or 0.07, crit and 0.34 or 0.22)
    if e.hp <= 0.0 then
        kill_enemy(e, kind)
    end
    return true
end

kill_enemy = function(e, kind)
    if not e.alive then return end
    e.alive = false
    state.enemies_alive = math.max(0, state.enemies_alive - 1)
    state.kills += 1
    local def = e.def
    local mult = 1.0 + math.min(2.0, state.combo * 0.05)
    state.score += math.floor(def.score * mult)
    local p = state.player
    p.xp = (p.xp or 0)
    local c = def.color
    local corec = def.core

    if e.boss then
        state.boss_defeat_timer = 0.0001
        state.freeze = math.max(state.freeze, 0.16)
        state.slowmo = math.max(state.slowmo, 1.2)
        add_shake(0.55)
        add_chroma(0.95)
        trigger_shockwave(1.2, 1.0)
        fx.add_ring(e.x, e.z, 0.6, 9.0, { 1.0, 0.84, 0.55 }, { life = 0.85, thick = 0.55, y = 0.5, em = 2.6 })
        fx.add_ring(e.x, e.z, 0.6, 7.0, { 1.0, 0.34, 0.62 }, { life = 1.0, thick = 0.42, y = 0.42, delay = 0.08, em = 2.4 })
        gfx.emit(e.x, 1.4, e.z, 160, 1.0, 0.72, 0.36, 2.5, 12.0, 0.24, 1.5)
        gfx.emit(e.x, 1.4, e.z, 80, c[1], c[2], c[3], 2.0, 9.0, 0.22, 1.3)
        gfx.light(e.x, 2.0, e.z, 20.0, 1.0, 0.78, 0.45, 8.0)
        gfx.tone(e.x, 1.2, e.z, 90.0, 1.0, 0.55)
        gfx.tone(e.x, 1.8, e.z, 660.0, 0.7, 0.3)
        state.boss = nil
        state.boss_blades_active = false
        fx.add_popup(e.x, e.y + 2.4, e.z, tr("popup.shogun_felled"), GOLD_COL, 1.8)
    else
        state.freeze = math.max(state.freeze, 0.035)
        add_shake(0.12)
        add_chroma(0.22)
        fx.add_ring(e.x, e.z, 0.25, 1.9 + e.radius, c, { life = 0.32, thick = 0.26, y = 0.32, em = 1.9 })
        gfx.emit(e.x, e.y + 0.2, e.z, 34, 1.0, 0.68, 0.36, 2.0, 7.5, 0.2, 0.7)
        gfx.emit(e.x, e.y + 0.2, e.z, 16, c[1], c[2], c[3], 1.6, 6.0, 0.18, 0.6)
        gfx.light(e.x, 1.6, e.z, 9.0, 1.0, 0.62, 0.3, 4.5)
        gfx.tone(e.x, 1.0, e.z, 150.0 + rnd() * 40.0, 0.26, 0.42)
        gfx.shock(e.x, 0.45, e.z, 2.2 + e.radius, 0.22)
        local drops = 1 + (rnd() < (def.drop_chance or 0.5) and 1 or 0) + (e.kind == "brute" and 1 or 0)
        for _ = 1, drops do spawn_pickup(e.x, e.z, "life") end
    end

    gfx.park(e.body)
    gfx.park(e.core)
    if e.extra then gfx.park(e.extra) end
    e.pool.free[#e.pool.free + 1] = e.slot
    if e.boss then
        for _, b in ipairs(state.boss_blades) do gfx.park(b) end
    end
end

spawn_projectile = function(x, z, vx, vz, damage)
    if #state.projectile_free == 0 then return end
    local idx = table.remove(state.projectile_free)
    local pr = state.projectiles[idx]
    pr.alive = true
    pr.x, pr.z = x, z
    pr.vx, pr.vz = vx, vz
    pr.life = 4.2
    pr.damage = damage or 9.0
    pr.radius = 0.30
    pr.trail_t = 0.0
    gfx.emit(x, 1.0, z, 5, 1.0, 0.55, 0.25, 0.6, 2.0, 0.11, 0.25)
end

trigger_perfect_dodge = function(attacker)
    local p = state.player
    p.perfect_dodge_this_dash = true
    p.force = math.min(FORCE_MAX, p.force + 25.0)
    p.dash_cd = 0.0
    p.invuln = math.max(p.invuln, 0.45)
    state.slowmo = math.max(state.slowmo, 0.34)
    state.freeze = math.max(state.freeze, 0.045)
    state.score += 220
    add_shake(0.20)
    add_chroma(0.55)
    trigger_shockwave(0.55, 0.7)
    fx.add_popup(p.x, 2.15, p.z, tr("popup.perfect_dodge"), { 0.55, 0.95, 1.0 }, 1.55)
    fx.add_ring(p.x, p.z, 0.45, 4.2, { 0.45, 0.90, 1.0 }, { life = 0.45, thick = 0.28, y = 0.42, em = 2.4 })
    fx.add_ring(p.x, p.z, 0.45, 3.0, GOLD_COL, { life = 0.35, thick = 0.2, y = 0.5, delay = 0.04, em = 2.0 })
    gfx.emit(p.x, 1.2, p.z, 34, 0.55, 0.92, 1.0, 2.0, 7.0, 0.16, 0.5)
    gfx.light(p.x, 1.8, p.z, 9.0, 0.5, 0.85, 1.0, 4.0)
    gfx.tone(p.x, 1.4, p.z, 880.0, 0.25, 0.42)
    gfx.tone(p.x, 1.8, p.z, 1320.0, 0.3, 0.3)
end

player_take_damage = function(amount, sx, sz, attacker)
    local p = state.player
    if state.mode ~= "playing" or p.hp <= 0.0 then return end
    if p.ult_time > 0.0 then return end
    if p.invuln > 0.0 then
        if p.dash_time > 0.0 and not p.perfect_dodge_this_dash then
            trigger_perfect_dodge(attacker)
        end
        return
    end
    p.hp = math.max(0.0, p.hp - amount)
    p.damage_taken += amount
    p.invuln = 0.55
    p.flash = 0.22
    p.attack = nil
    p.buffer_light = false
    state.combo = 0
    state.combo_timer = 0.0
    state.freeze = math.max(state.freeze, 0.045)
    add_shake(0.32)
    add_chroma(0.65)
    trigger_shockwave(0.75, 0.8)
    local dx, dz = p.x - (sx or p.x), p.z - (sz or p.z)
    local lx, lz = mathx.norm2(dx, dz)
    p.x = p.x + lx * 0.55
    p.z = p.z + lz * 0.55
    fx.add_popup(p.x, 2.0, p.z, "-" .. tostring(math.floor(amount + 0.5)), CRIMSON_COL, 1.3)
    gfx.emit(p.x, 1.0, p.z, 24, 1.0, 0.25, 0.28, 1.6, 6.0, 0.16, 0.5)
    gfx.light(p.x, 1.6, p.z, 7.0, 1.0, 0.26, 0.28, 4.0)
    gfx.tone(p.x, 1.0, p.z, 110.0, 0.28, 0.5)
    if p.hp <= 0.0 then
        state.mode = "defeat"
        state.end_timer = 0.0
        state.slowmo = 0.0
        state.freeze = 0.10
        add_shake(0.44)
        add_chroma(0.9)
        fx.add_ring(p.x, p.z, 0.3, 5.5, CRIMSON_COL, { life = 0.6, thick = 0.4, y = 0.4 })
    end
end

-- ============================ player combat ============================

local function current_attack_fx(p)
    return p.attack
end

start_light = function()
    local p = state.player
    if state.mode ~= "playing" or p.ult_time > 0.0 or p.dash_time > 0.0 then return end
    if p.attack then
        if p.attack.kind == "light" then
            p.buffer_light = true
        end
        return
    end
    local step
    if p.combo_timer > 0.0 and p.last_step > 0 and p.last_step < 3 then
        step = p.last_step + 1
    else
        step = 1
    end
    local def = LIGHT_CHAIN[step]
    p.attack = { kind = "light", step = step, def = def, t = 0.0, hit_done = false }
    p.last_step = step
    p.combo_timer = 1.20
    p.lunge = def.lunge
    gfx.tone(p.x, 1.2, p.z, 480.0 + step * 95.0, 0.07, 0.18)
end

start_heavy = function()
    local p = state.player
    if state.mode ~= "playing" or p.ult_time > 0.0 or p.dash_time > 0.0 then return end
    if p.attack or p.heavy_cd > 0.0 then return end
    p.attack = { kind = "heavy", def = HEAVY_DEF, t = 0.0, hit_done = false }
    p.heavy_cd = HEAVY_CD
    p.buffer_light = false
    p.last_step = 0
    p.combo_timer = 0.0
    gfx.tone(p.x, 1.2, p.z, 220.0, 0.18, 0.3)
end

start_ult = function()
    local p = state.player
    if state.mode ~= "playing" or p.force < FORCE_MAX or p.ult_time > 0.0 or p.dash_time > 0.0 then return end
    p.force = 0.0
    p.ready_announced = false
    p.ult_time = ULT_DEF.duration
    p.ult_pulses = { ULT_DEF.pulses[1], ULT_DEF.pulses[2], ULT_DEF.pulses[3] }
    p.attack = nil
    p.buffer_light = false
    p.invuln = 1.0
    p.last_step = 0
    p.combo_timer = 0.0
    state.freeze = math.max(state.freeze, 0.11)
    state.zoom = 1.7
    add_shake(0.36)
    add_chroma(0.85)
    trigger_shockwave(1.1, 1.0)
    fx.add_ring(p.x, p.z, 0.35, 7.0, { 0.22, 0.70, 1.0 }, { life = 0.55, thick = 0.34, y = 0.42, em = 2.2 })
    fx.add_ring(p.x, p.z, 0.35, 5.6, { 0.92, 0.62, 0.22 }, { life = 0.66, thick = 0.28, y = 0.56, delay = 0.06, em = 2.0 })
    fx.add_ring(p.x, p.z, 0.35, 4.2, { 0.62, 0.88, 1.0 }, { life = 0.42, thick = 0.20, y = 0.68, delay = 0.10, em = 2.2 })
    for i = 1, 6 do
        local ang = p.yaw + i * math.pi / 3.0
        fx.add_arc(p.x, p.z, ang, 4.4, 1.55, i % 2 == 0 and GOLD_COL or { 0.30, 0.78, 1.0 },
                   { delay = i * 0.035, life = 0.36, thick = 0.34, segments = 10, y = 1.05, expand = 0.18 })
    end
    fx.add_popup(p.x, 2.55, p.z, tr("popup.echo_storm"), GOLD_COL, 1.9)
    gfx.emit(p.x, 1.1, p.z, 60, 0.55, 0.90, 1.0, 2.0, 9.0, 0.18, 0.8)
    gfx.emit(p.x, 1.1, p.z, 26, 1.0, 0.82, 0.4, 1.5, 7.0, 0.16, 0.7)
    gfx.light(p.x, 1.8, p.z, 16.0, 0.55, 0.88, 1.0, 7.5)
    gfx.tone(p.x, 1.3, p.z, 120.0, 0.7, 0.55)
    gfx.tone(p.x, 1.7, p.z, 720.0, 0.45, 0.35)
end

start_dash = function(dx, dz)
    local p = state.player
    if state.mode ~= "playing" or p.ult_time > 0.0 or p.dash_cd > 0.0 or p.dash_time > 0.0 then return end
    local lx, lz, len = mathx.norm2(dx, dz)
    if len < 0.01 then
        lx, lz = math.sin(p.yaw), math.cos(p.yaw)
    end
    p.dash_dx, p.dash_dz = lx, lz
    p.dash_time = DASH_TIME
    p.dash_cd = DASH_CD
    p.invuln = math.max(p.invuln, DASH_TIME + 0.08)
    p.perfect_dodge_this_dash = false
    p.ghost_timer = 0.0
    p.attack = nil
    p.buffer_light = false
    fx.add_ghost(p.x, p.z, p.yaw, { 0.42, 0.88, 1.0 }, { life = 0.28, alpha = 0.5 })
    fx.add_ring(p.x, p.z, 0.2, 1.3, { 0.45, 0.86, 1.0 }, { life = 0.22, thick = 0.16, y = 0.34, em = 1.6 })
    gfx.emit(p.x, 0.85, p.z, 14, 0.45, 0.85, 1.0, 1.0, 4.0, 0.13, 0.34)
    gfx.tone(p.x, 1.0, p.z, 760.0, 0.07, 0.22)
end

local function resolve_player_hit(kind, def, step)
    local p = state.player
    local fxdir = p.yaw
    local hits = 0
    for _, e in ipairs(state.enemies) do
        if e.alive and e.state ~= "spawn" then
            local dx, dz = e.x - p.x, e.z - p.z
            local dist = mathx.len2(dx, dz)
            local within = false
            if kind == "heavy" or kind == "ult" then
                within = dist <= def.radius + e.radius
            else
                if dist <= def.range + e.radius then
                    local dot = (dx * math.sin(fxdir) + dz * math.cos(fxdir)) / math.max(0.01, dist)
                    within = dot >= def.arc_dot or dist < 1.15
                end
            end
            if within then
                hits += 1
                local crit = (kind == "light" and step == 3) or kind == "heavy" or kind == "ult"
                if damage_enemy(e, def.damage, dx, dz, def.push or 2.0, kind, crit) then
                    if kind == "light" and step == 3 then
                        e.kx += math.sin(fxdir) * 4.0
                        e.kz += math.cos(fxdir) * 4.0
                    end
                end
            end
        end
    end
    if hits > 0 then
        add_shake(kind == "ult" and 0.26 or (def.shake or 0.06))
        state.freeze = math.max(state.freeze, def.freeze or 0.02)
        add_chroma(def.chroma or 0.12)
        if kind == "heavy" or (kind == "light" and step == 3) or kind == "ult" then
            trigger_shockwave(kind == "ult" and 0.8 or 0.45, kind == "ult" and 0.9 or 0.5)
        end
        gfx.light(p.x, 1.9, p.z, 7.5 + hits * 1.2, 0.55, 0.86, 1.0, 2.6 + hits * 0.7)
    end
    return hits
end

-- ============================ enemy AI ============================

local function enemy_begin_windup(e, kind_name, duration, radius)
    e.state = "windup"
    e.timer = duration
    e.windup_max = duration
    e.attack_kind = kind_name
    e.attack_radius = radius or e.def.attack_radius or 2.0
    e.attack_angle = mathx.yaw_to(e.x, e.z, state.player.x, state.player.z)
    e.yaw = e.attack_angle
    gfx.emit(e.x, e.y + 0.3, e.z, 6, e.def.color[1], e.def.color[2], e.def.color[3], 0.8, 2.5, 0.12, 0.35)
    gfx.tone(e.x, e.y, e.z, e.boss and 150.0 or 300.0, 0.1, 0.18)
end

local function enemy_strike_melee(e, damage, radius)
    local p = state.player
    local dist = mathx.dist2(p.x, p.z, e.x, e.z)
    local c = e.def.color
    if e.boss then
        fx.add_ring(e.x, e.z, radius * 0.22, radius * 1.04, c, { life = 0.34, thick = 0.46, y = 0.36, em = 2.2 })
        fx.add_arc(e.x, e.z, e.attack_angle, radius * 0.8, 3.4, { 1.0, 0.72, 0.45 }, { life = 0.26, thick = 0.42, segments = 10, y = 1.0 })
        add_shake(0.34)
        add_chroma(0.35)
        trigger_shockwave(0.8, 0.7)
        gfx.shock(e.x, 0.55, e.z, radius, 0.55)
        gfx.emit(e.x, 0.7, e.z, 46, c[1], c[2], c[3], 2.2, 8.0, 0.2, 0.7)
        gfx.light(e.x, 1.7, e.z, 13.0, 1.0, 0.42, 0.55, 5.0)
        gfx.tone(e.x, 1.1, e.z, 100.0, 0.32, 0.45)
    elseif e.kind == "brute" then
        fx.add_ring(e.x, e.z, radius * 0.25, radius * 1.04, c, { life = 0.32, thick = 0.42, y = 0.34, em = 2.0 })
        add_shake(0.22)
        trigger_shockwave(0.55, 0.55)
        gfx.shock(e.x, 0.5, e.z, radius, 0.4)
        gfx.emit(e.x, 0.6, e.z, 30, c[1], c[2], c[3], 1.8, 6.5, 0.18, 0.55)
        gfx.light(e.x, 1.5, e.z, 10.0, c[1], c[2], c[3], 3.8)
        gfx.tone(e.x, 1.0, e.z, 130.0, 0.26, 0.4)
    else
        fx.add_arc(e.x, e.z, e.attack_angle, radius * 0.82, 2.5, c, { life = 0.22, thick = 0.30, segments = 7, y = e.base_y + 0.2 })
        gfx.emit(e.x, e.y + 0.2, e.z, 12, c[1], c[2], c[3], 1.3, 4.5, 0.14, 0.32)
        gfx.tone(e.x, e.y, e.z, 240.0, 0.12, 0.26)
    end
    if dist <= radius + PLAYER_RADIUS then
        player_take_damage(damage, e.x, e.z, e)
    end
end

local function enemy_fire_projectiles(e)
    local p = state.player
    local c = e.def.color
    if e.attack_kind == "boss_nova" then
        local count = e.phase == 2 and 14 or 10
        local base = rnd() * math.pi * 2.0
        for i = 1, count do
            local a = base + (i - 1) / count * math.pi * 2.0
            spawn_projectile(e.x + math.sin(a) * 1.2, e.z + math.cos(a) * 1.2,
                             math.sin(a) * 6.4, math.cos(a) * 6.4, 9.0)
        end
        fx.add_ring(e.x, e.z, 0.6, 3.2, c, { life = 0.35, thick = 0.32, y = 0.42, em = 2.0 })
        gfx.emit(e.x, 1.2, e.z, 40, c[1], c[2], c[3], 2.0, 7.0, 0.18, 0.6)
        add_shake(0.18)
        gfx.tone(e.x, 1.3, e.z, 180.0, 0.28, 0.34)
    else
        local ang = mathx.yaw_to(e.x, e.z, p.x, p.z)
        spawn_projectile(e.x + math.sin(ang) * 0.6, e.z + math.cos(ang) * 0.6,
                         math.sin(ang) * 7.4, math.cos(ang) * 7.4, 9.0)
        fx.add_arc(e.x, e.z, ang, 0.75, 1.1, c, { life = 0.16, thick = 0.20, segments = 4, y = 1.0 })
        gfx.tone(e.x, 1.0, e.z, 420.0, 0.10, 0.22)
        gfx.emit(e.x, 1.0, e.z, 8, c[1], c[2], c[3], 1.0, 3.0, 0.11, 0.3)
    end
end

local function update_boss(e, dt)
    local p = state.player
    local dist = mathx.dist2(p.x, p.z, e.x, e.z)

    if e.phase == 1 and e.hp <= e.max_hp * 0.5 then
        e.phase = 2
        e.phase2_done = true
        e.attack_cd = math.min(e.attack_cd, 0.55)
        state.freeze = math.max(state.freeze, 0.08)
        state.slowmo = math.max(state.slowmo, 0.4)
        add_shake(0.42)
        add_chroma(0.75)
        trigger_shockwave(1.0, 0.9)
        fx.add_ring(e.x, e.z, 0.5, 7.5, { 1.0, 0.34, 0.62 }, { life = 0.6, thick = 0.48, y = 0.46, em = 2.5 })
        fx.add_popup(e.x, e.y + 2.8, e.z, tr("banner.awakened"), { 1.0, 0.45, 0.68 }, 1.65)
        gfx.emit(e.x, 1.4, e.z, 80, 1.0, 0.36, 0.66, 2.2, 9.0, 0.22, 0.9)
        gfx.light(e.x, 2.2, e.z, 18.0, 1.0, 0.35, 0.6, 6.5)
        gfx.tone(e.x, 1.2, e.z, 85.0, 0.8, 0.55)
        state.banner = { title = tr("banner.awakened"), sub = tr("banner.awakened_sub"),
                         t = 0.0, life = 2.2, color = { 1.0, 0.36, 0.62 } }
        if not e.summon_done then
            e.summon_done = true
            for _, off in ipairs({ { -2.4, 1.2 }, { 2.4, 1.2 } }) do
                local s = spawn_enemy("skitter", e.x + off[1], e.z + off[2], 1.0)
                if s then s.spawn_t = 0.42 end
            end
        end
    end

    if e.state == "spawn" then
        e.spawn_t -= dt
        local t = 1.0 - mathx.clamp(e.spawn_t / e.spawn_max, 0.0, 1.0)
        e.y = e.base_y + 9.5 * (1.0 - t) * (1.0 - t)
        if e.spawn_t <= 0.0 then
            e.y = e.base_y
            e.state = "chase"
            e.attack_cd = 0.9
            fx.add_ring(e.x, e.z, 0.4, 4.4, e.def.color, { life = 0.4, thick = 0.36, y = 0.32, em = 2.2 })
            gfx.emit(e.x, 0.6, e.z, 44, e.def.color[1], e.def.color[2], e.def.color[3], 1.8, 7.0, 0.18, 0.6)
            add_shake(0.20)
            gfx.tone(e.x, 1.0, e.z, 120.0, 0.3, 0.4)
        end
        return
    end

    e.attack_cd = math.max(0.0, e.attack_cd - dt)

    if e.dashing > 0.0 then
        e.dashing -= dt
        local sp = 17.0
        e.x += e.dash_dx * sp * dt
        e.z += e.dash_dz * sp * dt
        clamp_arena(e, e.radius)
        if not e.dash_hit and mathx.dist2(e.x, e.z, p.x, p.z) <= e.radius + PLAYER_RADIUS + 0.35 then
            e.dash_hit = true
            player_take_damage(22.0, e.x, e.z, e)
        end
        if e.dashing <= 0.0 then
            e.state = "recover"
            e.timer = e.def.recover or 0.4
            e.attack_cd = (e.phase == 2 and 0.72 or 1.05)
        end
        return
    end

    if e.state == "chase" then
        e.yaw = mathx.yaw_to(e.x, e.z, p.x, p.z)
        local ang_to_p = e.yaw
        local speed = e.def.speed * (e.phase == 2 and 1.28 or 1.0)
        if e.attack_cd <= 0.0 and dist < 9.5 then
            local pattern = e.next_attack
            e.next_attack = (e.next_attack % 3) + 1
            if pattern == 1 then
                enemy_begin_windup(e, "boss_slam", e.phase == 2 and 0.74 or 0.92, e.phase == 2 and 4.35 or 4.0)
            elseif pattern == 2 then
                enemy_begin_windup(e, "boss_dash", e.phase == 2 and 0.52 or 0.68, 2.2)
            else
                enemy_begin_windup(e, "boss_nova", e.phase == 2 and 0.72 or 0.92, 2.0)
            end
            return
        end
        if dist > e.def.preferred + 0.8 then
            e.x += math.sin(ang_to_p) * speed * dt
            e.z += math.cos(ang_to_p) * speed * dt
        else
            -- Slow menacing strafe.
            local strafe = e.phase == 2 and 1.0 or 0.55
            e.x += math.cos(ang_to_p) * e.orbit_dir * speed * strafe * dt
            e.z -= math.sin(ang_to_p) * e.orbit_dir * speed * strafe * dt
        end
        clamp_arena(e, e.radius)
    elseif e.state == "windup" then
        e.timer -= dt
        if e.attack_kind ~= "boss_dash" then
            e.yaw = mathx.yaw_to(e.x, e.z, p.x, p.z)
            e.attack_angle = e.yaw
        end
        if e.timer <= 0.0 then
            if e.attack_kind == "boss_slam" then
                enemy_strike_melee(e, e.def.damage, e.attack_radius)
            elseif e.attack_kind == "boss_dash" then
                e.state = "chase"
                e.dashing = 0.34
                e.dash_dx = math.sin(e.attack_angle)
                e.dash_dz = math.cos(e.attack_angle)
                e.dash_hit = false
                fx.add_line(e.x, e.z, e.attack_angle, 9.0, 2.3, { 1.0, 0.34, 0.62 },
                            { life = 0.3, height = 0.32, y = 0.9, offset = -1.2, em = 2.4 })
                fx.add_ghost(e.x, e.z, e.yaw, { 1.0, 0.4, 0.68 }, { life = 0.35, alpha = 0.5 })
                add_shake(0.24)
                add_chroma(0.4)
                gfx.emit(e.x, 1.0, e.z, 26, 1.0, 0.4, 0.68, 2.0, 7.0, 0.18, 0.5)
                gfx.tone(e.x, 1.0, e.z, 260.0, 0.18, 0.32)
            elseif e.attack_kind == "boss_nova" then
                enemy_fire_projectiles(e)
                e.state = "recover"
                e.timer = e.def.recover or 0.42
                e.attack_cd = (e.phase == 2 and 0.68 or 1.0)
            end
            if e.attack_kind ~= "boss_dash" then
                e.state = "recover"
                e.timer = e.recover_time
                e.attack_cd = (e.phase == 2 and 0.72 or 1.1)
            end
        end
    elseif e.state == "recover" then
        e.timer -= dt
        if e.timer <= 0.0 then
            e.state = "chase"
        end
    end
end

local function update_enemy(e, dt)
    e.flash = math.max(0.0, e.flash - dt)
    e.bob = e.bob + dt
    -- Knockback.
    if e.kx ~= 0.0 or e.kz ~= 0.0 then
        e.x += e.kx * dt
        e.z += e.kz * dt
        local decay = math.max(0.0, 1.0 - dt * 8.5)
        e.kx *= decay
        e.kz *= decay
        clamp_arena(e, e.radius)
    end

    if e.boss then
        update_boss(e, dt)
        return
    end

    local p = state.player
    local dist = mathx.dist2(p.x, p.z, e.x, e.z)

    if e.state == "spawn" then
        e.spawn_t -= dt
        local t = 1.0 - mathx.clamp(e.spawn_t / e.spawn_max, 0.0, 1.0)
        e.y = e.base_y + 8.2 * (1.0 - t) * (1.0 - t)
        if e.spawn_t <= 0.0 then
            e.y = e.base_y
            e.state = "chase"
            e.attack_cd = 0.45 + rnd() * 0.3
            fx.add_ring(e.x, e.z, 0.25, 1.7 + e.radius, e.def.color, { life = 0.30, thick = 0.24, y = 0.3, em = 1.8 })
            gfx.emit(e.x, 0.35, e.z, 12, e.def.color[1], e.def.color[2], e.def.color[3], 1.2, 4.5, 0.14, 0.38)
        end
        return
    end

    e.attack_cd = math.max(0.0, e.attack_cd - dt)
    local ang_to_p = mathx.yaw_to(e.x, e.z, p.x, p.z)

    if e.kind == "orbiter" then
        if e.state == "windup" then
            e.timer -= dt
            e.yaw = ang_to_p
            e.attack_angle = ang_to_p
            if e.timer <= 0.0 then
                enemy_fire_projectiles(e)
                e.state = "recover"
                e.timer = e.recover_time
                e.shoot_cd = e.def.cd * (0.88 + rnd() * 0.26)
            end
            return
        elseif e.state == "recover" then
            e.timer -= dt
            if e.timer <= 0.0 then e.state = "chase" end
            return
        end
        e.yaw = ang_to_p
        e.shoot_cd = math.max(0.0, e.shoot_cd - dt)
        local tangent_x, tangent_z = math.cos(ang_to_p) * e.orbit_dir, -math.sin(ang_to_p) * e.orbit_dir
        if dist > e.def.preferred + 1.1 then
            e.x += math.sin(ang_to_p) * e.def.speed * dt
            e.z += math.cos(ang_to_p) * e.def.speed * dt
        elseif dist < e.def.preferred - 1.1 then
            e.x -= math.sin(ang_to_p) * e.def.speed * dt
            e.z -= math.cos(ang_to_p) * e.def.speed * dt
        else
            e.x += tangent_x * e.def.speed * 0.75 * dt
            e.z += tangent_z * e.def.speed * 0.75 * dt
        end
        if e.shoot_cd <= 0.0 and dist < 10.0 then
            enemy_begin_windup(e, "shoot", e.def.windup, 1.1)
            e.shoot_cd = 99.0
        end
        clamp_arena(e, e.radius)
        return
    end

    if e.state == "chase" then
        e.yaw = ang_to_p
        local speed = e.def.speed
        if e.kind == "skitter" then
            -- Weave while closing in.
            local weave = math.sin(e.bob * 7.0) * 0.85
            e.x += (math.sin(ang_to_p) + math.cos(ang_to_p) * weave) * speed * 0.72 * dt
            e.z += (math.cos(ang_to_p) - math.sin(ang_to_p) * weave) * speed * 0.72 * dt
        elseif dist > e.def.preferred then
            e.x += math.sin(ang_to_p) * speed * dt
            e.z += math.cos(ang_to_p) * speed * dt
        else
            local strafe = e.kind == "ronin" and 0.45 or 0.15
            e.x += math.cos(ang_to_p) * e.orbit_dir * speed * strafe * dt
            e.z -= math.sin(ang_to_p) * e.orbit_dir * speed * strafe * dt
        end
        clamp_arena(e, e.radius)
        if e.attack_cd <= 0.0 and dist <= e.def.trigger then
            enemy_begin_windup(e, "melee", e.def.windup, e.def.attack_radius)
        end
    elseif e.state == "windup" then
        e.timer -= dt
        e.yaw = ang_to_p
        e.attack_angle = ang_to_p
        if e.timer <= 0.0 then
            if e.attack_kind == "shoot" then
                enemy_fire_projectiles(e)
            elseif e.attack_kind == "melee" then
                if e.kind == "skitter" then
                    local lunge = 1.25
                    e.x += math.sin(e.attack_angle) * lunge
                    e.z += math.cos(e.attack_angle) * lunge
                    clamp_arena(e, e.radius)
                end
                enemy_strike_melee(e, e.def.damage, e.attack_radius)
            end
            e.state = "recover"
            e.timer = e.recover_time
            e.attack_cd = e.def.cd * (0.85 + rnd() * 0.3)
        end
    elseif e.state == "recover" then
        e.timer -= dt
        if e.timer <= 0.0 then
            e.state = "chase"
            e.attack_cd = math.max(e.attack_cd, 0.12)
        end
    end
end

local function update_enemies(dt)
    local p = state.player
    local list = state.enemies
    for i = #list, 1, -1 do
        local e = list[i]
        if e.alive then
            update_enemy(e, dt)
        else
            list[i] = list[#list]
            list[#list] = nil
        end
    end
    -- Soft separation so the pack does not collapse into one cube.
    for i = 1, #list do
        local a = list[i]
        if a.alive and a.state ~= "spawn" and not a.boss and a.dashing <= 0.0 then
            for j = i + 1, #list do
                local b = list[j]
                if b.alive and b.state ~= "spawn" and b.dashing <= 0.0 then
                    local dx, dz = b.x - a.x, b.z - a.z
                    local d = mathx.len2(dx, dz)
                    local min_d = a.radius + b.radius + 0.16
                    if d > 0.001 and d < min_d then
                        local push = (min_d - d) * 0.5
                        local ux, uz = dx / d, dz / d
                        if b.boss then
                            a.x -= ux * push * 1.6
                            a.z -= uz * push * 1.6
                        elseif a.boss then
                            b.x += ux * push * 1.6
                            b.z += uz * push * 1.6
                        else
                            a.x -= ux * push
                            a.z -= uz * push
                            b.x += ux * push
                            b.z += uz * push
                        end
                        clamp_arena(a, a.radius)
                        clamp_arena(b, b.radius)
                    end
                end
            end
        end
    end

    -- Telegraph discs under enemies during their windup.
    fx.begin_discs()
    for _, e in ipairs(list) do
        if e.alive and e.state == "windup" then
            local prog = 1.0 - mathx.clamp(e.timer / math.max(0.01, e.windup_max), 0.0, 1.0)
            local radius = e.attack_kind == "boss_dash" and 2.4 or (e.attack_radius or 1.8)
            if e.attack_kind == "shoot" or e.attack_kind == "boss_nova" then
                radius = 1.25
                fx.add_disc(e.x, e.z, radius, { 1.0, 0.48, 0.18 }, 0.10 + 0.22 * prog)
            else
                local col = e.boss and { 1.0, 0.16, 0.38 } or { 1.0, 0.26, 0.22 }
                fx.add_disc(e.x, e.z, radius, col, 0.10 + 0.26 * prog)
            end
        end
    end
    fx.end_discs()
end

local function update_projectiles(dt)
    local p = state.player
    for i, pr in ipairs(state.projectiles) do
        if pr.alive then
            pr.life -= dt
            pr.x += pr.vx * dt
            pr.z += pr.vz * dt
            pr.trail_t += dt
            if pr.trail_t > 0.055 then
                pr.trail_t = 0.0
                gfx.emit(pr.x, 1.0, pr.z, 1, 1.0, 0.55, 0.25, 0.2, 1.0, 0.10, 0.28)
            end
            local hit = false
            if mathx.dist2(pr.x, pr.z, p.x, p.z) <= pr.radius + PLAYER_RADIUS + 0.08 then
                hit = true
                player_take_damage(pr.damage, pr.x, pr.z, nil)
            end
            if hit or pr.life <= 0.0 or math.abs(pr.x) > ARENA_HALF + 1.0 or math.abs(pr.z) > ARENA_HALF + 1.0 then
                pr.alive = false
                gfx.park(pr.box)
                gfx.emit(pr.x, 1.0, pr.z, 8, 1.0, 0.55, 0.25, 1.0, 3.5, 0.12, 0.28)
                state.projectile_free[#state.projectile_free + 1] = i
            end
        end
    end
end

local function update_pickups(dt)
    local p = state.player
    for i, pk in ipairs(state.pickups) do
        if pk.alive then
            pk.t += dt
            pk.x += pk.vx * dt
            pk.z += pk.vz * dt
            local decay = math.max(0.0, 1.0 - dt * 5.5)
            pk.vx *= decay
            pk.vz *= decay
            local dx, dz = p.x - pk.x, p.z - pk.z
            local d = mathx.len2(dx, dz)
            if d < 3.0 and d > 0.001 then
                local pull = 12.0 * (1.0 - d / 3.0) + 2.0
                pk.x += dx / d * pull * dt
                pk.z += dz / d * pull * dt
            end
            clamp_arena(pk, 0.3)
            if mathx.dist2(pk.x, pk.z, p.x, p.z) < 0.62 then
                pk.alive = false
                local heal = 7.0
                local before = p.hp
                p.hp = math.min(p.max_hp, p.hp + heal)
                p.force = math.min(FORCE_MAX, p.force + 4.0)
                state.score += 35
                local gained = math.floor(p.hp - before + 0.5)
                fx.add_popup(p.x, 2.05, p.z, "+" .. tostring(gained), EMERALD_COL, 1.05)
                gfx.emit(pk.x, 0.7, pk.z, 12, 0.35, 1.0, 0.65, 1.0, 4.0, 0.13, 0.36)
                gfx.tone(pk.x, 0.8, pk.z, 720.0, 0.11, 0.22)
                gfx.park(pk.box)
                state.pickup_free[#state.pickup_free + 1] = i
            end
        end
    end
end

-- ============================ player update / autopilot ============================

local function nearest_pickup(max_d)
    local p = state.player
    local best, bd = nil, max_d or 1e9
    for _, pk in ipairs(state.pickups) do
        if pk.alive then
            local d = mathx.dist2(p.x, p.z, pk.x, pk.z)
            if d < bd then bd, best = d, pk end
        end
    end
    return best, bd
end

local function autopilot_decide(dt)
    local p = state.player
    local move_x, move_z = 0.0, 0.0
    local want_light, want_heavy, want_dash, want_ult = false, false, false, false
    local target, tdist = nil, 1e9
    local nearby = 0
    local threat = nil
    for _, e in ipairs(state.enemies) do
        if e.alive and e.state ~= "spawn" then
            local d = mathx.dist2(p.x, p.z, e.x, e.z)
            if d < tdist then tdist, target = d, e end
            if d < 4.2 then nearby += 1 end
            if (e.state == "windup" or e.dashing > 0.0) and d < (e.attack_radius or 2.2) + 1.55 then
                local danger = e.state == "windup" and e.timer <= 0.30 or e.dashing > 0.0
                if danger and not threat then threat = e end
            end
        end
    end

    -- Dodge incoming projectiles with a dash if possible.
    local proj_threat = nil
    if p.dash_cd <= 0.0 and p.dash_time <= 0.0 then
        for _, pr in ipairs(state.projectiles) do
            if pr.alive then
                local dx, dz = p.x - pr.x, p.z - pr.z
                local d = mathx.len2(dx, dz)
                if d < 2.4 then
                    local closing = (dx * pr.vx + dz * pr.vz) > 0.0
                    if closing then proj_threat = pr break end
                end
            end
        end
    end

    if threat and p.dash_cd <= 0.0 and p.dash_time <= 0.0 and p.ult_time <= 0.0 then
        -- Dash away from the attacker (or perpendicular if cornered).
        local dx, dz = p.x - threat.x, p.z - threat.z
        local lx, lz = mathx.norm2(dx, dz)
        if lx == 0.0 and lz == 0.0 then lx, lz = 0.0, 1.0 end
        if p.x + lx * 2.0 > ARENA_HALF - 0.8 or p.x + lx * 2.0 < -ARENA_HALF + 0.8
            or p.z + lz * 2.0 > ARENA_HALF - 0.8 or p.z + lz * 2.0 < -ARENA_HALF + 0.8 then
            lx, lz = -lz, lx
        end
        move_x, move_z = lx, lz
        want_dash = true
        return move_x, move_z, false, false, true, false
    elseif proj_threat and p.dash_cd <= 0.0 then
        local plen = math.max(0.01, mathx.len2(proj_threat.vx, proj_threat.vz))
        local px, pz = proj_threat.vx / plen, proj_threat.vz / plen
        move_x, move_z = -pz, px
        return move_x, move_z, false, false, true, false
    end

    -- Echo Storm when worth it.
    if p.force >= FORCE_MAX and target and tdist <= 4.4 and p.ult_time <= 0.0 then
        if target.boss or nearby >= 2 or p.hp < p.max_hp * 0.45 then
            want_ult = true
        end
    end

    local heal_drop, heal_d = nearest_pickup(6.5)
    if heal_drop and p.hp < p.max_hp * 0.78 and not threat then
        local dx, dz = heal_drop.x - p.x, heal_drop.z - p.z
        local lx, lz = mathx.norm2(dx, dz)
        if heal_d > 0.75 then
            move_x, move_z = lx, lz
        end
        return move_x, move_z, false, false, false, false
    end

    if target then
        local dx, dz = target.x - p.x, target.z - p.z
        local lx, lz = mathx.norm2(dx, dz)
        local keep = target.boss and 2.6 or 1.75
        if tdist > target.radius + keep then
            move_x, move_z = lx, lz
        elseif tdist < target.radius + 1.15 and not target.boss then
            move_x, move_z = -lx * 0.55, -lz * 0.55
        else
            move_x, move_z = -lz * 0.55, lx * 0.55
        end
        local in_light = tdist <= target.radius + 2.62
        local in_heavy = tdist <= target.radius + 3.25
        if want_ult then
            -- handled in player update
        elseif in_heavy and p.heavy_cd <= 0.0 and (nearby >= 2 or target.boss and tdist < 3.4) then
            want_heavy = true
        elseif in_light then
            want_light = true
        end
    else
        -- Drift toward the arena center between waves.
        local dx, dz = 0.0 - p.x, 2.4 - p.z
        local lx, lz, l = mathx.norm2(dx, dz)
        if l > 1.0 then
            move_x, move_z = lx, lz
        end
    end
    return move_x, move_z, want_light, want_heavy, want_dash, want_ult
end

local function update_player(inp, dt)
    local p = state.player
    p.invuln = math.max(0.0, p.invuln - dt)
    p.flash = math.max(0.0, p.flash - dt)
    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.heavy_cd = math.max(0.0, p.heavy_cd - dt)
    p.combo_timer = math.max(0.0, p.combo_timer - dt)
    if p.combo_timer <= 0.0 and not p.attack then
        p.last_step = 0
    end

    local mx, mz = 0.0, 0.0
    local want_light, want_heavy, want_dash, want_ult = false, false, false, false
    local aim_x, aim_z = nil, nil

    -- Facing: mouse world cursor (interactive) or nearest enemy (autopilot).
    if state.autoplay then
        mx, mz, want_light, want_heavy, want_dash, want_ult = autopilot_decide(dt)
        local best, bd = nil, 1e9
        for _, e in ipairs(state.enemies) do
            if e.alive and e.state ~= "spawn" then
                local d = mathx.dist2(p.x, p.z, e.x, e.z)
                if d <= bd then bd, best = d, e end
            end
        end
        if best then aim_x, aim_z = best.x, best.z end
    else
        mx = input.axis_x(inp)
        mz = -input.axis_y(inp)
        aim_x, aim_z = state.aim_x, state.aim_z
        local wx, wz = state.cursor_wx, state.cursor_wz
        if wx and wz then
            aim_x, aim_z = wx, wz
        end
        want_light = input.down(inp, input.PRIMARY)
        want_heavy = input.pressed(inp, input.SECONDARY)
        want_dash = input.pressed(inp, input.JUMP)
        want_ult = input.pressed(inp, input.ULT)
        if input.pressed(inp, input.ABILITY) then
            want_heavy = true
        end
    end

    if aim_x and aim_z and p.ult_time <= 0.0 and not p.attack and p.dash_time <= 0.0 then
        local dx, dz = aim_x - p.x, aim_z - p.z
        if mathx.len2(dx, dz) > 0.25 then
            p.yaw = mathx.yaw_to(p.x, p.z, aim_x, aim_z)
        end
    end

    -- Echo Storm pulse sequence.
    if p.ult_time > 0.0 then
        local prev = p.ult_time
        p.ult_time = math.max(0.0, p.ult_time - dt)
        p.invuln = math.max(p.invuln, 0.05)
        for i, t_pulse in ipairs(p.ult_pulses) do
            if prev > t_pulse and p.ult_time <= t_pulse then
                local pulse_idx = i
                local def = { damage = ULT_DEF.pulse_damage, radius = ULT_DEF.radius, push = ULT_DEF.push,
                              fx = { 0.55, 0.9, 1.0 } }
                -- Resolve every pulse in a full circle around the player.
                local hits = 0
                for _, e in ipairs(state.enemies) do
                    if e.alive and e.state ~= "spawn" then
                        local dx, dz = e.x - p.x, e.z - p.z
                        local dist = mathx.len2(dx, dz)
                        if dist <= ULT_DEF.radius + e.radius then
                            hits += 1
                            if damage_enemy(e, ULT_DEF.pulse_damage, dx, dz, ULT_DEF.push, "ult", true) then
                                -- extra pulse popup handled by damage numbers
                            end
                        end
                    end
                end
                local ang = p.yaw + pulse_idx * 2.1
                for k = 0, 2 do
                    local a = ang + k * math.pi * 2.0 / 3.0
                    fx.add_arc(p.x, p.z, a, 4.8 + pulse_idx * 0.35, 2.0, pulse_idx == 2 and GOLD_COL or { 0.32, 0.80, 1.0 },
                               { life = 0.28, thick = 0.34, segments = 12, y = 1.0 + pulse_idx * 0.08, expand = 0.22 })
                end
                if hits > 0 then
                    add_shake(0.22)
                    state.freeze = math.max(state.freeze, 0.04)
                    trigger_shockwave(0.9, 0.85)
                    add_chroma(0.5)
                end
                gfx.emit(p.x, 1.1, p.z, 30, 0.6, 0.9, 1.0, 2.0, 7.0, 0.16, 0.6)
                gfx.tone(p.x, 1.2, p.z, 320.0 + pulse_idx * 130.0, 0.2, 0.35)
            end
        end
        if p.ult_time <= 0.0 then
            p.ult_pulses = {}
            p.last_step = 0
        end
        return
    end

    -- Dash movement with fading afterimages.
    if p.dash_time > 0.0 then
        p.dash_time = math.max(0.0, p.dash_time - dt)
        p.x += p.dash_dx * DASH_SPEED * dt
        p.z += p.dash_dz * DASH_SPEED * dt
        p.ghost_timer -= dt
        if p.ghost_timer <= 0.0 then
            p.ghost_timer = 0.028
            fx.add_ghost(p.x, p.z, p.yaw, { 0.42, 0.86, 1.0 }, { life = 0.24, alpha = 0.40 })
            gfx.emit(p.x, 0.85, p.z, 2, 0.42, 0.82, 1.0, 0.3, 1.4, 0.11, 0.26)
        end
        clamp_arena(p, PLAYER_RADIUS)
        if p.dash_time <= 0.0 then
            p.perfect_dodge_this_dash = false
        end
        return
    end

    -- Advance the current attack timeline.
    local attack_before = p.attack
    if p.attack then
        local a = p.attack
        a.t += dt
        -- Forward lunge during the opening frames.
        if a.kind == "light" and a.t < 0.085 then
            local lunge = a.def.lunge * (1.0 - a.t / 0.085)
            p.x += math.sin(p.yaw) * lunge * dt
            p.z += math.cos(p.yaw) * lunge * dt
        end
        if not a.hit_done and a.t >= a.def.hit then
            a.hit_done = true
            if a.kind == "light" then
                local d = a.def
                local dir = a.step == 2 and -1 or 1
                fx.add_arc(p.x, p.z, p.yaw, d.fx_radius, d.fx_width * dir, d.fx_color,
                           { life = d.fx_life, thick = d.fx_thick, segments = d.fx_segments, y = 1.0,
                             expand = 0.14, em = 2.5 })
                if a.step == 3 then
                    fx.add_arc(p.x, p.z, p.yaw, d.fx_radius + 0.25, d.fx_width * 0.8, GOLD_COL,
                               { life = d.fx_life + 0.06, thick = d.fx_thick * 0.72, segments = 8, y = 1.12, delay = 0.02, em = 2.2 })
                end
                gfx.emit(p.x + math.sin(p.yaw) * 1.5, 1.05, p.z + math.cos(p.yaw) * 1.5, 6,
                         d.fx_color[1], d.fx_color[2], d.fx_color[3], 1.0, 3.6, 0.12, 0.24)
                resolve_player_hit("light", d, a.step)
            elseif a.kind == "heavy" then
                local d = a.def
                fx.add_ring(p.x, p.z, 0.9, d.radius * 1.05, d.fx_color,
                            { life = d.fx_life, thick = d.fx_thick, y = 0.5, segments = 28, em = 2.4 })
                fx.add_ring(p.x, p.z, 0.5, d.radius * 0.82, GOLD_COL,
                            { life = d.fx_life * 0.8, thick = 0.20, y = 0.62, delay = 0.05, segments = 16, em = 2.0 })
                fx.add_arc(p.x, p.z, p.yaw, d.radius * 0.95, math.pi * 2.0, { 0.92, 0.98, 1.0 },
                           { life = 0.24, thick = 0.34, segments = 26, y = 1.02, expand = 0.22, em = 2.6 })
                gfx.emit(p.x, 0.8, p.z, 34, 0.55, 0.86, 1.0, 2.2, 8.0, 0.17, 0.55)
                gfx.light(p.x, 1.7, p.z, 11.5, 0.55, 0.85, 1.0, 5.2)
                gfx.shock(p.x, 0.5, p.z, d.radius, 0.55)
                gfx.tone(p.x, 0.9, p.z, 120.0, 0.3, 0.4)
                resolve_player_hit("heavy", d, 0)
            end
        end
        if a.t >= a.def.duration then
            p.attack = nil
            if a.kind == "light" and a.step >= 3 then
                p.combo_timer = 0.15
            end
            if p.buffer_light then
                p.buffer_light = false
                start_light()
            end
        end
        attack_before = p.attack
    end

    -- Input actions (dash can cancel recovery).
    if want_ult then start_ult() end
    if want_dash and p.ult_time <= 0.0 then
        start_dash(mx, mz)
        if p.dash_time > 0.0 then return end
    end
    if p.ult_time <= 0.0 and p.dash_time <= 0.0 then
        if want_heavy then start_heavy() end
        if want_light then start_light() end
    end

    -- Movement (slower while attacking).
    if p.ult_time <= 0.0 and p.dash_time <= 0.0 then
        local lx, lz, l = mathx.norm2(mx, mz)
        if l > 0.08 then
            local speed = PLAYER_SPEED * (p.attack and 0.24 or 1.0)
            p.x += lx * speed * dt
            p.z += lz * speed * dt
            p.vx, p.vz = lx * speed, lz * speed
        else
            p.vx, p.vz = 0.0, 0.0
        end
    end

    -- Soft collision with enemies (push out).
    if p.dash_time <= 0.0 then
        for _, e in ipairs(state.enemies) do
            if e.alive and e.state ~= "spawn" then
                local dx, dz = p.x - e.x, p.z - e.z
                local d = mathx.len2(dx, dz)
                local min_d = PLAYER_RADIUS + e.radius + 0.05
                if d > 0.001 and d < min_d then
                    p.x = e.x + dx / d * min_d
                    p.z = e.z + dz / d * min_d
                end
            end
        end
    end
    clamp_arena(p, PLAYER_RADIUS)
end

update_flow = function(dt)
    state.combo_timer = math.max(0.0, (state.combo_timer or 0.0) - dt)
    if state.combo_timer <= 0.0 and state.combo > 0 then
        state.combo = 0
    end
    if state.mode ~= "playing" then
        state.end_timer = (state.end_timer or 0.0) + dt
        return
    end
    state.game_time = (state.game_time or 0.0) + dt

    if state.banner then
        state.banner.t += dt
        if state.banner.t >= state.banner.life then
            state.banner = nil
        end
    end

    if state.boss_defeat_timer and state.boss_defeat_timer > 0.0 then
        state.boss_defeat_timer += dt
        if state.boss_defeat_timer > 1.9 then
            state.boss_defeat_timer = 0.0
            state.mode = "victory"
            state.end_timer = 0.0
            local p = state.player
            local rank = "C"
            if p.damage_taken <= 28 and state.game_time <= 95.0 and state.score >= 6800 then
                rank = "S"
            elseif p.damage_taken <= 60 and state.score >= 5200 then
                rank = "A"
            elseif state.score >= 3600 then
                rank = "B"
            end
            state.rank = rank
            if state.autoplay then
                test.pass(string.format("rank=%s score=%d kills=%d max_combo=%d hp=%.0f time=%.1fs",
                    rank, state.score, state.kills, state.max_combo, math.max(0, math.floor(p.hp)), state.game_time))
            end
        end
        return
    end

    if state.enemies_alive <= 0 then
        if state.wave >= #WAVES then return end
        state.wave_clear_timer = (state.wave_clear_timer or 0.0) + dt
        if state.wave_clear_timer > 1.35 then
            state.wave_clear_timer = 0.0
            local p = state.player
            -- Between-wave breath: restore a little vitality and refill dash.
            if p.hp > 0.0 and p.hp < p.max_hp then
                local heal = math.min(10.0, p.max_hp - p.hp)
                p.hp += heal
                fx.add_popup(p.x, 2.0, p.z, "+" .. tostring(math.floor(heal + 0.5)), EMERALD_COL, 1.05)
            end
            p.dash_cd = 0.0
            spawn_wave(state.wave + 1)
        end
    end
end

-- ============================ visuals update ============================

local function update_player_visuals(dt)
    local p = state.player
    local pv = state.player_vis
    local vtime = state.visual_time
    local p_draw_y = 0.86 + math.sin(vtime * 3.2) * 0.025
    local attack = p.attack
    local blade_ang = p.yaw + 0.72 + math.sin(vtime * 3.0) * 0.05
    local blade_reach = 0.95
    if p.ult_time > 0.0 then
        blade_ang = p.yaw + (ULT_DEF.duration - p.ult_time) * 18.0
        blade_reach = 1.25 + math.sin(vtime * 20.0) * 0.08
    elseif p.attack then
        local a = p.attack
        if a.kind == "light" then
            local prog = mathx.clamp(a.t / a.def.duration, 0.0, 1.0)
            local dir = a.step == 2 and -1.0 or 1.0
            blade_ang = p.yaw + dir * (1.15 - 2.35 * mathx.ease_out(prog))
            blade_reach = 1.12
        elseif a.kind == "heavy" then
            local prog = mathx.clamp(a.t / a.def.duration, 0.0, 1.0)
            blade_ang = p.yaw + prog * math.pi * 2.8
            blade_reach = 1.28
        end
    end
    local flash = 0.0
    if p.flash > 0.0 then flash = math.min(1.0, p.flash / 0.22) end
    -- Blink while invulnerable after a hit.
    local blink = (p.invuln > 0.0 and p.dash_time <= 0.0 and p.ult_time <= 0.0)
        and (0.65 + 0.35 * math.sin(vtime * 55.0)) or 1.0
    local body_alpha = blink
    local br, bg, bb = 0.05 + flash * 0.85, 0.11 + flash * 0.55, 0.24 + flash * 0.4
    local em = 0.20 + flash * 1.4 + (p.attack and 0.25 or 0.0) + (p.ult_time > 0 and 0.7 or 0.0)
    gfx.move(pv.body, p.x, p_draw_y, p.z, p.yaw)
    set_mat(pv.body, br, bg, bb, 0.28, 0.5, em, body_alpha)
    local fwd_x, fwd_z = math.sin(p.yaw), math.cos(p.yaw)
    gfx.move(pv.core, p.x + fwd_x * 0.29, 1.06, p.z + fwd_z * 0.29, p.yaw)
    set_mat(pv.core, 0.36, 0.86, 1.0, 0.2, 0.0, 1.8 + flash * 1.6, body_alpha)
    gfx.move(pv.head, p.x, 1.60 + math.sin(vtime * 3.2) * 0.025, p.z, p.yaw)
    set_mat(pv.head, 0.62, 0.84, 1.0, 0.26, 0.12, 0.62, body_alpha)
    gfx.move(pv.hat, p.x, 1.86 + math.sin(vtime * 3.2) * 0.025, p.z, p.yaw + 0.05)
    set_mat(pv.hat, 0.07, 0.13, 0.27, 0.32, 0.50, 0.42, body_alpha)
    gfx.move(pv.blade, p.x + math.sin(blade_ang) * blade_reach, 1.02, p.z + math.cos(blade_ang) * blade_reach, blade_ang)
    set_mat(pv.blade, 0.55, 0.9, 1.0, 0.15, 0.4, 1.55 + (p.ult_time > 0 and 0.5 or 0.0), 1.0)
    -- Twin foxfire wisps orbiting the warden.
    local oa = vtime * 2.1
    gfx.move(pv.fox_a, p.x + math.sin(oa) * 1.22, 1.28 + math.sin(vtime * 4.0) * 0.12, p.z + math.cos(oa) * 1.22, oa)
    gfx.move(pv.fox_b, p.x + math.sin(oa + math.pi) * 1.32, 1.22 + math.sin(vtime * 4.0 + 2.0) * 0.12, p.z + math.cos(oa + math.pi) * 1.32, oa)
    -- Ground shadow accent ring? Use light instead.
    local glow = p.ult_time > 0 and 2.4 or (1.0 + (p.attack and 0.35 or 0.0))
    gfx.light(p.x, 1.8, p.z, 7.0, 0.38, 0.72, 1.0, glow)
end

local function update_enemy_visuals(dt)
    local vtime = state.visual_time
    for _, e in ipairs(state.enemies) do
        if e.alive then
            local def = e.def
            local s = e.size
            local bob = math.sin(vtime * 3.3 + e.bob) * 0.045
            local y = e.y + (e.state == "spawn" and 0.0 or bob)
            gfx.move(e.body, e.x, y, e.z, e.yaw)
            local fwd_x, fwd_z = math.sin(e.yaw), math.cos(e.yaw)
            gfx.move(e.core, e.x + fwd_x * def.radius * 0.62, y + 0.24 * s, e.z + fwd_z * def.radius * 0.62, e.yaw)
            local flash = 0.0
            if e.flash > 0.0 then flash = math.min(1.0, e.flash / 0.14) end
            local windup = 0.0
            if e.state == "windup" then
                local prog = 1.0 - mathx.clamp(e.timer / math.max(0.01, e.windup_max), 0.0, 1.0)
                windup = 0.6 + 1.7 * prog + 0.3 * math.sin(vtime * 34.0)
            end
            local phase_boost = (e.boss and e.phase == 2) and 0.6 or 0.0
            local br = def.color[1] * 0.30
            local bg = def.color[2] * 0.30
            local bb = def.color[3] * 0.30
            local em, fm
            if e.boss then
                -- Keep the Shogun's silhouette dark plum; hits and windups light the core,
                -- crest and halo blades rather than bleaching the whole body white.
                if e.phase == 2 then
                    br, bg, bb = 0.34, 0.055, 0.22
                else
                    br, bg, bb = 0.26, 0.06, 0.20
                end
                em = 0.20 + windup * 0.12 + flash * 0.18 + phase_boost * 0.14
                fm = 0.0
            else
                em = 0.26 + windup * 0.36 + flash * 0.9
                fm = flash * 0.36
            end
            set_mat(e.body, mathx.lerp(br, 0.95, fm), mathx.lerp(bg, 0.88, fm),
                    mathx.lerp(bb, 0.88, fm), 0.34, 0.28, em, 1.0)
            local core_em = 1.55 + windup * 0.6 + flash * 1.8
            set_mat(e.core, def.core[1] * 0.9, def.core[2] * 0.9, def.core[3] * 0.9, 0.2, 0.0, core_em, 1.0)
            if e.extra then
                if e.kind == "ronin" then
                    local ang = e.yaw + 0.92 + math.sin(vtime * 2.0 + e.bob) * 0.05
                    gfx.move(e.extra, e.x + math.sin(ang) * 0.72, y + 0.02, e.z + math.cos(ang) * 0.72, ang)
                    set_mat(e.extra, 0.62, 0.16, 0.18, 0.25, 0.45, 0.55 + windup * 0.9 + flash * 1.2, 1.0)
                elseif e.kind == "skitter" then
                    gfx.move(e.extra, e.x + fwd_x * def.radius * 0.82, y + 0.36 * s, e.z + fwd_z * def.radius * 0.82, e.yaw)
                    set_mat(e.extra, 0.95, 0.52, 0.16, 0.25, 0.2, 0.65 + windup * 1.1 + flash * 1.4, 1.0)
                elseif e.kind == "brute" then
                    local ang = e.yaw + 1.05
                    gfx.move(e.extra, e.x + math.sin(ang) * 0.98, y + 0.05, e.z + math.cos(ang) * 0.98, ang)
                    set_mat(e.extra, 0.32, 0.18, 0.58, 0.3, 0.45, 0.55 + windup * 1.0 + flash * 1.4, 1.0)
                elseif e.kind == "orbiter" then
                    local ang = vtime * 2.8 + e.bob * 2.0
                    gfx.move(e.extra, e.x + math.sin(ang) * 1.12, y + 0.48 * s, e.z + math.cos(ang) * 1.12, ang)
                    set_mat(e.extra, 0.18, 0.72, 0.68, 0.2, 0.1, 0.8 + windup * 1.0 + flash * 1.4, 1.0)
                else
                    gfx.move(e.extra, e.x + fwd_x * def.radius * 0.5, y + 0.78 * s, e.z + fwd_z * def.radius * 0.5, e.yaw)
                    set_mat(e.extra, 0.88, 0.28, 0.6, 0.25, 0.2, 0.8 + windup * 0.8 + flash * 1.4, 1.0)
                end
            end
            if e.boss then
                local active = state.boss_blades_active
                for bi, blade in ipairs(state.boss_blades) do
                    if active then
                        local ang = vtime * (e.phase == 2 and 3.6 or 1.9) + (bi - 1) * math.pi * 0.5
                        gfx.move(blade, e.x, y + 0.55 + bi * 0.14, e.z, ang)
                        set_mat(blade, 1.0, e.phase == 2 and 0.42 or 0.62, 0.78, 0.2, 0.0,
                                1.8 + windup * 0.8, 1.0)
                    else
                        gfx.park(blade)
                    end
                end
            end
            -- Boss / brute aura light.
            if e.boss then
                local c = e.def.color
                local light_em = e.phase == 2 and 1.7 or 1.15
                gfx.light(e.x, 2.0, e.z, 11.0, e.phase == 2 and 1.0 or c[1], e.phase == 2 and 0.28 or c[2],
                          e.phase == 2 and 0.6 or c[3], light_em + windup * 0.35)
            elseif e.kind == "brute" then
                gfx.light(e.x, 1.5, e.z, 6.0, def.color[1], def.color[2], def.color[3], 0.55 + windup * 0.25)
            end
        end
    end
end

local function update_entity_visuals(dt)
    local vtime = state.visual_time
    for _, pr in ipairs(state.projectiles) do
        if pr.alive then
            local y = 1.02 + math.sin(vtime * 8.0 + pr.phase) * 0.07
            gfx.move(pr.box, pr.x, y, pr.z, vtime * 4.0 + pr.phase)
            set_mat(pr.box, 1.0, 0.54, 0.22, 0.2, 0.0, 2.8, 1.0)
        end
    end
    for _, pk in ipairs(state.pickups) do
        if pk.alive then
            local y = 0.46 + math.sin(vtime * 3.6 + pk.t) * 0.13
            gfx.move(pk.box, pk.x, y, pk.z, vtime * 2.2 + pk.t)
            set_mat(pk.box, 0.35, 1.0, 0.65, 0.2, 0.0, 2.4, 1.0)
        end
    end
    -- 3D aim reticle.
    if state.mode == "playing" and not state.paused and state.cursor_wx and not state.autoplay then
        local rx, rz = state.cursor_wx, state.cursor_wz
        local spin = vtime * 0.6
        for i = 1, 4 do
            local a = spin + i * math.pi * 0.5
            local px = rx + math.sin(a) * 0.40
            local pz = rz + math.cos(a) * 0.40
            gfx.move(state.reticle[i], px, 0.32, pz, a)
            set_mat(state.reticle[i], 0.78, 0.95, 1.0, 0.2, 0.0, 2.0, 0.9)
        end
        gfx.move(state.reticle_dot, rx, 0.34, rz, spin)
        set_mat(state.reticle_dot, 1.0, 0.95, 0.62, 0.2, 0.0, 2.4, 0.95)
    else
        for i = 1, 4 do gfx.park(state.reticle[i]) end
        gfx.park(state.reticle_dot)
    end
end

local function update_decor(dt)
    local vtime = state.visual_time
    for _, s in ipairs(state.sigils) do
        local a = s.angle + vtime * s.speed
        gfx.move(s.box, math.sin(a) * s.radius, s.y, math.cos(a) * s.radius, a)
        set_mat(s.box, s.box.r, s.box.g, s.box.b, 0.28, 0.2, 0.72 + 0.10 * math.sin(vtime * 2.2 + s.angle), 0.7)
    end
    for _, l in ipairs(state.lanterns) do
        local a = l.angle + vtime * l.speed
        local y = l.height + math.sin(vtime * 1.4 + l.phase) * 0.35
        gfx.move(l.box, math.sin(a) * l.radius, y, math.cos(a) * l.radius, a * 2.0)
    end
    for _, c in ipairs(state.corner_lanterns) do
        local y = c.y + math.sin(vtime * 1.7 + c.phase) * 0.16
        gfx.move(c.box, c.x, y, c.z, vtime * 0.8 + c.phase)
    end
    for _, b in ipairs(state.braziers) do
        local h = 2.28 + math.sin(vtime * 9.0 + b.phase) * 0.07
        gfx.move(b.box, b.x, h, b.z, vtime * 2.0 + b.phase)
        set_mat(b.box, 0.95, 0.46, 0.18, 0.2, 0.0, 1.45 + 0.25 * math.sin(vtime * 12.0 + b.phase), 1.0)
    end
    -- Ambient embers drift up from the rim.
    state.ember_timer = (state.ember_timer or 0.0) - dt
    local spawned = 0
    while state.ember_timer <= 0.0 and spawned < 3 do
        state.ember_timer += 0.055
        spawned += 1
        local n = math.floor(vtime * 100.0) + spawned * 7
        local a = hash01(n * 1.7) * math.pi * 2.0
        local r = 2.0 + hash01(n * 3.1) * 10.5
        local ex, ez = math.sin(a) * r, math.cos(a) * r
        local kind = n % 3
        if kind == 0 then
            gfx.emit(ex, 0.25, ez, 1, 0.45, 0.82, 1.0, 0.35, 1.25, 0.085, 1.8)
        elseif kind == 1 then
            gfx.emit(ex, 0.25, ez, 1, 1.0, 0.72, 0.34, 0.30, 1.10, 0.085, 1.7)
        else
            gfx.emit(ex, 0.25, ez, 1, 1.0, 0.38, 0.58, 0.30, 1.15, 0.08, 1.6)
        end
    end
end

-- ============================ HUD / title / results ============================

local function combo_rank(combo)
    if combo >= 24 then return "S" elseif combo >= 14 then return "A"
    elseif combo >= 7 then return "B" elseif combo >= 3 then return "C" end
    return "-"
end

local function draw_vignette(low_hp)
    local w, h = ui.W, ui.H
    local alpha = 0.10 + 0.05 * math.sin(state.visual_time * 3.0)
    if low_hp then
        local pulse = 0.22 + 0.16 * math.sin(state.visual_time * 7.5)
        ui.rect(0, 0, w, 16, 1.0, 0.16, 0.22, pulse)
        ui.rect(0, h - 16, w, 16, 1.0, 0.16, 0.22, pulse)
        ui.rect(0, 0, 16, h, 1.0, 0.16, 0.22, pulse)
        ui.rect(w - 16, 0, 16, h, 1.0, 0.16, 0.22, pulse)
    end
    -- Subtle cinematic corner framing.
    ui.rect(0, 0, w, 5, 0.0, 0.0, 0.0, alpha * 2.0)
    ui.rect(0, h - 5, w, 5, 0.0, 0.0, 0.0, alpha * 2.0)
end

local function draw_hud(inp)
    local p = state.player
    local w, h = ui.W, ui.H
    local vtime = state.visual_time

    draw_vignette(p.hp / p.max_hp < 0.32 and state.mode == "playing")

    -- ---- top-left vitals ----
    ui.panel(24, 20, 344, 112, 0.62, 0.02, 0.028, 0.06)
    ui.rect(24, 20, 344, 2, 0.35, 0.78, 1.0, 0.85)
    ui.text(40, 26, 0.82, tr("hud.vital"), 0.62, 0.78, 0.90, 1.0)
    local hp_frac = math.max(0.0, p.hp) / p.max_hp
    local hp_r, hp_g, hp_b = 0.32, 0.86, 1.0
    if hp_frac < 0.34 then hp_r, hp_g, hp_b = 1.0, 0.32, 0.34 end
    ui.bar(40, 48, 272, 16, hp_frac, hp_r, hp_g, hp_b, 0.08, 0.10, 0.15)
    ui.text(319, 48, 0.95, string.format("%d/%d", math.max(0, math.floor(p.hp)), p.max_hp), 0.9, 0.96, 1.0, 1.0)
    local full_force = p.force >= FORCE_MAX
    local fpulse = full_force and (0.82 + 0.18 * math.sin(vtime * 9.0)) or 1.0
    ui.bar(40, 72, 272, 10, p.force / FORCE_MAX, 1.0 * fpulse, 0.78 * fpulse, 0.33 * fpulse, 0.10, 0.09, 0.12)
    if full_force then
        ui.text(40, 87, 0.80, tr("hud.echo_full"), 1.0, 0.86, 0.45, 0.75 + 0.25 * math.sin(vtime * 9.0))
    else
        ui.text(40, 87, 0.80, tf("hud.echo_pct", math.floor(p.force)), 0.86, 0.78, 0.56, 1.0)
    end
    ui.text(214, 87, 0.78, p.dash_cd <= 0.0 and tr("hud.dash_ready") or tr("hud.dash_cd"),
            p.dash_cd <= 0.0 and 0.55 or 0.5, p.dash_cd <= 0.0 and 0.9 or 0.55, p.dash_cd <= 0.0 and 0.78 or 0.65, 1.0)
    -- Dash cooldown pip line.
    ui.rect(40, 108, 272, 4, 0.08, 0.10, 0.16, 0.9)
    local dash_frac = 1.0 - mathx.clamp(p.dash_cd / DASH_CD, 0.0, 1.0)
    ui.rect(40, 108, 272 * dash_frac, 4, 0.42, 0.82, 1.0, 0.95)

    -- ---- top-center wave / boss ----
    local wave = WAVES[state.wave or 1]
    local wave_txt = tf("hud.wave", math.max(1, state.wave or 1), #WAVES, wave and tr(wave.name) or "")
    ui.text_center(20, 1.02, wave_txt, 0.80, 0.88, 0.98, 1.0)
    ui.text_center(43, 0.82, tf("hud.foes_time", state.enemies_alive, state.game_time or 0.0),
                   0.62, 0.76, 0.88, 0.95)
    if state.boss and state.boss.alive then
        local b = state.boss
        local bw = 560
        local bx = (w - bw) * 0.5
        ui.panel(bx - 18, 70, bw + 36, 58, 0.68, 0.04, 0.015, 0.035)
        ui.rect(bx - 18, 70, bw + 36, 2, 1.0, 0.34, 0.62, 0.9)
        ui.text_center(75, 0.98, b.phase == 2 and tr("hud.boss_p2") or tr("hud.boss"),
                       b.phase == 2 and 1.0 or 0.95, b.phase == 2 and 0.5 or 0.78, b.phase == 2 and 0.72 or 0.62, 1.0)
        ui.bar(bx, 100, bw, 14, b.hp / b.max_hp, 1.0, 0.34, 0.56, 0.10, 0.05, 0.09)
        if b.state == "windup" then
            local prog = 1.0 - mathx.clamp(b.timer / math.max(0.01, b.windup_max), 0.0, 1.0)
            ui.bar(bx, 116, bw, 4, prog, 1.0, 0.72, 0.36)
        end
    end

    -- ---- top-right score / combo (sits below the utility buttons) ----
    local sp_y = 60
    ui.panel(w - 300, sp_y, 276, 102, 0.58, 0.02, 0.028, 0.06)
    ui.rect(w - 300, sp_y, 276, 2, 1.0, 0.78, 0.35, 0.85)
    ui.text_right(w - 40, sp_y + 8, 0.78, tr("hud.score"), 0.66, 0.78, 0.9, 1.0)
    ui.text_right(w - 40, sp_y + 28, 1.55, string.format("%06d", state.score or 0), 0.98, 0.95, 0.82, 1.0)
    if state.combo > 1 then
        local rank = combo_rank(state.combo)
        local ccol = state.combo >= 14 and GOLD_COL or (state.combo >= 7 and { 1.0, 0.72, 0.45 } or { 0.72, 0.92, 1.0 })
        local pulse = 1.0 + 0.05 * math.sin(vtime * 12.0)
        ui.text_right(w - 100, sp_y + 56, 1.05 * pulse, tf("hud.combo", state.combo), ccol[1], ccol[2], ccol[3], 1.0)
        ui.text_right(w - 40, sp_y + 54, 1.48, rank, ccol[1], ccol[2], ccol[3], 0.95)
        local cf = mathx.clamp(state.combo_timer / 2.5, 0.0, 1.0)
        ui.rect(w - 300 + 260 * (1.0 - cf), sp_y + 94, 260 * cf, 4, ccol[1], ccol[2], ccol[3], 0.9)
    else
        ui.text_right(w - 40, sp_y + 62, 0.82, tr("hud.combo_hint"), 0.55, 0.68, 0.8, 0.9)
    end

    -- ---- banner ----
    if state.banner then
        local b = state.banner
        local k = b.t / b.life
        local alpha = mathx.clamp(k * 6.0, 0.0, 1.0) * mathx.clamp((1.0 - k) * 3.5, 0.0, 1.0)
        local slide = (1.0 - mathx.ease_out(math.min(1.0, k * 4.0))) * 30.0
        local by = 162 - slide
        ui.rect(0, by - 14, w, 104, 0.01, 0.012, 0.03, 0.55 * alpha)
        ui.rect(0, by - 14, w, 2, b.color[1], b.color[2], b.color[3], 0.85 * alpha)
        ui.rect(0, by + 88, w, 2, b.color[1], b.color[2], b.color[3], 0.85 * alpha)
        ui.text_center(by + 4, 2.15, b.title, 0.95 * alpha + 0.05, 0.97 * alpha + 0.03, 1.0, 1.0)
        ui.text_center(by + 50, 1.02, b.sub, b.color[1], b.color[2], b.color[3], alpha)
    end

    -- ---- controls footer ----
    if state.mode == "playing" then
        ui.rect(0, h - 36, w, 36, 0.0, 0.0, 0.02, 0.62)
        ui.rect(0, h - 36, w, 1, 0.30, 0.62, 0.85, 0.55)
        ui.text(24, h - 27, 0.88,
                tr("hud.controls"),
                0.70, 0.82, 0.94, 0.95)
        ui.text_right(w - 24, h - 27, 0.84,
                      tf("hud.footer_stats", state.kills or 0, state.max_combo or 0),
                      0.72, 0.80, 0.90, 0.9)
    end

    -- ---- pause overlay ----
    if state.paused and state.mode == "playing" then
        ui.rect(0, 0, w, h, 0.01, 0.012, 0.03, 0.72)
        ui.center_panel(tr("pause.title"), {
            tr("pause.line1"),
            tr("pause.line2"),
            tr("pause.line3"),
        }, { w = 640, h = 220 })
        local pwbx, pwby = (w - 640) * 0.5, (h - 220) * 0.5
        if not state.is_web then
            i18n.draw_toggle_button(pwbx + (640 - 140) * 0.5, pwby + 168, 140, 28, { scale = 0.86 })
        end
    end


    -- ---- victory / defeat cards ----
    if state.mode == "victory" or state.mode == "defeat" then
        local win = state.mode == "victory"
        local fade = mathx.clamp((state.end_timer or 0.0) / 0.45, 0.0, 1.0)
        ui.rect(0, 0, w, h, 0.008, 0.010, 0.026, 0.72 * fade)
        local bw, bh = 640, 330
        local bx, by = (w - bw) * 0.5, (h - bh) * 0.5
        ui.panel(bx, by, bw, bh, 0.92 * fade, 0.02, 0.028, 0.06)
        local ac = win and GOLD_COL or CRIMSON_COL
        ui.rect(bx, by, bw, 3, ac[1], ac[2], ac[3], 0.95 * fade)
        ui.rect(bx, by + bh - 3, bw, 3, ac[1], ac[2], ac[3], 0.5 * fade)
        ui.text_center(by + 26, 0.76, win and tr("result.win_title") or tr("result.lose_title"), ac[1], ac[2], ac[3], fade)
        if win then
            local rank = state.rank or "C"
            local rcol = rank == "S" and GOLD_COL or (rank == "A" and { 0.62, 0.92, 1.0 } or { 0.82, 0.88, 0.96 })
            ui.text_center(by + 56, 3.6, rank, rcol[1], rcol[2], rcol[3], fade)
            local rank_label = rank == "S" and tr("result.rank_s") or (rank == "A" and tr("result.rank_a") or (rank == "B" and tr("result.rank_b") or tr("result.rank_c")))
            ui.text_center(by + 152, 0.86, tr("result.rank_line", { label = rank_label }),
                           rcol[1], rcol[2], rcol[3], fade)
        else
            ui.text_center(by + 86, 2.0, tr("result.lose_verdict"), 1.0, 0.42, 0.46, fade)
        end
        local p = state.player
        local stats_y = by + (win and 196 or 152)
        local col1, col2 = bx + 60, bx + bw * 0.5 + 10
        local lines1 = {
            tf("result.stat_score", state.score or 0),
            tf("result.stat_combo", state.max_combo or 0),
            tf("result.stat_kills", state.kills or 0, 19),
        }
        local lines2 = {
            tf("result.stat_time", state.game_time or 0.0),
            tf("result.stat_vital", math.max(0, math.floor(p.hp)), p.max_hp),
            tf("result.stat_damage", math.floor(p.damage_taken or 0.0)),
        }
        for i = 1, 3 do
            ui.text(col1, stats_y + (i - 1) * 30, 0.88, lines1[i], 0.82, 0.90, 0.98, fade)
            ui.text(col2, stats_y + (i - 1) * 30, 0.88, lines2[i], 0.82, 0.90, 0.98, fade)
        end
        local blink = 0.7 + 0.3 * math.sin(vtime * 5.5)
        if state.end_timer > 0.55 then
            ui.text_center(by + bh - 50, 0.92, tr("result.again"),
                           0.90, 0.94, 1.0, blink * fade)
        end
    end
end

local function draw_title_canvas()
    -- Browser players see the HTML title overlay; native SDL builds get this canvas card.
    if state.is_web then return end
    local w, h = ui.W, ui.H
    ui.rect(0, 0, w, h, 0.01, 0.012, 0.032, 0.30)
    ui.center_panel(tr("title.name"), {
        tr("title.tagline"),
        tr("title.line1"),
        tr("title.line2"),
    }, { w = 640, h = 230 })
end

local function update_cursor(inp)
    if state.autoplay then
        state.cursor_wx, state.cursor_wz = nil, nil
        return
    end
    local w, h = moonlite.viewport()
    w = (w and w > 0) and w or 1280
    h = (h and h > 0) and h or 720
    local mx, my = inp.mouse_x or 0.5, inp.mouse_y or 0.5
    local wx, wz = screen_to_ground(mx, my, state.cam, w, h)
    if wx and wz then
        state.cursor_wx, state.cursor_wz = wx, wz
        state.aim_x, state.aim_z = wx, wz
    end
end

local function render_world(dt, in_title)
    update_camera(dt, in_title)
    local p = state.player
    moonlite.set_listener(p.x, 1.4, p.z, 0.0, 0.0, -1.0)
    update_decor(dt)
    update_player_visuals(dt)
    update_enemy_visuals(dt)
    update_entity_visuals(dt)
    fx.update(dt)
    update_post_fx(dt)
end

function M.on_init()
    i18n.setup(locales)
    test.init("action")
    state = {
        autoplay = input.autoplay(),
        is_web = moonlite.dev_flag("web") == "1",
        mode = "title",
        paused = false,
        muted = false,
        rng = 20261216,
        time = 0.0,
        visual_time = 0.0,
        game_time = 0.0,
        score = 0,
        kills = 0,
        combo = 0,
        combo_timer = 0.0,
        max_combo = 0,
        wave = 0,
        enemies = {},
        enemies_alive = 0,
        freeze = 0.0,
        slowmo = 0.0,
        shake = 0.0,
        zoom = 0.0,
        chroma = nil,
        shock_strength = nil,
        banner = nil,
        end_timer = 0.0,
        ember_timer = 0.0,
        start_requested = false,
        restart_requested = false,
        cam = { x = 2.0, y = 9.4, z = 11.8, tx = 2.2, ty = 1.3, tz = -0.8, fov = 1.04719755, fx = 0.0, fz = 4.2 },
        player = {},
    }
    test.started = true
    gfx.setup({
        clear = { 0.006, 0.008, 0.021 },
        dir = { 0.32, -1.0, 0.24 },
        dir_color = { 0.44, 0.58, 0.98 },
        dir_intensity = 0.68,
        exposure = 0.98,
        bloom = 0.42,
        ssr = 0.24,
        ibl = 0.55,
    })
    build_world()
    init_pools()
    reset_player()
    state.player.x, state.player.z = 0.0, 4.2
    state.player.yaw = math.pi
    state.visual_time = 0.0
    -- Prime the camera so the first frame's cursor ray is valid.
    update_camera(0.0, true)
    -- In headless autoplay mode begin the run on the first in-tick frame.
    if state.autoplay then
        state.start_requested = true
    end
    return true
end

function M.on_update(dt)
    local inp = input.poll()
    local raw = math.min(math.max(dt, 0.0), 0.05)
    state.visual_time += raw
    state.time = state.visual_time

    gfx.update()
    gfx.begin()

    -- External web hooks / request flags (safe because they are consumed inside the frame).
    if state.start_requested or state.restart_requested then
        state.start_requested = false
        state.restart_requested = false
        start_run()
    end

    if state.mode == "title" then
        if not state.autoplay and not state.is_web and (input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP)) then
            start_run()
        end
    end

    if state.mode == "title" then
        local p = state.player
        p.x, p.z = 0.0, 4.2
        p.yaw = math.pi + math.sin(state.visual_time * 0.45) * 0.55
        p.attack = nil
        p.ult_time = 0.0
        p.dash_time = 0.0
        p.invuln = 0.0
        p.flash = 0.0
        p.force = 0.0
        state.enemies = {}
        render_world(raw, true)
        gfx.commit()
        ui.begin(inp)
        draw_title_canvas()
        if state.autoplay then test.watchdog(WATCHDOG_SECONDS) end
        return
    end

    if state.mode == "playing" and input.pressed(inp, input.UI) and not state.autoplay then
        state.paused = not state.paused
    end

    if state.paused and state.mode == "playing" then
        update_camera(0.0, false)
        update_player_visuals(0.0)
        update_enemy_visuals(0.0)
        update_entity_visuals(0.0)
        update_decor(0.0)
        fx.update(0.0)
        gfx.commit()
        ui.begin(inp)
        draw_hud(inp)
        fx.draw_popups(ui, state.cam)
        if state.autoplay then test.watchdog(WATCHDOG_SECONDS) end
        return
    end

    if (state.mode == "victory" or state.mode == "defeat") and state.end_timer > 0.6 then
        if input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP) then
            state.restart_requested = true
        end
    end

    update_cursor(inp)

    -- Simulation timestep with slow-motion and freeze frames.
    local sim_dt = raw
    if state.slowmo > 0.0 then
        state.slowmo = math.max(0.0, state.slowmo - raw)
        sim_dt = sim_dt * 0.24
    end
    if state.freeze > 0.0 then
        state.freeze = math.max(0.0, state.freeze - raw)
        sim_dt = 0.0
    end

    if state.mode == "playing" and sim_dt > 0.0 then
        update_player(inp, sim_dt)
        if state.mode == "playing" then
            update_enemies(sim_dt)
            update_projectiles(sim_dt)
            update_pickups(sim_dt)
        end
    end
    update_flow(raw)

    render_world(raw, false)
    gfx.commit()
    ui.begin(inp)
    draw_hud(inp)
    fx.draw_popups(ui, state.cam)
    if state.autoplay then test.watchdog(WATCHDOG_SECONDS) end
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
    end
    return state.paused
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
