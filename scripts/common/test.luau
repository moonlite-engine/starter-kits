-- Headless autoplay verification helpers.
-- Each kit logs exactly one line on completion:
--   [selftest] PASS <kit> <detail>
-- The repository test runner greps for that marker.

local M = {}

M.current = ""
M.done = false

function M.init(name)
    M.current = name
    M.done = false
    M.started = false
end

function M.log(msg)
    moonlite.log("[" .. tostring(M.current) .. "] " .. tostring(msg))
end

function M.pass(detail)
    if M.done then
        return
    end
    M.done = true
    moonlite.log("[selftest] PASS " .. M.current .. (detail and (" " .. tostring(detail)) or ""))
end

function M.fail(detail)
    if M.done then
        return
    end
    M.done = true
    moonlite.log("[selftest] FAIL " .. M.current .. (detail and (" " .. tostring(detail)) or ""))
end

function M.check(cond, detail)
    if cond then
        M.pass(detail)
    else
        M.fail(detail or "condition false")
    end
end

-- Fails if autoplay has run too long without reaching a result.
function M.watchdog(seconds)
    if M.done or not M.started then
        return
    end
    if (moonlite.time() or 0.0) > seconds then
        M.fail("timeout after " .. tostring(seconds) .. "s")
    end
end

return M
