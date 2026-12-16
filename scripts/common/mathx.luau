-- Small math helpers shared by all starter-kits.

local M = {}

function M.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function M.lerp(a, b, t)
    return a + (b - a) * t
end

function M.damp(a, b, rate, dt)
    return a + (b - a) * (1.0 - math.exp(-rate * dt))
end

function M.sign(v)
    if v > 0.0 then return 1.0 end
    if v < 0.0 then return -1.0 end
    return 0.0
end

function M.approach(cur, target, delta)
    if cur < target then
        return math.min(cur + delta, target)
    end
    return math.max(cur - delta, target)
end

function M.len2(x, z)
    return math.sqrt(x * x + z * z)
end

function M.len3(x, y, z)
    return math.sqrt(x * x + y * y + z * z)
end

function M.dist2(x1, z1, x2, z2)
    local dx, dz = x2 - x1, z2 - z1
    return math.sqrt(dx * dx + dz * dz)
end

function M.dist3(x1, y1, z1, x2, y2, z2)
    local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function M.norm2(x, z)
    local l = math.sqrt(x * x + z * z)
    if l < 1e-5 then return 0.0, 0.0, 0.0 end
    return x / l, z / l, l
end

function M.norm3(x, y, z)
    local l = math.sqrt(x * x + y * y + z * z)
    if l < 1e-5 then return 0.0, 0.0, 0.0, 0.0 end
    return x / l, y / l, z / l, l
end

function M.angle_xz(x, z)
    return math.atan2(x, z)
end

function M.yaw_to(x, z, tx, tz)
    return math.atan2(tx - x, tz - z)
end

-- Quaternion (x, y, z, w) for a rotation around the +Y axis.
function M.yaw_quat(yaw)
    return 0.0, math.sin(yaw * 0.5), 0.0, math.cos(yaw * 0.5)
end

function M.yaw_forward(yaw)
    return math.sin(yaw), math.cos(yaw)
end

function M.circle_overlap(x1, z1, r1, x2, z2, r2)
    local dx, dz = x2 - x1, z2 - z1
    local rr = r1 + r2
    return dx * dx + dz * dz <= rr * rr
end

function M.point_in_rect(px, py, x, y, w, h)
    return px >= x and px <= x + w and py >= y and py <= y + h
end

function M.ease_out(t)
    t = M.clamp(t, 0.0, 1.0)
    return 1.0 - (1.0 - t) * (1.0 - t)
end

function M.ease_in_out(t)
    t = M.clamp(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
end

function M.shuffle(list, rng)
    rng = rng or math.random
    for i = #list, 2, -1 do
        local j = rng(1, i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

return M
