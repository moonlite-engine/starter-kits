-- FIGHTING (FTG) starter-kit: "Rift Duel"
--
-- Core loop: 2.5D 1v1 duel with real frame-data states (startup / active / recovery),
-- hitstun, chip damage, blocking, pushback and a super meter. Best of three rounds against
-- a telegraphed AI opponent.
--
-- Controls: A/D move, LMB light, F/Q heavy, hold RMB block, SPACE dash, B super (full meter).

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local STAGE_MIN, STAGE_MAX = 1.0, 9.0
local FLOOR_Y = 0.0

local ATTACKS = {
    light = { startup = 0.07, active = 0.07, recovery = 0.14, damage = 8.0, range = 1.95, push = 2.6, hitstun = 0.22 },
    heavy = { startup = 0.18, active = 0.09, recovery = 0.30, damage = 17.0, range = 2.25, push = 5.5, hitstun = 0.38 },
    super = { startup = 0.22, active = 0.14, recovery = 0.45, damage = 30.0, range = 2.8, push = 9.0, hitstun = 0.55 },
}

local state = {}

local function new_fighter(x, facing, is_ai)
    return {
        x = x, y = FLOOR_Y, vx = 0.0, facing = facing, is_ai = is_ai,
        hp = 100.0, max_hp = 100.0, meter = 0.0,
        state = "idle", state_time = 0.0,
        attack = nil, attack_kind = nil, attack_phase = "startup",
        attack_timer = 0.0, hit_done = false,
        blocking = false, stun = 0.0, flash = 0.0,
        ai_timer = 0.4, ai_plan = "idle",
        dash_time = 0.0, dash_dx = 0.0, dash_cd = 0.0,
        body = nil, head = nil, arm = nil,
    }
end

local function reset_round()
    state.player = state.player or new_fighter(3.2, 1, false)
    state.enemy = state.enemy or new_fighter(6.8, -1, true)
    for _, f in ipairs({ state.player, state.enemy }) do
        f.hp = f.max_hp
        f.vx = 0.0
        f.state = "idle"
        f.state_time = 0.0
        f.attack = nil
        f.stun = 0.0
        f.blocking = false
        f.dash_time = 0.0
        f.flash = 0.0
    end
    state.player.x = 3.2
    state.player.facing = 1
    state.enemy.x = 6.8
    state.enemy.facing = -1
    state.timer = 30.0
    state.phase = "intro"
    state.phase_time = 0.0
    state.hitstop = 0.0
end

local function start_attack(f, kind)
    if f.stun > 0.0 or f.dash_time > 0.0 or f.state == "attack" then
        return
    end
    if kind == "super" then
        if f.meter < 100.0 then
            return
        end
        f.meter = 0.0
    end
    local def = ATTACKS[kind]
    f.state = "attack"
    f.state_time = 0.0
    f.attack = def
    f.attack_kind = kind
    f.attack_phase = "startup"
    f.attack_timer = def.startup
    f.hit_done = false
    f.blocking = false
end

local function start_dash(f, dir)
    if f.dash_cd > 0.0 or f.dash_time > 0.0 or f.stun > 0.0 or f.state == "attack" then
        return
    end
    f.dash_time = 0.16
    f.dash_dx = dir
    f.dash_cd = 0.8
    f.blocking = false
    gfx.emit(f.x, 0.6, 0.0, 10, 0.55, 0.85, 1.0, 0.5, 2.5, 0.12, 0.3)
    gfx.tone(f.x, 1.0, 0.0, 620.0, 0.08, 0.25)
end

local function try_hit(attacker, defender)
    local a = attacker.attack
    if not a or attacker.hit_done then
        return
    end
    local dx = defender.x - attacker.x
    if dx * attacker.facing <= 0.0 then
        return
    end
    if math.abs(dx) > a.range then
        return
    end
    attacker.hit_done = true
    if defender.stun > 0.0 then
        return
    end
    local blocked = defender.blocking and defender.facing == -attacker.facing
    local damage = blocked and (attacker.attack_kind == "heavy" and 2.0 or 0.8) or a.damage
    defender.hp = math.max(0.0, defender.hp - damage)
    defender.vx = attacker.facing * (blocked and a.push * 0.45 or a.push)
    defender.flash = 0.12
    if not blocked then
        defender.stun = a.hitstun
        defender.state = "hitstun"
        defender.state_time = 0.0
        defender.attack = nil
        attacker.meter = math.min(100.0, attacker.meter + (attacker.attack_kind == "super" and 0.0 or 12.0))
        gfx.emit(defender.x, 1.15, 0.2, 16, 1.0, 0.75, 0.4, 1.5, 5.5, 0.15, 0.35)
        gfx.tone(defender.x, 1.1, 0.0, 160.0 + (attacker.attack_kind == "heavy" and -30 or 0), 0.12, 0.45)
        state.hitstop = 0.035
    else
        gfx.emit(defender.x + defender.facing * 0.5, 1.0, 0.2, 8, 0.5, 0.75, 1.0, 1.0, 3.0, 0.12, 0.25)
        gfx.tone(defender.x, 1.0, 0.0, 320.0, 0.09, 0.3)
        state.hitstop = 0.02
    end
end

local function update_fighter(f, opp, dt)
    f.flash = math.max(0.0, f.flash - dt)
    f.dash_cd = math.max(0.0, f.dash_cd - dt)
    f.state_time += dt

    if f.hp <= 0.0 then
        f.state = "dead"
        f.attack = nil
        f.vx = f.vx * math.max(0.0, 1.0 - dt * 8.0)
        f.x = mathx.clamp(f.x + f.vx * dt, STAGE_MIN, STAGE_MAX)
        return
    end

    if f.stun > 0.0 then
        f.stun -= dt
        f.blocking = false
        f.state = "hitstun"
        f.vx = f.vx * math.max(0.0, 1.0 - dt * 7.0)
        f.x = mathx.clamp(f.x + f.vx * dt, STAGE_MIN, STAGE_MAX)
        return
    end

    if f.state == "hitstun" then
        f.state = "idle"
    end

    if f.dash_time > 0.0 then
        f.dash_time -= dt
        f.x = mathx.clamp(f.x + f.dash_dx * 13.0 * dt, STAGE_MIN, STAGE_MAX)
        f.vx = 0.0
        return
    end

    -- Advance active attack windows.
    if f.state == "attack" and f.attack then
        f.attack_timer -= dt
        if f.attack_timer <= 0.0 then
            if f.attack_phase == "startup" then
                f.attack_phase = "active"
                f.attack_timer = f.attack.active
            elseif f.attack_phase == "active" then
                f.attack_phase = "recovery"
                f.attack_timer = f.attack.recovery
            else
                f.state = "idle"
                f.attack = nil
            end
        end
        if f.attack and f.attack_phase == "active" then
            try_hit(f, opp)
        end
        f.x = mathx.clamp(f.x + f.vx * dt, STAGE_MIN, STAGE_MAX)
        f.vx = f.vx * math.max(0.0, 1.0 - dt * 9.0)
        return
    end

    f.x = mathx.clamp(f.x + f.vx * dt, STAGE_MIN, STAGE_MAX)
    f.vx = f.vx * math.max(0.0, 1.0 - dt * 9.0)

    -- Face the opponent automatically when neutral.
    if math.abs(opp.x - f.x) > 0.05 then
        f.facing = opp.x > f.x and 1 or -1
    end
end

local function ai_think(inp, dt)
    local f = state.enemy
    local p = state.player
    if state.phase ~= "fight" or f.hp <= 0.0 or p.hp <= 0.0 then
        return 0.0, false
    end
    local dist = math.abs(p.x - f.x)
    f.ai_timer -= dt
    local move = 0.0
    local want_block = false

    if f.ai_timer <= 0.0 then
        f.ai_timer = 0.42 + math.random() * 0.3
        if dist > 2.0 then
            f.ai_plan = "approach"
        elseif p.state == "attack" and math.random() < 0.55 then
            f.ai_plan = "block"
        else
            local roll = math.random()
            if roll < 0.5 then
                f.ai_plan = "light"
            elseif roll < 0.72 then
                f.ai_plan = "heavy"
            elseif roll < 0.84 then
                f.ai_plan = "block"
            else
                f.ai_plan = "retreat"
            end
        end
    end

    if f.ai_plan == "block" then
        want_block = true
    elseif f.ai_plan == "approach" then
        if dist > 1.75 then move = f.facing end
    elseif f.ai_plan == "retreat" then
        move = -f.facing * 0.7
    elseif f.ai_plan == "light" then
        if dist <= ATTACKS.light.range then
            start_attack(f, "light")
            f.ai_plan = "wait"
        else
            move = f.facing
        end
    elseif f.ai_plan == "heavy" then
        if dist <= ATTACKS.heavy.range then
            start_attack(f, "heavy")
            f.ai_plan = "wait"
        else
            move = f.facing
        end
    end
    return move, want_block
end

local function autopilot_inputs(dt)
    local p = state.player
    local e = state.enemy
    if state.phase ~= "fight" or p.hp <= 0.0 or e.hp <= 0.0 then
        return 0.0, false, false, false, false, false
    end
    local dx = e.x - p.x
    local dist = math.abs(dx)
    local move = 0.0
    local block = false
    local light, heavy, dash, super = false, false, false, false

    local enemy_threat = (e.state == "attack" and e.attack and e.attack_phase ~= "recovery" and dist < 3.0)
    if enemy_threat and p.meter < 100.0 then
        block = true
    elseif dist > 1.85 then
        move = dx > 0 and 1.0 or -1.0
    else
        if p.meter >= 100.0 and dist <= ATTACKS.super.range and e.state ~= "attack" then
            super = true
        elseif e.state == "hitstun" or e.state == "idle" then
            light = true
        elseif e.state == "attack" and e.attack and e.attack_phase == "recovery" then
            heavy = true
        else
            light = true
        end
    end
    -- Escape corner when low on health.
    if p.hp < 25.0 and p.dash_cd <= 0.0 and dist < 1.6 and not enemy_threat then
        dash = true
        move = -dx > 0 and 1.0 or -1.0
    end
    return move, block, light, heavy, dash, super
end

local function update_player_input(inp, dt)
    local p = state.player
    local move, block, light, heavy, dash, super = 0.0, false, false, false, false, false
    if state.autoplay then
        move, block, light, heavy, dash, super = autopilot_inputs(dt)
    else
        move = input.axis_x(inp)
        block = input.down(inp, input.SECONDARY)
        light = input.pressed(inp, input.PRIMARY) or input.down(inp, input.PRIMARY)
        heavy = input.pressed(inp, input.ABILITY)
        dash = input.pressed(inp, input.JUMP)
        super = input.pressed(inp, input.ULT)
    end

    if state.phase == "fight" and p.hp > 0.0 then
        p.blocking = block and p.state ~= "attack" and p.stun <= 0.0
        if not p.blocking and p.state ~= "attack" and p.stun <= 0.0 and p.dash_time <= 0.0 then
            local target_vx = move * 4.2
            p.vx = mathx.damp(p.vx, target_vx, 22.0, dt)
        end
        if light then
            start_attack(p, "light")
        elseif heavy then
            start_attack(p, "heavy")
        elseif super then
            start_attack(p, "super")
        end
        if dash then
            local dir = move ~= 0.0 and move or -p.facing
            start_dash(p, dir)
        end
    end
end

local function update_round(dt)
    state.phase_time += dt
    if state.phase == "intro" then
        if state.phase_time > 0.75 then
            state.phase = "fight"
            state.phase_time = 0.0
            gfx.tone(5.0, 1.5, 0.0, 440.0, 0.3, 0.45)
        end
        return
    end
    if state.phase == "ko" then
        if state.phase_time > 1.5 then
            if state.player_wins >= 2 or state.enemy_wins >= 2 then
                state.match_over = true
                if state.player_wins >= 2 and state.autoplay then
                    test.pass(string.format("rounds=%d-%d time=%.1fs", state.player_wins, state.enemy_wins, state.time))
                end
            else
                state.round += 1
                reset_round()
            end
        end
        return
    end
    if state.phase ~= "fight" then
        return
    end

    state.timer -= dt
    local p = state.player
    local e = state.enemy
    local pko = p.hp <= 0.0
    local eko = e.hp <= 0.0
    if pko or eko or state.timer <= 0.0 then
        state.phase = "ko"
        state.phase_time = 0.0
        local player_won = eko or (not pko and p.hp >= e.hp)
        if player_won then
            state.player_wins += 1
        else
            state.enemy_wins += 1
        end
        state.last_round_winner = player_won and "PLAYER" or "RIVAL"
        gfx.emit((p.x + e.x) * 0.5, 1.2, 0.0, 64, 1.0, 0.7, 0.3, 2.0, 8.0, 0.2, 0.9)
        gfx.shock((p.x + e.x) * 0.5, 0.8, 0.0, 6.0, 0.7)
        gfx.tone((p.x + e.x) * 0.5, 1.2, 0.0, 140.0, 0.6, 0.6)
        if state.autoplay and not player_won and state.enemy_wins >= 2 then
            test.fail("rival won the match")
        end
    end
end

local function update_visuals(dt)
    local p = state.player
    local e = state.enemy
    local mid = (p.x + e.x) * 0.5
    local cam_x = mathx.clamp(mid, 4.0, 6.0)
    moonlite.set_camera(cam_x, 2.3, 10.5, cam_x, 1.35, 0.0)
    moonlite.set_listener(0.0, 1.4, 0.0, 0.0, 0.0, -1.0)

    local function draw_fighter(f, is_enemy)
        local col = is_enemy and { 0.92, 0.36, 0.38 } or { 0.28, 0.72, 1.0 }
        local bob = f.state == "idle" and math.sin(state.time * 4.0 + (is_enemy and 1.5 or 0.0)) * 0.04 or 0.0
        local lean = f.state == "hitstun" and -0.35 * f.facing or 0.0
        local fx = f.x + lean
        local crouch = f.blocking and -0.12 or 0.0
        gfx.move(f.body, fx, 0.72 + bob + crouch, 0.0, f.facing > 0 and 0.0 or math.pi)
        gfx.move(f.head, fx, 1.45 + bob + crouch, 0.0, f.facing > 0 and 0.0 or math.pi)
        -- Arm extends during the active window of an attack.
        local reach = 0.0
        if f.state == "attack" and f.attack and f.attack_phase == "active" then
            reach = 0.75
        elseif f.state == "attack" and f.attack_phase == "startup" then
            reach = -0.15
        end
        local guard = f.blocking and 0.55 or 0.0
        gfx.move(f.arm, fx + f.facing * (0.55 + reach + guard), 1.05 + bob + crouch, 0.15, f.facing > 0 and 0.0 or math.pi)
        if f.flash > 0.0 then
            gfx.set_emissive(f.body, 1.0)
        else
            gfx.set_emissive(f.body, 0.42)
        end
        if state.phase == "fight" and state.hitstop <= 0.0 then
            gfx.light(f.x, 1.5, 1.0, 6.0, col[1], col[2], col[3], 1.8)
        end
    end
    draw_fighter(p, false)
    draw_fighter(e, true)

    -- Stage accent lights pulse gently.
    local pulse = 0.6 + 0.4 * math.sin(state.time * 2.0)
    gfx.set_emissive(state.ring, 0.5 + pulse * 0.5)
    gfx.set_emissive(state.back_light, 0.5 + pulse * 0.4)
end

local function draw_ui(inp)
    local p = state.player
    local e = state.enemy
    ui.header("FIGHTING - RIFT DUEL",
              string.format("ROUND %d   WINS %d - %d", state.round, state.player_wins, state.enemy_wins))
    -- Health bars face each other.
    local bar_w = 460
    ui.bar(40, 66, bar_w, 24, p.hp / p.max_hp, 0.3, 0.78, 1.0)
    ui.text(44, 96, 0.95, "ECHO", 0.7, 0.92, 1.0, 1.0)
    ui.bar(ui.W - 40 - bar_w, 66, bar_w, 24, e.hp / e.max_hp, 0.95, 0.36, 0.38)
    ui.text_right(ui.W - 44, 96, 0.95, "RIVAL", 1.0, 0.78, 0.78, 1.0)
    -- Round pips.
    for i = 1, 2 do
        local on_p = i <= state.player_wins
        ui.rect(40 + (i - 1) * 26, 122, 18, 10, on_p and 0.35 or 0.12, on_p and 0.85 or 0.15, on_p and 1.0 or 0.2, 1.0)
        local on_e = i <= state.enemy_wins
        ui.rect(ui.W - 58 - (i - 1) * 26, 122, 18, 10, on_e and 0.95 or 0.12, on_e and 0.35 or 0.15, on_e and 0.38 or 0.2, 1.0)
    end
    ui.text_center(62, 1.8, string.format("%02d", math.max(0, math.ceil(state.timer))), 0.95, 0.95, 0.85, 1.0)
    -- Super meter.
    ui.rect(40, ui.H - 62, 300, 12, 0.1, 0.12, 0.18, 0.9)
    ui.rect(40, ui.H - 62, 300 * (p.meter / 100.0), 12, 1.0, 0.78, 0.3, 1.0)
    ui.text(40, ui.H - 44, 0.8, p.meter >= 100.0 and "SUPER READY - PRESS B" or "SUPER METER", 1.0, 0.85, 0.45, 1.0)

    if state.phase == "intro" then
        ui.center_panel("ROUND " .. tostring(state.round), { "READY...", "A/D move  LMB light  F heavy  RMB block  SPACE dash  B super" })
    elseif state.phase == "ko" and not state.match_over then
        ui.center_panel(state.last_round_winner .. " TAKES THE ROUND", { string.format("Score %d - %d", state.player_wins, state.enemy_wins) })
    elseif state.match_over then
        local won = state.player_wins >= 2
        ui.center_panel(won and "VICTORY" or "DEFEAT", {
            string.format("Rounds %d - %d", state.player_wins, state.enemy_wins),
            "Tune ATTACKS frame data to rebalance instantly",
        })
    else
        ui.hint("A/D move   LMB light   F heavy   hold RMB block   SPACE dash   B super at full meter")
    end
end

function M.on_init()
    test.init("fighting")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        round = 1,
        player_wins = 0,
        enemy_wins = 0,
        timer = 30.0,
        phase = "intro",
        phase_time = 0.0,
        hitstop = 0.0,
        match_over = false,
        player = nil,
        enemy = nil,
    }
    test.started = true

    gfx.setup({
        clear = { 0.02, 0.018, 0.04 },
        dir = { 0.2, -1.0, 0.3 },
        dir_color = { 0.85, 0.88, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.15,
        bloom = 0.6,
        ibl = 0.8,
    })

    -- Stage floor + back wall + pillars.
    gfx.box(5.0, -0.25, 0.0, 12.0, 0.5, 6.0, 0.05, 0.06, 0.1, { roughness = 0.7, emissive = 0.15 })
    gfx.box(5.0, 2.5, -4.5, 16.0, 5.0, 0.5, 0.07, 0.08, 0.14, { roughness = 0.75, emissive = 0.18 })
    state.back_light = gfx.box(5.0, 3.6, -4.1, 9.0, 0.22, 0.1, 0.8, 0.45, 1.0, { emissive = 1.0 })
    state.ring = gfx.box(5.0, 0.03, 0.0, 10.0, 0.06, 0.22, 0.95, 0.72, 0.32, { emissive = 0.9 })
    for _, x in ipairs({ 0.5, 9.5 }) do
        gfx.box(x, 2.2, -3.0, 0.8, 4.4, 0.8, 0.1, 0.12, 0.2, { emissive = 0.22, roughness = 0.6 })
        gfx.box(x, 4.5, -3.0, 0.5, 0.3, 0.5, 1.0, 0.78, 0.35, { emissive = 1.0, light = { 1.0, 0.75, 0.35, 2.2, 10.0 } })
    end
    -- Crowd silhouettes.
    for i = 0, 7 do
        gfx.box(0.8 + i * 1.2, 0.55, -2.4, 0.6, 1.1, 0.4, 0.04, 0.05, 0.09, { emissive = 0.1 })
    end

    reset_round()
    -- Fighter visuals (recreated once; reset_round keeps the fighter tables).
    for _, pair in ipairs({ { state.player, false }, { state.enemy, true } }) do
        local f, is_enemy = pair[1], pair[2]
        local c = is_enemy and { 0.92, 0.36, 0.38 } or { 0.28, 0.72, 1.0 }
        f.body = gfx.box(f.x, 0.72, 0.0, 0.72, 1.2, 0.55, c[1], c[2], c[3], { emissive = 0.42, roughness = 0.4 })
        f.head = gfx.box(f.x, 1.45, 0.0, 0.42, 0.4, 0.42, 0.85, 0.93, 1.0, { emissive = 0.7 })
        f.arm = gfx.box(f.x + f.facing * 0.55, 1.05, 0.15, 0.7, 0.22, 0.24, c[1] * 1.2, c[2] * 1.2, c[3] * 1.2, { emissive = 0.6 })
    end
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt

    if state.hitstop > 0.0 then
        state.hitstop -= dt
        dt = 0.0
    end
    if dt > 0.0 then
        update_player_input(inp, dt)
        -- Enemy AI returns a move axis + block request; translate into fighter fields.
        if state.phase == "fight" and state.enemy.hp > 0.0 and state.enemy.stun <= 0.0 and state.enemy.state ~= "attack" then
            local move, block = ai_think(inp, dt)
            state.enemy.blocking = block
            if not block then
                state.enemy.vx = mathx.damp(state.enemy.vx, move * 3.5, 18.0, dt)
            end
        else
            state.enemy.blocking = false
        end
        update_fighter(state.player, state.enemy, dt)
        update_fighter(state.enemy, state.player, dt)
        update_round(dt)
    end

    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then
        test.watchdog(60.0)
    end
end

return M
