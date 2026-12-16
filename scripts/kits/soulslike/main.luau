-- SOULSLIKE starter-kit: "Ashen Vigil"
--
-- Core loop: stamina-managed boss duel. Light/heavy attacks spend stamina, dodge rolls grant
-- i-frames, flasks heal, and death sends you back to the bonfire with the boss reset (tough
-- but fair). The boss telegraphs every swing; its second phase speeds up at half health.
--
-- Controls: WASD move, LMB light attack, F/Q heavy attack, SPACE roll, E heal flask.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local ARENA = 11.0
local BONFIRE = { x = -8.5, z = 6.5 }
local state = {}

local function reset_boss()
    local prev_box = state.boss and state.boss.box
    local prev_head = state.boss and state.boss.head
    state.boss = {
        x = 3.5, z = -3.0, hp = 220, max_hp = 220, radius = 1.25,
        speed = 2.0, attack_timer = 1.8, windup = 0.0, windup_max = 0.0,
        attack_kind = nil, flash = 0.0, phase = 1,
        box = prev_box, head = prev_head,
    }
end

local function reset_player(at_bonfire)
    local p = state.player
    p.hp = 120.0
    p.max_hp = 120.0
    p.stamina = 100.0
    p.max_stamina = 100.0
    p.flasks = 4
    p.x = at_bonfire and BONFIRE.x or 0.0
    p.z = at_bonfire and BONFIRE.z + 1.0 or 2.0
    p.attack_cd = 0.0
    p.attack_phase = nil
    p.roll_time = 0.0
    p.roll_cd = 0.0
    p.heal_time = 0.0
    p.invuln = 0.0
    p.stamina_delay = 0.0
    p.swing = 0.0
    p.facing = 0.0
    p.buffered_stamina = 0.0
end

local function hurt_player(amount)
    local p = state.player
    if p.invuln > 0.0 then return end
    p.hp = math.max(0.0, p.hp - amount)
    p.invuln = 0.35
    p.roll_time = 0.0
    gfx.emit(p.x, 1.0, p.z, 20, 1.0, 0.3, 0.25, 1.5, 5.0, 0.15, 0.45)
    gfx.tone(p.x, 1.0, p.z, 110.0, 0.25, 0.5)
    if p.hp <= 0.0 then
        state.deaths += 1
        state.phase = "dead"
        state.phase_timer = 0.0
        test.log(string.format("Died to the Ashen Knight (death %d)", state.deaths))
    end
end

local function boss_strike()
    local b = state.boss
    local p = state.player
    local dist = mathx.dist2(b.x, b.z, p.x, p.z)
    local reach = b.phase == 2 and 4.1 or 3.4
    if b.attack_kind == "slam" then
        -- Slam targets the ground around the boss with a larger radius.
        gfx.shock(b.x, 0.6, b.z, reach, 0.7)
        if dist < reach then hurt_player(b.phase == 2 and 30.0 or 24.0) end
    elseif b.attack_kind == "sweep" then
        gfx.shock(b.x, 0.8, b.z, reach, 0.5)
        if dist < reach then hurt_player(b.phase == 2 and 20.0 or 16.0) end
    else
        -- Lunge toward the player's current position.
        local dx, dz = p.x - b.x, p.z - b.z
        local lx, lz, l = mathx.norm2(dx, dz)
        if l > 0.01 then
            b.x += lx * 3.0
            b.z += lz * 3.0
        end
        gfx.emit(b.x, 0.9, b.z, 26, 0.85, 0.4, 1.0, 1.5, 6.0, 0.18, 0.5)
        if dist < reach * 0.85 then hurt_player(b.phase == 2 and 24.0 or 19.0) end
    end
    gfx.tone(b.x, 1.2, b.z, 90.0, 0.35, 0.5)
    b.windup = 0.0
    b.attack_kind = nil
    b.attack_timer = (b.phase == 2 and 0.85 or 1.35) + math.random() * 0.3
end

local function damage_boss(amount)
    local b = state.boss
    b.hp = math.max(0.0, b.hp - amount)
    b.flash = 0.12
    state.souls += math.floor(amount)
    gfx.emit(b.x, 1.1, b.z, 14, 1.0, 0.7, 0.35, 1.5, 4.5, 0.15, 0.35)
    gfx.tone(b.x, 1.1, b.z, 320.0, 0.08, 0.35)
    if b.hp <= 110.0 and b.phase == 1 then
        b.phase = 2
        b.speed = 2.7
        gfx.emit(b.x, 1.3, b.z, 48, 0.8, 0.35, 1.0, 2.0, 7.0, 0.2, 0.8)
        gfx.shock(b.x, 0.8, b.z, 5.0, 0.6)
        test.log("Ashen Knight enters phase 2")
    end
    if b.hp <= 0.0 then
        state.victory = true
        state.win_time = state.time
        gfx.emit(b.x, 1.2, b.z, 96, 1.0, 0.6, 0.25, 2.0, 9.0, 0.22, 1.2)
        gfx.shock(b.x, 0.8, b.z, 7.0, 0.9)
        gfx.tone(b.x, 1.2, b.z, 130.0, 0.9, 0.55)
        if state.autoplay then
            test.pass(string.format("deaths=%d flasks=%d souls=%d time=%.1fs", state.deaths, state.player.flasks, state.souls, state.time))
        end
    end
end

local function start_attack(kind)
    local p = state.player
    local cost = kind == "heavy" and 30.0 or 17.0
    if p.stamina < cost or p.attack_cd > 0.0 or p.roll_time > 0.0 or p.heal_time > 0.0 then
        return
    end
    p.stamina -= cost
    p.stamina_delay = 0.55
    p.attack_cd = kind == "heavy" and 0.62 or 0.36
    p.attack_kind = kind
    p.attack_phase = "active"
    p.swing = kind == "heavy" and 0.3 or 0.18
    local dx, dz = state.boss.x - p.x, state.boss.z - p.z
    local dist = mathx.len2(dx, dz)
    local range = kind == "heavy" and 2.9 or 2.4
    if dist < range + state.boss.radius then
        local dmg = (kind == "heavy" and 31.0 or 17.0) + math.random(0, 3)
        damage_boss(dmg)
    end
    local fx, fz = math.sin(p.facing), math.cos(p.facing)
    gfx.emit(p.x + fx * 1.4, 1.0, p.z + fz * 1.4, 12, 0.75, 0.9, 1.0, 1.5, 4.5, 0.13, 0.28)
    gfx.tone(p.x, 1.0, p.z, kind == "heavy" and 260.0 or 420.0, 0.1, 0.35)
end

local function autopilot(dt)
    local p = state.player
    local b = state.boss
    local dx, dz = b.x - p.x, b.z - p.z
    local dist = mathx.len2(dx, dz)
    local lx, lz = mathx.norm2(dx, dz)
    local move_x, move_z = lx, lz
    local attack, heavy, roll, heal = false, false, false, false
    p.facing = mathx.yaw_to(p.x, p.z, b.x, b.z)

    -- Heal when safe and hurt.
    if p.hp < 52.0 and p.flasks > 0 and b.windup <= 0.0 and dist > 3.8 then
        heal = true
        move_x, move_z = -lx, -lz
    end
    -- Roll through telegraphs.
    if b.windup > 0.0 and b.windup < 0.25 and dist < 4.6 and p.stamina >= 25.0 and p.roll_cd <= 0.0 then
        roll = true
        move_x, move_z = -lz, lx
    elseif p.hp < 30.0 and b.windup > 0.0 and p.stamina >= 25.0 and p.roll_cd <= 0.0 then
        roll = true
    elseif dist > 2.3 then
        move_x, move_z = lx, lz
    else
        move_x, move_z = 0.0, 0.0
        if b.windup <= 0.0 and p.stamina >= 17.0 and p.attack_cd <= 0.0 then
            if b.attack_timer > 0.5 and p.stamina >= 40.0 then
                heavy = true
            else
                attack = true
            end
        end
    end
    return move_x, move_z, attack, heavy, roll, heal
end

local function update_player(inp, dt)
    local p = state.player
    local mx, mz, attack, heavy, roll, heal = 0.0, 0.0, false, false, false, false
    if state.autoplay then
        mx, mz, attack, heavy, roll, heal = autopilot(dt)
    else
        mx, mz = input.axis_x(inp), -input.axis_y(inp)
        attack = input.pressed(inp, input.PRIMARY)
        heavy = input.pressed(inp, input.ABILITY)
        roll = input.pressed(inp, input.JUMP)
        heal = input.pressed(inp, input.INTERACT)
        local wx, wz = input.pointer(inp, 24.0, 18.0)
        local tx, tz = wx - 12.0, wz - 9.0
        if mathx.len2(tx - p.x, tz - p.z) > 0.3 then
            p.facing = mathx.yaw_to(p.x, p.z, tx, tz)
        end
    end

    p.attack_cd = math.max(0.0, p.attack_cd - dt)
    p.roll_cd = math.max(0.0, p.roll_cd - dt)
    p.invuln = math.max(0.0, p.invuln - dt)
    p.swing = math.max(0.0, p.swing - dt)
    p.heal_time = math.max(0.0, p.heal_time - dt)

    -- Stamina recovers after a short delay.
    if p.stamina_delay > 0.0 then
        p.stamina_delay -= dt
    else
        p.stamina = math.min(p.max_stamina, p.stamina + 28.0 * dt)
    end

    if p.roll_time > 0.0 then
        p.roll_time -= dt
        p.x += p.roll_dx * 15.0 * dt
        p.z += p.roll_dz * 15.0 * dt
        p.invuln = math.max(p.invuln, 0.06)
        gfx.emit(p.x, 0.5, p.z, 2, 0.5, 0.5, 0.6, 0.2, 1.0, 0.09, 0.25)
    elseif p.heal_time > 0.0 then
        -- healing applied at the end of the flask animation
    else
        local lx, lz, l = mathx.norm2(mx, mz)
        if l > 0.05 then
            p.x += lx * 5.0 * dt
            p.z += lz * 5.0 * dt
        end
    end
    p.x = mathx.clamp(p.x, -ARENA, ARENA)
    p.z = mathx.clamp(p.z, -ARENA, ARENA)

    if roll and p.roll_cd <= 0.0 and p.stamina >= 25.0 and p.roll_time <= 0.0 then
        local lx, lz, l = mathx.norm2(mx, mz)
        if l < 0.05 then lx, lz = -math.sin(p.facing), -math.cos(p.facing) end
        p.roll_dx, p.roll_dz = lx, lz
        p.roll_time = 0.26
        p.roll_cd = 0.32
        p.stamina -= 25.0
        p.stamina_delay = 0.55
        p.heal_time = 0.0
        gfx.tone(p.x, 0.8, p.z, 720.0, 0.08, 0.28)
    end
    if heal and p.heal_time <= 0.0 and p.flasks > 0 and p.roll_time <= 0.0 then
        p.flasks -= 1
        p.heal_time = 0.45
        p.pending_heal = 42.0
        gfx.tone(p.x, 1.0, p.z, 520.0, 0.18, 0.4)
    end
    if p.heal_time > 0.0 and p.heal_time <= dt and p.pending_heal then
        p.hp = math.min(p.max_hp, p.hp + p.pending_heal)
        p.pending_heal = nil
        gfx.emit(p.x, 1.1, p.z, 20, 0.45, 1.0, 0.7, 1.0, 4.0, 0.14, 0.5)
    end
    if attack then start_attack("light") end
    if heavy then start_attack("heavy") end
end

local function update_boss(dt)
    local b = state.boss
    local p = state.player
    b.flash = math.max(0.0, b.flash - dt)
    if state.victory or state.phase ~= "fight" then return end

    if b.windup > 0.0 then
        b.windup -= dt
        if b.windup <= 0.0 then boss_strike() end
        return
    end
    b.attack_timer -= dt
    local dx, dz = p.x - b.x, p.z - b.z
    local dist = mathx.len2(dx, dz)
    if b.attack_timer <= 0.0 and dist < 4.2 then
        local roll = math.random()
        b.attack_kind = roll < 0.45 and "sweep" or (roll < 0.78 and "slam" or "lunge")
        b.windup_max = (b.attack_kind == "slam" and 1.0 or 0.72) * (b.phase == 2 and 0.78 or 1.0)
        b.windup = b.windup_max
        gfx.tone(b.x, 1.2, b.z, 200.0, 0.15, 0.3)
    elseif dist > 2.6 then
        local lx, lz = mathx.norm2(dx, dz)
        b.x += lx * b.speed * dt
        b.z += lz * b.speed * dt
    end
    b.x = mathx.clamp(b.x, -ARENA + 1.0, ARENA - 1.0)
    b.z = mathx.clamp(b.z, -ARENA + 1.0, ARENA - 1.0)
end

local function update_flow(dt)
    if state.phase == "dead" then
        state.phase_timer += dt
        if state.phase_timer > 1.4 then
            reset_player(true)
            reset_boss()
            state.phase = "fight"
            gfx.tone(BONFIRE.x, 1.0, BONFIRE.z, 440.0, 0.4, 0.4)
        end
    end
end

local function update_visuals(dt)
    local p = state.player
    local b = state.boss
    local cam_x = mathx.clamp((p.x + b.x) * 0.5, -4.0, 4.0)
    local cam_z = mathx.clamp((p.z + b.z) * 0.5, -4.0, 4.0)
    gfx.cam_topdown(cam_x, cam_z, 14.0, 7.0)
    moonlite.set_listener(p.x, 1.2, p.z, 0.0, 0.0, -1.0)

    local roll_tilt = p.roll_time > 0.0 and 1.2 or 0.0
    gfx.move(p.box, p.x, 0.8 - roll_tilt * 0.25, p.z, p.facing)
    gfx.move(p.head, p.x, 1.42 - roll_tilt * 0.3, p.z, p.facing)
    local blade_ang = p.facing + (p.swing > 0.0 and (-0.9 + (1.0 - p.swing / 0.3) * 1.8) or 0.4)
    gfx.move(p.blade, p.x + math.sin(blade_ang) * 1.4, 1.0, p.z + math.cos(blade_ang) * 1.4, blade_ang)

    -- Boss body, horns and telegraph ring.
    local bscale = b.phase == 2 and 1.0 + 0.06 * math.sin(state.time * 9.0) or 1.0
    gfx.move(b.box, b.x, 1.05 * bscale, b.z, state.time * 0.8)
    gfx.move(b.head, b.x, 2.25 * bscale, b.z, -state.time * 0.6)
    gfx.set_emissive(b.box, b.flash > 0.0 and 1.0 or (b.phase == 2 and 0.8 or 0.45))
    gfx.set_color(b.box, b.phase == 2 and 0.9 or 0.55, 0.32, b.phase == 2 and 0.45 or 0.72)
    if b.windup > 0.0 and b.windup <= 0.18 then
        gfx.set_emissive(b.head, 1.2)
    end
    if b.windup > 0.0 then
        local reach = (b.phase == 2 and 4.1 or 3.4)
        local pulse = 1.0 - b.windup / math.max(0.01, b.windup_max)
        gfx.move_q(state.telegraph, b.x, 0.08, b.z, 0.7071, 0.0, 0.0, 0.7071)
        gfx.set_alpha(state.telegraph, 0.15 + pulse * 0.35)
        local col = b.attack_kind == "slam" and { 1.0, 0.45, 0.25 } or { 0.9, 0.3, 0.8 }
        gfx.set_color(state.telegraph, col[1], col[2], col[3])
    else
        gfx.park(state.telegraph)
    end

    -- Bonfire glow.
    gfx.set_emissive(state.bonfire, 0.65 + 0.3 * math.sin(state.time * 5.0))
    gfx.light(BONFIRE.x, 1.6, BONFIRE.z, 8.0, 1.0, 0.55, 0.25, 2.2)
    gfx.light(b.x, 2.0, b.z, 10.0, b.phase == 2 and 0.9 or 0.55, 0.35, 0.55, 2.4)
    gfx.light(p.x, 1.8, p.z, 8.0, 0.45, 0.72, 1.0, 2.0)
end

local function draw_ui(inp)
    local p = state.player
    local b = state.boss
    ui.header("SOULSLIKE - ASHEN VIGIL",
              string.format("DEATHS %d   SOULS %d   FLASKS %d", state.deaths, state.souls, p.flasks))
    -- Player bars.
    ui.bar(24, 62, 320, 18, p.hp / p.max_hp, 0.95, 0.35, 0.32)
    ui.text(28, 86, 0.82, string.format("HP %d/%d", math.max(0, math.floor(p.hp)), p.max_hp), 0.95, 0.9, 0.9, 1.0)
    ui.bar(24, 106, 320, 12, p.stamina / p.max_stamina, 0.45, 0.85, 0.55)
    ui.text(28, 124, 0.78, string.format("STAMINA %d", math.floor(p.stamina)), 0.82, 0.95, 0.86, 1.0)
    -- Boss bar centered.
    local bw = 560
    ui.panel(ui.W * 0.5 - bw * 0.5 - 16, 58, bw + 32, 78, 0.75)
    ui.text_center(64, 1.05, b.phase == 2 and "ASHEN KNIGHT - PHASE II" or "ASHEN KNIGHT", 0.98, 0.88, 0.82, 1.0)
    ui.bar(ui.W * 0.5 - bw * 0.5, 96, bw, 20, b.hp / b.max_hp, 0.95, 0.4, 0.32)
    if b.windup > 0.0 then
        local name = b.attack_kind == "slam" and "SLAM INCOMING" or (b.attack_kind == "lunge" and "LUNGE INCOMING" or "SWEEP INCOMING")
        ui.text_center(138, 1.05, name .. " - ROLL!", 1.0, 0.6, 0.35, 1.0)
        ui.bar(ui.W * 0.5 - 160, 164, 320, 8, 1.0 - b.windup / math.max(0.01, b.windup_max), 1.0, 0.5, 0.3)
    end
    if state.victory then
        ui.center_panel("VIGIL COMPLETE", {
            string.format("Time %.1fs   Deaths %d   Souls %d", state.win_time, state.deaths, state.souls),
            "Tune boss telegraph windows in update_boss() to change difficulty",
        })
    elseif state.phase == "dead" then
        ui.center_panel("ASHEN", { "You return to the bonfire..." })
    else
        ui.hint("WASD move   LMB light   F/Q heavy   SPACE roll (i-frames)   E flask heal")
    end
end

function M.on_init()
    test.init("soulslike")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        deaths = 0,
        souls = 0,
        victory = false,
        phase = "fight",
        phase_timer = 0.0,
        player = { x = 0.0, z = 2.0, facing = 0.0, hp = 120, max_hp = 120, stamina = 100, max_stamina = 100,
                   flasks = 4, attack_cd = 0.0, attack_kind = nil, attack_phase = nil, roll_time = 0.0,
                   roll_cd = 0.0, roll_dx = 0.0, roll_dz = 0.0, heal_time = 0.0, pending_heal = nil,
                   invuln = 0.0, stamina_delay = 0.0, swing = 0.0 },
        boss = nil,
    }
    test.started = true
    gfx.setup({
        clear = { 0.018, 0.016, 0.028 },
        dir = { 0.35, -1.0, 0.25 },
        dir_color = { 0.9, 0.86, 0.82 },
        dir_intensity = 1.25,
        exposure = 1.15,
        bloom = 0.6,
        ibl = 0.8,
    })
    -- Arena floor + broken pillars + embers.
    gfx.box(0.0, -0.25, 0.0, 24.0, 0.5, 24.0, 0.055, 0.05, 0.06, { roughness = 0.8, emissive = 0.16 })
    gfx.box(0.0, 0.02, 0.0, 12.0, 0.05, 12.0, 0.085, 0.075, 0.085, { roughness = 0.65, emissive = 0.16 })
    for i = 0, 7 do
        local a = i / 8.0 * math.pi * 2.0
        local x, z = math.cos(a) * 9.5, math.sin(a) * 9.5
        local h = 2.0 + (i % 3) * 1.4
        gfx.box(x, h * 0.5, z, 1.0, h, 1.0, 0.11, 0.1, 0.13, { emissive = 0.22, roughness = 0.7 })
        gfx.box(x, h + 0.08, z, 0.7, 0.16, 0.7, 0.95, 0.5, 0.25, { emissive = 0.85 })
    end
    -- Bonfire.
    gfx.box(BONFIRE.x, 0.25, BONFIRE.z, 1.6, 0.5, 1.6, 0.12, 0.1, 0.12, { emissive = 0.25 })
    state.bonfire = gfx.box(BONFIRE.x, 0.95, BONFIRE.z, 0.55, 1.1, 0.55, 1.0, 0.58, 0.25, { emissive = 0.9, roughness = 0.3 })
    -- Player visuals.
    local p = state.player
    p.box = gfx.box(p.x, 0.8, p.z, 0.75, 1.4, 0.75, 0.3, 0.68, 0.95, { emissive = 0.45, roughness = 0.4 })
    p.head = gfx.box(p.x, 1.42, p.z, 0.42, 0.36, 0.42, 0.85, 0.93, 1.0, { emissive = 0.8 })
    p.blade = gfx.box(p.x, 1.0, p.z, 0.14, 0.14, 1.9, 0.92, 0.97, 1.0, { emissive = 1.0, roughness = 0.2 })
    reset_boss()
    local b = state.boss
    b.box = gfx.box(b.x, 1.05, b.z, 1.8, 2.1, 1.8, 0.55, 0.32, 0.72, { emissive = 0.45, roughness = 0.45 })
    b.head = gfx.box(b.x, 2.25, b.z, 0.9, 0.8, 0.9, 0.95, 0.85, 0.78, { emissive = 0.7 })
    -- Telegraph disc (flat plane scaled large; alpha animates).
    state.telegraph = gfx.box(0.0, -50.0, 0.0, 7.0, 0.04, 7.0, 0.9, 0.3, 0.8, { emissive = 0.8, alpha = 0.3, roughness = 0.3 })
    reset_player(false)
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    if not state.victory then
        if state.phase == "fight" then
            update_player(inp, dt)
            update_boss(dt)
        end
        update_flow(dt)
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(60.0) end
end

return M
