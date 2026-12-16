-- MoonLite starter-kit shared control layer.
--
-- The engine exposes one unified InputState. On web and SDL3 hosts the same controls map to
-- these button bits, so every starter-kit can describe itself with one control scheme:
--
--   move_x / move_y  : WASD / Arrow keys
--   mouse_x / mouse_y: pointer position in [0,1] (top-left origin)
--   look_dx / look_dy: relative mouse look (call moonlite.set_mouse_capture(true))
--   PRIMARY  (bit 0) : Left mouse button / Fire
--   SECONDARY(bit 1) : Right mouse button / Shockwave
--   JUMP     (bit 2) : Space / Dash
--   ABILITY  (bit 3) : F or Q / Flare
--   INTERACT (bit 4) : E / SwitchWeapon
--   UI       (bit 5) : Tab or F1 / ToggleHud
--   ULT      (bit 6) : B / Berserk
--   number keys 1..6 : state.viz (0..5 on the frame a digit was pressed, else -1)

local M = {}

M.PRIMARY = 1
M.SECONDARY = 2
M.JUMP = 4
M.ABILITY = 8
M.INTERACT = 16
M.UI = 32
M.ULT = 64

local function bit_set(mask, bit)
    if not mask or mask < bit then
        return false
    end
    return math.floor(mask / bit) % 2 == 1
end

function M.bit(mask, bit)
    return bit_set(mask, bit)
end

function M.poll()
    local state, available = moonlite.input()
    state.available = available
    return state
end

function M.down(inp, bit)
    return bit_set(inp.buttons, bit)
end

function M.pressed(inp, bit)
    return bit_set(inp.pressed, bit)
end

function M.axis_x(inp)
    return inp.move_x or 0.0
end

function M.axis_y(inp)
    return inp.move_y or 0.0
end

-- Returns the digit 1..6 pressed this frame, or nil.
function M.number(inp)
    local v = inp.viz or -1
    if v and v >= 0 then
        return v + 1
    end
    return nil
end

function M.pointer(inp, width, height)
    local mx = math.clamp(inp.mouse_x or 0.5, 0.0, 1.0)
    local my = math.clamp(inp.mouse_y or 0.5, 0.0, 1.0)
    return mx * width, my * height
end

function M.autoplay()
    return moonlite.dev_flag("autoplay") == "1"
end

function M.flag(name)
    return moonlite.dev_flag(name)
end

return M
