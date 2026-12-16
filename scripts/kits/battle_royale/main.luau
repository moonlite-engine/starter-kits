-- BATTLE ROYALE starter-kit: "Last Beacon"
--
-- Core loop: drop into a 24x24 arena with 7 bots, loot weapon/armor/med crates, fight bots
-- while the energy zone shrinks from radius 12 to 3, and be the last one standing. Bots also
-- fight each other and take zone damage, so the alive counter drops on its own.
--
-- Controls: WASD move, LMB fire (auto-aims nearest bot in range), SPACE dash, walk over crates to loot.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local ARENA = 12.5
local ZONE_START = 12.0
local ZONE_END = 2.5
local ZONE_TIME = 36.0
local BOT_COUNT = 7
local state = {}

local function zone_radius()
    local t = mathx.clamp(state.match_time / ZONE_TIME, 0.0, 1.0)
    return mathx.lerp(ZONE_START, ZONE_END, t)
end

local function add_log(msg)
    state.log[#state.log + 1] = msg
    if #state.log > 5 then table.remove(state.log, 1) end
end

local BOT_NAMES = { "VIPER", "MOTH", "CINDER", "RUNE", "ONYX", "TALON", "ECHO" }
local BOT_COLORS = {
    { 0.95, 0.4, 0.32 }, { 0.95, 0.65, 0.28 }, { 0.85, 0.4, 0.85 },
    { 0.45, 0.85, 0.45 }, { 0.85, 0.85, 0.35 }, { 0.9, 0.5, 0.6 }, { 0.5, 0.75, 0.95 },
}

local function setup_match()
    state.match_time = 0.0
    state.phase = "play"
    state.kills = 0
    state.zone_tick = 0.0
    state.log = { "Dropped at the outer ring. Loot up and stay inside the beacon." }
    state.player = {
        x = -4.5, z = 4.0, hp = 140, max_hp = 140, dmg = 16, range = 11.0,
        fire_cd = 0.25, fire_timer = 0.0, speed = 6.2, dash_cd = 0.0, dash_time = 0.0,
        dash_dx = 0.0, dash_dz = 0.0, yaw = 0.0, weapon_name = "PULSE RIFLE",
    }
    state.bots = {}
    for i = 1, BOT_COUNT do
        local a = (i / BOT_COUNT) * math.pi * 2.0 + 0.4
        local r = 6.5 + (i % 2) * 2.0
        state.bots[i] = {
            kind = "bot", name = BOT_NAMES[i], x = math.cos(a) * r, z = math.sin(a) * r,
            hp = 38, max_hp = 38, dmg = 4 + (i % 2), range = 6.6, fire_interval = 1.05 + (i % 3) * 0.1,
            fire_cd = 0.5 + i * 0.12, speed = 3.5, alive = true, color = BOT_COLORS[i],
            orbit = a, flash = 0.0, box = state.bot_boxes[i], head = state.bot_heads[i],
        }
    end
    state.alive_bots = BOT_COUNT
    -- Loot crates at authored points.
    local loot_defs = {
        { x = -5.5, z = -4.0, kind = "weapon", name = "HEAVY RAIL", dmg = 5, range = 1.5 },
        { x = 5.5, z = 3.5, kind = "armor", name = "PLATE +25 HP", hp = 25 },
        { x = 0.0, z = 6.0, kind = "med", name = "MEDKIT", heal = 35 },
        { x = 5.0, z = -5.0, kind = "weapon", name = "SCATTER COIL", dmg = 3, range = -1.0 },
        { x = -7.0, z = 1.0, kind = "med", name = "MEDKIT", heal = 35 },
        { x = 2.5, z = -1.5, kind = "armor", name = "SHIELD +20 HP", hp = 20 },
        { x = 8.0, z = 7.0, kind = "weapon", name = "LONG LENS", dmg = 2, range = 2.5 },
        { x = -2.0, z = -8.0, kind = "med", name = "MEDKIT", heal = 35 },
    }
    state.loots = {}
    for i = 1, #state.loot_boxes do
        local d = loot_defs[i]
        if d then
            local col = d.kind == "weapon" and { 1.0, 0.72, 0.28 } or (d.kind == "armor" and { 0.4, 0.7, 1.0 } or { 0.35, 0.95, 0.6 })
            state.loots[i] = { x = d.x, z = d.z, kind = d.kind, name = d.name, dmg = d.dmg or 0, range = d.range or 0,
                               hp = d.hp or 0, heal = d.heal or 0, taken = false, box = state.loot_boxes[i], color = col }
            gfx.set_color(state.loot_boxes[i], col[1], col[2], col[3])
        else
            gfx.park(state.loot_boxes[i])
        end
    end
end

local function choose_spawn_box(i)
    return state.bot_boxes[i]
end

local function damage_character(target, amount, source_name, by_player)
    if target.kind == "bot" then
        if not target.alive then return end
        target.hp -= amount
        target.flash = 0.12
        if target.hp <= 0 then
            target.hp = 0
            target.alive = false
            state.alive_bots = math.max(0, state.alive_bots - 1)
            if by_player then
                state.kills += 1
                add_log("You eliminated " .. target.name)
            elseif source_name ~= "" then
                add_log(source_name .. " eliminated " .. target.name)
            else
                add_log(target.name .. " fell to the zone")
            end
            gfx.emit(target.x, 0.9, target.z, 26, target.color[1], target.color[2], target.color[3], 1.5, 6.0, 0.18, 0.6)
            gfx.tone(target.x, 0.9, target.z, 140.0, 0.25, 0.4)
        end
    else
        local p = state.player
        if p.hp <= 0 then return end
        p.hp = math.max(0.0, p.hp - amount)
        gfx.emit(p.x, 0.9, p.z, 8, 1.0, 0.35, 0.3, 1.0, 3.0, 0.12, 0.3)
        if p.hp <= 0.0 then
            state.phase = "defeat"
            add_log("You were eliminated by " .. (source_name ~= "" and source_name or "the zone"))
            if state.autoplay then
                setup_match()
            end
        end
    end
end

local function fire_player_at(target, dist)
    local p = state.player
    if not target or dist > p.range then return end
    if p.fire_timer > 0.0 then return end
    p.fire_timer = p.fire_cd
    p.yaw = mathx.yaw_to(p.x, p.z, target.x, target.z)
    gfx.emit(target.x, 0.9, target.z, 8, 1.0, 0.85, 0.45, 1.0, 3.5, 0.12, 0.28)
    gfx.tone(p.x, 0.9, p.z, 360.0, 0.05, 0.24)
    local fx, fz = math.sin(p.yaw), math.cos(p.yaw)
    gfx.emit(p.x + fx * 0.8, 1.0, p.z + fz * 0.8, 3, 1.0, 0.8, 0.4, 0.3, 1.5, 0.08, 0.12)
    damage_character(target, p.dmg, "You", true)
end

local function pick_loot(l)
    l.taken = true
    local p = state.player
    if l.kind == "weapon" then
        p.dmg += l.dmg
        p.range = math.max(4.0, p.range + l.range)
        p.weapon_name = l.name
    elseif l.kind == "armor" then
        p.max_hp += l.hp
        p.hp = math.min(p.max_hp, p.hp + l.hp)
    else
        p.hp = math.min(p.max_hp, p.hp + l.heal)
    end
    add_log("Looted " .. l.name)
    gfx.emit(l.x, 0.7, l.z, 16, l.color[1], l.color[2], l.color[3], 1.0, 4.0, 0.14, 0.4)
    gfx.tone(l.x, 0.7, l.z, 640.0, 0.12, 0.32)
    gfx.park(l.box)
end

local function nearest_bot(x, z, max_range)
    local best, bd = nil, max_range or 1e9
    for _, b in ipairs(state.bots) do
        if b.alive then
            local d = mathx.dist2(x, z, b.x, b.z)
            if d < bd then bd, best = d, b end
        end
    end
    return best, bd
end

local function autopilot(dt)
    local p = state.player
    local radius = zone_radius()
    local dist_center = mathx.len2(p.x, p.z)
    local target, td = nearest_bot(p.x, p.z, p.range)
    local move_x, move_z = 0.0, 0.0
    local dash = false
    local fire = target ~= nil

    if dist_center > radius - 1.2 then
        -- Sprint back into the zone.
        local lx, lz = mathx.norm2(-p.x, -p.z)
        move_x, move_z = lx, lz
        if p.dash_cd <= 0.0 and dist_center > radius - 0.2 then dash = true end
    else
        -- Prefer nearby loot when not under direct fire.
        local loot_target, ld = nil, 7.0
        for _, l in ipairs(state.loots) do
            if not l.taken then
                local useful = l.kind ~= "med" or p.hp < p.max_hp * 0.85
                if useful then
                    local d = mathx.dist2(p.x, p.z, l.x, l.z)
                    if d < ld and mathx.len2(l.x, l.z) < radius - 0.8 then ld, loot_target = d, l end
                end
            end
        end
        if loot_target and not (target and td < 4.0) then
            local lx, lz = mathx.norm2(loot_target.x - p.x, loot_target.z - p.z)
            move_x, move_z = lx, lz
        elseif target then
            if td > p.range * 0.8 then
                local lx, lz = mathx.norm2(target.x - p.x, target.z - p.z)
                move_x, move_z = lx, lz
            else
                -- Strafe while firing.
                local dx, dz = target.x - p.x, target.z - p.z
                local lx, lz = mathx.norm2(dx, dz)
                local side = math.sin(state.match_time * 1.8) > 0 and 1.0 or -1.0
                move_x, move_z = -lz * side, lx * side
            end
        else
            local lx, lz = mathx.norm2(-p.x, -p.z)
            move_x, move_z = lx * 0.6, lz * 0.6
        end
    end
    return move_x, move_z, fire, dash
end

local function update_player(inp, dt)
    local p = state.player
    p.fire_timer = math.max(0.0, p.fire_timer - dt)
    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.dash_time = math.max(0.0, p.dash_time - dt)
    local mx, mz, fire, dash = 0.0, 0.0, false, false
    if state.autoplay then
        mx, mz, fire, dash = autopilot(dt)
    else
        mx, mz = input.axis_x(inp), -input.axis_y(inp)
        fire = input.down(inp, input.PRIMARY)
        dash = input.pressed(inp, input.JUMP)
        if fire then
            local t = nearest_bot(p.x, p.z, p.range)
            if t then p.yaw = mathx.yaw_to(p.x, p.z, t.x, t.z) end
        end
    end
    if p.dash_time > 0.0 then
        p.x += p.dash_dx * 17.0 * dt
        p.z += p.dash_dz * 17.0 * dt
    else
        local lx, lz, l = mathx.norm2(mx, mz)
        if l > 0.05 then
            p.x += lx * p.speed * dt
            p.z += lz * p.speed * dt
        end
    end
    if dash and p.dash_cd <= 0.0 then
        local lx, lz, l = mathx.norm2(mx, mz)
        if l < 0.05 then lx, lz = math.sin(p.yaw), math.cos(p.yaw) end
        p.dash_dx, p.dash_dz = lx, lz
        p.dash_time = 0.16
        p.dash_cd = 1.4
        gfx.emit(p.x, 0.7, p.z, 10, 0.4, 0.8, 1.0, 0.5, 2.5, 0.12, 0.3)
        gfx.tone(p.x, 0.9, p.z, 680.0, 0.08, 0.28)
    end
    p.x = mathx.clamp(p.x, -ARENA, ARENA)
    p.z = mathx.clamp(p.z, -ARENA, ARENA)

    local target, td = nearest_bot(p.x, p.z, p.range)
    if fire and target then
        fire_player_at(target, td)
    end

    for _, l in ipairs(state.loots) do
        if l and not l.taken and mathx.dist2(p.x, p.z, l.x, l.z) < 1.25 then
            pick_loot(l)
        end
    end
end

local function update_bots(dt)
    local p = state.player
    local radius = zone_radius()
    for i, b in ipairs(state.bots) do
        if b.alive then
            b.flash = math.max(0.0, b.flash - dt)
            b.fire_cd = math.max(0.0, b.fire_cd - dt)
            local dc = mathx.len2(b.x, b.z)
            if dc > radius - 0.4 then
                local lx, lz = mathx.norm2(-b.x, -b.z)
                b.x += lx * b.speed * dt
                b.z += lz * b.speed * dt
            else
                -- Pick the nearest living enemy (player or another bot).
                local tref, tdist = nil, 8.5
                if p.hp > 0 then
                    local d = mathx.dist2(b.x, b.z, p.x, p.z)
                    if d < tdist then tdist, tref = d, p end
                end
                for j, o in ipairs(state.bots) do
                    if j ~= i and o.alive then
                        local d = mathx.dist2(b.x, b.z, o.x, o.z)
                        if d < tdist then tdist, tref = d, o end
                    end
                end
                if tref then
                    if tdist > b.range * 0.75 then
                        local lx, lz = mathx.norm2(tref.x - b.x, tref.z - b.z)
                        b.x += lx * b.speed * dt
                        b.z += lz * b.speed * dt
                    end
                    if tdist <= b.range and b.fire_cd <= 0.0 then
                        b.fire_cd = b.fire_interval
                        damage_character(tref, b.dmg, b.name, false)
                        gfx.tone(b.x, 0.9, b.z, 260.0, 0.05, 0.18)
                    end
                else
                    b.orbit += dt * 0.5
                    local ox, oz = math.cos(b.orbit) * math.max(1.0, radius * 0.45), math.sin(b.orbit) * math.max(1.0, radius * 0.45)
                    local lx, lz, l = mathx.norm2(ox - b.x, oz - b.z)
                    if l > 0.4 then
                        b.x += lx * b.speed * 0.6 * dt
                        b.z += lz * b.speed * 0.6 * dt
                    end
                end
            end
            -- Zone damage for bots outside.
            if mathx.len2(b.x, b.z) > radius then
                b.hp -= (3.0 + state.match_time * 0.1) * dt
                if b.hp <= 0 then damage_character(b, 1.0, "", false) end
            end
            b.x = mathx.clamp(b.x, -ARENA, ARENA)
            b.z = mathx.clamp(b.z, -ARENA, ARENA)
        end
    end
    -- Player zone damage.
    if p.hp > 0 and mathx.len2(p.x, p.z) > radius then
        p.hp = math.max(0.0, p.hp - (3.0 + state.match_time * 0.1) * dt)
        if p.hp <= 0.0 then damage_character(p, 0.01, "", false) end
    end
end

local function update_visuals(dt)
    local p = state.player
    local radius = zone_radius()
    local cam_x = mathx.clamp(p.x, -5.0, 5.0)
    local cam_z = mathx.clamp(p.z, -5.0, 5.0)
    gfx.cam_topdown(cam_x, cam_z, 16.5, 8.0)
    moonlite.set_listener(p.x, 1.2, p.z, 0.0, 0.0, -1.0)

    gfx.move(p.box, p.x, 0.85, p.z, p.yaw)
    gfx.move(p.head, p.x, 1.55, p.z, p.yaw)
    gfx.light(p.x, 2.0, p.z, 8.0, 0.35, 0.75, 1.0, 2.4)

    for _, b in ipairs(state.bots) do
        if b.alive then
            local bob = math.sin(state.match_time * 4.0 + b.orbit) * 0.05
            gfx.move(b.box, b.x, 0.85 + bob, b.z, 0.0)
            gfx.move(b.head, b.x, 1.55 + bob, b.z, state.match_time)
            gfx.set_emissive(b.box, b.flash > 0 and 1.0 or 0.42)
        else
            gfx.park(b.box)
            gfx.park(b.head)
        end
    end
    for _, l in ipairs(state.loots) do
        if l and not l.taken then
            gfx.move(l.box, l.x, 0.5 + math.sin(state.match_time * 3.0 + l.x) * 0.1, l.z, state.match_time * 1.4)
        end
    end
    -- Zone ring posts.
    local posts = #state.ring_boxes
    for i, box in ipairs(state.ring_boxes) do
        local a = (i - 1) / posts * math.pi * 2.0
        gfx.move(box, math.cos(a) * radius, 0.85, math.sin(a) * radius, a)
    end
    gfx.light(0.0, 3.0, 0.0, 16.0, 1.0, 0.35, 0.3, 2.2)
end

local function draw_ui(inp)
    local p = state.player
    local radius = zone_radius()
    ui.header("BATTLE ROYALE - LAST BEACON",
              string.format("ALIVE %d/%d   KILLS %d   TIME %.1fs", state.alive_bots + 1, BOT_COUNT + 1, state.kills, state.match_time))
    ui.bar(24, 62, 320, 18, math.max(0, p.hp) / p.max_hp, 0.95, 0.36, 0.34)
    ui.text(28, 86, 0.82, string.format("HP %d/%d   %s  DMG %d  RANGE %.1f", math.max(0, math.floor(p.hp)), p.max_hp, p.weapon_name, p.dmg, p.range),
            0.94, 0.9, 0.86, 1.0)
    ui.text(28, 108, 0.82, string.format("Zone radius %.1f  (shrinks to %.1f in %.0fs)", radius, ZONE_END, math.max(0.0, ZONE_TIME - state.match_time)),
            0.95, 0.75, 0.45, 1.0)

    -- Minimap.
    local mm = 150
    local mx, my = ui.W - mm - 28, 62
    ui.panel(mx, my, mm, mm, 0.82)
    local scale = (mm - 16) / (ARENA * 2.0)
    local cx, cy = mx + mm * 0.5, my + mm * 0.5
    -- Zone ring (4 sides approximated from radius).
    local rz = radius * scale
    ui.rect(cx - rz, cy - rz, rz * 2, 2, 1.0, 0.55, 0.35, 0.9)
    ui.rect(cx - rz, cy + rz, rz * 2, 2, 1.0, 0.55, 0.35, 0.9)
    ui.rect(cx - rz, cy - rz, 2, rz * 2, 1.0, 0.55, 0.35, 0.9)
    ui.rect(cx + rz - 2, cy - rz, 2, rz * 2, 1.0, 0.55, 0.35, 0.9)
    for _, l in ipairs(state.loots) do
        if l and not l.taken then
            ui.rect(cx + l.x * scale - 2, cy + l.z * scale - 2, 4, 4, 1.0, 0.8, 0.35, 0.9)
        end
    end
    for _, b in ipairs(state.bots) do
        if b.alive then
            ui.rect(cx + b.x * scale - 3, cy + b.z * scale - 3, 6, 6, b.color[1], b.color[2], b.color[3], 1.0)
        end
    end
    if p.hp > 0 then
        ui.rect(cx + p.x * scale - 3, cy + p.z * scale - 3, 6, 6, 0.35, 0.95, 1.0, 1.0)
    end
    ui.text(mx + 8, my + mm + 4, 0.7, "ZONE / LOOT / BOTS", 0.65, 0.78, 0.9, 1.0)

    -- Kill feed.
    ui.panel(24, ui.H - 176, 560, 112, 0.65)
    for i, line in ipairs(state.log) do
        ui.text(38, ui.H - 164 + (i - 1) * 22, 0.8, line, 0.82, 0.9, 0.96, 1.0)
    end
    if state.phase == "victory" then
        ui.center_panel("LAST BEACON CHAMPION", {
            string.format("Victory in %.1fs with %d kills", state.win_time, state.kills),
            string.format("HP %d/%d   %s", math.ceil(p.hp), p.max_hp, p.weapon_name),
            "Add squads, revive banners or a vehicle in update_bots()",
        })
    elseif state.phase == "defeat" then
        ui.center_panel("ELIMINATED", { "SPACE to drop again" })
    else
        ui.hint("WASD move   LMB fire at nearest bot   SPACE dash   Walk over crates to loot")
    end
end

function M.on_init()
    test.init("battle_royale")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        bot_boxes = {},
        bot_heads = {},
        loot_boxes = {},
        ring_boxes = {},
        bots = {},
        loots = {},
    }
    test.started = true
    gfx.setup({
        clear = { 0.02, 0.025, 0.04 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.85, 0.9, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.12,
        bloom = 0.55,
        ibl = 0.82,
    })
    -- Arena floor + perimeter blocks + center beacon.
    gfx.box(0.0, -0.3, 0.0, 27.0, 0.5, 27.0, 0.045, 0.06, 0.085, { roughness = 0.8, emissive = 0.15 })
    gfx.box(0.0, 0.01, 0.0, 16.0, 0.05, 16.0, 0.06, 0.075, 0.105, { roughness = 0.7, emissive = 0.16 })
    gfx.box(0.0, 0.9, 0.0, 1.6, 1.8, 1.6, 0.35, 0.75, 0.95, { emissive = 0.6, light = { 0.3, 0.7, 1.0, 2.4, 12.0 } })
    for i = 0, 11 do
        local a = i / 12 * math.pi * 2.0
        local x, z = math.cos(a) * 12.8, math.sin(a) * 12.8
        local h = 2.0 + (i % 3) * 1.2
        gfx.box(x, h * 0.5, z, 1.2, h, 1.2, 0.08, 0.1, 0.15, { emissive = 0.2, roughness = 0.7 })
    end
    -- Player visuals.
    state.player_box_pre = gfx.box(0.0, -50.0, 0.0, 0.8, 1.45, 0.8, 0.3, 0.72, 1.0, { emissive = 0.5, roughness = 0.4 })
    state.player_head_pre = gfx.box(0.0, -50.0, 0.0, 0.42, 0.36, 0.42, 0.86, 0.96, 1.0, { emissive = 0.85 })
    -- Bot pools.
    for i = 1, BOT_COUNT do
        local c = BOT_COLORS[i]
        state.bot_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.78, 1.35, 0.78, c[1], c[2], c[3], { emissive = 0.42, roughness = 0.45 })
        state.bot_heads[i] = gfx.box(0.0, -50.0, 0.0, 0.4, 0.34, 0.4, 1.0, 0.9, 0.85, { emissive = 0.7 })
    end
    for i = 1, 8 do
        state.loot_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.62, 0.62, 0.62, 1.0, 0.75, 0.3, { emissive = 0.8, roughness = 0.3 })
    end
    -- Zone ring posts.
    for i = 1, 28 do
        state.ring_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.32, 1.5, 0.32, 1.0, 0.4, 0.28, { emissive = 0.85, alpha = 0.7 })
    end
    -- Make sure choose_spawn_box is considered used (kept for customization hook).
    local _ = choose_spawn_box
    setup_match()
    -- Attach player visuals to the match player table (kept across resets).
    state.player.box = state.player_box_pre
    state.player.head = state.player_head_pre
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    state.time = state.time or 0.0
    if state.phase == "play" then
        state.match_time += dt
        update_player(inp, dt)
        update_bots(dt)
        if state.alive_bots <= 0 and state.phase == "play" and state.player.hp > 0 then
            state.phase = "victory"
            state.win_time = state.match_time
            gfx.emit(state.player.x, 1.2, state.player.z, 64, 0.45, 0.9, 1.0, 2.0, 8.0, 0.2, 1.0)
            gfx.tone(state.player.x, 1.2, state.player.z, 680.0, 0.7, 0.55)
            if state.autoplay then
                test.pass(string.format("kills=%d hp=%.0f time=%.1fs", state.kills, state.player.hp, state.win_time))
            end
        end
    elseif state.phase == "defeat" and input.pressed(inp, input.JUMP) then
        setup_match()
        state.player.box = state.player_box_pre
        state.player.head = state.player_head_pre
    end
    -- Ensure resets keep the player visual handles.
    state.player.box = state.player_box_pre
    state.player.head = state.player_head_pre
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(60.0) end
end

return M
