-- Starter-kit launcher.
--
-- Run one kit by name:
--   moonlite_app_runner starter-kits --dev-flag kit=platformer --dev-flag autoplay=1 --frames 3600
-- or boot a kit module directly:
--   moonlite_app_runner starter-kits --entry kits/platformer/main --dev-flag autoplay=1 --frames 3600
--
-- Available kits: action, platformer, fps, tps, fighting, rpg, arpg, puzzle, visual_novel,
-- rts, tbs, moba, sim, ccg, metroidvania, roguelike, soulslike, sandbox, battle_royale.

local kit_name = moonlite.dev_flag("kit")
if not kit_name or kit_name == "" then
    kit_name = "platformer"
end

local kit = require("kits/" .. kit_name .. "/main")

local M = {}

function M.on_init()
    local started = kit.on_init()
    if started == false then
        moonlite.log("[starter-kits] unknown kit '" .. tostring(kit_name) .. "'")
    end
end

function M.on_update(dt)
    kit.on_update(dt)
end

return M
