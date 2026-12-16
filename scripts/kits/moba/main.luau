-- MOBA starter-kit: "Aegis Lane"
--
-- Core loop: a single lane with minion waves, two towers, two cores and an enemy hero. Farm
-- minions for XP/levels, use Q (cleave), W (mend), R (nova) on cooldowns/mana, push with your
-- wave, destroy the enemy core, and respawn at your own core on death.
--
-- Controls: WASD move, LMB basic attack, F/Q Q-cleave, E W-mend, B R-nova.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local LANE_X, LANE_Z = 16.0, 4.5
local state = {}

local function new_entity(team, kind, x, z, hp, atk, range, speed, atk_interval, radius, box)
    return {
        team = team, kind = kind, x = x, z = z, hp = hp, max_hp = hp, atk = atk,
        range = range, speed = speed, atk_interval = atk_interval, atk_cd = 0.0,
        radius = radius, alive = true, box = box, respawn = 0.0, level = 1, xp = 0,
        mana = 100.0, max_mana = 100.0, facing = team == "blue" and 1 or -1,
        q_cd = 0.0, w_cd = 0.0, r_cd = 0.0, shield = 0.0, hit_flash = 0.0,
    }
end

local function color_of(e)
    if e.team == "blue" then
        if e.kind == "core" then return 0.3, 0.65, 1.0 end
        if e.kind == "tower" then return 0.35, 0.75, 1.0 end
        if e.kind == "hero" then return 0.35, 0.9, 1.0 end
        return 0.35, 0.6, 0.95
    end
    if e.kind == "core" then return 0.95, 0.3, 0.28 end
    if e.kind == "tower" then return 0.95, 0.4, 0.3 end
    if e.kind == "hero" then return 1.0, 0.42, 0.35 end
    return 0.95, 0.35, 0.32
end

local function make_box(e)
    local scale_y = 1.0
    if e.kind == "tower" then scale_y = 2.6 elseif e.kind == "core" then scale_y = 2.8 elseif e.kind == "hero" then scale_y = 1.5 end
    local sx = e.kind == "tower" and 1.1 or (e.kind == "core" and 2.0 or (e.kind == "hero" and 0.8 or 0.55))
    local sz = sx
    local r, g, b = color_of(e)
    local box = gfx.box(e.x, scale_y * 0.5 + 0.05, e.z, sx, scale_y, sz, r, g, b, {
        emissive = e.kind == "hero" and 0.55 or 0.42,
        roughness = 0.45,
        yaw = e.kind == "tower" and 0.78 or 0.0,
    })
    if e.kind == "tower" or e.kind == "core" then
        -- Light pillar accent on structures.
        gfx.box(e.x, scale_y + 0.35, e.z, sx * 0.4, 0.4, sz * 0.4,
                math.min(1, r + 0.2), math.min(1, g + 0.2), math.min(1, b + 0.2), { emissive = 1.0 })
    end
    return box
end

local function spawn_entity(team, kind, x, z, hp, atk, range, speed, atk_interval, radius)
    local e = new_entity(team, kind, x, z, hp, atk, range, speed, atk_interval, radius, nil)
    e.box = make_box(e)
    state.entities[#state.entities + 1] = e
    return e
end

local function init_battle()
    state = state or {}
    state.entities = {}
    state.time = state.time or 0.0
    state.crystals = 0
    state.wave_timer = 2.0
    state.victory = false
    state.defeat = false
    state.player_hero = spawn_entity("blue", "hero", -10.0, 0.0, 150, 13, 4.2, 5.6, 0.55, 0.55)
    state.enemy_hero = spawn_entity("red", "hero", 10.0, 0.0, 130, 9, 4.0, 4.6, 0.75, 0.55)
    state.blue_tower = spawn_entity("blue", "tower", -5.5, 0.0, 150, 10, 6.0, 0, 0.9, 0.8)
    state.red_tower = spawn_entity("red", "tower", 5.5, 0.0, 115, 9, 6.0, 0, 0.9, 0.8)
    state.blue_core = spawn_entity("blue", "core", -14.2, 0.0, 240, 7, 4.5, 0, 1.0, 1.2)
    state.red_core = spawn_entity("red", "core", 14.2, 0.0, 165, 7, 4.5, 0, 1.0, 1.2)
    state.minions = { blue = {}, red = {} }
    for i = 1, 12 do
        local b = gfx.box(0, -50, 0, 0.55, 0.7, 0.55, 0.35, 0.6, 0.95, { emissive = 0.42 })
        local r = gfx.box(0, -50, 0, 0.55, 0.7, 0.55, 0.95, 0.35, 0.32, { emissive = 0.42 })
        state.minions.blue[i] = { box = b, alive = false }
        state.minions.red[i] = { box = r, alive = false }
    end
    state.player_hero.mana = 100
    state.enemy_hero.mana = 100
end

local function spawn_wave()
    for _, team in ipairs({ "blue", "red" }) do
        local start_x = team == "blue" and -12.2 or 12.2
        local dir = team == "blue" and 1 or -1
        local pool = state.minions[team]
        local spawned = 0
        for i = 1, #pool do
            local slot = pool[i]
            if not slot.alive then
                slot.alive = true
                slot.team = team
                slot.x = start_x
                slot.z = -0.9 + (spawned % 2) * 0.6 + (spawned >= 2 and 0.6 or 0.0)
                slot.hp, slot.max_hp = 28, 28
                slot.atk, slot.range, slot.speed, slot.atk_interval, slot.atk_cd = 5, 1.3, 2.3, 0.9, 0.3
                slot.dir = dir
                spawned += 1
                if spawned >= 4 then break end
            end
        end
    end
    gfx.tone(0.0, 1.0, 0.0, 300.0, 0.2, 0.25)
end

local function all_living(team_filter, kind_filter)
    local out = {}
    for _, e in ipairs(state.entities) do
        if e.alive and (not team_filter or e.team == team_filter) and (not kind_filter or e.kind == kind_filter) then
            out[#out + 1] = e
        end
    end
    for _, team in ipairs({ "blue", "red" }) do
        if not team_filter or team_filter == team then
            if not kind_filter or kind_filter == "minion" then
                for _, m in ipairs(state.minions[team]) do
                    if m.alive then out[#out + 1] = m end
                end
            end
        end
    end
    return out
end

local function nearest_target(e, opp_team, max_range, prefer_minions)
    local candidates = {}
    for _, o in ipairs(state.entities) do
        if o.alive and o.team == opp_team then candidates[#candidates + 1] = o end
    end
    for _, m in ipairs(state.minions[opp_team]) do
        if m.alive then candidates[#candidates + 1] = m end
    end
    local best, bd, best_minion, bd_min = nil, max_range, nil, max_range
    for _, o in ipairs(candidates) do
        local d = mathx.dist2(e.x, e.z, o.x, o.z)
        local is_minion = (o.kind == "minion" or o.dir ~= nil)
        if is_minion and d < bd_min then bd_min, best_minion = d, o end
        if d < bd then bd, best = d, o end
    end
    if prefer_minions and best_minion then return best_minion, bd_min end
    return best or best_minion, best and bd or bd_min
end

local function grant_xp(hero, amount)
    hero.xp += amount
    local need = 40 + (hero.level - 1) * 45
    while hero.xp >= need do
        hero.xp -= need
        hero.level += 1
        hero.max_hp += 16
        hero.hp = hero.max_hp
        hero.atk += 2
        hero.max_mana += 10
        hero.mana = hero.max_mana
        gfx.emit(hero.x, 1.0, hero.z, 24, 1.0, 0.85, 0.35, 1.0, 4.5, 0.16, 0.6)
        gfx.tone(hero.x, 1.0, hero.z, 760.0, 0.22, 0.4)
    end
end

local function damage_target(attacker, target, amount, is_hero)
    if not target.alive then return end
    if target.shield and target.shield > 0 then
        local absorbed = math.min(target.shield, amount)
        target.shield -= absorbed
        amount -= absorbed
    end
    target.hp = math.max(0, target.hp - amount)
    target.hit_flash = 0.12
    gfx.emit(target.x, 0.9, target.z, 8, 1.0, 0.7, 0.35, 1.0, 3.5, 0.12, 0.3)
    if target.hp <= 0 then
        target.alive = false
        if target.kind == "hero" then
            local killer = attacker
            if killer and killer.team == "blue" then grant_xp(state.player_hero, 45) else grant_xp(state.enemy_hero, 45) end
            gfx.emit(target.x, 1.0, target.z, 34, 1.0, 0.5, 0.3, 1.5, 6.0, 0.18, 0.7)
            gfx.tone(target.x, 1.0, target.z, 140.0, 0.35, 0.5)
            target.respawn = target.team == "blue" and 3.6 or 6.0
            if target.box then gfx.park(target.box) end
        elseif target.kind == "minion" or target.dir ~= nil then
            if attacker and attacker.team == "blue" then
                grant_xp(state.player_hero, 12)
                if attacker.kind == "hero" then state.crystals += 18 end
            elseif attacker and attacker.team == "red" then
                grant_xp(state.enemy_hero, 12)
            end
            target.alive = false
            gfx.emit(target.x, 0.5, target.z, 12, 0.9, 0.65, 0.4, 1.0, 3.5, 0.12, 0.35)
        elseif target.kind == "tower" then
            gfx.emit(target.x, 1.2, target.z, 48, 1.0, 0.55, 0.25, 2.0, 7.0, 0.2, 0.8)
            gfx.shock(target.x, 0.8, target.z, 5.0, 0.5)
        elseif target.kind == "core" then
            gfx.emit(target.x, 1.2, target.z, 72, 1.0, 0.55, 0.25, 2.5, 9.0, 0.22, 1.0)
            gfx.shock(target.x, 0.8, target.z, 6.0, 0.7)
            gfx.tone(target.x, 1.2, target.z, 90.0, 0.8, 0.6)
        end
    end
end

local function attack_if_ready(e, target, dt)
    if not target then return false end
    e.atk_cd = e.atk_cd or 0
    if e.atk_cd <= 0.0 then
        e.atk_cd = e.atk_interval or 0.8
        local dmg = e.atk + (e.kind == "hero" and math.random(0, 2) or 0)
        damage_target(e, target, dmg)
        if e.kind == "hero" then gfx.tone(e.x, 0.9, e.z, 300.0, 0.06, 0.22) end
        return true
    end
    return false
end

local function cast_q(hero)
    if hero.q_cd > 0.0 or hero.mana < 20 then return end
    hero.q_cd = 3.0
    hero.mana -= 20
    local hits = 0
    for _, o in ipairs(all_living(hero.team == "blue" and "red" or "blue")) do
        if mathx.dist2(hero.x, hero.z, o.x, o.z) < 3.4 then
            damage_target(hero, o, 20 + hero.level * 2)
            hits += 1
        end
    end
    gfx.shock(hero.x, 0.7, hero.z, 3.6, 0.5)
    gfx.emit(hero.x, 0.9, hero.z, 24, 0.45, 0.85, 1.0, 1.5, 5.5, 0.15, 0.45)
    gfx.tone(hero.x, 0.9, hero.z, 420.0, 0.16, 0.4)
end

local function cast_w(hero)
    if hero.w_cd > 0.0 or hero.mana < 25 then return end
    hero.w_cd = 8.0
    hero.mana -= 25
    local heal = math.min(32, hero.max_hp - hero.hp)
    hero.hp += heal
    hero.shield = 25.0
    gfx.emit(hero.x, 1.1, hero.z, 22, 0.4, 1.0, 0.65, 1.0, 4.0, 0.16, 0.55)
    gfx.tone(hero.x, 1.1, hero.z, 620.0, 0.2, 0.4)
end

local function cast_r(hero)
    if hero.r_cd > 0.0 or hero.mana < 40 then return end
    hero.r_cd = 14.0
    hero.mana -= 40
    for _, o in ipairs(all_living(hero.team == "blue" and "red" or "blue")) do
        if mathx.dist2(hero.x, hero.z, o.x, o.z) < 4.6 then
            damage_target(hero, o, 38 + hero.level * 3)
        end
    end
    gfx.shock(hero.x, 0.8, hero.z, 4.8, 0.85)
    gfx.emit(hero.x, 1.0, hero.z, 46, 0.55, 0.5, 1.0, 2.0, 8.0, 0.2, 0.7)
    gfx.tone(hero.x, 1.0, hero.z, 160.0, 0.35, 0.55)
end

local function respawn_hero(hero, dt)
    if hero.alive then return end
    hero.respawn -= dt
    if hero.respawn <= 0.0 then
        hero.alive = true
        hero.hp = hero.max_hp
        hero.mana = hero.max_mana
        hero.x = hero.team == "blue" and -10.0 or 10.0
        hero.z = 0.0
        hero.shield = 0.0
        gfx.emit(hero.x, 1.0, hero.z, 24, 0.45, 0.8, 1.0, 1.0, 4.5, 0.16, 0.5)
    end
end

local function update_hero(hero, dt, is_player)
    hero.q_cd = math.max(0.0, hero.q_cd - dt)
    hero.w_cd = math.max(0.0, hero.w_cd - dt)
    hero.r_cd = math.max(0.0, hero.r_cd - dt)
    hero.atk_cd = math.max(0.0, (hero.atk_cd or 0.0) - dt)
    hero.mana = math.min(hero.max_mana, hero.mana + 4.0 * dt)
    respawn_hero(hero, dt)
    if not hero.alive then return end
    local opp = hero.team == "blue" and "red" or "blue"
    local target = nearest_target(hero, opp, hero.range, false)

    if is_player then
        local inp = state.inp
        local mx, mz = 0.0, 0.0
        if state.autoplay then
            -- Autopilot: march down the lane toward the enemy core.
            local tx = hero.team == "blue" and 14.0 or -14.0
            local dx, dz = tx - hero.x, 0.0 - hero.z
            local lx, lz, l = mathx.norm2(dx, dz)
            if l > 1.5 then mx, mz = lx, lz end
            if hero.hp < hero.max_hp * 0.55 then cast_w(hero) end
            if target and mathx.dist2(hero.x, hero.z, target.x, target.z) < 3.8 then cast_q(hero) end
            if target and mathx.dist2(hero.x, hero.z, target.x, target.z) < 4.4 and target.kind ~= "minion" then cast_r(hero) end
            attack_if_ready(hero, target)
        else
            mx, mz = input.axis_x(inp), -input.axis_y(inp)
            if input.pressed(inp, input.PRIMARY) then attack_if_ready(hero, target) end
            if input.pressed(inp, input.ABILITY) then cast_q(hero) end
            if input.pressed(inp, input.INTERACT) then cast_w(hero) end
            if input.pressed(inp, input.ULT) then cast_r(hero) end
        end
        local lx, lz, l = mathx.norm2(mx, mz)
        if l > 0.05 then
            hero.x += lx * hero.speed * dt
            hero.z += lz * hero.speed * dt
            hero.facing = lx >= 0 and 1 or -1
        end
        hero.x = mathx.clamp(hero.x, -LANE_X + 1.0, LANE_X - 1.0)
        hero.z = mathx.clamp(hero.z, -LANE_Z, LANE_Z)
    else
        -- Enemy AI mirrors the push, preferring minions first.
        local t = nearest_target(hero, opp, hero.range, true)
        if t then
            if mathx.dist2(hero.x, hero.z, t.x, t.z) > hero.range * 0.85 then
                local dx, dz = t.x - hero.x, t.z - hero.z
                local lx, lz, l = mathx.norm2(dx, dz)
                hero.x += lx * hero.speed * dt
                hero.z += lz * hero.speed * dt
            end
            attack_if_ready(hero, t)
            if t.kind == "hero" and mathx.dist2(hero.x, hero.z, t.x, t.z) < 3.2 then
                cast_q(hero)
            end
            if hero.hp < hero.max_hp * 0.45 then cast_w(hero) end
        else
            local tx = -14.0
            local dx, dz = tx - hero.x, 0.0 - hero.z
            local lx, lz, l = mathx.norm2(dx, dz)
            if l > 0.5 then
                hero.x += lx * hero.speed * dt
                hero.z += lz * hero.speed * dt
            end
        end
        hero.x = mathx.clamp(hero.x, -LANE_X + 1.0, LANE_X - 1.0)
    end
end

local function update_world(dt)
    -- Minion waves.
    state.wave_timer -= dt
    if state.wave_timer <= 0.0 then
        state.wave_timer = 9.0
        spawn_wave()
    end
    -- Minions.
    for _, team in ipairs({ "blue", "red" }) do
        for _, m in ipairs(state.minions[team]) do
            if m.alive then
                m.atk_cd = math.max(0.0, (m.atk_cd or 0.0) - dt)
                local target = nearest_target(m, team == "blue" and "red" or "blue", m.range, false)
                if target then
                    attack_if_ready(m, target)
                else
                    m.x += m.dir * m.speed * dt
                    if (m.dir > 0 and m.x > LANE_X - 1.0) or (m.dir < 0 and m.x < -LANE_X + 1.0) then
                        m.alive = false
                    end
                end
            end
        end
    end
    -- Towers / cores shoot nearest enemy unit in range (minions preferred).
    for _, e in ipairs(state.entities) do
        if e.alive and (e.kind == "tower" or e.kind == "core") then
            e.atk_cd = math.max(0.0, (e.atk_cd or 0.0) - dt)
            local t = nearest_target(e, e.team == "blue" and "red" or "blue", e.range, true)
            if t then attack_if_ready(e, t) end
        end
    end
    if not state.red_core.alive and not state.victory then
        state.victory = true
        state.win_time = state.time
        if state.autoplay then
            test.pass(string.format("time=%.1fs level=%d crystals=%d blue_core=%.0f",
                state.time, state.player_hero.level, state.crystals, state.blue_core.hp))
        end
    elseif not state.blue_core.alive and not state.defeat then
        state.defeat = true
        test.log("blue core destroyed - restarting lane")
        init_battle()
    end
end

local function update_visuals(dt)
    local hero = state.player_hero
    local cam_x = mathx.clamp(hero.x, -8.0, 8.0)
    gfx.cam_topdown(cam_x, 0.0, 15.5, 8.5)
    moonlite.set_listener(hero.x, 1.5, hero.z, 0.0, 0.0, -1.0)

    for _, e in ipairs(state.entities) do
        if e.alive and e.box then
            local flash = e.hit_flash or 0
            e.hit_flash = math.max(0.0, flash - dt)
            if e.kind == "hero" then
                local y = 0.55 + (e.alive and math.abs(math.sin(state.time * 8.0)) * 0.06 or 0)
                gfx.move(e.box, e.x, 0.85 + math.sin(state.time * 6.0) * 0.04, e.z, e.facing > 0 and 0.0 or math.pi)
                gfx.set_emissive(e.box, flash > 0 and 1.0 or 0.55)
                gfx.light(e.x, 2.0, e.z, 7.0, e.team == "blue" and 0.35 or 1.0, e.team == "blue" and 0.75 or 0.35, e.team == "blue" and 1.0 or 0.3, 1.8)
            elseif e.kind == "tower" or e.kind == "core" then
                gfx.move(e.box, e.x, e.kind == "core" and 1.45 or 1.35, e.z, 0.0)
                gfx.set_emissive(e.box, flash > 0 and 0.9 or (0.4 + 0.15 * math.sin(state.time * 2.0)))
            end
        elseif e.box and e.kind == "hero" then
            gfx.park(e.box)
        end
    end
    for _, team in ipairs({ "blue", "red" }) do
        for _, m in ipairs(state.minions[team]) do
            if m.alive then
                gfx.move(m.box, m.x, 0.38, m.z, m.dir > 0 and 0.0 or math.pi)
            else
                gfx.park(m.box)
            end
        end
    end
    -- Lane decoration: brushes, river edge stones, base pylons.
    gfx.light(-5.5, 2.5, 0.0, 9.0, 0.35, 0.65, 1.0, 2.0)
    gfx.light(5.5, 2.5, 0.0, 9.0, 1.0, 0.35, 0.3, 2.0)
end

local function draw_ui(inp)
    local hero = state.player_hero
    local enemy = state.enemy_hero
    ui.header("MOBA - AEGIS LANE",
              string.format("LV %d   XP %d   CRYSTALS %d   TIME %.1fs", hero.level, hero.xp, state.crystals, state.time))
    -- Hero status.
    ui.panel(24, 62, 330, 128, 0.78)
    ui.text(38, 74, 0.95, string.format("AEGIS  HP %d/%d  MANA %d/%d", math.max(0, hero.hp), hero.max_hp, math.floor(hero.mana), hero.max_mana), 0.8, 0.95, 1.0, 1.0)
    ui.bar(38, 100, 290, 12, hero.hp / hero.max_hp, 0.3, 0.82, 0.6)
    ui.bar(38, 118, 290, 8, hero.mana / hero.max_mana, 0.35, 0.62, 1.0)
    local skills = {
        { "Q CLEAVE", hero.q_cd, 3.0 }, { "W MEND", hero.w_cd, 8.0 }, { "R NOVA", hero.r_cd, 14.0 },
    }
    for i, s in ipairs(skills) do
        local bx = 38 + (i - 1) * 96
        ui.rect(bx, 142, 88, 24, 0.1, 0.14, 0.2, 0.9)
        if s[2] <= 0.0 then
            ui.rect(bx, 142, 88, 24, 0.2, 0.42, 0.6, 0.95)
        else
            ui.rect(bx, 142, 88 * (1.0 - s[2] / s[3]), 24, 0.15, 0.2, 0.28, 0.9)
        end
        ui.text(bx + 6, 148, 0.68, s[1] .. (s[2] <= 0.0 and "" or string.format(" %.0f", s[2])), 0.9, 0.95, 1.0, 1.0)
    end

    -- Core / tower bars.
    local function struct_bar(label, e, y, flipped)
        local bx = flipped and (ui.W - 334) or 94
        ui.text(bx, y - 2, 0.78, string.format("%s %d/%d", label, math.max(0, e.hp), e.max_hp), 0.86, 0.93, 1.0, 1.0)
        ui.bar(bx, y + 16, 240, 10, e.hp / e.max_hp, e.team == "blue" and 0.3 or 0.95, e.team == "blue" and 0.7 or 0.35, e.team == "blue" and 1.0 or 0.32)
    end
    struct_bar("BLUE TOWER", state.blue_tower, 66, false)
    struct_bar("BLUE CORE", state.blue_core, 112, false)
    struct_bar("RED TOWER", state.red_tower, 66, true)
    struct_bar("RED CORE", state.red_core, 112, true)
    ui.text(ui.W - 334, 166, 0.8, string.format("RIVAL LV %d  HP %d/%d %s", enemy.level, math.max(0, math.floor(enemy.hp)), enemy.max_hp, enemy.alive and "" or "(respawning)"),
            1.0, 0.76, 0.72, 1.0)

    if state.victory then
        ui.center_panel("VICTORY - RED CORE DESTROYED", {
            string.format("Time %.1fs   Level %d   Crystals %d", state.win_time, hero.level, state.crystals),
            "Extend with items, neutral camps or extra lanes in init_battle()",
        })
    else
        ui.hint("WASD move   LMB basic attack   F/Q Q-cleave   E W-mend   B R-nova")
    end
end

function M.on_init()
    test.init("moba")
    state = { time = 0.0, autoplay = input.autoplay(), inp = nil }
    test.started = true
    gfx.setup({
        clear = { 0.012, 0.022, 0.032 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.85, 0.92, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.12,
        bloom = 0.5,
        ibl = 0.82,
    })
    -- Lane ground, river edges, pylons.
    gfx.box(0.0, -0.25, 0.0, 36.0, 0.5, 14.0, 0.04, 0.065, 0.06, { roughness = 0.8, emissive = 0.14 })
    gfx.box(0.0, 0.01, 0.0, 34.0, 0.06, 2.6, 0.08, 0.085, 0.105, { roughness = 0.7, emissive = 0.16 })
    gfx.box(0.0, 0.02, -3.4, 28.0, 0.05, 2.0, 0.04, 0.07, 0.10, { roughness = 0.5, emissive = 0.18 })
    for i = 0, 7 do
        local x = -14.0 + i * 4.0
        if math.abs(x) > 2.5 then
            gfx.box(x, 0.7, 3.4, 0.9, 1.4, 0.9, 0.065, 0.11, 0.09, { emissive = 0.2 })
            gfx.box(x, 1.7, 3.4, 1.2, 0.7, 1.2, 0.075, 0.16, 0.12, { emissive = 0.22 })
        end
    end
    for _, p in ipairs({ { -15.5, 2.4 }, { 15.5, 2.4 }, { -15.5, -2.4 }, { 15.5, -2.4 } }) do
        gfx.box(p[1], 1.0, p[2], 0.5, 2.0, 0.5, 0.12, 0.14, 0.2, { emissive = 0.3 })
    end
    init_battle()
end

function M.on_update(dt)
    local inp = input.poll()
    state.inp = inp
    gfx.update()
    gfx.begin()
    state.time += dt
    update_hero(state.player_hero, dt, true)
    update_hero(state.enemy_hero, dt, false)
    update_world(dt)
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(60.0) end
end

return M
