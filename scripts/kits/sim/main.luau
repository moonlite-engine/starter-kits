-- SIMULATION / MANAGEMENT (SIM) starter-kit: "Lunar Outpost"
--
-- Core loop: place buildings on a 5x5 grid to build a resource chain - Solar Arrays generate
-- power, Miners dig ore, Hydroponics grow food, Fabricators turn ore + food into launch
-- credits. Reach the launch quota. Economy ticks once per second with clear per-building
-- costs and production numbers.
--
-- Controls: 1..4 pick building, LMB place on an empty plot, RMB cancel build mode.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local GRID = 5
local CELL = 1.5
local TICK = 1.0
local QUOTA = 60
local state = {}

local CAM = { x = 3.75, y = 12.0, z = 9.5, tx = 3.75, tz = 3.15, fov = 1.04719755 }

local BUILDINGS = {
    [1] = { id = 1, name = "SOLAR ARRAY", cost = { ore = 8 }, color = { 0.98, 0.82, 0.28 }, h = 0.55, desc = "+6 energy/tick" },
    [2] = { id = 2, name = "MINER", cost = { energy = 6 }, color = { 0.35, 0.65, 1.0 }, h = 1.0, desc = "+3 ore, -2 energy/tick" },
    [3] = { id = 3, name = "HYDROPONICS", cost = { ore = 6, energy = 2 }, color = { 0.3, 0.9, 0.55 }, h = 0.85, desc = "+3 food, -2 energy/tick" },
    [4] = { id = 4, name = "FABRICATOR", cost = { ore = 12, food = 4 }, color = { 0.72, 0.45, 1.0 }, h = 1.2, desc = "+4 credits, -2 ore -1 food -2 energy/tick" },
}

local function screen_to_cell(inp)
    local w, h = moonlite.viewport()
    local aspect = (w > 0 and h > 0) and (w / h) or (16.0 / 9.0)
    local fx, fy, fz = CAM.tx - CAM.x, 0.0 - CAM.y, CAM.tz - CAM.z
    local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    local rx, rz = -fz, fx
    local rl = math.sqrt(rx * rx + rz * rz)
    rx, rz = rx / rl, rz / rl
    local ux, uy, uz = -rz * fy, rz * fx - rx * fz, rx * fy
    local th = math.tan(CAM.fov * 0.5)
    local nx, ny = inp.mouse_x * 2.0 - 1.0, 1.0 - inp.mouse_y * 2.0
    local dx = fx + rx * nx * th * aspect + ux * ny * th
    local dy = fy + uy * ny * th
    local dz = fz + rz * nx * th * aspect + uz * ny * th
    if math.abs(dy) < 1e-5 then return nil end
    local t = (0.35 - CAM.y) / dy
    if t <= 0.0 then return nil end
    local cx = math.floor((CAM.x + dx * t) / CELL)
    local cz = math.floor((CAM.z + dz * t) / CELL)
    if cx < 0 or cx >= GRID or cz < 0 or cz >= GRID then return nil end
    return cx, cz
end

local function can_afford(cost)
    for k, v in pairs(cost) do
        if state.res[k] < v then return false end
    end
    return true
end

local function pay(cost)
    for k, v in pairs(cost) do
        state.res[k] -= v
    end
end

local function add_log(msg)
    state.log[#state.log + 1] = msg
    if #state.log > 5 then table.remove(state.log, 1) end
end

local function blocked_cell(x, z)
    for _, b in ipairs(state.blocked) do
        if b.x == x and b.z == z then return true end
    end
    return false
end

local function build(kind, x, z)
    local def = BUILDINGS[kind]
    if not def then return false end
    if x < 0 or x >= GRID or z < 0 or z >= GRID then return false end
    if blocked_cell(x, z) then return false end
    local key = x .. "," .. z
    if state.buildings[key] then return false end
    if not can_afford(def.cost) then
        state.flash = 0.4
        return false
    end
    pay(def.cost)
    local wx, wz = x * CELL + CELL * 0.5, z * CELL + CELL * 0.5
    local box = gfx.box(wx, def.h * 0.5 + 0.05, wz, CELL * 0.72, def.h, CELL * 0.72,
                        def.color[1], def.color[2], def.color[3], { emissive = 0.45, roughness = 0.45 })
    state.buildings[key] = { kind = kind, x = x, z = z, box = box, pulse = 0.0 }
    state.build_count += 1
    state.buildings_list[#state.buildings_list + 1] = state.buildings[key]
    gfx.emit(wx, def.h, wz, 14, def.color[1], def.color[2], def.color[3], 1.0, 3.5, 0.14, 0.4)
    gfx.tone(wx, def.h, wz, 420.0 + kind * 60.0, 0.14, 0.35)
    add_log("Built " .. def.name)
    return true
end

local function count_kind(kind)
    local n = 0
    for _, b in ipairs(state.buildings_list) do
        if b.kind == kind then n += 1 end
    end
    return n
end

local function economy_tick()
    local solars = count_kind(1)
    local miners = count_kind(2)
    local farms = count_kind(3)
    local fabs = count_kind(4)
    -- Energy balance.
    local energy_prod = solars * 6
    local energy_use = miners * 2 + farms * 2 + fabs * 2
    local net_energy = energy_prod - energy_use
    state.res.energy = math.max(0, state.res.energy + net_energy)
    local powered = state.res.energy > 0 or net_energy >= 0
    if not powered then
        add_log("BROWNOUT! Build more Solar Arrays")
        return
    end
    -- Ore / food / credits chain.
    local ore_prod = miners * 3
    local ore_use = fabs * 2
    local food_prod = farms * 3
    local food_use = fabs * 1
    local active_fabs = fabs
    if state.res.ore + ore_prod < ore_use then
        active_fabs = math.floor((state.res.ore + ore_prod) / 2)
    end
    if state.res.food + food_prod < active_fabs * food_use then
        active_fabs = math.min(active_fabs, math.floor((state.res.food + food_prod) / food_use))
    end
    state.res.ore = math.max(0, state.res.ore + ore_prod - active_fabs * ore_use)
    state.res.food = math.max(0, state.res.food + food_prod - active_fabs * food_use)
    state.res.credits += active_fabs * 4
    if active_fabs > 0 then
        add_log(string.format("Tick: +%d credits", active_fabs * 4))
    end
    if state.res.credits >= QUOTA and not state.victory then
        state.victory = true
        state.win_time = state.time
        gfx.emit(3.75, 1.5, 3.15, 72, 0.5, 0.9, 1.0, 2.0, 8.0, 0.22, 1.0)
        gfx.shock(3.75, 0.8, 3.15, 6.0, 0.7)
        gfx.tone(3.75, 1.5, 3.15, 660.0, 0.7, 0.55)
        if state.autoplay then
            test.pass(string.format("credits=%d buildings=%d time=%.1fs", state.res.credits, state.build_count, state.time))
        end
    end
end

-- Autopilot build order: 2 solar, 2 miner, 1 farm, 2 fabricators, then let the chain run.
local BUILD_ORDER = {
    { 1, 0, 0 }, { 1, 1, 0 }, { 2, 0, 1 }, { 2, 1, 1 },
    { 3, 0, 2 }, { 4, 0, 3 }, { 4, 1, 3 }, { 1, 2, 0 }, { 2, 2, 1 },
}

local function autopilot(dt)
    state.auto_timer = (state.auto_timer or 0.0) - dt
    if state.auto_timer > 0.0 then return end
    state.auto_timer = 0.2
    for _, b in ipairs(BUILD_ORDER) do
        local kind, x, z = b[1], b[2], b[3]
        local key = x .. "," .. z
        if not state.buildings[key] then
            if can_afford(BUILDINGS[kind].cost) then
                build(kind, x, z)
            end
            return
        end
    end
end

local function update_input(inp, dt)
    local num = input.number(inp)
    if num and num >= 1 and num <= 4 then
        state.build_mode = num
    end
    if input.pressed(inp, input.SECONDARY) then
        state.build_mode = nil
    end
    state.hover_x, state.hover_z = screen_to_cell(inp)
    if state.build_mode and input.pressed(inp, input.PRIMARY) then
        if state.hover_x then
            build(state.build_mode, state.hover_x, state.hover_z)
        end
    end
    if state.autoplay then
        autopilot(dt)
    end
end

local function update_visuals(dt)
    moonlite.set_camera(CAM.x, CAM.y, CAM.z, CAM.tx, 0.0, CAM.tz)
    moonlite.set_listener(3.75, 1.5, 3.15, 0.0, 0.0, -1.0)
    for i, b in ipairs(state.buildings_list) do
        b.pulse = (b.pulse or 0.0) + dt
        gfx.move(b.box, b.x * CELL + CELL * 0.5, BUILDINGS[b.kind].h * 0.5 + 0.05 + math.sin(b.pulse * 2.2) * 0.02,
                 b.z * CELL + CELL * 0.5, b.kind == 2 and b.pulse * 0.6 or 0.0)
        local def = BUILDINGS[b.kind]
        gfx.set_emissive(b.box, 0.4 + 0.2 * math.sin(b.pulse * 3.0 + i))
        if b.kind == 4 then
            gfx.light(b.x * CELL + CELL * 0.5, 1.8, b.z * CELL + CELL * 0.5, 5.5, def.color[1], def.color[2], def.color[3], 1.6)
        end
    end
    -- Hover/placement cursor.
    if state.hover_x and not state.victory then
        local col = state.build_mode and BUILDINGS[state.build_mode].color or { 0.75, 0.82, 0.92 }
        local key = state.hover_x .. "," .. state.hover_z
        local valid = state.build_mode and not state.buildings[key] and not blocked_cell(state.hover_x, state.hover_z)
        gfx.move(state.cursor, state.hover_x * CELL + CELL * 0.5, 0.24, state.hover_z * CELL + CELL * 0.5, 0.0)
        gfx.set_color(state.cursor, col[1], col[2], col[3], valid and 0.45 or 0.22)
    else
        gfx.park(state.cursor)
    end
    -- Floating dust motes for life.
    if math.floor(state.time * 3.0) ~= state.last_mote then
        state.last_mote = math.floor(state.time * 3.0)
        gfx.emit(math.random() * 7.5, 2.5 + math.random(), math.random() * 6.3, 1, 0.5, 0.65, 0.9, 0.2, 0.8, 0.08, 2.2)
    end
    gfx.light(3.75, 5.0, 3.0, 14.0, 0.45, 0.58, 0.9, 2.4)
    -- Beacon for quota status.
    gfx.set_emissive(state.beacon, state.victory and 1.0 or (0.35 + 0.25 * math.sin(state.time * 2.0)))
end

local function draw_ui(inp)
    ui.header("SIM - LUNAR OUTPOST",
              string.format("TICK %.1fs   BUILDINGS %d   TIME %.0fs", math.max(0.0, TICK - state.tick_phase), state.build_count, state.time))
    -- Resources panel.
    ui.panel(24, 62, 360, 168, 0.8)
    local res = state.res
    local rows = {
        { "ENERGY", string.format("%d", res.energy), 0.98, 0.82, 0.28 },
        { "ORE", string.format("%d", res.ore), 0.45, 0.7, 1.0 },
        { "FOOD", string.format("%d", res.food), 0.35, 0.9, 0.55 },
        { "CREDITS", string.format("%d / %d", res.credits, QUOTA), 0.75, 0.55, 1.0 },
    }
    for i, r in ipairs(rows) do
        local y = 76 + (i - 1) * 38
        ui.text(38, y, 0.95, r[1], r[3], r[4], r[5], 1.0)
        ui.text_right(350, y, 1.05, r[2], 0.92, 0.96, 1.0, 1.0)
    end
    ui.bar(38, 214, 330, 6, res.credits / QUOTA, 0.65, 0.5, 1.0)

    -- Build palette on the right.
    ui.panel(ui.W - 344, 62, 320, 330, 0.8)
    ui.text(ui.W - 330, 74, 0.95, "BUILD (1..4, then click a plot)", 0.85, 0.95, 1.0, 1.0)
    for i = 1, 4 do
        local def = BUILDINGS[i]
        local bx, by = ui.W - 330, 100 + (i - 1) * 70
        local active = state.build_mode == i
        local affordable = can_afford(def.cost)
        local clicked = ui.button(bx, by, 290, 58, string.format("%d  %s", i, def.name), {
            scale = 0.88, active = affordable,
            r = active and 0.2 or 0.10, g = active and 0.36 or 0.16, b = active and 0.5 or 0.24,
        })
        if clicked then
            state.build_mode = i
        end
        local cost_txt = {}
        for k, v in pairs(def.cost) do cost_txt[#cost_txt + 1] = string.format("%d %s", v, k) end
        ui.text(bx + 8, by + 36, 0.72, table.concat(cost_txt, " + ") .. "  |  " .. def.desc, 0.78, 0.88, 0.96, 1.0)
    end

    -- Event log.
    ui.panel(24, ui.H - 176, 520, 112, 0.65)
    for i, line in ipairs(state.log) do
        ui.text(38, ui.H - 164 + (i - 1) * 22, 0.82, line, 0.82, 0.9, 0.96, 1.0)
    end
    if state.victory then
        ui.center_panel("LAUNCH QUOTA REACHED", {
            string.format("Credits %d in %.1fs using %d buildings", res.credits, state.win_time, state.build_count),
            "Try adding upkeep, colonist counts or new building chains",
        })
    else
        ui.hint("1..4 choose building   LMB place on empty plot   RMB cancel   (autoplay=1 builds automatically)")
    end
end

function M.on_init()
    test.init("sim")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        res = { energy = 30, ore = 20, food = 10, credits = 0 },
        buildings = {},
        buildings_list = {},
        blocked = { { x = 4, z = 4 }, { x = 0, z = 4 } },
        build_count = 0,
        build_mode = nil,
        tick_phase = 0.0,
        victory = false,
        log = { "Outpost online. Solar -> Miner -> Farm -> Fabricator." },
    }
    test.started = true
    gfx.setup({
        clear = { 0.015, 0.02, 0.035 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.84, 0.9, 1.0 },
        dir_intensity = 1.3,
        exposure = 1.12,
        bloom = 0.5,
        ibl = 0.82,
    })
    -- Board tiles.
    for x = 0, GRID - 1 do
        for z = 0, GRID - 1 do
            local odd = (x + z) % 2 == 1
            gfx.box(x * CELL + CELL * 0.5, 0.06, z * CELL + CELL * 0.5, CELL - 0.08, 0.10, CELL - 0.08,
                    odd and 0.085 or 0.065, odd and 0.1 or 0.075, odd and 0.13 or 0.1, { emissive = 0.16, roughness = 0.7 })
        end
    end
    gfx.box(3.75, -0.25, 3.15, 10.5, 0.45, 10.5, 0.04, 0.05, 0.08, { emissive = 0.12, roughness = 0.8 })
    -- Blocked rock plots.
    for _, b in ipairs(state.blocked) do
        gfx.box(b.x * CELL + CELL * 0.5, 0.55, b.z * CELL + CELL * 0.5, 1.15, 1.0, 1.15, 0.1, 0.11, 0.14, { emissive = 0.2, roughness = 0.75 })
    end
    -- Perimeter posts + quota beacon.
    for _, p in ipairs({ { 0, 0 }, { 7.5, 0 }, { 0, 7.5 }, { 7.5, 7.5 } }) do
        gfx.box(p[1], 0.8, p[2], 0.4, 1.6, 0.4, 0.16, 0.2, 0.28, { emissive = 0.3, roughness = 0.5 })
        gfx.box(p[1], 1.7, p[2], 0.46, 0.16, 0.46, 0.45, 0.85, 1.0, { emissive = 0.95 })
    end
    state.beacon = gfx.box(3.75, 2.2, 8.4, 0.6, 1.6, 0.6, 0.5, 0.85, 1.0,
                           { emissive = 0.55, light = { 0.45, 0.75, 1.0, 2.4, 10.0 } })
    state.cursor = gfx.box(0, -50, 0, CELL * 0.9, 0.05, CELL * 0.9, 0.75, 0.85, 1.0, { emissive = 0.8, alpha = 0.35 })
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_input(inp, dt)
    if not state.victory then
        state.tick_phase += dt
        if state.tick_phase >= TICK then
            state.tick_phase -= TICK
            economy_tick()
        end
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(70.0) end
end

return M
