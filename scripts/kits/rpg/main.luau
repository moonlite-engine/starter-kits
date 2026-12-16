-- ROLE-PLAYING GAME (RPG) starter-kit: "Emberkeep Chronicle"
--
-- Core loop: a branching story choice, two turn-based party battles (Attack / Skill / Guard /
-- Item), HP/MP, speed-ordered turn queue, healing, XP and level-ups. UI-driven game loop on
-- top of a tiny 3D diorama stage.
--
-- Controls: click buttons or press 1..4; Space confirms story choices.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local STATE_PHASE = { STORY = "story", BATTLE = "battle", RESULT = "result", END = "end" }

local function new_hero(name, cls, hp, mp, atk, def, spd)
    return { name = name, cls = cls, hp = hp, max_hp = hp, mp = mp, max_mp = mp,
             atk = atk, def = def, spd = spd, level = 1, xp = 0, guard = false, alive = true }
end

local default_heroes = function()
    return {
        new_hero("ARIA", "Knight", 68, 18, 14, 6, 9),
        new_hero("LYRA", "Mage", 46, 32, 17, 3, 11),
    }
end

local BATTLES = {
    {
        enemies = {
            { name = "Slime A", hp = 42, atk = 9, def = 2, spd = 5 },
            { name = "Slime B", hp = 42, atk = 9, def = 2, spd = 5 },
        },
        xp = 45,
    },
    {
        enemies = {
            { name = "Emberling", hp = 58, atk = 12, def = 4, spd = 8 },
            { name = "Warden", hp = 86, atk = 14, def = 6, spd = 6 },
        },
        xp = 90,
    },
}

local state = {}

local function log_line(msg)
    state.log[#state.log + 1] = msg
    if #state.log > 5 then
        table.remove(state.log, 1)
    end
end

local function roll(min_v, max_v)
    return min_v + math.random() * (max_v - min_v)
end

local function calc_damage(atk, def, guard, bonus)
    local raw = atk + (bonus or 0) - def * 0.5 + roll(-1.5, 2.0)
    if guard then raw = raw * 0.45 end
    return math.max(1, math.floor(raw + 0.5))
end

local function start_battle(index)
    state.phase = STATE_PHASE.BATTLE
    state.battle_index = index
    local def = BATTLES[index]
    state.enemies = {}
    for i, e in ipairs(def.enemies) do
        local hp = e.hp
        state.enemies[i] = {
            name = e.name, hp = hp, max_hp = hp, atk = e.atk, def = e.def, spd = e.spd,
            alive = true, guard = false, flash = 0.0, x = 4.0 + i * 1.6, z = -1.5,
        }
    end
    state.queue = {}
    state.turn_idx = 0
    state.awaiting_command = false
    state.enemy_timer = 0.0
    state.action_delay = 0.6
    state.phase_time = 0.0
    log_line("Battle " .. tostring(index) .. ": " .. def.enemies[1].name .. " appears!")
    state.battle_done = false
    state.battle_started = true
    gfx.tone(0.0, 1.5, 0.0, 220.0 + index * 60.0, 0.35, 0.45)
end

local function build_queue()
    local q = {}
    for i, h in ipairs(state.heroes) do
        if h.alive then
            q[#q + 1] = { side = "hero", idx = i, spd = h.spd + roll(0, 1.5), name = h.name }
        end
    end
    for i, e in ipairs(state.enemies) do
        if e.alive then
            q[#q + 1] = { side = "enemy", idx = i, spd = e.spd + roll(0, 1.5), name = e.name }
        end
    end
    table.sort(q, function(a, b) return a.spd > b.spd end)
    return q
end

local function first_alive_enemy()
    for i, e in ipairs(state.enemies) do
        if e.alive then return i end
    end
    return nil
end

local function first_alive_hero()
    for i, h in ipairs(state.heroes) do
        if h.alive then return i end
    end
    return nil
end

local function hurt_enemy(idx, dmg)
    local e = state.enemies[idx]
    e.hp = math.max(0, e.hp - dmg)
    e.flash = 0.3
    gfx.emit(e.x, 1.2, e.z, 14, 1.0, 0.55, 0.3, 1.0, 4.0, 0.16, 0.4)
    gfx.tone(e.x, 1.2, e.z, 180.0, 0.14, 0.4)
    if e.hp <= 0 then
        e.alive = false
        log_line(e.name .. " is defeated!")
        gfx.emit(e.x, 1.2, e.z, 30, 1.0, 0.7, 0.3, 2.0, 6.0, 0.2, 0.7)
    end
end

local function hurt_hero(idx, dmg)
    local h = state.heroes[idx]
    h.hp = math.max(0, h.hp - dmg)
    gfx.emit(-2.0 + idx * 1.5, 1.2, 1.0, 14, 1.0, 0.3, 0.3, 1.0, 4.0, 0.16, 0.4)
    if h.hp <= 0 then
        h.alive = false
        log_line(h.name .. " falls!")
    end
end

local function hero_action(cmd, actor_idx)
    local h = state.heroes[actor_idx]
    h.guard = false
    local target_idx = first_alive_enemy()
    if not target_idx then return end
    if cmd == 1 then
        local dmg = calc_damage(h.atk, state.enemies[target_idx].def, state.enemies[target_idx].guard, 0)
        log_line(h.name .. " attacks for " .. dmg)
        hurt_enemy(target_idx, dmg)
    elseif cmd == 2 then
        if h.cls == "Mage" then
            if h.mp >= 6 then
                h.mp -= 6
                for i, e in ipairs(state.enemies) do
                    if e.alive then
                        hurt_enemy(i, calc_damage(h.atk, e.def, e.guard, 3))
                    end
                end
                log_line(h.name .. " casts Arc Spark!")
                gfx.shock(4.0, 1.0, -1.5, 3.0, 0.4)
            else
                log_line(h.name .. " is out of MP - basic attack")
                hurt_enemy(target_idx, calc_damage(h.atk, state.enemies[target_idx].def, false, 0))
            end
        else
            if h.mp >= 5 then
                h.mp -= 5
                local dmg = calc_damage(h.atk, state.enemies[target_idx].def, state.enemies[target_idx].guard, 8)
                log_line(h.name .. " uses Crushing Blow for " .. dmg)
                hurt_enemy(target_idx, dmg)
            else
                log_line(h.name .. " is out of MP - basic attack")
                hurt_enemy(target_idx, calc_damage(h.atk, state.enemies[target_idx].def, false, 0))
            end
        end
    elseif cmd == 3 then
        h.guard = true
        log_line(h.name .. " guards (halves incoming damage)")
    elseif cmd == 4 then
        if state.potions > 0 then
            state.potions -= 1
            local heal_target = actor_idx
            for i, h2 in ipairs(state.heroes) do
                if h2.alive and h2.hp < state.heroes[heal_target].hp then heal_target = i end
            end
            local target = state.heroes[heal_target]
            local amount = math.min(28, target.max_hp - target.hp)
            target.hp += amount
            log_line("Potion heals " .. target.name .. " for " .. amount)
            gfx.emit(-2.0 + heal_target * 1.5, 1.3, 1.0, 20, 0.4, 1.0, 0.7, 1.0, 4.0, 0.16, 0.6)
            gfx.tone(0.0, 1.5, 1.0, 720.0, 0.2, 0.4)
        else
            log_line("No potions left!")
        end
    end
end

local function enemy_action(actor_idx)
    local e = state.enemies[actor_idx]
    local target_idx = first_alive_hero()
    if not target_idx then return end
    local h = state.heroes[target_idx]
    local dmg = calc_damage(e.atk, h.def, h.guard, 0)
    log_line(e.name .. " strikes " .. h.name .. " for " .. dmg)
    hurt_hero(target_idx, dmg)
end

local function check_battle_end()
    for _, e in ipairs(state.enemies) do
        if e.alive then return false end
    end
    return true
end

local function heroes_wiped()
    for _, h in ipairs(state.heroes) do
        if h.alive then return false end
    end
    return true
end

local function grant_rewards()
    local def = BATTLES[state.battle_index]
    for _, h in ipairs(state.heroes) do
        h.xp += def.xp
        local need = 60 + (h.level - 1) * 50
        if h.xp >= need then
            h.xp -= need
            h.level += 1
            h.max_hp += 12
            h.hp = h.max_hp
            h.max_mp += 6
            h.mp = h.max_mp
            h.atk += 3
            h.def += 2
            log_line(h.name .. " reached level " .. h.level .. "!")
        end
    end
    state.battle_done = true
    state.phase_time = 0.0
    if state.battle_index >= #BATTLES then
        state.phase = STATE_PHASE.END
        if state.autoplay then
            test.pass(string.format("battles=%d potions=%d aria_lv=%d lyra_lv=%d",
                #BATTLES, state.potions, state.heroes[1].level, state.heroes[2].level))
        end
    else
        state.phase = STATE_PHASE.RESULT
    end
end

local function next_turn()
    state.turn_idx = state.turn_idx + 1
    if not state.queue or state.turn_idx > #state.queue then
        state.queue = build_queue()
        state.turn_idx = 1
    end
    local turn = state.queue[state.turn_idx]
    if not turn then return end
    local actor = turn.side == "hero" and state.heroes[turn.idx] or state.enemies[turn.idx]
    if not actor or not actor.alive then
        next_turn()
        return
    end
    if turn.side == "hero" then
        state.awaiting_command = true
        state.active_actor = turn.idx
        state.action_delay = 0.0
    else
        state.awaiting_command = false
        state.enemy_timer = 0.35
        state.active_enemy = turn.idx
    end
end

local function autopilot_command()
    local h = state.heroes[state.active_actor]
    if not h then return 1 end
    -- Heal with a potion when someone is low.
    if state.potions > 0 and h.hp < h.max_hp * 0.4 then
        return 4
    end
    if h.cls == "Mage" then
        local alive = 0
        for _, e in ipairs(state.enemies) do if e.alive then alive += 1 end end
        if h.mp >= 6 and alive >= 2 then return 2 end
        return 1
    end
    if h.mp >= 5 then return 2 end
    return 1
end

local function update_battle(dt, inp)
    if state.phase ~= STATE_PHASE.BATTLE then
        return
    end
    if state.action_delay > 0.0 then
        state.action_delay -= dt
        return
    end
    if heroes_wiped() then
        -- Starter-kit keeps the loop friendly: revive at half health and replay the battle.
        for _, h in ipairs(state.heroes) do
            h.alive = true
            h.hp = math.max(1, math.floor(h.max_hp * 0.5))
        end
        log_line("The party rallies and stands back up!")
        state.action_delay = 0.8
        return
    end
    if check_battle_end() then
        grant_rewards()
        return
    end
    if state.awaiting_command then
        local cmd = nil
        if state.autoplay then
            cmd = autopilot_command()
        else
            local num = input.number(inp)
            if num and num >= 1 and num <= 4 then cmd = num end
        end
        if cmd then
            hero_action(cmd, state.active_actor)
            state.awaiting_command = false
            state.action_delay = 0.45
            if check_battle_end() then
                state.action_delay = 0.6
                return
            end
            next_turn()
        end
    else
        if state.enemy_timer > 0.0 then
            state.enemy_timer -= dt
            if state.enemy_timer <= 0.0 then
                local turn = state.queue[state.turn_idx]
                if turn and turn.side == "enemy" and state.enemies[turn.idx] and state.enemies[turn.idx].alive then
                    enemy_action(turn.idx)
                end
                state.action_delay = 0.45
                next_turn()
            end
        end
    end
end

local function update_visuals(dt)
    -- Slow orbit camera over the diorama.
    local sway = math.sin(state.time * 0.4) * 1.2
    moonlite.set_camera(sway, 4.6, 9.5, 0.0, 1.0, -0.5)
    gfx.light(0.0, 3.0, 1.0, 12.0, 0.55, 0.65, 1.0, 2.2)
    for i, h in ipairs(state.heroes) do
        local box = state.hero_boxes[i]
        if h.alive then
            gfx.move(box, -2.2 + i * 1.7, 0.85 + math.sin(state.time * 2.0 + i) * 0.06, 1.0, state.time * 0.3)
        else
            gfx.move(box, -2.2 + i * 1.7, 0.25, 1.0, state.time * 0.3)
        end
    end
    for i, e in ipairs(state.enemies) do
        local box = state.enemy_boxes[i]
        if box then
            if e.alive then
                e.flash = math.max(0.0, e.flash - dt)
                local y = 0.85 + math.sin(state.time * 2.5 + i) * 0.08
                gfx.move(box, e.x, e.z and y or y, e.z, state.time * 0.6 + i)
                if e.flash <= 0.0 then gfx.set_emissive(box, 0.4) end
            else
                gfx.park(box)
            end
        end
    end
    gfx.set_emissive(state.crystal, 0.55 + 0.35 * math.sin(state.time * 2.0))
end

local function draw_ui(inp)
    ui.header("RPG - EMBERKEEP CHRONICLE", string.format("POTIONS %d", state.potions))
    if state.phase == STATE_PHASE.STORY then
        ui.center_panel("PROLOGUE - THE EMBERKEEP GATE", {
            "The gate shudders. Two relics lie on the pedestal before you.",
            "1) Take the Sun Lantern  (+2 potions, lyra learns faster)",
            "2) Take the Iron Brand   (+4 Aria attack, +10 Aria max HP)",
            "Press 1 or 2 to choose your path.",
        }, { w = 760, h = 280 })
        local choice = input.number(inp)
        if not state.autoplay and choice == nil and input.pressed(inp, input.JUMP) then
            choice = 1
        end
        if state.autoplay then
            choice = 1
        end
        if choice == 1 or choice == 2 then
            if choice == 1 then
                state.potions += 2
                log_line("You lift the Sun Lantern. Its light steadies your hands.")
            else
                state.potions += 1
                state.heroes[1].atk += 4
                state.heroes[1].max_hp += 10
                state.heroes[1].hp += 10
                log_line("You lift the Iron Brand. Aria's grip tightens.")
            end
            gfx.tone(0.0, 1.5, 1.0, 540.0, 0.35, 0.45)
            start_battle(1)
            next_turn()
        end
        return
    end

    -- Party panel.
    ui.panel(24, 62, 360, 190, 0.78)
    for i, h in ipairs(state.heroes) do
        local y = 76 + (i - 1) * 82
        ui.text(38, y, 1.0, string.format("%s  Lv%d  %s", h.name, h.level, h.cls), 0.85, 0.95, 1.0, 1.0)
        ui.bar(38, y + 22, 250, 12, h.hp / h.max_hp, 0.3, 0.85, 0.55)
        ui.bar(38, y + 38, 250, 8, h.mp / h.max_mp, 0.35, 0.62, 1.0)
        ui.text(298, y + 20, 0.8, string.format("%d/%d", h.hp, h.max_hp), 0.9, 0.95, 1.0, 1.0)
    end

    -- Enemy panel.
    if state.phase == STATE_PHASE.BATTLE then
        ui.panel(ui.W - 384, 62, 360, 160, 0.78)
        for i, e in ipairs(state.enemies) do
            local y = 76 + (i - 1) * 66
            if e.alive then
                ui.text(ui.W - 370, y, 1.0, e.name, 1.0, 0.75, 0.65, 1.0)
                ui.bar(ui.W - 370, y + 22, 320, 14, e.hp / e.max_hp, 0.95, 0.36, 0.34)
            else
                ui.text(ui.W - 370, y, 0.9, e.name .. " (down)", 0.4, 0.45, 0.52, 1.0)
            end
        end
    end

    -- Battle log.
    ui.panel(24, 270, 560, 170, 0.62)
    for i, line in ipairs(state.log) do
        ui.text(38, 282 + (i - 1) * 28, 0.92, line, 0.82, 0.9, 0.96, 1.0)
    end

    if state.phase == STATE_PHASE.BATTLE and state.awaiting_command then
        local h = state.heroes[state.active_actor]
        ui.panel(620, 270, 620, 170, 0.72)
        ui.text(636, 284, 1.05, string.format("%s's turn - choose a command", h.name), 0.92, 0.96, 1.0, 1.0)
        local opts = {
            { "1 ATTACK", "basic strike" },
            { h.cls == "Mage" and "2 ARC SPARK (6 MP)" or "2 CRUSH BLOW (5 MP)", "skill" },
            { "3 GUARD", "halve damage" },
            { "4 POTION", "heal 28" },
        }
        for i, o in ipairs(opts) do
            local bx = 636 + (i - 1) * 148
            if input.number(inp) == i then
                -- keyboard shortcut handled in update_battle
            end
            local clicked = ui.button(bx, 326, 136, 54, o[1], { scale = 0.82 })
            if clicked then
                state.pending_click_cmd = i
            end
        end
    elseif state.phase == STATE_PHASE.BATTLE then
        local name = "Enemy turn"
        local turn = state.queue and state.queue[state.turn_idx]
        if turn then
            name = (turn.side == "enemy" and state.enemies[turn.idx] and state.enemies[turn.idx].name or turn.name) .. " is acting..."
        end
        ui.text(640, 300, 1.05, name, 0.85, 0.82, 0.9, 1.0)
    end

    if state.phase == STATE_PHASE.RESULT then
        ui.center_panel("BATTLE WON", {
            "The party catches their breath and grows stronger.",
            "SPACE / click to continue to the next encounter",
        })
        if state.autoplay or input.pressed(inp, input.JUMP) or ui.clicked then
            state.phase = STATE_PHASE.BATTLE
            start_battle(state.battle_index + 1)
            next_turn()
        end
    elseif state.phase == STATE_PHASE.END then
        ui.center_panel("CHRONICLE COMPLETE", {
            string.format("Aria Lv%d   Lyra Lv%d   Potions %d", state.heroes[1].level, state.heroes[2].level, state.potions),
            "Every battle, skill and story flag lives in this single Luau module.",
        })
    elseif state.phase == STATE_PHASE.BATTLE and not state.awaiting_command then
        ui.hint("Turn-based: click a command button or press 1..4 on your heroes' turns")
    end
end

function M.on_init()
    test.init("rpg")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        phase = STATE_PHASE.STORY,
        heroes = default_heroes(),
        enemies = {},
        potions = 1,
        log = {},
        queue = {},
        battle_index = 0,
        action_delay = 0.6,
        turn_idx = 0,
        awaiting_command = false,
        enemy_timer = 0.0,
    }
    test.started = true
    gfx.setup({
        clear = { 0.02, 0.018, 0.035 },
        dir = { 0.3, -1.0, 0.4 },
        dir_color = { 0.95, 0.88, 0.82 },
        dir_intensity = 1.3,
        exposure = 1.1,
        bloom = 0.45,
        ibl = 0.85,
    })
    -- Diorama stage.
    gfx.box(0.0, -0.25, 0.0, 16.0, 0.5, 10.0, 0.06, 0.055, 0.09, { roughness = 0.8, emissive = 0.16 })
    gfx.box(0.0, 2.2, -4.4, 14.0, 4.4, 0.5, 0.07, 0.06, 0.11, { roughness = 0.75, emissive = 0.18 })
    for i = 0, 5 do
        gfx.box(-6.0 + i * 2.4, 2.0 + (i % 2) * 0.8, -3.9, 0.4, 2.6 + (i % 2) * 1.6, 0.3, 0.10, 0.09, 0.16, { emissive = 0.25 })
    end
    state.crystal = gfx.box(0.0, 2.4, -2.9, 0.55, 1.5, 0.55, 0.95, 0.55, 0.25,
                            { emissive = 0.7, light = { 1.0, 0.55, 0.25, 3.0, 12.0 } })
    state.hero_boxes = {
        gfx.box(-0.5, 0.85, 1.0, 0.7, 1.3, 0.7, 0.28, 0.68, 1.0, { emissive = 0.45 }),
        gfx.box(1.2, 0.85, 1.0, 0.7, 1.3, 0.7, 0.55, 0.4, 1.0, { emissive = 0.5 }),
    }
    state.enemy_boxes = {}
    for i = 1, 3 do
        state.enemy_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.85, 1.1, 0.85, 0.92, 0.36, 0.32, { emissive = 0.4 })
    end
    log_line("The road to Emberkeep begins...")
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    -- Mouse clicks on command buttons map to the same command ids as number keys.
    update_battle(dt, inp)
    if state.pending_click_cmd then
        if state.awaiting_command and state.active_actor then
            hero_action(state.pending_click_cmd, state.active_actor)
            state.awaiting_command = false
            state.action_delay = 0.45
            if check_battle_end() then
                state.action_delay = 0.6
            else
                next_turn()
            end
        end
        state.pending_click_cmd = nil
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then
        test.watchdog(70.0)
    end
end

return M
