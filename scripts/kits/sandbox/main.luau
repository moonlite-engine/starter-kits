-- SANDBOX / SURVIVAL starter-kit: "Driftwood Atoll"
--
-- Core loop: gather wood, stone and berries from respawning nodes, craft a Stone Axe,
-- Campfire and Shelter (keys 1..3 or buttons), eat berries with E to keep hunger up, stay
-- near a fire at night to avoid cold damage, and survive two nights on the island.
--
-- Controls: WASD move, LMB harvest, E eat berries, 1 Axe, 2 Campfire, 3 Shelter.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local ARENA = 10.0
local CYCLE = 15.0
local DAY = 10.0
local state = {}

local RECIPES = {
    [1] = { id = "axe", name = "STONE AXE", cost = { wood = 3, stone = 2 }, once = true },
    [2] = { id = "campfire", name = "CAMPFIRE", cost = { wood = 4, stone = 2 }, once = true },
    [3] = { id = "shelter", name = "SHELTER", cost = { wood = 8, stone = 4 }, once = true },
}

local function add_log(msg)
    state.log[#state.log + 1] = msg
    if #state.log > 4 then table.remove(state.log, 1) end
end

local function can_afford(cost)
    for k, v in pairs(cost) do
        if state.inv[k] < v then return false end
    end
    return true
end

local function pay(cost)
    for k, v in pairs(cost) do
        state.inv[k] -= v
    end
end

local function craft(kind)
    local rec = RECIPES[kind]
    if not rec or state.crafted[rec.id] then return false end
    if not can_afford(rec.cost) then
        add_log("Not enough resources for " .. rec.name)
        return false
    end
    pay(rec.cost)
    state.crafted[rec.id] = true
    local p = state.player
    if rec.id == "axe" then
        state.harvest_yield = 3
        state.harvest_cd = 0.26
        add_log("Crafted Stone Axe (harvest +50%)")
    elseif rec.id == "campfire" then
        state.campfire = { x = p.x, z = p.z }
        state.campfire_box = gfx.box(p.x, 0.5, p.z, 1.1, 0.9, 1.1, 1.0, 0.55, 0.22, { emissive = 0.9, roughness = 0.4 })
        state.campfire_flame = gfx.box(p.x, 1.15, p.z, 0.5, 0.65, 0.5, 1.0, 0.78, 0.3, { emissive = 1.0 })
        add_log("Crafted Campfire - warmth radius 6.5")
    elseif rec.id == "shelter" then
        state.shelter_pos = { x = p.x + 1.8, z = p.z }
        state.shelter_box = gfx.box(p.x + 1.8, 0.9, p.z, 2.0, 1.8, 1.8, 0.42, 0.32, 0.22, { emissive = 0.32, roughness = 0.7 })
        state.shelter_roof = gfx.box(p.x + 1.8, 1.95, p.z, 2.6, 0.35, 2.3, 0.28, 0.42, 0.28, { emissive = 0.35 })
        add_log("Crafted Shelter - island home secured")
    end
    gfx.emit(p.x, 1.0, p.z, 26, 0.7, 0.9, 0.6, 1.0, 4.0, 0.16, 0.5)
    gfx.tone(p.x, 1.0, p.z, 560.0, 0.2, 0.4)
    return true
end

local function init_nodes()
    state.nodes = {}
    local defs = {
        { kind = "tree", x = -6.5, z = -5.0 }, { kind = "tree", x = -2.0, z = -7.0 },
        { kind = "tree", x = 5.5, z = -5.5 }, { kind = "tree", x = -7.5, z = 2.5 },
        { kind = "tree", x = 7.0, z = 5.5 }, { kind = "tree", x = 2.0, z = 6.8 },
        { kind = "rock", x = -3.5, z = -2.5 }, { kind = "rock", x = 4.5, z = 1.0 },
        { kind = "rock", x = -5.5, z = 6.5 }, { kind = "rock", x = 6.0, z = -1.5 },
        { kind = "bush", x = 0.0, z = 1.5 }, { kind = "bush", x = -4.5, z = 3.5 },
        { kind = "bush", x = 3.5, z = 5.0 }, { kind = "bush", x = -6.0, z = -1.0 },
    }
    for i, d in ipairs(defs) do
        local r, g, b = 0.15, 0.55, 0.28
        local sx, sy, sz = 0.8, 2.6, 0.8
        if d.kind == "rock" then r, g, b = 0.48, 0.5, 0.56; sx, sy, sz = 1.1, 1.1, 1.0
        elseif d.kind == "bush" then r, g, b = 0.3, 0.75, 0.35; sx, sy, sz = 0.9, 0.75, 0.9 end
        local box = gfx.box(d.x, sy * 0.5 + 0.05, d.z, sx, sy, sz, r, g, b, { emissive = 0.32, roughness = 0.7 })
        state.nodes[i] = { kind = d.kind, x = d.x, z = d.z, hp = 3, max_hp = 3, alive = true, respawn = 0.0, box = box, y = sy * 0.5 + 0.05 }
    end
end

local function harvest_hit()
    local p = state.player
    if p.attack_cd > 0.0 then return end
    p.attack_cd = state.harvest_cd
    p.swing = 0.16
    local best, bd = nil, 2.65
    for _, n in ipairs(state.nodes) do
        if n.alive then
            local d = mathx.dist2(p.x, p.z, n.x, n.z)
            if d < bd then bd, best = d, n end
        end
    end
    if not best then
        gfx.tone(p.x, 0.8, p.z, 200.0, 0.05, 0.16)
        return
    end
    best.hp -= 1
    local yield = state.harvest_yield
    local res = best.kind == "tree" and "wood" or (best.kind == "rock" and "stone" or "food")
    state.inv[res] += yield
    state.harvested += yield
    gfx.emit(best.x, 1.0, best.z, 10, 0.8, 0.85, 0.6, 1.0, 3.5, 0.13, 0.35)
    gfx.tone(best.x, 1.0, best.z, res == "rock" and 260.0 or 360.0, 0.08, 0.32)
    if best.hp <= 0 then
        best.alive = false
        best.respawn = 11.0
        gfx.park(best.box)
        gfx.emit(best.x, 0.8, best.z, 16, 0.6, 0.75, 0.45, 1.5, 4.0, 0.15, 0.45)
    end
end

local function eat()
    local p = state.player
    if state.inv.food <= 0 then
        add_log("No berries left - harvest bushes")
        return
    end
    if p.hunger >= p.max_hunger - 4.0 then return end
    state.inv.food -= 1
    p.hunger = math.min(p.max_hunger, p.hunger + 25.0)
    add_log("Ate berries (+25 hunger)")
    gfx.emit(p.x, 1.1, p.z, 12, 0.9, 0.45, 0.35, 1.0, 3.0, 0.12, 0.3)
    gfx.tone(p.x, 1.1, p.z, 620.0, 0.1, 0.3)
end

local function is_night()
    return (state.time % CYCLE) >= DAY
end

local function time_to_dawn()
    local t = state.time % CYCLE
    if t < DAY then return 0.0 end
    return CYCLE - t
end

local function is_warm(x, z)
    if state.campfire and mathx.dist2(x, z, state.campfire.x, state.campfire.z) < 6.5 then return true end
    if state.shelter_pos then
        if mathx.dist2(x, z, state.shelter_pos.x, state.shelter_pos.z) < 5.0 then return true end
    end
    return false
end

local function next_objective()
    if not state.crafted.axe then return "axe" end
    if not state.crafted.campfire then return "campfire" end
    if not state.crafted.shelter then return "shelter" end
    return nil
end

local function autopilot(dt)
    local p = state.player
    local move_x, move_z = 0.0, 0.0
    local attack, eat_req = false, false
    local night = is_night()

    -- Eat proactively.
    if p.hunger < 58.0 and state.inv.food > 0 then
        eat_req = true
    end

    -- Craft in order: campfire before night 1, then axe, then shelter.
    local obj = next_objective()
    if night and not state.crafted.campfire then
        obj = "campfire"
    end
    if obj and state.crafted["campfire"] == nil and not state.crafted.campfire and obj == "axe" then
        obj = "campfire" -- prioritize fire before first night
    end
    if obj then
        if can_afford(RECIPES[obj == "axe" and 1 or (obj == "campfire" and 2 or 3)].cost) then
            craft(obj == "axe" and 1 or (obj == "campfire" and 2 or 3))
        else
            -- Gather the missing resource type.
            local cost = RECIPES[obj == "axe" and 1 or (obj == "campfire" and 2 or 3)].cost
            local need_kind = "tree"
            if state.inv.wood >= (cost.wood or 0) and state.inv.stone < (cost.stone or 0) then need_kind = "rock" end
            local target, bd = nil, 1e9
            for _, n in ipairs(state.nodes) do
                if n.alive and n.kind == need_kind then
                    local d = mathx.dist2(p.x, p.z, n.x, n.z)
                    if d < bd then bd, target = d, n end
                end
            end
            if target then
                local dx, dz = target.x - p.x, target.z - p.z
                local lx, lz, l = mathx.norm2(dx, dz)
                if l > 2.1 then
                    move_x, move_z = lx, lz
                else
                    attack = p.attack_cd <= 0.0
                end
            end
        end
    end

    -- During night, return to the campfire and stay warm; also keep gathering if time remains.
    if night and state.campfire and not is_warm(p.x, p.z) then
        local dx, dz = state.campfire.x - p.x, state.campfire.z - p.z
        local lx, lz, l = mathx.norm2(dx, dz)
        if l > 1.6 then move_x, move_z = lx, lz end
        attack = false
    end
    -- Ensure berries stock for hunger spikes.
    if p.hunger < 70.0 and state.inv.food < 2 then
        local target, bd = nil, 1e9
        for _, n in ipairs(state.nodes) do
            if n.alive and n.kind == "bush" then
                local d = mathx.dist2(p.x, p.z, n.x, n.z)
                if d < bd then bd, target = d, n end
            end
        end
        if target then
            local lx, lz, l = mathx.norm2(target.x - p.x, target.z - p.z)
            if l > 2.1 then move_x, move_z = lx, lz else attack = true end
        end
    end
    return move_x, move_z, attack, eat_req
end

local function update_player(inp, dt)
    local p = state.player
    local mx, mz, attack, eat_req = 0.0, 0.0, false, false
    if state.autoplay then
        mx, mz, attack, eat_req = autopilot(dt)
    else
        mx, mz = input.axis_x(inp), -input.axis_y(inp)
        attack = input.down(inp, input.PRIMARY)
        eat_req = input.pressed(inp, input.INTERACT)
        local num = input.number(inp)
        if num and RECIPES[num] then craft(num) end
    end
    p.attack_cd = math.max(0.0, p.attack_cd - dt)
    p.dash_cd = math.max(0.0, p.dash_cd - dt)
    p.swing = math.max(0.0, p.swing - dt)
    if eat_req then eat() end

    local lx, lz, l = mathx.norm2(mx, mz)
    if l > 0.05 then
        p.x += lx * 5.4 * dt
        p.z += lz * 5.4 * dt
        p.yaw = mathx.yaw_to(0.0, 0.0, mx, mz)
    end
    p.x = mathx.clamp(p.x, -ARENA, ARENA)
    p.z = mathx.clamp(p.z, -ARENA, ARENA)
    if attack then harvest_hit() end

    -- Survival meters.
    local night = is_night()
    local hunger_rate = night and 1.9 or 1.15
    p.hunger = math.max(0.0, p.hunger - hunger_rate * dt)
    if p.hunger <= 0.0 then
        p.hp -= 5.0 * dt
    elseif not night and p.hunger > 45.0 then
        p.hp = math.min(p.max_hp, p.hp + 1.6 * dt)
    end
    if night and not is_warm(p.x, p.z) then
        p.hp -= 6.5 * dt
        if math.floor(state.time * 2.0) ~= state.last_cold_log then
            state.last_cold_log = math.floor(state.time * 2.0)
            add_log("COLD! Build a campfire or stand near fire")
        end
    end

    if p.hp <= 0.0 then
        -- Drift back ashore at dawn-minus; keep crafted structures for a friendly starter loop.
        p.hp = p.max_hp
        p.hunger = 75.0
        p.x, p.z = 0.0, 4.0
        state.deaths += 1
        add_log("Washed ashore by the tide...")
        gfx.tone(0.0, 1.0, 0.0, 110.0, 0.4, 0.5)
    end

    -- Win when two nights have passed with a shelter built.
    if not state.victory and state.time >= CYCLE * 2.0 and state.crafted.shelter then
        state.victory = true
        state.win_time = state.time
        gfx.emit(p.x, 1.2, p.z, 48, 0.5, 0.95, 0.75, 1.5, 6.0, 0.2, 0.9)
        gfx.tone(p.x, 1.2, p.z, 660.0, 0.7, 0.55)
        if state.autoplay then
            test.pass(string.format("time=%.1fs harvested=%d wood=%d stone=%d food=%d deaths=%d",
                state.time, state.harvested, state.inv.wood, state.inv.stone, state.inv.food, state.deaths))
        end
    end
end

local function update_world(dt)
    for _, n in ipairs(state.nodes) do
        if not n.alive then
            n.respawn -= dt
            if n.respawn <= 0.0 then
                n.alive = true
                n.hp = n.max_hp
                gfx.move(n.box, n.x, n.y, n.z, 0.0)
                gfx.emit(n.x, 0.8, n.z, 10, 0.4, 0.85, 0.45, 1.0, 3.0, 0.13, 0.35)
            end
        end
    end
end

local function update_visuals(dt)
    local p = state.player
    local night = is_night()
    -- Day/night palette blend.
    local t = state.time % CYCLE
    local dusk = 0.0
    if t > DAY - 1.5 and t < DAY then
        dusk = (t - (DAY - 1.5)) / 1.5
    elseif t >= DAY and t < DAY + 1.0 then
        dusk = 1.0
    elseif t >= DAY + 1.0 and t < CYCLE then
        dusk = 1.0 - (t - (DAY + 1.0)) / math.max(0.5, CYCLE - DAY - 1.0)
    end
    local dr, dg, db = mathx.lerp(1.0, 0.5, dusk), mathx.lerp(0.94, 0.58, dusk), mathx.lerp(0.85, 0.85, dusk)
    moonlite.set_dir_light(0.35, -1.0, 0.35, dr, dg, db, mathx.lerp(1.35, 0.6, dusk))
    moonlite.set_clear_color(mathx.lerp(0.02, 0.01, dusk), mathx.lerp(0.04, 0.02, dusk), mathx.lerp(0.06, 0.065, dusk), 1.0)

    local cam_x = mathx.clamp(p.x, -4.0, 4.0)
    local cam_z = mathx.clamp(p.z, -4.0, 4.0)
    gfx.cam_topdown(cam_x, cam_z - 1.0, 14.5, 7.5)
    moonlite.set_listener(p.x, 1.0, p.z, 0.0, 0.0, -1.0)

    gfx.move(p.box, p.x, 0.85, p.z, p.yaw)
    gfx.move(p.head, p.x, 1.55, p.z, p.yaw)
    local swing_ang = p.yaw + (p.swing > 0.0 and (-0.8 + (1.0 - p.swing / 0.16) * 1.6) or 0.5)
    gfx.move(p.tool, p.x + math.sin(swing_ang) * 1.1, 1.05, p.z + math.cos(swing_ang) * 1.1, swing_ang)

    if state.campfire_flame then
        gfx.move(state.campfire_flame, state.campfire.x, 1.15 + math.sin(state.time * 8.0) * 0.06, state.campfire.z, state.time * 2.0)
        gfx.set_emissive(state.campfire_flame, 0.8 + 0.25 * math.sin(state.time * 11.0))
        gfx.light(state.campfire.x, 1.8, state.campfire.z, 9.0, 1.0, 0.58, 0.25, 2.8)
    end
    -- Player lantern at night.
    gfx.light(p.x, 1.8, p.z, 8.0, 0.55, 0.75, 1.0, night and 2.0 or 1.2)
end

local function draw_ui(inp)
    local p = state.player
    local night = is_night()
    local phase_txt = night and string.format("NIGHT - dawn in %.1fs", time_to_dawn()) or "DAY"
    ui.header("SANDBOX - DRIFTWOOD ATOLL",
              string.format("DAY %d   %s", math.floor(state.time / CYCLE) + 1, phase_txt))
    -- Vitals.
    ui.bar(24, 62, 320, 18, p.hp / p.max_hp, 0.95, 0.36, 0.34)
    ui.text(28, 86, 0.82, string.format("HP %d/%d", math.max(0, math.floor(p.hp)), p.max_hp), 0.95, 0.9, 0.9, 1.0)
    ui.bar(24, 108, 320, 12, p.hunger / p.max_hunger, 0.95, 0.78, 0.32)
    ui.text(28, 126, 0.8, string.format("HUNGER %d", math.floor(p.hunger)), 0.95, 0.92, 0.78, 1.0)

    -- Inventory + recipes panel.
    ui.panel(24, 154, 380, 246, 0.78)
    ui.text(38, 166, 0.92, string.format("WOOD %d   STONE %d   BERRIES %d", state.inv.wood, state.inv.stone, state.inv.food), 0.9, 0.96, 1.0, 1.0)
    ui.text(38, 194, 0.85, "CRAFT (keys 1..3 or click)", 0.85, 0.95, 1.0, 1.0)
    for i = 1, 3 do
        local rec = RECIPES[i]
        local done = state.crafted[rec.id]
        local bx, by = 38, 218 + (i - 1) * 52
        local label = string.format("%d %s  (%d wood, %d stone)", i, rec.name, rec.cost.wood or 0, rec.cost.stone or 0)
        local clicked, hover = ui.button(bx, by, 352, 44, done and (rec.name .. " - BUILT") or label, {
            scale = 0.8, active = not done and can_afford(rec.cost),
            r = done and 0.08 or 0.1, g = done and 0.2 or 0.15, b = done and 0.14 or 0.24,
        })
        if clicked then craft(i) end
    end
    ui.text(38, 382, 0.78, state.crafted.shelter and "Objective: survive two nights (DONE)" or "Objective: craft Campfire + Shelter, survive 2 nights",
            0.85, 0.82, 0.55, 1.0)

    -- Event log.
    ui.panel(24, ui.H - 158, 520, 96, 0.65)
    for i, line in ipairs(state.log) do
        ui.text(38, ui.H - 146 + (i - 1) * 21, 0.8, line, 0.82, 0.9, 0.96, 1.0)
    end
    if state.victory then
        ui.center_panel("TWO NIGHTS SURVIVED", {
            string.format("Time %.1fs   Harvested %d   Deaths %d", state.win_time, state.harvested, state.deaths),
            "Add fishing, planting or day raids for a deeper survival loop",
        })
    else
        ui.hint("WASD move   LMB harvest nearest node   E eat berries   1 Axe   2 Campfire   3 Shelter")
    end
end

function M.on_init()
    test.init("sandbox")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        inv = { wood = 0, stone = 0, food = 2 },
        crafted = {},
        harvested = 0,
        deaths = 0,
        victory = false,
        harvest_yield = 2,
        harvest_cd = 0.34,
        nodes = {},
        log = { "Washed ashore at Driftwood Atoll." },
        player = { x = 0.0, z = 4.0, yaw = 0.0, hp = 100, max_hp = 100, hunger = 90, max_hunger = 100,
                   attack_cd = 0.0, dash_cd = 0.0, swing = 0.0 },
    }
    test.started = true
    gfx.setup({
        clear = { 0.02, 0.04, 0.06 },
        dir = { 0.35, -1.0, 0.35 },
        dir_color = { 1.0, 0.94, 0.85 },
        dir_intensity = 1.35,
        exposure = 1.12,
        bloom = 0.45,
        ibl = 0.85,
    })
    -- Island ground + ocean backdrop.
    gfx.box(0.0, -0.35, 0.0, 35.0, 0.5, 35.0, 0.03, 0.10, 0.16, { roughness = 0.4, emissive = 0.25 })
    gfx.box(0.0, -0.15, 0.0, 22.0, 0.35, 22.0, 0.18, 0.22, 0.12, { roughness = 0.85, emissive = 0.16 })
    gfx.box(0.0, -0.08, 0.0, 19.0, 0.25, 19.0, 0.22, 0.24, 0.13, { roughness = 0.85, emissive = 0.16 })
    for i, p in ipairs({ { -9, -8 }, { 9.5, 8 }, { -8, 9 }, { 10, -9 } }) do
        gfx.box(p[1], 0.4, p[2], 1.4, 0.9, 1.2, 0.16, 0.17, 0.15, { emissive = 0.25, roughness = 0.8 })
    end
    local pl = state.player
    pl.box = gfx.box(pl.x, 0.85, pl.z, 0.75, 1.4, 0.75, 0.3, 0.68, 0.95, { emissive = 0.45, roughness = 0.4 })
    pl.head = gfx.box(pl.x, 1.55, pl.z, 0.4, 0.36, 0.4, 0.85, 0.93, 1.0, { emissive = 0.8 })
    pl.tool = gfx.box(pl.x, 1.05, pl.z, 0.14, 0.14, 1.4, 0.9, 0.95, 1.0, { emissive = 0.9 })
    init_nodes()
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_world(dt)
    update_player(inp, dt)
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(60.0) end
end

return M
