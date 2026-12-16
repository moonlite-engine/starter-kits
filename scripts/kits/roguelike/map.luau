-- EMBERDEEP procedural map generation.
--
-- Each depth is a small grid of rooms (5x4 cells). A random walk lays a main path
-- start -> combat -> combat -> boss, side rooms branch off the path, and doors exist between
-- orthogonally adjacent rooms. The boss room is guaranteed to have a single entrance.

local Map = {}

local GW, GH = 5, 4

Map.GW, Map.GH = GW, GH

Map.DIRS = {
    { name = "n", dx = 0, dy = -1 },
    { name = "e", dx = 1, dy = 0 },
    { name = "s", dx = 0, dy = 1 },
    { name = "w", dx = -1, dy = 0 },
}
Map.OPPOSITE = { n = "s", e = "w", s = "n", w = "e" }

local function key_of(gx, gy)
    return gx + gy * GW
end

Map.key_of = key_of

local function inside(gx, gy)
    return gx >= 0 and gx < GW and gy >= 0 and gy < GH
end

local function dir_between(a, b)
    for _, d in ipairs(Map.DIRS) do
        if a.gx + d.dx == b.gx and a.gy + d.dy == b.gy then
            return d.name
        end
    end
    return nil
end

Map.dir_between = dir_between

-- Builds one depth. `rnd(n)` must return an integer in [1, n].
function Map.generate(rnd, depth, pattern_pick)
    for _attempt = 1, 64 do
        local rooms, list = {}, {}
        local function add(gx, gy, rtype)
            local r = {
                key = key_of(gx, gy), gx = gx, gy = gy, type = rtype,
                doors = {}, neighbors = {}, cleared = false, visited = false,
                dist = 0, to_boss = nil, pattern = "open", hazards = {},
            }
            rooms[r.key] = r
            list[#list + 1] = r
            return r
        end

        local edges = {}
        local start = add(1 + rnd(3), 1 + rnd(2), "start")
        local path = { start }
        local ok = true
        for _ = 1, 2 do
            local cur = path[#path]
            local options = {}
            for _, d in ipairs(Map.DIRS) do
                local nx, ny = cur.gx + d.dx, cur.gy + d.dy
                if inside(nx, ny) and not rooms[key_of(nx, ny)] then
                    options[#options + 1] = { nx, ny }
                end
            end
            if #options == 0 then
                ok = false
                break
            end
            local pick = options[rnd(#options)]
            local cell = add(pick[1], pick[2], "combat")
            path[#path + 1] = cell
            edges[#edges + 1] = { cur, cell }
        end
        if not ok then
            continue
        end

        local last = path[#path]
        local boss_options = {}
        for _, d in ipairs(Map.DIRS) do
            local nx, ny = last.gx + d.dx, last.gy + d.dy
            if inside(nx, ny) and not rooms[key_of(nx, ny)] then
                boss_options[#boss_options + 1] = { nx, ny }
            end
        end
        if #boss_options == 0 then
            continue
        end
        local bp = boss_options[rnd(#boss_options)]
        local boss = add(bp[1], bp[2], "boss")
        path[#path + 1] = boss
        edges[#edges + 1] = { last, boss }

        -- Side rooms: never adjacent to the boss cell so the boss keeps a single entrance.
        local function near_boss(gx, gy)
            return math.abs(gx - boss.gx) + math.abs(gy - boss.gy) <= 1
        end
        local side_cells = {}
        local want_sides = 3 + rnd(2)
        for i = 1, want_sides do
            local anchor = path[1 + ((i - 1) % 3)]
            local options = {}
            for _, d in ipairs(Map.DIRS) do
                local nx, ny = anchor.gx + d.dx, anchor.gy + d.dy
                if inside(nx, ny) and not rooms[key_of(nx, ny)] and not near_boss(nx, ny) then
                    options[#options + 1] = { nx, ny }
                end
            end
            if #options > 0 then
                local pick = options[rnd(#options)]
                side_cells[#side_cells + 1] = pick
                local cell = add(pick[1], pick[2], "combat")
                edges[#edges + 1] = { anchor, cell }
            end
        end

        -- Type assignment: guaranteed special rooms first, then fill.
        local bag = { "treasure", "rest", "shop", "elite", "combat" }
        for i = #bag, 2, -1 do
            local j = rnd(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        local sides = {}
        for _, r in ipairs(list) do
            if r ~= start and r ~= boss and r.type == "combat" and not (r == path[2] or r == path[3]) then
                sides[#sides + 1] = r
            end
        end
        for i, r in ipairs(sides) do
            r.type = bag[i] or "combat"
        end
        -- Depth 1 stays gentle: no elite room on the very first floor.
        if depth == 1 then
            for _, r in ipairs(sides) do
                if r.type == "elite" then
                    r.type = "combat"
                end
            end
        end

        -- Doors follow the generation tree (path + side branches): the boss keeps a single
        -- entrance and there are no accidental shortcuts past the combat rooms.
        for _, edge in ipairs(edges) do
            local a, b = edge[1], edge[2]
            local d = dir_between(a, b)
            if d then
                local od = Map.OPPOSITE[d]
                a.doors[d] = b
                a.neighbors[d] = b
                b.doors[od] = a
                b.neighbors[od] = a
            end
        end

        -- BFS distance from start (for the minimap) and from the boss (for the autopilot).
        local function bfs(source, field, prev_field)
            for _, r in ipairs(list) do
                r[field] = 1e9
            end
            source[field] = 0
            local queue = { source }
            local head = 1
            while head <= #queue do
                local cur = queue[head]
                head += 1
                for _, d in ipairs(Map.DIRS) do
                    local nb = cur.neighbors[d.name]
                    if nb and nb[field] > cur[field] + 1 then
                        nb[field] = cur[field] + 1
                        if prev_field then
                            nb[prev_field] = cur
                        end
                        queue[#queue + 1] = nb
                    end
                end
            end
        end
        bfs(start, "dist")
        bfs(boss, "boss_dist", "to_boss")

        for _, r in ipairs(list) do
            r.pattern = pattern_pick(r)
        end
        start.pattern = "open"
        boss.pattern = "open"
        start.cleared = true
        start.visited = true

        local minx, maxx, miny, maxy = 99, -99, 99, -99
        for _, r in ipairs(list) do
            minx = math.min(minx, r.gx)
            maxx = math.max(maxx, r.gx)
            miny = math.min(miny, r.gy)
            maxy = math.max(maxy, r.gy)
        end

        return {
            rooms = rooms, list = list, start = start, boss = boss,
            depth = depth, minx = minx, maxx = maxx, miny = miny, maxy = maxy,
        }
    end
    -- Fallback: a minimal linear map (should never happen with the retry loop above).
    local rooms, list = {}, {}
    local function add2(gx, gy, rtype)
        local r = { key = key_of(gx, gy), gx = gx, gy = gy, type = rtype, doors = {}, neighbors = {},
                    cleared = false, visited = false, dist = 0, boss_dist = 0, to_boss = nil,
                    pattern = "open", hazards = {} }
        rooms[r.key] = r
        list[#list + 1] = r
        return r
    end
    local a = add2(2, 1, "start")
    local b = add2(2, 2, "combat")
    local c = add2(2, 3, "boss")
    a.doors.s, a.neighbors.s = b, b
    b.doors.n, b.neighbors.n = a, a
    b.doors.s, b.neighbors.s = c, c
    c.doors.n, c.neighbors.n = b, b
    a.dist, b.dist, c.dist = 0, 1, 2
    a.boss_dist, b.boss_dist, c.boss_dist = 2, 1, 0
    a.to_boss, b.to_boss = b, c
    a.cleared, a.visited = true, true
    return { rooms = rooms, list = list, start = a, boss = c, depth = depth,
             minx = 2, maxx = 2, miny = 1, maxy = 3 }
end

return Map
