-- CARD BATTLE / DECKBUILDER (CCG / DBG) starter-kit: "Starlit Deck"
--
-- Core loop: draw 5 cards, spend 3 energy per turn on attacks/block/skills, read the enemy's
-- telegraphed intent, end turn, then pick 1 of 3 card rewards after each victory to grow
-- your deck. Two encounters (Slime -> Gargoyle) end in a win.
--
-- Controls: 1..5 or click a card to play it, SPACE or button ends turn, 1..3 picks a reward.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local CARDS = {
    strike = { id = "strike", name = "Strike", cost = 1, kind = "attack", dmg = 6, color = { 1.0, 0.45, 0.35 }, desc = "Deal 6 damage" },
    guard = { id = "guard", name = "Guard", cost = 1, kind = "block", block = 5, color = { 0.35, 0.7, 1.0 }, desc = "Gain 5 block" },
    fireball = { id = "fireball", name = "Fireball", cost = 2, kind = "attack", dmg = 12, color = { 1.0, 0.6, 0.25 }, desc = "Deal 12 damage" },
    heavy = { id = "heavy", name = "Heavy Blow", cost = 2, kind = "attack", dmg = 14, color = { 0.95, 0.35, 0.55 }, desc = "Deal 14 damage" },
    mend = { id = "mend", name = "Mend", cost = 1, kind = "heal", heal = 6, color = { 0.35, 0.95, 0.6 }, desc = "Heal 6 HP" },
    ironwall = { id = "ironwall", name = "Iron Wall", cost = 1, kind = "block", block = 8, color = { 0.45, 0.65, 1.0 }, desc = "Gain 8 block" },
    surge = { id = "surge", name = "Surge", cost = 0, kind = "energy", energy = 1, draw = 1, color = { 0.9, 0.8, 0.3 }, desc = "+1 energy, draw 1" },
}

local ENEMIES = {
    {
        name = "GLASS SLIME", hp = 30, color = { 0.4, 0.95, 0.65 },
        pattern = { { type = "attack", value = 6 }, { type = "attack", value = 6 }, { type = "guard", value = 5 } },
    },
    {
        name = "STAR GARGOYLE", hp = 44, color = { 0.85, 0.4, 1.0 },
        pattern = { { type = "attack", value = 8 }, { type = "guard", value = 6 }, { type = "heavy", value = 14 } },
    },
}

local REWARD_POOL = { "fireball", "heavy", "ironwall", "mend", "surge" }

local state = {}

local function add_log(msg)
    state.log[#state.log + 1] = msg
    if #state.log > 4 then table.remove(state.log, 1) end
end

local function shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(1, i)
        t[i], t[j] = t[j], t[i]
    end
end

local function draw_cards(count)
    for _ = 1, count do
        if #state.draw_pile == 0 then
            if #state.discard_pile == 0 then break end
            state.draw_pile = state.discard_pile
            state.discard_pile = {}
            shuffle(state.draw_pile)
        end
        if #state.hand >= 7 then break end
        local card_id = table.remove(state.draw_pile)
        state.hand[#state.hand + 1] = card_id
    end
end

local function start_encounter(index)
    state.encounter = index
    local def = ENEMIES[index]
    state.enemy = { name = def.name, hp = def.hp, max_hp = def.hp, block = 0, pattern = def.pattern, pattern_i = 1, color = def.color }
    state.enemy_flash = 0.0
    state.phase = "player"
    state.turn = 1
    state.hand = {}
    state.discard_pile = {}
    state.draw_pile = {}
    for _, id in ipairs(state.deck) do state.draw_pile[#state.draw_pile + 1] = id end
    shuffle(state.draw_pile)
    state.player.block = 0
    state.player.energy = state.player.max_energy
    draw_cards(5)
    add_log(string.format("Encounter: %s (HP %d)", def.name, def.hp))
    gfx.tone(0.0, 1.4, 0.0, 240.0 + index * 70.0, 0.3, 0.4)
end

local function start_player_turn()
    state.phase = "player"
    state.turn += 1
    state.player.block = 0
    state.player.energy = state.player.max_energy
    state.hand = {}
    draw_cards(5)
    add_log("Your turn")
end

local function enemy_intent()
    local e = state.enemy
    local action = e.pattern[e.pattern_i]
    return action
end

local enemy_defeated

local function play_card(hand_index)
    if state.phase ~= "player" then return end
    local card_id = state.hand[hand_index]
    if not card_id then return end
    local card = CARDS[card_id]
    local p = state.player
    if p.energy < card.cost then
        add_log("Not enough energy")
        return
    end
    p.energy -= card.cost
    table.remove(state.hand, hand_index)
    state.discard_pile[#state.discard_pile + 1] = card_id
    local e = state.enemy
    if card.kind == "attack" then
        local dmg = card.dmg
        local absorbed = math.min(e.block, dmg)
        e.block -= absorbed
        dmg -= absorbed
        e.hp = math.max(0, e.hp - dmg)
        state.enemy_flash = 0.15
        add_log(string.format("%s deals %d", card.name, dmg))
        gfx.emit(8.0, 1.3, 0.0, 14, card.color[1], card.color[2], card.color[3], 1.0, 4.0, 0.14, 0.35)
        gfx.tone(0.0, 1.2, 0.0, 440.0, 0.07, 0.32)
    elseif card.kind == "block" then
        p.block += card.block
        add_log(string.format("%s: +%d block", card.name, card.block))
        gfx.tone(0.0, 1.2, 0.0, 520.0, 0.08, 0.28)
    elseif card.kind == "heal" then
        local amount = math.min(card.heal, p.max_hp - p.hp)
        p.hp += amount
        add_log(string.format("%s heals %d", card.name, amount))
        gfx.tone(0.0, 1.2, 0.0, 700.0, 0.12, 0.3)
    elseif card.kind == "energy" then
        p.energy += card.energy or 0
        draw_cards(card.draw or 0)
        add_log(card.name .. ": +1 energy")
    end
    if e.hp <= 0 and state.phase == "player" then
        enemy_defeated()
    end
end

enemy_defeated = function()
    add_log(state.enemy.name .. " defeated!")
    gfx.emit(8.0, 1.3, 0.0, 48, state.enemy.color[1], state.enemy.color[2], state.enemy.color[3], 1.5, 7.0, 0.2, 0.8)
    gfx.shock(8.0, 0.8, 0.0, 4.5, 0.5)
    gfx.tone(8.0, 1.3, 0.0, 620.0, 0.4, 0.45)
    if state.encounter >= #ENEMIES then
        state.phase = "victory"
        if state.autoplay then
            test.pass(string.format("deck=%d hp=%d turns=%d time=%.1fs", #state.deck, state.player.hp, state.turn, state.time))
        end
    else
        state.phase = "reward"
        -- Offer three deterministic options from the reward pool.
        state.rewards = {}
        for i = 1, 3 do
            state.rewards[i] = REWARD_POOL[((state.turn + i * 2 + state.encounter) % #REWARD_POOL) + 1]
        end
    end
end

local function start_enemy_turn()
    if state.phase ~= "player" then return end
    state.phase = "enemy"
    state.enemy.block = 0
    local e = state.enemy
    local action = enemy_intent()
    local p = state.player
    if action.type == "attack" or action.type == "heavy" then
        local dmg = action.value + (action.type == "heavy" and 2 or 0)
        local absorbed = math.min(p.block, dmg)
        p.block -= absorbed
        dmg -= absorbed
        p.hp = math.max(0, p.hp - dmg)
        add_log(string.format("%s hits for %d", e.name, dmg))
        gfx.emit(0.0, 1.2, 0.0, 16, 1.0, 0.35, 0.3, 1.0, 4.0, 0.14, 0.4)
        gfx.tone(0.0, 1.2, 0.0, 130.0, 0.14, 0.4)
    elseif action.type == "guard" then
        e.block += action.value
        add_log(string.format("%s gains %d block", e.name, action.value))
    end
    e.pattern_i = (e.pattern_i % #e.pattern) + 1
    if p.hp <= 0 then
        state.phase = "dead"
        add_log("You fell - restarting the run")
        state.player.hp = state.player.max_hp
        state.deck = { "strike", "strike", "strike", "strike", "guard", "guard", "guard", "fireball", "mend" }
        state.encounter = 0
        start_encounter(1)
        return
    end
    start_player_turn()
end

local function choose_reward(index)
    if state.phase ~= "reward" or not state.rewards or not state.rewards[index] then return end
    local id = state.rewards[index]
    state.deck[#state.deck + 1] = id
    add_log("Added " .. CARDS[id].name .. " to deck")
    gfx.tone(0.0, 1.2, 0.0, 580.0, 0.2, 0.35)
    start_encounter(state.encounter + 1)
end

local function autopilot(dt)
    state.auto_timer = (state.auto_timer or 0.0) - dt
    if state.auto_timer > 0.0 then return end
    state.auto_timer = 0.12
    if state.phase == "reward" then
        choose_reward(1)
        return
    elseif state.phase ~= "player" then
        return
    end
    local p = state.player
    local e = state.enemy
    local intent = enemy_intent()
    local incoming = (intent.type == "attack" and intent.value) or (intent.type == "heavy" and intent.value + 2) or 0
    -- Play cards greedily: block incoming damage, heal if low, otherwise attack.
    for i, id in ipairs(state.hand) do
        local card = CARDS[id]
        if card.cost <= p.energy then
            if card.kind == "block" and incoming - p.block > 0 then
                play_card(i)
                return
            elseif card.kind == "heal" and p.hp < p.max_hp - 6 then
                play_card(i)
                return
            elseif card.kind == "energy" then
                play_card(i)
                return
            end
        end
    end
    for i, id in ipairs(state.hand) do
        local card = CARDS[id]
        if card.kind == "attack" and card.cost <= p.energy then
            play_card(i)
            return
        end
    end
    -- Nothing useful left: end turn.
    start_enemy_turn()
end

local function update_input(inp, dt)
    if state.phase == "reward" then
        if state.autoplay then
            autopilot(dt)
            return
        end
        local num = input.number(inp)
        if num and num >= 1 and num <= #state.rewards then choose_reward(num) end
        return
    end
    if state.phase ~= "player" then
        if state.phase == "dead" and (input.pressed(inp, input.JUMP) or state.autoplay) then
            state.phase = "player"
            state.player.hp = state.player.max_hp
            state.deck = { "strike", "strike", "strike", "strike", "guard", "guard", "guard", "fireball", "mend" }
            start_encounter(1)
        end
        return
    end
    if state.autoplay then
        autopilot(dt)
        return
    end
    local num = input.number(inp)
    if num and num >= 1 and num <= #state.hand then
        play_card(num)
    end
    if input.pressed(inp, input.JUMP) then
        start_enemy_turn()
    end
end

local function update_visuals(dt)
    moonlite.set_camera(4.0, 3.0 + math.sin(state.time * 0.3) * 0.2, 8.5, 4.0, 1.2, 0.0)
    moonlite.set_listener(4.0, 1.5, 0.0, 0.0, 0.0, -1.0)
    local p = state.player
    gfx.move(state.hero_box, -1.2, 0.9 + math.sin(state.time * 2.0) * 0.05, 0.5, 0.4)
    gfx.move(state.hero_core, -1.2, 1.7 + math.sin(state.time * 2.0) * 0.05, 0.5, state.time * 0.6)
    local e = state.enemy
    state.enemy_flash = math.max(0.0, state.enemy_flash - dt)
    if e then
        local y = e.hp > 0 and (1.1 + math.sin(state.time * 2.4) * 0.08) or 0.25
        gfx.move(state.enemy_box, 9.2, y, -0.4, state.time * 0.5)
        gfx.set_color(state.enemy_box, e.color[1], e.color[2], e.color[3])
        gfx.set_emissive(state.enemy_box, state.enemy_flash > 0 and 1.0 or 0.5)
        gfx.move(state.enemy_core, 9.2, y + 0.9, -0.4, -state.time * 0.9)
    end
    gfx.light(-1.2, 2.2, 1.0, 8.0, 0.35, 0.7, 1.0, 2.2)
    if e then gfx.light(9.2, 2.4, 0.5, 8.0, e.color[1], e.color[2], e.color[3], 2.0) end
    -- Card stack visual: number of cards in hand lifts the stack glow.
    gfx.set_emissive(state.deck_stack, 0.35 + #state.hand * 0.06 + 0.1 * math.sin(state.time * 2.0))
end

local function card_rect(i, count)
    local cw, ch, gap = 170, 220, 14
    local total = count * cw + math.max(0, count - 1) * gap
    local x0 = (ui.W - total) * 0.5
    return x0 + (i - 1) * (cw + gap), ui.H - ch - 46, cw, ch
end

local function draw_ui(inp)
    ui.header("CCG - STARLIT DECK",
              string.format("TURN %d   ENCOUNTER %d/%d   DECK %d", state.turn, state.encounter, #ENEMIES, #state.deck))
    local p = state.player
    local e = state.enemy
    -- Player panel.
    ui.panel(24, 62, 330, 128, 0.8)
    ui.text(38, 74, 0.95, string.format("ASTRAL WALKER  HP %d/%d", math.max(0, p.hp), p.max_hp), 0.8, 0.95, 1.0, 1.0)
    ui.bar(38, 100, 290, 14, p.hp / p.max_hp, 0.3, 0.82, 0.6)
    ui.text(38, 124, 0.9, string.format("ENERGY %d/%d   BLOCK %d", p.energy, p.max_energy, p.block), 0.95, 0.85, 0.45, 1.0)
    ui.bar(38, 150, 290, 8, p.energy / p.max_energy, 0.95, 0.78, 0.3)

    -- Enemy panel.
    if e then
        ui.panel(ui.W - 354, 62, 330, 128, 0.8)
        ui.text(ui.W - 340, 74, 0.95, string.format("%s  HP %d/%d", e.name, math.max(0, e.hp), e.max_hp), 1.0, 0.85, 0.85, 1.0)
        ui.bar(ui.W - 340, 100, 290, 14, e.hp / e.max_hp, 0.95, 0.38, 0.34)
        local intent = enemy_intent()
        local txt = "INTENT: ?"
        if intent then
            if intent.type == "attack" then txt = string.format("INTENT: ATTACK %d", intent.value)
            elseif intent.type == "heavy" then txt = string.format("INTENT: HEAVY %d", intent.value + 2)
            else txt = string.format("INTENT: GUARD %d", intent.value) end
        end
        ui.text(ui.W - 340, 124, 0.92, txt .. (e.block > 0 and string.format("   BLOCK %d", e.block) or ""),
                intent and intent.type == "attack" and 1.0 or 0.9, intent and intent.type == "guard" and 0.9 or 0.6,
                intent and intent.type == "guard" and 0.6 or 0.4, 1.0)
        ui.text(ui.W - 340, 154, 0.75, string.format("Draw %d   Discard %d", #state.draw_pile, #state.discard_pile), 0.65, 0.78, 0.9, 1.0)
    end

    -- Event log.
    ui.panel(370, 62, ui.W - 744, 128, 0.62)
    for i, line in ipairs(state.log) do
        ui.text(384, 76 + (i - 1) * 24, 0.86, line, 0.82, 0.9, 0.96, 1.0)
    end

    -- Hand cards.
    local count = #state.hand
    for i, id in ipairs(state.hand) do
        local card = CARDS[id]
        local x, y, w, h = card_rect(i, count)
        local affordable = card.cost <= p.energy and state.phase == "player"
        local hover = ui.mx >= x and ui.mx <= x + w and ui.my >= y and ui.my <= y + h
        local lift = hover and -10 or 0
        ui.rect(x, y + lift, w, h, card.color[1] * 0.22, card.color[2] * 0.22, card.color[3] * 0.24, affordable and 0.96 or 0.7)
        ui.rect(x, y + lift, w, 5, card.color[1], card.color[2], card.color[3], affordable and 1.0 or 0.4)
        ui.text(x + 12, y + lift + 16, 0.92, card.name, 0.95, 0.97, 1.0, affordable and 1.0 or 0.5)
        ui.text(x + 12, y + lift + 40, 0.78, string.format("COST %d", card.cost), 1.0, 0.85, 0.45, affordable and 1.0 or 0.5)
        ui.text(x + 12, y + lift + 78, 0.78, ui.wrap(card.desc, 20), 0.82, 0.9, 0.96, affordable and 1.0 or 0.5)
        ui.text(x + 12, y + lift + h - 28, 0.72, "[" .. tostring(i) .. "]", 0.6, 0.76, 0.9, 0.9)
        if hover and ui.clicked and state.phase == "player" then
            state.pending_play = i
        end
    end

    if state.phase == "player" and not state.autoplay then
        if ui.button(ui.W - 230, ui.H - 290, 190, 42, "END TURN (SPACE)", { scale = 0.82 }) then
            state.pending_end = true
        end
    end

    if state.phase == "reward" then
        ui.center_panel("CHOOSE A CARD REWARD", { "1..3 or click a card below", "" }, { w = 560, h = 150 })
        for i, id in ipairs(state.rewards or {}) do
            local card = CARDS[id]
            local x = ui.W * 0.5 - 390 + (i - 1) * 270
            local clicked = ui.button(x, ui.H * 0.5 - 20, 240, 130,
                string.format("%d  %s\nCOST %d\n%s", i, card.name, card.cost, card.desc), {
                    scale = 0.86, r = card.color[1] * 0.2, g = card.color[2] * 0.2, b = card.color[3] * 0.22,
                })
            if clicked then state.pending_reward = i end
        end
    elseif state.phase == "victory" then
        ui.center_panel("STARLIT DECK VICTORIOUS", {
            string.format("Deck size %d   HP %d/%d   Turns %d", #state.deck, p.hp, p.max_hp, state.turn),
            "Every card is a data row in CARDS - add keywords like exhaust or poison",
        })
    elseif state.phase == "dead" then
        ui.center_panel("DEFEATED", { "The stars dim... SPACE to restart" })
    else
        ui.hint("1..5 or click a card   SPACE end turn   Read the enemy intent before spending energy")
    end
end

function M.on_init()
    test.init("ccg")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        turn = 0,
        encounter = 1,
        phase = "player",
        log = {},
        rewards = nil,
        enemy_flash = 0.0,
        deck = { "strike", "strike", "strike", "strike", "guard", "guard", "guard", "fireball", "mend" },
        player = { hp = 60, max_hp = 60, energy = 3, max_energy = 3, block = 0 },
    }
    test.started = true
    gfx.setup({
        clear = { 0.02, 0.015, 0.045 },
        dir = { 0.25, -1.0, 0.4 },
        dir_color = { 0.88, 0.84, 1.0 },
        dir_intensity = 1.3,
        exposure = 1.15,
        bloom = 0.65,
        ibl = 0.85,
    })
    -- Astral tabletop diorama.
    gfx.box(4.0, -0.25, 0.0, 18.0, 0.5, 10.0, 0.05, 0.04, 0.09, { roughness = 0.7, emissive = 0.16 })
    gfx.box(4.0, 2.4, -4.0, 16.0, 4.8, 0.4, 0.06, 0.05, 0.11, { roughness = 0.8, emissive = 0.18 })
    for i, p in ipairs({ { 2.5, -2.0 }, { 5.5, -2.0 }, { 4.0, -2.6 } }) do
        gfx.box(p[1], 1.8 + i * 0.5, p[2], 1.4 + i * 0.3, 3.6 + i, 0.35, 0.12, 0.1, 0.2, { emissive = 0.3 })
    end
    state.hero_box = gfx.box(-1.2, 0.9, 0.5, 0.9, 1.6, 0.9, 0.3, 0.65, 1.0, { emissive = 0.45, roughness = 0.4 })
    state.hero_core = gfx.box(-1.2, 1.7, 0.5, 0.5, 0.5, 0.5, 0.85, 0.95, 1.0, { emissive = 0.95 })
    state.enemy_box = gfx.box(9.2, 1.1, -0.4, 1.5, 2.2, 1.5, 0.4, 0.95, 0.65, { emissive = 0.5, roughness = 0.4 })
    state.enemy_core = gfx.box(9.2, 2.0, -0.4, 0.7, 0.7, 0.7, 1.0, 0.95, 0.8, { emissive = 1.0 })
    state.deck_stack = gfx.box(4.0, 0.35, 2.4, 1.4, 0.4, 0.9, 0.55, 0.45, 1.0, { emissive = 0.5 })
    gfx.box(4.0, 0.65, 2.4, 1.2, 0.25, 0.7, 0.95, 0.85, 0.45, { emissive = 0.8 })
    start_encounter(1)
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_input(inp, dt)
    if state.pending_play then
        local i = state.pending_play
        state.pending_play = nil
        if state.phase == "player" then play_card(i) end
    end
    if state.pending_end then
        state.pending_end = nil
        start_enemy_turn()
    end
    if state.pending_reward then
        local i = state.pending_reward
        state.pending_reward = nil
        choose_reward(i)
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(55.0) end
end

return M
