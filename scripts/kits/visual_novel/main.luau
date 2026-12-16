-- VISUAL NOVEL (VN) starter-kit: "Last Signal"
--
-- Core loop: strong text presentation with typewriter reveal, branching choices, persistent
-- flags, a backlog history and three distinct endings. Rendered over a moody 3D radio-array
-- diorama whose palette shifts per scene.
--
-- Controls: LMB / SPACE advance text, 1..2 pick a choice, TAB toggle backlog, E toggle auto mode.

local gfx = require("common/gfx")
local input = require("common/input")
local mathx = require("common/mathx")
local test = require("common/test")
local ui = require("common/ui")

local M = {}
local state = {}

local NODES = {
    intro = {
        speaker = "ORBITAL RELAY",
        bg = { 0.012, 0.018, 0.04 },
        text = "The array has been silent for nine years. Tonight, its dish turns on its own and points at a star that is not on any chart.",
        next = "wake",
    },
    wake = {
        speaker = "MIRA",
        bg = { 0.02, 0.02, 0.05 },
        text = "A voice threads through the static. It speaks your name with a pause that sounds almost like relief.",
        next = "choice1",
    },
    choice1 = {
        speaker = "MIRA",
        bg = { 0.03, 0.025, 0.06 },
        text = "The waveform is waiting. What do you do with a signal that knows you?",
        choices = {
            { text = "Answer the signal through the open channel", next = "answer" },
            { text = "Stay hidden and record it for the archive", next = "record" },
        },
    },
    answer = {
        speaker = "MIRA",
        bg = { 0.02, 0.05, 0.075 },
        text = "\"I hear you,\" you say. The static collapses into a single clear tone. Something on the other side takes a breath.",
        next = "middle",
    },
    record = {
        speaker = "MIRA",
        bg = { 0.03, 0.045, 0.05 },
        text = "You keep the microphone muted and let the recorder spin. The voice waits, then begins describing the station from the inside.",
        next = "choice2b",
    },
    middle = {
        speaker = "THE VOICE",
        bg = { 0.025, 0.05, 0.085 },
        text = "\"I have been repeating this message across nine years of light. Every loop, the array closed one gate further.\"",
        next = "choice2",
    },
    choice2b = {
        speaker = "MIRA",
        bg = { 0.028, 0.045, 0.06 },
        text = "The recorder marks a timestamp that has not happened yet. The voice asks whether you will open the outer gate.",
        choices = {
            { text = "Open the outer gate", next = "archive_open" },
            { text = "Seal the array and let the recording stand", next = "end_silence" },
        },
    },
    choice2 = {
        speaker = "MIRA",
        bg = { 0.028, 0.04, 0.08 },
        text = "The outer gate is cycling. You can still choose what the array becomes.",
        choices = {
            { text = "Open the outer gate and answer the signal", next = "end_answered" },
            { text = "Seal the array and keep the silence", next = "end_silence" },
        },
    },
    archive_open = {
        speaker = "SYSTEM",
        bg = { 0.05, 0.03, 0.03 },
        text = "You open the gate with the channel still muted. The light leaves the array, and the archive wakes with an answer that was never given.",
        ending = "archive",
        ending_title = "ENDING B - THE ARCHIVE",
        epilogue = "A signal recorded is still a signal that arrived too late.",
    },
    end_answered = {
        speaker = "THE VOICE",
        bg = { 0.02, 0.07, 0.075 },
        text = "The gate opens. The star answers with a dawn-colored pulse, and across the dark the array finally receives a reply.",
        ending = "answered",
        ending_title = "ENDING A - LAST SIGNAL ANSWERED",
        epilogue = "Nine years of silence end with one question and one answer.",
    },
    end_silence = {
        speaker = "MIRA",
        bg = { 0.02, 0.025, 0.04 },
        text = "The gate seals shut. The waveform softens into a lullaby of static, and the array rests, holding its secret.",
        ending = "silence",
        ending_title = "ENDING C - SILENCE KEPT",
        epilogue = "Not every signal asks to be answered. Some only ask to be heard.",
    },
}

local function enter_node(id)
    local node = NODES[id]
    if not node then return end
    state.node_id = id
    state.node = node
    state.shown_chars = 0
    state.char_timer = 0.0
    state.auto_timer = 0.0
    state.choice_selected = nil
    state.flags[#state.flags + 1] = { speaker = node.speaker or "", text = node.text }
    if #state.flags > 12 then table.remove(state.flags, 1) end
    if node.bg then
        moonlite.set_clear_color(node.bg[1], node.bg[2], node.bg[3], 1.0)
    end
    gfx.emit(0.0, 2.2, -1.0, 20, 0.4, 0.85, 1.0, 0.5, 2.5, 0.14, 0.9)
    gfx.tone(0.0, 1.8, 0.0, 330.0 + math.random() * 160.0, 0.22, 0.22)
    state.scene_tint = node.bg or { 0.02, 0.03, 0.06 }
end

local function text_complete()
    return state.shown_chars >= #state.node.text
end

local function choose(index)
    local choices = state.node.choices
    if not choices or not choices[index] then return end
    state.choices_made += 1
    local c = choices[index]
    if c.flag then state.flags[c.flag] = true end
    gfx.tone(0.0, 1.8, 0.0, 520.0, 0.12, 0.35)
    enter_node(c.next)
end

local function advance()
    if state.node.choices then
        return
    end
    if not text_complete() then
        state.shown_chars = #state.node.text
        return
    end
    if state.node.ending then
        return
    end
    if state.node.next then
        enter_node(state.node.next)
    end
end

local function update_story(inp, dt)
    local node = state.node
    -- Typewriter reveal.
    if state.shown_chars < #node.text then
        state.char_timer += dt * 75.0
        local new_chars = math.floor(state.char_timer)
        if new_chars > 0 then
            state.char_timer -= new_chars
            state.shown_chars = math.min(#node.text, state.shown_chars + new_chars)
        end
    end

    if input.pressed(inp, input.UI) then
        state.show_backlog = not state.show_backlog
    end
    if input.pressed(inp, input.INTERACT) then
        state.auto_mode = not state.auto_mode
    end

    if state.show_backlog then
        if input.pressed(inp, input.JUMP) or input.pressed(inp, input.PRIMARY) then
            state.show_backlog = false
        end
        return
    end

    if state.end_panel then
        return
    end

    -- Ending reached: wait for text, then present the ending card.
    if node.ending and text_complete() then
        state.end_timer = (state.end_timer or 0.0) + dt
        if state.end_timer > 0.5 then
            state.end_panel = true
            state.ending = node.ending
            if state.autoplay then
                test.pass(string.format("ending=%s choices=%d time=%.1fs", node.ending, state.choices_made, state.time))
            end
        end
        return
    end

    if state.autoplay then
        if node.choices then
            if text_complete() and state.autoplay_choice_timer == nil then
                state.autoplay_choice_timer = 0.25
            end
            if state.autoplay_choice_timer then
                state.autoplay_choice_timer -= dt
                if state.autoplay_choice_timer <= 0.0 then
                    state.autoplay_choice_timer = nil
                    choose(1) -- answer the signal, then open the gate -> Ending A
                end
            end
        elseif text_complete() and not node.ending then
            state.auto_wait = (state.auto_wait or 0.0) + dt
            if state.auto_wait > 0.25 then
                state.auto_wait = 0.0
                advance()
            end
        elseif node.ending and text_complete() then
            -- handled above
        elseif node.next or true then
            -- speed up typewriter during autoplay
            state.shown_chars = #node.text
        end
        return
    end

    if node.choices then
        if text_complete() then
            local num = input.number(inp)
            if num and num >= 1 and num <= #node.choices then
                choose(num)
                return
            end
            if input.pressed(inp, input.JUMP) and #node.choices == 1 then
                choose(1)
            end
        elseif input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP) then
            state.shown_chars = #node.text
        end
    else
        if input.pressed(inp, input.PRIMARY) or input.pressed(inp, input.JUMP) then
            advance()
        end
        if state.auto_mode and text_complete() then
            state.auto_timer += dt
            if state.auto_timer > 2.4 then
                state.auto_timer = 0.0
                advance()
            end
        end
    end
end

local function update_visuals(dt)
    -- Slow drift camera across the radio array diorama.
    local cam_x = math.sin(state.time * 0.18) * 0.8
    moonlite.set_camera(cam_x, 2.1, 6.2, cam_x * 0.4, 1.5, 0.0)
    moonlite.set_listener(0.0, 1.5, 0.0, 0.0, 0.0, -1.0)

    -- Signal core pulses with dialogue rhythm.
    local pulse = 0.5 + 0.5 * math.sin(state.time * 3.2)
    local tint = state.scene_tint
    gfx.set_color(state.orb, 0.35 + tint[1] * 4.0, 0.7 + tint[2] * 3.0, 0.95, 1.0)
    gfx.set_emissive(state.orb, 0.65 + pulse * 0.5)
    gfx.move(state.orb, 0.0, 2.2 + math.sin(state.time * 1.6) * 0.12, -1.2, state.time * 0.6)
    -- Concentric signal rings.
    for i, ring in ipairs(state.rings) do
        local s = 1.0 + ((state.time * 0.35 + i * 0.24) % 1.0) * 2.2
        local alpha = 1.0 - ((state.time * 0.35 + i * 0.24) % 1.0)
        gfx.move_q(ring, 0.0, 2.2, -1.2, 0.7071, 0.0, 0.0, 0.7071)
        gfx.set_alpha(ring, alpha * 0.35)
        -- scale changes are not batched; rings stay fixed size, ring pulse reads through alpha
    end
    -- Dish slowly rotating toward the unknown star.
    gfx.move(state.dish, 2.8, 1.5, -2.0, state.time * 0.22)
    gfx.move(state.dish_feed, 2.8 + math.cos(state.time * 0.22) * 0.5, 2.4, -2.0 + math.sin(state.time * 0.22) * 0.5, state.time * 0.22)
    -- Signal particles.
    if math.floor(state.time * 6.0) ~= state.last_emit_tick then
        state.last_emit_tick = math.floor(state.time * 6.0)
        gfx.emit(0.0, 2.2, -1.2, 2, 0.4, 0.8, 1.0, 0.3, 1.4, 0.10, 1.2)
    end
    gfx.light(0.0, 2.4, 0.5, 10.0, 0.4, 0.72, 1.0, 2.6)
    gfx.light(2.8, 2.2, -1.2, 7.0, 0.7, 0.55, 1.0, 1.8)
end

local function draw_ui(inp)
    local node = state.node
    ui.header("VISUAL NOVEL - LAST SIGNAL",
              string.format("AUTO %s   BACKLOG %s", state.auto_mode and "ON" or "OFF", state.show_backlog and "ON" or "OFF"))

    if state.show_backlog then
        ui.panel(120, 90, ui.W - 240, ui.H - 180, 0.9)
        ui.text(140, 106, 1.2, "BACKLOG", 0.85, 0.95, 1.0, 1.0)
        local y = 144
        for i, entry in ipairs(state.flags) do
            local line = string.format("%s: %s", entry.speaker, entry.text)
            local wrapped = ui.wrap(line, 105)
            ui.text(140, y, 0.85, wrapped, 0.78, 0.86, 0.94, 1.0)
            local lines = 1
            for _ in string.gmatch(wrapped, "\n") do lines += 1 end
            y += lines * 16 + 10
            if y > ui.H - 120 then break end
        end
        ui.text(140, ui.H - 110, 0.85, "TAB / SPACE to close backlog", 0.65, 0.78, 0.9, 1.0)
        return
    end

    -- Dialogue box.
    local box_h = node.choices and 270 or 190
    local bx, by, bw = 80, ui.H - box_h - 48, ui.W - 160
    ui.panel(bx, by, bw, box_h, 0.86)
    ui.rect(bx, by, 4, box_h, 0.35, 0.8, 1.0, 0.95)
    ui.text(bx + 24, by + 18, 1.15, node.speaker or "", 0.55, 0.88, 1.0, 1.0)
    local shown = string.sub(node.text, 1, math.min(#node.text, state.shown_chars))
    local wrapped = ui.wrap(shown, 88)
    local text_y = by + 52
    local lines = 1
    for _ in string.gmatch(wrapped, "\n") do lines += 1 end
    ui.text(bx + 24, text_y, 1.08, wrapped, 0.92, 0.95, 0.99, 1.0)
    -- Prompt arrow.
    if text_complete() and not node.choices and not node.ending then
        ui.text(bx + bw - 46, by + box_h - 34, 1.1, ">", 0.55, 0.88, 1.0, 0.8 + 0.2 * math.sin(state.time * 6.0))
    end

    if node.choices and text_complete() then
        local cy = by + 62 + (lines - 1) * 18
        cy = math.max(cy, by + 86)
        for i, c in ipairs(node.choices) do
            local label = string.format("%d) %s", i, c.text)
            local clicked = ui.button(bx + 24, cy + (i - 1) * 54, math.min(bw - 48, 760), 44, label, { scale = 0.95 })
            if clicked then
                state.pending_choice = i
            end
        end
    end

    if state.end_panel then
        ui.panel(260, 140, ui.W - 520, 220, 0.92)
        ui.rect(260, 140, ui.W - 520, 4, 0.4, 0.85, 1.0, 1.0)
        ui.text_center(176, 1.8, node.ending_title, 0.85, 0.97, 1.0, 1.0)
        ui.text_center(236, 1.05, node.epilogue, 0.82, 0.9, 0.96, 1.0)
        ui.text_center(300, 0.95, string.format("Choices made: %d   Endings found: 1 / 3", state.choices_made), 0.7, 0.82, 0.92, 1.0)
    else
        ui.hint("LMB/SPACE advance   1/2 choose   TAB backlog   E auto mode")
    end
end

function M.on_init()
    test.init("visual_novel")
    state = {
        time = 0.0,
        autoplay = input.autoplay(),
        flags = {},
        choices_made = 0,
        auto_mode = false,
        show_backlog = false,
        scene_tint = { 0.02, 0.03, 0.06 },
    }
    test.started = true
    gfx.setup({
        clear = { 0.012, 0.018, 0.04 },
        dir = { 0.25, -1.0, 0.35 },
        dir_color = { 0.75, 0.84, 1.0 },
        dir_intensity = 1.25,
        exposure = 1.15,
        bloom = 0.65,
        ibl = 0.85,
    })
    -- Radio array diorama: floor, horizon pillars, dish, orb core, rings.
    gfx.box(0.0, -0.3, -1.0, 16.0, 0.5, 10.0, 0.045, 0.055, 0.085, { roughness = 0.8, emissive = 0.16 })
    for i = 0, 7 do
        local x = -7.0 + i * 2.0
        local h = 1.8 + (i % 3) * 1.1
        gfx.box(x, h * 0.5, -4.2, 0.8, h, 0.8, 0.06, 0.075, 0.12, { emissive = 0.18, roughness = 0.7 })
        if i % 2 == 0 then
            gfx.box(x, h + 0.1, -4.2, 0.3, 0.2, 0.3, 0.4, 0.75, 1.0, { emissive = 0.9 })
        end
    end
    gfx.box(0.0, 0.05, -1.0, 4.0, 0.06, 0.16, 0.3, 0.7, 1.0, { emissive = 0.8 })
    state.orb = gfx.box(0.0, 2.2, -1.2, 0.7, 0.7, 0.7, 0.4, 0.8, 1.0,
                        { emissive = 0.85, roughness = 0.25, light = { 0.4, 0.75, 1.0, 2.8, 10.0 } })
    state.rings = {}
    for i = 1, 3 do
        local ring = gfx.box(0.0, 2.2, -1.2, 3.2 + i * 0.5, 3.2 + i * 0.5, 0.06, 0.35, 0.75, 1.0,
                             { emissive = 0.9, alpha = 0.16, roughness = 0.2 })
        state.rings[i] = ring
    end
    state.dish = gfx.box(2.8, 1.5, -2.0, 2.2, 0.22, 2.2, 0.16, 0.22, 0.32, { emissive = 0.28, roughness = 0.45 })
    state.dish_feed = gfx.box(3.3, 2.4, -2.0, 0.24, 0.7, 0.24, 0.85, 0.9, 1.0, { emissive = 0.8 })
    enter_node("intro")
    if state.autoplay then
        state.shown_chars = #state.node.text
    end
end

function M.on_update(dt)
    local inp = input.poll()
    gfx.update()
    gfx.begin()
    state.time += dt
    update_story(inp, dt)
    if state.pending_choice and state.node.choices and text_complete() then
        local pick = state.pending_choice
        state.pending_choice = nil
        choose(pick)
    end
    update_visuals(dt)
    gfx.commit()
    ui.begin(inp)
    draw_ui(inp)
    if state.autoplay then test.watchdog(45.0) end
end

return M
