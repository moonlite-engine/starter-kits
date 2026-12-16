-- LANTERN SKYWAY VFX pools: side-view sparks, expanding rings, dash afterimages and
-- floating score popups. Everything is pooled and re-created per stage so stage swaps
-- never leak entities. Rendered through the shared batched transform commit in gfx.

local gfx = require("common/gfx")
local mathx = require("common/mathx")

local M = {}

local SPARK_MAX = 84
local RING_SEG_MAX = 64
local GHOST_MAX = 12
local GHOST_BOXES = GHOST_MAX * 2
local POPUP_MAX = 14

local all_boxes = {}
local spark_boxes = {}
local ring_boxes = {}
local ghost_boxes = {}
local sparks = {}
local rings = {}
local ghosts = {}
local popups = {}
local rng = 918273

local function rand()
    rng = (rng * 1664525 + 1013904223) % 4294967296
    return rng / 4294967296.0
end

local function scale_box(box, sx, sy, sz)
    if box._vx == sx and box._vy == sy and box._vz == sz then
        return
    end
    if pcall(moonlite.set_scale, box.e, sx, sy, sz) then
        box._vx, box._vy, box._vz = sx, sy, sz
    end
end

local function set_mat(box, color, alpha, em)
    local e = (em or 1.6) * 0.48
    moonlite.set_material(box.e, color[1], color[2], color[3], 0.25, 0.0,
                          color[1] * e, color[2] * e, color[3] * e, alpha)
end

local function qz(angle)
    local h = angle * 0.5
    return math.sin(h), math.cos(h)
end

function M.init()
    all_boxes = {}
    spark_boxes = {}
    ring_boxes = {}
    ghost_boxes = {}
    sparks = {}
    rings = {}
    ghosts = {}
    popups = {}
    rng = 918273

    for i = 1, SPARK_MAX do
        local b = gfx.box(0.0, -90.0, 0.0, 0.16, 0.16, 0.10, 1.0, 0.8, 0.4,
                          { emissive = 1.6, roughness = 0.3 })
        b._vx, b._vy, b._vz = 0.16, 0.16, 0.10
        spark_boxes[i] = b
        all_boxes[#all_boxes + 1] = b
        sparks[i] = { active = false }
    end
    for i = 1, RING_SEG_MAX do
        local b = gfx.box(0.0, -90.0, 0.0, 0.4, 0.09, 0.10, 1.0, 0.8, 0.4,
                          { emissive = 1.8, roughness = 0.25 })
        b._vx, b._vy, b._vz = 0.4, 0.09, 0.10
        ring_boxes[i] = b
        all_boxes[#all_boxes + 1] = b
    end
    for i = 1, GHOST_BOXES do
        local b = gfx.box(0.0, -90.0, 0.0, 0.5, 0.7, 0.4, 0.5, 0.88, 1.0,
                          { emissive = 1.2, roughness = 0.3, alpha = 0.4 })
        b._vx, b._vy, b._vz = 0.5, 0.7, 0.4
        ghost_boxes[i] = b
        all_boxes[#all_boxes + 1] = b
    end
end

function M.destroy()
    for _, b in ipairs(all_boxes) do
        pcall(moonlite.destroy, b.e)
    end
    all_boxes = {}
    spark_boxes = {}
    ring_boxes = {}
    ghost_boxes = {}
    sparks = {}
    rings = {}
    ghosts = {}
    popups = {}
end

function M.reset()
    for i = 1, SPARK_MAX do
        sparks[i].active = false
    end
    rings = {}
    ghosts = {}
    popups = {}
end

-- ---- event factories ----

function M.spark(x, y, z, vx, vy, color, opts)
    opts = opts or {}
    for i = 1, SPARK_MAX do
        local s = sparks[i]
        if not s.active then
            s.active = true
            s.x, s.y, s.z = x, y, z or 0.15
            s.vx, s.vy = vx, vy
            s.gravity = opts.gravity or 9.0
            s.drag = opts.drag or 1.2
            s.life = opts.life or 0.5
            s.t = 0.0
            s.sx = opts.sx or 0.14
            s.sy = opts.sy or 0.14
            s.sz = opts.sz or 0.10
            s.roll = opts.roll or 0.0
            s.spin = opts.spin or 0.0
            s.color = color
            s.alpha = opts.alpha or 1.0
            s.em = opts.em or 1.8
            return true
        end
    end
    return false
end

function M.burst(x, y, count, color, opts)
    opts = opts or {}
    local speed = opts.speed or 4.2
    local up = opts.up or 1.6
    local spread = opts.spread or 1.0
    local z = opts.z or 0.15
    for i = 1, count do
        local a = rand() * math.pi * 2.0
        local sp = speed * (0.35 + rand() * 0.75)
        local vx = math.cos(a) * sp * spread
        local vy = math.sin(a) * sp * 0.75 + up * (0.5 + rand() * 0.7)
        local life = (opts.life or 0.55) * (0.65 + rand() * 0.65)
        local size = (opts.size or 0.13) * (0.65 + rand() * 0.8)
        M.spark(x + math.cos(a) * 0.12, y + math.sin(a) * 0.12, z + (rand() - 0.5) * 0.2,
                vx, vy, color, {
                    life = life, sx = size, sy = size, sz = opts.sz or 0.08,
                    gravity = opts.gravity or 8.5, drag = opts.drag or 1.6,
                    spin = (rand() - 0.5) * 7.0, roll = rand() * 3.0,
                    alpha = opts.alpha or 1.0, em = opts.em or 1.9,
                })
    end
end

function M.dash_streak(x, y, dir, color)
    for i = 1, 3 do
        M.spark(x + (rand() - 0.5) * 0.5, y + (rand() - 0.5) * 0.85, 0.10 + rand() * 0.22,
                -dir * (1.5 + rand() * 2.0), (rand() - 0.5) * 0.7, color, {
                    life = 0.20 + rand() * 0.14, sx = 0.72 + rand() * 0.45, sy = 0.055,
                    sz = 0.055, gravity = 0.0, drag = 2.4, alpha = 0.85, em = 2.0,
                })
    end
end

function M.add_ring(x, y, r0, r1, color, opts)
    opts = opts or {}
    if #rings >= 10 then
        table.remove(rings, 1)
    end
    rings[#rings + 1] = {
        x = x, y = y, z = opts.z or 0.28,
        r0 = r0, r1 = r1, color = color,
        t = 0.0, delay = opts.delay or 0.0, life = opts.life or 0.38,
        thick = opts.thick or 0.095, segs = opts.segs or 16,
        alpha = opts.alpha or 0.95, em = opts.em or 1.9,
        spin = opts.spin or 0.0, sy = opts.sy or 1.0,
    }
end

function M.add_ghost(x, y, dir, color, opts)
    opts = opts or {}
    if #ghosts >= GHOST_MAX then
        table.remove(ghosts, 1)
    end
    ghosts[#ghosts + 1] = {
        x = x, y = y, dir = dir or 1.0,
        color = color or { 1.0, 0.82, 0.45 },
        t = 0.0, life = opts.life or 0.28, alpha = opts.alpha or 0.45,
        scale = opts.scale or 1.0,
    }
end

function M.add_popup(x, y, text, color, scale)
    if #popups >= POPUP_MAX then
        table.remove(popups, 1)
    end
    popups[#popups + 1] = {
        x = x, y = y, z = 0.3, text = text,
        r = color and color[1] or 1.0,
        g = color and color[2] or 0.9,
        b = color and color[3] or 0.6,
        t = 0.0, life = 0.85, scale = scale or 1.05,
    }
end

-- ---- per-frame integration ----

function M.update(dt)
    for i = 1, SPARK_MAX do
        local s = sparks[i]
        if s.active then
            s.t += dt
            if s.t >= s.life then
                s.active = false
                gfx.park(spark_boxes[i])
            else
                local damp = math.exp(-s.drag * dt)
                s.vx *= damp
                s.vy -= s.gravity * dt
                s.x += s.vx * dt
                s.y += s.vy * dt
                s.roll += s.spin * dt
                local k = 1.0 - s.t / s.life
                local fade = k ^ 1.15
                local b = spark_boxes[i]
                local qzz, qw = qz(s.roll)
                gfx.move_q(b, s.x, s.y, s.z, 0.0, 0.0, qzz, qw)
                local sz = 0.35 + 0.65 * fade
                scale_box(b, s.sx * sz, s.sy * sz, s.sz)
                set_mat(b, s.color, mathx.clamp(s.alpha * fade * 1.25, 0.0, 1.0), s.em)
            end
        end
    end

    local ri = 0
    local rkeep = {}
    for _, e in ipairs(rings) do
        if e.delay > 0.0 then
            e.delay -= dt
        else
            e.t += dt
        end
        if e.t < e.life then
            rkeep[#rkeep + 1] = e
            local p = mathx.clamp(e.t / e.life, 0.0, 1.0)
            local ease = mathx.ease_out(p)
            local alpha = e.alpha * (1.0 - p) ^ 1.25
            local radius = mathx.lerp(e.r0, e.r1, ease)
            local segs = e.segs
            local step = math.pi * 2.0 / segs
            local seg_len = math.max(0.10, 2.0 * math.pi * radius / segs * 1.42)
            local spin = e.spin * e.t
            for s = 1, segs do
                if ri >= RING_SEG_MAX then break end
                ri += 1
                local a = (s - 1) * step + spin
                local b = ring_boxes[ri]
                local qzz, qw = qz(a + math.pi * 0.5)
                gfx.move_q(b, e.x + math.cos(a) * radius, e.y + math.sin(a) * radius * e.sy,
                           e.z, 0.0, 0.0, qzz, qw)
                scale_box(b, seg_len, e.thick, 0.10)
                set_mat(b, e.color, mathx.clamp(alpha, 0.0, 1.0), e.em * 1.15)
            end
        end
    end
    for i = ri + 1, RING_SEG_MAX do
        gfx.park(ring_boxes[i])
    end
    rings = rkeep

    local gi = 0
    local gkeep = {}
    for _, g in ipairs(ghosts) do
        g.t += dt
        if g.t < g.life then
            gkeep[#gkeep + 1] = g
            if gi < GHOST_MAX then
                gi += 1
                local k = g.t / g.life
                local fade = (1.0 - k) ^ 1.35
                local alpha = g.alpha * fade
                local sc = g.scale * (0.92 + 0.12 * k)
                local base = (gi - 1) * 2
                local body = ghost_boxes[base + 1]
                local head = ghost_boxes[base + 2]
                gfx.move_q(body, g.x - g.dir * 0.10 * sc, g.y - 0.18 * sc, 0.12, 0.0, 0.0, 0.0, 1.0)
                scale_box(body, 0.56 * sc, 0.60 * sc, 0.38)
                set_mat(body, g.color, alpha * 1.15, 1.25)
                gfx.move_q(head, g.x + g.dir * 0.05 * sc, g.y + 0.42 * sc, 0.12, 0.0, 0.0, 0.0, 1.0)
                scale_box(head, 0.46 * sc, 0.42 * sc, 0.4)
                set_mat(head, g.color, alpha * 1.2, 1.35)
            end
        end
    end
    for i = gi * 2 + 1, GHOST_BOXES do
        gfx.park(ghost_boxes[i])
    end
    ghosts = gkeep

    local pkeep = {}
    for _, p in ipairs(popups) do
        p.t += dt
        p.y += dt * 1.55
        if p.t < p.life then
            pkeep[#pkeep + 1] = p
        end
    end
    popups = pkeep
end

local function project_point(x, y, z, cam, w, h)
    local fx, fy, fz = cam.tx - cam.x, cam.ty - cam.y, cam.tz - cam.z
    local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    if fl < 1e-5 then return nil end
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    local rx = -fz
    local rz = fx
    local rl = math.sqrt(rx * rx + rz * rz)
    if rl < 1e-5 then return nil end
    rx, rz = rx / rl, rz / rl
    local ux, uy, uz = -rz * fy, rz * fx - rx * fz, rx * fy
    local dx, dy, dz = x - cam.x, y - cam.y, z - cam.z
    local vx = dx * rx + dz * rz
    local vy = dx * ux + dy * uy + dz * uz
    local vz = dx * fx + dy * fy + dz * fz
    if vz <= 0.15 then return nil end
    local aspect = w / math.max(1.0, h)
    local tan_half = math.tan((cam.fov or 1.04719755) * 0.5)
    local ndc_x = vx / (vz * tan_half * aspect)
    local ndc_y = vy / (vz * tan_half)
    return (ndc_x * 0.5 + 0.5) * w, (0.5 - ndc_y * 0.5) * h
end

function M.draw_popups(ui, cam)
    for _, p in ipairs(popups) do
        local sx, sy = project_point(p.x, p.y, p.z, cam, ui.W, ui.H)
        if sx and sy and sx > -90 and sx < ui.W + 90 and sy > -40 and sy < ui.H + 40 then
            local k = p.t / p.life
            local alpha = mathx.clamp((1.0 - k) * 1.8, 0.0, 1.0)
            local scale = p.scale * (0.85 + 0.25 * mathx.ease_out(math.min(1.0, k * 2.6)))
            local tw = ui.text_width(p.text, scale)
            ui.text_shadow(sx - tw * 0.5, sy, scale, p.text, p.r, p.g, p.b, alpha)
        end
    end
end

return M
