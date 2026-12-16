-- Shared 3D kit rendering helpers.
--
-- Everything visible in the starter-kits is a scaled unit cube entity (mesh id 1) with a
-- per-entity PBR material, driven through the generic Luau bindings. Dynamic boxes are moved
-- with one buffer commit per frame (16-byte header + 48-byte quaternion transform packets),
-- mirroring the zero-copy path used by the engine's own Luau samples.

local M = {}

local MAX_BATCH = 2048
local buf = buffer.create(16 + MAX_BATCH * 48)
local batch_count = 0
local pending_scale = {}

local function apply_material(box)
    local em = box.em
    local er, eg, eb = box.er, box.eg, box.eb
    if er == nil then
        er, eg, eb = box.r * em, box.g * em, box.b * em
    end
    moonlite.set_material(box.e, box.r, box.g, box.b, box.rough, box.metal, er, eg, eb, box.alpha)
end

function M.setup(opts)
    opts = opts or {}
    local c = opts.clear or { 0.015, 0.02, 0.035 }
    moonlite.set_clear_color(c[1], c[2], c[3], 1.0)
    local d = opts.dir or { 0.35, -1.0, 0.4 }
    local dc = opts.dir_color or { 1.0, 0.96, 0.9 }
    moonlite.set_dir_light(d[1], d[2], d[3], dc[1], dc[2], dc[3], opts.dir_intensity or 1.5)
    moonlite.set_post_fx(opts.exposure or 1.1, opts.bloom or 0.35, opts.ssr or 0.0, opts.ibl or 0.85)
end

-- Spawns a cube entity. Options:
--   yaw (radians), qx/qy/qz/qw, roughness, metallic, alpha, emissive (multiplier, default 0.35)
--   er/eg/eb (explicit emissive), light = { r, g, b, intensity, radius }
function M.box(x, y, z, sx, sy, sz, r, g, b, opts)
    opts = opts or {}
    local qx, qy, qz, qw = 0.0, 0.0, 0.0, 1.0
    if opts.qx ~= nil then
        qx, qy, qz, qw = opts.qx, opts.qy, opts.qz, opts.qw
    elseif opts.yaw ~= nil then
        qx, qy, qz, qw = 0.0, math.sin(opts.yaw * 0.5), 0.0, math.cos(opts.yaw * 0.5)
    end
    local e = moonlite.spawn()
    moonlite.add_transform(e, vector.create(x, y, z), qx, qy, qz, qw)
    moonlite.add_mesh_renderer(e, 1, 1)
    local rough = opts.roughness or 0.55
    local metal = opts.metallic or 0.05
    local alpha = opts.alpha or 1.0
    local em = opts.emissive
    if em == nil then
        em = 0.35
    end
    local er, eg, eb = nil, nil, nil
    if opts.er ~= nil then
        er, eg, eb = opts.er, opts.eg or 0.0, opts.eb or 0.0
    else
        er, eg, eb = r * em, g * em, b * em
    end
    moonlite.add_material(e, r, g, b, rough, metal, er, eg, eb, alpha)
    if opts.light then
        local l = opts.light
        moonlite.add_light(e, l[1], l[2], l[3], l[4] or 1.0, l[5] or 10.0)
    end
    local box = {
        e = e,
        x = x, y = y, z = z,
        sx = sx, sy = sy, sz = sz,
        r = r, g = g, b = b,
        er = er, eg = eg, eb = eb,
        rough = rough, metal = metal, alpha = alpha, em = em,
        scaled = false,
        color_dirty = false,
    }
    pending_scale[#pending_scale + 1] = box
    return box
end

-- Convenience: spawn a box from a color table {r, g, b}.
function M.boxc(x, y, z, sx, sy, sz, color, opts)
    return M.box(x, y, z, sx, sy, sz, color[1], color[2], color[3], opts)
end

-- Retries deferred set_scale() calls until the deferred Transform exists (usually frame 1).
function M.update()
    local i = 1
    while i <= #pending_scale do
        local box = pending_scale[i]
        local ok = pcall(moonlite.set_scale, box.e, box.sx, box.sy, box.sz)
        if ok then
            box.scaled = true
            table.remove(pending_scale, i)
            if box.color_dirty then
                box.color_dirty = false
                apply_material(box)
            end
        else
            i = i + 1
        end
    end
end

-- Drops a box from the deferred-scale retry list. Call before moonlite.destroy(box.e) so a
-- destroyed entity never lingers in the retry loop.
function M.forget(box)
    local i = 1
    while i <= #pending_scale do
        if pending_scale[i] == box then
            table.remove(pending_scale, i)
        else
            i = i + 1
        end
    end
end

function M.set_color(box, r, g, b, alpha)
    box.r, box.g, box.b = r, g, b
    if alpha ~= nil then
        box.alpha = alpha
    end
    if box.er ~= nil then
        box.er = r * box.em
        box.eg = g * box.em
        box.eb = b * box.em
    end
    if not box.scaled then
        box.color_dirty = true
        return
    end
    apply_material(box)
end

function M.set_emissive(box, em)
    box.em = em
    if box.er ~= nil then
        box.er = box.r * em
        box.eg = box.g * em
        box.eb = box.b * em
    end
    if box.scaled then
        apply_material(box)
    else
        box.color_dirty = true
    end
end

function M.set_alpha(box, alpha)
    box.alpha = alpha
    if box.scaled then
        apply_material(box)
    else
        box.color_dirty = true
    end
end

local function write_transform(entity, x, y, z, qx, qy, qz, qw)
    if batch_count >= MAX_BATCH then
        return
    end
    local off = 16 + batch_count * 48
    buffer.writeu32(buf, off + 0, moonlite.entity_bits(entity))
    buffer.writeu32(buf, off + 4, 1)
    buffer.writef32(buf, off + 8, x)
    buffer.writef32(buf, off + 12, y)
    buffer.writef32(buf, off + 16, z)
    buffer.writef32(buf, off + 24, qx)
    buffer.writef32(buf, off + 28, qy)
    buffer.writef32(buf, off + 32, qz)
    buffer.writef32(buf, off + 36, qw)
    batch_count += 1
end

function M.begin()
    batch_count = 0
end

-- Queues a box for this frame's batched transform commit (yaw in radians, optional).
function M.move(box, x, y, z, yaw)
    yaw = yaw or 0.0
    local half = yaw * 0.5
    write_transform(box.e, x, y, z, 0.0, math.sin(half), 0.0, math.cos(half))
    box.x, box.y, box.z = x, y, z
end

function M.move_q(box, x, y, z, qx, qy, qz, qw)
    write_transform(box.e, x, y, z, qx, qy, qz, qw)
    box.x, box.y, box.z = x, y, z
end

-- Moves a pooled box far below the arena so it is frustum-culled.
function M.park(box)
    write_transform(box.e, 0.0, -600.0, 0.0, 0.0, 0.0, 0.0, 1.0)
    box.x, box.y, box.z = 0.0, -600.0, 0.0
end

function M.commit()
    if batch_count == 0 then
        return
    end
    buffer.writeu32(buf, 0, 0x4D4C0100)
    buffer.writeu32(buf, 4, batch_count)
    buffer.writeu32(buf, 8, 1)
    buffer.writeu32(buf, 12, 0)
    moonlite.commit_transforms(buf, batch_count)
end

-- ---- lights / particles / audio helpers ----

function M.light(x, y, z, radius, r, g, b, intensity)
    moonlite.submit_light(x, y, z, radius, r, g, b, intensity)
end

function M.emit(x, y, z, count, r, g, b, speed_min, speed_max, size, life)
    moonlite.emit_particles(x, y, z, count, r, g, b, speed_min, speed_max, size or 0.2, life or 0.8)
end

function M.shock(x, y, z, radius, strength)
    moonlite.particle_shockwave(x, y, z, radius, strength)
end

function M.tone(x, y, z, freq, duration, gain)
    return moonlite.play_tone(x, y, z, freq, duration or 0.2, gain or 0.5)
end

-- ---- camera helpers ----

function M.cam_topdown(cx, cz, height, back)
    local b = back or height * 0.55
    moonlite.set_camera(cx, height, cz + b, cx, 0.0, cz)
end

function M.cam_side(cx, cy, z, dist)
    moonlite.set_camera(cx, cy, z + dist, cx, cy, z)
end

function M.cam_behind(px, py, pz, yaw, dist, height, target_height)
    local fx, fz = math.sin(yaw), math.cos(yaw)
    moonlite.set_camera(px - fx * dist, py + height, pz - fz * dist,
                        px + fx * 4.0, py + (target_height or 1.2), pz + fz * 4.0)
end

return M
