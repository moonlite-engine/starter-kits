-- THIRD-PERSON SHOOTER (TPS) starter-kit: "Cover Shift"
--
-- Core loop: over-the-shoulder camera with mouse look, move between cover blocks, snap into
-- cover with E to cut incoming fire, lean out with hitscan rifle fire, roll with Space for
-- brief invulnerability, clear two waves of turret drones.
--
-- Controls: WASD move, Mouse look, LMB fire, E enter/leave cover, Space dodge roll, Tab toggle capture.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local ARENA_HALF = 11.0
local MOVE_SPEED = 6.2
local FIRE_INTERVAL = 0.2
local DAMAGE = 32.0
local MAX_ENEMIES = 6
local MAX_SHOTS = 14

local COVERS = {
    { x = -3.5, z = 1.5 }, { x = 3.5, z = 1.5 },
    { x = 0.0, z = -4.0 }, { x = -6.5, z = -6.0 }, { x = 6.5, z = -6.0 },
}

local WAVES = {
    { count = 4, hp = 66.0, fire_cd = 1.55, color = { 0.95, 0.42, 0.3 } },
    { count = 5, hp = 84.0, fire_cd = 1.3, color = { 0.85, 0.35, 0.7 } },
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
        local angle = -math.pi * 0.5 + (i - (wave.count + 1) * 0.5) * 0.62 + index * 0.35
        local radius = 7.0 + (i % 2) * 1.8
        e.x = math.cos(angle) * radius
        e.z = math.sin(angle) * radius + 1.2
        e.y = 1.05
        e.hp = wave.hp + (index - 1) * 10.0
        e.max_hp = e.hp
        e.fire_cd = 0.8 + i * 0.35
        e.fire_interval = wave.fire_cd
        e.color = wave.color
        e.alive = true
        e.flash = 0.0
        gfx.set_color(e.box, wave.color[1], wave.color[2], wave.color[3])
        gfx.set_emissive(e.box, 0.45)
        gfx.emit(e.x, e.y + 0.5, e.z, 12, wave.color[1], wave.color[2], wave.color[3], 0.5, 2.5, 0.14, 0.4)
    end
    gfx.tone(0.0, 1.5, 0.0, 220.0 + index * 50.0, 0.3, 0.4)
end

local function spawn_projectile(x, y, z, dx, dz, damage)
    for i = 1, MAX_SHOTS do
        local s = state.shots[i]
        if not s.alive then
            s.x, s.y, s.z = x, y, z
            s.vx, s.vz = dx * 9.0, dz * 9.0
            s.life = 3.0
            s.damage = damage
            s.alive = true
            return
        end
    end
end

local function fire_weapon()
    local p = state.player
    if p.fire_cd > 0.0 then
        return
    end
    p.fire_cd = FIRE_INTERVAL
    p.recoil = 0.09
    local ox, oy, oz = p.x, 1.35, p.z
    local fx, fy, fz = forward_vec(p.yaw, p.pitch)
    local best_t, best_e = nil, nil
    for i = 1, MAX_ENEMIES do
        local e = state.enemies[i]
        if e.alive then
            local dx, dy, dz = e.x - ox, e.y + 0.3 - oy, e.z - oz
            local t = dx * fx + dy * fy + dz * fz
            if t > 0.0 and t < 40.0 and (best_t == nil or t < best_t) then
                local px, py, pz = ox + fx * t, oy + fy * t, oz + fz * t
                local ex, ey, ez = e.x - px, (e.y + 0.3) - py, e.z - pz
                if ex * ex + ey * ey + ez * ez <= 0.95 * 0.95 then
                    best_t, best_e = t, e
                end
            end
        end
    end
    local hx, hy, hz = ox + fx * 14.0, oy + fy * 14.0, oz + fz * 14.0
    if best_e then
        hx, hy, hz = ox + fx * best_t, oy + fy * best_t, oz + fz * best_t
        best_e.hp -= DAMAGE
        best_e.flash = 0.10
        p.hitmarker = 0.12
        p.hits += 1
        gfx.set_emissive(best_e.box, 1.0)
        gfx.emit(hx, hy + 0.3, hz, 12, 1.0, 0.85, 0.5, 1.0, 4.0, 0.12, 0.3)
        gfx.tone(hx, hy, hz, 560.0, 0.07, 0.32)
        if best_e.hp <= 0.0 then
            best_e.alive = false
            state.enemies_alive = math.max(0, state.enemies_alive - 1)
            state.kills += 1
            state.score += 120
            gfx.emit(best_e.x, best_e.y + 0.4, best_e.z, 36, 1.0, 0.55, 0.25, 2.0, 7.0, 0.2, 0.7)
            gfx.tone(best_e.x, best_e.y, best_e.z, 160.0, 0.25, 0.45)
        end
    else
        gfx.emit(hx, hy, hz, 4, 0.6, 0.8, 1.0, 0.2, 1.0, 0.08, 0.2)
    end
    p.shots += 1
    gfx.emit(ox + fx * 1.0, oy + 0.05, oz + fz * 1.0, 3, 1.0, 0.8, 0.45, 0.3, 1.5, 0.08, 0.12)
    gfx.tone(ox, oy, oz, 180.0, 0.08, 0.4)
end

local function nearest_cover(x, z)
    local best, best_d = nil, 1e9
    for i, c in ipairs(COVERS) do
        local d = mathx.dist2(x, z, c.x, c.z)
        if d < best_d then
            best_d, best = d, i
        end
    end
    return best, best_d
end

local function update_player(inp, dt)
    local p = state.player
    p.fire_cd = math.max(0.0, p.fire_cd - dt)
    p.recoil = math.max(0.0, p.recoil - dt)
    p.hitmarker = math.max(0.0, p.hitmarker - dt)
    p.dodge_cd = math.max(0.0, p.dodge_cd - dt)
    p.dodge_time = math.max(0.0, p.dodge_time - dt)

    if input.pressed(inp, input.UI) then
        p.mouse_capture = not p.mouse_capture
        moonlite.set_mouse_capture(p.mouse_capture)
    end

    local wx, wz, fire, interact, dodge = 0.0, 0.0, false, false, false
    if state.autoplay then
        -- Find the nearest living target and aim at its chest.
        local target, td = nil, 1e9
        for i = 1, MAX_ENEMIES do
            local e = state.enemies[i]
            if e.alive then
                local d = mathx.dist2(p.x, p.z, e.x, e.z)
                if d < td then td, target = d, e end
            end
        end
        if target then
            local dx, dy, dz = target.x - p.x, (target.y + 0.3) - 1.35, target.z - p.z
            p.yaw = math.atan2(dx, -dz)
            p.pitch = math.atan2(dy, math.max(0.01, math.sqrt(dx * dx + dz * dz)))
            fire = true
        end
        -- Stay near the closest cover; snap into it when close, pop out only if no target.
        local ci, cd = nearest_cover(p.x, p.z)
        local c = COVERS[ci]
        if not p.in_cover then
            if cd > 1.2 then
                local lx, lz = mathx.norm2(c.x - p.x, c.z - p.z)
                wx, wz = lx, lz
            elseif target then
                interact = true
            end
        end
        -- Dodge roll if a projectile is about to hit while out of cover.
        if not p.in_cover and p.dodge_cd <= 0.0 then
            for i = 1, MAX_SHOTS do
                local s = state.shots[i]
                if s.alive and mathx.dist2(s.x, s.z, p.x, p.z) < 2.1 then
                    dodge = true
                    wx, wz = 1.0, 0.0
                end
            end
        end
    else
        local mx = input.axis_x(inp)
        local my = input.axis_y(inp)
        local fx, fz = math.sin(p.yaw), -math.cos(p.yaw)
        local rx, rz = math.cos(p.yaw), math.sin(p.yaw)
        wx = fx * my + rx * mx
        wz = fz * my + rz * mx
        p.yaw += mathx.clamp(inp.look_dx or 0.0, -0.35, 0.35)
        p.pitch = mathx.clamp(p.pitch - mathx.clamp(inp.look_dy or 0.0, -0.35, 0.35), -0.7, 0.7)
        fire = input.down(inp, input.PRIMARY)
        interact = input.pressed(inp, input.INTERACT)
        dodge = input.pressed(inp, input.JUMP)
    end

    local lx, lz, l = mathx.norm2(wx, wz)
    if l > 0.05 and p.dodge_time <= 0.0 then
        p.x += lx * MOVE_SPEED * dt
        p.z += lz * MOVE_SPEED * dt
        if p.in_cover then
            local _, cd = nearest_cover(p.x, p.z)
            if cd > 1.9 or l > 0.2 then
                p.in_cover = false
            end
        end
    end
    if p.dodge_time > 0.0 then
        p.x += p.dodge_dx * 13.0 * dt
        p.z += p.dodge_dz * 13.0 * dt
        gfx.emit(p.x, 0.4, p.z, 3, 0.4, 0.8, 1.0, 0.2, 1.0, 0.1, 0.25)
    end
    local lim = ARENA_HALF - 0.8
    p.x = mathx.clamp(p.x, -lim, lim)
    p.z = mathx.clamp(p.z, -lim, lim)

    if dodge and p.dodge_cd <= 0.0 and p.dodge_time <= 0.0 then
        if l < 0.05 then
            lx, lz = math.sin(p.yaw), -math.cos(p.yaw)
        end
        p.dodge_dx, p.dodge_dz = lx, lz
        p.dodge_time = 0.22
        p.dodge_cd = 1.1
        p.in_cover = false
        gfx.tone(p.x, 1.0, p.z, 700.0, 0.1, 0.3)
    end

    if interact then
        if p.in_cover then
            p.in_cover = false
        else
            local ci, cd = nearest_cover(p.x, p.z)
            if cd < 1.8 then
                p.in_cover = true
                p.cover_index = ci
                p.x = COVERS[ci].x
                p.z = COVERS[ci].z
                gfx.set_color(state.player.cover_badge, 0.35, 1.0, 0.65)
                gfx.tone(p.x, 1.0, p.z, 480.0, 0.12, 0.35)
            end
        end
    end
    if p.in_cover then
        -- Stay glued to the cover while in cover stance.
        local c = COVERS[p.cover_index or 1]
        p.x = c.x
        p.z = c.z
        gfx.set_color(state.player.cover_badge, 0.35, 1.0, 0.65)
    else
        gfx.set_color(state.player.cover_badge, 0.3, 0.35, 0.45)
    end

    if fire then
        fire_weapon()
    end
    p.invuln = math.max(0.0, (p.invuln or 0.0) - dt)
end

local function update_enemies(dt)
    local p = state.player
    for i = 1, MAX_ENEMIES do
        local e = state.enemies[i]
        if e.alive then
            e.flash = math.max(0.0, e.flash - dt)
            if e.flash <= 0.0 then
                gfx.set_emissive(e.box, 0.45)
            end
            -- Drift left/right facing the player.
            local dx, dz = p.x - e.x, p.z - e.z
            local dist = mathx.len2(dx, dz)
            local lx, lz = mathx.norm2(dx, dz)
            if dist > 6.5 then
                e.x += lx * 0.9 * dt
                e.z += lz * 0.9 * dt
            elseif dist < 4.0 then
                e.x -= lx * 0.8 * dt
                e.z -= lz * 0.8 * dt
            end
            e.x += -lz * math.sin(state.time * 0.6 + i) * 0.7 * dt
            e.z += lx * math.sin(state.time * 0.6 + i) * 0.7 * dt
            e.fire_cd -= dt
            if e.fire_cd <= 0.0 then
                e.fire_cd = e.fire_interval
                -- Telegraph with a bright flash, then launch a visible projectile.
                gfx.set_emissive(e.box, 1.0)
                spawn_projectile(e.x, 1.05, e.z, lx, lz, 9.0)
                gfx.tone(e.x, 1.0, e.z, 260.0, 0.12, 0.3)
            end
        end
    end
end

local function update_shots(dt)
    local p = state.player
    for i = 1, MAX_SHOTS do
        local s = state.shots[i]
        if s.alive then
            s.life -= dt
            s.x += s.vx * dt
            s.z += s.vz * dt
            if s.life <= 0.0 or math.abs(s.x) > ARENA_HALF or math.abs(s.z) > ARENA_HALF then
                s.alive = false
            elseif mathx.dist2(s.x, s.z, p.x, p.z) < 0.62 and p.dodge_time <= 0.0 then
                s.alive = false
                local dmg = s.damage
                if p.in_cover then dmg = 1.5 end
                if p.invuln > 0.0 then dmg = 0.0 end
                if dmg > 0.0 then
                    p.hp -= dmg
                    p.invuln = 0.15
                    gfx.emit(p.x, 1.1, p.z, p.in_cover and 6 or 18, 1.0, 0.3, 0.28, 1.0, 4.0, 0.14, 0.4)
                    gfx.tone(p.x, 1.1, p.z, 120.0, 0.14, 0.4)
                end
            end
        end
    end
end

local function update_waves(dt)
    if state.victory then
        return
    end
    if state.player.hp <= 0.0 then
        state.player.hp = 100.0
        state.player.x, state.player.z = 0.0, 3.5
        state.player.in_cover = false
        state.deaths += 1
        gfx.tone(0.0, 1.5, 1.0, 110.0, 0.3, 0.5)
    end
    if state.enemies_alive <= 0 then
        if state.wave >= #WAVES then
            state.victory = true
            state.win_time = state.time
            gfx.tone(0.0, 1.5, 0.0, 660.0, 0.7, 0.6)
            if state.autoplay then
                test.pass(string.format("waves=%d kills=%d hp=%.0f deaths=%d time=%.1fs",
                    #WAVES, state.kills, state.player.hp, state.deaths, state.time))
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
    -- Camera: over-the-right-shoulder rig looking along yaw/pitch.
    local fx, fy, fz = forward_vec(p.yaw, p.pitch)
    local flat_x, flat_z = math.sin(p.yaw), -math.cos(p.yaw)
    local rx, rz = math.cos(p.yaw), math.sin(p.yaw)
    local cam_dim = p.in_cover and 3.4 or 4.6
    local cam_x = p.x - flat_x * cam_dim + rx * 0.85
    local cam_z = p.z - flat_z * cam_dim + rz * 0.85
    local cam_y = (p.in_cover and 2.0 or 2.45) - p.recoil * 0.3
    moonlite.set_camera(cam_x, cam_y, cam_z,
                        p.x + fx * 9.0, 1.5 + fy * 9.0, p.z + fz * 9.0)
    moonlite.set_listener(p.x, 1.5, p.z, flat_x, 0.0, flat_z)

    -- Player body + aim pitch indicator + rifle.
    gfx.move(p.box, p.x, p.in_cover and 0.75 or 0.9, p.z, p.yaw)
    gfx.move(p.head, p.x, p.in_cover and 1.28 or 1.48, p.z, p.yaw)
    gfx.move(p.cover_badge, p.x - flat_x * 0.45, p.in_cover and 1.05 or 1.7, p.z - flat_z * 0.45, p.yaw)
    local kick = p.recoil * 2.5
    gfx.move(p.rifle, p.x + flat_x * (0.95 - kick) + rx * 0.28,
             1.25 + fy * 0.6, p.z + flat_z * (0.95 - kick) + rz * 0.28, p.yaw)

    for i = 1, MAX_ENEMIES do
        local e = state.enemies[i]
        if e.alive then
            gfx.move(e.box, e.x, e.y + 0.4, e.z, mathx.yaw_to(e.x, e.z, p.x, p.z))
            gfx.move(e.head, e.x, e.y + 1.05, e.z, state.time * 1.4 + i)
        else
            gfx.park(e.box)
            gfx.park(e.head)
        end
    end
    for i = 1, MAX_SHOTS do
        local s = state.shots[i]
        if s.alive then
            gfx.move(s.box, s.x, s.y, s.z, state.time * 5.0)
        else
            gfx.park(s.box)
        end
    end

    gfx.light(p.x, 2.2, p.z, 9.0, 0.7, 0.85, 1.0, 2.4)
    gfx.light(0.0, 5.0, -2.0, 18.0, 0.3, 0.5, 0.85, 2.0)
end

local function draw_ui(inp)
    local p = state.player
    ui.header("TPS - COVER SHIFT",
              string.format("WAVE %d/%d   HOSTILES %d   SCORE %d", state.wave, #WAVES, state.enemies_alive, state.score))
    -- Crosshair.
    local cx, cy = ui.W * 0.5, ui.H * 0.5
    local col = p.hitmarker > 0.0 and { 1.0, 0.45, 0.35 } or { 0.78, 0.95, 1.0 }
    ui.rect(cx - 14, cy - 1, 9, 2, col[1], col[2], col[3], 0.95)
    ui.rect(cx + 5, cy - 1, 9, 2, col[1], col[2], col[3], 0.95)
    ui.rect(cx - 1, cy - 14, 2, 9, col[1], col[2], col[3], 0.95)
    ui.rect(cx - 1, cy + 5, 2, 9, col[1], col[2], col[3], 0.95)

    ui.bar(24, 62, 300, 18, p.hp / 100.0, 0.95, 0.36, 0.34)
    ui.text(28, 86, 0.85, string.format("HP %d/100", math.max(0, math.floor(p.hp))), 0.95, 0.9, 0.9, 1.0)
    ui.text(340, 62, 1.0, p.in_cover and "IN COVER (80% reduction)" or "EXPOSED",
            p.in_cover and 0.4 or 1.0, p.in_cover and 1.0 or 0.6, p.in_cover and 0.65 or 0.4, 1.0)
    if state.victory then
        ui.center_panel("AREA SECURED", {
            string.format("Time %.2fs   Kills %d   Score %d", state.win_time, state.kills, state.score),
            string.format("Shots %d   Hits %d   Deaths %d", p.shots, p.hits, state.deaths),
            "Extend with flanking AI or destructible cover in update_enemies()",
        })
    else
        ui.hint("WASD move   MOUSE look   LMB fire   E cover   SPACE dodge roll   TAB release mouse")
    end
end

function M.on_init()
    test.init("tps")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        wave = 0,
        wave_delay = 0.0,
        enemies_alive = 0,
        kills = 0,
        score = 0,
        deaths = 0,
        victory = false,
        enemies = {},
        shots = {},
        player = {
            x = 0.0, z = 4.0, yaw = 0.0, pitch = 0.0, hp = 100.0,
            fire_cd = 0.0, recoil = 0.0, hitmarker = 0.0,
            dodge_cd = 0.0, dodge_time = 0.0, dodge_dx = 0.0, dodge_dz = 0.0,
            in_cover = false, cover_index = 1, invuln = 0.0,
            shots = 0, hits = 0, mouse_capture = true,
        },
    }
    test.started = true

    gfx.setup({
        clear = { 0.015, 0.02, 0.035 },
        dir = { 0.35, -1.0, 0.25 },
        dir_color = { 0.82, 0.9, 1.0 },
        dir_intensity = 1.25,
        exposure = 1.15,
        bloom = 0.55,
        ibl = 0.78,
    })

    -- Arena.
    gfx.box(0.0, -0.25, 0.0, 24.0, 0.5, 24.0, 0.045, 0.06, 0.09, { roughness = 0.75, emissive = 0.16 })
    local walls = {
        { 0.0, 12.0, 24.0, 4.0, 0.6 }, { 0.0, -12.0, 24.0, 4.0, 0.6 },
        { 12.0, 0.0, 0.6, 4.0, 24.0 }, { -12.0, 0.0, 0.6, 4.0, 24.0 },
    }
    for _, w in ipairs(walls) do
        gfx.box(w[1], 1.9, w[2], w[3], w[4], w[5], 0.08, 0.095, 0.14, { roughness = 0.65, emissive = 0.2 })
    end
    -- Cover blocks (glowing top edge so players can read them at a glance).
    for _, c in ipairs(COVERS) do
        gfx.box(c.x, 0.6, c.z, 1.9, 1.2, 1.7, 0.16, 0.2, 0.28, { emissive = 0.25, roughness = 0.5 })
        gfx.box(c.x, 1.24, c.z, 1.95, 0.1, 1.75, 0.98, 0.72, 0.32, { emissive = 0.85 })
    end
    -- Back wall light strip.
    gfx.box(0.0, 3.4, -11.6, 12.0, 0.16, 0.12, 0.35, 0.72, 1.0, { emissive = 0.95 })
    gfx.box(-11.6, 3.0, 0.0, 0.12, 0.16, 12.0, 1.0, 0.45, 0.32, { emissive = 0.9 })

    local p = state.player
    p.box = gfx.box(p.x, 0.9, p.z, 0.8, 1.45, 0.8, 0.28, 0.64, 0.98, { emissive = 0.45, roughness = 0.4 })
    p.head = gfx.box(p.x, 1.48, p.z, 0.4, 0.36, 0.4, 0.8, 0.92, 1.0, { emissive = 0.75 })
    p.cover_badge = gfx.box(p.x, 1.7, p.z, 0.34, 0.12, 0.34, 0.35, 0.4, 0.5, { emissive = 0.6 })
    p.rifle = gfx.box(p.x, 1.25, p.z, 0.18, 0.18, 1.0, 0.2, 0.24, 0.32, { emissive = 0.25, roughness = 0.35 })

    for i = 1, MAX_ENEMIES do
        local box = gfx.box(0.0, -50.0, 0.0, 1.0, 1.2, 1.0, 0.95, 0.4, 0.3, { emissive = 0.45 })
        local head = gfx.box(0.0, -50.0, 0.0, 0.55, 0.55, 0.55, 0.95, 0.95, 1.0, { emissive = 0.9 })
        state.enemies[i] = {
            box = box, head = head, alive = false, x = 0.0, y = 1.05, z = 0.0,
            hp = 70.0, max_hp = 70.0, fire_cd = 1.0, fire_interval = 1.5, color = { 1, 0.4, 0.3 }, flash = 0.0,
        }
    end
    for i = 1, MAX_SHOTS do
        local box = gfx.box(0.0, -50.0, 0.0, 0.28, 0.28, 0.28, 1.0, 0.55, 0.25, { emissive = 1.0 })
        state.shots[i] = { box = box, alive = false, x = 0.0, y = 1.05, z = 0.0, vx = 0.0, vz = 0.0, life = 0.0, damage = 9.0 }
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
    update_shots(dt)
    update_waves(dt)
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then
        test.watchdog(55.0)
    end
end

return M
