-- TURN-BASED STRATEGY / 4X (TBS) starter-kit: "Iron Tactics"
--
-- Core loop: a 7x5 grid skirmish with 3 player units vs 3 enemies. Each unit may move once and
-- attack once per turn. Walls block movement and grant cover (-3 damage) to adjacent units.
-- Click units/cells or let the built-in autoplay play the full skirmish.
--
-- Controls: LMB select / move / attack, SPACE end turn, TAB restart.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local GW, GH = 7, 5
local CELL = 1.25
local WALLS = { { x = 3, z = 1 }, { x = 3, z = 3 } }
local state = {}

local CAM = { x = 4.375, y = 12.0, z = 10.5, tx = 4.375, tz = 3.125, fov = 1.04719755 }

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
    if cx < 0 or cx >= GW or cz < 0 or cz >= GH then return nil end
    return cx, cz
end

local function cell_wall(x, z)
    for _, w in ipairs(WALLS) do
        if w.x == x and w.z == z then return true end
    end
    return false
end

local function unit_at(x, z)
    for i, u in ipairs(state.units) do
        if u.alive and u.x == x and u.z == z then return i, u end
    end
    return nil
end

local function cover_at(x, z)
    local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    for _, d in ipairs(dirs) do
        if cell_wall(x + d[1], z + d[2]) then return true end
    end
    return false
end

local function new_unit(team, name, cls, x, z, hp, atk, range, move, color)
    return { team = team, name = name, cls = cls, x = x, z = z, hp = hp, max_hp = hp,
             atk = atk, range = range, move = move, color = color, alive = true,
             moved = false, attacked = false, box = nil, head = nil }
end

local function setup_battle()
    state.units = {}
    local function add(team, ...)
        local u = new_unit(team, ...)
        local idx = #state.units + 1
        state.units[idx] = u
        local team_i = 0
        for _, o in ipairs(state.units) do
            if o.team == team then team_i += 1 end
        end
        if team == "player" then
            u.box = state.p_boxes[team_i]
            u.head = state.p_heads[team_i]
        else
            u.box = state.e_boxes[team_i]
            u.head = state.e_heads[team_i]
        end
    end
    add("player", "KNIGHT", "Knight", 1, 2, 52, 14, 1, 3, { 0.3, 0.7, 1.0 })
    add("player", "ARCHER", "Archer", 0, 1, 32, 11, 4, 2, { 0.35, 0.95, 0.75 })
    add("player", "SCOUT", "Scout", 1, 0, 34, 9, 1, 4, { 0.95, 0.82, 0.35 })
    add("enemy", "BRUTE A", "Brute", 5, 1, 36, 10, 1, 2, { 0.95, 0.35, 0.32 })
    add("enemy", "BRUTE B", "Brute", 5, 3, 36, 10, 1, 2, { 0.95, 0.35, 0.32 })
    add("enemy", "SPITTER", "Spitter", 6, 2, 24, 8, 3, 2, { 0.85, 0.4, 0.9 })
    state.selected = nil
    state.reachable = {}
    state.turn = "player"
    state.round = 1
    state.pending_enemy = 0
    state.enemy_timer = 0.0
    state.log = { "Turn 1 - Player phase" }
    state.victory = false
    state.defeat = false
end

local function log_line(msg)
    state.log[#state.log + 1] = msg
    if #state.log > 4 then table.remove(state.log, 1) end
end

local function compute_reachable(u)
    local result = {}
    if not u or u.moved or not u.alive then return result end
    local dist = {}
    local queue = { { u.x, u.z } }
    dist[u.x .. "," .. u.z] = 0
    local head = 1
    while head <= #queue do
        local cur = queue[head]
        head += 1
        local d = dist[cur[1] .. "," .. cur[2]]
        if d > 0 then
            result[cur[1] .. "," .. cur[2]] = true
        end
        if d < u.move then
            for _, step in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                local nx, nz = cur[1] + step[1], cur[2] + step[2]
                local key = nx .. "," .. nz
                if nx >= 0 and nx < GW and nz >= 0 and nz < GH and not cell_wall(nx, nz)
                    and not unit_at(nx, nz) and dist[key] == nil then
                    dist[key] = d + 1
                    queue[#queue + 1] = { nx, nz }
                end
            end
        end
    end
    return result
end

local function select_unit(index)
    state.selected = index
    local u = state.units[index]
    state.reachable = compute_reachable(u)
end

local function living_enemies()
    local list = {}
    for i, u in ipairs(state.units) do
        if u.alive and u.team == "enemy" then list[#list + 1] = { idx = i, u = u } end
    end
    return list
end

local function living_players()
    local list = {}
    for i, u in ipairs(state.units) do
        if u.alive and u.team == "player" then list[#list + 1] = { idx = i, u = u } end
    end
    return list
end

local function do_attack(attacker, target)
    if attacker.attacked then return end
    attacker.attacked = true
    local dmg = attacker.atk + math.random(0, 2)
    if cover_at(target.x, target.z) then dmg -= 3 end
    dmg = math.max(1, math.floor(dmg))
    target.hp = math.max(0, target.hp - dmg)
    log_line(string.format("%s hits %s for %d%s", attacker.name, target.name, dmg, cover_at(target.x, target.z) and " (cover)" or ""))
    gfx.emit(target.x * CELL + CELL * 0.5, 0.8, target.z * CELL + CELL * 0.5, 14, 1.0, 0.65, 0.35, 1.0, 4.0, 0.14, 0.35)
    gfx.tone(0.0, 1.0, 0.0, 320.0, 0.1, 0.35)
    if target.hp <= 0 then
        target.alive = false
        log_line(target.name .. " is down!")
        gfx.emit(target.x * CELL + CELL * 0.5, 0.8, target.z * CELL + CELL * 0.5, 26, 1.0, 0.5, 0.3, 1.5, 5.0, 0.18, 0.6)
    end
end

local function move_unit(u, tx, tz)
    u.x, u.z = tx, tz
    u.moved = true
    state.reachable = {}
    gfx.emit(tx * CELL + CELL * 0.5, 0.5, tz * CELL + CELL * 0.5, 8, 0.5, 0.85, 1.0, 0.5, 2.5, 0.12, 0.3)
end

local function next_available_player()
    for i, u in ipairs(state.units) do
        if u.alive and u.team == "player" and (not u.moved or not u.attacked) then
            return i
        end
    end
    return nil
end

local function end_player_turn()
    state.selected = nil
    state.reachable = {}
    state.turn = "enemy"
    state.pending_enemy = 1
    state.enemy_timer = 0.35
    log_line("Enemy phase")
end

local function start_player_turn()
    state.round += 1
    for _, u in ipairs(state.units) do
        u.moved = false
        u.attacked = false
    end
    state.turn = "player"
    local idx = next_available_player()
    if idx then select_unit(idx) end
    log_line(string.format("Turn %d - Player phase", state.round))
end

local function check_result()
    if #living_enemies() == 0 and not state.victory then
        state.victory = true
        state.win_round = state.round
        if state.autoplay then
            local alive = #living_players()
            test.pass(string.format("rounds=%d survivors=%d time=%.1fs", state.round, alive, state.time))
        end
    elseif #living_players() == 0 and not state.defeat then
        state.defeat = true
        log_line("Party wiped - resetting skirmish")
        setup_battle()
    end
end

local function enemy_step()
    local enemies = living_enemies()
    local idx = state.pending_enemy
    if idx > #enemies then
        start_player_turn()
        return
    end
    local e = enemies[idx].u
    local players = living_players()
    if #players == 0 then return end
    -- Attack if a target is already in range, else move toward the nearest player then attack.
    local function best_target()
        local best, bd = nil, 1e9
        for _, p in ipairs(players) do
            local d = math.abs(p.u.x - e.x) + math.abs(p.u.z - e.z)
            if d < bd then bd, best = d, p.u end
        end
        return best, bd
    end
    local target = best_target()
    if target and (math.abs(target.x - e.x) + math.abs(target.z - e.z)) <= e.range and not e.attacked then
        do_attack(e, target)
    else
        local reach = compute_reachable(e)
        local best_cell, best_score = nil, 1e9
        for key in pairs(reach) do
            local xs, zs = string.match(key, "(%-?%d+),(%-?%d+)")
            local cx, cz = tonumber(xs), tonumber(zs)
            for _, p in ipairs(players) do
                local d = math.abs(p.u.x - cx) + math.abs(p.u.z - cz)
                if d < best_score then best_score, best_cell = d, { cx, cz } end
            end
        end
        if best_cell then
            move_unit(e, best_cell[1], best_cell[2])
        end
        local t2 = best_target()
        if t2 and (math.abs(t2.x - e.x) + math.abs(t2.z - e.z)) <= e.range then
            do_attack(e, t2)
        end
    end
    state.pending_enemy += 1
    state.enemy_timer = 0.35
    check_result()
end

local function autopilot_player_turn()
    for _, entry in ipairs(living_players()) do
        local u = entry.u
        if u.alive and (not u.moved or not u.attacked) then
            local enemies = living_enemies()
            if #enemies == 0 then break end
            -- Pick the lowest-health reachable enemy.
            local function pick_target()
                local best, bd = nil, 1e9
                for _, e in ipairs(enemies) do
                    local d = math.abs(e.u.x - u.x) + math.abs(e.u.z - u.z)
                    if d <= u.range and (d < bd or e.u.hp < (best and best.hp or 1e9)) then
                        bd, best = d, e.u
                    end
                end
                return best
            end
            local target = pick_target()
            if not target and not u.moved then
                local reach = compute_reachable(u)
                local best_key, best_score = nil, 1e9
                for key in pairs(reach) do
                    local xs, zs = string.match(key, "(%-?%d+),(%-?%d+)")
                    local cx, cz = tonumber(xs), tonumber(zs)
                    for _, e in ipairs(enemies) do
                        local d = math.abs(e.u.x - cx) + math.abs(e.u.z - cz)
                        local score = d + e.u.hp * 0.02
                        if score < best_score then best_score, best_key = score, { cx, cz } end
                    end
                end
                if best_key then
                    move_unit(u, best_key[1], best_key[2])
                    select_unit(entry.idx)
                end
                target = pick_target()
            end
            if target and not u.attacked then
                do_attack(u, target)
            end
        end
    end
    check_result()
    if not state.victory then
        end_player_turn()
    end
end

local function update_input(inp, dt)
    if state.victory then
        if input.pressed(inp, input.UI) then
            setup_battle()
        end
        return
    end
    if state.turn == "enemy" then
        state.enemy_timer -= dt
        if state.enemy_timer <= 0.0 then
            state.enemy_timer = 0.35
            enemy_step()
        end
        return
    end
    if state.autoplay then
        autopilot_player_turn()
        return
    end
    if input.pressed(inp, input.JUMP) then
        end_player_turn()
        return
    end
    if input.pressed(inp, input.PRIMARY) then
        local cx, cz = screen_to_cell(inp)
        if cx then
            local idx, clicked = unit_at(cx, cz)
            if idx and clicked.team == "player" then
                select_unit(idx)
            elseif state.selected then
                local sel = state.units[state.selected]
                if not sel or not sel.alive then
                    state.selected = nil
                elseif state.reachable[cx .. "," .. cz] then
                    move_unit(sel, cx, cz)
                    if not sel.attacked then
                        -- allow immediate attack after move
                    elseif sel.attacked then
                        local next_i = next_available_player()
                        if next_i then select_unit(next_i) else state.selected = nil end
                    end
                elseif idx and clicked.team == "enemy" and not sel.attacked then
                    local dist = math.abs(sel.x - cx) + math.abs(sel.z - cz)
                    if dist <= sel.range then
                        do_attack(sel, clicked)
                        check_result()
                        local next_i = next_available_player()
                        if next_i then select_unit(next_i) else state.selected = nil end
                    end
                end
            end
        end
    end
end

local function update_visuals(dt)
    moonlite.set_camera(CAM.x, CAM.y, CAM.z, CAM.tx, 0.0, CAM.tz)
    moonlite.set_listener(4.0, 1.5, 3.0, 0.0, 0.0, -1.0)
    for _, u in ipairs(state.units) do
        local wx, wz = u.x * CELL + CELL * 0.5, u.z * CELL + CELL * 0.5
        if u.alive then
            local bob = math.sin(state.time * 3.0 + u.x + u.z) * 0.04
            if u.box then
                gfx.move(u.box, wx, 0.72 + bob, wz, u.team == "player" and 0.0 or math.pi)
                gfx.move(u.head, wx, 1.42 + bob, wz, state.time * 0.8)
            end
        else
            if u.box then
                gfx.park(u.box)
                gfx.park(u.head)
            end
        end
    end
    -- Reachable / hover highlights + selected ring.
    for i = 1, #state.highlights do
        local hb = state.highlights[i]
        if i == 1 and state.selected and state.units[state.selected] and state.units[state.selected].alive then
            local u = state.units[state.selected]
            gfx.move(hb, u.x * CELL + CELL * 0.5, 0.22, u.z * CELL + CELL * 0.5, 0.0)
        else
            gfx.park(hb)
        end
    end
    local hi = 2
    if state.turn == "player" and not state.victory then
        for key in pairs(state.reachable) do
            if hi > #state.highlights then break end
            local xs, zs = string.match(key, "(%-?%d+),(%-?%d+)")
            local cx, cz = tonumber(xs), tonumber(zs)
            gfx.move(state.highlights[hi], cx * CELL + CELL * 0.5, 0.22, cz * CELL + CELL * 0.5, 0.0)
            hi += 1
        end
    end
    -- Hover cursor.
    if state.hover_x then
        gfx.move(state.cursor, state.hover_x * CELL + CELL * 0.5, 0.24, state.hover_z * CELL + CELL * 0.5, 0.0)
    else
        gfx.park(state.cursor)
    end
    gfx.light(4.375, 4.5, 4.0, 13.0, 0.55, 0.68, 1.0, 2.4)
    for i, w in ipairs(state.wall_boxes) do
        gfx.set_emissive(w, 0.22 + 0.08 * math.sin(state.time * 1.5 + i))
    end
end

local function draw_ui(inp)
    ui.header("TBS - IRON TACTICS",
              string.format("TURN %d   %s PHASE", state.round, string.upper(state.turn)))
    -- Unit roster panels.
    ui.panel(24, 62, 310, 250, 0.78)
    ui.text(38, 74, 0.95, "YOUR SQUAD", 0.75, 0.95, 1.0, 1.0)
    local y = 102
    local pi = 0
    for _, u in ipairs(state.units) do
        if u.team == "player" then
            local col = u.alive and { 0.9, 0.95, 1.0 } or { 0.4, 0.44, 0.5 }
            ui.text(38, y, 0.88, string.format("%s  %s  HP %d/%d", u.name, u.cls, math.max(0, u.hp), u.max_hp), col[1], col[2], col[3], 1.0)
            ui.bar(38, y + 18, 250, 10, u.hp / u.max_hp, 0.3, 0.8, 1.0)
            ui.text(298, y + 16, 0.75, string.format("M%d A%d", u.moved and 0 or 1, u.attacked and 0 or 1), 0.75, 0.85, 0.95, 1.0)
            y += 62
            pi += 1
        end
    end
    ui.panel(ui.W - 334, 62, 310, 220, 0.78)
    ui.text(ui.W - 320, 74, 0.95, "ENEMY FORCES", 1.0, 0.75, 0.72, 1.0)
    y = 102
    for _, u in ipairs(state.units) do
        if u.team == "enemy" then
            if u.alive then
                ui.text(ui.W - 320, y, 0.86, string.format("%s  HP %d/%d", u.name, math.max(0, u.hp), u.max_hp), 1.0, 0.82, 0.78, 1.0)
                ui.bar(ui.W - 320, y + 18, 260, 10, u.hp / u.max_hp, 1.0, 0.38, 0.32)
            else
                ui.text(ui.W - 320, y, 0.82, u.name .. " (down)", 0.42, 0.46, 0.52, 1.0)
            end
            y += 52
        end
    end
    -- Log + end turn button.
    ui.panel(24, ui.H - 186, 560, 120, 0.68)
    for i, line in ipairs(state.log) do
        ui.text(38, ui.H - 172 + (i - 1) * 24, 0.86, line, 0.82, 0.9, 0.96, 1.0)
    end
    if state.turn == "player" and not state.victory and not state.autoplay then
        if ui.button(ui.W - 230, ui.H - 138, 190, 46, "END TURN (SPACE)", { scale = 0.82 }) then
            end_player_turn()
        end
    end
    if state.victory then
        ui.center_panel("SKIRMISH WON", {
            string.format("Cleared in %d rounds (%.1fs)", state.win_round or state.round, state.time),
            "Walls block movement and reduce adjacent incoming damage by 3",
            "TAB / SPACE to restart",
        })
    elseif state.defeat then
        ui.center_panel("DEFEAT", { "The squad regroups..." })
    else
        ui.hint("LMB select / move / attack   SPACE end turn   TAB restart   (autoplay=1 plays the skirmish)")
    end
end

function M.on_init()
    test.init("tbs")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        units = {},
        highlights = {},
        p_boxes = {}, p_heads = {}, e_boxes = {}, e_heads = {},
    }
    test.started = true
    gfx.setup({
        clear = { 0.015, 0.02, 0.035 },
        dir = { 0.3, -1.0, 0.35 },
        dir_color = { 0.85, 0.9, 1.0 },
        dir_intensity = 1.3,
        exposure = 1.12,
        bloom = 0.45,
        ibl = 0.82,
    })
    -- Board tiles + walls.
    for x = 0, GW - 1 do
        for z = 0, GH - 1 do
            local odd = (x + z) % 2 == 1
            local r, g, b = odd and 0.075 or 0.06, odd and 0.085 or 0.07, odd and 0.12 or 0.10
            gfx.box(x * CELL + CELL * 0.5, 0.06, z * CELL + CELL * 0.5, CELL - 0.06, 0.10, CELL - 0.06, r, g, b, { emissive = 0.16, roughness = 0.7 })
        end
    end
    gfx.box(4.375, -0.25, 3.125, 11.5, 0.45, 8.5, 0.04, 0.05, 0.08, { emissive = 0.12, roughness = 0.8 })
    state.wall_boxes = {}
    for i, w in ipairs(WALLS) do
        state.wall_boxes[i] = gfx.box(w.x * CELL + CELL * 0.5, 0.6, w.z * CELL + CELL * 0.5,
                                     CELL * 0.95, 1.2, CELL * 0.95, 0.16, 0.19, 0.26, { emissive = 0.22, roughness = 0.6 })
    end
    -- Unit pools (3 per side).
    local p_cols = { { 0.3, 0.7, 1.0 }, { 0.35, 0.95, 0.75 }, { 0.95, 0.82, 0.35 } }
    local e_cols = { { 0.95, 0.35, 0.32 }, { 0.95, 0.35, 0.32 }, { 0.85, 0.4, 0.9 } }
    for i = 1, 3 do
        state.p_boxes[i] = gfx.box(0, -50, 0, 0.72, 0.95, 0.72, p_cols[i][1], p_cols[i][2], p_cols[i][3], { emissive = 0.45 })
        state.p_heads[i] = gfx.box(0, -50, 0, 0.42, 0.34, 0.42, 0.9, 0.96, 1.0, { emissive = 0.75 })
        state.e_boxes[i] = gfx.box(0, -50, 0, 0.72, 0.95, 0.72, e_cols[i][1], e_cols[i][2], e_cols[i][3], { emissive = 0.45 })
        state.e_heads[i] = gfx.box(0, -50, 0, 0.42, 0.34, 0.42, 1.0, 0.86, 0.82, { emissive = 0.75 })
    end
    -- Highlights (selected + reachable cells) and hover cursor.
    state.highlights[1] = gfx.box(0, -50, 0, CELL * 0.9, 0.05, CELL * 0.9, 1.0, 0.85, 0.35, { emissive = 0.9, alpha = 0.55 })
    for i = 2, 24 do
        state.highlights[i] = gfx.box(0, -50, 0, CELL * 0.82, 0.05, CELL * 0.82, 0.35, 0.8, 1.0, { emissive = 0.8, alpha = 0.32 })
    end
    state.cursor = gfx.box(0, -50, 0, CELL * 0.96, 0.05, CELL * 0.96, 0.95, 0.98, 1.0, { emissive = 0.8, alpha = 0.20 })
    setup_battle()
    local idx = next_available_player()
    if idx then select_unit(idx) end
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_input(inp, dt)
    -- Track hovered cell for the cursor tile.
    state.hover_x, state.hover_z = nil, nil
    if not state.autoplay and state.turn == "player" and not state.victory then
        state.hover_x, state.hover_z = screen_to_cell(inp)
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(55.0) end
end

return M
