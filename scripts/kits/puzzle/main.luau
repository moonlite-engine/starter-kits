-- PUZZLE / ADVENTURE (AVG) starter-kit: "Prism Vault"
--
-- Core loop: rotate diagonal mirrors on a 6x6 board so a laser from the emitter reaches the
-- prism. Three hand-authored rooms teach the "\" and "/" reflection rules, with mouse picking
-- via a camera ray -> board plane intersection, and keyboard cursor controls as an alternative.
--
-- Controls: click a mirror to rotate, or WASD move cursor + E rotate + R reset room.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local GRID = 6
local state = {}

local ROOMS = {
    {
        name = "I - FIRST BEND",
        source = { x = -1, z = 2, dir = "E" },
        target = { x = 3, z = 0 },
        blocks = {},
        mirrors = { { x = 3, z = 2, ori = "\\", solution = "/" } },
    },
    {
        name = "II - DOUBLE SWITCH",
        source = { x = -1, z = 1, dir = "E" },
        target = { x = 5, z = 4 },
        blocks = { { x = 4, z = 1 } },
        mirrors = {
            { x = 2, z = 1, ori = "/", solution = "\\" },
            { x = 2, z = 4, ori = "/", solution = "\\" },
        },
    },
    {
        name = "III - THREE MIRRORS",
        source = { x = -1, z = 0, dir = "E" },
        target = { x = 4, z = 5 },
        blocks = { { x = 3, z = 5 }, { x = 5, z = 2 } },
        mirrors = {
            { x = 1, z = 0, ori = "/", solution = "\\" },
            { x = 1, z = 3, ori = "/", solution = "\\" },
            { x = 4, z = 3, ori = "/", solution = "\\" },
        },
    },
}

local DIRS = { E = { 1, 0 }, W = { -1, 0 }, N = { 0, -1 }, S = { 0, 1 } }
local REFLECT = {
    ["/"] = { E = "N", N = "E", W = "S", S = "W" },
    ["\\"] = { E = "S", S = "E", W = "N", N = "W" },
}

local function mirror_at(room, x, z)
    for i, m in ipairs(room.mirrors) do
        if m.x == x and m.z == z then return i, m end
    end
    return nil, nil
end

local function block_at(room, x, z)
    for _, b in ipairs(room.blocks) do
        if b.x == x and b.z == z then return true end
    end
    return false
end

local function simulate_beam(room)
    local path = {}
    local x, z = room.source.x, room.source.z
    local dir = room.source.dir
    local lit = false
    for _ = 1, 48 do
        local d = DIRS[dir]
        x += d[1]
        z += d[2]
        if x < 0 or x >= GRID or z < 0 or z >= GRID then
            break
        end
        path[#path + 1] = { x = x, z = z }
        if block_at(room, x, z) then
            break
        end
        if x == room.target.x and z == room.target.z then
            lit = true
            break
        end
        local _, m = mirror_at(room, x, z)
        if m then
            dir = REFLECT[m.ori][dir]
        end
    end
    return lit, path
end

local function room_start_path(room)
    local _, first = DIRS[room.source.dir], nil
    return { x = room.source.x, z = room.source.z }
end

local function load_room(index)
    state.room_index = index
    state.room = ROOMS[index]
    state.room_move = 0
    state.solved = false
    state.solve_timer = 0.0
    state.room_timer = 0.0
    state.cursor_x = state.room.mirrors[1].x
    state.cursor_z = state.room.mirrors[1].z
    state.beam_lit, state.beam_path = simulate_beam(state.room)
    -- Visual mirrors are pooled; reposition them now (batch moves them every frame).
    for i = 1, 4 do
        local m = state.room.mirrors[i]
        state.mirror_pos[i] = m and { x = m.x, z = m.z } or nil
    end
    for i = 1, 6 do
        state.block_pos[i] = state.room.blocks[i] and { x = state.room.blocks[i].x, z = state.room.blocks[i].z } or nil
    end
    state.target_pos = { x = state.room.target.x, z = state.room.target.z }
    state.source_z = state.room.source.z
    test.log("enter room " .. tostring(index) .. " - " .. state.room.name)
end

local function rotate_mirror(index)
    local m = state.room.mirrors[index]
    if not m or state.solved then return end
    m.ori = (m.ori == "/") and "\\" or "/"
    state.room_move += 1
    state.total_moves += 1
    state.beam_lit, state.beam_path = simulate_beam(state.room)
    local wx, wz = m.x + 0.5, m.z + 0.5
    gfx.emit(wx, 0.7, wz, 12, 0.45, 0.85, 1.0, 1.0, 3.5, 0.14, 0.35)
    gfx.tone(wx, 0.7, wz, 520.0 + (m.ori == "/" and 90.0 or 0.0), 0.1, 0.35)
    if state.beam_lit then
        state.solved = true
        state.solve_timer = 0.0
        local tx, tz = state.room.target.x + 0.5, state.room.target.z + 0.5
        gfx.emit(tx, 0.8, tz, 36, 0.4, 1.0, 0.9, 1.5, 6.0, 0.18, 0.7)
        gfx.tone(tx, 0.8, tz, 880.0, 0.35, 0.5)
        if index >= #ROOMS and state.autoplay then
            -- Logged once the last room's solve delay completes.
        end
    end
end

-- Exact ray from the fixed camera through the cursor to the y=0.35 board plane.
local CAM_POS = { 3.0, 12.0, 9.0 }
local CAM_TARGET = { 3.0, 0.0, 3.0 }
local FOV_Y = 1.04719755

local function screen_to_cell(inp)
    local ui_w, ui_h = moonlite.viewport()
    local aspect = (ui_w > 0 and ui_h > 0) and (ui_w / ui_h) or (16.0 / 9.0)
    local fx, fy, fz = CAM_TARGET[1] - CAM_POS[1], CAM_TARGET[2] - CAM_POS[2], CAM_TARGET[3] - CAM_POS[3]
    local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    -- right = normalize(cross(fwd, worldUp)) = normalize((-fz, 0, fx))
    local rx, rz = -fz, fx
    local rl = math.sqrt(rx * rx + rz * rz)
    if rl < 1e-5 then return nil end
    rx, rz = rx / rl, rz / rl
    -- up = cross(right, fwd)
    local ux = -rz * fy
    local uy = rz * fx - rx * fz
    local uz = rx * fy
    local th = math.tan(FOV_Y * 0.5)
    local ndc_x = inp.mouse_x * 2.0 - 1.0
    local ndc_y = 1.0 - inp.mouse_y * 2.0
    local dx = fx + rx * ndc_x * th * aspect + ux * ndc_y * th
    local dy = fy + uy * ndc_y * th
    local dz = fz + rz * ndc_x * th * aspect + uz * ndc_y * th
    if math.abs(dy) < 1e-5 then return nil end
    local t = (0.35 - CAM_POS[2]) / dy
    if t <= 0.0 then return nil end
    local wx = CAM_POS[1] + dx * t
    local wz = CAM_POS[3] + dz * t
    local cx, cz = math.floor(wx), math.floor(wz)
    if cx < 0 or cx >= GRID or cz < 0 or cz >= GRID then return nil end
    return cx, cz
end

local function update_input(inp, dt)
    if state.solved then
        state.solve_timer += dt
        if state.solve_timer > 0.9 then
            if state.room_index >= #ROOMS then
                state.victory = true
                if state.autoplay then
                    test.pass(string.format("rooms=%d moves=%d time=%.1fs", #ROOMS, state.total_moves, state.time))
                end
            else
                load_room(state.room_index + 1)
            end
        end
        return
    end
    state.room_timer += dt

    if state.autoplay then
        if state.room_timer > 0.45 then
            -- Rotate the first unsolved mirror toward its authored solution.
            for i, m in ipairs(state.room.mirrors) do
                if m.ori ~= m.solution then
                    rotate_mirror(i)
                    state.room_timer = 0.15
                    return
                end
            end
        end
        return
    end

    -- Mouse click on a mirror tile.
    if input.pressed(inp, input.PRIMARY) then
        local cx, cz = screen_to_cell(inp)
        if cx then
            local idx = mirror_at(state.room, cx, cz)
            if idx then rotate_mirror(idx) end
        end
    end

    -- Keyboard cursor controls.
    local mx, mz = input.axis_x(inp), -input.axis_y(inp)
    if mx ~= 0.0 or mz ~= 0.0 then
        if (state.cursor_cooldown or 0.0) <= 0.0 then
            state.cursor_x = mathx.clamp(state.cursor_x + mathx.sign(mx), 0, GRID - 1)
            state.cursor_z = mathx.clamp(state.cursor_z + mathx.sign(mz), 0, GRID - 1)
            state.cursor_cooldown = 0.16
        end
    end
    state.cursor_cooldown = math.max(0.0, (state.cursor_cooldown or 0.0) - dt)
    if input.pressed(inp, input.INTERACT) or input.pressed(inp, input.JUMP) then
        local idx = mirror_at(state.room, state.cursor_x, state.cursor_z)
        if idx then rotate_mirror(idx) end
    end
    if input.pressed(inp, input.UI) then
        for i, m in ipairs(state.room.mirrors) do
            m.ori = ROOMS[state.room_index].mirrors[i].ori
        end
        state.solved = false
        state.beam_lit, state.beam_path = simulate_beam(state.room)
        state.room_move = 0
    end
end

local function update_visuals(dt)
    local room = state.room
    -- Beam segment boxes along the simulated path (plus the emitter mouth).
    local bx, bz = room.source.x + 0.5, room.source.z + 0.5
    local d = DIRS[room.source.dir]
    state.source_light_pos = { bx, bz }
    local paths = state.beam_path or {}
    local beam_color = state.beam_lit and { 0.45, 1.0, 0.85 } or { 0.35, 0.8, 1.0 }
    gfx.move(state.source, bx, 0.5, bz, 0.0)
    gfx.set_color(state.source, beam_color[1], beam_color[2], beam_color[3], 1.0)
    -- Beam boxes: one per path cell, slightly above tiles.
    for i = 1, #state.beam_boxes do
        local box = state.beam_boxes[i]
        local cell = paths[i]
        if cell and not (cell.x == room.target.x and cell.z == room.target.z and false) then
            local is_mirror = mirror_at(room, cell.x, cell.z)
            local is_block = block_at(room, cell.x, cell.z)
            if not is_block then
                local cx, cz = cell.x + 0.5, cell.z + 0.5
                if cell.x == room.target.x and cell.z == room.target.z then
                    gfx.move(box, cx, 0.42, cz, 0.0)
                elseif is_mirror then
                    gfx.move(box, cx, 0.36, cz, 0.0)
                else
                    gfx.move(box, cx, 0.20, cz, 0.0)
                end
                gfx.set_color(box, beam_color[1], beam_color[2], beam_color[3], 1.0)
            else
                gfx.park(box)
            end
        else
            gfx.park(box)
        end
    end

    -- Mirrors (pooled): bar rotated +/-45 degrees to read as a diagonal mirror.
    for i = 1, #state.mirror_bases do
        local pos = state.mirror_pos[i]
        local m = room.mirrors[i]
        if pos and m then
            local wx, wz = pos.x + 0.5, pos.z + 0.5
            local yaw = (m.ori == "/") and (math.pi * 0.25) or (-math.pi * 0.25)
            gfx.move(state.mirror_bases[i], wx, 0.42, wz, 0.0)
            gfx.move(state.mirror_bars[i], wx, 0.55, wz, yaw)
            local col = state.beam_lit and { 0.45, 1.0, 0.8 } or { 0.95, 0.78, 0.32 }
            gfx.set_color(state.mirror_bars[i], col[1], col[2], col[3])
        else
            gfx.park(state.mirror_bases[i])
            gfx.park(state.mirror_bars[i])
        end
    end
    -- Blocks.
    for i = 1, #state.block_boxes do
        local pos = state.block_pos[i]
        if pos then
            gfx.move(state.block_boxes[i], pos.x + 0.5, 0.55, pos.z + 0.5, 0.0)
        else
            gfx.park(state.block_boxes[i])
        end
    end
    -- Target prism.
    local tx, tz = room.target.x + 0.5, room.target.z + 0.5
    gfx.move(state.target, tx, 0.7 + (state.beam_lit and math.sin(state.time * 5.0) * 0.08 or 0.0), tz, state.time * 1.2)
    gfx.set_color(state.target, state.beam_lit and 0.45 or 0.55, state.beam_lit and 1.0 or 0.4, state.beam_lit and 0.85 or 0.7)
    -- Cursor highlight.
    if not state.autoplay then
        gfx.move(state.cursor, state.cursor_x + 0.5, 0.36, state.cursor_z + 0.5, 0.0)
    else
        gfx.park(state.cursor)
    end

    moonlite.set_camera(CAM_POS[1], CAM_POS[2], CAM_POS[3], CAM_TARGET[1], CAM_TARGET[2], CAM_TARGET[3])
    gfx.light(tx, 1.4, tz, 6.0, 0.45, 0.85, 1.0, state.beam_lit and 4.0 or 1.6)
    gfx.light(bx, 1.2, bz, 5.0, 0.35, 0.75, 1.0, 2.2)
end

local function draw_ui(inp)
    local room = state.room
    ui.header("PUZZLE - PRISM VAULT",
              string.format("ROOM %d/%d   MOVES %d   TIME %.1fs", state.room_index, #ROOMS, state.total_moves, state.time))
    -- Left legend panel explaining the reflection rules.
    ui.panel(24, 62, 290, 196, 0.78)
    ui.text(38, 74, 1.0, room.name, 0.85, 0.95, 1.0, 1.0)
    ui.text(38, 106, 0.88, "Rules:", 1.0, 0.85, 0.5, 1.0)
    ui.text(38, 132, 0.86, "/  turns E->N, N->E, W->S, S->W", 0.78, 0.9, 0.96, 1.0)
    ui.text(38, 156, 0.86, "\\  turns E->S, S->E, W->N, N->W", 0.78, 0.9, 0.96, 1.0)
    ui.text(38, 188, 0.86, string.format("Mirrors %d   Moves %d", #room.mirrors, state.room_move), 0.82, 0.9, 0.95, 1.0)
    ui.text(38, 214, 0.86, state.beam_lit and "PRISM LIT!" or "Rotate mirrors to light the prism",
            state.beam_lit and 0.45 or 0.95, state.beam_lit and 1.0 or 0.8, state.beam_lit and 0.8 or 0.5, 1.0)

    if state.victory then
        ui.center_panel("VAULT CLEARED", {
            string.format("All %d rooms solved in %d moves (%.1fs)", #ROOMS, state.total_moves, state.time),
            "Add rooms to the ROOMS table: source, target, blocks, mirrors",
        })
    elseif state.solved then
        ui.center_panel("ROOM SOLVED", { "The prism hums..." })
    else
        ui.hint("Click a mirror to rotate   |   WASD cursor + E rotate   R / TAB reset room")
    end
end

function M.on_init()
    test.init("puzzle")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        room_index = 1,
        total_moves = 0,
        victory = false,
        beam_boxes = {},
        mirror_bases = {},
        mirror_bars = {},
        block_boxes = {},
        mirror_pos = {},
        block_pos = {},
        cursor_x = 0,
        cursor_z = 0,
    }
    test.started = true
    gfx.setup({
        clear = { 0.015, 0.02, 0.04 },
        dir = { 0.3, -1.0, 0.3 },
        dir_color = { 0.85, 0.9, 1.0 },
        dir_intensity = 1.25,
        exposure = 1.1,
        bloom = 0.65,
        ibl = 0.85,
    })

    -- Board tiles (fixed) with subtle checker pattern.
    for x = 0, GRID - 1 do
        for z = 0, GRID - 1 do
            local odd = (x + z) % 2 == 1
            local r, g, b = odd and 0.075 or 0.055, odd and 0.09 or 0.07, odd and 0.14 or 0.11
            gfx.box(x + 0.5, 0.05, z + 0.5, 0.94, 0.10, 0.94, r, g, b, { emissive = 0.18, roughness = 0.65 })
        end
    end
    gfx.box(3.0, -0.25, 3.0, 11.0, 0.45, 11.0, 0.04, 0.05, 0.08, { emissive = 0.12, roughness = 0.8 })
    -- Frame accents.
    gfx.box(3.0, 0.2, 6.35, 6.6, 0.2, 0.22, 0.2, 0.55, 0.8, { emissive = 0.7 })
    gfx.box(3.0, 0.2, -0.35, 6.6, 0.2, 0.22, 0.2, 0.55, 0.8, { emissive = 0.7 })
    gfx.box(-0.35, 0.2, 3.0, 0.22, 0.2, 6.6, 0.2, 0.55, 0.8, { emissive = 0.7 })
    gfx.box(6.35, 0.2, 3.0, 0.22, 0.2, 6.6, 0.2, 0.55, 0.8, { emissive = 0.7 })

    -- Source, target, beam pool, mirrors, blocks, cursor.
    state.source = gfx.box(-0.5, 0.5, 2.5, 0.7, 0.8, 0.7, 0.35, 0.8, 1.0, { emissive = 0.9 })
    state.target = gfx.box(3.5, 0.7, 0.5, 0.6, 0.9, 0.6, 0.55, 0.4, 0.7, { emissive = 0.6 })
    state.cursor = gfx.box(0.5, 0.36, 0.5, 0.94, 0.06, 0.94, 0.95, 0.85, 0.4, { emissive = 0.8, alpha = 0.45 })
    for i = 1, 40 do
        local b = gfx.box(0.0, -50.0, 0.0, 0.34, 0.16, 0.34, 0.45, 0.85, 1.0, { emissive = 1.0, roughness = 0.2 })
        state.beam_boxes[i] = b
    end
    for i = 1, 4 do
        state.mirror_bases[i] = gfx.box(0.0, -50.0, 0.0, 0.8, 0.16, 0.8, 0.18, 0.2, 0.28, { emissive = 0.3 })
        -- A long thin bar rotated 45 degrees reads as a diagonal mirror.
        state.mirror_bars[i] = gfx.box(0.0, -50.0, 0.0, 0.8, 0.12, 0.14, 0.95, 0.78, 0.32, { emissive = 0.75 })
    end
    for i = 1, 6 do
        state.block_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.8, 1.0, 0.8, 0.22, 0.24, 0.32, { emissive = 0.25, roughness = 0.6 })
    end
    load_room(1)
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_input(inp, dt)
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(45.0) end
end

return M
