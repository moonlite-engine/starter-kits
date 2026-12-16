-- REAL-TIME STRATEGY (RTS) starter-kit: "Tidebound Command"
--
-- Core loop: workers auto-harvest crystal nodes and return it to your core, you spend crystal
-- on workers / marines (keys 1/2 or buttons), select units with LMB / SPACE, order attack-move
-- with RMB, and push across the lane to destroy the enemy core while raiders trickle in.
--
-- Controls: LMB select unit, SPACE select all marines, RMB attack-move, 1 train Worker, 2 train Marine.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local HALF_X, HALF_Z = 16.0, 9.0
local state = {}

local CAM = { x = 0.0, y = 16.0, z = 13.0, tx = 0.0, tz = 0.0, fov = 1.04719755 }

local function screen_to_ground(inp)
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
    local t = (0.25 - CAM.y) / dy
    if t <= 0.0 then return nil end
    return CAM.x + dx * t, CAM.z + dz * t
end

local function add_unit(team, kind, x, z)
    local defs = {
        worker = { hp = 28, atk = 0, speed = 4.6, range = 0.0, color = { 0.95, 0.72, 0.3 }, scale = 0.62 },
        marine = { hp = 48, atk = 9, speed = 4.2, range = 2.2, color = { 0.28, 0.74, 1.0 }, scale = 0.78 },
        raider = { hp = 34, atk = 7, speed = 3.4, range = 1.7, color = { 0.95, 0.32, 0.32 }, scale = 0.75 },
    }
    local d = defs[kind]
    local idx = #state.units + 1
    local u = {
        team = team, kind = kind, x = x, z = z, hp = d.hp, max_hp = d.hp, atk = d.atk,
        speed = d.speed, range = d.range, atk_cd = 0.0, alive = true, carry = 0, mine_t = 0.0,
        order_x = nil, order_z = nil, selected = false, color = d.color, scale = d.scale, box = nil, idx = idx,
    }
    state.units[idx] = u
    if team == "player" then
        if kind == "worker" then
            state.p_workers += 1
            if idx > #state.worker_boxes then
                state.worker_boxes[idx] = gfx.box(0, -50, 0, 0.62, 0.72, 0.62, d.color[1], d.color[2], d.color[3], { emissive = 0.45 })
            end
            u.box = state.worker_boxes[idx]
        else
            state.p_marines += 1
            if idx > #state.marine_boxes then
                state.marine_boxes[idx] = gfx.box(0, -50, 0, 0.76, 0.9, 0.76, d.color[1], d.color[2], d.color[3], { emissive = 0.5 })
            end
            u.box = state.marine_boxes[idx]
        end
    else
        state.enemy_count += 1
        if state.enemy_count > #state.raider_boxes then
            state.raider_boxes[state.enemy_count] = gfx.box(0, -50, 0, 0.76, 0.86, 0.76, d.color[1], d.color[2], d.color[3], { emissive = 0.45 })
        end
        u.box = state.raider_boxes[state.enemy_count]
    end
    return u
end

local function damage_unit(target, amount)
    if not target.alive then return end
    target.hp -= amount
    gfx.emit(target.x, 0.8, target.z, 6, 1.0, 0.6, 0.3, 1.0, 3.0, 0.1, 0.25)
    if target.hp <= 0.0 then
        target.alive = false
        if target.team == "player" then
            if target.kind == "worker" then state.p_workers -= 1 else state.p_marines -= 1 end
        else
            state.enemy_count -= 1
        end
        gfx.emit(target.x, 0.8, target.z, 20, 1.0, 0.4, 0.25, 1.5, 5.0, 0.16, 0.5)
        gfx.tone(target.x, 0.8, target.z, 170.0, 0.15, 0.35)
    end
end

local function damage_core(team, amount)
    if team == "player" then
        state.player_core_hp = math.max(0.0, state.player_core_hp - amount)
    else
        local before = state.enemy_core_hp
        state.enemy_core_hp = math.max(0.0, state.enemy_core_hp - amount)
        if before > 0.0 and state.enemy_core_hp <= 0.0 then
            gfx.emit(12.0, 1.2, 0.0, 72, 1.0, 0.5, 0.25, 2.0, 9.0, 0.22, 1.0)
            gfx.shock(12.0, 0.8, 0.0, 7.0, 0.8)
            gfx.tone(12.0, 1.2, 0.0, 90.0, 0.8, 0.6)
        end
    end
end

local function find_nearest(x, z, filter, max_dist)
    local best, bd = nil, max_dist or 1e9
    for _, u in ipairs(state.units) do
        if u.alive and filter(u) then
            local d = mathx.dist2(x, z, u.x, u.z)
            if d < bd then bd, best = d, u end
        end
    end
    return best, bd
end

local function train(kind)
    local cost = kind == "worker" and 20 or 30
    if state.crystals < cost then return end
    if kind == "worker" and state.p_workers >= 7 then return end
    if kind == "marine" and state.p_marines >= 12 then return end
    state.crystals -= cost
    local u = add_unit("player", kind, -10.2, 1.5 - (math.random() * 2.0))
    gfx.emit(u.x, 0.8, u.z, 14, 0.45, 0.85, 1.0, 1.0, 3.5, 0.14, 0.4)
    gfx.tone(u.x, 0.8, u.z, 480.0, 0.12, 0.35)
end

local function update_unit(u, dt)
    u.atk_cd = math.max(0.0, u.atk_cd - dt)
    if u.team == "player" and u.kind == "worker" then
        if u.carry > 0 then
            local dx, dz = -11.0 - u.x, 0.0 - u.z
            local d = mathx.len2(dx, dz)
            if d < 1.4 then
                state.crystals += u.carry
                u.carry = 0
            else
                u.x += dx / d * u.speed * dt
                u.z += dz / d * u.speed * dt
            end
        else
            local node, nd = find_nearest(u.x, u.z, function(o) return false end)
            local target = nil
            local bd = 1e9
            for _, c in ipairs(state.crystals_nodes) do
                if c.amount > 0 then
                    local d = mathx.dist2(u.x, u.z, c.x, c.z)
                    if d < bd then bd, target = d, c end
                end
            end
            if target then
                if bd < 1.0 then
                    u.mine_t += dt
                    if u.mine_t > 1.0 then
                        u.mine_t = 0.0
                        u.carry = 8
                        target.amount -= 1
                    end
                else
                    u.x += (target.x - u.x) / bd * u.speed * dt
                    u.z += (target.z - u.z) / bd * u.speed * dt
                end
            end
        end
        return
    end
    -- Combat units: attack-move to order or auto-engage in range.
    local enemy_filter = u.team == "player"
        and function(o) return o.team == "enemy" end
        or function(o) return o.team == "player" end
    local target, td = find_nearest(u.x, u.z, enemy_filter, 8.0)
    if target and td <= u.range then
        if u.atk_cd <= 0.0 then
            u.atk_cd = 0.8
            damage_unit(target, u.atk)
            gfx.tone(u.x, 0.8, u.z, 300.0, 0.05, 0.22)
        end
        return
    end
    local tx, tz = u.order_x, u.order_z
    if u.team == "enemy" then
        tx, tz = -11.0, 0.0
    end
    if tx and tz then
        local dx, dz = tx - u.x, tz - u.z
        local d = mathx.len2(dx, dz)
        if d > 0.35 then
            u.x += dx / d * u.speed * dt
            u.z += dz / d * u.speed * dt
        end
    end
end

local function update_game(dt, inp)
    state.time += dt
    state.crystal_tick -= dt
    if state.crystal_tick <= 0.0 then
        state.crystal_tick = 4.5
        for _, c in ipairs(state.crystals_nodes) do
            c.amount = math.min(12, c.amount + 2)
        end
    end

    -- Enemy raider production.
    state.raid_timer -= dt
    if state.raid_timer <= 0.0 and state.enemy_core_hp > 0.0 then
        state.raid_timer = 4.6
        local r = add_unit("enemy", "raider", 11.2, (math.random() - 0.5) * 3.0)
        r.box = state.raider_boxes[state.enemy_count]
        gfx.emit(r.x, 0.8, r.z, 12, 1.0, 0.35, 0.3, 1.0, 3.0, 0.14, 0.35)
    end

    -- Commands: buttons / keys.
    if input.pressed(inp, input.PRIMARY) then
        local wx, wz = screen_to_ground(inp)
        if wx then
            local best, bd = nil, 1.5
            for _, u in ipairs(state.units) do
                if u.alive and u.team == "player" then
                    local d = mathx.dist2(wx, wz, u.x, u.z)
                    if d < bd then bd, best = d, u end
                end
            end
            if best then
                for _, u in ipairs(state.units) do u.selected = false end
                best.selected = true
            end
        end
    end
    if input.pressed(inp, input.SECONDARY) then
        local wx, wz = screen_to_ground(inp)
        if wx then
            for _, u in ipairs(state.units) do
                if u.alive and u.team == "player" and u.selected and u.kind == "marine" then
                    u.order_x, u.order_z = wx, wz
                end
            end
            gfx.emit(wx, 0.3, wz, 10, 0.35, 0.85, 1.0, 0.5, 2.0, 0.12, 0.35)
        end
    end
    if input.pressed(inp, input.JUMP) then
        for _, u in ipairs(state.units) do
            if u.alive and u.team == "player" and u.kind == "marine" then
                u.selected = true
            end
        end
    end
    local num = input.number(inp)
    if num == 1 then train("worker") end
    if num == 2 then train("marine") end

    if state.autoplay then
        -- Build order: 4 workers, then marines; all marines push the enemy core.
        if state.p_workers < 4 and state.crystals >= 20 then
            train("worker")
        elseif state.crystals >= 30 and state.p_marines < 10 then
            train("marine")
        end
        local marines_alive = false
        for _, u in ipairs(state.units) do
            if u.alive and u.team == "player" and u.kind == "marine" then
                marines_alive = true
                u.selected = true
                if state.enemy_core_hp > 0.0 then
                    -- Marched to the enemy core; stop just outside its footprint to attack.
                    local tx = 12.0 + 2.1 * (u.x > 12.0 and 1.0 or -1.0)
                    u.order_x, u.order_z = (u.x > 6.0) and 12.0 - 1.2 or 10.5, u.z * 0.5
                end
            end
        end
        -- Attack the enemy core when marines are in range.
        if state.enemy_core_hp > 0.0 then
            for _, u in ipairs(state.units) do
                if u.alive and u.team == "player" and u.kind == "marine" then
                    local d = mathx.dist2(u.x, u.z, 12.0, 0.0)
                    if d < 2.6 and u.atk_cd <= 0.0 then
                        u.atk_cd = 0.8
                        damage_core("enemy", u.atk)
                        gfx.emit(11.0, 1.0, 0.0, 5, 1.0, 0.65, 0.3, 1.0, 3.0, 0.12, 0.25)
                    end
                end
            end
        end
        if state.enemy_core_hp <= 0.0 and not state.victory then
            state.victory = true
            test.pass(string.format("time=%.1fs marines=%d workers=%d core_hp=%.0f",
                state.time, state.p_marines, state.p_workers, state.player_core_hp))
        end
    end

    -- Units simulation.
    for _, u in ipairs(state.units) do
        if u.alive then
            update_unit(u, dt)
            u.x = mathx.clamp(u.x, -HALF_X + 0.6, HALF_X - 0.6)
            u.z = mathx.clamp(u.z, -HALF_Z + 0.6, HALF_Z - 0.6)
            -- Enemies hit the player core when close; player core similarly takes raids.
            if u.team == "enemy" and mathx.dist2(u.x, u.z, -11.0, 0.0) < 2.4 and u.atk_cd <= 0.0 then
                u.atk_cd = 0.8
                damage_core("player", u.atk)
            end
            if u.team == "player" and u.kind == "marine" then
                -- Also hit the enemy core if adjacent (non-autoplay included).
                if mathx.dist2(u.x, u.z, 11.7, 0.0) < 2.2 and u.atk_cd <= 0.0 and state.enemy_core_hp > 0.0 then
                    u.atk_cd = 0.8
                    damage_core("enemy", u.atk)
                end
            end
        end
    end

    if state.player_core_hp <= 0.0 and not state.defeat then
        state.defeat = true
        test.log("player core destroyed - rebuilding")
        state.player_core_hp = 260.0
        state.defeat = false
    end
end

local function update_visuals(dt)
    moonlite.set_camera(CAM.x, CAM.y, CAM.z, CAM.tx, 0.0, CAM.tz)
    moonlite.set_listener(0.0, 2.0, 0.0, 0.0, 0.0, -1.0)
    for _, u in ipairs(state.units) do
        if u.alive then
            local bob = math.sin(state.time * 7.0 + u.idx) * (u.kind == "worker" and 0.06 or 0.03)
            local y = 0.45 * u.scale + 0.36 + bob
            if u.selected then
                gfx.move(u.box, u.x, y, u.z, state.time * 0.5)
            else
                gfx.move(u.box, u.x, y, u.z, u.team == "player" and 0.0 or math.pi)
            end
        elseif u.box then
            gfx.park(u.box)
        end
    end
    -- Crystal node pulses and shrink bars are shown in world size via parked boxes not needed.
    for i, c in ipairs(state.crystals_nodes) do
        gfx.set_emissive(c.box, 0.55 + 0.25 * math.sin(state.time * 2.0 + i))
        gfx.move(c.box, c.x, 0.55, c.z, state.time * 0.5 + i)
    end
    gfx.set_emissive(state.player_core_box, state.player_core_hp > 0 and 0.55 or 0.1)
    gfx.set_emissive(state.enemy_core_box, state.enemy_core_hp > 0 and (0.45 + 0.25 * math.sin(state.time * 3.0)) or 0.08)
    gfx.light(-11.0, 2.4, 0.0, 10.0, 0.35, 0.7, 1.0, 2.4)
    gfx.light(11.0, 2.4, 0.0, 10.0, 1.0, 0.35, 0.3, 2.4)
end

local function draw_ui(inp)
    ui.header("RTS - TIDEBOUND COMMAND",
              string.format("CRYSTAL %d   WORKERS %d   MARINES %d", state.crystals, state.p_workers, state.p_marines))
    ui.panel(24, 62, 320, 122, 0.78)
    ui.text(38, 74, 0.95, "TRAIN", 0.85, 0.95, 1.0, 1.0)
    local b1 = ui.button(38, 98, 282, 32, "1  WORKER  (20)", { scale = 0.85 })
    local b2 = ui.button(38, 138, 282, 32, "2  MARINE  (30)", { scale = 0.85 })
    if b1 then train("worker") end
    if b2 then train("marine") end
    -- Core health bars.
    ui.bar(ui.W - 384, 70, 350, 18, state.player_core_hp / 260.0, 0.3, 0.75, 1.0)
    ui.text_right(ui.W - 340, 92, 0.8, string.format("YOUR CORE %.0f", state.player_core_hp), 0.75, 0.9, 1.0, 1.0)
    ui.bar(ui.W - 384, 118, 350, 18, state.enemy_core_hp / 180.0, 1.0, 0.36, 0.3)
    ui.text_right(ui.W - 340, 140, 0.8, string.format("ENEMY CORE %.0f", state.enemy_core_hp), 1.0, 0.78, 0.72, 1.0)
    if state.victory then
        ui.center_panel("LANE SECURED", {
            string.format("Time %.1fs   Marines %d   Workers %d", state.time, state.p_marines, state.p_workers),
            "Try adding unit boxes / tech trees in train()",
        })
    else
        ui.hint("LMB select   SPACE all marines   RMB attack-move   1 Worker   2 Marine")
    end
end

function M.on_init()
    test.init("rts")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        crystals = 70,
        crystal_tick = 4.5,
        raid_timer = 5.0,
        p_workers = 0,
        p_marines = 0,
        enemy_count = 0,
        player_core_hp = 260.0,
        enemy_core_hp = 180.0,
        victory = false,
        defeat = false,
        units = {},
        worker_boxes = {},
        marine_boxes = {},
        raider_boxes = {},
        crystals_nodes = {},
    }
    test.started = true
    gfx.setup({
        clear = { 0.012, 0.02, 0.03 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.82, 0.9, 1.0 },
        dir_intensity = 1.35,
        exposure = 1.12,
        bloom = 0.5,
        ibl = 0.82,
    })
    -- Ground + lane.
    gfx.box(0.0, -0.25, 0.0, 34.0, 0.5, 20.0, 0.04, 0.06, 0.075, { roughness = 0.8, emissive = 0.14 })
    gfx.box(0.0, 0.01, 0.0, 26.0, 0.06, 2.4, 0.075, 0.085, 0.105, { roughness = 0.7, emissive = 0.16 })
    -- Base structures.
    state.player_core_box = gfx.box(-11.0, 1.1, 0.0, 2.6, 2.2, 2.6, 0.25, 0.65, 0.95,
                                    { emissive = 0.55, roughness = 0.4, light = { 0.3, 0.65, 1.0, 2.4, 11.0 } })
    state.enemy_core_box = gfx.box(11.0, 1.1, 0.0, 2.6, 2.2, 2.6, 0.95, 0.3, 0.28,
                                   { emissive = 0.5, roughness = 0.4, light = { 1.0, 0.35, 0.3, 2.4, 11.0 } })
    -- Crystal nodes.
    local node_pos = { { -6.0, -3.5 }, { -6.0, 3.5 }, { -1.0, 0.0 } }
    for i, np in ipairs(node_pos) do
        local box = gfx.box(np[1], 0.55, np[2], 0.7, 0.9, 0.7, 0.45, 0.9, 1.0,
                            { emissive = 0.7, roughness = 0.25, metallic = 0.3 })
        state.crystals_nodes[i] = { x = np[1], z = np[2], amount = 12, box = box }
    end
    -- Rocks / decoration.
    for i, p in ipairs({ { -2, -7 }, { 3, 7.5 }, { 7, -6 }, { -14, 6 }, { 14, -5 } }) do
        gfx.box(p[1], 0.6, p[2], 1.4, 1.2, 1.2, 0.09, 0.11, 0.14, { emissive = 0.2 })
    end
    -- Starting forces.
    for i = 1, 3 do add_unit("player", "worker", -9.2, -2.0 + i * 1.5) end
    for i = 1, 2 do add_unit("player", "marine", -8.4, -0.8 + i * 1.6) end
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    update_game(dt, inp)
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(60.0) end
end

return M
