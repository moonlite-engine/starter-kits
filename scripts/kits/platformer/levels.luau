-- LANTERN SKYWAY stage data.
-- Three handcrafted twilight stages: static platforms, moving ferries/lifts, bounce pads,
-- spikes, shadow wisps, 8 starlight shards, lantern checkpoints and the moon gate.
-- All coordinates are authored directly: x grows to the right, y grows upward.

local L = {}

local function pk(x0, x1, top) return { x0 = x0, x1 = x1, top = top } end
local function mv(cx, half, top, dx, dy, speed, phase)
    return { cx = cx, half = half, top = top, dx = dx, dy = dy, speed = speed, phase = phase }
end
local function sp(x0, x1, top) return { x0 = x0, x1 = x1, top = top } end
local function sh(x, y) return { x = x, y = y } end
local function wisp(x0, x1, y, speed, phase) return { x0 = x0, x1 = x1, y = y, speed = speed, phase = phase } end
local function cp(x, top) return { x = x, top = top } end

L.stages = {
    {
        id = "twilight_causeway",
        title = "TWILIGHT CAUSEWAY",
        subtitle = "STAGE I  -  DUSK ROAD",
        length = 84.0,
        target_time = 18.0,
        start = { x = 2.8, y = 0.52 },
        theme = {
            -- 14 vertical sky bands, top (zenith) -> bottom (cloud sea below the horizon).
            sky = {
                { 0.004, 0.005, 0.020 },
                { 0.004, 0.005, 0.022 },
                { 0.005, 0.006, 0.026 },
                { 0.006, 0.007, 0.031 },
                { 0.008, 0.009, 0.038 },
                { 0.011, 0.010, 0.047 },
                { 0.018, 0.013, 0.060 },
                { 0.032, 0.018, 0.076 },
                { 0.060, 0.024, 0.090 },
                { 0.155, 0.038, 0.098 },
                { 0.340, 0.078, 0.092 },
                { 0.600, 0.180, 0.082 },
                { 0.300, 0.075, 0.084 },
                { 0.070, 0.026, 0.078 },
            },
            trim = { 0.88, 0.52, 0.18 },
            accent = { 0.90, 0.30, 0.20 },
            accent2 = { 0.22, 0.62, 0.86 },
            plat_top = { 0.045, 0.045, 0.095 },
            plat_body = { 0.025, 0.028, 0.065 },
            plat_under = { 0.012, 0.014, 0.038 },
            far = { 0.036, 0.030, 0.088 },
            mid = { 0.026, 0.024, 0.070 },
            near = { 0.015, 0.014, 0.045 },
            moon = { 0.95, 0.68, 0.36 },
            cloud = { 0.11, 0.055, 0.12 },
            mist = { 0.20, 0.07, 0.15 },
            decor_style = 1,
        },
        platforms = {
            pk(0.0, 11.0, 0.0),
            pk(14.2, 21.5, 0.0),
            pk(23.8, 29.8, 1.2),
            pk(32.8, 40.2, 2.2),
            pk(48.0, 55.2, 2.2),
            pk(57.8, 64.0, 3.0),
            pk(66.6, 72.0, 3.8),
            pk(74.4, 84.0, 3.8),
        },
        movers = {
            mv(44.1, 1.35, 2.25, 1.45, 0.0, 1.15, 0.0),
        },
        spikes = {
            sp(34.3, 35.0, 2.2),
        },
        pads = {
            { x = 37.0, top = 2.2, power = 15.8 },
        },
        shards = {
            sh(7.6, 1.55),
            sh(17.8, 1.60),
            sh(26.8, 2.75),
            sh(37.0, 6.85),
            sh(44.1, 4.15),
            sh(51.6, 4.05),
            sh(65.1, 4.35),
            sh(76.6, 4.45),
        },
        wisps = {
            wisp(58.6, 63.0, 4.95, 1.45, 0.0),
        },
        checkpoints = {
            cp(50.2, 2.2),
            cp(68.2, 3.8),
        },
        goal = { x = 80.2, top = 3.8 },
        moon = { x = 66.0, y = 20.0, r = 3.4 },
    },
    {
        id = "lantern_canopy",
        title = "LANTERN CANOPY",
        subtitle = "STAGE II  -  JADE GARDEN",
        length = 88.0,
        target_time = 21.0,
        start = { x = 2.8, y = 0.52 },
        theme = {
            sky = {
                { 0.003, 0.006, 0.020 },
                { 0.003, 0.007, 0.023 },
                { 0.004, 0.008, 0.027 },
                { 0.005, 0.010, 0.032 },
                { 0.006, 0.012, 0.038 },
                { 0.008, 0.015, 0.046 },
                { 0.010, 0.019, 0.055 },
                { 0.014, 0.026, 0.066 },
                { 0.019, 0.036, 0.078 },
                { 0.028, 0.056, 0.086 },
                { 0.050, 0.095, 0.092 },
                { 0.100, 0.175, 0.098 },
                { 0.260, 0.280, 0.105 },
                { 0.045, 0.070, 0.070 },
            },
            trim = { 0.42, 0.86, 0.62 },
            accent = { 0.90, 0.58, 0.20 },
            accent2 = { 0.34, 0.68, 0.92 },
            plat_top = { 0.035, 0.070, 0.075 },
            plat_body = { 0.018, 0.040, 0.050 },
            plat_under = { 0.010, 0.022, 0.030 },
            far = { 0.020, 0.052, 0.062 },
            mid = { 0.018, 0.046, 0.056 },
            near = { 0.010, 0.028, 0.035 },
            moon = { 0.72, 0.90, 0.68 },
            cloud = { 0.045, 0.11, 0.115 },
            mist = { 0.06, 0.16, 0.14 },
            decor_style = 2,
        },
        platforms = {
            pk(0.0, 10.0, 0.0),
            pk(13.3, 20.0, 1.0),
            pk(24.5, 30.5, 1.8),
            pk(37.0, 44.0, 2.6),
            pk(46.7, 52.5, 3.4),
            pk(58.8, 66.0, 3.4),
            pk(68.8, 74.0, 4.2),
            pk(77.2, 88.0, 5.0),
        },
        movers = {
            mv(33.75, 1.35, 1.60, 0.0, 1.10, 1.50, 0.20),
            mv(55.40, 1.40, 3.40, 1.25, 0.0, 1.30, 0.0),
        },
        spikes = {
            sp(41.2, 42.0, 2.6),
        },
        pads = {
            { x = 17.4, top = 1.0, power = 16.2 },
        },
        shards = {
            sh(7.0, 1.55),
            sh(15.5, 2.55),
            sh(17.4, 6.10),
            sh(27.8, 4.45),
            sh(33.75, 5.95),
            sh(39.5, 4.15),
            sh(55.4, 5.85),
            sh(81.6, 6.65),
        },
        wisps = {
            wisp(27.2, 30.0, 5.25, 1.50, 0.7),
            wisp(38.4, 43.2, 4.85, 1.60, 1.9),
            wisp(62.4, 65.4, 5.65, 1.70, 0.4),
        },
        checkpoints = {
            cp(48.8, 3.4),
            cp(60.8, 3.4),
            cp(79.6, 5.0),
        },
        goal = { x = 84.0, top = 5.0 },
        moon = { x = 68.0, y = 21.5, r = 3.2 },
    },
    {
        id = "moonfall_spire",
        title = "MOONFALL SPIRE",
        subtitle = "STAGE III  -  THE LAST EAVE",
        length = 101.5,
        target_time = 25.0,
        start = { x = 2.8, y = 0.52 },
        theme = {
            sky = {
                { 0.005, 0.003, 0.022 },
                { 0.006, 0.004, 0.026 },
                { 0.007, 0.005, 0.031 },
                { 0.009, 0.006, 0.037 },
                { 0.012, 0.008, 0.044 },
                { 0.016, 0.010, 0.054 },
                { 0.022, 0.012, 0.066 },
                { 0.031, 0.015, 0.081 },
                { 0.046, 0.019, 0.096 },
                { 0.078, 0.023, 0.108 },
                { 0.135, 0.030, 0.112 },
                { 0.240, 0.048, 0.106 },
                { 0.430, 0.100, 0.088 },
                { 0.150, 0.040, 0.086 },
            },
            trim = { 0.86, 0.42, 0.22 },
            accent = { 0.48, 0.46, 0.88 },
            accent2 = { 0.88, 0.60, 0.28 },
            plat_top = { 0.055, 0.040, 0.085 },
            plat_body = { 0.030, 0.022, 0.055 },
            plat_under = { 0.015, 0.012, 0.035 },
            far = { 0.038, 0.022, 0.078 },
            mid = { 0.032, 0.020, 0.070 },
            near = { 0.017, 0.012, 0.040 },
            moon = { 0.95, 0.46, 0.32 },
            cloud = { 0.11, 0.04, 0.12 },
            mist = { 0.18, 0.05, 0.14 },
            decor_style = 3,
        },
        platforms = {
            pk(0.0, 9.5, 0.0),
            pk(13.1, 18.8, 1.4),
            pk(22.2, 28.0, 2.8),
            pk(35.0, 40.8, 3.0),
            pk(44.3, 49.2, 4.2),
            pk(56.8, 63.8, 5.0),
            pk(65.8, 72.5, 7.8),
            pk(80.8, 87.2, 8.4),
            pk(90.2, 101.5, 8.8),
        },
        movers = {
            mv(31.60, 1.30, 2.90, 1.15, 0.0, 1.40, 0.0),
            mv(53.00, 1.30, 3.00, 0.0, 1.35, 1.50, 0.40),
            mv(75.80, 1.35, 7.80, 1.30, 0.0, 1.45, 0.80),
        },
        spikes = {
            sp(37.2, 38.0, 3.0),
            sp(84.5, 85.2, 8.4),
        },
        pads = {
            { x = 62.0, top = 5.0, power = 16.8 },
        },
        shards = {
            sh(6.6, 1.55),
            sh(16.0, 2.95),
            sh(25.4, 4.35),
            sh(31.6, 4.95),
            sh(53.0, 6.90),
            sh(62.0, 10.10),
            sh(75.8, 9.90),
            sh(95.0, 10.35),
        },
        wisps = {
            wisp(35.8, 40.0, 5.55, 1.55, 1.2),
            wisp(57.2, 60.8, 6.95, 1.55, 0.1),
            wisp(83.0, 86.6, 10.55, 1.65, 2.2),
        },
        checkpoints = {
            cp(46.4, 4.2),
            cp(68.0, 7.8),
            cp(82.2, 8.4),
        },
        goal = { x = 96.4, top = 8.8 },
        moon = { x = 86.0, y = 24.0, r = 3.8 },
    },
}

L.COUNT = #L.stages

function L.get(index)
    return L.stages[index]
end

return L
