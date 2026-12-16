-- FIRST-PERSON SHOOTER (FPS) starter-kit: "Range Protocol"
--
-- Core loop: first-person mouse-look (relative mouse via moonlite.set_mouse_capture), WASD
-- strafing, hitscan rifle with ammo/reload, and three waves of moving drones inside a
-- 3D blockout arena. Demonstrates camera-forward rays, view-model placement and hit feedback.
--
-- Controls: WASD move, Mouse look, Left click / hold fire, E reload, Tab toggle mouse capture.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local ROOM_HALF = 11.0
local EYE_HEIGHT = 1.7
local MOVE_SPEED = 6.0
local FIRE_INTERVAL = 0.15
local MAG_SIZE = 24
local RELOAD_TIME = 1.1
local DAMAGE = 34.0
local MAX_ENEMIES = 8

local WAVES = {
    { count = 4, hp = 60.0, speed = 1.6, color = { 1.0, 0.38, 0.30 } },
    { count = 5, hp = 75.0, speed = 2.0, color = { 1.0, 0.60, 0.22 } },
    { count = 6, hp = 90.0, speed = 2.3, color = { 0.95, 0.32, 0.68 } },
}

local state = {}

local function forward_vec(yaw, pitch)
    local cp = math.cos(pitch)
    return math.sin(yaw) * cp, math.sin(pitch), -math.cos(yaw) * cp
end

local function spawn_wave(index)
    local wave = WAVES[index]
    state.wave = index
    state.enemies_alive = wave.count
    state.wave_delay = 0.0
    for i = 1, wave.count do
        local e = state.enemies[i]
        local angle = (i / wave.count) * math.pi * 2.0 + index * 0.45
        local radius = 4.5 + (i % 3) * 1.8
        e.x = math.cos(angle) * radius
        e.y = 1.1 + (i % 2) * 0.9
        e.z = math.sin(angle) * radius
        e.orbit = angle
        e.orbit_r = radius
        e.orbit_speed = (i % 2 == 0 and 1.0 or -1.0) * (0.45 + index * 0.08)
        e.bob = i * 1.3
        e.hp = wave.hp + (index - 1) * 12.0
        e.max_hp = e.hp
        e.speed = wave.speed
        e.alive = true
        e.flash = 0.0
        gfx.set_color(e.box, wave.color[1], wave.color[2], wave.color[3])
        gfx.set_emissive(e.box, 0.55)
        gfx.emit(e.x, e.y, e.z, 12, wave.color[1], wave.color[2], wave.color[3], 0.5, 2.5, 0.14, 0.4)
    end
    gfx.tone(0.0, EYE_HEIGHT, 0.0, 260.0 + index * 40.0, 0.3, 0.4)
end

local function ray_hit_enemy(ox, oy, oz, fx, fy, fz, e)
    local dx, dy, dz = e.x - ox, e.y - oy, e.z - oz
    local t = dx * fx + dy * fy + dz * fz
    if t <= 0.0 or t > 60.0 then
        return nil
    end
    local px, py, pz = ox + fx * t, oy + fy * t, oz + fz * t
    local d2 = (e.x - px) ^ 2 + (e.y - py) ^ 2 + (e.z - pz) ^ 2
    if d2 <= e.radius * e.radius then
        return t
    end
    return nil
end

local function fire_weapon()
    local p = state.player
    if p.reloading > 0.0 then
        return
    end
    if p.ammo <= 0 then
        p.reloading = RELOAD_TIME
        gfx.tone(p.x, EYE_HEIGHT, p.z, 180.0, 0.25, 0.35)
        return
    end
    if p.fire_cd > 0.0 then
        return
    end
    p.fire_cd = FIRE_INTERVAL
    p.ammo -= 1
    p.recoil = 0.08
    p.shots += 1

    local ox, oy, oz = p.x, EYE_HEIGHT, p.z
    local fx, fy, fz = forward_vec(p.yaw, p.pitch)
    local best_t, best_e = nil, nil
    for i = 1, MAX_ENEMIES do
        local e = state.enemies[i]
        if e.alive then
            local t = ray_hit_enemy(ox, oy, oz, fx, fy, fz, e)
            if t and (best_t == nil or t < best_t) then
                best_t, best_e = t, e
            end
        end
    end

    local hx, hy, hz = ox + fx * 20.0, oy + fy * 20.0, oz + fz * 20.0
    if best_e then
        hx, hy, hz = ox + fx * best_t, oy + fy * best_t, oz + fz * best_t
        p.hits += 1
        p.hitmarker = 0.12
        best_e.hp -= DAMAGE
        best_e.flash = 0.10
        gfx.emit(hx, hy, hz, 12, 1.0, 0.85, 0.5, 1.0, 4.0, 0.12, 0.3)
        gfx.set_emissive(best_e.box, 1.0)
        gfx.tone(hx, hy, hz, 620.0, 0.07, 0.35)
        gfx.light(hx, hy, hz, 5.0, 1.0, 0.75, 0.4, 3.0)
        if best_e.hp <= 0.0 then
            best_e.alive = false
            state.enemies_alive = math.max(0, state.enemies_alive - 1)
            state.kills += 1
            state.score += 100
            gfx.emit(hx, hy, hz, 42, 1.0, 0.55, 0.25, 2.0, 8.0, 0.22, 0.8)
            gfx.shock(hx, hy, hz, 4.0, 0.35)
            gfx.tone(hx, hy, hz, 150.0, 0.3, 0.55)
        end
    else
        -- Tracer endpoint when nothing is hit.
        gfx.emit(hx, hy, hz, 4, 0.5, 0.7, 1.0, 0.2, 1.0, 0.08, 0.2)
    end

    -- Muzzle flash (the view-model box jumps back briefly).
    local mx = ox + fx * 1.0 + math.cos(p.yaw) * 0.28
    local mz = oz + fz * 1.0 + math.sin(p.yaw) * 0.28
    gfx.emit(mx, EYE_HEIGHT - 0.18, mz, 4, 1.0, 0.85, 0.45, 0.5, 2.0, 0.08, 0.12)
    gfx.tone(ox, EYE_HEIGHT, oz, 190.0, 0.08, 0.42)
    if p.ammo <= 0 then
        p.reloading = RELOAD_TIME
    end
end

local function autopilot(inp, dt)
    local p = state.player
    -- Aim at the nearest alive drone and hold the trigger.
    local best, best_d = nil, 1e9
    for i = 1, MAX_ENEMIES do
        local e = state.enemies[i]
        if e.alive then
            local d = mathx.dist3(p.x, EYE_HEIGHT, p.z, e.x, e.y, e.z)
            if d < best_d then
                best_d = d
                best = e
            end
        end
    end
    local move_x, move_y = 0.0, 0.0
    if best then
        local dx, dy, dz = best.x - p.x, best.y - EYE_HEIGHT, best.z - p.z
        local flat = math.sqrt(dx * dx + dz * dz)
        p.yaw = math.atan2(dx, -dz)
        p.pitch = math.atan2(dy, math.max(0.01, flat))
        -- Subtle strafing so the camera feels alive while tracking.
        move_x = math.sin(state.time * 1.7) * 0.35
    else
        p.yaw = p.yaw + dt * 0.6
        p.pitch = mathx.damp(p.pitch, 0.0, 4.0, dt)
    end
    local fire = best ~= nil and p.reloading <= 0.0 and p.ammo > 0
    return move_x, move_y, fire
end

local function update_player(inp, dt)
    local p = state.player
    p.fire_cd = math.max(0.0, p.fire_cd - dt)
    p.reload_timer = p.reload_timer or 0.0
    p.recoil = math.max(0.0, p.recoil - dt)
    p.hitmarker = math.max(0.0, p.hitmarker - dt)

    if input.pressed(inp, input.UI) then
        p.mouse_capture = not p.mouse_capture
        moonlite.set_mouse_capture(p.mouse_capture)
    end

    if p.reloading > 0.0 then
        p.reloading -= dt
        if p.reloading <= 0.0 then
            p.ammo = MAG_SIZE
            gfx.tone(p.x, EYE_HEIGHT, p.z, 420.0, 0.12, 0.35)
        end
    end

    local move_x, move_y, fire
    if state.autoplay then
        move_x, move_y, fire = autopilot(inp, dt)
    else
        move_x = input.axis_x(inp)
        move_y = input.axis_y(inp)
        p.yaw += mathx.clamp(inp.look_dx or 0.0, -0.35, 0.35)
        p.pitch = mathx.clamp(p.pitch - mathx.clamp(inp.look_dy or 0.0, -0.35, 0.35), -1.15, 1.15)
        fire = input.down(inp, input.PRIMARY)
        if input.pressed(inp, input.INTERACT) and p.reloading <= 0.0 and p.ammo < MAG_SIZE then
            p.reloading = RELOAD_TIME
            gfx.tone(p.x, EYE_HEIGHT, p.z, 300.0, 0.16, 0.3)
        end
    end

    -- Relative WASD movement along the yaw basis.
    local fx, fz = math.sin(p.yaw), -math.cos(p.yaw)
    local rx, rz = math.cos(p.yaw), math.sin(p.yaw)
    local vx = (fx * move_y + rx * move_x)
    local vz = (fz * move_y + rz * move_x)
    local lx, lz, l = mathx.norm2(vx, vz)
    if l > 0.05 then
        p.x += lx * MOVE_SPEED * dt
        p.z += lz * MOVE_SPEED * dt
    end
    local lim = ROOM_HALF - 1.1
    p.x = mathx.clamp(p.x, -lim, lim)
    p.z = mathx.clamp(p.z, -lim, lim)

    if fire then
        fire_weapon()
    end
end

local function update_enemies(dt)
    local wave = WAVES[state.wave]
    for i = 1, MAX_ENEMIES do
        local e = state.enemies[i]
        if e.alive then
            e.orbit += e.orbit_speed * dt
            local r = e.orbit_r + math.sin(state.time * 1.3 + e.bob) * 0.8
            e.x = math.cos(e.orbit) * r
            e.z = math.sin(e.orbit) * r
            e.y = (1.0 + (i % 2) * 0.9) + math.sin(state.time * 2.2 + e.bob) * 0.28
            e.flash = math.max(0.0, e.flash - dt)
            if e.flash <= 0.0 then
                gfx.set_emissive(e.box, 0.55)
            end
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
            gfx.tone(0.0, EYE_HEIGHT, 0.0, 660.0, 0.7, 0.6)
            if state.autoplay then
                local acc = state.player.shots > 0 and (state.player.hits / state.player.shots * 100.0) or 0.0
                test.pass(string.format("waves=%d kills=%d shots=%d acc=%.0f%% time=%.1fs",
                    #WAVES, state.kills, state.player.shots, acc, state.time))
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
    local fx, fy, fz = forward_vec(p.yaw, p.pitch)
    -- Camera: slight downward kick during recoil.
    local cam_y = EYE_HEIGHT - p.recoil * 0.6
    moonlite.set_camera(p.x, cam_y, p.z,
                        p.x + fx * 10.0, cam_y + fy * 10.0, p.z + fz * 10.0)
    moonlite.set_listener(p.x, cam_y, p.z, fx, 0.0, fz)

    -- View-model rifle: right/down/forward of the camera, with a kick.
    local rx, rz = math.cos(p.yaw), math.sin(p.yaw)
    local kick = p.recoil * 3.5
    local gx = p.x + rx * 0.34 + fx * (0.72 - kick)
    local gz = p.z + rz * 0.34 + fz * (0.72 - kick)
    local gy = cam_y - 0.30 - p.recoil * 0.25
    gfx.move(state.gun, gx, gy, gz, p.yaw)
    gfx.move(state.muzzle, gx + fx * 0.35, gy + 0.02, gz + fz * 0.35, p.yaw)

    for i = 1, MAX_ENEMIES do
        local e = state.enemies[i]
        if e.alive then
            gfx.move(e.box, e.x, e.y, e.z, state.time * 0.9 + i)
            gfx.move(e.core, e.x, e.y, e.z, -state.time * 1.7 + i)
        else
            gfx.park(e.box)
            gfx.park(e.core)
        end
    end

    -- Head lamp + ambient accent lights.
    gfx.light(p.x, cam_y, p.z, 10.0, 0.75, 0.85, 1.0, 3.0)
    gfx.light(0.0, 4.0, 0.0, 16.0, 0.35, 0.5, 0.85, 2.2)
end

local function draw_ui(inp)
    local p = state.player
    ui.header("FPS - RANGE PROTOCOL",
              string.format("WAVE %d/%d   DRONES %d   SCORE %d", state.wave, #WAVES, state.enemies_alive, state.score))

    -- Crosshair.
    local cx, cy = ui.W * 0.5, ui.H * 0.5
    local col = p.hitmarker > 0.0 and { 1.0, 0.45, 0.35 } or { 0.75, 0.95, 1.0 }
    ui.rect(cx - 12, cy - 1, 8, 2, col[1], col[2], col[3], 0.95)
    ui.rect(cx + 4, cy - 1, 8, 2, col[1], col[2], col[3], 0.95)
    ui.rect(cx - 1, cy - 12, 2, 8, col[1], col[2], col[3], 0.95)
    ui.rect(cx - 1, cy + 4, 2, 8, col[1], col[2], col[3], 0.95)
    ui.rect(cx - 1, cy - 1, 2, 2, 1.0, 0.9, 0.6, 1.0)

    -- Ammo / reload / capture status.
    ui.panel(24, ui.H - 108, 240, 66, 0.72)
    if p.reloading > 0.0 then
        ui.text(38, ui.H - 96, 1.35, "RELOADING", 1.0, 0.72, 0.32, 1.0)
        ui.bar(38, ui.H - 66, 212, 10, 1.0 - p.reloading / RELOAD_TIME, 1.0, 0.72, 0.32)
    else
        ui.text(38, ui.H - 96, 1.8, string.format("AMMO %d/%d", p.ammo, MAG_SIZE), 0.85, 0.96, 1.0, 1.0)
    end
    ui.text(38, ui.H - 56, 0.8, p.mouse_capture and "MOUSE CAPTURED - TAB releases" or "TAB captures mouse",
            0.65, 0.8, 0.9, 1.0)

    if state.victory then
        local acc = p.shots > 0 and (p.hits / p.shots * 100.0) or 0.0
        ui.center_panel("RANGE CLEARED", {
            string.format("Time %.2fs   Kills %d   Score %d", state.win_time, state.kills, state.score),
            string.format("Accuracy %.0f%%   Shots %d   Hits %d", acc, p.shots, p.hits),
            "Try replacing drones with your own target logic in spawn_wave()",
        })
    else
        ui.hint("WASD move   MOUSE look   LMB fire   E reload   TAB toggle mouse capture")
    end
end

function M.on_init()
    test.init("fps")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        wave = 0,
        wave_delay = 0.0,
        enemies_alive = 0,
        kills = 0,
        score = 0,
        victory = false,
        enemies = {},
        player = {
            x = 0.0, z = 5.5, yaw = 0.0, pitch = 0.0,
            ammo = MAG_SIZE, reloading = 0.0, fire_cd = 0.0,
            recoil = 0.0, hitmarker = 0.0, shots = 0, hits = 0,
            mouse_capture = true,
        },
    }
    test.started = true

    gfx.setup({
        clear = { 0.012, 0.016, 0.03 },
        dir = { 0.2, -1.0, 0.15 },
        dir_color = { 0.82, 0.9, 1.0 },
        dir_intensity = 1.25,
        exposure = 1.18,
        bloom = 0.6,
        ibl = 0.75,
    })

    -- Room blockout.
    gfx.box(0.0, -0.25, 0.0, 24.0, 0.5, 24.0, 0.045, 0.055, 0.085, { roughness = 0.7, emissive = 0.18 })
    gfx.box(0.0, 5.4, 0.0, 24.0, 0.3, 24.0, 0.04, 0.05, 0.08, { roughness = 0.8, emissive = 0.12 })
    local walls = {
        { 0.0, 12.0, 24.0, 6.0, 0.6 }, { 0.0, -12.0, 24.0, 6.0, 0.6 },
        { 12.0, 0.0, 0.6, 6.0, 24.0 }, { -12.0, 0.0, 0.6, 6.0, 24.0 },
    }
    for _, w in ipairs(walls) do
        gfx.box(w[1], 2.7, w[2], w[3], w[4], w[5], 0.075, 0.09, 0.14, { roughness = 0.65, emissive = 0.2 })
    end
    -- Cover crates and glowing lane strips.
    local crates = { { -5, 3 }, { 5, 3 }, { -3, -4 }, { 3, -4 }, { -8, -8 }, { 8, -8 } }
    for i, c in ipairs(crates) do
        local h = 1.1 + (i % 2) * 0.6
        gfx.box(c[1], h * 0.5, c[2], 1.6, h, 1.6, 0.11, 0.14, 0.2, { emissive = 0.24, roughness = 0.55 })
        if i % 2 == 0 then
            gfx.box(c[1], h + 0.06, c[2], 1.5, 0.08, 0.12, 0.3, 0.75, 1.0, { emissive = 0.9 })
        end
    end
    gfx.box(0.0, 0.03, 0.0, 0.22, 0.06, 20.0, 0.2, 0.65, 0.9, { emissive = 0.8 })
    gfx.box(-9.0, 0.03, 0.0, 0.22, 0.06, 20.0, 0.9, 0.45, 0.25, { emissive = 0.7 })
    gfx.box(9.0, 0.03, 0.0, 0.22, 0.06, 20.0, 0.9, 0.45, 0.25, { emissive = 0.7 })
    -- Wall accent lights.
    gfx.box(0.0, 4.2, -11.6, 10.0, 0.18, 0.12, 0.35, 0.75, 1.0, { emissive = 1.0 })
    gfx.box(0.0, 4.2, 11.6, 10.0, 0.18, 0.12, 1.0, 0.55, 0.35, { emissive = 1.0 })

    -- Player view model.
    local p = state.player
    state.gun = gfx.box(p.x + 0.34, EYE_HEIGHT - 0.30, p.z - 0.72, 0.16, 0.18, 0.72, 0.22, 0.26, 0.34,
                        { emissive = 0.3, roughness = 0.4 })
    state.muzzle = gfx.box(p.x + 0.34, EYE_HEIGHT - 0.28, p.z - 1.05, 0.1, 0.1, 0.1, 0.95, 0.8, 0.45,
                           { emissive = 1.0 })

    -- Drone pool.
    for i = 1, MAX_ENEMIES do
        local box = gfx.box(0.0, -50.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.4, 0.3, { emissive = 0.55 })
        local core = gfx.box(0.0, -50.0, 0.0, 0.56, 0.56, 0.56, 0.95, 0.95, 1.0, { emissive = 1.0 })
        state.enemies[i] = {
            box = box, core = core, alive = false,
            x = 0.0, y = 1.5, z = 0.0, orbit = 0.0, orbit_r = 6.0, orbit_speed = 1.0, bob = 0.0,
            hp = 60.0, max_hp = 60.0, speed = 1.5, radius = 0.86, flash = 0.0,
        }
    end

    moonlite.set_mouse_capture(true)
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
