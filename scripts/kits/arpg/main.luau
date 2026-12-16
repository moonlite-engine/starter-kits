-- ACTION RPG (ARPG) starter-kit: "Hollow Vow"
--
-- Core loop: explore a small 3D map, slash monster camps, collect dropped loot with stat
-- affixes, gain XP/levels and finally defeat the Hollow Knight guarding the shrine.
--
-- Controls: WASD move, LMB slash, F/Q whirlwind, SPACE dodge, E not needed (loot auto-picks up).

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local ARENA = 12.0
local state = {}

local LOOT_TABLE = {
    { name = "Rusted Edge", stat = "atk", value = 4, color = { 1.0, 0.55, 0.25 } },
    { name = "Hunter Boots", stat = "speed", value = 1.2, color = { 0.35, 0.95, 0.7 } },
    { name = "Bulwark Plate", stat = "hp", value = 14, color = { 0.45, 0.65, 1.0 } },
    { name = "Ember Charm", stat = "atk", value = 3, color = { 1.0, 0.8, 0.3 } },
}

local function make_enemy(x, z, hp, atk, speed, boss)
    return {
        x = x, z = z, hp = hp, max_hp = hp, atk = atk, speed = speed,
        alive = true, radius = boss and 1.1 or 0.55, boss = boss,
        attack_cd = 0.6, flash = 0.0, yaw = 0.0,
    }
end

local function spawn_world()
    state.enemies = {
        make_enemy(-6.0, -3.0, 34, 7, 2.8, false),
        make_enemy(-7.0, -4.5, 34, 7, 2.8, false),
        make_enemy(6.0, 4.0, 46, 9, 3.2, false),
        make_enemy(7.0, 3.0, 46, 9, 3.2, false),
        make_enemy(0.0, -8.0, 150, 14, 2.4, true),
    }
    state.loots = {}
    state.pool_i = 0
end

local function drop_loot(x, z, index)
    local def = LOOT_TABLE[(index % #LOOT_TABLE) + 1]
    local idx = #state.loots + 1
    state.loots[idx] = {
        x = x, z = z, def = def, t = 0.0, picked = false,
        box = state.loot_boxes[idx],
    }
end

local function pick_loot(l)
    l.picked = true
    local p = state.player
    local def = l.def
    if def.stat == "atk" then p.atk += def.value
    elseif def.stat == "speed" then p.speed += def.value
    elseif def.stat == "hp" then p.max_hp += def.value; p.hp = math.min(p.max_hp, p.hp + def.value) end
    state.loot_log = string.format("+ %s (%s +%d)", def.name, def.stat, def.value)
    state.loot_count += 1
    gfx.emit(l.x, 0.7, l.z, 18, def.color[1], def.color[2], def.color[3], 1.0, 4.5, 0.16, 0.5)
    gfx.tone(l.x, 0.7, l.z, 760.0, 0.16, 0.4)
end

local function hurt_player(amount)
    local p = state.player
    if p.invuln > 0.0 then return end
    p.hp -= amount
    p.invuln = 0.35
    gfx.emit(p.x, 0.9, p.z, 16, 1.0, 0.3, 0.3, 1.0, 4.0, 0.14, 0.35)
    gfx.tone(p.x, 0.9, p.z, 130.0, 0.16, 0.4)
    if p.hp <= 0.0 then
        p.hp = p.max_hp
        p.x, p.z = 0.0, 6.0
        p.invuln = 1.2
        state.deaths += 1
    end
end

local function kill_enemy(e, index)
    e.alive = false
    state.kills += 1
    local p = state.player
    p.xp += e.boss and 80 or 24
    local need = 40 + (p.level - 1) * 30
    while p.xp >= need do
        p.xp -= need
        p.level += 1
        p.max_hp += 10
        p.hp = p.max_hp
        p.atk += 2
        gfx.emit(p.x, 1.0, p.z, 24, 1.0, 0.85, 0.35, 1.0, 4.0, 0.16, 0.6)
        gfx.tone(p.x, 1.0, p.z, 880.0, 0.25, 0.45)
    end
    gfx.emit(e.x, 0.9, e.z, e.boss and 64 or 26, 1.0, 0.55, 0.25, 2.0, e.boss and 9.0 or 6.0, 0.2, 0.8)
    gfx.shock(e.x, 0.7, e.z, e.boss and 6.0 or 3.0, 0.4)
    gfx.tone(e.x, 0.9, e.z, e.boss and 90.0 or 200.0, e.boss and 0.5 or 0.2, 0.5)
    drop_loot(e.x, e.z, index)
    state.enemies_alive -= 1
end

local function slash()
    local p = state.player
    p.attack_cd = 0.28
    p.swing = 0.16
    local fx, fz = math.sin(p.yaw), math.cos(p.yaw)
    for i, e in ipairs(state.enemies) do
        if e.alive then
            local dx, dz = e.x - p.x, e.z - p.z
            local d = mathx.len2(dx, dz)
            if d < 2.5 + e.radius and (dx * fx + dz * fz) / math.max(0.01, d) > -0.2 then
                e.hp -= p.atk
                e.flash = 0.12
                e.x += (dx / math.max(0.01, d)) * 0.7
                e.z += (dz / math.max(0.01, d)) * 0.7
                if e.hp <= 0 then kill_enemy(e, i) end
            end
        end
    end
    gfx.emit(p.x + fx * 1.4, 0.9, p.z + fz * 1.4, 12, 0.6, 0.9, 1.0, 1.5, 4.5, 0.13, 0.28)
    gfx.tone(p.x, 0.9, p.z, 380.0, 0.09, 0.3)
end

local function whirlwind()
    local p = state.player
    p.skill_cd = 1.2
    p.swing = 0.26
    for i, e in ipairs(state.enemies) do
        if e.alive and mathx.circle_overlap(p.x, p.z, 3.2, e.x, e.z, e.radius) then
            e.hp -= p.atk + 6
            e.flash = 0.16
            if e.hp <= 0 then kill_enemy(e, i) end
        end
    end
    gfx.shock(p.x, 0.6, p.z, 3.4, 0.5)
    gfx.emit(p.x, 0.9, p.z, 26, 0.55, 0.85, 1.0, 2.0, 7.0, 0.15, 0.45)
    gfx.tone(p.x, 0.9, p.z, 240.0, 0.2, 0.45)
end

local function autopilot(dt)
    local p = state.player
    local move_x, move_z, attack, skill = 0.0, 0.0, false, false
    -- Loot has priority when close; otherwise hunt the nearest living enemy.
    local tx, tz, td = nil, nil, 1e9
    local is_loot = false
    for _, l in ipairs(state.loots) do
        if not l.picked then
            local d = mathx.dist2(p.x, p.z, l.x, l.z)
            if d < td then td, tx, tz, is_loot = d, l.x, l.z, true end
        end
    end
    if not tx then
        for _, e in ipairs(state.enemies) do
            if e.alive then
                local d = mathx.dist2(p.x, p.z, e.x, e.z)
                if d < td then td, tx, tz = d, e.x, e.z end
            end
        end
    end
    if tx then
        local dx, dz = tx - p.x, tz - p.z
        local lx, lz = mathx.norm2(dx, dz)
        p.yaw = mathx.yaw_to(p.x, p.z, tx, tz)
        if td > (is_loot and 0.6 or 1.9) then move_x, move_z = lx, lz end
        if not is_loot and td <= 2.9 then
            attack = p.attack_cd <= 0.0
            if p.skill_cd <= 0.0 and state.enemies_alive >= 2 then skill = true end
        end
    end
    return move_x, move_z, attack, skill
end

local function update_player(inp, dt)
    local p = state.player
    p.attack_cd = math.max(0.0, p.attack_cd - dt)
    p.skill_cd = math.max(0.0, p.skill_cd - dt)
    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.invuln = math.max(0.0, p.invuln - dt)
    p.swing = math.max(0.0, p.swing - dt)

    local mx, mz, attack, skill, dash = 0.0, 0.0, false, false, false
    if state.autoplay then
        mx, mz, attack, skill = autopilot(dt)
    else
        mx, mz = input.axis_x(inp), -input.axis_y(inp)
        attack = input.pressed(inp, input.PRIMARY) or input.down(inp, input.PRIMARY)
        skill = input.pressed(inp, input.ABILITY)
        dash = input.pressed(inp, input.JUMP)
        if mathx.len2(mx, mz) > 0.2 then p.yaw = mathx.yaw_to(0.0, 0.0, mx, mz) end
    end

    if p.dash_time > 0.0 then
        p.dash_time -= dt
        p.x += p.dash_dx * 17.0 * dt
        p.z += p.dash_dz * 17.0 * dt
        p.invuln = math.max(p.invuln, 0.05)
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
        p.dash_cd = 0.8
    end
    p.x = mathx.clamp(p.x, -ARENA, ARENA)
    p.z = mathx.clamp(p.z, -ARENA, ARENA)

    if attack and p.attack_cd <= 0.0 then slash() end
    if skill and p.skill_cd <= 0.0 then whirlwind() end

    -- Auto-pickup loot when close.
    for _, l in ipairs(state.loots) do
        if not l.picked and mathx.dist2(p.x, p.z, l.x, l.z) < 1.15 then
            pick_loot(l)
        end
    end
end

local function update_enemies(dt)
    local p = state.player
    for _, e in ipairs(state.enemies) do
        if e.alive then
            e.flash = math.max(0.0, e.flash - dt)
            local dx, dz = p.x - e.x, p.z - e.z
            local d = mathx.len2(dx, dz)
            e.yaw = mathx.yaw_to(e.x, e.z, p.x, p.z)
            if d > 1.3 then
                local lx, lz = mathx.norm2(dx, dz)
                e.x += lx * e.speed * dt
                e.z += lz * e.speed * dt
            end
            e.attack_cd -= dt
            if d < 1.4 + e.radius and e.attack_cd <= 0.0 then
                e.attack_cd = e.boss and 1.1 or 0.9
                hurt_player(e.atk)
            end
            e.x = mathx.clamp(e.x, -ARENA, ARENA)
            e.z = mathx.clamp(e.z, -ARENA, ARENA)
        end
    end
end

local function update_visuals(dt)
    local p = state.player
    local cam_x = mathx.clamp(p.x, -6.0, 6.0)
    local cam_z = mathx.clamp(p.z, -6.0, 6.0)
    gfx.cam_topdown(cam_x, cam_z - 1.0, 14.0, 7.0)
    moonlite.set_listener(p.x, 1.0, p.z, 0.0, 0.0, -1.0)

    gfx.move(p.box, p.x, 0.85, p.z, p.yaw)
    gfx.move(p.head, p.x, 1.55, p.z, p.yaw)
    local swing = p.swing > 0.0 and (1.0 - p.swing / 0.28) or 0.0
    local blade_angle = p.yaw + (-0.8 + swing * 1.6)
    gfx.move(p.blade, p.x + math.sin(blade_angle) * 1.45, 1.05, p.z + math.cos(blade_angle) * 1.45, blade_angle)

    for i, e in ipairs(state.enemies) do
        local box = state.enemy_boxes[i]
        if e.alive then
            local s = e.boss and 1.5 or 1.0
            gfx.move(box, e.x, 0.75 * s, e.z, e.yaw)
            gfx.move(state.enemy_heads[i], e.x, 1.4 * s, e.z, state.time + i)
            gfx.set_emissive(box, e.flash > 0.0 and 1.0 or (e.boss and 0.55 or 0.4))
        else
            gfx.park(box)
            gfx.park(state.enemy_heads[i])
        end
    end
    for _, l in ipairs(state.loots) do
        if l.picked then
            gfx.park(l.box)
        else
            l.t += dt
            gfx.move(l.box, l.x, 0.55 + math.sin(l.t * 3.5) * 0.14, l.z, l.t * 2.0)
        end
    end
    gfx.light(p.x, 2.2, p.z, 9.0, 0.55, 0.75, 1.0, 2.2)
    gfx.light(0.0, 2.0, -8.0, 12.0, 0.8, 0.35, 0.55, 2.4)
    gfx.set_emissive(state.shrine, 0.55 + 0.35 * math.sin(state.time * 2.0))
end

local function draw_ui(inp)
    local p = state.player
    ui.header("ARPG - HOLLOW VOW",
              string.format("LV %d   ATK %d   XP %d   LOOT %d", p.level, p.atk, p.xp, state.loot_count))
    ui.bar(24, 62, 300, 18, p.hp / p.max_hp, 0.95, 0.34, 0.34)
    ui.text(28, 86, 0.85, string.format("HP %d/%d   Foes %d", math.max(0, math.floor(p.hp)), p.max_hp, state.enemies_alive),
            0.95, 0.9, 0.9, 1.0)
    if state.loot_log ~= "" then
        ui.text(360, 64, 1.0, state.loot_log, 1.0, 0.85, 0.45, 1.0)
    end
    if state.victory then
        ui.center_panel("THE SHRINE IS SILENT", {
            string.format("Level %d   Kills %d   Loot %d   Deaths %d", p.level, state.kills, state.loot_count, state.deaths),
            string.format("Final stats: ATK %d  HP %d  SPEED %.1f", p.atk, p.max_hp, p.speed),
            "Add more camps/loot tables to extend the loop",
        })
    else
        ui.hint("WASD move   LMB slash   F/Q whirlwind   SPACE dodge   Loot auto-pickup")
    end
end

function M.on_init()
    test.init("arpg")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        enemies = {},
        enemy_boxes = {},
        enemy_heads = {},
        loots = {},
        loot_boxes = {},
        loot_count = 0,
        loot_log = "",
        kills = 0,
        deaths = 0,
        enemies_alive = 0,
        victory = false,
        player = {
            x = 0.0, z = 6.0, yaw = math.pi, hp = 62.0, max_hp = 62.0, atk = 12.0, speed = 6.8,
            attack_cd = 0.0, skill_cd = 0.0, dash_cd = 0.0, dash_time = 0.0, dash_dx = 0.0, dash_dz = 0.0,
            invuln = 0.0, swing = 0.0, level = 1, xp = 0,
        },
    }
    test.started = true
    gfx.setup({
        clear = { 0.018, 0.022, 0.032 },
        dir = { 0.35, -1.0, 0.3 },
        dir_color = { 0.88, 0.92, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.12,
        bloom = 0.55,
        ibl = 0.82,
    })
    -- Ground + path + trees + shrine.
    gfx.box(0.0, -0.25, 0.0, 26.0, 0.5, 26.0, 0.045, 0.065, 0.06, { roughness = 0.8, emissive = 0.14 })
    gfx.box(0.0, 0.01, 0.0, 3.0, 0.06, 24.0, 0.09, 0.10, 0.11, { roughness = 0.7, emissive = 0.14 })
    for i = 0, 9 do
        local a = i * 0.7
        local r = 10.5
        local x, z = math.cos(a) * r, math.sin(a) * r
        gfx.box(x, 1.2, z, 0.9, 2.4, 0.9, 0.07, 0.14, 0.11, { emissive = 0.2, roughness = 0.8 })
        gfx.box(x, 2.7, z, 1.3, 0.7, 1.3, 0.08, 0.2, 0.14, { emissive = 0.22, roughness = 0.8 })
    end
    state.shrine = gfx.box(0.0, 1.2, -8.0, 2.0, 2.4, 2.0, 0.35, 0.22, 0.5,
                           { emissive = 0.55, light = { 0.75, 0.4, 1.0, 2.6, 12.0 } })
    gfx.box(-4.0, 0.6, -1.0, 2.4, 0.25, 2.4, 0.14, 0.12, 0.10, { emissive = 0.2 })
    gfx.box(-4.0, 1.2, -1.0, 0.35, 0.25, 0.35, 1.0, 0.5, 0.2, { emissive = 1.0, light = { 1.0, 0.5, 0.2, 2.0, 7.0 } })

    local p = state.player
    p.box = gfx.box(p.x, 0.85, p.z, 0.76, 1.45, 0.76, 0.3, 0.68, 0.95, { emissive = 0.45 })
    p.head = gfx.box(p.x, 1.55, p.z, 0.4, 0.36, 0.4, 0.85, 0.94, 1.0, { emissive = 0.8 })
    p.blade = gfx.box(p.x, 1.05, p.z, 0.13, 0.13, 1.8, 0.9, 0.97, 1.0, { emissive = 1.0 })

    spawn_world()
    state.enemies_alive = #state.enemies
    for i, e in ipairs(state.enemies) do
        local s = e.boss and 1.5 or 1.0
        local col = e.boss and { 0.65, 0.35, 0.85 } or { 0.9, 0.38, 0.28 }
        state.enemy_boxes[i] = gfx.box(e.x, 0.75 * s, e.z, 0.9 * s, 1.2 * s, 0.9 * s, col[1], col[2], col[3], { emissive = 0.45 })
        state.enemy_heads[i] = gfx.box(e.x, 1.4 * s, e.z, 0.5 * s, 0.45 * s, 0.5 * s, 1.0, 0.9, 0.75, { emissive = 0.8 })
    end
    -- Loot pool (one per enemy).
    for i = 1, #state.enemies do
        state.loot_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.45, 0.45, 0.45, 1.0, 0.75, 0.3, { emissive = 1.0 })
    end
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_player(inp, dt)
    update_enemies(dt)
    local pending_loot = false
    for _, l in ipairs(state.loots) do
        if not l.picked then pending_loot = true end
    end
    if not state.victory and state.enemies_alive <= 0 and not pending_loot then
        state.victory = true
        state.win_time = state.time
        if state.autoplay then
            test.pass(string.format("level=%d kills=%d loot=%d atk=%d hp=%d time=%.1fs",
                state.player.level, state.kills, state.loot_count, state.player.atk, state.player.max_hp, state.time))
        end
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(55.0) end
end

return M
