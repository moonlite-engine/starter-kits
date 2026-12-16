-- Blade Echo VFX pools: slash crescents, expanding rings, thrust lines, dash afterimages,
-- enemy telegraph discs and floating damage popups. Everything is pooled so combat never
-- allocates entities mid-fight and every frame uses a single batched transform commit.

local gfx = require("common/gfx")
local mathx = require("common/mathx")

local M = {}

local SLASH_MAX = 132
local GHOST_MAX = 14
local DISC_MAX = 20
local DISC_BOXES = DISC_MAX * 5

local slash_boxes = {}
local ghost_boxes = {}
local disc_boxes = {}
local slash_fx = {}
local ghosts = {}
local popups = {}

local slash_used = 0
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
    slash_boxes = {}
    for i = 1, SLASH_MAX do
        local b = gfx.box(0.0, -80.0, 0.0, 1.0, 1.0, 1.0, 0.45, 0.9, 1.0,
                          { emissive = 2.0, roughness = 0.22, alpha = 1.0 })
        b._vx, b._vy, b._vz = 1.0, 1.0, 1.0
        slash_boxes[i] = b
    end
    ghost_boxes = {}
    for i = 1, GHOST_MAX do
        ghost_boxes[i] = gfx.box(0.0, -80.0, 0.0, 0.72, 1.32, 0.72, 0.35, 0.82, 1.0,
                                 { emissive = 1.1, roughness = 0.35, alpha = 0.4 })
    end
    disc_boxes = {}
    for i = 1, DISC_BOXES do
        local b = gfx.box(0.0, -80.0, 0.0, 1.0, 0.04, 1.0, 1.0, 0.3, 0.25,
                          { emissive = 1.3, roughness = 0.35, alpha = 0.32 })
        b._vx, b._vy, b._vz = 1.0, 0.04, 1.0
        disc_boxes[i] = b
    end
end

function M.reset()
    slash_fx = {}
    ghosts = {}
    popups = {}
    disc_active = 0
end

-- ---- Slash / ring / thrust event factories ----

function M.add_arc(x, z, yaw, radius, arc_width, color, opts)
    opts = opts or {}
    slash_fx[#slash_fx + 1] = {
        kind = "arc", x = x, z = z, yaw = yaw,
        radius = radius, width = arc_width, color = color,
        y = opts.y or 1.02, t = 0.0, life = opts.life or 0.24,
        alpha = opts.alpha or 0.95, em = opts.em or 2.2,
        segments = opts.segments or 8, thick = opts.thick or 0.30,
        height = opts.height or 0.16, expand = opts.expand or 0.12,
        delay = opts.delay or 0.0,
    }
end

function M.add_ring(x, z, start_r, end_r, color, opts)
    opts = opts or {}
    slash_fx[#slash_fx + 1] = {
        kind = "ring", x = x, z = z, yaw = 0.0,
        radius = start_r, end_radius = end_r, color = color,
        y = opts.y or 0.42, t = 0.0, life = opts.life or 0.38,
        alpha = opts.alpha or 0.85, em = opts.em or 2.0,
        segments = opts.segments or 18, thick = opts.thick or 0.34,
        height = opts.height or 0.12, expand = 0.0,
        spin = opts.spin or 0.0, delay = opts.delay or 0.0,
    }
end

function M.add_line(x, z, yaw, length, width, color, opts)
    opts = opts or {}
    slash_fx[#slash_fx + 1] = {
        kind = "line", x = x, z = z, yaw = yaw,
        length = length, line_width = width, color = color,
        y = opts.y or 1.0, t = 0.0, life = opts.life or 0.24,
        alpha = opts.alpha or 0.95, em = opts.em or 2.3,
        height = opts.height or 0.28, delay = opts.delay or 0.0,
        offset = opts.offset or 0.0,
    }
end

function M.add_ghost(x, z, yaw, color, opts)
    opts = opts or {}
    ghosts[#ghosts + 1] = {
        x = x, z = z, yaw = yaw, color = color or { 0.35, 0.85, 1.0 },
        t = 0.0, life = opts.life or 0.26, alpha = opts.alpha or 0.42,
    }
end

function M.add_popup(x, y, z, text, color, scale)
    popups[#popups + 1] = {
        x = x, y = y, z = z, text = text,
        r = color and color[1] or 1.0,
        g = color and color[2] or 0.95,
        b = color and color[3] or 0.85,
        t = 0.0, life = 0.78, scale = scale or 1.1,
    }
    if #popups > 26 then
        table.remove(popups, 1)
    end
end

function M.begin_discs()
    disc_active = 0
end

function M.add_disc(x, z, radius, color, alpha)
    if disc_active >= DISC_MAX then return end
    local base = disc_active * 5
    disc_active += 1
    local y = 0.185
    local d = radius * 2.0
    local t = mathx.clamp(radius * 0.055, 0.09, 0.22)
    -- Faint interior fill.
    local fill = disc_boxes[base + 1]
    scale_box(fill, d, 0.03, d)
    gfx.move(fill, x, y - 0.004, z, 0.0)
    set_mat(fill, color[1] * 0.8, color[2] * 0.8, color[3] * 0.8, alpha * 0.20, 0.5)
    -- Glowing square border (4 bars).
    local bx1, bx2 = disc_boxes[base + 2], disc_boxes[base + 3]
    scale_box(bx1, d + t, 0.055, t)
    gfx.move(bx1, x, y, z - radius, 0.0)
    set_mat(bx1, color[1], color[2], color[3], mathx.clamp(alpha * 1.25, 0.0, 0.82), 1.7)
    scale_box(bx2, d + t, 0.055, t)
    gfx.move(bx2, x, y, z + radius, 0.0)
    set_mat(bx2, color[1], color[2], color[3], mathx.clamp(alpha * 1.25, 0.0, 0.82), 1.7)
    local bz1, bz2 = disc_boxes[base + 4], disc_boxes[base + 5]
    scale_box(bz1, t, 0.055, d + t)
    gfx.move(bz1, x - radius, y, z, 0.0)
    set_mat(bz1, color[1], color[2], color[3], mathx.clamp(alpha * 1.25, 0.0, 0.82), 1.7)
    scale_box(bz2, t, 0.055, d + t)
    gfx.move(bz2, x + radius, y, z, 0.0)
    set_mat(bz2, color[1], color[2], color[3], mathx.clamp(alpha * 1.25, 0.0, 0.82), 1.7)
end

function M.end_discs()
    local used = disc_active * 5
    for i = used + 1, disc_used do
        gfx.park(disc_boxes[i])
    end
    disc_used = used
end

-- ---- Per-frame integration ----

function M.update(dt)
    -- Slash effects.
    local idx = 0
    local keep = {}
    for _, e in ipairs(slash_fx) do
        if e.delay > 0.0 then
            e.delay -= dt
        else
            e.t += dt
        end
        if e.t < e.life then
            keep[#keep + 1] = e
            local p = mathx.clamp(e.t / e.life, 0.0, 1.0)
            local ease = mathx.ease_out(p)
            local fade = (1.0 - p) ^ 1.25
            local alpha = e.alpha * fade
            local r, g, b = e.color[1], e.color[2], e.color[3]
            if e.kind == "arc" then
                local step = e.width / e.segments
                local radius = e.radius * (1.0 + e.expand * ease)
                local slice_w = radius * step * 1.55
                for s = 1, e.segments do
                    if idx >= SLASH_MAX then break end
                    idx += 1
                    local ang = e.yaw - e.width * 0.5 + (s - 0.5) * step
                    local box = slash_boxes[idx]
                    gfx.move(box, e.x + math.sin(ang) * radius, e.y, e.z + math.cos(ang) * radius, ang)
                    scale_box(box, slice_w, e.height, e.thick * 0.86)
                    local grad = 0.72 + 0.28 * math.sin((s - 0.5) / e.segments * math.pi)
                    set_mat(box, r, g, b, alpha * grad, e.em * 1.15)
                end
            elseif e.kind == "ring" then
                local radius = mathx.lerp(e.radius, e.end_radius, ease)
                local step = math.pi * 2.0 / e.segments
                local slice_w = math.max(0.12, radius * step * 1.38)
                local spin = (e.spin or 0.0) * e.t
                for s = 1, e.segments do
                    if idx >= SLASH_MAX then break end
                    idx += 1
                    local ang = (s - 1) * step + spin
                    local box = slash_boxes[idx]
                    gfx.move(box, e.x + math.sin(ang) * radius, e.y, e.z + math.cos(ang) * radius, ang)
                    scale_box(box, slice_w, e.height, e.thick * 0.86)
                    set_mat(box, r, g, b, alpha * 0.85, e.em)
                end
            elseif e.kind == "line" then
                if idx < SLASH_MAX then
                    idx += 1
                    local box = slash_boxes[idx]
                    local cx = e.x + math.sin(e.yaw) * (e.offset + e.length * 0.5)
                    local cz = e.z + math.cos(e.yaw) * (e.offset + e.length * 0.5)
                    gfx.move(box, cx, e.y, cz, e.yaw)
                    scale_box(box, e.line_width, e.height, e.length)
                    set_mat(box, r, g, b, alpha, e.em)
                end
            end
        end
    end
    for i = idx + 1, slash_used do
        gfx.park(slash_boxes[i])
    end
    slash_used = idx
    slash_fx = keep

    -- Dash afterimages.
    local gi = 0
    local gkeep = {}
    for _, g in ipairs(ghosts) do
        g.t += dt
        if g.t < g.life then
            gkeep[#gkeep + 1] = g
            if gi < GHOST_MAX then
                gi += 1
                local p = g.t / g.life
                local box = ghost_boxes[gi]
                gfx.move(box, g.x, 0.84, g.z, g.yaw)
                set_mat(box, g.color[1], g.color[2], g.color[3], g.alpha * (1.0 - p) ^ 1.4, 1.3)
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
    for _, p in ipairs(popups) do
        local sx, sy = project_point(p.x, p.y, p.z, cam, ui.W, ui.H)
        if sx and sy and sx > -80 and sx < ui.W + 80 and sy > -40 and sy < ui.H + 40 then
            local k = p.t / p.life
            local alpha = mathx.clamp((1.0 - k) * 1.7, 0.0, 1.0)
            local scale = p.scale * (0.82 + 0.28 * mathx.ease_out(math.min(1.0, k * 2.5)))
            local tw = ui.text_width(p.text, scale)
            ui.text_shadow(sx - tw * 0.5, sy, scale, p.text, p.r, p.g, p.b, alpha)
        end
    end
end

return M
