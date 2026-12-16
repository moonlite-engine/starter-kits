-- ROGUELIKE starter-kit: "EMBERDEEP" (烬渊)
--
-- A top-down roguelike descent through a procedurally generated crystal vault. Every run rolls a
-- fresh room map per depth: fight through sealed rooms, stack boons into a build, shop, rest,
-- break the depth boss and step into the sigil to descend. Death ends the run and reshuffles
-- the vault; each cleared depth leaves a permanent Legacy mark.
--
-- Controls: WASD move · Mouse aim · LMB fire (hold) · RMB nova · SPACE dash (i-frames)
--           B cataclysm (full ember) · TAB pause · L language
-- Web hooks: M.web_start / web_restart / web_toggle_pause / web_toggle_mute / web_set_locale.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")
local i18n = require("common/i18n")
local D = require("kits/roguelike/data")
local Map = require("kits/roguelike/map")
local locales = require("kits/roguelike/locales")
local fx = require("kits/roguelike/fx")

local tr = i18n.t
local tf = i18n.format

local M = {}

local ROOM_HALF = 10.0
local WALL_T = 0.9
local WALL_H = 2.3
local FLOOR_Y = 0.14
local PLAYER_RADIUS = 0.42
local BASE_SPEED = 8.6
local DASH_SPEED = 30.0
local DASH_TIME = 0.17
local DASH_CD = 0.85
local DASH_IFRAMES = 0.30
local BOLT_SPEED = 30.0
local BOLT_LIFE = 0.58
local BOLT_RADIUS = 0.24
local BASE_FIRE_INTERVAL = 0.125
local BASE_BOLT_DAMAGE = 10.0
local NOVA_CD = 5.0
local NOVA_RADIUS = 4.4
local NOVA_DAMAGE = 42.0
local ULT_MAX = 100.0
local BOLT_MAX = 44
local ORB_MAX = 56
local PICKUP_MAX = 36
local WATCHDOG_SECONDS = 170.0

local SIDE = {
    n = { x = 0.0, z = -(ROOM_HALF + WALL_T * 0.5), ax = "x", sign = -1.0 },
    s = { x = 0.0, z = (ROOM_HALF + WALL_T * 0.5), ax = "x", sign = 1.0 },
    e = { x = (ROOM_HALF + WALL_T * 0.5), z = 0.0, ax = "z", sign = 1.0 },
    w = { x = -(ROOM_HALF + WALL_T * 0.5), z = 0.0, ax = "z", sign = -1.0 },
}
local SIDE_ORDER = { "n", "e", "s", "w" }

local state = {}

-- ---------------------------------------------------------------------------------------------
-- deterministic rng
-- ---------------------------------------------------------------------------------------------

local function rnd()
    state.rng = (state.rng * 1664525 + 1013904223) % 4294967296
    return state.rng / 4294967296
end

local function rnd_int(n)
    return 1 + math.floor(rnd() * n)
end

local function rnd_range(a, b)
    return a + (b - a) * rnd()
end

local function hash01(n)
    local v = math.sin(n * 12.9898 + 4.1414) * 43758.5453
    return v - math.floor(v)
end

local function yaw_quat(yaw)
    return 0.0, math.sin(yaw * 0.5), 0.0, math.cos(yaw * 0.5)
end

local function set_mat(box, r, g, b, rough, metal, em, alpha)
    moonlite.set_material(box.e, r, g, b, rough or 0.35, metal or 0.05,
                          r * em, g * em, b * em, alpha or 1.0)
end

local function scale_box(box, sx, sy, sz)
    if box._vx == sx and box._vy == sy and box._vz == sz then
        return
    end
    if pcall(moonlite.set_scale, box.e, sx, sy, sz) then
        box._vx, box._vy, box._vz = sx, sy, sz
    end
end

local function col_mul(c, k)
    return { c[1] * k, c[2] * k, c[3] * k }
end

local function col_lerp(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local function clamp_room(o, r)
    local lim = ROOM_HALF - r
    if o.x < -lim then o.x = -lim elseif o.x > lim then o.x = lim end
    if o.z < -lim then o.z = -lim elseif o.z > lim then o.z = lim end
end

-- ---------------------------------------------------------------------------------------------
-- derived combat stats from the owned boons
-- ---------------------------------------------------------------------------------------------

local function lvl(id)
    return state.boons[id] or 0
end

local function recompute_stats()
    local s = state.stats
    local legacy = state.legacy or 0
    s.max_hp = math.max(30, 100 + legacy * D.LEGACY_HP + (state.bonus_hp or 0) - 18 * lvl("glass"))
    s.damage_mul = 1.0 + 0.12 * lvl("might") + 0.35 * lvl("glass") + legacy * D.LEGACY_DAMAGE
    s.bolts = 1 + lvl("multishot")
    s.bolt_mul = 1.0 - 0.05 * lvl("multishot")
    s.pierce = lvl("pierce")
    s.ricochet = lvl("ricochet")
    s.chain = lvl("chain")
    s.burn = lvl("burn")
    s.chill = lvl("chill")
    s.orbit = lvl("orbit")
    s.dash_nova = lvl("dashnova")
    s.volatile = lvl("volatile")
    s.vamp = lvl("vamp")
    s.speed_mul = 1.0 + 0.15 * lvl("swift")
    s.dash_cd = DASH_CD * (0.78 ^ lvl("swift"))
    s.nova_cd = NOVA_CD * (0.68 ^ lvl("nova"))
    s.nova_radius = NOVA_RADIUS * (1.0 + 0.25 * lvl("nova"))
    s.crit = 0.05 + 0.15 * lvl("crit")
    s.crit_mul = 2.0 + 0.2 * lvl("crit")
    s.gold_mul = 1.0 + 0.35 * lvl("greed")
    s.magnet = 2.6 * (1.0 + 0.8 * lvl("greed"))
    s.ward_max = lvl("ward")
    s.ward_cd = lvl("ward") >= 2 and 10.0 or 14.0
    s.fire_interval = BASE_FIRE_INTERVAL * (0.86 ^ lvl("ember"))
    if state.player then
        local p = state.player
        p.max_hp = s.max_hp
        if p.hp > p.max_hp then
            p.hp = p.max_hp
        end
        p.ward_max = s.ward_max
        if p.ward > p.ward_max then
            p.ward = p.ward_max
        end
    end
end

local function boon_total()
    local n = 0
    for _, v in pairs(state.boons) do
        n += v
    end
    return n
end

-- ---------------------------------------------------------------------------------------------
-- room geometry (rebuilt on every room change)
-- ---------------------------------------------------------------------------------------------

local function destroy_room_boxes()
    for _, b in ipairs(state.room_boxes) do
        gfx.forget(b)
        pcall(moonlite.destroy, b.e)
    end
    state.room_boxes = {}
end

local function add_room_box(x, y, z, sx, sy, sz, r, g, b, opts)
    local box = gfx.box(x, y, z, sx, sy, sz, r, g, b, opts)
    state.room_boxes[#state.room_boxes + 1] = box
    return box
end

local function build_room(room)
    destroy_room_boxes()
    local T = state.theme
    local seed = room.gx * 7.13 + room.gy * 3.71 + state.seed * 0.001

    -- Void floor far below + the polished room slab.
    add_room_box(0.0, -1.6, 0.0, 64.0, 1.0, 64.0, T.clear[1] * 0.6, T.clear[2] * 0.6, T.clear[3] * 0.6,
                 { roughness = 0.7, metallic = 0.2, emissive = 0.02 })
    add_room_box(0.0, -0.02, 0.0, (ROOM_HALF + WALL_T) * 2.0, 0.32, (ROOM_HALF + WALL_T) * 2.0,
                 T.floor[1], T.floor[2], T.floor[3], { roughness = 0.30, metallic = 0.55, emissive = 0.10 })

    -- Inlaid rune grid.
    local line_c = col_mul(T.trim, 0.16)
    for i = -4, 4 do
        local t = i * 2.2
        add_room_box(t, FLOOR_Y + 0.006, 0.0, 0.05, 0.02, ROOM_HALF * 2.0, line_c[1], line_c[2], line_c[3],
                     { emissive = 0.9, roughness = 0.3 })
        add_room_box(0.0, FLOOR_Y + 0.006, t, ROOM_HALF * 2.0, 0.02, 0.05, line_c[1], line_c[2], line_c[3],
                     { emissive = 0.9, roughness = 0.3 })
    end

    -- Walls: the side nearest the camera stays low so the arena floor is never hidden.
    for _, side_name in ipairs(SIDE_ORDER) do
        local sd = SIDE[side_name]
        local h = side_name == "s" and 1.05 or WALL_H
        local has_door = room.doors[side_name] ~= nil
        local seg_len = has_door and (ROOM_HALF + WALL_T - D.DOOR_HALF) or (ROOM_HALF + WALL_T) * 2.0
        local seg_off = has_door and (D.DOOR_HALF + seg_len * 0.5) or 0.0
        for _, sgn in ipairs({ -1.0, 1.0 }) do
            if (not has_door) and sgn > 0 then
                break
            end
            local cx = sd.ax == "x" and sgn * seg_off or sd.x
            local cz = sd.ax == "z" and sgn * seg_off or sd.z
            local sx = sd.ax == "x" and seg_len or WALL_T
            local sz = sd.ax == "z" and seg_len or WALL_T
            add_room_box(cx, h * 0.5, cz, sx, h, sz, T.wall[1], T.wall[2], T.wall[3],
                         { roughness = 0.5, metallic = 0.35, emissive = 0.12 })
            local tc = T.trim
            local tsx = sd.ax == "x" and seg_len - 0.3 or 0.16
            local tsz = sd.ax == "z" and seg_len - 0.3 or 0.16
            add_room_box(cx, h + 0.03, cz, tsx, 0.06, tsz, tc[1], tc[2], tc[3],
                         { emissive = 0.85, roughness = 0.25 })
        end

        -- Crystal clusters growing out of the wall (kept clear of the door opening).
        for i = 1, 3 do
            local t = (hash01(seed + i * 3.3 + sd.x) - 0.5) * 2.0 * (ROOM_HALF - 1.6)
            if has_door and math.abs(t) < D.DOOR_HALF + 1.4 then
                t = (t < 0 and -1 or 1) * (D.DOOR_HALF + 1.6 + hash01(seed + i) * 2.0)
            end
            local inward = -sd.sign * (WALL_T * 0.5 + 0.22)
            local cx = sd.ax == "x" and t or (sd.x + inward)
            local cz = sd.ax == "z" and t or (sd.z + inward)
            local c = (i % 2 == 0) and T.crystal or T.crystal_b
            local s = 0.34 + hash01(seed + i * 5.1) * 0.30
            local tall = s * (2.2 + hash01(seed + i * 1.7) * 1.4)
            add_room_box(cx, FLOOR_Y + tall * 0.5, cz, s, tall, s, c[1] * 0.5, c[2] * 0.5, c[3] * 0.5,
                         { emissive = 0.95, roughness = 0.18, metallic = 0.2,
                           yaw = hash01(seed + i * 2.2) * 3.14 })
            local s2 = s * 0.62
            local tall2 = s2 * 1.9
            add_room_box(cx + (sd.ax == "z" and inward * 0.6 or 0.3), FLOOR_Y + tall2 * 0.5,
                         cz + (sd.ax == "x" and inward * 0.6 or 0.3),
                         s2, tall2, s2, c[1] * 0.4, c[2] * 0.4, c[3] * 0.4,
                         { emissive = 0.8, roughness = 0.2, yaw = hash01(seed + i) * 3.14 })
        end
    end

    -- Corner braziers.
    state.braziers = {}
    for i, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
        local bx, bz = c[1] * (ROOM_HALF - 0.7), c[2] * (ROOM_HALF - 0.7)
        add_room_box(bx, 0.55, bz, 0.7, 1.1, 0.7, T.wall[1] * 1.3, T.wall[2] * 1.3, T.wall[3] * 1.3,
                     { roughness = 0.45, metallic = 0.4, emissive = 0.12 })
        local flame = add_room_box(bx, 1.30, bz, 0.26, 0.34, 0.26, T.trim[1], T.trim[2] * 0.86, T.trim[3] * 0.7,
                                   { emissive = 1.5, roughness = 0.2, yaw = 0.785 })
        state.braziers[i] = { x = bx, z = bz, box = flame, phase = i * 1.7 }
    end

    -- Pillars from the room's layout pattern.
    state.pillars = {}
    local pattern = D.PATTERNS[room.pattern] or {}
    for i, pp in ipairs(pattern) do
        local px, pz = pp[1], pp[2]
        local c = (i % 2 == 0) and T.crystal or T.crystal_b
        add_room_box(px, 0.34, pz, 1.5, 0.42, 1.5, T.wall[1] * 1.2, T.wall[2] * 1.2, T.wall[3] * 1.2,
                     { roughness = 0.45, metallic = 0.45, emissive = 0.12 })
        add_room_box(px, 1.35, pz, 0.86, 1.9, 0.86, c[1] * 0.42, c[2] * 0.42, c[3] * 0.42,
                     { emissive = 0.85, roughness = 0.16, metallic = 0.25, yaw = math.pi * 0.25 + i })
        add_room_box(px + 0.42, 0.72, pz - 0.36, 0.36, 0.7, 0.36, c[1] * 0.5, c[2] * 0.5, c[3] * 0.5,
                     { emissive = 0.9, roughness = 0.18, yaw = i * 0.9 })
        state.pillars[#state.pillars + 1] = { x = px, z = pz, r = D.PILLAR_RADIUS, color = c }
    end

    -- Ember vents (deeper floors only).
    state.vents = {}
    if state.depth >= 2 and room.type ~= "start" and room.type ~= "rest" and room.type ~= "shop" then
        local count = 2 + rnd_int(3)
        for i = 1, count do
            local vx, vz = 0.0, 0.0
            for _try = 1, 12 do
                vx = rnd_range(-7.2, 7.2)
                vz = rnd_range(-7.2, 7.2)
                local ok = mathx.len2(vx, vz) > 2.6
                for _, pl in ipairs(state.pillars) do
                    if mathx.dist2(vx, vz, pl.x, pl.z) < 2.2 then
                        ok = false
                    end
                end
                for _, v in ipairs(state.vents) do
                    if mathx.dist2(vx, vz, v.x, v.z) < 3.4 then
                        ok = false
                    end
                end
                if ok then
                    break
                end
                vx, vz = 0.0, 0.0
            end
            if vx ~= 0.0 or vz ~= 0.0 then
                local plate = add_room_box(vx, FLOOR_Y + 0.03, vz, 1.5, 0.06, 1.5, 0.10, 0.07, 0.07,
                                           { emissive = 0.4, roughness = 0.4, metallic = 0.5 })
                local core = add_room_box(vx, FLOOR_Y + 0.07, vz, 0.7, 0.07, 0.7, 1.0, 0.42, 0.14,
                                          { emissive = 1.2, roughness = 0.25 })
                state.vents[#state.vents + 1] = {
                    x = vx, z = vz, t = rnd_range(0.0, D.VENT.cycle), plate = plate, core = core,
                    hit = false,
                }
            end
        end
    end

    gfx.setup({
        clear = T.clear,
        dir = T.dir,
        dir_color = T.dir_color,
        dir_intensity = T.dir_intensity,
        exposure = T.exposure,
        bloom = T.bloom,
        ssr = T.ssr,
        ibl = T.ibl,
    })
end

-- ---------------------------------------------------------------------------------------------
-- persistent pools (enemies, bolts, orbs, pickups, doors, altar ...)
-- ---------------------------------------------------------------------------------------------

local EXTRA_STYLE = {
    mite = { 0.20, 0.14, 0.56, 0.0, 0.10, 0.34 },
    spitter = { 0.26, 0.26, 0.74, 0.0, 0.12, 0.52 },
    charger = { 0.92, 0.20, 0.28, 0.0, 0.16, 0.48 },
    bomber = { 0.58, 0.58, 0.58, 0.0, 0.52, 0.0 },
    warden = { 0.56, 1.10, 0.14, 0.0, 0.10, 0.56 },
    shade = { 0.20, 0.80, 0.20, 0.0, 0.72, 0.0 },
}

local function init_pools()
    state.pools = {}
    for kind, def in pairs(D.ENEMIES) do
        local count = D.ENEMY_POOL[kind] or 4
        local pool = { def = def, bodies = {}, cores = {}, extras = {}, free = {} }
        local s = def.size
        local es = EXTRA_STYLE[kind] or { 0.3, 0.3, 0.3, 0.0, 0.2, 0.3 }
        for i = 1, count do
            pool.bodies[i] = gfx.box(0.0, -80.0, 0.0, 0.92 * s, 1.0 * s, 0.92 * s,
                                     def.color[1] * 0.5, def.color[2] * 0.5, def.color[3] * 0.5,
                                     { emissive = 0.55, roughness = 0.36, metallic = 0.25 })
            pool.cores[i] = gfx.box(0.0, -80.0, 0.0, 0.40 * s, 0.40 * s, 0.40 * s,
                                    def.core[1], def.core[2], def.core[3],
                                    { emissive = 2.0, roughness = 0.2 })
            pool.extras[i] = gfx.box(0.0, -80.0, 0.0, es[1] * s, es[2] * s, es[3] * s,
                                     def.color[1] * 0.75, def.color[2] * 0.75, def.color[3] * 0.75,
                                     { emissive = 0.85, roughness = 0.3, metallic = 0.35 })
            pool.free[#pool.free + 1] = i
        end
        state.pools[kind] = pool
    end

    -- Boss body parts (re-tinted per depth).
    state.boss_parts = {
        body = gfx.box(0.0, -80.0, 0.0, 1.0, 1.0, 1.0, 0.5, 0.2, 0.1, { emissive = 0.6, roughness = 0.3, metallic = 0.4 }),
        core = gfx.box(0.0, -80.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.9, 0.5, { emissive = 2.2, roughness = 0.2 }),
        crown = gfx.box(0.0, -80.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.8, 0.3, { emissive = 1.4, roughness = 0.2 }),
        blade_a = gfx.box(0.0, -80.0, 0.0, 1.0, 0.16, 0.24, 1.0, 0.5, 0.3, { emissive = 1.9, roughness = 0.2 }),
        blade_b = gfx.box(0.0, -80.0, 0.0, 1.0, 0.16, 0.24, 1.0, 0.7, 0.5, { emissive = 1.9, roughness = 0.2 }),
    }
    state.boss_beams = {}
    for i = 1, 4 do
        state.boss_beams[i] = gfx.box(0.0, -80.0, 0.0, 1.0, 0.5, 1.0, 1.0, 0.4, 0.5,
                                      { emissive = 2.4, roughness = 0.2, alpha = 0.9 })
    end

    state.bolts = {}
    state.bolt_free = {}
    for i = 1, BOLT_MAX do
        local head = gfx.box(0.0, -80.0, 0.0, 0.22, 0.22, 0.52, 1.0, 0.72, 0.30,
                             { emissive = 1.9, roughness = 0.2 })
        local tail = gfx.box(0.0, -80.0, 0.0, 0.12, 0.12, 1.0, 1.0, 0.46, 0.16,
                             { emissive = 1.2, roughness = 0.25, alpha = 0.75 })
        state.bolts[i] = {
            alive = false, x = 0.0, z = 0.0, vx = 0.0, vz = 0.0, life = 0.0, dmg = 0.0, crit = false,
            pierce = 0, bounce = 0, hits = {}, head = head, tail = tail,
        }
        state.bolt_free[#state.bolt_free + 1] = i
    end

    state.orbs = {}
    state.orb_free = {}
    for i = 1, ORB_MAX do
        local box = gfx.box(0.0, -80.0, 0.0, 0.34, 0.34, 0.34, 1.0, 0.36, 0.52,
                            { emissive = 2.4, roughness = 0.2 })
        state.orbs[i] = { alive = false, x = 0.0, z = 0.0, vx = 0.0, vz = 0.0, life = 0.0,
                          damage = 0.0, radius = 0.30, box = box, phase = i * 0.7, spin = 0.0 }
        state.orb_free[#state.orb_free + 1] = i
    end

    state.pickups = {}
    state.pickup_free = {}
    for i = 1, PICKUP_MAX do
        local box = gfx.box(0.0, -80.0, 0.0, 0.26, 0.26, 0.26, 1.0, 0.82, 0.30,
                            { emissive = 2.0, roughness = 0.2 })
        state.pickups[i] = { alive = false, kind = "gold", x = 0.0, z = 0.0, vx = 0.0, vz = 0.0,
                             t = 0.0, value = 0.0, box = box }
        state.pickup_free[#state.pickup_free + 1] = i
    end

    state.wisps = {}
    for i = 1, 4 do
        state.wisps[i] = gfx.box(0.0, -80.0, 0.0, 0.30, 0.30, 0.74, 0.96, 0.62, 1.0,
                                 { emissive = 2.2, roughness = 0.2 })
    end

    -- Door visuals: two posts, a rotating portal ring, a lock barrier and a floor plate.
    state.door_vis = {}
    for _, side_name in ipairs(SIDE_ORDER) do
        local dv = { posts = {}, ring = {} }
        for i = 1, 2 do
            dv.posts[i] = gfx.box(0.0, -80.0, 0.0, 0.42, 2.6, 0.42, 0.10, 0.10, 0.14,
                                  { emissive = 0.4, roughness = 0.35, metallic = 0.5 })
        end
        for i = 1, 8 do
            dv.ring[i] = gfx.box(0.0, -80.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.6, 0.3,
                                 { emissive = 2.0, roughness = 0.2 })
        end
        dv.barrier = gfx.box(0.0, -80.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.25, 0.30,
                             { emissive = 1.2, roughness = 0.3, alpha = 0.55 })
        dv.plate = gfx.box(0.0, -80.0, 0.0, 1.0, 0.05, 1.0, 1.0, 0.6, 0.3,
                           { emissive = 1.0, roughness = 0.3 })
        state.door_vis[side_name] = dv
    end

    -- Reward altar (boon / shop) and the descent sigil.
    state.altar = {
        base = gfx.box(0.0, -80.0, 0.0, 1.9, 0.34, 1.9, 0.12, 0.10, 0.16,
                       { emissive = 0.35, roughness = 0.4, metallic = 0.5 }),
        gems = {},
    }
    for i = 1, 3 do
        state.altar.gems[i] = gfx.box(0.0, -80.0, 0.0, 0.34, 0.62, 0.34, 1.0, 0.8, 0.4,
                                      { emissive = 2.2, roughness = 0.2 })
    end
    state.sigil = {}
    for i = 1, 14 do
        state.sigil[i] = gfx.box(0.0, -80.0, 0.0, 1.0, 0.07, 1.0, 1.0, 0.4, 0.7,
                                 { emissive = 2.0, roughness = 0.2 })
    end

    -- Decorative floor rune rings (always present).
    state.rune_rings = {}
    for i = 1, 16 do
        local inner = i > 8
        state.rune_rings[i] = gfx.box(0.0, -80.0, 0.0, 1.0, 0.04, 1.0, 1.0, 0.6, 0.3,
                                      { emissive = 0.9, roughness = 0.3 })
        state.rune_rings[i]._inner = inner
    end

    fx.init()
    fx.reset()
end

-- ============================ forward declarations ============================

local start_run, enter_room, build_depth, begin_transition, finish_run, on_room_cleared
local damage_enemy, kill_enemy, spawn_enemy, spawn_orb, spawn_pickup, spawn_bolt, queue_spawn
local player_hurt, add_shake, add_chroma, trigger_shockwave, set_banner, sfx
local open_choice, close_choice, open_shop, close_shop, apply_boon, roll_boon_options
local update_boss, update_player, update_enemies, update_bolts, update_orbs, update_pickups
local update_vents, update_wisps, update_room_flow, update_transition, autopilot, update_reward
local queue_wave, count_threats, emit_state

-- ============================ audio hooks / post fx / banner ============================

sfx = function(name)
    if state.is_web then
        moonlite.log("[sfx] " .. tostring(name))
    end
end

-- Debug trace (opt-in with --dev-flag debugkit=1).
local debug_on = moonlite.dev_flag("debugkit") == "1"
local function dbg(msg)
    if debug_on then
        moonlite.log("[dbg] " .. tostring(msg))
    end
end

add_chroma = function(v)
    if v > (state.chroma or 0.0) then
        state.chroma = v
    end
end

add_shake = function(v)
    if v > (state.shake or 0.0) then
        state.shake = v
    end
end

trigger_shockwave = function(radius, strength)
    if strength > (state.shock_strength or 0.0) then
        state.shock_strength = strength
        state.shock_radius = radius
    end
end

local function update_post_fx(dt)
    if (state.chroma or 0.0) > 0.001 then
        state.chroma = math.max(0.0, state.chroma - dt * 2.8)
        moonlite.set_chromatic(state.chroma)
    elseif state.chroma then
        state.chroma = nil
        moonlite.set_chromatic(0.0)
    end
    if (state.shock_strength or 0.0) > 0.001 then
        state.shock_strength = math.max(0.0, state.shock_strength - dt * 3.2)
        local r = (state.shock_radius or 0.5) * (0.65 + (1.0 - state.shock_strength) * 0.4)
        moonlite.set_shockwave_fx(0.5, 0.5, r, state.shock_strength)
    elseif state.shock_strength then
        state.shock_strength = nil
        moonlite.set_shockwave_fx(0.5, 0.5, 0.0, 0.0)
    end
end

set_banner = function(title, sub, color, life)
    state.banner = {
        title = title, sub = sub,
        color = { color[1], color[2], color[3] },
        t = 0.0, life = life or 2.2,
    }
end

local CAM_H = 16.4
local CAM_BACK = 11.0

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
    local t = (0.90 - cam.y) / dy
    if t <= 0.0 then return nil end
    return cam.x + dx * t, cam.z + dz * t
end

local function update_camera(dt, force_title)
    local cam = state.cam
    local vtime = state.visual_time
    cam.fov = 1.04719755
    if state.mode == "title" or force_title then
        local a = vtime * 0.10
        cam.x = math.sin(a) * 2.4
        cam.y = 14.5 + math.sin(vtime * 0.25) * 0.5
        cam.z = 13.5 + math.cos(a) * 1.2
        cam.tx, cam.ty, cam.tz = 0.0, 0.5, -0.6
        cam.fx, cam.fz = 0.0, 0.0
        return
    end
    local p = state.player
    local aim_x = state.aim_x or p.x
    local aim_z = state.aim_z or p.z
    local bias_x = mathx.clamp((aim_x - p.x) * 0.10, -1.2, 1.2)
    local bias_z = mathx.clamp((aim_z - p.z) * 0.10, -1.2, 1.2)
    cam.fx = mathx.damp(cam.fx or p.x, p.x * 0.32 + bias_x, 5.0, dt)
    cam.fz = mathx.damp(cam.fz or p.z, p.z * 0.32 + bias_z, 5.0, dt)
    local zoom = state.zoom or 0.0
    state.zoom = mathx.damp(zoom, 0.0, 5.0, dt)
    local sh = state.shake or 0.0
    state.shake = math.max(0.0, sh - dt * (1.9 + sh * 3.2))
    local shx = math.sin(vtime * 73.0) * sh * 0.5 + math.sin(vtime * 41.0) * sh * 0.22
    local shz = math.cos(vtime * 67.0) * sh * 0.5
    cam.x = cam.fx + shx
    cam.y = CAM_H + zoom
    cam.z = cam.fz + CAM_BACK + zoom * 0.55 + shz
    cam.tx, cam.ty, cam.tz = cam.fx, 0.30, cam.fz + 0.5
end

-- ============================ boons ============================

apply_boon = function(id)
    local def = D.BOON_BY_ID[id]
    if not def then
        return false
    end
    local cur = state.boons[id] or 0
    if cur >= def.max then
        return false
    end
    state.boons[id] = cur + 1
    local known = false
    for _, bid in ipairs(state.boon_list) do
        if bid == id then
            known = true
        end
    end
    if not known then
        state.boon_list[#state.boon_list + 1] = id
    end
    recompute_stats()
    local p = state.player
    fx.add_ring(p.x, p.z, 0.6, 4.2, def.color, { life = 0.5, thick = 0.30, em = 2.2 })
    gfx.emit(p.x, 1.2, p.z, 26, def.color[1], def.color[2], def.color[3], 1.5, 6.0, 0.16, 0.9)
    sfx("boon")
    return true
end

roll_boon_options = function(count, rare)
    local pool = {}
    for _, b in ipairs(D.BOONS) do
        if (state.boons[b.id] or 0) < b.max then
            pool[#pool + 1] = b
        end
    end
    local out = {}
    local guard = 0
    while #out < count and #pool > 0 and guard < 200 do
        guard += 1
        local total = 0
        for _, b in ipairs(pool) do
            local w = D.RARITY_WEIGHT[b.rarity]
            if rare and b.rarity >= 2 then
                w *= 3.2
            end
            total += w
        end
        local roll = rnd() * total
        local pick_idx = 1
        for i, b in ipairs(pool) do
            local w = D.RARITY_WEIGHT[b.rarity]
            if rare and b.rarity >= 2 then
                w *= 3.2
            end
            roll -= w
            if roll <= 0.0 then
                pick_idx = i
                break
            end
        end
        out[#out + 1] = pool[pick_idx]
        table.remove(pool, pick_idx)
    end
    return out
end

local function spawn_portal()
    state.portal_pending = false
    state.reward = { kind = "portal", x = 0.0, z = 0.0, t = 0.0, taken = false }
    set_banner(tr("banner.depth_clear"), tr("banner.depth_clear_sub"), { 1.0, 0.40, 0.74 }, 2.6)
    sfx("depth")
end

open_choice = function(rare)
    local options = roll_boon_options(3, rare)
    if #options == 0 then
        -- Everything is maxed: fall back to a heal.
        local p = state.player
        p.hp = math.min(p.max_hp, p.hp + p.max_hp * 0.25)
        fx.add_popup(p.x, 1.8, p.z, "+" .. math.floor(p.max_hp * 0.25), { 0.4, 1.0, 0.6 }, 1.3)
        sfx("heal")
        if state.portal_pending then
            spawn_portal()
        end
        return
    end
    state.choice = { options = options, t = 0.0, rare = rare }
    state.mode = "choice"
    sfx("choice")
end

close_choice = function()
    state.choice = nil
    state.mode = "playing"
    if state.portal_pending then
        spawn_portal()
    end
end

open_shop = function()
    state.shop = {
        t = 0.0,
        items = {
            { kind = "heal", price = 34, sold = false },
            { kind = "maxhp", price = 48, sold = false },
            { kind = "boon", price = 60, sold = false },
        },
    }
    state.mode = "shop"
    sfx("shop")
end

close_shop = function()
    state.shop = nil
    state.mode = "playing"
    if state.reward then
        state.reward.taken = false
        state.reward.t = 0.0
    end
end

-- ============================ spawning ============================

local function free_position(min_player_dist, margin)
    local p = state.player
    for _try = 1, 40 do
        local x = rnd_range(-(ROOM_HALF - margin), ROOM_HALF - margin)
        local z = rnd_range(-(ROOM_HALF - margin), ROOM_HALF - margin)
        if mathx.dist2(x, z, p.x, p.z) >= min_player_dist and mathx.len2(x, z) > 2.2 then
            local ok = true
            for _, pl in ipairs(state.pillars) do
                if mathx.dist2(x, z, pl.x, pl.z) < pl.r + 1.1 then
                    ok = false
                end
            end
            for _, v in ipairs(state.vents or {}) do
                if mathx.dist2(x, z, v.x, v.z) < 1.6 then
                    ok = false
                end
            end
            if ok then
                return x, z
            end
        end
    end
    return rnd_range(-6.0, 6.0), rnd_range(-6.0, 6.0)
end

queue_spawn = function(kind, x, z, delay, elite)
    state.pending_spawns[#state.pending_spawns + 1] = {
        kind = kind, x = x, z = z, t = delay, elite = elite or false, total = delay,
    }
end

queue_wave = function(recipe)
    local n = 0
    for i, entry in ipairs(recipe) do
        local kind, count = entry[1], entry[2]
        for _ = 1, count do
            n += 1
            if kind == "boss" then
                queue_spawn("boss", 0.0, -4.0, 1.3, false)
            else
                local x, z = free_position(4.8, 2.2)
                queue_spawn(kind, x, z, 0.40 + n * 0.09, i == 1 and state.room.type == "elite")
            end
        end
    end
end

spawn_enemy = function(kind, x, z, elite)
    if kind == "boss" then
        local def = D.BOSSES[state.depth] or D.BOSSES[1]
        local e = {
            alive = true, kind = "boss", def = def, boss = true, elite = false,
            x = x, z = z, vx = 0.0, vz = 0.0, kx = 0.0, kz = 0.0,
            hp = def.hp, max_hp = def.hp, radius = def.radius, size = def.size, damage = def.damage,
            state = "intro", t = 1.3, cd = 0.0, flash = 0.0, burn_t = 0.0, burn_dps = 0.0,
            chill_t = 0.0, wisp_cd = 0.0, yaw = 0.0, phase = 1, pat = nil, idle_t = 0.6,
            pat_index = 0, strafe = 1.0, hit_done = false, dying = false, mass = 6.0,
        }
        state.enemies[#state.enemies + 1] = e
        state.boss = e
        local bp = state.boss_parts
        local s = def.size
        scale_box(bp.body, 1.5 * s, 1.55 * s, 1.5 * s)
        scale_box(bp.core, 0.62 * s, 0.62 * s, 0.62 * s)
        scale_box(bp.crown, 1.05 * s, 0.26 * s, 1.05 * s)
        scale_box(bp.blade_a, 3.4 * s, 0.18, 0.26)
        scale_box(bp.blade_b, 3.4 * s, 0.18, 0.26)
        set_mat(bp.body, def.color[1] * 0.5, def.color[2] * 0.5, def.color[3] * 0.5, 0.3, 0.45, 0.55, 1.0)
        set_mat(bp.core, def.core[1], def.core[2], def.core[3], 0.2, 0.05, 2.2, 1.0)
        set_mat(bp.crown, def.color[1], def.color[2], def.color[3], 0.25, 0.4, 1.3, 1.0)
        set_mat(bp.blade_a, def.core[1], def.core[2], def.core[3], 0.2, 0.3, 1.9, 1.0)
        set_mat(bp.blade_b, def.color[1], def.color[2], def.color[3], 0.2, 0.3, 1.9, 1.0)
        set_banner(tr("banner.boss"), tr(def.name), def.color, 2.4)
        fx.add_ring(x, z, 0.8, 7.5, def.color, { life = 0.8, thick = 0.4, em = 2.2 })
        gfx.emit(x, 1.2, z, 40, def.color[1], def.color[2], def.color[3], 2.0, 8.0, 0.22, 1.1)
        add_shake(0.35)
        sfx("boss")
        return e
    end
    local def = D.ENEMIES[kind]
    local pool = state.pools[kind]
    if not def or not pool or #pool.free == 0 then
        return nil
    end
    local idx = table.remove(pool.free)
    local hp_mul = (1.0 + 0.28 * (state.depth - 1)) * (elite and D.ELITE_HP_MUL or 1.0)
    local size = def.size * (elite and D.ELITE_SIZE_MUL or 1.0)
    local e = {
        alive = true, kind = kind, def = def, pool = pool, idx = idx, boss = false, elite = elite or false,
        x = x, z = z, vx = 0.0, vz = 0.0, kx = 0.0, kz = 0.0,
        hp = def.hp * hp_mul, max_hp = def.hp * hp_mul, radius = def.radius * (elite and 1.25 or 1.0),
        size = size, damage = def.damage * (1.0 + 0.2 * (state.depth - 1)) * (elite and D.ELITE_DMG_MUL or 1.0),
        state = "spawn", t = 0.55, cd = rnd_range(0.2, 1.0), flash = 0.0, burn_t = 0.0, burn_dps = 0.0,
        chill_t = 0.0, wisp_cd = 0.0, yaw = 0.0, tx = 0.0, tz = 0.0, strafe = rnd() < 0.5 and -1.0 or 1.0,
        hit_done = false, mass = elite and 3.0 or (kind == "warden" and 2.2 or 1.0),
    }
    scale_box(pool.bodies[idx], 0.92 * size, 1.0 * size, 0.92 * size)
    scale_box(pool.cores[idx], 0.40 * size, 0.40 * size, 0.40 * size)
    local es = EXTRA_STYLE[kind] or { 0.3, 0.3, 0.3, 0.0, 0.2, 0.3 }
    scale_box(pool.extras[idx], es[1] * size, es[2] * size, es[3] * size)
    if elite then
        set_mat(pool.extras[idx], 1.0, 0.82, 0.30, 0.25, 0.5, 1.4, 1.0)
        set_mat(pool.bodies[idx], def.color[1] * 0.62, def.color[2] * 0.62, def.color[3] * 0.62, 0.3, 0.4, 0.7, 1.0)
    else
        set_mat(pool.extras[idx], def.color[1] * 0.75, def.color[2] * 0.75, def.color[3] * 0.75, 0.3, 0.35, 0.85, 1.0)
        set_mat(pool.bodies[idx], def.color[1] * 0.5, def.color[2] * 0.5, def.color[3] * 0.5, 0.36, 0.25, 0.55, 1.0)
    end
    state.enemies[#state.enemies + 1] = e
    return e
end

local function release_enemy(e)
    if e.pool then
        gfx.park(e.pool.bodies[e.idx])
        gfx.park(e.pool.cores[e.idx])
        gfx.park(e.pool.extras[e.idx])
        e.pool.free[#e.pool.free + 1] = e.idx
    end
    if state.boss == e then
        state.boss = nil
    end
end

spawn_orb = function(x, z, vx, vz, damage, radius, life, color)
    if #state.orb_free == 0 then
        return nil
    end
    local idx = table.remove(state.orb_free)
    local o = state.orbs[idx]
    o.alive, o.x, o.z, o.vx, o.vz = true, x, z, vx, vz
    o.damage, o.radius, o.life = damage, radius or 0.30, life or 3.0
    local c = color or { 1.0, 0.36, 0.52 }
    set_mat(o.box, c[1], c[2], c[3], 0.2, 0.0, 2.4, 1.0)
    scale_box(o.box, o.radius * 2.0, o.radius * 2.0, o.radius * 2.0)
    return o
end

spawn_pickup = function(kind, x, z, value)
    if #state.pickup_free == 0 then
        return nil
    end
    local idx = table.remove(state.pickup_free)
    local pk = state.pickups[idx]
    local a = rnd() * math.pi * 2.0
    pk.alive, pk.kind, pk.x, pk.z = true, kind, x, z
    pk.vx, pk.vz = math.cos(a) * 3.0, math.sin(a) * 3.0
    pk.t, pk.value = 0.0, value or 0.0
    if kind == "gold" then
        set_mat(pk.box, 1.0, 0.80, 0.26, 0.2, 0.4, 2.0, 1.0)
        scale_box(pk.box, 0.26, 0.26, 0.26)
    else
        set_mat(pk.box, 0.36, 1.0, 0.62, 0.2, 0.1, 2.2, 1.0)
        scale_box(pk.box, 0.34, 0.34, 0.34)
    end
    return pk
end

spawn_bolt = function(x, z, dx, dz, dmg, crit)
    if #state.bolt_free == 0 then
        return nil
    end
    local idx = table.remove(state.bolt_free)
    local b = state.bolts[idx]
    b.alive, b.x, b.z = true, x, z
    b.vx, b.vz = dx * BOLT_SPEED, dz * BOLT_SPEED
    b.life = BOLT_LIFE
    b.dmg = dmg
    b.crit = crit
    b.pierce = state.stats.pierce
    b.bounce = state.stats.ricochet
    b.hits = {}
    local c = crit and { 1.0, 0.92, 0.40 } or (state.overdrive > 0.0 and { 0.55, 0.95, 1.0 } or { 1.0, 0.62, 0.24 })
    set_mat(b.head, c[1], c[2], c[3], 0.2, 0.0, 2.4, 1.0)
    set_mat(b.tail, c[1], c[2], c[3], 0.25, 0.0, 1.4, 0.7)
    return b
end

-- ============================ room lifecycle ============================

local function pattern_pick(room)
    if room.type == "start" or room.type == "boss" then
        return "open"
    end
    if room.type == "treasure" or room.type == "rest" or room.type == "shop" then
        return "four"
    end
    local h = hash01(room.gx * 3.7 + room.gy * 9.1 + (state.seed or 0) * 0.013)
    return D.PATTERN_NAMES[1 + math.floor(h * #D.PATTERN_NAMES)]
end

local function room_waves(room)
    local depth = math.min(state.depth, #D.WAVES)
    if room.type == "combat" then
        local set = D.WAVES[depth]
        local i1 = rnd_int(#set)
        local i2 = ((i1 + rnd_int(#set - 1) - 1) % #set) + 1
        return { set[i1], set[i2] }
    elseif room.type == "elite" then
        return { D.ELITE_WAVES[depth] }
    elseif room.type == "boss" then
        return { { { "boss", 1 } } }
    end
    return {}
end

local function clear_dynamic_entities()
    for _, e in ipairs(state.enemies) do
        if e.alive then
            e.alive = false
            release_enemy(e)
        end
    end
    state.enemies = {}
    for i, b in ipairs(state.bolts) do
        if b.alive then
            b.alive = false
            state.bolt_free[#state.bolt_free + 1] = i
        end
    end
    for i, o in ipairs(state.orbs) do
        if o.alive then
            o.alive = false
            state.orb_free[#state.orb_free + 1] = i
        end
    end
    for i, pk in ipairs(state.pickups) do
        if pk.alive then
            pk.alive = false
            state.pickup_free[#state.pickup_free + 1] = i
        end
    end
    state.hazards = {}
    fx.reset()
end

local function open_doors()
    for _, side in ipairs(SIDE_ORDER) do
        local d = state.doors[side]
        if d then
            d.open = true
        end
    end
end

enter_room = function(room, from_side)
    state.room = room
    room.visited = true
    build_room(room)
    clear_dynamic_entities()
    state.reward = nil
    state.pending_spawns = {}
    state.boss = nil
    state.waves = room_waves(room)
    state.wave_index = 0
    state.wave_timer = 0.55
    state.room_active = #state.waves > 0 and not room.cleared
    for _, side in ipairs(SIDE_ORDER) do
        local nb = room.doors[side]
        state.doors[side] = nb and { room = nb, side = side, open = false } or nil
    end
    local p = state.player
    p.vx, p.vz, p.kx, p.kz = 0.0, 0.0, 0.0, 0.0
    if from_side then
        local sd = SIDE[from_side]
        p.x = sd.ax == "x" and 0.0 or (sd.x - sd.sign * (WALL_T * 0.5 + 1.8))
        p.z = sd.ax == "z" and 0.0 or (sd.z - sd.sign * (WALL_T * 0.5 + 1.8))
    else
        p.x, p.z = 0.0, 2.0
    end
    p.dash_t = 0.0
    if not state.room_active then
        open_doors()
    end
    if room.type == "treasure" then
        state.reward = { kind = "boon", x = 0.0, z = 0.0, t = 0.0, taken = false, rare = true }
    elseif room.type == "rest" then
        state.reward = { kind = "rest", x = 0.0, z = 0.0, t = 0.0, taken = false }
    elseif room.type == "shop" then
        state.reward = { kind = "shop", x = 0.0, z = 0.0, t = 0.0, taken = false }
    end
    local rt = D.ROOM_TYPES[room.type] or D.ROOM_TYPES.combat
    set_banner(tr(rt.label), tr("depth." .. state.depth .. ".name"), rt.color, 1.9)
    if state.is_web then
        moonlite.log("[room] " .. tostring(room.type) .. " " .. tostring(state.depth))
    end
    dbg(string.format("enter depth=%d room=%s (%d,%d) waves=%d t=%.1f hp=%d",
        state.depth, room.type, room.gx, room.gy, #state.waves, state.game_time, math.floor(state.player.hp)))
end

on_room_cleared = function()
    local room = state.room
    room.cleared = true
    state.room_active = false
    state.rooms_cleared += 1
    open_doors()
    dbg(string.format("clear depth=%d room=%s t=%.1f hp=%d boons=%d",
        state.depth, room.type, state.game_time, math.floor(state.player.hp), boon_total()))
    local p = state.player
    if room.type == "boss" then
        -- Boss rooms pay a rare boon first; the descent sigil opens once it is claimed.
        state.reward = { kind = "boon", x = 0.0, z = 0.0, t = 0.0, taken = false, rare = true }
        state.portal_pending = true
        p.hp = math.min(p.max_hp, p.hp + p.max_hp * 0.35)
        fx.add_popup(p.x, 1.9, p.z, "+" .. math.floor(p.max_hp * 0.35), { 0.4, 1.0, 0.6 }, 1.3)
        set_banner(tr("banner.clear"), tr("banner.clear_sub"), { 1.0, 0.80, 0.36 }, 1.8)
        sfx("clear")
    else
        state.reward = { kind = "boon", x = 0.0, z = 0.0, t = 0.0, taken = false,
                         rare = room.type == "elite" }
        set_banner(tr("banner.clear"), tr("banner.clear_sub"), { 1.0, 0.80, 0.36 }, 1.8)
        sfx("clear")
    end
end

build_depth = function(depth)
    state.depth = depth
    state.theme = D.THEMES[math.min(depth, #D.THEMES)]
    state.map = Map.generate(rnd_int, depth, pattern_pick)
    enter_room(state.map.start, nil)
end

begin_transition = function(target, from_side)
    if state.transition then
        return
    end
    state.transition = { target = target, from = from_side, phase = "out", t = 0.0 }
    sfx("door")
end

update_transition = function(dt)
    local trn = state.transition
    if not trn then
        state.fade = math.max(0.0, (state.fade or 0.0) - dt * 4.0)
        return
    end
    trn.t += dt
    if trn.phase == "out" then
        state.fade = mathx.clamp(trn.t / 0.26, 0.0, 1.0)
        if trn.t >= 0.26 then
            if trn.depth then
                build_depth(trn.depth)
                set_banner(tr("depth." .. state.depth .. ".name"), tr("depth." .. state.depth .. ".sub"),
                           state.theme.trim, 2.6)
            else
                enter_room(trn.target, trn.from)
            end
            trn.phase = "in"
            trn.t = 0.0
            state.fade = 1.0
        end
    else
        state.fade = 1.0 - mathx.clamp(trn.t / 0.30, 0.0, 1.0)
        if trn.t >= 0.30 then
            state.transition = nil
            state.fade = 0.0
        end
    end
end

finish_run = function(win)
    if state.mode == "dead" or state.mode == "victory" then
        return
    end
    state.mode = win and "victory" or "dead"
    state.end_timer = 0.0
    state.paused = false
    state.legacy_gain = win and D.DEPTH_COUNT or math.max(0, state.depth - 1)
    state.legacy = (state.legacy or 0) + state.legacy_gain
    if state.is_web then
        moonlite.log("[result] " .. state.mode .. " depth=" .. tostring(state.depth))
    end
    local p = state.player
    if win then
        local t = state.game_time
        local hp_frac = p.hp / p.max_hp
        state.rank = (hp_frac > 0.6 and t < 120.0) and "S" or ((hp_frac > 0.35 and t < 160.0) and "A" or (hp_frac > 0.12 and "B" or "C"))
        sfx("victory")
    else
        sfx("death")
    end
    test.pass(string.format("depth=%d/%d rooms=%d kills=%d boons=%d gold=%d time=%.1fs rank=%s",
        state.depth, D.DEPTH_COUNT, state.rooms_cleared, state.kills, boon_total(), state.gold,
        state.game_time, state.rank or "-"))
end

start_run = function()
    state.mode = "playing"
    state.paused = false
    state.game_time = 0.0
    state.kills = 0
    state.rooms_cleared = 0
    state.gold = 0
    state.damage_taken = 0.0
    state.boons = {}
    state.boon_list = {}
    state.bonus_hp = 0
    state.legacy = state.legacy or 0
    state.seed = (state.seed or 0) + 1
    state.rng = (20261216 + state.seed * 7919) % 4294967296
    state.overdrive = 0.0
    state.rank = nil
    state.end_timer = 0.0
    state.transition = nil
    state.fade = 0.0
    state.choice = nil
    state.shop = nil
    state.banner = nil
    state.cam.fx, state.cam.fz = 0.0, 0.0
    local p = state.player
    p.hp = 100 + state.legacy * D.LEGACY_HP
    p.max_hp = p.hp
    p.gauge = 0.0
    p.dash_cd, p.nova_cd, p.fire_cd = 0.0, 0.0, 0.0
    p.invuln, p.flash, p.dash_t = 0.6, 0.0, 0.0
    p.ward, p.ward_t, p.vamp_count = 0, 0.0, 0
    recompute_stats()
    p.hp = p.max_hp
    p.ward = p.ward_max
    build_depth(1)
    set_banner(tr("depth.1.name"), tr("depth.1.sub"), state.theme.trim, 2.6)
    sfx("start")
end

-- ============================ collision helpers ============================

local function resolve_pillars(o, r)
    for _, pl in ipairs(state.pillars) do
        local dx, dz = o.x - pl.x, o.z - pl.z
        local d = mathx.len2(dx, dz)
        local min_d = pl.r + r
        if d < min_d then
            if d < 1e-4 then
                dx, dz, d = 1.0, 0.0, 1.0
            end
            o.x = pl.x + dx / d * min_d
            o.z = pl.z + dz / d * min_d
        end
    end
end

-- Telegraph queue: rebuilt by the AI every frame and consumed by the renderer.
local function push_disc(x, z, r, color, progress, alpha)
    state.telegraphs[#state.telegraphs + 1] = {
        kind = "disc", x = x, z = z, r = r, color = color,
        progress = progress or 0.0, alpha = alpha or 0.9,
    }
end

local function push_line(x, z, yaw, length, width, color, progress, alpha)
    state.telegraphs[#state.telegraphs + 1] = {
        kind = "line", x = x, z = z, yaw = yaw, length = length, width = width, color = color,
        progress = progress or 0.0, alpha = alpha or 0.9,
    }
end

local function explode(x, z, radius, dmg, hurts_player)
    for _, e in ipairs(state.enemies) do
        if e.alive and e.state ~= "spawn" and not e.dying then
            local d = mathx.dist2(x, z, e.x, e.z)
            if d <= radius + e.radius then
                damage_enemy(e, dmg, x, z, 6.0, "blast")
            end
        end
    end
    if hurts_player then
        local p = state.player
        if mathx.dist2(x, z, p.x, p.z) <= radius + PLAYER_RADIUS then
            player_hurt(dmg, x, z)
        end
    end
    fx.add_ring(x, z, 0.4, radius, { 1.0, 0.55, 0.25 }, { life = 0.36, thick = 0.36, em = 2.4 })
    gfx.emit(x, 0.8, z, 22, 1.0, 0.6, 0.3, 2.0, 8.0, 0.18, 0.6)
    add_shake(0.12)
end

-- ============================ damage / kills ============================

player_hurt = function(dmg, sx, sz)
    local p = state.player
    if state.mode ~= "playing" or p.invuln > 0.0 then
        return false
    end
    if p.ward > 0 then
        p.ward -= 1
        p.ward_t = 0.0
        p.invuln = 0.5
        fx.add_ring(p.x, p.z, 0.5, 2.8, { 0.62, 0.90, 1.0 }, { life = 0.36, thick = 0.26 })
        fx.add_popup(p.x, 1.9, p.z, tr("hud.ward"), { 0.62, 0.90, 1.0 }, 1.1)
        add_chroma(0.22)
        sfx("ward")
        return false
    end
    p.hp -= dmg
    p.invuln = 0.55
    p.flash = 0.30
    state.damage_taken += dmg
    add_shake(0.26)
    add_chroma(0.46)
    fx.add_popup(p.x, 1.9, p.z, "-" .. math.floor(dmg + 0.5), { 1.0, 0.35, 0.38 }, 1.25)
    gfx.emit(p.x, 1.0, p.z, 14, 1.0, 0.35, 0.38, 1.5, 6.0, 0.14, 0.5)
    sfx("hurt")
    if p.hp <= 0.0 then
        p.hp = 0.0
        finish_run(false)
    end
    return true
end

kill_enemy = function(e)
    if not e.alive then
        return
    end
    if e.boss and not e.dying then
        e.dying = true
        e.t = 1.5
        e.hp = 0.0
        e.vx, e.vz = 0.0, 0.0
        e.pat = nil
        state.hazards = {}
        for i, o in ipairs(state.orbs) do
            if o.alive then
                o.alive = false
                state.orb_free[#state.orb_free + 1] = i
            end
        end
        sfx("bossdown")
        return
    end
    e.alive = false
    release_enemy(e)
    state.kills += 1
    local def = e.def
    local p = state.player
    p.gauge = math.min(ULT_MAX, p.gauge + (def.gauge or 2.0) * (e.elite and 2.5 or 1.0))
    local gold = (def.gold or 2) * (e.elite and D.ELITE_GOLD_MUL or 1.0) * state.stats.gold_mul
    local coins = e.boss and 12 or (e.elite and 6 or 2)
    for _ = 1, coins do
        spawn_pickup("gold", e.x, e.z, gold / coins)
    end
    if e.boss or e.elite or rnd() < 0.08 then
        spawn_pickup("heal", e.x, e.z, e.boss and 25 or 12)
    end
    if state.stats.vamp > 0 then
        p.vamp_count += 1
        if p.vamp_count >= 6 then
            p.vamp_count = 0
            local heal = 2 * state.stats.vamp
            p.hp = math.min(p.max_hp, p.hp + heal)
            fx.add_popup(p.x, 1.9, p.z, "+" .. heal, { 0.4, 1.0, 0.6 }, 1.1)
        end
    end
    local c = def.color
    gfx.emit(e.x, 0.9, e.z, e.boss and 90 or 18, c[1], c[2], c[3], 1.5, 7.0, 0.18, 0.7)
    fx.add_ring(e.x, e.z, 0.3, e.boss and 8.0 or 2.2, c, { life = 0.36, thick = 0.28 })
    if e.boss then
        add_shake(0.6)
        trigger_shockwave(0.7, 0.8)
        add_chroma(0.5)
    end
    if e.kind == "bomber" then
        explode(e.x, e.z, 2.6, e.damage, false)
    elseif state.stats.volatile > 0 then
        explode(e.x, e.z, 2.2 + 0.4 * state.stats.volatile,
                20 * state.stats.volatile * state.stats.damage_mul, false)
    end
    if not e.boss then
        sfx("kill")
    end
end

damage_enemy = function(e, dmg, from_x, from_z, push, kind, quiet)
    if not e.alive or e.state == "spawn" or e.dying then
        return false
    end
    local s = state.stats
    if e.chill_t > 0.0 and s.chill > 0 then
        dmg *= (1.0 + 0.15 * s.chill)
    end
    e.hp -= dmg
    e.flash = 0.14
    if push > 0.0 then
        local dx, dz = e.x - from_x, e.z - from_z
        local l = mathx.len2(dx, dz)
        if l > 1e-4 then
            e.kx += dx / l * push / e.mass
            e.kz += dz / l * push / e.mass
        end
    end
    if not quiet then
        local crit = kind == "crit"
        local col = crit and { 1.0, 0.92, 0.40 } or (kind == "burn" and { 1.0, 0.55, 0.25 } or { 0.95, 0.97, 1.0 })
        fx.add_popup(e.x + rnd_range(-0.3, 0.3), 1.5 + e.size * 0.4, e.z,
                     tostring(math.max(1, math.floor(dmg + 0.5))), col, crit and 1.5 or 1.05)
    end
    state.damage_dealt += dmg
    if e.hp <= 0.0 then
        kill_enemy(e)
    end
    return true
end

-- ============================ player ============================

update_player = function(ctl, dt)
    local p = state.player
    local s = state.stats
    p.invuln = math.max(0.0, p.invuln - dt)
    p.flash = math.max(0.0, p.flash - dt)
    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.nova_cd = math.max(0.0, p.nova_cd - dt)
    p.fire_cd = math.max(0.0, p.fire_cd - dt)
    p.muzzle = math.max(0.0, (p.muzzle or 0.0) - dt)
    if state.overdrive > 0.0 then
        state.overdrive = math.max(0.0, state.overdrive - dt)
    end
    if p.ward < p.ward_max then
        p.ward_t += dt
        if p.ward_t >= s.ward_cd then
            p.ward_t = 0.0
            p.ward += 1
            fx.add_ring(p.x, p.z, 0.4, 2.0, { 0.62, 0.90, 1.0 }, { life = 0.3, thick = 0.2 })
            sfx("ward")
        end
    end

    local ax, az = ctl.aim_x - p.x, ctl.aim_z - p.z
    if mathx.len2(ax, az) > 0.2 then
        p.yaw = math.atan2(ax, az)
    end

    if ctl.dash and p.dash_cd <= 0.0 and p.dash_t <= 0.0 then
        local dx, dz = ctl.mx, ctl.mz
        local l = mathx.len2(dx, dz)
        if l < 0.1 then
            dx, dz = math.sin(p.yaw), math.cos(p.yaw)
        else
            dx, dz = dx / l, dz / l
        end
        p.dash_t = DASH_TIME
        p.dash_dx, p.dash_dz = dx, dz
        p.dash_cd = s.dash_cd
        p.invuln = math.max(p.invuln, DASH_IFRAMES)
        p.ghost_t = 0.0
        fx.add_ring(p.x, p.z, 0.4, 1.8, { 0.40, 0.85, 1.0 }, { life = 0.25, thick = 0.2 })
        sfx("dash")
    end

    if p.dash_t > 0.0 then
        p.dash_t -= dt
        p.vx, p.vz = p.dash_dx * DASH_SPEED, p.dash_dz * DASH_SPEED
        p.ghost_t -= dt
        if p.ghost_t <= 0.0 then
            p.ghost_t = 0.035
            fx.add_ghost(p.x, p.z, p.yaw, { 0.40, 0.85, 1.0 })
        end
        if p.dash_t <= 0.0 and s.dash_nova > 0 then
            local r = 3.0 + 0.5 * s.dash_nova
            local dmg = 30 * s.dash_nova * s.damage_mul
            for _, e in ipairs(state.enemies) do
                if e.alive and e.state ~= "spawn" then
                    if mathx.dist2(p.x, p.z, e.x, e.z) <= r + e.radius then
                        damage_enemy(e, dmg, p.x, p.z, 5.0, "nova")
                    end
                end
            end
            fx.add_ring(p.x, p.z, 0.5, r, { 1.0, 0.70, 0.30 }, { life = 0.36, thick = 0.34 })
            gfx.emit(p.x, 0.9, p.z, 22, 1.0, 0.7, 0.3, 2.0, 8.0, 0.16, 0.6)
            add_shake(0.14)
            sfx("nova")
        end
    else
        local sp = BASE_SPEED * s.speed_mul
        p.vx = mathx.damp(p.vx, ctl.mx * sp, 16.0, dt)
        p.vz = mathx.damp(p.vz, ctl.mz * sp, 16.0, dt)
    end

    p.x += p.vx * dt
    p.z += p.vz * dt
    resolve_pillars(p, PLAYER_RADIUS)
    clamp_room(p, PLAYER_RADIUS)

    if ctl.fire and p.fire_cd <= 0.0 then
        local n = s.bolts
        p.fire_cd = s.fire_interval * (state.overdrive > 0.0 and 0.55 or 1.0)
        local dirx, dirz = math.sin(p.yaw), math.cos(p.yaw)
        local crit = rnd() < s.crit
        local dmg = BASE_BOLT_DAMAGE * s.damage_mul * s.bolt_mul * (crit and s.crit_mul or 1.0)
        local mx0, mz0 = p.x + dirx * 0.75, p.z + dirz * 0.75
        for i = 1, n do
            local a = (i - (n + 1) * 0.5) * 0.085
            local ca, sa = math.cos(a), math.sin(a)
            spawn_bolt(mx0, mz0, dirx * ca - dirz * sa, dirx * sa + dirz * ca, dmg, crit)
        end
        p.muzzle = 0.06
        gfx.emit(mx0, 1.0, mz0, 3, 1.0, 0.7, 0.3, 1.0, 3.0, 0.10, 0.18)
        sfx(crit and "crit" or "shoot")
    end

    if ctl.nova and p.nova_cd <= 0.0 then
        p.nova_cd = s.nova_cd
        local r = s.nova_radius
        for _, e in ipairs(state.enemies) do
            if e.alive and e.state ~= "spawn" then
                if mathx.dist2(p.x, p.z, e.x, e.z) <= r + e.radius then
                    damage_enemy(e, NOVA_DAMAGE * s.damage_mul, p.x, p.z, 9.0, "nova")
                end
            end
        end
        for i, o in ipairs(state.orbs) do
            if o.alive and mathx.dist2(p.x, p.z, o.x, o.z) < r then
                o.alive = false
                state.orb_free[#state.orb_free + 1] = i
                gfx.emit(o.x, 0.9, o.z, 4, 0.45, 0.85, 1.0, 1.0, 3.0, 0.10, 0.3)
            end
        end
        fx.add_ring(p.x, p.z, 0.6, r, { 0.40, 0.85, 1.0 }, { life = 0.42, thick = 0.40, em = 2.4 })
        fx.add_ring(p.x, p.z, 0.3, r * 0.7, { 0.80, 0.95, 1.0 }, { life = 0.30, thick = 0.25 })
        gfx.emit(p.x, 0.9, p.z, 30, 0.45, 0.85, 1.0, 2.0, 9.0, 0.16, 0.6)
        add_shake(0.22)
        add_chroma(0.30)
        trigger_shockwave(0.45, 0.5)
        sfx("nova")
    end

    if ctl.ult and p.gauge >= ULT_MAX then
        p.gauge = 0.0
        state.overdrive = 5.0
        p.invuln = math.max(p.invuln, 1.0)
        for _, e in ipairs(state.enemies) do
            if e.alive and not e.dying then
                damage_enemy(e, 90.0 * s.damage_mul, p.x, p.z, 6.0, "ult")
            end
        end
        for i, o in ipairs(state.orbs) do
            if o.alive then
                o.alive = false
                state.orb_free[#state.orb_free + 1] = i
            end
        end
        for k = 1, 3 do
            fx.add_ring(p.x, p.z, 0.5, 6.0 + k * 3.2, { 1.0, 0.72, 0.30 }, { life = 0.5 + k * 0.08, thick = 0.42, em = 2.6 })
        end
        gfx.emit(p.x, 1.0, p.z, 60, 1.0, 0.7, 0.3, 3.0, 14.0, 0.20, 0.9)
        add_shake(0.5)
        add_chroma(0.6)
        trigger_shockwave(0.8, 0.9)
        fx.add_popup(p.x, 2.2, p.z, tr("hud.overdrive"), { 1.0, 0.80, 0.35 }, 1.5)
        sfx("cataclysm")
    end
end

-- ============================ bolts / orbs / vents / wisps / pickups ============================

local function redirect_bolt(b)
    local best, bd = nil, 9.5
    for _, o in ipairs(state.enemies) do
        if o.alive and o.state ~= "spawn" and not b.hits[o] then
            local d = mathx.dist2(b.x, b.z, o.x, o.z)
            if d < bd then
                bd, best = d, o
            end
        end
    end
    if not best then
        return false
    end
    local dx, dz = best.x - b.x, best.z - b.z
    local l = mathx.len2(dx, dz)
    if l < 1e-4 then
        return false
    end
    b.vx, b.vz = dx / l * BOLT_SPEED, dz / l * BOLT_SPEED
    b.life = math.max(b.life, 0.34)
    return true
end

local function on_bolt_hit(b, e)
    local s = state.stats
    local kind = b.crit and "crit" or "bolt"
    damage_enemy(e, b.dmg, b.x - b.vx * 0.05, b.z - b.vz * 0.05, 2.0, kind)
    gfx.emit(b.x, 1.0, b.z, 5, 1.0, 0.75, 0.35, 1.0, 4.5, 0.10, 0.3)
    if s.burn > 0 then
        e.burn_t = 3.0
        e.burn_dps = 10.0 * s.burn
    end
    if s.chill > 0 then
        e.chill_t = 2.0
    end
    if s.chain > 0 then
        local best, bd = nil, 5.2
        for _, o in ipairs(state.enemies) do
            if o.alive and o ~= e and o.state ~= "spawn" then
                local d = mathx.dist2(e.x, e.z, o.x, o.z)
                if d < bd then
                    bd, best = d, o
                end
            end
        end
        if best then
            fx.add_zap(e.x, e.z, best.x, best.z, { 0.75, 0.65, 1.0 })
            damage_enemy(best, b.dmg * 0.55, e.x, e.z, 1.0, "chain")
        end
    end
    sfx("hit")
end

update_bolts = function(dt)
    for i, b in ipairs(state.bolts) do
        if b.alive then
            b.life -= dt
            b.x += b.vx * dt
            b.z += b.vz * dt
            local dead = b.life <= 0.0
            if math.abs(b.x) > ROOM_HALF - 0.15 or math.abs(b.z) > ROOM_HALF - 0.15 then
                dead = true
                gfx.emit(b.x, 1.0, b.z, 4, 1.0, 0.7, 0.3, 1.0, 3.5, 0.09, 0.25)
            end
            if not dead then
                for _, pl in ipairs(state.pillars) do
                    if mathx.dist2(b.x, b.z, pl.x, pl.z) < pl.r + 0.12 then
                        dead = true
                        gfx.emit(b.x, 1.0, b.z, 4, 1.0, 0.7, 0.3, 1.0, 3.5, 0.09, 0.25)
                        break
                    end
                end
            end
            if not dead then
                for _, e in ipairs(state.enemies) do
                    if e.alive and e.state ~= "spawn" and not e.dying and not b.hits[e] then
                        if mathx.dist2(b.x, b.z, e.x, e.z) < e.radius + BOLT_RADIUS then
                            b.hits[e] = true
                            on_bolt_hit(b, e)
                            if b.pierce > 0 then
                                b.pierce -= 1
                            elseif b.bounce > 0 and redirect_bolt(b) then
                                b.bounce -= 1
                            else
                                dead = true
                            end
                            break
                        end
                    end
                end
            end
            if dead then
                b.alive = false
                state.bolt_free[#state.bolt_free + 1] = i
            end
        end
    end
end

update_orbs = function(dt)
    local p = state.player
    for i, o in ipairs(state.orbs) do
        if o.alive then
            o.life -= dt
            o.x += o.vx * dt
            o.z += o.vz * dt
            o.spin += dt * 6.0
            local dead = o.life <= 0.0
            if math.abs(o.x) > ROOM_HALF - 0.2 or math.abs(o.z) > ROOM_HALF - 0.2 then
                dead = true
            end
            if not dead then
                for _, pl in ipairs(state.pillars) do
                    if mathx.dist2(o.x, o.z, pl.x, pl.z) < pl.r + o.radius * 0.6 then
                        dead = true
                        break
                    end
                end
            end
            if not dead and mathx.dist2(o.x, o.z, p.x, p.z) < o.radius + PLAYER_RADIUS then
                player_hurt(o.damage, o.x, o.z)
                dead = true
            end
            if dead then
                o.alive = false
                state.orb_free[#state.orb_free + 1] = i
                gfx.emit(o.x, 0.9, o.z, 5, 1.0, 0.4, 0.55, 1.0, 4.0, 0.10, 0.3)
            end
        end
    end
end

update_vents = function(dt)
    local p = state.player
    for _, v in ipairs(state.vents) do
        v.t += dt
        if v.t >= D.VENT.cycle then
            v.t = 0.0
            v.hit = false
            v.burst_fx = false
        end
        if v.t >= D.VENT.idle then
            local warn_end = D.VENT.idle + D.VENT.warn
            if v.t < warn_end then
                push_disc(v.x, v.z, D.VENT.radius, { 1.0, 0.45, 0.16 }, (v.t - D.VENT.idle) / D.VENT.warn, 0.85)
            else
                if not v.burst_fx then
                    v.burst_fx = true
                    fx.add_ring(v.x, v.z, 0.4, D.VENT.radius, { 1.0, 0.55, 0.20 }, { life = 0.32, thick = 0.30 })
                    gfx.emit(v.x, 0.5, v.z, 18, 1.0, 0.55, 0.2, 2.0, 7.0, 0.16, 0.6)
                    sfx("vent")
                end
                if not v.hit and mathx.dist2(p.x, p.z, v.x, v.z) < D.VENT.radius + 0.2 then
                    v.hit = true
                    player_hurt(D.VENT.damage * (1.0 + 0.2 * (state.depth - 1)), v.x, v.z)
                end
            end
        end
    end
end

update_wisps = function(dt)
    local p = state.player
    local s = state.stats
    state.wisp_angle = (state.wisp_angle or 0.0) + dt * 4.4
    for i = 1, 4 do
        local w = state.wisps[i]
        if i <= s.orbit then
            local a = state.wisp_angle + (i - 1) * (math.pi * 2.0 / s.orbit)
            local wx = p.x + math.cos(a) * 2.35
            local wz = p.z + math.sin(a) * 2.35
            gfx.move(w, wx, 0.95, wz, -a)
            for _, e in ipairs(state.enemies) do
                if e.alive and e.state ~= "spawn" and e.wisp_cd <= 0.0 then
                    if mathx.dist2(wx, wz, e.x, e.z) < e.radius + 0.55 then
                        e.wisp_cd = 0.45
                        damage_enemy(e, 14.0 * s.damage_mul, wx, wz, 1.5, "wisp")
                        gfx.emit(wx, 0.95, wz, 5, 0.96, 0.62, 1.0, 1.0, 4.0, 0.10, 0.35)
                    end
                end
            end
        else
            gfx.park(w)
        end
    end
end

update_pickups = function(dt)
    local p = state.player
    local magnet = state.stats.magnet
    for i, pk in ipairs(state.pickups) do
        if pk.alive then
            pk.t += dt
            local dx, dz = p.x - pk.x, p.z - pk.z
            local d = mathx.len2(dx, dz)
            if d < magnet and pk.t > 0.25 then
                local pull = 16.0 + (magnet - d) * 4.0
                pk.vx = mathx.damp(pk.vx, dx / math.max(d, 0.01) * pull, 10.0, dt)
                pk.vz = mathx.damp(pk.vz, dz / math.max(d, 0.01) * pull, 10.0, dt)
            else
                pk.vx = mathx.damp(pk.vx, 0.0, 5.0, dt)
                pk.vz = mathx.damp(pk.vz, 0.0, 5.0, dt)
            end
            pk.x += pk.vx * dt
            pk.z += pk.vz * dt
            clamp_room(pk, 0.3)
            if d < 0.75 and pk.t > 0.2 then
                pk.alive = false
                state.pickup_free[#state.pickup_free + 1] = i
                if pk.kind == "gold" then
                    state.gold += pk.value
                    sfx("coin")
                else
                    p.hp = math.min(p.max_hp, p.hp + pk.value)
                    fx.add_popup(p.x, 1.9, p.z, "+" .. math.floor(pk.value), { 0.4, 1.0, 0.6 }, 1.15)
                    sfx("heal")
                end
            elseif pk.t > 26.0 then
                pk.alive = false
                state.pickup_free[#state.pickup_free + 1] = i
            end
        end
    end
end

-- ============================ enemy AI ============================

local function seek(e, tx, tz, speed)
    local dx, dz = tx - e.x, tz - e.z
    local d = mathx.len2(dx, dz)
    if d > 1e-4 then
        e.vx, e.vz = dx / d * speed, dz / d * speed
    else
        e.vx, e.vz = 0.0, 0.0
    end
    return d
end

local function ai_mite(e, dt)
    local p = state.player
    local def = e.def
    if e.state == "chase" then
        local d = seek(e, p.x, p.z, def.speed)
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        if d < def.reach and e.cd <= 0.0 then
            e.state = "windup"
            e.t = def.windup
        end
    elseif e.state == "windup" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        push_disc(e.x, e.z, def.hit_range * 0.72, { 1.0, 0.35, 0.30 }, 1.0 - e.t / def.windup, 0.7)
        if e.t <= 0.0 then
            if mathx.dist2(p.x, p.z, e.x, e.z) < def.hit_range + PLAYER_RADIUS then
                player_hurt(e.damage, e.x, e.z)
            end
            fx.add_ring(e.x, e.z, 0.2, def.hit_range, { 1.0, 0.40, 0.30 }, { life = 0.20, thick = 0.18, segments = 12 })
            e.state = "recover"
            e.t = def.recover
        end
    elseif e.state == "recover" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        if e.t <= 0.0 then
            e.state = "chase"
            e.cd = def.cd
        end
    end
end

local function ai_spitter(e, dt)
    local p = state.player
    local def = e.def
    local d = mathx.dist2(e.x, e.z, p.x, p.z)
    if e.state == "chase" then
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        if d > 8.5 then
            seek(e, p.x, p.z, def.speed)
        elseif d < 4.6 then
            seek(e, e.x - (p.x - e.x), e.z - (p.z - e.z), def.speed)
        else
            local nx, nz = (p.x - e.x) / math.max(d, 0.01), (p.z - e.z) / math.max(d, 0.01)
            e.vx, e.vz = -nz * e.strafe * def.speed * 0.8, nx * e.strafe * def.speed * 0.8
        end
        if e.cd <= 0.0 and d < def.reach then
            e.state = "windup"
            e.t = def.windup
        end
    elseif e.state == "windup" then
        e.vx, e.vz = 0.0, 0.0
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        e.t -= dt
        push_line(e.x, e.z, e.yaw, 9.0, 0.18, { 1.0, 0.35, 0.50 }, 1.0 - e.t / def.windup, 0.7)
        if e.t <= 0.0 then
            local n = state.depth >= 3 and 3 or 1
            for i = 1, n do
                local a = e.yaw + (i - (n + 1) * 0.5) * 0.28
                spawn_orb(e.x + math.sin(a) * 0.6, e.z + math.cos(a) * 0.6,
                          math.sin(a) * 9.2, math.cos(a) * 9.2, e.damage, 0.30, 2.9, { 1.0, 0.36, 0.52 })
            end
            sfx("spit")
            e.state = "recover"
            e.t = def.recover
        end
    elseif e.state == "recover" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        if e.t <= 0.0 then
            e.state = "chase"
            e.cd = def.cd
        end
    end
end

local function ai_charger(e, dt)
    local p = state.player
    local def = e.def
    if e.state == "chase" then
        local d = seek(e, p.x, p.z, def.speed)
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        if e.cd <= 0.0 and d < def.reach then
            local dx, dz = p.x - e.x, p.z - e.z
            local l = math.max(d, 0.01)
            e.tx, e.tz = dx / l, dz / l
            e.state = "windup"
            e.t = def.windup
        end
    elseif e.state == "windup" then
        e.vx, e.vz = 0.0, 0.0
        e.yaw = math.atan2(e.tx, e.tz)
        e.t -= dt
        push_line(e.x, e.z, e.yaw, 9.5, 1.0, { 1.0, 0.62, 0.20 }, 1.0 - e.t / def.windup, 0.8)
        if e.t <= 0.0 then
            e.state = "strike"
            e.t = 0.42
            e.hit_done = false
            sfx("charge")
        end
    elseif e.state == "strike" then
        e.vx, e.vz = e.tx * 26.0, e.tz * 26.0
        e.t -= dt
        if not e.hit_done and mathx.dist2(p.x, p.z, e.x, e.z) < e.radius + PLAYER_RADIUS + 0.15 then
            e.hit_done = true
            player_hurt(e.damage, e.x, e.z)
        end
        if e.t <= 0.0 then
            e.state = "recover"
            e.t = def.recover
        end
    elseif e.state == "recover" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        if e.t <= 0.0 then
            e.state = "chase"
            e.cd = def.cd
        end
    end
end

local function ai_bomber(e, dt)
    local p = state.player
    local def = e.def
    if e.state == "chase" then
        local d = seek(e, p.x, p.z, def.speed)
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        if d < def.reach then
            e.state = "windup"
            e.t = def.windup
            sfx("fuse")
        end
    elseif e.state == "windup" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        push_disc(e.x, e.z, def.hit_range, { 1.0, 0.36, 0.46 }, 1.0 - e.t / def.windup, 0.9)
        if e.t <= 0.0 then
            e.detonated = true
            explode(e.x, e.z, def.hit_range, e.damage, true)
            kill_enemy(e)
        end
    end
end

local function ai_warden(e, dt)
    local p = state.player
    local def = e.def
    if e.state == "chase" then
        local d = seek(e, p.x, p.z, def.speed)
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        if d < def.reach and e.cd <= 0.0 then
            e.state = "windup"
            e.t = def.windup
        end
    elseif e.state == "windup" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        push_disc(e.x, e.z, def.hit_range, { 0.76, 0.46, 1.0 }, 1.0 - e.t / def.windup, 0.9)
        if e.t <= 0.0 then
            if mathx.dist2(p.x, p.z, e.x, e.z) < def.hit_range + PLAYER_RADIUS then
                player_hurt(e.damage, e.x, e.z)
            end
            fx.add_ring(e.x, e.z, 0.5, def.hit_range, { 0.76, 0.46, 1.0 }, { life = 0.32, thick = 0.36 })
            gfx.emit(e.x, 0.5, e.z, 20, 0.76, 0.46, 1.0, 2.0, 8.0, 0.16, 0.5)
            add_shake(0.18)
            sfx("slam")
            e.state = "recover"
            e.t = def.recover
        end
    elseif e.state == "recover" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        if e.t <= 0.0 then
            e.state = "chase"
            e.cd = def.cd
        end
    end
end

local function ai_shade(e, dt)
    local p = state.player
    local def = e.def
    local d = mathx.dist2(e.x, e.z, p.x, p.z)
    if e.state == "chase" then
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        if d > 7.0 then
            seek(e, p.x, p.z, def.speed)
        elseif d < 4.0 then
            seek(e, e.x - (p.x - e.x), e.z - (p.z - e.z), def.speed)
        else
            local nx, nz = (p.x - e.x) / math.max(d, 0.01), (p.z - e.z) / math.max(d, 0.01)
            e.vx, e.vz = -nz * e.strafe * def.speed * 0.9, nx * e.strafe * def.speed * 0.9
        end
        if e.cd <= 0.0 and d < 9.5 then
            -- Blink next to the player and strike.
            gfx.emit(e.x, 1.0, e.z, 14, 0.45, 0.5, 1.0, 1.0, 5.0, 0.14, 0.4)
            local a = rnd() * math.pi * 2.0
            e.x = mathx.clamp(p.x + math.cos(a) * 2.2, -8.6, 8.6)
            e.z = mathx.clamp(p.z + math.sin(a) * 2.2, -8.6, 8.6)
            resolve_pillars(e, e.radius)
            fx.add_ring(e.x, e.z, 0.3, 2.0, { 0.55, 0.60, 1.0 }, { life = 0.26, thick = 0.22 })
            sfx("blink")
            e.state = "windup"
            e.t = def.windup
        end
    elseif e.state == "windup" then
        e.vx, e.vz = 0.0, 0.0
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        e.t -= dt
        push_disc(e.x, e.z, def.hit_range, { 0.55, 0.60, 1.0 }, 1.0 - e.t / def.windup, 0.85)
        if e.t <= 0.0 then
            if mathx.dist2(p.x, p.z, e.x, e.z) < def.hit_range + PLAYER_RADIUS then
                player_hurt(e.damage, e.x, e.z)
            end
            fx.add_ring(e.x, e.z, 0.3, def.hit_range, { 0.55, 0.60, 1.0 }, { life = 0.24, thick = 0.22 })
            e.state = "recover"
            e.t = def.recover
        end
    elseif e.state == "recover" then
        e.vx, e.vz = 0.0, 0.0
        e.t -= dt
        if e.t <= 0.0 then
            -- Blink back out to sniping range.
            gfx.emit(e.x, 1.0, e.z, 12, 0.45, 0.5, 1.0, 1.0, 5.0, 0.14, 0.4)
            local a = rnd() * math.pi * 2.0
            e.x = mathx.clamp(p.x + math.cos(a) * 6.5, -8.6, 8.6)
            e.z = mathx.clamp(p.z + math.sin(a) * 6.5, -8.6, 8.6)
            resolve_pillars(e, e.radius)
            e.state = "chase"
            e.cd = def.cd
        end
    end
end

local AI = {
    mite = ai_mite, spitter = ai_spitter, charger = ai_charger,
    bomber = ai_bomber, warden = ai_warden, shade = ai_shade,
}

-- ============================ boss ============================

local function end_pattern(e)
    e.pat = nil
    e.state = "idle"
    e.idle_t = (e.phase == 2 and e.def.p2_idle or e.def.idle)
    e.vx, e.vz = 0.0, 0.0
end

local function start_pattern(e)
    local def = e.def
    e.pat_index = (e.pat_index % #def.patterns) + 1
    local name = def.patterns[e.pat_index]
    local p2 = e.phase == 2
    local pat = { name = name, t = 0.0, step = 0, armed = false, gap_t = 0.0, sub = nil }
    if name == "slam" then
        pat.total = p2 and 3 or 2
        pat.gap = 0.30
    elseif name == "ring" then
        pat.total = p2 and 3 or 2
    elseif name == "spiral" then
        pat.dur = p2 and 3.2 or 2.5
        pat.arms = p2 and 4 or 3
    elseif name == "lance" then
        pat.total = p2 and 5 or 3
    elseif name == "blink" then
        pat.total = p2 and 2 or 1
    elseif name == "beams" then
        pat.dur = p2 and 4.6 or 3.6
        pat.count = p2 and 3 or 2
    elseif name == "nova" then
        pat.total = p2 and 4 or 3
    end
    e.pat = pat
    e.state = "pat"
    e.vx, e.vz = 0.0, 0.0
end

local function pat_slam(e, dt)
    local pat = e.pat
    local pl = state.player
    if pat.step >= pat.total then
        end_pattern(e)
        return
    end
    if not pat.armed then
        pat.gap_t -= dt
        if pat.gap_t <= 0.0 then
            pat.armed = true
            pat.wind_t = 0.72
            pat.radius = 3.3 + pat.step * 0.9
            pat.cx, pat.cz = e.x, e.z
        end
        return
    end
    pat.wind_t -= dt
    push_disc(pat.cx, pat.cz, pat.radius, e.def.color, 1.0 - pat.wind_t / 0.72, 0.9)
    if pat.wind_t <= 0.0 then
        if mathx.dist2(pl.x, pl.z, pat.cx, pat.cz) < pat.radius + PLAYER_RADIUS * 0.5 then
            player_hurt(e.damage, pat.cx, pat.cz)
        end
        fx.add_ring(pat.cx, pat.cz, 0.5, pat.radius, e.def.core, { life = 0.34, thick = 0.40 })
        gfx.emit(pat.cx, 0.6, pat.cz, 26, e.def.color[1], e.def.color[2], e.def.color[3], 2.0, 9.0, 0.18, 0.6)
        add_shake(0.24)
        sfx("slam")
        pat.step += 1
        pat.armed = false
        pat.gap_t = pat.gap
    end
end

local function pat_charge(e, dt)
    local pat = e.pat
    local pl = state.player
    if pat.step == 0 then
        local dx, dz = pl.x - e.x, pl.z - e.z
        local l = mathx.len2(dx, dz)
        if l > 1e-3 then
            pat.dir_x, pat.dir_z = dx / l, dz / l
        else
            pat.dir_x, pat.dir_z = 0.0, 1.0
        end
        pat.wind_t = 0.78
        pat.step = 1
    elseif pat.step == 1 then
        e.vx, e.vz = 0.0, 0.0
        pat.wind_t -= dt
        push_line(e.x, e.z, math.atan2(pat.dir_x, pat.dir_z), 18.0, 2.0, e.def.color,
                  1.0 - pat.wind_t / 0.78, 0.85)
        if pat.wind_t <= 0.0 then
            pat.step = 2
            pat.t = 0.60
            e.hit_done = false
            sfx("charge")
        end
    else
        e.vx, e.vz = pat.dir_x * 26.0, pat.dir_z * 26.0
        pat.t -= dt
        if not e.hit_done and mathx.dist2(pl.x, pl.z, e.x, e.z) < e.radius + PLAYER_RADIUS + 0.2 then
            e.hit_done = true
            player_hurt(e.damage * 1.2, e.x, e.z)
        end
        if pat.t <= 0.0 then
            end_pattern(e)
        end
    end
end

local function pat_ring(e, dt)
    local pat = e.pat
    if pat.step >= pat.total then
        end_pattern(e)
        return
    end
    if pat.gap_t <= 0.0 and pat.step == 0 then
        pat.gap_t = 0.30
    end
    pat.gap_t -= dt
    if pat.gap_t <= 0.0 then
        local n = e.phase == 2 and 16 or 12
        local off = pat.step * (math.pi / n)
        for i = 1, n do
            local a = off + (i - 1) / n * math.pi * 2.0
            spawn_orb(e.x + math.sin(a) * 1.2, e.z + math.cos(a) * 1.2,
                      math.sin(a) * 6.4, math.cos(a) * 6.4, e.damage * 0.7, 0.30, 4.0, e.def.color)
        end
        sfx("spit")
        pat.step += 1
        pat.gap_t = 0.62
    end
end

local function pat_spiral(e, dt)
    local pat = e.pat
    pat.t += dt
    pat.fire_t = (pat.fire_t or 0.0) - dt
    if pat.fire_t <= 0.0 then
        pat.fire_t = 0.10
        pat.angle = (pat.angle or 0.0) + 0.30
        for i = 1, pat.arms do
            local a = pat.angle + (i - 1) * (math.pi * 2.0 / pat.arms)
            spawn_orb(e.x + math.sin(a) * 1.1, e.z + math.cos(a) * 1.1,
                      math.sin(a) * 6.2, math.cos(a) * 6.2, e.damage * 0.6, 0.28, 4.2, e.def.color)
        end
    end
    if pat.t >= pat.dur then
        end_pattern(e)
    end
end

local function pat_lance(e, dt)
    local pat = e.pat
    local pl = state.player
    if pat.step >= pat.total then
        end_pattern(e)
        return
    end
    if not pat.armed then
        pat.gap_t -= dt
        if pat.gap_t <= 0.0 then
            pat.armed = true
            pat.wind_t = 0.70
            pat.yaw = math.atan2(pl.x - e.x, pl.z - e.z) + (rnd() - 0.5) * 0.5
        end
        return
    end
    pat.wind_t -= dt
    push_line(e.x, e.z, pat.yaw, 22.0, 0.9, e.def.core, 1.0 - pat.wind_t / 0.70, 0.85)
    if pat.wind_t <= 0.0 then
        local dx, dz = math.sin(pat.yaw), math.cos(pat.yaw)
        local rx, rz = pl.x - e.x, pl.z - e.z
        local along = rx * dx + rz * dz
        local perp = math.abs(rx * dz - rz * dx)
        if along > 0.0 and perp < 0.75 then
            player_hurt(e.damage, e.x, e.z)
        end
        fx.add_beam(e.x, e.z, pat.yaw, 22.0, 1.0, e.def.core, { life = 0.30, em = 2.8 })
        gfx.emit(e.x + dx * 4.0, 1.0, e.z + dz * 4.0, 10, e.def.core[1], e.def.core[2], e.def.core[3], 1.0, 5.0, 0.14, 0.4)
        add_shake(0.16)
        sfx("beam")
        pat.step += 1
        pat.armed = false
        pat.gap_t = 0.22
    end
end

local function pat_blink(e, dt)
    local pat = e.pat
    local pl = state.player
    if pat.sub == nil then
        pat.sub = "wait"
        pat.gap_t = 0.35
    end
    if pat.sub == "wait" then
        pat.gap_t -= dt
        if pat.gap_t <= 0.0 then
            gfx.emit(e.x, 1.2, e.z, 24, e.def.color[1], e.def.color[2], e.def.color[3], 1.5, 6.0, 0.16, 0.5)
            local a = rnd() * math.pi * 2.0
            e.x = mathx.clamp(pl.x + math.cos(a) * 3.2, -8.5, 8.5)
            e.z = mathx.clamp(pl.z + math.sin(a) * 3.2, -8.5, 8.5)
            fx.add_ring(e.x, e.z, 0.4, 3.0, e.def.color, { life = 0.30, thick = 0.26 })
            sfx("blink")
            pat.sub = "burst"
            pat.gap_t = 0.30
        end
    elseif pat.sub == "burst" then
        pat.gap_t -= dt
        if pat.gap_t <= 0.0 then
            local n = e.phase == 2 and 12 or 8
            for i = 1, n do
                local a = (i - 1) / n * math.pi * 2.0
                spawn_orb(e.x + math.sin(a) * 1.0, e.z + math.cos(a) * 1.0,
                          math.sin(a) * 6.8, math.cos(a) * 6.8, e.damage * 0.7, 0.30, 3.6, e.def.color)
            end
            sfx("spit")
            pat.step += 1
            if pat.step >= pat.total then
                end_pattern(e)
            else
                pat.sub = "wait"
                pat.gap_t = 0.55
            end
        end
    else
        end_pattern(e)
    end
end

local function pat_summon(e, dt)
    local pat = e.pat
    if pat.step == 0 then
        pat.step = 1
        pat.gap_t = 0.45
    end
    pat.gap_t -= dt
    if pat.gap_t <= 0.0 then
        local adds = 0
        for _, o in ipairs(state.enemies) do
            if o.alive and not o.boss then
                adds += 1
            end
        end
        if adds < 4 then
            local kind, count = e.def.summons[1], e.def.summons[2]
            for i = 1, count do
                local x, z = free_position(3.5, 2.0)
                queue_spawn(kind, x, z, 0.5 + i * 0.12, false)
            end
            sfx("summon")
        end
        end_pattern(e)
    end
end

local function pat_beams(e, dt)
    local pat = e.pat
    local pl = state.player
    if not pat.armed then
        pat.armed = true
        pat.wind_t = 0.85
        pat.angle = math.atan2(pl.x - e.x, pl.z - e.z) + math.pi * 0.5
        pat.spin = (rnd() < 0.5 and -1.0 or 1.0) * (e.phase == 2 and 0.95 or 0.75)
        pat.t = 0.0
    end
    if pat.wind_t > 0.0 then
        pat.wind_t -= dt
        for i = 1, pat.count do
            local a = pat.angle + (i - 1) * (math.pi * 2.0 / pat.count)
            push_line(e.x, e.z, a, 20.0, 0.5, e.def.core, 1.0 - pat.wind_t / 0.85, 0.8)
        end
        return
    end
    pat.t += dt
    pat.angle += pat.spin * dt
    for i = 1, pat.count do
        local a = pat.angle + (i - 1) * (math.pi * 2.0 / pat.count)
        local dx, dz = math.sin(a), math.cos(a)
        local rx, rz = pl.x - e.x, pl.z - e.z
        local along = rx * dx + rz * dz
        local perp = math.abs(rx * dz - rz * dx)
        if along > 0.6 and perp < 0.65 then
            player_hurt(e.damage * 0.75, e.x, e.z)
        end
    end
    if pat.t >= pat.dur then
        end_pattern(e)
    end
end

local function pat_nova(e, dt)
    local pat = e.pat
    if pat.step >= pat.total then
        end_pattern(e)
        return
    end
    if pat.step == 0 and pat.gap_t <= 0.0 then
        pat.gap_t = 0.30
    end
    pat.gap_t -= dt
    if pat.gap_t <= 0.0 then
        state.hazards[#state.hazards + 1] = {
            x = e.x, z = e.z, r = 0.9, speed = 7.2, max_r = 15.0, dmg = e.damage * 0.8, hit = false,
        }
        sfx("nova")
        pat.step += 1
        pat.gap_t = 0.85
    end
end

local PATTERNS = {
    slam = pat_slam, charge = pat_charge, ring = pat_ring, spiral = pat_spiral,
    lance = pat_lance, blink = pat_blink, summon = pat_summon, beams = pat_beams, nova = pat_nova,
}

update_boss = function(e, dt)
    local def = e.def
    local p = state.player
    if e.dying then
        e.t -= dt
        e.vx, e.vz = 0.0, 0.0
        e.boom_t = (e.boom_t or 0.0) - dt
        if e.boom_t <= 0.0 then
            e.boom_t = 0.16
            local a = rnd() * math.pi * 2.0
            local r = rnd() * 1.6
            gfx.emit(e.x + math.cos(a) * r, 1.2, e.z + math.sin(a) * r, 16,
                     def.color[1], def.color[2], def.color[3], 2.0, 9.0, 0.2, 0.7)
            add_shake(0.14)
        end
        if e.t <= 0.0 then
            kill_enemy(e)
        end
        return
    end
    if e.phase == 1 and e.hp <= e.max_hp * 0.5 then
        e.phase = 2
        e.pat = nil
        e.state = "idle"
        e.idle_t = 0.9
        e.vx, e.vz = 0.0, 0.0
        set_banner(tr("banner.p2"), tr("banner.p2_sub"), def.core, 2.2)
        fx.add_ring(e.x, e.z, 1.0, 8.0, def.core, { life = 0.6, thick = 0.42 })
        gfx.emit(e.x, 1.4, e.z, 50, def.core[1], def.core[2], def.core[3], 2.0, 10.0, 0.2, 0.9)
        add_shake(0.4)
        trigger_shockwave(0.6, 0.7)
        sfx("phase")
    end
    if e.state == "intro" then
        e.t -= dt
        e.vx, e.vz = 0.0, 0.0
        if e.t <= 0.0 then
            e.state = "idle"
            e.idle_t = 0.5
        end
        return
    end
    if e.state == "idle" then
        local sp = def.speed * (e.phase == 2 and 1.25 or 1.0)
        seek(e, p.x, p.z, sp)
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        e.idle_t -= dt
        if e.idle_t <= 0.0 then
            start_pattern(e)
        end
        return
    end
    if e.state == "pat" and e.pat then
        e.yaw = math.atan2(p.x - e.x, p.z - e.z)
        local fn = PATTERNS[e.pat.name]
        if fn then
            fn(e, dt)
        else
            end_pattern(e)
        end
    end
end

-- ============================ enemies / hazards ============================

local function update_hazards(dt)
    local p = state.player
    local keep = {}
    for _, h in ipairs(state.hazards) do
        h.r += h.speed * dt
        if not h.hit and math.abs(mathx.dist2(p.x, p.z, h.x, h.z) - h.r) < 0.55 then
            h.hit = true
            player_hurt(h.dmg, h.x, h.z)
        end
        if h.r < h.max_r then
            keep[#keep + 1] = h
        end
    end
    state.hazards = keep
end

update_enemies = function(dt)
    state.telegraphs = {}
    for _, e in ipairs(state.enemies) do
        if e.alive then
            e.flash = math.max(0.0, e.flash - dt)
            e.cd = math.max(0.0, e.cd - dt)
            e.wisp_cd = math.max(0.0, e.wisp_cd - dt)
            if e.chill_t > 0.0 then
                e.chill_t -= dt
            end
            if e.burn_t > 0.0 then
                e.burn_t -= dt
                e.burn_acc = (e.burn_acc or 0.0) + dt
                if e.burn_acc >= 0.25 then
                    e.burn_acc = 0.0
                    damage_enemy(e, e.burn_dps * 0.25, e.x, e.z, 0.0, "burn", true)
                end
            end
            if e.alive then
                if e.state == "spawn" then
                    e.t -= dt
                    if e.t <= 0.0 then
                        e.state = "chase"
                    end
                elseif e.boss then
                    update_boss(e, dt)
                else
                    local fn = AI[e.kind]
                    if fn then
                        fn(e, dt)
                    end
                end
            end
            if e.alive then
                local slow = 1.0
                if e.chill_t > 0.0 then
                    slow = math.max(0.45, 0.72 - 0.10 * state.stats.chill)
                end
                e.x += (e.vx * slow + e.kx) * dt
                e.z += (e.vz * slow + e.kz) * dt
                e.kx = mathx.damp(e.kx, 0.0, 9.0, dt)
                e.kz = mathx.damp(e.kz, 0.0, 9.0, dt)
                if not e.boss then
                    resolve_pillars(e, e.radius)
                end
                clamp_room(e, e.radius)
            end
        end
    end

    -- Soft separation so packs do not stack into one blob.
    local n = #state.enemies
    for i = 1, n do
        local a = state.enemies[i]
        if a.alive and not a.boss and a.state ~= "spawn" then
            for j = i + 1, n do
                local b = state.enemies[j]
                if b.alive and not b.boss and b.state ~= "spawn" then
                    local dx, dz = b.x - a.x, b.z - a.z
                    local d = mathx.len2(dx, dz)
                    local min_d = a.radius + b.radius + 0.08
                    if d < min_d and d > 1e-4 then
                        local push = (min_d - d) * 0.5
                        local nx, nz = dx / d, dz / d
                        a.x -= nx * push
                        a.z -= nz * push
                        b.x += nx * push
                        b.z += nz * push
                    end
                end
            end
        end
    end

    local keep = {}
    for _, e in ipairs(state.enemies) do
        if e.alive then
            keep[#keep + 1] = e
        end
    end
    state.enemies = keep
    update_hazards(dt)
end

-- ============================ room flow / rewards / doors ============================

local function count_alive()
    local n = #state.pending_spawns
    for _, e in ipairs(state.enemies) do
        if e.alive then
            n += 1
        end
    end
    return n
end

count_threats = count_alive

update_room_flow = function(dt)
    if state.mode ~= "playing" then
        return
    end
    for i = #state.pending_spawns, 1, -1 do
        local s = state.pending_spawns[i]
        s.t -= dt
        if s.t <= 0.0 then
            table.remove(state.pending_spawns, i)
            spawn_enemy(s.kind, s.x, s.z, s.elite)
        end
    end
    if state.room_active and count_alive() == 0 then
        if state.wave_index < #state.waves then
            state.wave_timer -= dt
            if state.wave_timer <= 0.0 then
                state.wave_index += 1
                queue_wave(state.waves[state.wave_index])
                state.wave_timer = 0.55
                if state.wave_index > 1 then
                    set_banner(tf("banner.wave", state.wave_index), tr("depth." .. state.depth .. ".name"),
                               state.theme.trim, 1.2)
                end
            end
        else
            on_room_cleared()
        end
    end
end

update_reward = function(dt)
    local p = state.player
    local r = state.reward
    if r and not r.taken and state.mode == "playing" then
        r.t += dt
        if r.t > 0.45 and mathx.dist2(p.x, p.z, r.x, r.z) < 1.75 then
            if r.kind == "boon" then
                r.taken = true
                open_choice(r.rare)
            elseif r.kind == "rest" then
                r.taken = true
                local heal = math.floor(p.max_hp * 0.40)
                p.hp = math.min(p.max_hp, p.hp + heal)
                fx.add_popup(p.x, 1.9, p.z, "+" .. heal, { 0.4, 1.0, 0.6 }, 1.4)
                fx.add_ring(r.x, r.z, 0.5, 4.0, { 0.4, 1.0, 0.6 }, { life = 0.5, thick = 0.3 })
                gfx.emit(r.x, 1.2, r.z, 30, 0.4, 1.0, 0.6, 1.5, 7.0, 0.16, 0.8)
                sfx("heal")
            elseif r.kind == "shop" then
                r.taken = true
                open_shop()
            elseif r.kind == "portal" then
                r.taken = true
                if state.depth >= D.DEPTH_COUNT then
                    finish_run(true)
                else
                    state.transition = { depth = state.depth + 1, phase = "out", t = 0.0 }
                    sfx("descend")
                end
            end
        end
    end
    if state.mode == "playing" and not state.transition then
        for _, side in ipairs(SIDE_ORDER) do
            local d = state.doors[side]
            if d and d.open then
                local sd = SIDE[side]
                local near_axis = (sd.ax == "x") and (math.abs(p.x) < D.DOOR_HALF - 0.25)
                    or (math.abs(p.z) < D.DOOR_HALF - 0.25)
                local along = (sd.ax == "x") and (p.z * sd.sign) or (p.x * sd.sign)
                if near_axis and along > ROOM_HALF - 0.85 then
                    begin_transition(d.room, Map.OPPOSITE[side])
                    break
                end
            end
        end
    end
end

-- ============================ autopilot ============================

local AP_BOON_PRIORITY = {
    "multishot", "chain", "pierce", "crit", "might", "ember", "orbit", "ricochet", "burn",
    "volatile", "dashnova", "nova", "ward", "vamp", "swift", "greed", "chill", "glass",
}

local function ap_pick_boon()
    local choice = state.choice
    if not choice then
        return nil
    end
    local best, best_score = 1, -1
    for i, b in ipairs(choice.options) do
        local score = 0
        for rank, id in ipairs(AP_BOON_PRIORITY) do
            if id == b.id then
                score = 100 - rank * 3
            end
        end
        if score > best_score then
            best_score = score
            best = i
        end
    end
    return best
end

autopilot = function(dt)
    local p = state.player
    local s = state.stats
    local ctl = {
        mx = 0.0, mz = 0.0,
        aim_x = p.x + math.sin(p.yaw), aim_z = p.z + math.cos(p.yaw),
        fire = false, nova = false, dash = false, ult = false,
    }
    local best, bd = nil, 1e9
    for _, e in ipairs(state.enemies) do
        if e.alive and e.state ~= "spawn" and not e.dying then
            local d = mathx.dist2(p.x, p.z, e.x, e.z)
            if d < bd then
                bd, best = d, e
            end
        end
    end

    local threat = false
    local dodge_x, dodge_z = 0.0, 0.0
    for _, t in ipairs(state.telegraphs or {}) do
        if t.kind == "disc" then
            if t.progress > 0.35 and mathx.dist2(p.x, p.z, t.x, t.z) < t.r + 0.6 then
                threat = true
                local dx, dz = p.x - t.x, p.z - t.z
                local l = mathx.len2(dx, dz)
                if l > 1e-3 then
                    dodge_x += dx / l
                    dodge_z += dz / l
                else
                    dodge_x += 1.0
                end
            end
        else
            local dx, dz = math.sin(t.yaw), math.cos(t.yaw)
            local rx, rz = p.x - t.x, p.z - t.z
            local along = rx * dx + rz * dz
            local perp = rx * dz - rz * dx
            if t.progress > 0.35 and along > -0.5 and along < t.length + 0.5
                and math.abs(perp) < t.width * 0.5 + 0.7 then
                threat = true
                local sgn = perp >= 0.0 and 1.0 or -1.0
                dodge_x += dz * sgn
                dodge_z += -dx * sgn
            end
        end
    end
    for _, h in ipairs(state.hazards or {}) do
        local d = mathx.dist2(p.x, p.z, h.x, h.z)
        if d > h.r and d - h.r < 1.7 then
            threat = true
            local dx, dz = p.x - h.x, p.z - h.z
            local l = mathx.len2(dx, dz)
            if l > 1e-3 then
                dodge_x += dx / l
                dodge_z += dz / l
            end
        end
    end
    for _, v in ipairs(state.vents or {}) do
        if v.t > D.VENT.idle - 0.7 then
            local d = mathx.dist2(p.x, p.z, v.x, v.z)
            if d < D.VENT.radius + 1.1 then
                local dx, dz = p.x - v.x, p.z - v.z
                local l = mathx.len2(dx, dz)
                if l > 1e-3 then
                    ctl.mx += dx / l * 2.0
                    ctl.mz += dz / l * 2.0
                end
            end
        end
    end

    if best then
        local lead = bd / BOLT_SPEED
        ctl.aim_x = best.x + best.vx * lead
        ctl.aim_z = best.z + best.vz * lead
        ctl.fire = true
        local dx, dz = best.x - p.x, best.z - p.z
        local l = mathx.len2(dx, dz)
        local nx, nz = 0.0, 1.0
        if l > 1e-3 then
            nx, nz = dx / l, dz / l
        end
        state.ap_flip = (state.ap_flip or 0.0) - dt
        if state.ap_flip <= 0.0 then
            state.ap_flip = rnd_range(0.9, 2.0)
            state.ap_strafe = -(state.ap_strafe or 1.0)
        end
        local want = best.boss and 6.5 or 5.4
        local radial = 0.0
        if l > want + 1.0 then
            radial = 1.0
        elseif l < want - 1.0 then
            radial = -1.0
        end
        local st = state.ap_strafe or 1.0
        ctl.mx += nx * radial - nz * st * 0.75
        ctl.mz += nz * radial + nx * st * 0.75
        local near = 0
        for _, e in ipairs(state.enemies) do
            if e.alive and e.state ~= "spawn"
                and mathx.dist2(p.x, p.z, e.x, e.z) < s.nova_radius + e.radius then
                near += 1
            end
        end
        if p.nova_cd <= 0.0 and (near >= 2 or (best.boss and l < s.nova_radius)) then
            ctl.nova = true
        end
        if p.gauge >= ULT_MAX and (best.boss or near >= 3) then
            ctl.ult = true
        end
    elseif #state.pending_spawns == 0 then
        local target_x, target_z = nil, nil
        local pk_best, pk_d = nil, 7.0
        for _, pk in ipairs(state.pickups) do
            if pk.alive then
                local d = mathx.dist2(p.x, p.z, pk.x, pk.z)
                if d < pk_d then
                    pk_d, pk_best = d, pk
                end
            end
        end
        if pk_best then
            target_x, target_z = pk_best.x, pk_best.z
        elseif state.reward and not state.reward.taken then
            target_x, target_z = state.reward.x, state.reward.z
        else
            local room = state.room
            local next_room = room and room.to_boss
            if next_room then
                for _, side in ipairs(SIDE_ORDER) do
                    if room.doors[side] == next_room then
                        local sd = SIDE[side]
                        target_x = sd.ax == "x" and 0.0 or (sd.x - sd.sign * 0.2)
                        target_z = sd.ax == "z" and 0.0 or (sd.z - sd.sign * 0.2)
                    end
                end
            end
        end
        if target_x and target_z then
            local dx, dz = target_x - p.x, target_z - p.z
            local l = mathx.len2(dx, dz)
            if l > 0.15 then
                ctl.mx += dx / l
                ctl.mz += dz / l
            end
            ctl.aim_x, ctl.aim_z = target_x, target_z
        end
    end

    for _, pl in ipairs(state.pillars) do
        local dx, dz = p.x - pl.x, p.z - pl.z
        local d = mathx.len2(dx, dz)
        if d < pl.r + 1.1 and d > 1e-3 then
            ctl.mx += dx / d * 0.9
            ctl.mz += dz / d * 0.9
        end
    end

    if threat and p.dash_cd <= 0.0 and p.dash_t <= 0.0 then
        local l = mathx.len2(dodge_x, dodge_z)
        if l > 1e-3 then
            ctl.mx, ctl.mz = dodge_x / l, dodge_z / l
            ctl.dash = true
        end
    end
    local l2 = mathx.len2(ctl.mx, ctl.mz)
    if l2 > 1.0 then
        ctl.mx, ctl.mz = ctl.mx / l2, ctl.mz / l2
    end
    return ctl
end

-- ============================ visuals ============================

local function paint_box(box, r, g, b, rough, metal, em, alpha)
    local key = r .. "|" .. g .. "|" .. b .. "|" .. em .. "|" .. alpha
    if box._pk == key then
        return
    end
    box._pk = key
    set_mat(box, r, g, b, rough, metal, em, alpha)
end

local function update_player_visuals(dt)
    local p = state.player
    local pv = state.pv
    local t = state.visual_time
    local speed = mathx.len2(p.vx, p.vz)
    p.bob_amp = mathx.damp(p.bob_amp or 0.0, mathx.clamp(speed / BASE_SPEED, 0.0, 1.0), 6.0, dt)
    p.bob_t = (p.bob_t or 0.0) + dt * (0.6 + p.bob_amp)
    local bob = math.sin(p.bob_t * 11.0) * 0.05 * p.bob_amp
    local fx_, fz_ = math.sin(p.yaw), math.cos(p.yaw)
    local rx, rz = fz_, -fx_
    gfx.move(pv.body, p.x, 0.80 + bob, p.z, p.yaw)
    gfx.move(pv.core, p.x + fx_ * 0.20, 1.02 + bob, p.z + fz_ * 0.20, p.yaw)
    gfx.move(pv.head, p.x, 1.58 + bob, p.z, p.yaw)
    gfx.move(pv.hat, p.x, 1.86 + bob, p.z, p.yaw)
    gfx.move(pv.staff, p.x + fx_ * 0.55 + rx * 0.34, 1.02 + bob, p.z + fz_ * 0.55 + rz * 0.34, p.yaw)
    local glow = 2.0 + (p.muzzle or 0.0) * 30.0
    gfx.move(pv.tip, p.x + fx_ * 1.02 + rx * 0.34, 1.08 + bob, p.z + fz_ * 1.02 + rz * 0.34, p.yaw)
    local fl = mathx.clamp(p.flash / 0.30, 0.0, 1.0)
    local od = state.overdrive > 0.0 and 1.0 or 0.0
    paint_box(pv.body, 0.10 + fl * 0.9 + od * 0.2, 0.07 + fl * 0.3 + od * 0.12, 0.12 + fl * 0.3, 0.35, 0.45,
              0.50 + fl * 1.2 + od * 0.5, 1.0)
    paint_box(pv.core, 1.0, 0.72 - od * 0.2, 0.30 + od * 0.5, 0.2, 0.05, 2.0 + fl, 1.0)
    paint_box(pv.tip, 1.0, 0.78, 0.34, 0.2, 0.0, glow, 1.0)
    local inv = (p.invuln > 0.0 and p.dash_t <= 0.0) and (0.55 + 0.45 * math.sin(t * 40.0)) or 1.0
    paint_box(pv.hat, 0.06, 0.05, 0.10, 0.35, 0.45, 0.35, inv)
    -- Ground halo: a rotating rune ring so the walker always reads against the dark floor.
    for i = 1, 6 do
        local a = t * 1.1 + (i - 1) / 6.0 * math.pi * 2.0
        gfx.move(pv.halo[i], p.x + math.sin(a) * 0.80, FLOOR_Y + 0.05, p.z + math.cos(a) * 0.80, a)
        paint_box(pv.halo[i], 1.0, 0.78, 0.36, 0.2, 0.0, 1.1 + od * 0.9 + fl * 0.8, 0.9)
    end
    -- Ward lattice: two arcs orbiting the player while a charge is ready.
    for i = 1, 2 do
        local wv = state.ward_vis[i]
        if p.ward > 0 then
            local a = t * 2.4 + (i - 1) * math.pi
            gfx.move(wv, p.x + math.cos(a) * 0.95, 0.95, p.z + math.sin(a) * 0.95, -a)
            paint_box(wv, 0.62, 0.90, 1.0, 0.2, 0.1, 1.8, 0.9)
        else
            gfx.park(wv)
        end
    end
    gfx.light(p.x, 1.5, p.z, 10.0, 1.0, 0.72, 0.42, 1.5)
end

local function update_enemy_visuals(dt)
    local t = state.visual_time
    for _, e in ipairs(state.enemies) do
        if e.alive then
            local flash = e.flash > 0.0
            if e.boss then
                local bp = state.boss_parts
                local s = e.size
                local rise = e.state == "intro" and mathx.clamp(1.0 - e.t / 1.3, 0.0, 1.0) or 1.0
                local y = 0.95 * s * rise
                gfx.move(bp.body, e.x, y, e.z, e.yaw)
                gfx.move(bp.core, e.x, y + 0.42 * s, e.z, e.yaw)
                gfx.move(bp.crown, e.x, y + 0.95 * s, e.z, e.yaw + t * 0.8)
                gfx.move(bp.blade_a, e.x, 1.15, e.z, t * 2.2 + e.pat_index)
                gfx.move(bp.blade_b, e.x, 1.35, e.z, -t * 1.7)
                local c = e.def.color
                local core = e.def.core
                local k = flash and 1.0 or 0.0
                paint_box(bp.body, c[1] * 0.22 + k * 0.08, c[2] * 0.22 + k * 0.07, c[3] * 0.22 + k * 0.07, 0.3, 0.45,
                          0.18 + k * 0.16, 1.0)
                paint_box(bp.core, core[1], core[2], core[3], 0.2, 0.05, 1.6 + k * 0.4, 1.0)
                paint_box(bp.crown, c[1], c[2], c[3], 0.2, 0.2, 0.75 + k * 0.3, 1.0)
                paint_box(bp.blade_a, core[1] * 0.9, core[2] * 0.7, core[3] * 0.5, 0.2, 0.0, 1.0 + k * 0.3, 1.0)
                paint_box(bp.blade_b, c[1], c[2], c[3], 0.2, 0.0, 1.0 + k * 0.3, 1.0)
                for i = 1, 4 do
                    local bb = state.boss_beams[i]
                    local pat = e.pat
                    if pat and pat.name == "beams" and pat.armed and pat.wind_t <= 0.0 and i <= pat.count then
                        local a = pat.angle + (i - 1) * (math.pi * 2.0 / pat.count)
                        local dx, dz = math.sin(a), math.cos(a)
                        gfx.move(bb, e.x + dx * 10.0, 0.9, e.z + dz * 10.0, a)
                        scale_box(bb, 0.9, 0.5, 20.0)
                        paint_box(bb, core[1], core[2], core[3], 0.2, 0.0, 2.0, 0.85)
                    else
                        gfx.park(bb)
                    end
                end
                gfx.light(e.x, 3.6, e.z, 11.0, core[1], core[2], core[3], 0.75)
            else
                local pool = e.pool
                local s = e.size
                local rise = e.state == "spawn" and mathx.clamp(1.0 - e.t / 0.55, 0.0, 1.0) or 1.0
                local y = 0.60 * s * rise
                local es = EXTRA_STYLE[e.kind] or { 0.3, 0.3, 0.3, 0.0, 0.2, 0.3 }
                local fwd = es[6] * s
                local up = es[5] * s
                gfx.move(pool.bodies[e.idx], e.x, y, e.z, e.yaw)
                gfx.move(pool.cores[e.idx], e.x, y + 0.30 * s + 0.06, e.z, e.yaw)
                gfx.move(pool.extras[e.idx], e.x + math.sin(e.yaw) * fwd, y + up, e.z + math.cos(e.yaw) * fwd, e.yaw)
                if flash or e._flash_on then
                    e._flash_on = flash
                    local c = e.def.color
                    local k = flash and 1.0 or 0.0
                    local bk = (e.elite and 0.72 or 0.60)
                    set_mat(pool.bodies[e.idx], c[1] * bk + k * 0.30, c[2] * bk + k * 0.30, c[3] * bk + k * 0.30,
                            0.36, 0.25, 0.62 + k * 0.70, 1.0)
                end
                if e.elite then
                    gfx.light(e.x, 1.2, e.z, 5.0, 1.0, 0.82, 0.30, 0.9)
                end
            end
        end
    end
end

local function update_entity_visuals(dt)
    local t = state.visual_time
    -- Bolts: head + fading tail.
    for _, b in ipairs(state.bolts) do
        if b.alive then
            local yaw = math.atan2(b.vx, b.vz)
            gfx.move(b.head, b.x, 0.98, b.z, yaw)
            local l = mathx.len2(b.vx, b.vz)
            if l > 1e-3 then
                gfx.move(b.tail, b.x - b.vx / l * 0.62, 0.98, b.z - b.vz / l * 0.62, yaw)
            end
        else
            gfx.park(b.head)
            gfx.park(b.tail)
        end
    end
    for _, o in ipairs(state.orbs) do
        if o.alive then
            gfx.move(o.box, o.x, 0.95 + math.sin(t * 6.0 + o.phase) * 0.06, o.z, o.spin)
        else
            gfx.park(o.box)
        end
    end
    for _, pk in ipairs(state.pickups) do
        if pk.alive then
            gfx.move(pk.box, pk.x, 0.55 + math.sin(t * 5.0 + pk.x) * 0.08, pk.z, t * 3.0 + pk.z)
        else
            gfx.park(pk.box)
        end
    end
    -- Expanding hazard rings (boss novas).
    for i = 1, 28 do
        local box = state.hazard_vis[i]
        local ring = math.floor((i - 1) / 14) + 1
        local seg = (i - 1) % 14
        local h = state.hazards[ring]
        if h then
            local a = seg / 14.0 * math.pi * 2.0 + t * 0.6
            local radius = h.r - (ring - 1) * 0.22
            gfx.move(box, h.x + math.sin(a) * radius, 0.26, h.z + math.cos(a) * radius, a)
            scale_box(box, math.max(0.2, radius * 0.50), 0.14, 0.30)
            paint_box(box, 1.0, 0.36, 0.72, 0.2, 0.0, 2.4, 0.9)
        else
            gfx.park(box)
        end
    end
end

local function update_door_visuals(dt)
    local t = state.visual_time
    for _, side in ipairs(SIDE_ORDER) do
        local dv = state.door_vis[side]
        local d = state.doors[side]
        if d then
            local sd = SIDE[side]
            local rtype = D.ROOM_TYPES[d.room.type] or D.ROOM_TYPES.combat
            local c = d.open and rtype.color or { 0.85, 0.20, 0.24 }
            local ax, az = (sd.ax == "x") and 1.0 or 0.0, (sd.ax == "z") and 1.0 or 0.0
            local off = D.DOOR_HALF + 0.26
            gfx.move(dv.posts[1], sd.x - ax * off, 1.3, sd.z - az * off, 0.0)
            gfx.move(dv.posts[2], sd.x + ax * off, 1.3, sd.z + az * off, 0.0)
            paint_box(dv.posts[1], 0.10, 0.10, 0.14, 0.35, 0.5, 0.4, 1.0)
            paint_box(dv.posts[2], 0.10, 0.10, 0.14, 0.35, 0.5, 0.4, 1.0)
            local cx = sd.x - sd.sign * (sd.ax == "z" and 1.3 or 0.0)
            local cz = sd.z - sd.sign * (sd.ax == "x" and 1.3 or 0.0)
            local spin = d.open and t * 1.3 or 0.0
            for i = 1, 8 do
                local a = (i - 1) / 8.0 * math.pi * 2.0 + spin
                gfx.move(dv.ring[i], cx + math.sin(a) * 1.18, FLOOR_Y + 0.05, cz + math.cos(a) * 1.18, a)
                scale_box(dv.ring[i], 0.86, 0.06, 0.13)
                paint_box(dv.ring[i], c[1], c[2], c[3], 0.2, 0.0, d.open and 1.5 or 0.8, d.open and 1.0 or 0.6)
            end
            -- Portal curtain across the opening.
            local csx = sd.ax == "x" and D.DOOR_HALF * 2.0 or 0.14
            local csz = sd.ax == "z" and D.DOOR_HALF * 2.0 or 0.14
            gfx.move(dv.plate, sd.x, 1.25, sd.z, 0.0)
            scale_box(dv.plate, csx, 2.3, csz)
            paint_box(dv.plate, c[1], c[2], c[3], 0.3, 0.0, d.open and 1.5 or 0.7, d.open and 0.34 or 0.22)
            if not d.open then
                gfx.move(dv.barrier, sd.x, 1.05, sd.z, 0.0)
                scale_box(dv.barrier, csx * 1.02, 0.26, csz + 0.10)
                paint_box(dv.barrier, 1.0, 0.22, 0.26, 0.3, 0.2, 1.6, 0.9)
            else
                gfx.park(dv.barrier)
            end
        else
            for i = 1, 2 do
                gfx.park(dv.posts[i])
            end
            for i = 1, 8 do
                gfx.park(dv.ring[i])
            end
            gfx.park(dv.barrier)
            gfx.park(dv.plate)
        end
    end
end

local function update_reward_visuals(dt)
    local t = state.visual_time
    local r = state.reward
    local altar = state.altar
    local kind = (r and not r.taken) and r.kind or nil
    if kind == "boon" or kind == "shop" or kind == "rest" then
        local c = kind == "boon" and { 1.0, 0.80, 0.36 }
            or (kind == "shop" and { 0.40, 0.88, 1.0 } or { 0.44, 1.0, 0.66 })
        local rise = mathx.clamp(r.t / 0.35, 0.0, 1.0)
        gfx.move(altar.base, r.x, 0.30 * rise, r.z, 0.0)
        paint_box(altar.base, 0.12, 0.10, 0.16, 0.4, 0.5, 0.4, 1.0)
        for i = 1, 3 do
            local a = t * 1.4 + (i - 1) * (math.pi * 2.0 / 3.0)
            local gy = 1.15 + math.sin(t * 2.4 + i) * 0.10
            gfx.move(altar.gems[i], r.x + math.cos(a) * 0.55, gy * rise, r.z + math.sin(a) * 0.55, a)
            paint_box(altar.gems[i], c[1], c[2], c[3], 0.2, 0.1, 2.2, 1.0)
        end
        gfx.light(r.x, 1.6, r.z, 8.0, c[1], c[2], c[3], 1.5)
        for i = 1, 14 do
            gfx.park(state.sigil[i])
        end
    elseif kind == "portal" then
        gfx.park(altar.base)
        for i = 1, 3 do
            gfx.park(altar.gems[i])
        end
        local c = { 1.0, 0.40, 0.74 }
        for i = 1, 14 do
            local outer = i <= 9
            local a = (i - 1) / (outer and 9.0 or 5.0) * math.pi * 2.0 + t * (outer and 0.9 or -1.5)
            local radius = outer and 2.0 or 1.05
            gfx.move(state.sigil[i], math.sin(a) * radius, FLOOR_Y + 0.06, math.cos(a) * radius, a)
            scale_box(state.sigil[i], outer and 1.45 or 1.1, 0.08, 0.24)
            paint_box(state.sigil[i], c[1], c[2], c[3], 0.2, 0.0, 2.3, 1.0)
        end
        gfx.light(0.0, 1.4, 0.0, 10.0, c[1], c[2], c[3], 1.8)
    else
        gfx.park(altar.base)
        for i = 1, 3 do
            gfx.park(altar.gems[i])
        end
        for i = 1, 14 do
            gfx.park(state.sigil[i])
        end
    end
end

local function update_decor(dt)
    local t = state.visual_time
    local T = state.theme
    -- Floor rune rings.
    for i = 1, 16 do
        local box = state.rune_rings[i]
        local inner = box._inner
        local radius = inner and 1.9 or 3.1
        local a = (inner and (i - 9) or i) / 8.0 * math.pi * 2.0 + t * (inner and -0.35 or 0.22)
        gfx.move(box, math.sin(a) * radius, FLOOR_Y + 0.03, math.cos(a) * radius, a)
        scale_box(box, inner and 1.2 or 2.0, 0.04, 0.10)
        paint_box(box, T.trim[1] * 0.5, T.trim[2] * 0.5, T.trim[3] * 0.5, 0.3, 0.0, 0.9, 0.8)
    end
    -- Brazier flames + lights.
    for _, bz in ipairs(state.braziers or {}) do
        local flick = 0.75 + 0.25 * math.sin(t * 9.0 + bz.phase) + 0.12 * math.sin(t * 23.0 + bz.phase * 2.0)
        paint_box(bz.box, T.trim[1], T.trim[2] * 0.82, T.trim[3] * 0.6, 0.2, 0.0, 1.0 + flick * 0.7, 1.0)
        gfx.light(bz.x, 1.9, bz.z, 9.0, T.trim[1], T.trim[2], T.trim[3], 1.1 * flick)
        if math.sin(t * 3.1 + bz.phase * 3.0) > 0.92 then
            gfx.emit(bz.x, 1.5, bz.z, 2, T.trim[1], T.trim[2], T.trim[3], 0.6, 2.2, 0.10, 0.7)
        end
    end
    -- Pillar crystals glow.
    for i, pl in ipairs(state.pillars) do
        if i <= 6 then
            gfx.light(pl.x, 1.6, pl.z, 6.5, pl.color[1], pl.color[2], pl.color[3], 0.85)
        end
    end
    -- Ambient embers drifting up through the vault.
    state.ember_t = (state.ember_t or 0.0) - dt
    if state.ember_t <= 0.0 then
        state.ember_t = 0.085
        local ax = (hash01(t * 3.71 + 0.3) - 0.5) * ROOM_HALF * 1.8
        local az = (hash01(t * 5.33 + 1.7) - 0.5) * ROOM_HALF * 1.8
        gfx.emit(ax, FLOOR_Y + 0.12, az, 1, T.trim[1], T.trim[2], T.trim[3], 0.30, 1.10, 0.085, 1.7)
    end
    -- Vent core pulse.
    for _, v in ipairs(state.vents or {}) do
        local hot = v.t >= D.VENT.idle and 1.0 or 0.0
        local pulse = 0.7 + 0.3 * math.sin(t * 8.0 + v.x)
        paint_box(v.core, 1.0, 0.42, 0.14, 0.25, 0.0, (0.6 + hot * 1.6) * pulse, 1.0)
    end
    -- Spawn portals for queued enemies.
    for _, s in ipairs(state.pending_spawns) do
        if s.t < 0.75 then
            local c = s.kind == "boss" and (state.theme.trim) or { 1.0, 0.36, 0.50 }
            fx.add_disc(s.x, s.z, s.kind == "boss" and 2.6 or 1.0, c, 0.8, 1.0 - s.t / 0.75)
        end
    end
end

local function render_world(dt, in_title)
    update_camera(dt, in_title)
    local cam = state.cam
    moonlite.set_camera(cam.x, cam.y, cam.z, cam.tx, cam.ty, cam.tz)
    local p = state.player
    moonlite.set_listener(p.x, 1.4, p.z, 0.0, 0.0, -1.0)
    fx.begin_discs()
    for _, tg in ipairs(state.telegraphs or {}) do
        if tg.kind == "disc" then
            fx.add_disc(tg.x, tg.z, tg.r, tg.color, tg.alpha, tg.progress)
        else
            fx.add_line(tg.x, tg.z, tg.yaw, tg.length, tg.width, tg.color,
                        { mode = "warn", alpha = tg.alpha, em = 1.7, life = 0.06, ramp = 0.01, height = 0.05 })
        end
    end
    fx.end_discs()
    update_decor(dt)
    update_player_visuals(dt)
    update_enemy_visuals(dt)
    update_entity_visuals(dt)
    update_door_visuals(dt)
    update_reward_visuals(dt)
    fx.update(dt)
    update_post_fx(dt)
end

-- ============================ HUD ============================

local function text_center_at(cx, y, scale, text, r, g, b, a)
    local x = cx - ui.text_width(text, scale) * 0.5
    if x < 0.0 then
        x = 0.0
    end
    ui.text_shadow(x, y, scale, text, r, g, b, a)
end

local function draw_vignette(low_hp)
    if not low_hp then
        return
    end
    local w, h = ui.W, ui.H
    local a = 0.20 + 0.10 * math.sin(state.visual_time * 6.0)
    ui.rect(0, 0, w, 60, 0.9, 0.1, 0.14, a)
    ui.rect(0, h - 60, w, 60, 0.9, 0.1, 0.14, a)
    ui.rect(0, 60, 60, h - 120, 0.9, 0.1, 0.14, a * 0.6)
    ui.rect(w - 60, 60, 60, h - 120, 0.9, 0.1, 0.14, a * 0.6)
end

local function draw_minimap()
    local map = state.map
    if not map then
        return
    end
    local cell = 24
    local cols = map.maxx - map.minx + 1
    local rows = map.maxy - map.miny + 1
    local x0 = ui.W - 24 - cols * cell - 8
    local y0 = 64
    ui.panel(x0 - 10, y0 - 10, cols * cell + 20, rows * cell + 20, 0.55, 0.02, 0.028, 0.06)
    ui.rect(x0 - 10, y0 - 10, cols * cell + 20, 2, 0.35, 0.78, 1.0, 0.8)
    for _, r in ipairs(map.list) do
        local known = r.visited
        if not known then
            for _, side in ipairs(SIDE_ORDER) do
                local nb = r.doors[side]
                if nb and nb.visited then
                    known = true
                end
            end
        end
        local cx = x0 + (r.gx - map.minx) * cell
        local cy = y0 + (r.gy - map.miny) * cell
        if known then
            local rt = D.ROOM_TYPES[r.type] or D.ROOM_TYPES.combat
            local c = rt.color
            local k = r.visited and 1.0 or 0.35
            ui.rect(cx + 3, cy + 3, cell - 6, cell - 6, c[1] * k * 0.55, c[2] * k * 0.55, c[3] * k * 0.55, 0.95)
            ui.rect(cx + 3, cy + 3, cell - 6, 2, c[1] * k, c[2] * k, c[3] * k, 1.0)
            if r == state.room then
                ui.rect(cx + 1, cy + 1, cell - 2, cell - 2, 1.0, 1.0, 1.0, 0.9)
                ui.rect(cx + 4, cy + 4, cell - 8, cell - 8, c[1] * 0.5, c[2] * 0.5, c[3] * 0.5, 1.0)
            end
            ui.text(cx + cell * 0.5 - 4, cy + cell * 0.5 - 5, 0.72, rt.glyph, 1.0, 1.0, 1.0, r.visited and 1.0 or 0.6)
            -- Door stubs.
            for _, side in ipairs(SIDE_ORDER) do
                if r.doors[side] then
                    local sd = SIDE[side]
                    local dx = (sd.ax == "x") and 0.0 or (sd.sign * (cell * 0.5 - 2.0))
                    local dz = (sd.ax == "z") and 0.0 or (sd.sign * (cell * 0.5 - 2.0))
                    local hx = (sd.ax == "x") and 6.0 or 3.0
                    local hz = (sd.ax == "z") and 6.0 or 3.0
                    ui.rect(cx + cell * 0.5 + dx - hx * 0.5, cy + cell * 0.5 + dz - hz * 0.5, hx, hz,
                            0.75, 0.85, 1.0, 0.75)
                end
            end
        end
    end
end

local function draw_boon_list()
    local x0, y0 = 26, 150
    ui.text(x0, y0, 0.74, tr("hud.boons"), 0.62, 0.76, 0.90, 0.95)
    if #state.boon_list == 0 then
        ui.text(x0, y0 + 18, 0.70, tr("hud.no_boons"), 0.50, 0.60, 0.72, 0.85)
        return
    end
    for i, id in ipairs(state.boon_list) do
        local b = D.BOON_BY_ID[id]
        local col = i % 2
        local row = math.floor((i - 1) / 2)
        local bx = x0 + col * 150
        local by = y0 + 18 + row * 22
        ui.rect(bx, by, 18, 18, b.color[1] * 0.30, b.color[2] * 0.30, b.color[3] * 0.30, 0.95)
        ui.rect(bx, by, 18, 2, b.color[1], b.color[2], b.color[3], 1.0)
        ui.text(bx + 5, by + 3, 0.70, b.icon, 1.0, 1.0, 1.0, 1.0)
        ui.text(bx + 24, by + 3, 0.66, tr("boon." .. id .. ".name"), 0.86, 0.92, 1.0, 0.95)
        ui.text(bx + 136, by + 3, 0.66, "x" .. tostring(state.boons[id] or 1), b.color[1], b.color[2], b.color[3], 1.0)
    end
end

local function card_rect(i, count)
    local cw, ch = 300, 330
    local gap = 26
    local total = count * cw + (count - 1) * gap
    local x = (ui.W - total) * 0.5 + (i - 1) * (cw + gap)
    return x, (ui.H - ch) * 0.5 + 20, cw, ch
end

local function draw_choice_overlay()
    local ch = state.choice
    if not ch then
        return
    end
    local w, h = ui.W, ui.H
    ui.rect(0, 0, w, h, 0.008, 0.010, 0.026, 0.78)
    ui.text_center(72, 1.9, tr("choice.title"), 1.0, 0.86, 0.46, 1.0)
    ui.text_center(112, 0.86, tr("choice.sub"), 0.72, 0.82, 0.94, 0.95)
    for i, b in ipairs(ch.options) do
        local x, y, cw, chh = card_rect(i, #ch.options)
        local hover = ui.mx >= x and ui.mx <= x + cw and ui.my >= y and ui.my <= y + chh
        local rc = D.RARITY_COLOR[b.rarity]
        local lift = hover and 8.0 or 0.0
        ui.panel(x, y - lift, cw, chh, 0.94, 0.03, 0.04, 0.08)
        ui.rect(x, y - lift, cw, 4, rc[1], rc[2], rc[3], 1.0)
        ui.rect(x, y - lift + chh - 2, cw, 2, rc[1] * 0.5, rc[2] * 0.5, rc[3] * 0.5, 0.8)
        -- Icon plate.
        ui.rect(x + cw * 0.5 - 44, y - lift + 34, 88, 88, b.color[1] * 0.22, b.color[2] * 0.22, b.color[3] * 0.22, 0.95)
        ui.rect(x + cw * 0.5 - 44, y - lift + 34, 88, 3, b.color[1], b.color[2], b.color[3], 1.0)
        text_center_at(x + cw * 0.5, y - lift + 58, 3.0, b.icon, b.color[1], b.color[2], b.color[3], 1.0)
        text_center_at(x + cw * 0.5, y - lift + 138, 0.78, tr("rarity." .. b.rarity), rc[1], rc[2], rc[3], 1.0)
        text_center_at(x + cw * 0.5, y - lift + 162, 1.05, tr("boon." .. b.id .. ".name"), 0.96, 0.98, 1.0, 1.0)
        local desc = tr("boon." .. b.id .. ".desc")
        local wrapped = ui.wrap(desc, 26)
        local ly = y - lift + 198
        for line in string.gmatch(wrapped .. "\n", "(.-)\n") do
            text_center_at(x + cw * 0.5, ly, 0.82, line, 0.80, 0.88, 0.96, 0.95)
            ly += 20
        end
        local cur = state.boons[b.id] or 0
        local lvl_txt = cur == 0 and tr("choice.new") or tf("choice.level", cur, cur + 1)
        text_center_at(x + cw * 0.5, y - lift + 262, 0.80, lvl_txt, b.color[1], b.color[2], b.color[3], 1.0)
        ui.rect(x + cw * 0.5 - 22, y - lift + chh - 44, 44, 28, 0.10, 0.14, 0.22, 0.95)
        text_center_at(x + cw * 0.5, y - lift + chh - 37, 0.95, tostring(i), 1.0, 1.0, 1.0, 1.0)
        if hover and ui.clicked and ch.t > 0.25 then
            state.pending_pick = i
        end
    end
end

local function draw_shop_overlay()
    local sh = state.shop
    if not sh then
        return
    end
    local w, h = ui.W, ui.H
    ui.rect(0, 0, w, h, 0.008, 0.010, 0.026, 0.78)
    ui.text_center(72, 1.9, tr("shop.title"), 0.40, 0.88, 1.0, 1.0)
    ui.text_center(112, 0.86, tf("shop.sub", math.floor(state.gold)), 0.76, 0.86, 0.96, 0.95)
    for i, item in ipairs(sh.items) do
        local x, y, cw, chh = card_rect(i, #sh.items)
        local can = (not item.sold) and state.gold >= item.price
        local hover = ui.mx >= x and ui.mx <= x + cw and ui.my >= y and ui.my <= y + chh
        local label = item.kind == "heal" and tr("shop.heal") or (item.kind == "maxhp" and tr("shop.maxhp") or tr("shop.boon"))
        local col = item.kind == "heal" and { 0.44, 1.0, 0.66 } or (item.kind == "maxhp" and { 1.0, 0.55, 0.45 } or { 1.0, 0.80, 0.36 })
        ui.panel(x, y - (hover and can and 8.0 or 0.0), cw, chh, 0.94, 0.03, 0.04, 0.08)
        ui.rect(x, y, cw, 4, col[1], col[2], col[3], item.sold and 0.3 or 1.0)
        text_center_at(x + cw * 0.5, y + 70, 2.6, item.kind == "heal" and "+" or (item.kind == "maxhp" and "HP" or "?"),
                       col[1], col[2], col[3], item.sold and 0.35 or 1.0)
        text_center_at(x + cw * 0.5, y + 160, 1.0, label, 0.96, 0.98, 1.0, item.sold and 0.4 or 1.0)
        if item.sold then
            text_center_at(x + cw * 0.5, y + 214, 0.9, tr("shop.sold"), 0.6, 0.66, 0.76, 0.9)
        else
            text_center_at(x + cw * 0.5, y + 214, 1.2, tostring(item.price) .. " G", 1.0, 0.82, 0.34, 1.0)
            if not can then
                text_center_at(x + cw * 0.5, y + 250, 0.76, tr("shop.cant"), 1.0, 0.42, 0.46, 0.95)
            end
        end
        if hover and ui.clicked and can and sh.t > 0.25 then
            state.pending_buy = i
        end
    end
    local bw, bh = 200, 40
    local bx, by = (w - bw) * 0.5, h - 110
    if ui.button(bx, by, bw, bh, tr("shop.leave"), { scale = 0.92 }) then
        state.pending_leave = true
    end
end

local function draw_hud(inp)
    local p = state.player
    local w, h = ui.W, ui.H
    local vtime = state.visual_time
    local s = state.stats

    draw_vignette(state.mode == "playing" and p.hp / p.max_hp < 0.30)

    -- ---- top-left vitals ----
    ui.panel(24, 20, 344, 118, 0.62, 0.02, 0.028, 0.06)
    ui.rect(24, 20, 344, 2, 1.0, 0.62, 0.28, 0.85)
    ui.text(40, 26, 0.80, tr("hud.vital"), 0.92, 0.80, 0.62, 1.0)
    local hp_frac = math.max(0.0, p.hp) / p.max_hp
    local hp_r, hp_g, hp_b = 0.96, 0.36, 0.32
    if hp_frac < 0.34 then
        hp_r, hp_g, hp_b = 1.0, 0.22, 0.26
    end
    ui.bar(40, 48, 272, 16, hp_frac, hp_r, hp_g, hp_b, 0.08, 0.10, 0.15)
    ui.text(319, 48, 0.95, string.format("%d/%d", math.max(0, math.floor(p.hp)), p.max_hp), 0.9, 0.96, 1.0, 1.0)
    local full = p.gauge >= ULT_MAX
    local pulse = full and (0.82 + 0.18 * math.sin(vtime * 9.0)) or 1.0
    ui.bar(40, 72, 272, 10, p.gauge / ULT_MAX, 1.0 * pulse, 0.72 * pulse, 0.30 * pulse, 0.10, 0.09, 0.12)
    if full then
        ui.text(40, 87, 0.78, tr("hud.ember_full"), 1.0, 0.86, 0.45, 0.75 + 0.25 * math.sin(vtime * 9.0))
    else
        ui.text(40, 87, 0.78, tf("hud.ember_pct", math.floor(p.gauge)), 0.86, 0.78, 0.56, 1.0)
    end
    ui.text(214, 87, 0.78, tr("hud.gold") .. " " .. math.floor(state.gold), 1.0, 0.82, 0.34, 1.0)
    -- Dash / nova cooldown strips + ward pips.
    local dash_frac = 1.0 - mathx.clamp(p.dash_cd / math.max(0.01, s.dash_cd), 0.0, 1.0)
    ui.rect(40, 110, 130, 4, 0.08, 0.10, 0.16, 0.9)
    ui.rect(40, 110, 130 * dash_frac, 4, 0.42, 0.82, 1.0, 0.95)
    local nova_frac = 1.0 - mathx.clamp(p.nova_cd / math.max(0.01, s.nova_cd), 0.0, 1.0)
    ui.rect(182, 110, 130, 4, 0.08, 0.10, 0.16, 0.9)
    ui.rect(182, 110, 130 * nova_frac, 4, 1.0, 0.62, 0.28, 0.95)
    ui.text(40, 118, 0.62, tr("hud.dash"), 0.60, 0.72, 0.86, 0.9)
    ui.text(182, 118, 0.62, tr("hud.nova"), 0.92, 0.72, 0.56, 0.9)
    for i = 1, math.max(p.ward_max, 0) do
        local on = i <= p.ward
        ui.rect(322 + (i - 1) * 14, 108, 10, 10, on and 0.62 or 0.16, on and 0.90 or 0.20, on and 1.0 or 0.28, 1.0)
    end

    draw_boon_list()

    -- ---- top-centre depth / room / boss ----
    local room = state.room
    local rt = room and (D.ROOM_TYPES[room.type] or D.ROOM_TYPES.combat) or D.ROOM_TYPES.start
    ui.text_center(20, 1.02, tf("hud.depth", state.depth, D.DEPTH_COUNT), 0.90, 0.94, 1.0, 1.0)
    ui.text_center(43, 0.82, tr(rt.label) .. "   " .. tf("hud.time", state.game_time), rt.color[1], rt.color[2], rt.color[3], 0.95)
    if state.room_active and #state.waves > 0 and not state.boss then
        ui.text_center(64, 0.78, tf("hud.wave", math.max(1, state.wave_index), #state.waves) .. "   " .. tf("hud.foes", count_threats()),
                       0.70, 0.80, 0.92, 0.9)
    end
    local b = state.boss
    if b and b.alive then
        local bw = 560
        local bx = (w - bw) * 0.5
        ui.panel(bx - 18, 78, bw + 36, 56, 0.68, 0.04, 0.015, 0.035)
        ui.rect(bx - 18, 78, bw + 36, 2, b.def.color[1], b.def.color[2], b.def.color[3], 0.9)
        ui.text_center(83, 0.96, tr(b.def.name) .. (b.phase == 2 and ("  ·  " .. tr("hud.boss_p2")) or ""),
                       0.98, 0.86, 0.78, 1.0)
        ui.bar(bx, 108, bw, 14, math.max(0.0, b.hp) / b.max_hp, b.def.color[1], b.def.color[2], b.def.color[3], 0.10, 0.05, 0.09)
    end
    if state.overdrive > 0.0 then
        ui.text_center(140, 0.86, tr("hud.overdrive") .. "  " .. string.format("%.1f", state.overdrive), 1.0, 0.82, 0.36, 0.95)
    end
    if #state.vents > 0 and state.room_active then
        ui.text_center(h - 78, 0.76, tr("hud.vents"), 1.0, 0.62, 0.30, 0.75 + 0.2 * math.sin(vtime * 5.0))
    end

    draw_minimap()

    -- ---- banner ----
    if state.banner then
        local bn = state.banner
        local k = bn.t / bn.life
        local alpha = mathx.clamp(k * 6.0, 0.0, 1.0) * mathx.clamp((1.0 - k) * 3.5, 0.0, 1.0)
        local slide = (1.0 - mathx.ease_out(math.min(1.0, k * 4.0))) * 26.0
        local by = 176 - slide
        ui.rect(0, by - 14, w, 96, 0.01, 0.012, 0.03, 0.52 * alpha)
        ui.rect(0, by - 14, w, 2, bn.color[1], bn.color[2], bn.color[3], 0.85 * alpha)
        ui.rect(0, by + 80, w, 2, bn.color[1], bn.color[2], bn.color[3], 0.85 * alpha)
        ui.text_center(by + 2, 2.0, bn.title, 0.96 * alpha + 0.04, 0.97 * alpha + 0.03, 1.0, 1.0)
        ui.text_center(by + 46, 0.98, bn.sub, bn.color[1], bn.color[2], bn.color[3], alpha)
    end

    -- ---- world-space prompts (reward + door labels) ----
    if state.mode == "playing" then
        local r = state.reward
        if r and not r.taken then
            local sx, sy = fx.project(r.x, 2.6, r.z, state.cam, w, h)
            if sx and sy then
                local key = r.kind == "boon" and "prompt.boon" or (r.kind == "rest" and "prompt.rest"
                    or (r.kind == "shop" and "prompt.shop" or "prompt.portal"))
                text_center_at(sx, sy, 0.80, tr(key), 1.0, 0.92, 0.62, 0.95)
            end
        end
        for _, side in ipairs(SIDE_ORDER) do
            local d = state.doors[side]
            if d then
                local sd = SIDE[side]
                local sx, sy = fx.project(sd.x, 2.9, sd.z, state.cam, w, h)
                if sx and sy and sy > 70 and sy < h - 40 then
                    local drt = D.ROOM_TYPES[d.room.type] or D.ROOM_TYPES.combat
                    if d.open then
                        text_center_at(sx, sy, 0.74, tr(drt.label), drt.color[1], drt.color[2], drt.color[3], 0.95)
                    else
                        text_center_at(sx, sy, 0.66, tr("prompt.locked"), 0.95, 0.40, 0.44, 0.8)
                    end
                end
            end
        end
    end

    -- ---- controls footer ----
    if state.mode == "playing" then
        ui.rect(0, h - 34, w, 34, 0.0, 0.0, 0.02, 0.62)
        ui.rect(0, h - 34, w, 1, 1.0, 0.62, 0.28, 0.5)
        ui.text(24, h - 26, 0.80, tr("hud.controls"), 0.76, 0.84, 0.94, 0.95)
        ui.text_right(w - 24, h - 26, 0.80, tf("hud.kills", state.kills), 0.80, 0.86, 0.94, 0.9)
    end

    if state.mode == "choice" then
        draw_choice_overlay()
    elseif state.mode == "shop" then
        draw_shop_overlay()
    end

    -- ---- pause ----
    if state.paused and state.mode == "playing" then
        ui.rect(0, 0, w, h, 0.01, 0.012, 0.03, 0.72)
        ui.center_panel(tr("pause.title"), { tr("pause.line1"), tr("pause.line2"), tr("pause.line3") },
                        { w = 680, h = 230 })
        local pbx, pby = (w - 680) * 0.5, (h - 230) * 0.5
        if not state.is_web then
            i18n.draw_toggle_button(pbx + (680 - 140) * 0.5, pby + 176, 140, 28, { scale = 0.86 })
        end
    end

    -- ---- death / victory ----
    if state.mode == "dead" or state.mode == "victory" then
        local win = state.mode == "victory"
        local fade = mathx.clamp((state.end_timer or 0.0) / 0.45, 0.0, 1.0)
        ui.rect(0, 0, w, h, 0.008, 0.010, 0.026, 0.74 * fade)
        local bw, bh = 700, 380
        local bx, by = (w - bw) * 0.5, (h - bh) * 0.5
        ui.panel(bx, by, bw, bh, 0.94 * fade, 0.02, 0.028, 0.06)
        local ac = win and { 1.0, 0.80, 0.36 } or { 1.0, 0.32, 0.38 }
        ui.rect(bx, by, bw, 3, ac[1], ac[2], ac[3], 0.95 * fade)
        ui.rect(bx, by + bh - 3, bw, 3, ac[1], ac[2], ac[3], 0.5 * fade)
        ui.text_center(by + 24, 0.78, win and tr("result.win_title") or tr("result.dead_title"), ac[1], ac[2], ac[3], fade)
        if win then
            local rank = state.rank or "C"
            local rc = rank == "S" and { 1.0, 0.80, 0.36 } or (rank == "A" and { 0.62, 0.92, 1.0 } or { 0.82, 0.88, 0.96 })
            ui.text_center(by + 50, 3.4, rank, rc[1], rc[2], rc[3], fade)
            local label = rank == "S" and tr("result.rank_s") or (rank == "A" and tr("result.rank_a")
                or (rank == "B" and tr("result.rank_b") or tr("result.rank_c")))
            ui.text_center(by + 142, 0.84, tr("result.rank_line", { label = label }), rc[1], rc[2], rc[3], fade)
        else
            ui.text_center(by + 84, 1.7, tr("result.dead_verdict"), 1.0, 0.46, 0.50, fade)
        end
        local stats_y = by + (win and 184 or 142)
        local col1, col2 = bx + 56, bx + bw * 0.5 + 10
        local lines1 = {
            tf("result.stat_depth", state.depth, D.DEPTH_COUNT),
            tf("result.stat_rooms", state.rooms_cleared),
            tf("result.stat_kills", state.kills),
        }
        local lines2 = {
            tf("result.stat_time", state.game_time),
            tf("result.stat_gold", math.floor(state.gold)),
            tf("result.stat_boons", boon_total()),
        }
        for i = 1, 3 do
            ui.text(col1, stats_y + (i - 1) * 28, 0.86, lines1[i], 0.84, 0.90, 0.98, fade)
            ui.text(col2, stats_y + (i - 1) * 28, 0.86, lines2[i], 0.84, 0.90, 0.98, fade)
        end
        local ly = stats_y + 96
        ui.rect(bx + 40, ly - 10, bw - 80, 1, 1.0, 0.80, 0.36, 0.35 * fade)
        ui.text_center(ly, 0.84, tf("result.legacy_gain", state.legacy_gain or 0, state.legacy or 0),
                       1.0, 0.86, 0.50, fade)
        ui.text_center(ly + 26, 0.80,
                       tf("result.legacy_line", math.floor((state.legacy or 0) * D.LEGACY_DAMAGE * 100),
                          math.floor((state.legacy or 0) * D.LEGACY_HP)), 0.72, 0.82, 0.94, fade * 0.95)
        ui.text_center(ly + 52, 0.72, tf("result.stat_seed", state.seed or 0), 0.55, 0.64, 0.76, fade)
        if state.end_timer > 0.55 then
            ui.text_center(by + bh - 40, 0.92, tr("result.again"), 0.92, 0.96, 1.0,
                           (0.7 + 0.3 * math.sin(vtime * 5.5)) * fade)
        end
    end
end

local function draw_title_canvas()
    if state.is_web then
        return
    end
    local w, h = ui.W, ui.H
    ui.rect(0, 0, w, h, 0.01, 0.012, 0.032, 0.40)
    ui.center_panel(tr("title.name"), {
        tr("title.tag"),
        tr("title.line1"),
        tr("title.line2"),
        tr("title.line3"),
        tr("title.start"),
    }, { w = 760, h = 300 })
    if (state.legacy or 0) > 0 then
        ui.text_center(h * 0.5 + 170, 0.86,
                       tf("legacy.desc", math.floor(state.legacy * D.LEGACY_DAMAGE * 100),
                          math.floor(state.legacy * D.LEGACY_HP)), 1.0, 0.86, 0.50, 0.95)
    end
    i18n.draw_toggle_button(w * 0.5 - 70, h * 0.5 + 200, 140, 28, { scale = 0.86 })
end

-- ============================ frame entry ============================

local last_state_tag = ""

emit_state = function(force)
    if not state.is_web then
        return
    end
    local room_type = (state.room and state.room.type) or "none"
    local tag = table.concat({
        state.mode, tostring(state.paused), tostring(state.depth or 1), room_type,
    }, "|")
    if force or tag ~= last_state_tag then
        last_state_tag = tag
        moonlite.log("[state] " .. tag)
    end
end

local function manual_controls(inp)
    local p = state.player
    local aim_x = state.aim_x or (p.x + math.sin(p.yaw))
    local aim_z = state.aim_z or (p.z + math.cos(p.yaw))
    return {
        mx = input.axis_x(inp),
        mz = -input.axis_y(inp),
        aim_x = aim_x,
        aim_z = aim_z,
        fire = input.down(inp, input.PRIMARY),
        nova = input.pressed(inp, input.SECONDARY) or input.pressed(inp, input.ABILITY),
        dash = input.pressed(inp, input.JUMP),
        ult = input.pressed(inp, input.ULT),
    }
end

local function update_cursor(inp)
    if state.autoplay then
        return
    end
    local w, h = moonlite.viewport()
    w = (w and w > 0) and w or 1280
    h = (h and h > 0) and h or 720
    local wx, wz = screen_to_ground(inp.mouse_x or 0.5, inp.mouse_y or 0.5, state.cam, w, h)
    if wx and wz then
        state.aim_x, state.aim_z = wx, wz
    end
end

local function handle_panel_input(inp, raw)
    if state.mode == "choice" then
        local ch = state.choice
        if not ch then
            return
        end
        ch.t += raw
        if ch.t < 0.25 then
            return
        end
        if state.hold_choice then
            -- Screenshot/debug mode (?holdchoice=1): keep the cards on screen.
            return
        end
        local pick = state.pending_pick
        state.pending_pick = nil
        local n = input.number(inp)
        if n and ch.options[n] then
            pick = n
        end
        if state.autoplay and ch.t > 0.45 and not pick then
            pick = ap_pick_boon()
        end
        if pick and ch.options[pick] then
            apply_boon(ch.options[pick].id)
            close_choice()
        end
    elseif state.mode == "shop" then
        local sh = state.shop
        if not sh then
            return
        end
        local p = state.player
        sh.t += raw
        if sh.t < 0.25 then
            return
        end
        local buy = state.pending_buy
        state.pending_buy = nil
        local leave = state.pending_leave or input.pressed(inp, input.INTERACT)
        state.pending_leave = nil
        if state.autoplay and sh.t > 0.45 then
            if p.hp < p.max_hp * 0.62 and state.gold >= sh.items[1].price then
                buy = 1
            elseif state.gold >= sh.items[2].price then
                buy = 2
            elseif state.gold >= sh.items[3].price then
                buy = 3
            else
                leave = true
            end
        end
        if buy then
            local item = sh.items[buy]
            if item and not item.sold and state.gold >= item.price then
                state.gold -= item.price
                item.sold = true
                if item.kind == "heal" then
                    local heal = math.floor(p.max_hp * 0.35)
                    p.hp = math.min(p.max_hp, p.hp + heal)
                    fx.add_popup(p.x, 1.9, p.z, "+" .. heal, { 0.4, 1.0, 0.6 }, 1.3)
                elseif item.kind == "maxhp" then
                    state.bonus_hp = (state.bonus_hp or 0) + 20
                    recompute_stats()
                    p.hp = math.min(p.max_hp, p.hp + 20)
                else
                    local opts = roll_boon_options(1, true)
                    if opts[1] then
                        apply_boon(opts[1].id)
                    end
                end
                sfx("buy")
            end
        end
        if leave then
            close_shop()
        end
    end
end

function M.on_init()
    test.init("roguelike")
    i18n.setup(locales)
    state = {
        mode = "title", paused = false, autoplay = input.autoplay(),
        is_web = moonlite.dev_flag("web") == "1", muted = false,
        hold_choice = moonlite.dev_flag("holdchoice") == "1",
        visual_time = 0.0, game_time = 0.0, rng = 20261216, seed = 0,
        depth = 1, legacy = 0, legacy_gain = 0, bonus_hp = 0,
        boons = {}, boon_list = {}, stats = {}, enemies = {}, pending_spawns = {},
        telegraphs = {}, hazards = {}, pillars = {}, vents = {}, braziers = {}, doors = {},
        room_boxes = {}, cam = {}, shake = 0.0, chroma = 0.0, overdrive = 0.0,
        kills = 0, rooms_cleared = 0, gold = 0, damage_taken = 0.0, damage_dealt = 0.0,
        wisp_angle = 0.0, fade = 0.0, end_timer = 0.0, waves = {}, wave_index = 0,
    }
    state.theme = D.THEMES[1]
    state.player = {
        x = 0.0, z = 0.0, vx = 0.0, vz = 0.0, yaw = math.pi, hp = 100.0, max_hp = 100.0, gauge = 0.0,
        dash_t = 0.0, dash_cd = 0.0, dash_dx = 0.0, dash_dz = 1.0, invuln = 0.0, fire_cd = 0.0,
        nova_cd = 0.0, flash = 0.0, ward = 0, ward_max = 0, ward_t = 0.0, vamp_count = 0,
        bob_amp = 0.0, bob_t = 0.0, muzzle = 0.0, ghost_t = 0.0,
    }
    init_pools()

    -- Player model: hooded ember walker with a staff.
    state.pv = {
        body = gfx.box(0.0, 0.80, 0.0, 0.66, 1.20, 0.66, 0.10, 0.07, 0.12,
                       { emissive = 0.5, roughness = 0.35, metallic = 0.45 }),
        core = gfx.box(0.0, 1.02, 0.0, 0.24, 0.24, 0.24, 1.0, 0.72, 0.30,
                       { emissive = 2.0, roughness = 0.2 }),
        head = gfx.box(0.0, 1.58, 0.0, 0.38, 0.32, 0.38, 0.86, 0.74, 0.62,
                       { emissive = 0.6, roughness = 0.4 }),
        hat = gfx.box(0.0, 1.86, 0.0, 1.02, 0.10, 0.92, 0.06, 0.05, 0.10,
                      { emissive = 0.35, roughness = 0.35, metallic = 0.45 }),
        staff = gfx.box(0.0, 1.02, 0.0, 0.09, 0.09, 1.50, 0.30, 0.22, 0.18,
                        { emissive = 0.5, roughness = 0.4, metallic = 0.4 }),
        tip = gfx.box(0.0, 1.08, 0.0, 0.20, 0.20, 0.26, 1.0, 0.78, 0.34,
                      { emissive = 2.0, roughness = 0.2 }),
        halo = {},
    }
    for i = 1, 6 do
        state.pv.halo[i] = gfx.box(0.0, -80.0, 0.0, 0.46, 0.05, 0.11, 1.0, 0.78, 0.36,
                                   { emissive = 1.1, roughness = 0.2, alpha = 0.9 })
    end
    state.ward_vis = {
        gfx.box(0.0, -80.0, 0.0, 0.62, 0.14, 0.16, 0.62, 0.90, 1.0, { emissive = 1.8, roughness = 0.2, alpha = 0.9 }),
        gfx.box(0.0, -80.0, 0.0, 0.62, 0.14, 0.16, 0.62, 0.90, 1.0, { emissive = 1.8, roughness = 0.2, alpha = 0.9 }),
    }
    state.hazard_vis = {}
    for i = 1, 28 do
        local b = gfx.box(0.0, -80.0, 0.0, 1.0, 0.14, 0.30, 1.0, 0.36, 0.72,
                          { emissive = 2.4, roughness = 0.2, alpha = 0.9 })
        b._vx, b._vy, b._vz = 1.0, 0.14, 0.30
        state.hazard_vis[i] = b
    end

    -- Title backdrop: an empty start room.
    local title_room = {
        key = 0, gx = 0, gy = 0, type = "start", doors = {}, neighbors = {},
        cleared = true, visited = true, pattern = "open", hazards = {},
    }
    state.room = title_room
    state.map = nil
    state.doors = {}
    build_room(title_room)
    recompute_stats()
    state.player.hp = state.player.max_hp
    update_camera(0.0, true)
    test.started = true
    emit_state(true)
    if state.autoplay then
        state.start_requested = true
    end
    return true
end

function M.on_update(dt)
    local inp = input.poll()
    local raw = math.min(math.max(dt or 0.0, 0.0), 0.05)
    state.visual_time += raw

    gfx.update()
    gfx.begin()

    if state.start_requested or state.restart_requested then
        state.start_requested = false
        state.restart_requested = false
        start_run()
    end

    if state.mode == "title" then
        if not state.autoplay and not state.is_web
            and (input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP)) then
            start_run()
        end
        if state.mode == "title" then
            render_world(raw, true)
            gfx.commit()
            ui.begin(inp)
            draw_title_canvas()
            emit_state(false)
            if state.autoplay then
                test.watchdog(WATCHDOG_SECONDS)
            end
            return
        end
    end

    if state.mode == "playing" and input.pressed(inp, input.UI) and not state.autoplay then
        state.paused = not state.paused
    end

    if state.mode == "choice" or state.mode == "shop" then
        handle_panel_input(inp, raw)
        render_world(0.0, false)
        gfx.commit()
        ui.begin(inp)
        draw_hud(inp)
        fx.draw_popups(ui, state.cam)
        emit_state(false)
        if state.autoplay then
            test.watchdog(WATCHDOG_SECONDS)
        end
        return
    end

    if state.paused and state.mode == "playing" then
        render_world(0.0, false)
        gfx.commit()
        ui.begin(inp)
        draw_hud(inp)
        fx.draw_popups(ui, state.cam)
        emit_state(false)
        return
    end

    if state.mode == "dead" or state.mode == "victory" then
        state.end_timer += raw
        if state.end_timer > 0.6 and not state.autoplay
            and (input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP)) then
            state.restart_requested = true
        end
    end

    update_cursor(inp)

    if state.mode == "playing" and raw > 0.0 and not state.transition then
        state.game_time += raw
        local ctl = state.autoplay and autopilot(raw) or manual_controls(inp)
        update_player(ctl, raw)
        if state.mode == "playing" then
            update_enemies(raw)
            update_bolts(raw)
            update_orbs(raw)
            update_vents(raw)
            update_wisps(raw)
            update_pickups(raw)
            update_room_flow(raw)
            update_reward(raw)
        end
    end
    update_transition(raw)

    render_world(raw, false)
    gfx.commit()
    ui.begin(inp)
    draw_hud(inp)
    fx.draw_popups(ui, state.cam)
    emit_state(false)
    if state.autoplay then
        test.watchdog(WATCHDOG_SECONDS)
    end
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
