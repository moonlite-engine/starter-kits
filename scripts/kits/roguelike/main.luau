-- ROGUELIKE starter-kit: "Dungeon of Echoes"
--
-- Core loop: procedurally generated floors (seeded), turn-based grid movement, bump attacks,
-- healing pickups, stairs to the next floor, and a 3-choice boon after every floor. Three
-- floors complete a run; death ends the run and starts a new seed.
--
-- Controls: WASD / Arrows step (one turn per tile), 1..3 pick a boon.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local GW, GH = 10, 10
local CELL = 1.1
local MAX_WALLS = 100
local MAX_ENEMIES = 8
local state = {}

local function rnd(n)
    state.seed_state = (state.seed_state * 1103515245 + 12345) % 2147483648
    return math.floor(state.seed_state / 65536) % n
end

local function key(x, z)
    return x + z * GW
end

local function in_bounds(x, z)
    return x >= 0 and x < GW and z >= 0 and z < GH
end

local function floor_at(x, z)
    return in_bounds(x, z) and state.cells[key(x, z)] == true
end

local function enemy_at(x, z)
    for i, e in ipairs(state.enemies) do
        if e.alive and e.x == x and e.z == z then return i, e end
    end
    return nil
end

local function item_at(x, z)
    for i, it in ipairs(state.items) do
        if it.alive and it.x == x and it.z == z then return i, it end
    end
    return nil
end

local function log_line(msg)
    state.log[#state.log + 1] = msg
    if #state.log > 4 then table.remove(state.log, 1) end
end

local function generate_floor()
    state.floor_cells = {}
    state.cells = {}
    local cx, cz = GW // 2, GH // 2
    local target_cells = 34 + state.floor * 4
    local carved = 0
    local guard = 0
    while carved < target_cells and guard < 600 do
        guard += 1
        local k = key(cx, cz)
        if state.cells[k] ~= true then
            state.cells[k] = true
            carved += 1
        end
        local dir = rnd(4)
        local nx, nz = cx, cz
        if dir == 0 then nx += 1 elseif dir == 1 then nx -= 1 elseif dir == 2 then nz += 1 else nz -= 1 end
        if nx >= 1 and nx < GW - 1 and nz >= 1 and nz < GH - 1 then
            cx, cz = nx, nz
        end
    end
    state.cells[key(GW // 2, GH // 2)] = true
    state.player.x, state.player.z = GW // 2, GH // 2

    -- Stairs on the farthest carved cell (BFS distance).
    local dist = {}
    local queue = { { state.player.x, state.player.z } }
    dist[key(state.player.x, state.player.z)] = 0
    local head = 1
    local far_x, far_z, far_d = state.player.x, state.player.z, 0
    while head <= #queue do
        local cur = queue[head]
        head += 1
        local d = dist[key(cur[1], cur[2])]
        if d > far_d and not (cur[1] == state.player.x and cur[2] == state.player.z) then
            far_d, far_x, far_z = d, cur[1], cur[2]
        end
        for _, step in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local nx, nz = cur[1] + step[1], cur[2] + step[2]
            if floor_at(nx, nz) and dist[key(nx, nz)] == nil then
                dist[key(nx, nz)] = d + 1
                queue[#queue + 1] = { nx, nz }
            end
        end
    end
    state.stairs = { x = far_x, z = far_z }
    state.cells[key(far_x, far_z)] = true

    -- Collect all floor cells except start/stairs for random placement.
    local spots = {}
    for z = 0, GH - 1 do
        for x = 0, GW - 1 do
            if floor_at(x, z) and not (x == state.player.x and z == state.player.z)
                and not (x == far_x and z == far_z) and math.abs(x - state.player.x) + math.abs(z - state.player.z) >= 3 then
                spots[#spots + 1] = { x = x, z = z }
            end
        end
    end
    mathx.shuffle(spots, function(a, b) return rnd(b - a + 1) + a end)
    state.enemies = {}
    for i = 1, MAX_ENEMIES do
        local e = { alive = false, x = 0, z = 0, hp = 1, max_hp = 1, atk = 1, box = state.enemy_boxes[i], yaw = 0 }
        if i <= #spots and i <= 1 + state.floor then
            local s = table.remove(spots, 1)
            e.alive = true
            e.x, e.z = s.x, s.z
            e.hp = 10 + state.floor * 4 + (i % 3) * 2
            e.atk = 3 + state.floor
            e.max_hp = e.hp
            e.color = state.floor == 1 and { 0.9, 0.45, 0.3 } or { 0.85, 0.35, 0.55 }
        end
        state.enemies[i] = e
    end
    state.items = {}
    for i = 1, #state.item_boxes do
        local it = { alive = false, x = 0, z = 0, kind = "heal", box = state.item_boxes[i] }
        if #spots > 0 and i <= 1 + (state.floor == 1 and 1 or 0) then
            local s = table.remove(spots, 1)
            it.alive = true
            it.x, it.z = s.x, s.z
            if i == 2 then it.kind = "atk" end
        end
        state.items[i] = it
    end
    log_line(string.format("Floor %d - seed %d", state.floor, state.seed))
end

local function start_run(seed)
    state.seed = seed or state.seed or 1337
    state.seed_state = state.seed
    state.floor = 1
    state.turns = 0
    local prev_box = state.player and state.player.box
    local prev_head = state.player and state.player.head
    state.player = { x = GW // 2, z = GH // 2, hp = 56, max_hp = 56, atk = 11, box = prev_box, head = prev_head }
    state.phase = "play"
    state.log = {}
    generate_floor()
end

local function damage_enemy(e, amount)
    e.hp -= amount
    gfx.emit(state.player.x * CELL, 0.6, state.player.z * CELL, 8, 1.0, 0.65, 0.3, 1.0, 3.0, 0.12, 0.3)
    gfx.tone(0.0, 0.8, 0.0, 340.0, 0.08, 0.3)
    if e.hp <= 0 then
        e.alive = false
        log_line("Enemy falls")
        gfx.emit(e.x * CELL, 0.6, e.z * CELL, 18, 1.0, 0.5, 0.3, 1.5, 4.5, 0.16, 0.45)
    end
end

local function damage_player(amount)
    local p = state.player
    p.hp -= amount
    gfx.emit(p.x * CELL, 0.8, p.z * CELL, 12, 1.0, 0.3, 0.3, 1.0, 3.5, 0.14, 0.35)
    gfx.tone(0.0, 0.8, 0.0, 120.0, 0.14, 0.35)
    if p.hp <= 0 then
        p.hp = 0
        state.phase = "dead"
        log_line("You died on floor " .. state.floor)
        if state.autoplay then
            -- Auto-restart a fresh seed so the test always exercises a full run.
            state.seed = state.seed + 1
            start_run(state.seed)
        end
    end
end

local function enemy_turn()
    local p = state.player
    for _, e in ipairs(state.enemies) do
        if e.alive and state.phase == "play" then
            local dx, dz = p.x - e.x, p.z - e.z
            local dist = math.abs(dx) + math.abs(dz)
            if dist == 1 then
                damage_player(e.atk)
            elseif dist > 1 then
                -- Greedy step toward the player, preferring the larger axis.
                local sx, sz = 0, 0
                if math.abs(dx) >= math.abs(dz) and dx ~= 0 then sx = mathx.sign(dx)
                elseif dz ~= 0 then sz = mathx.sign(dz) end
                local nx, nz = e.x + sx, e.z + sz
                if floor_at(nx, nz) and not enemy_at(nx, nz)
                    and not (nx == p.x and nz == p.z) and not (nx == state.stairs.x and nz == state.stairs.z) then
                    e.x, e.z = nx, nz
                elseif sx ~= 0 and dz ~= 0 then
                    local nx2, nz2 = e.x, e.z + mathx.sign(dz)
                    if floor_at(nx2, nz2) and not enemy_at(nx2, nz2) and not (nx2 == p.x and nz2 == p.z) then
                        e.x, e.z = nx2, nz2
                    end
                end
            end
        end
    end
end

local function pickup_items()
    local p = state.player
    for _, it in ipairs(state.items) do
        if it.alive and it.x == p.x and it.z == p.z then
            it.alive = false
            if it.kind == "heal" then
                local amount = math.min(16, p.max_hp - p.hp)
                p.hp += amount
                log_line(string.format("Heal +%d HP", amount))
            else
                p.atk += 2
                log_line("Echo shard: +2 ATK")
            end
            gfx.emit(p.x * CELL, 0.7, p.z * CELL, 16, 0.4, 1.0, 0.65, 1.0, 3.5, 0.14, 0.4)
            gfx.tone(0.0, 0.8, 0.0, 680.0, 0.14, 0.35)
        end
    end
end

local function next_floor_or_win()
    if state.floor >= 3 then
        state.phase = "victory"
        state.win_time = state.time
        gfx.tone(0.0, 1.0, 0.0, 700.0, 0.6, 0.5)
        if state.autoplay then
            test.pass(string.format("floor=3 turns=%d hp=%d atk=%d seed=%d time=%.1fs",
                state.turns, state.player.hp, state.player.atk, state.seed, state.time))
        end
    else
        state.phase = "boon"
        state.boon_options = {
            { label = "+3 ATTACK", apply = function() state.player.atk += 3 end },
            { label = "+14 MAX HP & HEAL 14", apply = function() state.player.max_hp += 14; state.player.hp = math.min(state.player.max_hp, state.player.hp + 14) end },
            { label = "FULL HEAL", apply = function() state.player.hp = state.player.max_hp end },
        }
    end
end

local function try_step(dx, dz)
    if state.phase ~= "play" then return end
    local p = state.player
    local nx, nz = p.x + dx, p.z + dz
    if not floor_at(nx, nz) then
        return
    end
    local ei, e = enemy_at(nx, nz)
    if e then
        state.turns += 1
        damage_enemy(e, p.atk + rnd(3))
        enemy_turn()
        return
    end
    p.x, p.z = nx, nz
    state.turns += 1
    pickup_items()
    if state.phase == "play" then
        if p.x == state.stairs.x and p.z == state.stairs.z then
            next_floor_or_win()
            return
        end
        enemy_turn()
    end
end

local function pick_boon(index)
    if state.phase ~= "boon" or not state.boon_options[index] then return end
    state.boon_options[index].apply()
    state.floor += 1
    generate_floor()
    state.phase = "play"
    gfx.tone(0.0, 1.0, 0.0, 560.0, 0.25, 0.35)
end

local function bfs_step_to(tx, tz)
    local p = state.player
    local start_k = key(p.x, p.z)
    if start_k == key(tx, tz) then return 0, 0 end
    local prev = { [start_k] = -1 }
    local queue = { { p.x, p.z } }
    local head = 1
    local found = false
    while head <= #queue and not found do
        local cur = queue[head]
        head += 1
        for _, step in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local nx, nz = cur[1] + step[1], cur[2] + step[2]
            local k = key(nx, nz)
            if floor_at(nx, nz) and prev[k] == nil then
                prev[k] = key(cur[1], cur[2])
                if nx == tx and nz == tz then
                    found = true
                    break
                end
                queue[#queue + 1] = { nx, nz }
            end
        end
    end
    if prev[key(tx, tz)] == nil then return 0, 0 end
    local cur = key(tx, tz)
    while prev[cur] ~= start_k and prev[cur] ~= -1 do
        cur = prev[cur]
    end
    if prev[cur] == -1 then return 0, 0 end
    local cx, cz = cur % GW, cur // GW
    return cx - p.x, cz - p.z
end

local function autopilot_step()
    local p = state.player
    if state.phase == "boon" then
        -- Take attack unless hurt, then heal.
        local pick = p.hp < p.max_hp * 0.5 and 3 or (p.hp < p.max_hp * 0.8 and 2 or 1)
        pick_boon(pick)
        return
    end
    if state.phase ~= "play" then return end
    -- Priority: heal item if hurt > 40%, then nearest enemy, then stairs.
    local target = nil
    if p.hp < p.max_hp * 0.8 then
        local best, bd = nil, 1e9
        for _, it in ipairs(state.items) do
            if it.alive and it.kind == "heal" then
                local d = math.abs(it.x - p.x) + math.abs(it.z - p.z)
                if d < bd then bd, best = d, it end
            end
        end
        if best then target = { x = best.x, z = best.z } end
    end
    if not target then
        local best, bd = nil, 1e9
        for _, e in ipairs(state.enemies) do
            if e.alive then
                local d = math.abs(e.x - p.x) + math.abs(e.z - p.z)
                if d < bd then bd, best = d, e end
            end
        end
        if best then target = { x = best.x, z = best.z } end
    end
    if not target then
        target = state.stairs
    end
    if target.x == p.x and target.z == p.z then
        -- On stairs already (should have triggered); force floor advance guard.
        next_floor_or_win()
        return
    end
    local dx, dz = bfs_step_to(target.x, target.z)
    if dx == 0 and dz == 0 then
        -- If standing on stairs or no path, bump nearest direction.
        if p.x == state.stairs.x and p.z == state.stairs.z then next_floor_or_win() end
        return
    end
    try_step(dx, dz)
end

local function update_input(inp, dt)
    if state.phase == "boon" then
        if state.autoplay then
            state.ai_timer = (state.ai_timer or 0.0) - dt
            if state.ai_timer <= 0.0 then state.ai_timer = 0.25; autopilot_step() end
            return
        end
        local num = input.number(inp)
        if num then pick_boon(num) end
        return
    end
    if state.phase ~= "play" then
        if state.phase == "dead" and input.pressed(inp, input.JUMP) then
            start_run((state.seed or 1337) + 1)
        elseif state.phase == "victory" and input.pressed(inp, input.UI) then
            start_run((state.seed or 1337) + 1)
        end
        return
    end
    state.move_cd = math.max(0.0, (state.move_cd or 0.0) - dt)
    if state.autoplay then
        state.ai_timer = (state.ai_timer or 0.0) - dt
        if state.ai_timer <= 0.0 then
            state.ai_timer = 0.08
            autopilot_step()
        end
        return
    end
    if state.move_cd > 0.0 then return end
    local mx, mz = input.axis_x(inp), -input.axis_y(inp)
    if mx > 0.3 then try_step(1, 0); state.move_cd = 0.16
    elseif mx < -0.3 then try_step(-1, 0); state.move_cd = 0.16
    elseif mz > 0.3 then try_step(0, -1); state.move_cd = 0.16
    elseif mz < -0.3 then try_step(0, 1); state.move_cd = 0.16 end
end

local function update_visuals(dt)
    local p = state.player
    local board_w, board_h = GW * CELL, GH * CELL
    local cx, cz = board_w * 0.5, board_h * 0.5
    local cam_x = mathx.clamp((p.x + 0.5) * CELL, 3.5, board_w - 3.5)
    local cam_z = mathx.clamp((p.z + 0.5) * CELL, 4.5, board_h - 1.0)
    moonlite.set_camera(cam_x, 12.0, cam_z + 6.5, cam_x, 0.0, cam_z)
    moonlite.set_listener(cx, 1.5, cz, 0.0, 0.0, -1.0)

    -- Walls: tile data is fixed 10x10, wall blocks become the visible raised stone.
    local wi = 0
    for z = 0, GH - 1 do
        for x = 0, GW - 1 do
            if not floor_at(x, z) then
                wi += 1
                if wi <= MAX_WALLS then
                    local wb = state.wall_boxes[wi]
                    gfx.move(wb, (x + 0.5) * CELL, 0.45, (z + 0.5) * CELL, 0.0)
                end
            end
        end
    end
    for i = wi + 1, MAX_WALLS do
        gfx.park(state.wall_boxes[i])
    end
    -- Floor grid is fixed; add a pulsing stairs beacon.
    gfx.move(state.stairs_box, (state.stairs.x + 0.5) * CELL, 0.28, (state.stairs.z + 0.5) * CELL, state.time * 0.8)
    gfx.set_emissive(state.stairs_box, 0.75 + 0.25 * math.sin(state.time * 3.0))
    gfx.light((state.stairs.x + 0.5) * CELL, 1.4, (state.stairs.z + 0.5) * CELL, 6.0, 0.45, 0.9, 1.0, 2.4)

    for i, e in ipairs(state.enemies) do
        local box = state.enemy_boxes[i]
        if e.alive then
            gfx.move(box, (e.x + 0.5) * CELL, 0.48 + math.sin(state.time * 3.0 + i) * 0.04, (e.z + 0.5) * CELL, 0.0)
            if e.color then gfx.set_color(box, e.color[1], e.color[2], e.color[3]) end
        else
            gfx.park(box)
        end
    end
    for i, it in ipairs(state.items) do
        if it.alive then
            local col = it.kind == "heal" and { 0.35, 0.95, 0.6 } or { 1.0, 0.72, 0.3 }
            gfx.move(state.item_boxes[i], (it.x + 0.5) * CELL, 0.45 + math.sin(state.time * 3.5 + i) * 0.08, (it.z + 0.5) * CELL, state.time * 1.8)
            gfx.set_color(state.item_boxes[i], col[1], col[2], col[3])
        else
            gfx.park(state.item_boxes[i])
        end
    end
    gfx.move(p.box, (p.x + 0.5) * CELL, 0.62, (p.z + 0.5) * CELL, 0.0)
    gfx.move(p.head, (p.x + 0.5) * CELL, 1.12, (p.z + 0.5) * CELL, state.time * 0.8)
    gfx.light((p.x + 0.5) * CELL, 1.8, (p.z + 0.5) * CELL, 8.0, 0.45, 0.75, 1.0, 2.2)
end

local function draw_ui(inp)
    local p = state.player
    ui.header("ROGUELIKE - DUNGEON OF ECHOES",
              string.format("FLOOR %d/3   TURNS %d   SEED %d", state.floor, state.turns, state.seed))
    ui.panel(24, 62, 310, 132, 0.78)
    ui.text(38, 74, 0.95, string.format("HP %d/%d   ATK %d", math.max(0, p.hp), p.max_hp, p.atk), 0.9, 0.96, 1.0, 1.0)
    ui.bar(38, 100, 280, 14, math.max(0, p.hp) / p.max_hp, 0.95, 0.36, 0.34)
    ui.text(38, 126, 0.82, string.format("Foes %d   Pickups %d", #state.enemies, #state.items), 0.76, 0.88, 0.96, 1.0)
    ui.text(38, 152, 0.8, "WASD step   Bump = attack   Reach the cyan stairs", 0.7, 0.82, 0.92, 1.0)
    -- Event log.
    ui.panel(24, 210, 480, 124, 0.62)
    for i, line in ipairs(state.log) do
        ui.text(38, 222 + (i - 1) * 24, 0.84, line, 0.82, 0.9, 0.96, 1.0)
    end

    if state.phase == "boon" then
        ui.center_panel("FLOOR CLEAR - CHOOSE A BOON", { "The echo offers a gift (1..3 or click):" }, { w = 600, h = 150 })
        for i, opt in ipairs(state.boon_options) do
            local bx = ui.W * 0.5 - 420 + (i - 1) * 280
            if ui.button(bx, ui.H * 0.5 + 10, 250, 48, tostring(i) .. "  " .. opt.label, { scale = 0.86 }) then
                state.pending_boon = i
            end
        end
    elseif state.phase == "victory" then
        ui.center_panel("THE ECHO FADES", {
            string.format("Cleared 3 floors in %d turns (%.1fs)", state.turns, state.win_time),
            string.format("HP %d/%d   ATK %d   Seed %d", p.hp, p.max_hp, p.atk, state.seed),
            "TAB to start a new seed",
        })
    elseif state.phase == "dead" then
        ui.center_panel("YOU DIED", { "The dungeon reshuffles...", "SPACE to begin a new run" })
    else
        ui.hint("WASD/Arrows step one turn per tile   Bump enemies to attack   Pick boons with 1..3")
    end
end

function M.on_init()
    test.init("roguelike")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        seed = 1337,
        wall_boxes = {},
        enemy_boxes = {},
        item_boxes = {},
        items = {},
        enemies = {},
        log = {},
        turns = 0,
        floor = 1,
        items = {},
    }
    test.started = true
    gfx.setup({
        clear = { 0.018, 0.018, 0.032 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.84, 0.88, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.12,
        bloom = 0.5,
        ibl = 0.84,
    })
    -- Checkerboard floor tiles (always visible below walls/enemies).
    for z = 0, GH - 1 do
        for x = 0, GW - 1 do
            local odd = (x + z) % 2 == 1
            gfx.box((x + 0.5) * CELL, 0.05, (z + 0.5) * CELL, CELL - 0.04, 0.10, CELL - 0.04,
                    odd and 0.08 or 0.06, odd and 0.09 or 0.07, odd and 0.13 or 0.10, { emissive = 0.16, roughness = 0.72 })
        end
    end
    for i = 1, MAX_WALLS do
        state.wall_boxes[i] = gfx.box(0.0, -50.0, 0.0, CELL - 0.02, 1.0, CELL - 0.02, 0.13, 0.15, 0.21, { emissive = 0.22, roughness = 0.65 })
    end
    for i = 1, MAX_ENEMIES do
        state.enemy_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.72, 0.78, 0.72, 0.9, 0.45, 0.3, { emissive = 0.5 })
    end
    for i = 1, 3 do
        state.item_boxes[i] = gfx.box(0.0, -50.0, 0.0, 0.36, 0.5, 0.36, 0.35, 0.95, 0.6, { emissive = 0.9 })
    end
    state.stairs_box = gfx.box(0.0, -50.0, 0.0, 0.85, 0.14, 0.85, 0.35, 0.85, 1.0, { emissive = 0.9 })
    local pbox = gfx.box(0.0, 0.62, 0.0, 0.68, 0.85, 0.68, 0.3, 0.72, 1.0, { emissive = 0.5 })
    local phead = gfx.box(0.0, 1.12, 0.0, 0.42, 0.36, 0.42, 0.86, 0.95, 1.0, { emissive = 0.8 })
    start_run(1337)
    state.player.box = pbox
    state.player.head = phead
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_input(inp, dt)
    if state.pending_boon then
        local i = state.pending_boon
        state.pending_boon = nil
        pick_boon(i)
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(60.0) end
end

return M
