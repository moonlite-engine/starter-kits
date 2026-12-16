-- EMBERDEEP VFX pools: expanding rings, telegraph discs, charge lines, beams, chain lightning,
-- dash afterimages and floating damage popups. Everything is pooled and drawn through the
-- shared batched transform commit in gfx, so combat never allocates entities mid-fight.

local gfx = require("common/gfx")
local mathx = require("common/mathx")

local M = {}

local SEG_MAX = 190
local DISC_MAX = 12
local DISC_BOXES = DISC_MAX * 14
local GHOST_MAX = 12
local ZAP_MAX = 10

local seg_boxes = {}
local disc_boxes = {}
local ghost_boxes = {}
local events = {}
local ghosts = {}
local zaps = {}
local popups = {}

local seg_used = 0
local ghost_used = 0
local disc_used = 0
local disc_active = 0

local function scale_box(box, sx, sy, sz)
    if box._vx == sx and box._vy == sy and box._vz == sz then
        return
    end
    if pcall(moonlite.set_scale, box.e, sx, sy, sz) then
        box._vx, box._vy, box._vz = sx, sy, sz
    end
end

local function set_mat(box, r, g, b, alpha, em)
    em = (em or 1.8) * 0.50
    moonlite.set_material(box.e, r, g, b, 0.22, 0.0, r * em, g * em, b * em, alpha)
end

function M.init()
    seg_boxes = {}
    for i = 1, SEG_MAX do
        local b = gfx.box(0.0, -80.0, 0.0, 1.0, 1.0, 1.0, 0.45, 0.9, 1.0,
                          { emissive = 2.0, roughness = 0.22, alpha = 1.0 })
        b._vx, b._vy, b._vz = 1.0, 1.0, 1.0
        seg_boxes[i] = b
    end
    disc_boxes = {}
    for i = 1, DISC_BOXES do
        local b = gfx.box(0.0, -80.0, 0.0, 1.0, 0.04, 1.0, 1.0, 0.3, 0.25,
                          { emissive = 1.3, roughness = 0.35, alpha = 0.30 })
        b._vx, b._vy, b._vz = 1.0, 0.04, 1.0
        disc_boxes[i] = b
    end
    ghost_boxes = {}
    for i = 1, GHOST_MAX do
        ghost_boxes[i] = gfx.box(0.0, -80.0, 0.0, 0.70, 1.25, 0.70, 0.35, 0.82, 1.0,
                                 { emissive = 1.1, roughness = 0.35, alpha = 0.4 })
    end
end

function M.reset()
    events = {}
    ghosts = {}
    zaps = {}
    popups = {}
    disc_active = 0
end

-- ---- event factories ----

function M.add_ring(x, z, start_r, end_r, color, opts)
    opts = opts or {}
    events[#events + 1] = {
        kind = "ring", x = x, z = z, radius = start_r, end_radius = end_r, color = color,
        y = opts.y or 0.30, t = 0.0, life = opts.life or 0.40,
        alpha = opts.alpha or 0.85, em = opts.em or 2.0,
        segments = opts.segments or 18, thick = opts.thick or 0.32,
        height = opts.height or 0.12, spin = opts.spin or 0.0, delay = opts.delay or 0.0,
    }
end

-- Thin line: used for charge telegraphs (mode = "warn") and quick flash streaks (mode = "flash").
function M.add_line(x, z, yaw, length, width, color, opts)
    opts = opts or {}
    events[#events + 1] = {
        kind = "line", x = x, z = z, yaw = yaw, length = length, line_width = width, color = color,
        y = opts.y or 0.24, t = 0.0, life = opts.life or 0.26,
        alpha = opts.alpha or 0.9, em = opts.em or 2.2, height = opts.height or 0.10,
        offset = opts.offset or 0.0, delay = opts.delay or 0.0,
        mode = opts.mode or "flash", ramp = opts.ramp or 0.18,
    }
end

-- Thick beam that fades out (boss lances / rotating beams use their own pooled boxes).
function M.add_beam(x, z, yaw, length, width, color, opts)
    opts = opts or {}
    events[#events + 1] = {
        kind = "beam", x = x, z = z, yaw = yaw, length = length, line_width = width, color = color,
        y = opts.y or 0.85, t = 0.0, life = opts.life or 0.30,
        alpha = opts.alpha or 0.95, em = opts.em or 2.6, height = opts.height or 0.55,
        offset = opts.offset or 0.0, delay = opts.delay or 0.0,
        mode = "flash", ramp = 0.05,
    }
end

-- Jagged lightning between two ground points.
function M.add_zap(x1, z1, x2, z2, color, opts)
    opts = opts or {}
    if #zaps >= ZAP_MAX then
        return
    end
    local pts = { { x1, z1 } }
    local steps = 4
    local dx, dz = x2 - x1, z2 - z1
    local len = mathx.len2(dx, dz)
    local nx, nz = 0.0, 0.0
    if len > 1e-4 then
        nx, nz = -dz / len, dx / len
    end
    local seed = (x1 * 13.7 + z1 * 7.3 + x2 * 3.1 + z2 * 11.9) % 1.0
    for i = 1, steps - 1 do
        local k = i / steps
        local jit = (math.sin(seed * 43.0 + i * 9.1) * 0.5) * (opts.jitter or 0.42)
        pts[#pts + 1] = { x1 + dx * k + nx * jit, z1 + dz * k + nz * jit }
    end
    pts[#pts + 1] = { x2, z2 }
    zaps[#zaps + 1] = {
        pts = pts, color = color, y = opts.y or 0.95, t = 0.0, life = opts.life or 0.20,
        width = opts.width or 0.14, em = opts.em or 2.6, alpha = opts.alpha or 0.95,
    }
end

function M.add_ghost(x, z, yaw, color, opts)
    opts = opts or {}
    ghosts[#ghosts + 1] = {
        x = x, z = z, yaw = yaw, color = color or { 0.35, 0.85, 1.0 },
        t = 0.0, life = opts.life or 0.26, alpha = opts.alpha or 0.40,
    }
end

function M.add_popup(x, y, z, text, color, scale)
    popups[#popups + 1] = {
        x = x, y = y, z = z, text = text,
        r = color and color[1] or 1.0,
        g = color and color[2] or 0.95,
        b = color and color[3] or 0.85,
        t = 0.0, life = 0.80, scale = scale or 1.1,
    }
    if #popups > 26 then
        table.remove(popups, 1)
    end
end

-- ---- telegraph discs (rebuilt every frame) ----

function M.begin_discs()
    disc_active = 0
end

-- progress in [0,1] fills the disc as the attack winds up.
function M.add_disc(x, z, radius, color, alpha, progress)
    if disc_active >= DISC_MAX then
        return
    end
    local base = disc_active * 14
    disc_active += 1
    local y = 0.185
    local d = radius * 1.82
    local p = mathx.clamp(progress or 0.0, 0.0, 1.0)
    local fill = disc_boxes[base + 1]
    scale_box(fill, d, 0.03, d)
    gfx.move(fill, x, y - 0.004, z, 0.0)
    set_mat(fill, color[1] * 0.8, color[2] * 0.8, color[3] * 0.8, alpha * (0.10 + 0.16 * p), 0.5)
    local fill2 = disc_boxes[base + 2]
    scale_box(fill2, d, 0.03, d)
    gfx.move(fill2, x, y - 0.004, z, math.pi * 0.25)
    set_mat(fill2, color[1] * 0.8, color[2] * 0.8, color[3] * 0.8, alpha * (0.10 + 0.16 * p), 0.5)
    local segs = 12
    local step = math.pi * 2.0 / segs
    local slice = math.max(0.10, radius * step * 1.12)
    local t = mathx.clamp(radius * 0.06, 0.07, 0.20)
    local bright = 1.0 + p * 0.9
    for s = 1, segs do
        local ang = (s - 0.5) * step
        local box = disc_boxes[base + 2 + s]
        scale_box(box, slice, 0.055, t)
        gfx.move(box, x + math.sin(ang) * radius, y, z + math.cos(ang) * radius, ang)
        set_mat(box, color[1], color[2], color[3], mathx.clamp(alpha * (0.55 + 0.45 * p), 0.0, 0.85), bright)
    end
end

function M.end_discs()
    local used = disc_active * 14
    for i = used + 1, disc_used do
        gfx.park(disc_boxes[i])
    end
    disc_used = used
end

-- ---- per-frame integration ----

local function next_seg(idx)
    if idx >= SEG_MAX then
        return nil
    end
    idx += 1
    return seg_boxes[idx], idx
end

function M.update(dt)
    local idx = 0
    local keep = {}
    for _, e in ipairs(events) do
        if e.delay > 0.0 then
            e.delay -= dt
        else
            e.t += dt
        end
        if e.t < e.life then
            keep[#keep + 1] = e
            local p = mathx.clamp(e.t / e.life, 0.0, 1.0)
            local ease = mathx.ease_out(p)
            local r, g, b = e.color[1], e.color[2], e.color[3]
            if e.kind == "ring" then
                local radius = mathx.lerp(e.radius, e.end_radius, ease)
                local step = math.pi * 2.0 / e.segments
                local slice = math.max(0.12, radius * step * 1.38)
                local spin = e.spin * e.t
                local alpha = e.alpha * (1.0 - p) ^ 1.2
                for s = 1, e.segments do
                    local box
                    box, idx = next_seg(idx)
                    if not box then break end
                    local ang = (s - 1) * step + spin
                    gfx.move(box, e.x + math.sin(ang) * radius, e.y, e.z + math.cos(ang) * radius, ang)
                    scale_box(box, slice, e.height, e.thick * 0.86)
                    set_mat(box, r, g, b, alpha * 0.85, e.em)
                end
            elseif e.kind == "line" or e.kind == "beam" then
                local box
                box, idx = next_seg(idx)
                if box then
                    local alpha
                    if e.mode == "warn" then
                        alpha = e.alpha * math.min(1.0, e.t / e.ramp) * (1.0 - math.max(0.0, (p - 0.82) / 0.18))
                    else
                        alpha = e.alpha * (1.0 - p) ^ 1.25
                    end
                    local cx = e.x + math.sin(e.yaw) * (e.offset + e.length * 0.5)
                    local cz = e.z + math.cos(e.yaw) * (e.offset + e.length * 0.5)
                    gfx.move(box, cx, e.y, cz, e.yaw)
                    scale_box(box, e.line_width, e.height, e.length)
                    set_mat(box, r, g, b, alpha, e.em)
                end
            end
        end
    end
    for i = idx + 1, seg_used do
        gfx.park(seg_boxes[i])
    end
    seg_used = idx
    events = keep

    -- Chain lightning (shares the segment pool, continuing after the event segments).
    local zi = idx
    local zkeep = {}
    for _, z in ipairs(zaps) do
        z.t += dt
        if z.t < z.life then
            zkeep[#zkeep + 1] = z
            local alpha = z.alpha * (1.0 - z.t / z.life)
            for i = 1, #z.pts - 1 do
                local box
                box, zi = next_seg(zi)
                if not box then break end
                local a, b2 = z.pts[i], z.pts[i + 1]
                local dx, dz = b2[1] - a[1], b2[2] - a[2]
                local len = mathx.len2(dx, dz)
                gfx.move(box, (a[1] + b2[1]) * 0.5, z.y, (a[2] + b2[2]) * 0.5, math.atan2(dx, dz))
                scale_box(box, z.width, 0.10, math.max(0.05, len))
                set_mat(box, z.color[1], z.color[2], z.color[3], alpha, z.em)
            end
        end
    end
    for i = zi + 1, seg_used do
        gfx.park(seg_boxes[i])
    end
    seg_used = zi
    zaps = zkeep

    -- Dash afterimages.
    local gi = 0
    local gkeep = {}
    for _, gh in ipairs(ghosts) do
        gh.t += dt
        if gh.t < gh.life then
            gkeep[#gkeep + 1] = gh
            if gi < GHOST_MAX then
                gi += 1
                local p = gh.t / gh.life
                local box = ghost_boxes[gi]
                gfx.move(box, gh.x, 0.80, gh.z, gh.yaw)
                set_mat(box, gh.color[1], gh.color[2], gh.color[3], gh.alpha * (1.0 - p) ^ 1.4, 1.3)
            end
        end
    end
    for i = gi + 1, ghost_used do
        gfx.park(ghost_boxes[i])
    end
    ghost_used = gi
    ghosts = gkeep

    -- Floating popups.
    local pkeep = {}
    for _, pop in ipairs(popups) do
        pop.t += dt
        pop.y += dt * 1.55
        if pop.t < pop.life then
            pkeep[#pkeep + 1] = pop
        end
    end
    popups = pkeep
end

local function project_point(x, y, z, cam, w, h)
    local fx, fy, fz = cam.tx - cam.x, cam.ty - cam.y, cam.tz - cam.z
    local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    if fl < 1e-5 then return nil end
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    local rx, rz = -fz, fx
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
    for _, pop in ipairs(popups) do
        local sx, sy = project_point(pop.x, pop.y, pop.z, cam, ui.W, ui.H)
        if sx and sy and sx > -80 and sx < ui.W + 80 and sy > -40 and sy < ui.H + 40 then
            local k = pop.t / pop.life
            local alpha = mathx.clamp((1.0 - k) * 1.7, 0.0, 1.0)
            local scale = pop.scale * (0.82 + 0.28 * mathx.ease_out(math.min(1.0, k * 2.5)))
            local tw = ui.text_width(pop.text, scale)
            ui.text_shadow(sx - tw * 0.5, sy, scale, pop.text, pop.r, pop.g, pop.b, alpha)
        end
    end
end

-- Projects a world point to UI space (used for door labels / altar prompts).
function M.project(x, y, z, cam, w, h)
    return project_point(x, y, z, cam, w, h)
end

return M
