-- Immediate-mode HUD/menu helpers built on moonlite.draw_ui_rect / draw_text.
-- All layouts are in 1280x720 reference pixels but scale with the real viewport size.

local input = require("common/input")

local M = {}

M.W = 1280
M.H = 720
M.mx = 0
M.my = 0
M.clicked = false
M.mouse_down = false
M.inp = nil

function M.begin(inp)
    local w, h = moonlite.viewport()
    M.W = (w and w > 0) and w or 1280
    M.H = (h and h > 0) and h or 720
    if not inp then
        inp = input.poll()
    end
    M.inp = inp
    M.mx = (inp.mouse_x or 0.5) * M.W
    M.my = (inp.mouse_y or 0.5) * M.H
    M.clicked = (math.floor((inp.pressed or 0) % 2) == 1)
    M.mouse_down = (math.floor((inp.buttons or 0) % 2) == 1)
    return M.W, M.H
end

function M.rect(x, y, w, h, r, g, b, a)
    moonlite.draw_ui_rect(x, y, w, h, r or 1, g or 1, b or 1, a or 1)
end

function M.panel(x, y, w, h, alpha, r, g, b)
    M.rect(x, y, w, h, r or 0.03, g or 0.05, b or 0.09, alpha or 0.8)
end

function M.text(x, y, scale, text, r, g, b, a)
    moonlite.draw_text(x, y, scale or 1.0, text, r or 1.0, g or 1.0, b or 1.0, a or 1.0)
end

function M.text_shadow(x, y, scale, text, r, g, b, a)
    moonlite.draw_text(x + 2, y + 2, scale, text, 0.0, 0.0, 0.0, 0.65)
    moonlite.draw_text(x, y, scale, text, r or 1.0, g or 1.0, b or 1.0, a or 1.0)
end

-- Width of the widest line measured with the engine's real UI font (UTF-8 / CJK aware).
function M.text_width(text, scale)
    scale = scale or 1.0
    local s = tostring(text)
    local w = moonlite.measure_text(s, scale)
    if w and w > 0 then
        return w
    end
    -- Fallback estimate when no font is active: built-in atlas advance is 7.2 * scale per ASCII.
    local widest = 0
    for line in string.gmatch(s .. "\n", "(.-)\n") do
        if #line > widest then
            widest = #line
        end
    end
    return widest * 7.2 * scale
end

function M.text_center(y, scale, text, r, g, b, a)
    local x = (M.W - M.text_width(text, scale)) * 0.5
    if x < 0 then x = 0 end
    M.text_shadow(x, y, scale, text, r, g, b, a)
    return x
end

function M.text_right(x_right, y, scale, text, r, g, b, a)
    local x = x_right - M.text_width(text, scale)
    M.text_shadow(x, y, scale, text, r, g, b, a)
    return x
end

-- Wraps text into lines of at most max_chars characters.
function M.wrap(text, max_chars)
    local lines = {}
    for para in string.gmatch(tostring(text) .. "\n", "(.-)\n") do
        if #para <= max_chars then
            lines[#lines + 1] = para
        else
            local line = ""
            for word in string.gmatch(para, "%S+") do
                if #line == 0 then
                    line = word
                elseif #line + 1 + #word <= max_chars then
                    line = line .. " " .. word
                else
                    lines[#lines + 1] = line
                    line = word
                end
            end
            if #line > 0 then
                lines[#lines + 1] = line
            end
        end
    end
    return table.concat(lines, "\n")
end

-- Draws wrapped text and returns the y below the last line.
function M.paragraph(x, y, scale, text, max_chars, r, g, b, a)
    local wrapped = M.wrap(text, max_chars)
    M.text(x, y, scale, wrapped, r, g, b, a)
    local count = 1
    for _ in string.gmatch(wrapped, "\n") do
        count += 1
    end
    return y + count * 12.0 * scale
end

function M.bar(x, y, w, h, frac, r, g, b, br, bg, bb)
    frac = math.clamp(frac, 0.0, 1.0)
    M.rect(x, y, w, h, br or 0.10, bg or 0.13, bb or 0.18, 0.9)
    if frac > 0.0 then
        M.rect(x, y, w * frac, h, r or 0.3, g or 0.9, b or 0.6, 1.0)
    end
end

-- Clickable button. Returns (clicked, hovered).
function M.button(x, y, w, h, label, opts)
    opts = opts or {}
    local hover = M.mx >= x and M.mx <= x + w and M.my >= y and M.my <= y + h
    local active = opts.active ~= false
    local r, g, b = opts.r or 0.10, opts.g or 0.16, opts.b or 0.24
    if not active then
        r, g, b = 0.08, 0.09, 0.11
    elseif hover then
        r, g, b = (opts.hr or 0.18), (opts.hg or 0.30), (opts.hb or 0.44)
    end
    M.rect(x, y, w, h, r, g, b, opts.a or 0.94)
    M.rect(x, y, w, 2, opts.accent_r or 0.25, opts.accent_g or 0.7, opts.accent_b or 0.95, active and 1.0 or 0.3)
    local scale = opts.scale or 1.0
    local tx = x + (w - M.text_width(label, scale)) * 0.5
    local ty = y + (h - 10.0 * scale) * 0.5
    M.text(tx, ty, scale, label, opts.tr or 0.9, opts.tg or 0.96, opts.tb or 1.0, active and 1.0 or 0.4)
    return hover and M.clicked and active, hover
end

-- Standard HUD chrome: title strip + control hints footer.
function M.header(title, right_text)
    M.rect(0, 0, M.W, 42, 0.02, 0.03, 0.06, 0.72)
    M.rect(0, 42, M.W, 2, 0.18, 0.62, 0.86, 0.9)
    M.text_shadow(14, 12, 1.15, title, 0.72, 0.94, 1.0, 1.0)
    if right_text then
        M.text_right(M.W - 14, 14, 1.0, right_text, 0.78, 0.88, 0.96, 1.0)
    end
end

function M.hint(text, r, g, b)
    M.rect(0, M.H - 32, M.W, 32, 0.0, 0.0, 0.0, 0.55)
    M.text(14, M.H - 23, 0.9, text, r or 0.70, g or 0.82, b or 0.92, 0.95)
end

function M.center_panel(title, lines, opts)
    opts = opts or {}
    local bw = opts.w or 620
    local bh = opts.h or 240
    local bx = (M.W - bw) * 0.5
    local by = (M.H - bh) * 0.5
    M.panel(bx, by, bw, bh, 0.88)
    M.rect(bx, by, bw, 4, opts.r or 0.25, opts.g or 0.75, opts.b or 0.95, 1.0)
    M.text(bx + 24, by + 24, 1.8, title, 0.9, 0.97, 1.0, 1.0)
    local y = by + 78
    for i, line in ipairs(lines) do
        M.text(bx + 24, y, 1.05, line, 0.82, 0.9, 0.96, 1.0)
        y += 28
    end
end

return M
