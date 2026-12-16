-- METROIDVANIA starter-kit: "Vesper Hollow"
--
-- Core loop: explore a small 4-room side-view world, climb the Atrium for the Aether Dash
-- ability, use it to pass the locked barrier, air-dash across the Gallery chasm and reach
-- the Sanctum altar. The map HUD shows visited rooms and the ability gate.
--
-- Controls: A/D or arrows move, SPACE jump, F/Q air dash (after pickup), R is not needed.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}

local ROOM_STRIDE = 40.0
local SPEED = 6.5
local JUMP = 11.2
local GRAVITY = 26.0
local HALF_W, HALF_H = 0.42, 0.7
local DASH_SPEED = 17.0
local DASH_TIME = 0.20
local DASH_CD = 0.75

local ROOMS = {
    {
        name = "ENTRY HALL",
        spawn_x = 2.0,
        floors = { { 0.0, 22.0, 0.0 } },
        platforms = {},
    },
    {
        name = "ATRIUM",
        spawn_x = 1.5,
        floors = { { 0.0, 22.0, 0.0 } },
        platforms = {
            { 5.0, 8.5, 2.0 }, { 10.5, 14.0, 3.6 }, { 15.0, 20.0, 5.0 },
        },
        pickup = { x = 17.5, y = 6.35, name = "AETHER DASH" },
        barrier = { x = 20.45 },
    },
    {
        name = "GALLERY",
        spawn_x = 1.5,
        floors = { { 0.0, 8.0, 0.0 }, { 14.2, 22.0, 0.0 } },
        platforms = {},
        door_hint = "Air-dash across the chasm",
    },
    {
        name = "SANCTUM",
        spawn_x = 1.5,
        floors = { { 0.0, 22.0, 0.0 } },
        platforms = { { 6.0, 9.0, 2.0 }, { 11.0, 14.0, 2.0 } },
        goal = { x = 17.5, y = 1.3 },
    },
}

local state = {}

local function base_x(room_index)
    return (room_index - 1) * ROOM_STRIDE
end

local function build_room_visuals(index, room)
    if room.built then return end
    room.built = true
    local bx = base_x(index)
    -- Dark depth wall + decorative monoliths.
    for i = 0, 6 do
        local h = 4.0 + (i % 3) * 1.8
        gfx.box(bx + 1.5 + i * 3.2, h * 0.5 - 1.0, -3.4, 1.1, h, 0.5, 0.035, 0.045, 0.085, { emissive = 0.18 })
    end
    for _, f in ipairs(room.floors) do
        local w = f[2] - f[1]
        local cx = bx + (f[1] + f[2]) * 0.5
        gfx.box(cx, f[3] - 0.28, 0.0, w, 0.56, 1.5, 0.09, 0.12, 0.19, { emissive = 0.22, roughness = 0.65 })
        gfx.box(cx, f[3] + 0.045, 0.74, w, 0.09, 0.08, 0.32, 0.75, 0.92, { emissive = 0.85 })
    end
    for _, p in ipairs(room.platforms) do
        local w = p[2] - p[1]
        local cx = bx + (p[1] + p[2]) * 0.5
        gfx.box(cx, p[3] - 0.18, 0.0, w, 0.36, 1.3, 0.1, 0.14, 0.24, { emissive = 0.28, roughness = 0.55 })
        gfx.box(cx, p[3] + 0.04, 0.65, w, 0.08, 0.08, 0.35, 0.82, 1.0, { emissive = 0.9 })
    end
    -- Door frame at the right edge.
    if index < #ROOMS then
        local door_x = bx + 21.6
        gfx.box(door_x, 1.8, 0.0, 0.5, 3.6, 0.8, 0.14, 0.16, 0.24, { emissive = 0.3, roughness = 0.5 })
        gfx.box(door_x, 3.65, 0.0, 0.7, 0.15, 0.9, 0.35, 0.85, 1.0, { emissive = 0.95 })
    end
    if room.barrier then
        local bx2 = bx + room.barrier.x
        room.barrier_box = gfx.box(bx2, 2.2, 0.0, 0.35, 4.4, 0.9, 0.95, 0.3, 0.35,
                                   { emissive = 0.75, alpha = 0.72, light = { 1.0, 0.35, 0.3, 2.4, 8.0 } })
    end
    if room.pickup then
        local p = room.pickup
        room.pickup_box = gfx.box(bx + p.x, p.y, 0.0, 0.55, 0.75, 0.55, 1.0, 0.85, 0.3,
                                  { emissive = 1.0, roughness = 0.25, light = { 1.0, 0.8, 0.35, 2.6, 8.0 } })
        room.pickup_hint = gfx.box(bx + p.x, p.y + 0.55, 0.0, 0.9, 0.1, 0.9, 0.5, 0.85, 1.0, { emissive = 0.9 })
    end
    if room.goal then
        local g = room.goal
        room.goal_box = gfx.box(bx + g.x, g.y, 0.0, 1.1, 2.4, 0.7, 0.45, 0.95, 0.75,
                                { emissive = 0.65, alpha = 0.75, light = { 0.4, 0.95, 0.7, 3.0, 12.0 } })
        room.goal_core = gfx.box(bx + g.x, g.y + 0.2, 0.0, 0.5, 1.4, 0.8, 0.9, 1.0, 0.92, { emissive = 1.0, roughness = 0.2 })
    end
end

local function current_solids()
    local room = ROOMS[state.room_index]
    local out = {}
    for _, f in ipairs(room.floors) do
        out[#out + 1] = { x0 = f[1], x1 = f[2], top = f[3] }
    end
    for _, p in ipairs(room.platforms) do
        out[#out + 1] = { x0 = p[1], x1 = p[2], top = p[3] }
    end
    return out
end

local function enter_room(index, spawn_x)
    state.room_index = index
    local room = ROOMS[index]
    build_room_visuals(index, room)
    state.room = room
    state.solids = current_solids()
    state.visited[index] = true
    local p = state.player
    p.x = spawn_x or room.spawn_x
    p.y = 0.75
    p.vx = 0.0
    p.vy = 0.0
    p.grounded = false
    p.coyote = 0.0
    p.jump_buffer = 0.0
    p.dash_time = 0.0
    p.dash_cd = 0.0
    p.dashed_this_air = false
    p.ride = nil
    gfx.emit(base_x(index) + p.x, 1.0, 0.0, 16, 0.4, 0.75, 1.0, 1.0, 4.0, 0.14, 0.5)
    gfx.tone(base_x(index) + p.x, 1.0, 0.0, 420.0 + index * 40.0, 0.2, 0.3)
end

local function respawn()
    local room = state.room
    local p = state.player
    p.x = room.spawn_x
    p.y = 0.75
    p.vx, p.vy = 0.0, 0.0
    p.dash_time = 0.0
    p.grounded = false
    state.deaths += 1
    gfx.emit(base_x(state.room_index) + p.x, 0.8, 0.0, 16, 0.9, 0.35, 0.35, 1.0, 4.0, 0.14, 0.4)
    gfx.tone(base_x(state.room_index) + p.x, 0.8, 0.0, 110.0, 0.2, 0.4)
end

local function try_pickup()
    local room = state.room
    local p = state.player
    if room.pickup and not state.has_dash then
        if mathx.dist2(p.x, p.y, room.pickup.x, room.pickup.y) < 1.15 then
            state.has_dash = true
            state.relics += 1
            gfx.park(room.pickup_box)
            gfx.park(room.pickup_hint)
            gfx.emit(base_x(state.room_index) + p.x, 2.0, 0.0, 44, 1.0, 0.82, 0.3, 2.0, 7.0, 0.18, 0.8)
            gfx.shock(base_x(state.room_index) + p.x, 1.0, 0.0, 4.5, 0.5)
            gfx.tone(base_x(state.room_index) + p.x, 1.5, 0.0, 760.0, 0.4, 0.5)
            test.log("acquired AETHER DASH")
        end
    end
    if room.goal and not state.won then
        if mathx.dist2(p.x, p.y, room.goal.x, room.goal.y) < 1.3 then
            state.won = true
            state.win_time = state.time
            gfx.emit(base_x(state.room_index) + room.goal.x, 2.0, 0.0, 64, 0.45, 1.0, 0.75, 2.0, 8.0, 0.2, 1.0)
            gfx.tone(base_x(state.room_index) + room.goal.x, 2.0, 0.0, 660.0, 0.8, 0.55)
            if state.autoplay then
                test.pass(string.format("rooms=%d dash=%s deaths=%d time=%.1fs",
                    4, tostring(state.has_dash), state.deaths, state.time))
            end
        end
    end
end

local function autopilot()
    local room = state.room
    local p = state.player
    local move_x = 1.0
    local jump = false
    local dash = false
    local idx = state.room_index
    local function at(x, tol)
        return math.abs(p.x - x) < (tol or 0.30)
    end
    if idx == 1 then
        -- Just run to the right door.
    elseif idx == 2 then
        if not state.has_dash then
            if p.grounded and at(4.2, 0.28) then jump = true end
            if p.grounded and p.ride and math.abs(p.ride.top - 2.0) < 0.1 and at(8.15, 0.42) then jump = true end
            if p.grounded and p.ride and math.abs(p.ride.top - 3.6) < 0.1 and at(13.25, 0.35) then jump = true end
        end
        -- After pickup: run right, fall to the floor and walk through the unlocked barrier.
    elseif idx == 3 then
        if p.grounded and at(7.35) then jump = true end
        if not p.grounded and not p.dashed_this_air and p.x > 9.0 and p.x < 10.6 and p.vy < 2.0 then
            dash = true
        end
    end
    return move_x, jump, dash
end

local function update_player(inp, dt)
    local p = state.player
    local room = state.room
    local move_x, jump_pressed, dash_pressed = 0.0, false, false
    if state.autoplay then
        move_x, jump_pressed, dash_pressed = autopilot()
    else
        move_x = input.axis_x(inp)
        jump_pressed = input.pressed(inp, input.JUMP)
        dash_pressed = input.pressed(inp, input.ABILITY)
    end

    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.dash_time = math.max(0.0, p.dash_time - dt)

    -- Horizontal movement or dash.
    if p.dash_time > 0.0 then
        p.x += p.dash_dx * DASH_SPEED * dt
        p.vx = 0.0
        gfx.emit(base_x(state.room_index) + p.x, p.y, 0.25, 2, 0.45, 0.82, 1.0, 0.2, 1.0, 0.1, 0.25)
    else
        p.x += move_x * SPEED * dt
        p.vx = move_x * SPEED
    end

    if dash_pressed and state.has_dash and p.dash_cd <= 0.0 and p.dash_time <= 0.0 and not (not p.grounded and p.dashed_this_air) then
        local dir = move_x
        if math.abs(dir) < 0.1 then dir = p.facing end
        if dir == 0 then dir = 1 end
        p.facing = dir
        p.dash_dx = dir
        p.dash_time = DASH_TIME
        p.dash_cd = DASH_CD
        if not p.grounded then p.dashed_this_air = true end
        gfx.emit(base_x(state.room_index) + p.x, p.y, 0.2, 14, 0.4, 0.82, 1.0, 1.0, 4.0, 0.14, 0.35)
        gfx.tone(base_x(state.room_index) + p.x, p.y, 0.0, 620.0, 0.1, 0.3)
    end
    if move_x ~= 0.0 then p.facing = move_x > 0 and 1 or -1 end
    p.x = mathx.clamp(p.x, 0.45, 21.6)

    -- Barrier wall until Aether Dash is acquired.
    if room.barrier and not state.has_dash and p.x > room.barrier.x - HALF_W then
        p.x = room.barrier.x - HALF_W
    end

    -- Jump with buffer + coyote time.
    if jump_pressed then p.jump_buffer = 0.12 else p.jump_buffer = math.max(0.0, p.jump_buffer - dt) end
    if p.grounded then p.coyote = 0.1 else p.coyote = math.max(0.0, p.coyote - dt) end
    if p.jump_buffer > 0.0 and p.coyote > 0.0 then
        p.vy = JUMP
        p.grounded = false
        p.coyote = 0.0
        p.jump_buffer = 0.0
        gfx.emit(base_x(state.room_index) + p.x, p.y - HALF_H, 0.2, 8, 0.5, 0.82, 1.0, 0.4, 2.0, 0.11, 0.3)
        gfx.tone(base_x(state.room_index) + p.x, p.y, 0.0, 500.0, 0.08, 0.3)
    end

    -- Vertical integration + one-way platform landing.
    local prev_bottom = p.y - HALF_H
    p.vy -= GRAVITY * dt
    p.y += p.vy * dt
    local bottom = p.y - HALF_H
    local was_grounded = p.grounded
    p.grounded = false
    p.ride = nil
    if p.vy <= 0.0 then
        for _, s in ipairs(state.solids) do
            if p.x >= s.x0 - HALF_W and p.x <= s.x1 + HALF_W then
                if prev_bottom >= s.top - 0.08 and bottom <= s.top + 0.02 then
                    p.y = s.top + HALF_H
                    p.vy = 0.0
                    p.grounded = true
                    p.ride = s
                    p.dashed_this_air = false
                    break
                end
            end
        end
    end
    if not was_grounded and p.grounded and p.grounded then
        gfx.emit(base_x(state.room_index) + p.x, p.y - HALF_H, 0.2, 4, 0.6, 0.8, 1.0, 0.3, 1.5, 0.09, 0.22)
    end

    -- Pit fall.
    if p.y < -4.0 then
        respawn()
        return
    end
    try_pickup()
    if state.won then return end

    -- Door transitions.
    if p.x > 21.15 then
        if state.room_index == 1 then enter_room(2, 1.5)
        elseif state.room_index == 2 and state.has_dash then enter_room(3, 1.5)
        elseif state.room_index == 3 then enter_room(4, 1.5) end
    end
end

local function update_visuals(dt)
    local p = state.player
    local room = state.room
    local idx = state.room_index
    local bx = base_x(idx)

    -- Player.
    local bob = p.grounded and math.abs(p.vx) > 0.1 and math.sin(state.time * 16.0) * 0.04 or 0.0
    gfx.move(p.box, bx + p.x, p.y + bob, 0.0, p.facing > 0 and 0.0 or math.pi)
    gfx.move(p.head, bx + p.x + p.facing * 0.2, p.y + 0.58 + bob, 0.15, p.facing > 0 and 0.0 or math.pi)
    -- Floating spirit companion (dash ability visual flare).
    gfx.move(p.wisp, bx + p.x - p.facing * 0.65, p.y + 0.55 + math.sin(state.time * 3.0) * 0.12, 0.2, state.time * 1.6)
    gfx.set_emissive(p.wisp, state.has_dash and 1.0 or 0.45)

    if room.barrier_box then
        if state.has_dash then
            gfx.set_color(room.barrier_box, 0.35, 0.85, 1.0)
            gfx.set_alpha(room.barrier_box, 0.28)
        else
            gfx.set_color(room.barrier_box, 0.95, 0.3, 0.35)
            gfx.set_alpha(room.barrier_box, 0.72)
            gfx.set_emissive(room.barrier_box, 0.65 + 0.25 * math.sin(state.time * 4.0))
        end
    end
    if room.pickup_box and not state.has_dash then
        local pickup = room.pickup
        gfx.move(room.pickup_box, bx + pickup.x, pickup.y + math.sin(state.time * 2.5) * 0.14, 0.0, state.time * 1.5)
        gfx.move(room.pickup_hint, bx + pickup.x, pickup.y + 0.58 + math.sin(state.time * 2.5) * 0.14, 0.0, -state.time)
    end
    if room.goal_core then
        local g = room.goal
        gfx.move(room.goal_core, bx + g.x, g.y + 0.2 + math.sin(state.time * 2.2) * 0.12, 0.0, state.time)
        gfx.set_emissive(room.goal_core, 0.7 + 0.3 * math.sin(state.time * 3.0))
        gfx.light(bx + g.x, 2.4, 1.0, 9.0, 0.4, 0.95, 0.72, 2.6)
    end

    -- Side-view follow camera.
    local cam_x = bx + mathx.clamp(p.x + 1.2, 6.5, 16.5)
    local cam_y = mathx.clamp(p.y + 1.9, 3.6, 7.2)
    gfx.cam_side(cam_x, cam_y, 0.0, 16.5)
    moonlite.set_listener(bx + p.x, 1.4, 0.0, 1.0, 0.0, 0.0)
    gfx.light(bx + p.x, p.y + 0.8, 1.4, 7.0, 0.4, 0.75, 1.0, 2.2)
end

local function draw_ui(inp)
    local room = state.room
    ui.header("METROIDVANIA - VESPER HOLLOW",
              string.format("%s   RELICS %d   FALLS %d", room.name, state.relics, state.deaths))
    ui.panel(24, 62, 300, 146, 0.78)
    ui.text(38, 74, 0.95, "ABILITIES", 0.85, 0.95, 1.0, 1.0)
    ui.text(38, 104, 0.92, state.has_dash and "AETHER DASH - READY (F/Q)" or "AETHER DASH - LOCKED", 1.0, 0.85, 0.4, 1.0)
    ui.text(38, 132, 0.82, string.format("Dash cooldown %.1fs", math.max(0.0, state.player.dash_cd)), 0.75, 0.86, 0.95, 1.0)
    ui.text(38, 158, 0.82, "Rooms: " .. tostring(#state.visited) .. " / 4 explored", 0.75, 0.86, 0.95, 1.0)
    if room.door_hint then
        ui.text(38, 184, 0.82, room.door_hint, 0.98, 0.8, 0.4, 1.0)
    end
    -- Map strip: 4 connected rooms with visited/gate markers.
    local mx, my = ui.W - 470, 70
    ui.panel(mx - 16, my - 8, 460, 96, 0.72)
    for i = 1, 4 do
        local visited = state.visited[i] ~= nil
        local col = visited and { 0.3, 0.75, 1.0 } or { 0.16, 0.2, 0.28 }
        ui.rect(mx + (i - 1) * 112, my, 86, 56, col[1], col[2], col[3], 0.95)
        if i == state.room_index then
            ui.rect(mx + (i - 1) * 112, my, 86, 5, 1.0, 0.85, 0.35, 1.0)
        end
        ui.text(mx + (i - 1) * 112 + 8, my + 18, 0.72, string.format("R%d", i), 0.92, 0.96, 1.0, 1.0)
        if i == 2 then
            ui.text(mx + (i - 1) * 112 + 8, my + 38, 0.62, state.has_dash and "OPEN" or "LOCK", state.has_dash and 0.4 or 1.0, state.has_dash and 1.0 or 0.4, state.has_dash and 0.7 or 0.35, 1.0)
        end
    end

    if state.won then
        ui.center_panel("THE HOLLOW ANSWERS", {
            string.format("Time %.1fs   Relics %d/1   Falls %d", state.win_time, state.relics, state.deaths),
            "Add more rooms to ROOMS with new abilities to extend the map",
        })
    else
        ui.hint("A/D move   SPACE jump   F/Q air dash (after Aether Dash pickup)   Explore right ->")
    end
end

function M.on_init()
    test.init("metroidvania")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        room_index = 0,
        visited = {},
        has_dash = false,
        relics = 0,
        deaths = 0,
        won = false,
        player = { x = 2.0, y = 0.75, vx = 0.0, vy = 0.0, facing = 1, grounded = false,
                   coyote = 0.0, jump_buffer = 0.0, dash_time = 0.0, dash_cd = 0.0,
                   dash_dx = 1.0, dashed_this_air = false, ride = nil },
    }
    test.started = true
    gfx.setup({
        clear = { 0.025, 0.02, 0.055 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.78, 0.86, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.15,
        bloom = 0.6,
        ibl = 0.85,
    })
    -- Board backdrop for the whole corridor (rooms are offset by stride).
    state.player.box = gfx.box(0.0, 0.75, 0.0, 0.72, 1.4, 0.72, 0.3, 0.7, 1.0, { emissive = 0.45, roughness = 0.35 })
    state.player.head = gfx.box(0.0, 1.35, 0.0, 0.38, 0.34, 0.4, 0.82, 0.94, 1.0, { emissive = 0.8 })
    state.player.wisp = gfx.box(0.0, 1.2, 0.2, 0.16, 0.16, 0.16, 1.0, 0.82, 0.35, { emissive = 0.9 })
    enter_room(1, 2.0)
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    if not state.won then
        update_player(inp, dt)
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(55.0) end
end

return M
