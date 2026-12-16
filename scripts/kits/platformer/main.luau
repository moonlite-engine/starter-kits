-- PLATFORMER starter-kit: "Lumen Leap"
--
-- Core loop: run, jump with coyote time + jump buffer, collect light shards, ride a moving
-- platform, avoid spikes and pits, reach the beacon. A cozy side-view 2.5D scene rendered
-- entirely with scaled cube entities and a single batched transform commit per frame.
--
-- Controls: A/D or arrows = move, Space = jump (hold for a higher jump), R restart via Space on win.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local GRAVITY = 26.0
local MOVE_SPEED = 7.6
local JUMP_SPEED = 12.0
local PLAYER_HALF_W = 0.42
local PLAYER_HALF_H = 0.7
local COYOTE_TIME = 0.10
local JUMP_BUFFER = 0.12

local state = {}

local function add_platform(x0, x1, top, opts)
    opts = opts or {}
    local p = {
        x0 = x0, x1 = x1, top = top,
        thickness = opts.thickness or 0.5,
        color = opts.color or { 0.10, 0.22, 0.30 },
        move = opts.move or nil,
        base_x0 = x0, base_x1 = x1,
        box = nil,
    }
    state.platforms[#state.platforms + 1] = p
    return p
end

local function build_level()
    -- Floor sections (top surface y = top). Gaps between sections are pits.
    -- Jump range is ~7 units flat and ~5.9 units when climbing +1.5.
    add_platform(0.0, 10.0, 0.0)
    add_platform(13.0, 20.0, 0.0)
    add_platform(20.0, 26.0, 1.5, { color = { 0.12, 0.24, 0.34 } })
    local moving = add_platform(26.5, 29.5, 2.5, { color = { 0.24, 0.20, 0.34 }, thickness = 0.4 })
    moving.move = { base = 29.5, amp = 1.5, speed = 1.35, width = 4.0 }
    add_platform(34.0, 41.0, 2.5, { color = { 0.11, 0.26, 0.30 } })
    add_platform(43.0, 48.0, 4.0, { color = { 0.12, 0.25, 0.36 } })
    add_platform(50.0, 62.0, 4.0, { color = { 0.10, 0.24, 0.30 } })

    -- Decorative background monoliths (purely visual depth).
    for i = 0, 11 do
        local x = i * 5.2 + 1.5
        local h = 3.0 + (i % 3) * 2.0
        gfx.box(x, h * 0.5 - 1.2, -3.2, 1.2, h, 0.6, 0.035, 0.055, 0.085, { emissive = 0.15 })
    end

    -- Spikes guard optional shortcuts on the landing platforms.
    local spike_defs = {
        { x = 35.0, y = 2.5 }, { x = 36.0, y = 2.5 },
        { x = 51.0, y = 4.0 }, { x = 52.0, y = 4.0 },
    }
    for _, s in ipairs(spike_defs) do
        local box = gfx.box(s.x, s.y + 0.28, 0.0, 0.55, 0.56, 0.7, 0.95, 0.25, 0.28, { emissive = 0.6 })
        state.spikes[#state.spikes + 1] = { x = s.x, y = s.y, box = box, half = 0.32 }
    end

    -- Light shards (collectibles).
    local coin_defs = {
        { 6.0, 1.3 }, { 16.5, 1.3 }, { 23.5, 3.2 },
        { 29.5, 4.1 }, { 39.0, 4.1 }, { 45.5, 5.7 },
        { 55.5, 5.7 }, { 60.0, 5.7 },
    }
    for _, c in ipairs(coin_defs) do
        local box = gfx.box(c[1], c[2], 0.0, 0.34, 0.62, 0.34, 1.0, 0.82, 0.25,
                            { emissive = 0.9, roughness = 0.25, metallic = 0.4, yaw = 0.6 })
        state.coins[#state.coins + 1] = { x = c[1], y = c[2], box = box, taken = false }
    end

    -- Checkpoint beacon + goal beacon.
    state.checkpoint = { x = 37.5, y = 2.5, active = false, box = nil }
    state.goal = { x = 58.5, y = 4.0, box = nil }

    -- Spawn visual boxes for platforms now that data lists exist.
    for _, p in ipairs(state.platforms) do
        local w = p.x1 - p.x0
        local cx = (p.x0 + p.x1) * 0.5
        local cy = p.top - p.thickness * 0.5
        local col = p.color
        local opts = { emissive = 0.18, roughness = 0.7 }
        if p.move then
            opts.color_trim = true
        end
        p.box = gfx.box(cx, cy, 0.0, w, p.thickness, 1.4, col[1], col[2], col[3], opts)
        -- bright edge strip for readability
        p.edge = gfx.box(cx, p.top + 0.045, 0.71, w, 0.09, 0.08, 0.32, 0.82, 0.95,
                         { emissive = 0.85, roughness = 0.35 })
    end

    state.checkpoint.box = gfx.box(37.5, 2.5 + 0.9, 0.0, 0.3, 1.8, 0.3, 0.35, 0.42, 0.5, { emissive = 0.25 })
    state.goal.box = gfx.box(58.5, 4.0 + 1.5, 0.0, 1.2, 3.0, 0.5, 0.25, 0.95, 0.62,
                             { emissive = 0.65, alpha = 0.7, light = { 0.25, 0.9, 0.6, 3.0, 14.0 } })
    state.goal.core = gfx.box(58.5, 4.0 + 1.5, 0.0, 0.5, 1.6, 0.6, 0.85, 1.0, 0.92,
                              { emissive = 1.0, roughness = 0.2 })
end

local function respawn()
    local cp = state.checkpoint
    if cp.active then
        state.player.x = cp.x
        state.player.y = cp.y + PLAYER_HALF_H + 0.1
    else
        state.player.x = 2.0
        state.player.y = 0.0 + PLAYER_HALF_H + 0.05
    end
    state.player.vx = 0.0
    state.player.vy = 0.0
    state.player.grounded = false
    state.player.coyote = 0.0
    state.player.invuln = 0.4
    state.deaths += 1
    gfx.emit(state.player.x, state.player.y, 0.0, 20, 0.9, 0.3, 0.35, 1.0, 4.0, 0.18, 0.5)
    gfx.tone(state.player.x, state.player.y, 0.0, 110.0, 0.25, 0.5)
end

local function platform_at(x, bottom_y, prev_bottom)
    for _, p in ipairs(state.platforms) do
        if x >= p.x0 - PLAYER_HALF_W and x <= p.x1 + PLAYER_HALF_W then
            if prev_bottom >= p.top - 0.08 and bottom_y <= p.top + 0.02 then
                return p
            end
        end
    end
    return nil
end

local function update_platforms(dt)
    for _, p in ipairs(state.platforms) do
        if p.move then
            local center = p.move.base + math.sin(state.time * p.move.speed) * p.move.amp
            local half = p.move.width * 0.5
            local old_cx = (p.x0 + p.x1) * 0.5
            p.x0 = center - half
            p.x1 = center + half
            p.dx = (center - old_cx)
            local cy = p.top - p.thickness * 0.5
            gfx.move(p.box, center, cy, 0.0)
            gfx.move(p.edge, center, p.top + 0.045, 0.71)
        end
    end
end

local function autopilot(inp, dt)
    -- Simple scripted runner: move right and jump at authored trigger points.
    local p = state.player
    if state.debug_log == nil or state.time - state.debug_log > 1.0 then
        state.debug_log = state.time
        if moonlite.dev_flag("debugkit") == "1" then
            test.log(string.format("autopilot t=%.2f x=%.2f y=%.2f grounded=%s deaths=%d", state.time, p.x, p.y, tostring(p.grounded), state.deaths))
        end
    end
    local move_x = 1.0
    local jump = false
    local hold = true

    local function at(x_pos)
        return math.abs(p.x - x_pos) < 0.45
    end

    -- Gap 1: jump at the edge of platform A.
    if p.grounded and at(9.1) then
        jump = true
    end
    -- Platform B: climb onto platform C at x=20.
    if p.grounded and at(18.9) then
        jump = true
    end
    -- Platform C: wait for the moving platform to swing right, then leap.
    if p.grounded and p.y < 3.0 and p.x > 24.6 and p.x < 26.0 then
        local mp = state.platforms[4]
        local mc = (mp.x0 + mp.x1) * 0.5
        if mc < 30.1 then
            move_x = 0.0
            jump = false
        else
            jump = true
        end
    end
    -- Riding the moving platform: hop off near its right edge onto platform D.
    if p.grounded and p.ride and p.ride.move and p.x > p.ride.x1 - 1.0 then
        jump = true
    end
    -- Platform D -> E (climb +1.5).
    if p.grounded and at(39.8) then
        jump = true
    end
    -- Platform E -> final platform.
    if p.grounded and at(46.9) then
        jump = true
    end

    -- Brake shortly before the goal so the run settles cleanly.
    if p.x > 58.2 then
        move_x = 0.0
    end
    return move_x, jump, hold
end

local function update_player(inp, dt)
    local p = state.player
    local autoplay = state.autoplay
    local debug_log = moonlite.dev_flag("debugkit") == "1"

    local move_x, jump_pressed, jump_held
    if autoplay then
        move_x, jump_pressed, jump_held = autopilot(inp, dt)
    else
        move_x = input.axis_x(inp)
        jump_pressed = input.pressed(inp, input.JUMP)
        jump_held = input.down(inp, input.JUMP)
    end

    -- Horizontal motion.
    p.vx = move_x * MOVE_SPEED
    p.x = p.x + p.vx * dt
    if p.x < 0.5 then p.x = 0.5 end
    if p.x > 57.5 then p.x = 57.5 end

    -- Jump buffering + coyote time.
    if jump_pressed then
        p.jump_buffer = JUMP_BUFFER
    else
        p.jump_buffer = math.max(0.0, p.jump_buffer - dt)
    end
    if p.grounded then
        p.coyote = COYOTE_TIME
    else
        p.coyote = math.max(0.0, p.coyote - dt)
    end

    if p.jump_buffer > 0.0 and p.coyote > 0.0 then
        p.vy = JUMP_SPEED
        p.grounded = false
        p.coyote = 0.0
        p.jump_buffer = 0.0
        p.holding = true
        gfx.emit(p.x, p.y - PLAYER_HALF_H, 0.0, 10, 0.5, 0.85, 1.0, 0.5, 2.5, 0.12, 0.35)
        gfx.tone(p.x, p.y, 0.0, 520.0, 0.09, 0.35)
    end

    -- Variable jump height: releasing jump early trims upward velocity.
    if p.holding and not jump_held and p.vy > 0.0 then
        p.vy *= 0.45
        p.holding = false
    end
    if p.vy <= 0.0 then
        p.holding = false
    end

    -- Vertical integration + one-way landing.
    local prev_bottom = p.y - PLAYER_HALF_H
    p.vy -= GRAVITY * dt
    -- Carry moving-platform riders horizontally.
    if p.grounded and p.ride and p.ride.dx then
        p.x = p.x + p.ride.dx
    end
    p.y = p.y + p.vy * dt
    local bottom = p.y - PLAYER_HALF_H

    local was_grounded = p.grounded
    p.grounded = false
    p.ride = nil
    if p.vy <= 0.0 then
        local landed = platform_at(p.x, bottom, prev_bottom)
        if landed then
            p.y = landed.top + PLAYER_HALF_H
            p.vy = 0.0
            p.grounded = true
            p.ride = landed
            if not was_grounded then
                gfx.emit(p.x, p.y - PLAYER_HALF_H, 0.0, 6, 0.7, 0.85, 1.0, 0.4, 1.8, 0.10, 0.25)
            end
        end
    end

    -- Spike collisions.
    if p.invuln > 0.0 then
        p.invuln = math.max(0.0, p.invuln - dt)
    end
    for _, s in ipairs(state.spikes) do
        local dx = math.abs(p.x - s.x)
        local dy = math.abs(p.y - (s.y + 0.3))
        if dx < 0.45 + s.half and dy < 0.7 + 0.28 then
            if p.invuln <= 0.0 then
                respawn()
                return
            end
        end
    end

    -- Pit fall.
    if p.y < -7.0 then
        respawn()
        return
    end

    -- Checkpoint beacon.
    if not state.checkpoint.active and p.x > 36.8 and p.x < 38.2 and p.y > 2.5 then
        state.checkpoint.active = true
        gfx.set_color(state.checkpoint.box, 0.35, 0.95, 0.75)
        gfx.emit(37.5, 4.0, 0.0, 24, 0.35, 0.95, 0.75, 1.0, 4.0, 0.15, 0.6)
        gfx.tone(37.5, 4.0, 0.0, 700.0, 0.25, 0.5)
        test.log("checkpoint reached")
    end

    -- Collectibles.
    for _, c in ipairs(state.coins) do
        if not c.taken and mathx.circle_overlap(p.x, p.y, 0.75, c.x, c.y, 0.45) then
            c.taken = true
            state.coins_collected += 1
            gfx.park(c.box)
            gfx.emit(c.x, c.y, 0.0, 14, 1.0, 0.82, 0.3, 1.0, 3.5, 0.12, 0.45)
            gfx.tone(c.x, c.y, 0.0, 880.0 + state.coins_collected * 40.0, 0.12, 0.4)
        end
    end

    -- Goal beacon.
    if not state.won and mathx.circle_overlap(p.x, p.y, 0.8, state.goal.x, state.goal.y + 1.3, 1.0) then
        state.won = true
        state.win_time = state.time
        gfx.emit(state.goal.x, state.goal.y + 1.4, 0.0, 64, 0.4, 1.0, 0.72, 2.0, 7.0, 0.2, 1.1)
        gfx.tone(state.goal.x, state.goal.y + 1.4, 0.0, 660.0, 0.7, 0.6)
        gfx.tone(state.goal.x, state.goal.y + 1.4, 0.0, 990.0, 0.9, 0.35)
        if autoplay then
            test.pass(string.format("time=%.2fs coins=%d/%d deaths=%d", state.time, state.coins_collected, #state.coins, state.deaths))
        end
    end
end

local function update_visuals(dt)
    local p = state.player
    local bob = p.grounded and math.abs(p.vx) > 0.1 and math.sin(state.time * 16.0) * 0.04 or 0.0
    gfx.move(state.player.box, p.x, p.y + bob, 0.0)
    -- A small visor cube gives the player a facing cue.
    local facing = p.vx >= 0.0 and 1.0 or -1.0
    gfx.move(state.player.visor, p.x + facing * 0.28, p.y + 0.22 + bob, 0.36)
    gfx.move(state.player.companion, p.x - 0.55, p.y + 0.35 + math.sin(state.time * 3.0) * 0.12, 0.25, state.time * 1.5)

    -- Spin the light shards that are still active.
    for _, c in ipairs(state.coins) do
        if not c.taken then
            gfx.move(c.box, c.x, c.y + math.sin(state.time * 2.4 + c.x) * 0.12, 0.0, state.time * 1.8)
        end
    end

    -- Beacon pulse.
    local pulse = 0.5 + 0.5 * math.sin(state.time * 4.0)
    gfx.set_emissive(state.goal.core, state.won and 1.2 or (0.55 + pulse * 0.45))
    gfx.move(state.goal.core, state.goal.x, state.goal.y + 1.5 + math.sin(state.time * 2.0) * 0.12, 0.0, state.time)

    -- Camera follows the player horizontally with a gentle vertical lead.
    local cam_x = mathx.clamp(p.x + 2.2, 8.0, 52.0)
    local cam_y = mathx.clamp(p.y + 1.6, 3.2, 8.2)
    gfx.cam_side(cam_x, cam_y, 0.0, 17.0)

    -- Player glow + movable light.
    gfx.light(p.x, p.y, 1.2, 6.0, 0.4, 0.8, 1.0, 2.2)
end

function M.on_init()
    test.init("platformer")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        platforms = {},
        spikes = {},
        coins = {},
        coins_collected = 0,
        deaths = 0,
        won = false,
        player = {
            x = 2.0, y = 0.75, vx = 0.0, vy = 0.0,
            grounded = false, coyote = 0.0, jump_buffer = 0.0,
            holding = false, invuln = 0.0, ride = nil,
        },
    }
    test.started = true

    gfx.setup({
        clear = { 0.015, 0.025, 0.055 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.85, 0.92, 1.0 },
        dir_intensity = 1.4,
        exposure = 1.12,
        bloom = 0.55,
        ibl = 0.8,
    })
    build_level()

    local p = state.player
    p.box = gfx.box(p.x, p.y, 0.0, 0.72, 1.4, 0.72, 0.30, 0.78, 1.0, { emissive = 0.45, roughness = 0.35 })
    p.visor = gfx.box(p.x + 0.28, p.y + 0.22, 0.36, 0.22, 0.16, 0.06, 0.95, 1.0, 1.0, { emissive = 1.0 })
    p.companion = gfx.box(p.x - 0.55, p.y + 0.35, 0.25, 0.18, 0.18, 0.18, 1.0, 0.78, 0.32,
                          { emissive = 1.0, light = { 1.0, 0.75, 0.3, 1.8, 7.0 } })
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()

    state.time += dt
    update_platforms(dt)
    update_player(inp, dt)
    update_visuals(dt)

    gfx.commit()
    ui.begin(inp)
    ui.header("PLATFORMER - LUMEN LEAP",
              string.format("SHARDS %d/%d   TIME %.1fs   FALLS %d", state.coins_collected, #state.coins, state.time, state.deaths))
    if state.won then
        local bonus = state.coins_collected == #state.coins and "ALL SHARDS!" or "Keep exploring for 100%"
        ui.center_panel("BEACON LIT", {
            string.format("Time %.2fs   Shards %d/%d   Falls %d", state.win_time, state.coins_collected, #state.coins, state.deaths),
            bonus,
            "Press SPACE to replay the course",
        })
        if not state.autoplay and input.pressed(inp, input.JUMP) then
            -- Re-enter the kit through a lightweight reset of the runtime state.
            local old = state
            local keep_test = { current = test.current, done = test.done }
            state = old
            -- Manual replay: restore player and coin visibility without respawning entities.
            state.won = false
            state.time = 0.0
            state.coins_collected = 0
            state.deaths = 0
            state.checkpoint.active = false
            gfx.set_color(state.checkpoint.box, 0.35, 0.42, 0.5)
            for _, c in ipairs(state.coins) do
                if c.taken then
                    c.taken = false
                    gfx.move(c.box, c.x, c.y, 0.0)
                end
            end
            state.player.x = 2.0
            state.player.y = 0.75
            state.player.vx = 0.0
            state.player.vy = 0.0
            state.player.grounded = false
            test.current = keep_test.current
            test.done = keep_test.done
        end
    else
        ui.hint("A/D or Arrows move   SPACE jump (hold = higher)   Reach the green beacon")
    end

    if state.autoplay then
        test.watchdog(45.0)
    end
end

return M
