-- ACTION (ACT) starter-kit: "Blade Echo"
--
-- Core loop: read enemy windups, weave in with a 3-hit light combo, spend a heavy launcher
-- to break crowds, dodge through attacks with a dash (i-frames), and clear three arena waves.
-- Shows immediate combat feedback: hit flashes, knockback, particles, combat lights and tones.
--
-- Controls: WASD move, Left click / face cursor = light combo, Right click = heavy spin,
-- Space = dash (i-frames), Tab = show/hide help.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local ARENA_HALF = 10.0
local PLAYER_SPEED = 7.4
local DASH_SPEED = 24.0
local DASH_TIME = 0.16
local DASH_CD = 0.75
local LIGHT_CD = 0.24
local HEAVY_CD = 1.15
local HEAVY_RADIUS = 3.4

local WAVES = {
    { count = 4, hp = 34, speed = 3.4, damage = 8, color = { 0.95, 0.35, 0.32 }, size = 0.9 },
    { count = 5, hp = 42, speed = 3.9, damage = 9, color = { 0.95, 0.55, 0.25 }, size = 1.0 },
    { count = 6, hp = 52, speed = 4.2, damage = 10, color = { 0.85, 0.30, 0.62 }, size = 1.05 },
}

local state = {}

local function reset_player()
    state.player = {
        x = 0.0, z = 3.0, yaw = 0.0,
        hp = 120.0, max_hp = 120.0,
        attack_cd = 0.0, heavy_cd = 0.0, dash_cd = 0.0,
        dash_time = 0.0, dash_dx = 0.0, dash_dz = 0.0,
        invuln = 0.0, combo = 0, combo_timer = 0.0,
        swing = 0.0, swing_id = 0,
    }
end

local function set_enemy_alive(e, alive)
    e.alive = alive
end

local function spawn_wave(index)
    local wave = WAVES[index]
    state.wave = index
    state.enemies_alive = wave.count
    state.wave_delay = 0.0
    local start_angle = state.rng_time or 0.0
    for i = 1, wave.count do
        local e = state.enemies[i]
        -- Spawn around the arena rim with a deterministic angular offset per wave.
        local angle = (i / wave.count) * math.pi * 2.0 + index * 0.7
        local radius = 7.2 + (i % 3) * 0.7
        e.x = math.cos(angle) * radius
        e.z = math.sin(angle) * radius
        e.hp = wave.hp + (index - 1) * 6
        e.max_hp = e.hp
        e.speed = wave.speed + (i % 2) * 0.35
        e.damage = wave.damage
        e.radius = wave.size * 0.5
        e.size = wave.size
        e.windup = 0.0
        e.attack_cd = 0.4 + (i % 3) * 0.25
        e.flash = 0.0
        e.kx, e.kz = 0.0, 0.0
        set_enemy_alive(e, true)
        gfx.set_color(e.box, wave.color[1], wave.color[2], wave.color[3])
        gfx.set_emissive(e.box, 0.4)
        gfx.emit(e.x, 0.9, e.z, 16, wave.color[1], wave.color[2], wave.color[3], 1.0, 4.0, 0.18, 0.5)
    end
    gfx.tone(0.0, 1.5, 0.0, 240.0 + index * 60.0, 0.35, 0.45)
end

local function damage_enemy(e, amount, dx, dz, knockback, combo_step)
    if not e.alive then
        return
    end
    e.hp -= amount
    e.flash = 0.12
    local l = math.max(0.01, mathx.len2(dx, dz))
    e.kx += (dx / l) * knockback
    e.kz += (dz / l) * knockback
    gfx.emit(e.x, 0.9, e.z, 10 + combo_step * 4, 1.0, 0.75, 0.4, 1.5, 5.0, 0.14, 0.35)
    gfx.set_emissive(e.box, 0.9)
    if e.hp <= 0.0 then
        set_enemy_alive(e, false)
        state.enemies_alive = math.max(0, state.enemies_alive - 1)
        state.score += 100 + combo_step * 25
        state.kills += 1
        gfx.emit(e.x, 0.9, e.z, 36, 1.0, 0.55, 0.25, 2.0, 8.0, 0.22, 0.8)
        gfx.shock(e.x, 0.9, e.z, 3.5, 0.25)
        gfx.tone(e.x, 0.9, e.z, 180.0 + combo_step * 40.0, 0.22, 0.55)
        gfx.light(e.x, 1.5, e.z, 8.0, 1.0, 0.65, 0.3, 4.0)
    end
end

local function apply_light_attack()
    local p = state.player
    p.combo = (p.combo % 3) + 1
    p.combo_timer = 1.2
    p.swing = 0.18
    p.swing_id += 1
    p.attack_cd = LIGHT_CD
    local damage = p.combo == 3 and 22.0 or 13.0
    local reach = p.combo == 3 and 3.3 or 2.7
    local knockback = p.combo == 3 and 5.0 or 2.0

    local fx, fz = math.sin(p.yaw), math.cos(p.yaw)
    local any_hit = false
    for i = 1, 8 do
        local e = state.enemies[i]
        if e.alive then
            local dx, dz = e.x - p.x, e.z - p.z
            local dist = mathx.len2(dx, dz)
            if dist <= reach + e.radius then
                -- Cone check: enemies in the facing hemisphere take the slash.
                local dot = (dx * fx + dz * fz) / math.max(0.01, dist)
                if dot > -0.15 then
                    damage_enemy(e, damage, dx, dz, knockback, p.combo)
                    any_hit = true
                end
            end
        end
    end

    local sx = p.x + fx * 1.6
    local sz = p.z + fz * 1.6
    gfx.emit(sx, 1.1, sz, any_hit and 22 or 8, 0.55, 0.9, 1.0, 2.0, 6.0, 0.14, 0.28)
    gfx.tone(sx, 1.1, sz, (any_hit and 520.0 or 320.0) + p.combo * 50.0, 0.11, any_hit and 0.5 or 0.28)
    if any_hit then
        gfx.light(sx, 1.4, sz, 7.0, 0.5, 0.85, 1.0, 3.5)
    end
end

local function apply_heavy_attack()
    local p = state.player
    p.heavy_cd = HEAVY_CD
    p.combo = 0
    p.combo_timer = 0.0
    p.swing = 0.28
    p.swing_id += 1
    local hit_any = false
    for i = 1, 8 do
        local e = state.enemies[i]
        if e.alive then
            local dx, dz = e.x - p.x, e.z - p.z
            if mathx.len2(dx, dz) <= HEAVY_RADIUS + e.radius then
                damage_enemy(e, 26.0, dx, dz, 7.0, 3)
                hit_any = true
            end
        end
    end
    gfx.shock(p.x, 0.6, p.z, HEAVY_RADIUS, 0.55)
    gfx.emit(p.x, 1.0, p.z, 40, 1.0, 0.65, 0.28, 2.5, 9.0, 0.16, 0.6)
    gfx.tone(p.x, 1.0, p.z, hit_any and 140.0 or 200.0, 0.32, 0.6)
    gfx.light(p.x, 1.6, p.z, 11.0, 1.0, 0.6, 0.3, 5.0)
    if hit_any then
        state.score += 30
    end
end

local function start_dash(dx, dz)
    local p = state.player
    if p.dash_cd > 0.0 then
        return
    end
    local lx, lz, len = mathx.norm2(dx, dz)
    if len < 0.01 then
        lx, lz = math.sin(p.yaw), math.cos(p.yaw)
    end
    p.dash_dx, p.dash_dz = lx, lz
    p.dash_time = DASH_TIME
    p.dash_cd = DASH_CD
    p.invuln = math.max(p.invuln, DASH_TIME + 0.12)
    gfx.emit(p.x, 0.8, p.z, 18, 0.35, 0.85, 1.0, 1.0, 4.0, 0.14, 0.4)
    gfx.tone(p.x, 0.8, p.z, 740.0, 0.09, 0.3)
end

local function clamp_arena(o, r)
    local lim = ARENA_HALF - r
    o.x = mathx.clamp(o.x, -lim, lim)
    o.z = mathx.clamp(o.z, -lim, lim)
end

local function autopilot_inputs(inp, dt)
    local p = state.player
    local move_x, move_z = 0.0, 0.0
    local light, heavy, dash = false, false, false

    -- Pick the nearest living enemy.
    local target, best = nil, 1e9
    for i = 1, 8 do
        local e = state.enemies[i]
        if e.alive then
            local d = mathx.dist2(p.x, p.z, e.x, e.z)
            if d < best then
                best = d
                target = e
            end
        end
    end

    if target then
        -- Face the target (desired yaw), close to just inside light range.
        p.auto_yaw = mathx.yaw_to(p.x, p.z, target.x, target.z)
        local dx, dz = target.x - p.x, target.z - p.z
        local lx, lz = mathx.norm2(dx, dz)
        if best > 2.1 then
            move_x, move_z = lx, lz
        elseif best < 1.35 then
            move_x, move_z = -lx * 0.4, -lz * 0.4
        else
            -- Orbit while swinging so the crowd stays in the slash arc.
            move_x, move_z = -lz * 0.5, lx * 0.5
        end

        if best <= 2.9 then
            light = p.attack_cd <= 0.0
            if p.attack_cd <= 0.0 then p.auto_face = true end
        end
        -- Heavy when surrounded or after a 3-hit combo string.
        local near_count = 0
        for i = 1, 8 do
            local e = state.enemies[i]
            if e.alive and e.windup > 0.0 and mathx.dist2(p.x, p.z, e.x, e.z) < 3.2 then
                near_count += 1
            end
        end
        if p.heavy_cd <= 0.0 and (near_count >= 2 or p.combo == 3) then
            heavy = true
            p.auto_face = true
        end
        -- Dodge through a windup when standing in its telegraphed radius.
        if p.dash_cd <= 0.0 and (near_count > 0 or p.hp < 45.0) then
            dash = true
            if p.hp < 45.0 then
                p.dash_away = true
            end
        end
    end

    if p.dash_away then
        -- Low-health escape: dash toward the center of the arena.
        local lx, lz = mathx.norm2(-p.x, -p.z)
        move_x, move_z = lx, lz
        p.dash_away = false
    end
    return move_x, move_z, light, heavy, dash
end

local function update_player(inp, dt)
    local p = state.player
    local move_x, move_z = 0.0, 0.0
    local light, heavy, dash = false, false, false

    if state.autoplay then
        move_x, move_z, light, heavy, dash = autopilot_inputs(inp, dt)
        p.yaw = p.auto_yaw or p.yaw
    else
        move_x = input.axis_x(inp)
        move_z = -input.axis_y(inp)
        light = input.pressed(inp, input.PRIMARY) or input.down(inp, input.PRIMARY)
        heavy = input.pressed(inp, input.SECONDARY)
        dash = input.pressed(inp, input.JUMP)
        -- Face the cursor projected onto the arena plane.
        local wx, wz = input.pointer(inp, 26.0, 18.0)
        local tx, tz = wx - 13.0, wz - 9.0 + 1.0
        local dx, dz = tx - p.x, tz - p.z
        if mathx.len2(dx, dz) > 0.4 then
            p.yaw = mathx.yaw_to(p.x, p.z, tx, tz)
        elseif mathx.len2(move_x, move_z) > 0.2 then
            p.yaw = mathx.yaw_to(0.0, 0.0, move_x, move_z)
        end
    end

    p.attack_cd = math.max(0.0, p.attack_cd - dt)
    p.heavy_cd = math.max(0.0, p.heavy_cd - dt)
    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.invuln = math.max(0.0, p.invuln - dt)
    p.swing = math.max(0.0, p.swing - dt)
    if p.combo_timer > 0.0 then
        p.combo_timer -= dt
        if p.combo_timer <= 0.0 then
            p.combo = 0
        end
    end

    -- Movement or dash.
    if p.dash_time > 0.0 then
        p.dash_time -= dt
        local step = DASH_SPEED * dt
        p.x += p.dash_dx * step
        p.z += p.dash_dz * step
        gfx.emit(p.x, 0.7, p.z, 3, 0.3, 0.8, 1.0, 0.2, 1.0, 0.1, 0.25)
    else
        local lx, lz, l = mathx.norm2(move_x, move_z)
        if l > 0.05 then
            local sp = PLAYER_SPEED * math.min(1.0, l)
            p.x += lx * sp * dt
            p.z += lz * sp * dt
        end
    end
    clamp_arena(p, 0.55)

    -- Actions.
    if dash then
        start_dash(move_x, move_z)
    end
    if light and p.attack_cd <= 0.0 and p.dash_time <= 0.0 then
        apply_light_attack()
    end
    if heavy and p.heavy_cd <= 0.0 and p.dash_time <= 0.0 then
        apply_heavy_attack()
    end
end

local function update_enemies(dt)
    local p = state.player
    for i = 1, 8 do
        local e = state.enemies[i]
        if e.alive then
            e.flash = math.max(0.0, e.flash - dt)
            if e.flash <= 0.0 then
                gfx.set_emissive(e.box, 0.4)
            end
            -- Knockback decay.
            e.x += e.kx * dt
            e.z += e.kz * dt
            e.kx *= math.max(0.0, 1.0 - dt * 8.0)
            e.kz *= math.max(0.0, 1.0 - dt * 8.0)

            local dx, dz = p.x - e.x, p.z - e.z
            local dist = mathx.len2(dx, dz)
            local lx, lz = mathx.norm2(dx, dz)

            if e.windup > 0.0 then
                -- Telegraphed strike: freeze briefly, then hit if the player is still close.
                e.windup -= dt
                if e.windup <= 0.0 then
                    if dist < 2.35 and p.invuln <= 0.0 then
                        p.hp -= e.damage
                        p.invuln = 0.25
                        p.combo = 0
                        gfx.emit(p.x, 1.0, p.z, 20, 1.0, 0.25, 0.25, 1.5, 5.0, 0.15, 0.5)
                        gfx.tone(p.x, 1.0, p.z, 120.0, 0.2, 0.5)
                    end
                    e.attack_cd = 1.1
                end
            else
                e.attack_cd -= dt
                if e.attack_cd <= 0.0 and dist < 2.0 then
                    e.windup = 0.55
                    gfx.set_emissive(e.box, 1.0)
                elseif dist > 1.5 then
                    e.x += lx * e.speed * dt
                    e.z += lz * e.speed * dt
                end
            end
            clamp_arena(e, e.radius)
        end
    end
end

local function update_waves(dt)
    if state.victory then
        return
    end
    if state.enemies_alive <= 0 then
        if state.wave >= #WAVES then
            state.victory = true
            state.win_time = state.time
            gfx.emit(0.0, 1.0, 0.0, 96, 0.45, 0.9, 1.0, 2.0, 10.0, 0.22, 1.2)
            gfx.shock(0.0, 0.8, 0.0, 9.0, 0.9)
            gfx.tone(0.0, 1.2, 0.0, 660.0, 0.8, 0.6)
            if state.autoplay then
                test.pass(string.format("waves=%d kills=%d score=%d hp=%.0f time=%.1fs",
                    #WAVES, state.kills, state.score, state.player.hp, state.time))
            end
        else
            state.wave_delay += dt
            if state.wave_delay > 0.9 then
                spawn_wave(state.wave + 1)
            end
        end
    end
end

local function update_visuals(dt)
    local p = state.player
    gfx.move(state.player.box, p.x, 0.85, p.z, p.yaw)
    gfx.move(state.player.head, p.x, 1.55, p.z, p.yaw)

    -- Sword swings across the facing arc during the attack window.
    local swing_t = p.swing > 0.0 and (1.0 - p.swing / 0.28) or 0.0
    local swing_angle = p.yaw + (-0.9 + swing_t * 1.8)
    local reach = 1.55 + math.sin(swing_t * math.pi) * 0.55
    gfx.move(state.player.blade, p.x + math.sin(swing_angle) * reach, 1.15,
             p.z + math.cos(swing_angle) * reach, swing_angle)

    for i = 1, 8 do
        local e = state.enemies[i]
        if e.alive then
            local bob = math.sin(state.time * 6.0 + i) * 0.08
            gfx.move(e.box, e.x, e.size * 0.5 + bob, e.z, state.time * 1.2 + i)
        else
            gfx.park(e.box)
        end
    end

    -- Camera stays fixed over the arena; subtle shake on heavy swings.
    local shake = p.swing > 0.0 and math.sin(state.time * 70.0) * 0.06 or 0.0
    gfx.cam_topdown(shake, 9.5 + shake * 0.5, 16.0, 7.5)
    gfx.light(p.x, 2.0, p.z, 8.0, 0.35, 0.75, 1.0, 2.4)
    -- Arena core pillar glow.
    gfx.light(0.0, 2.0, 0.0, 12.0, 0.45, 0.35, 0.85, 2.2)

    -- Decorative rotating arena sigils.
    gfx.move(state.sigil_a, 0.0, 0.08, 0.0, state.time * 0.35)
    gfx.move(state.sigil_b, 0.0, 0.11, 0.0, -state.time * 0.5)
end

local function draw_ui(inp)
    local p = state.player
    ui.header("ACTION - BLADE ECHO",
              string.format("WAVE %d/%d   ENEMIES %d   SCORE %d", state.wave, #WAVES, state.enemies_alive, state.score))
    -- Player and combo bars.
    ui.bar(24, 62, 320, 18, p.hp / p.max_hp, 0.95, 0.32, 0.34)
    ui.text(28, 86, 0.85, string.format("HP %d/%d", math.max(0, math.floor(p.hp)), p.max_hp), 0.95, 0.9, 0.9, 1.0)
    if p.combo > 0 then
        ui.text(360, 62, 1.35, string.format("COMBO x%d", p.combo), 1.0, 0.82, 0.35, 1.0)
    end
    -- Cooldown pips.
    local cd_y = 118
    ui.rect(24, cd_y, 120, 10, 0.15, 0.2, 0.26, 0.9)
    ui.rect(24, cd_y, 120 * (1.0 - p.dash_cd / DASH_CD), 10, 0.35, 0.85, 1.0, 1.0)
    ui.text(152, cd_y - 3, 0.75, "DASH", 0.7, 0.85, 0.95, 1.0)
    ui.rect(220, cd_y, 120, 10, 0.15, 0.2, 0.26, 0.9)
    ui.rect(220, cd_y, 120 * (1.0 - p.heavy_cd / HEAVY_CD), 10, 1.0, 0.6, 0.3, 1.0)
    ui.text(348, cd_y - 3, 0.75, "HEAVY", 0.85, 0.85, 0.95, 1.0)

    if state.victory then
        ui.center_panel("ARENA CLEARED", {
            string.format("Time %.2fs   Kills %d   Score %d", state.win_time, state.kills, state.score),
            string.format("Shield remaining: %d / %d", math.max(0, math.floor(p.hp)), p.max_hp),
            "Layout note: waves live in WAVES, attacks in apply_light_attack()",
        })
    elseif p.hp <= 0.0 then
        -- Out of shield: reset the current wave (starter-kit keeps the loop playable).
        p.hp = p.max_hp
        p.x, p.z = 0.0, 3.0
        p.invuln = 1.0
        ui.center_panel("SHIELD BROKEN", { "Rebooting at the arena center..." })
    else
        ui.hint("WASD move   LMB light combo (3 hits)   RMB heavy spin   SPACE dash through attacks")
    end
end

function M.on_init()
    test.init("action")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        wave = 0,
        wave_delay = 0.0,
        enemies_alive = 0,
        score = 0,
        kills = 0,
        victory = false,
        enemies = {},
    }
    test.started = true
    reset_player()

    gfx.setup({
        clear = { 0.02, 0.018, 0.04 },
        dir = { 0.35, -1.0, 0.3 },
        dir_color = { 0.8, 0.86, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.15,
        bloom = 0.65,
        ibl = 0.8,
    })

    -- Arena floor/walls/pillars.
    gfx.box(0.0, -0.25, 0.0, 22.0, 0.5, 22.0, 0.05, 0.07, 0.11, { roughness = 0.75, emissive = 0.15 })
    gfx.box(0.0, 0.03, 0.0, 12.0, 0.05, 12.0, 0.08, 0.10, 0.16, { roughness = 0.6, emissive = 0.12 })
    local walls = {
        { 0.0, 11.0, 22.0, 2.2, 0.7 }, { 0.0, -11.0, 22.0, 2.2, 0.7 },
        { 11.0, 0.0, 0.7, 2.2, 22.0 }, { -11.0, 0.0, 0.7, 2.2, 22.0 },
    }
    for _, w in ipairs(walls) do
        gfx.box(w[1], 1.1, w[2], w[3], w[4], w[5], 0.09, 0.11, 0.17, { emissive = 0.22, roughness = 0.65 })
    end
    for _, p in ipairs({ { -8.2, -8.2 }, { 8.2, -8.2 }, { -8.2, 8.2 }, { 8.2, 8.2 } }) do
        gfx.box(p[1], 1.8, p[2], 1.0, 3.6, 1.0, 0.12, 0.15, 0.22, { emissive = 0.25, roughness = 0.6 })
    end
    -- Center sigils.
    local sig_r, sig_g, sig_b = 1.0, 0.72, 0.3
    state.sigil_a = gfx.box(0.0, 0.08, 0.0, 3.6, 0.06, 0.32, sig_r, sig_g, sig_b, { emissive = 0.9 })
    state.sigil_b = gfx.box(0.0, 0.11, 0.0, 0.32, 0.06, 3.6, sig_r, sig_g, sig_b, { emissive = 0.9 })

    -- Player visuals.
    local p = state.player
    p.box = gfx.box(0.0, 0.85, 3.0, 0.8, 1.5, 0.8, 0.28, 0.66, 1.0,
                    { emissive = 0.5, roughness = 0.35 })
    p.head = gfx.box(0.0, 1.55, 3.0, 0.42, 0.36, 0.42, 0.75, 0.92, 1.0,
                     { emissive = 0.8, roughness = 0.3 })
    p.blade = gfx.box(1.5, 1.15, 3.0, 0.14, 0.14, 1.9, 0.9, 0.97, 1.0, { emissive = 1.0, roughness = 0.2 })

    -- Enemy pool (8 entities reused across waves).
    for i = 1, 8 do
        local box = gfx.box(0.0, -50.0, 0.0, 0.95, 1.15, 0.95, 0.9, 0.35, 0.32, { emissive = 0.4 })
        state.enemies[i] = {
            box = box, alive = false, x = 0.0, z = 0.0, y = 0.0, hp = 0.0, max_hp = 1.0,
            speed = 3.0, damage = 8.0, radius = 0.5, size = 1.0,
            windup = 0.0, attack_cd = 0.0, flash = 0.0, kx = 0.0, kz = 0.0,
        }
    end

    -- Brief intro delay before spawning wave 1.
    state.wave_delay = -0.8
    spawn_wave(1)
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_player(inp, dt)
    update_enemies(dt)
    update_waves(dt)
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then
        test.watchdog(50.0)
    end
end

return M
