-- STARFORGE PROTOCOL VFX pools.
--
-- Pooled cube-based effects shared by the FPS kit: hitscan tracers, muzzle /
-- impact flashes (with velocity + gravity), and ground warning / shock rings
-- built from two intersecting diamond plates. Everything is rendered through the
-- shared batched transform commit in gfx, so the whole pool costs one commit.

local gfx = require("common/gfx")

local M = {}

local TRACER_MAX = 30
local FLASH_MAX = 60
local RING_MAX = 14

local tracers = {}
local flashes = {}
local rings = {}
local tracer_cursor = 0
local flash_cursor = 0
local ring_cursor = 0

-- Quaternion rotating local +Z onto the normalized direction (dx, dy, dz).
local function quat_from_z(dx, dy, dz)
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 1e-6 then
        return 0.0, 0.0, 0.0, 1.0
    end
    dx, dy, dz = dx / len, dy / len, dz / len
    local dot = dz
    if dot > -0.9999 then
        local qx, qy, qz, qw = -dy, dx, 0.0, 1.0 + dot
        local ql = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
        return qx / ql, qy / ql, qz / ql, qw / ql
    end
    return 1.0, 0.0, 0.0, 0.0 -- 180 degrees around +X
end

M.quat_from_z = quat_from_z

-- Applies color + emissive + alpha to a pooled box, skipping redundant uploads.
local function paint(box, r, g, b, em, alpha)
    em = em or 1.8
    alpha = alpha or 1.0
    if box._pr == r and box._pg == g and box._pb == b and box._pem == em and box._pa == alpha then
        return
    end
    box._pr, box._pg, box._pb, box._pem, box._pa = r, g, b, em, alpha
    box.em = em
    box.r, box.g, box.b = r, g, b
    box.er, box.eg, box.eb = r * em, g * em, b * em
    box.alpha = alpha
    if box.scaled then
        moonlite.set_material(box.e, r, g, b, box.rough, box.metal, box.er, box.eg, box.eb, alpha)
    end
end

-- Applies a dynamic scale (only when the pooled box changes size).
local function set_size(box, sx, sy, sz)
    if box._sx == sx and box._sy == sy and box._sz == sz then
        return
    end
    box._sx, box._sy, box._sz = sx, sy, sz
    box.sx, box.sy, box.sz = sx, sy, sz
    if box.scaled then
        pcall(moonlite.set_scale, box.e, sx, sy, sz)
    end
end

local function make_box(r, g, b, em)
    local box = gfx.box(0.0, -600.0, 0.0, 1.0, 1.0, 1.0, r, g, b, { emissive = em, roughness = 0.4 })
    box._pr, box._pg, box._pb, box._pem, box._pa = r, g, b, em, 1.0
    box._sx, box._sy, box._sz = 1.0, 1.0, 1.0
    gfx.park(box)
    return box
end

function M.init()
    tracers = {}
    flashes = {}
    rings = {}
    tracer_cursor, flash_cursor, ring_cursor = 0, 0, 0
    for i = 1, TRACER_MAX do
        tracers[i] = { box = make_box(0.8, 0.95, 1.0, 2.6), active = false, t = 0.0, life = 0.07 }
    end
    for i = 1, FLASH_MAX do
        flashes[i] = {
            box = make_box(1.0, 0.8, 0.5, 2.4),
            active = false, t = 0.0, life = 0.2,
            x = 0.0, y = 0.0, z = 0.0, vx = 0.0, vy = 0.0, vz = 0.0, grav = 0.0,
        }
    end
    for i = 1, RING_MAX do
        rings[i] = {
            b1 = make_box(0.8, 0.9, 1.0, 1.6),
            b2 = make_box(0.8, 0.9, 1.0, 1.6),
            active = false, t = 0.0, life = 0.4, r = 1.0, x = 0.0, y = 0.0, z = 0.0,
        }
    end
end

function M.reset()
    for _, tr in ipairs(tracers) do
        if tr.active then
            tr.active = false
            gfx.park(tr.box)
        end
    end
    for _, fl in ipairs(flashes) do
        if fl.active then
            fl.active = false
            gfx.park(fl.box)
        end
    end
    for _, rg in ipairs(rings) do
        if rg.active then
            rg.active = false
            gfx.park(rg.b1)
            gfx.park(rg.b2)
        end
    end
end

-- A stretched glowing streak from (x1,y1,z1) to (x2,y2,z2).
function M.add_tracer(x1, y1, z1, x2, y2, z2, r, g, b, width, life, alpha)
    local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.05 then
        return
    end
    tracer_cursor = tracer_cursor % TRACER_MAX + 1
    local tr = tracers[tracer_cursor]
    local box = tr.box
    tr.active = true
    tr.t = 0.0
    tr.life = life or 0.07
    paint(box, r, g, b, 2.0, alpha or 1.0)
    set_size(box, width or 0.045, width or 0.045, len)
    local qx, qy, qz, qw = quat_from_z(dx, dy, dz)
    gfx.move_q(box, (x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5, qx, qy, qz, qw)
end

-- A short-lived emissive cube burst. Optional velocity + gravity.
function M.add_flash(x, y, z, size, r, g, b, life, vx, vy, vz, grav, alpha)
    flash_cursor = flash_cursor % FLASH_MAX + 1
    local fl = flashes[flash_cursor]
    local box = fl.box
    fl.active = true
    fl.t = 0.0
    fl.life = life or 0.18
    fl.x, fl.y, fl.z = x, y, z
    fl.vx, fl.vy, fl.vz = vx or 0.0, vy or 0.0, vz or 0.0
    fl.grav = grav or 0.0
    size = size or 0.2
    paint(box, r, g, b, 1.65, alpha or 1.0)
    set_size(box, size, size, size)
    gfx.move_q(box, x, y, z, 0.0, 0.0, 0.0, 1.0)
end

-- An expanding ground plate made of two crossed diamonds (a stylised ring).
-- Used for spawn portals, shockwaves and area warnings.
function M.add_ring(x, y, z, radius, r, g, b, life, alpha, thickness, yaw)
    ring_cursor = ring_cursor % RING_MAX + 1
    local rg = rings[ring_cursor]
    rg.active = true
    rg.t = 0.0
    rg.life = life or 0.35
    rg.r = radius
    rg.x, rg.y, rg.z = x, y, z
    thickness = thickness or 0.05
    paint(rg.b1, r, g, b, 1.05, alpha or 0.85)
    paint(rg.b2, r, g, b, 1.05, (alpha or 0.85) * 0.7)
    set_size(rg.b1, radius * 2.0, thickness, radius * 2.0)
    set_size(rg.b2, radius * 2.0, thickness, radius * 2.0)
    yaw = yaw or 0.0
    local h = yaw * 0.5
    gfx.move_q(rg.b1, x, y, z, 0.0, math.sin(h), 0.0, math.cos(h))
    local yaw2 = yaw + math.pi * 0.25
    local h2 = yaw2 * 0.5
    gfx.move_q(rg.b2, x, y + 0.012, z, 0.0, math.sin(h2), 0.0, math.cos(h2))
end

function M.update(dt)
    for i = 1, TRACER_MAX do
        local tr = tracers[i]
        if tr.active then
            tr.t += dt
            if tr.t >= tr.life then
                tr.active = false
                gfx.park(tr.box)
            end
        end
    end
    for i = 1, FLASH_MAX do
        local fl = flashes[i]
        if fl.active then
            fl.t += dt
            if fl.t >= fl.life then
                fl.active = false
                gfx.park(fl.box)
            else
                if fl.grav ~= 0.0 or fl.vx ~= 0.0 or fl.vy ~= 0.0 or fl.vz ~= 0.0 then
                    fl.vy -= fl.grav * dt
                    fl.x += fl.vx * dt
                    fl.y += fl.vy * dt
                    fl.z += fl.vz * dt
                    gfx.move_q(fl.box, fl.x, fl.y, fl.z, 0.0, 0.0, 0.0, 1.0)
                end
            end
        end
    end
    for i = 1, RING_MAX do
        local rg = rings[i]
        if rg.active then
            rg.t += dt
            if rg.t >= rg.life then
                rg.active = false
                gfx.park(rg.b1)
                gfx.park(rg.b2)
            end
        end
    end
end

return M
