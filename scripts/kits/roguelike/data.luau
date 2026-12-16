-- EMBERDEEP data tables: boons, enemies, bosses, depth themes, room types and wave recipes.
-- Pure data - no engine calls - so the balance can be tuned without touching gameplay code.

local D = {}

-- ---------------------------------------------------------------------------------------------
-- Boons: the run-long build. Each boon stacks up to `max`; `recompute_stats` in main.luau turns
-- the owned levels into derived combat stats. `rarity` 1 = common, 2 = rare, 3 = epic.
-- ---------------------------------------------------------------------------------------------
D.BOONS = {
    { id = "multishot", rarity = 3, max = 3, color = { 0.45, 0.92, 1.0 }, icon = "M" },
    { id = "pierce", rarity = 1, max = 3, color = { 1.0, 0.86, 0.42 }, icon = "P" },
    { id = "ricochet", rarity = 2, max = 3, color = { 0.62, 1.0, 0.62 }, icon = "R" },
    { id = "chain", rarity = 3, max = 3, color = { 0.72, 0.62, 1.0 }, icon = "C" },
    { id = "burn", rarity = 1, max = 3, color = { 1.0, 0.52, 0.22 }, icon = "B" },
    { id = "chill", rarity = 1, max = 2, color = { 0.52, 0.86, 1.0 }, icon = "F" },
    { id = "orbit", rarity = 2, max = 4, color = { 0.95, 0.55, 1.0 }, icon = "O" },
    { id = "dashnova", rarity = 2, max = 2, color = { 1.0, 0.70, 0.30 }, icon = "D" },
    { id = "volatile", rarity = 2, max = 2, color = { 1.0, 0.42, 0.34 }, icon = "V" },
    { id = "vamp", rarity = 1, max = 2, color = { 0.98, 0.32, 0.44 }, icon = "H" },
    { id = "glass", rarity = 3, max = 2, color = { 0.92, 0.98, 1.0 }, icon = "G" },
    { id = "swift", rarity = 1, max = 2, color = { 0.55, 1.0, 0.82 }, icon = "S" },
    { id = "nova", rarity = 1, max = 2, color = { 0.40, 0.80, 1.0 }, icon = "N" },
    { id = "crit", rarity = 2, max = 3, color = { 1.0, 0.92, 0.36 }, icon = "K" },
    { id = "greed", rarity = 1, max = 2, color = { 1.0, 0.80, 0.28 }, icon = "$" },
    { id = "ward", rarity = 2, max = 2, color = { 0.62, 0.90, 1.0 }, icon = "W" },
    { id = "ember", rarity = 1, max = 3, color = { 1.0, 0.60, 0.26 }, icon = "E" },
    { id = "might", rarity = 1, max = 4, color = { 1.0, 0.45, 0.30 }, icon = "+" },
}

D.BOON_BY_ID = {}
for i, b in ipairs(D.BOONS) do
    b.index = i
    D.BOON_BY_ID[b.id] = b
end

D.RARITY_WEIGHT = { 100, 46, 18 }
D.RARITY_COLOR = {
    { 0.78, 0.86, 0.95 },
    { 0.45, 0.82, 1.0 },
    { 1.0, 0.78, 0.32 },
}

-- ---------------------------------------------------------------------------------------------
-- Enemies. Speeds/radii are in world units; damage is per hit before depth scaling.
-- ---------------------------------------------------------------------------------------------
D.ENEMIES = {
    mite = {
        name = "enemy.mite.name", hp = 20, speed = 6.0, radius = 0.38, size = 0.62,
        color = { 0.92, 0.36, 0.26 }, core = { 1.0, 0.82, 0.45 }, damage = 7,
        windup = 0.28, recover = 0.38, cd = 0.55, reach = 1.25, hit_range = 1.65,
        gold = 2, gauge = 2.2,
    },
    spitter = {
        name = "enemy.spitter.name", hp = 34, speed = 3.0, radius = 0.46, size = 0.86,
        color = { 0.24, 0.82, 0.74 }, core = { 0.86, 1.0, 0.95 }, damage = 9,
        windup = 0.44, recover = 0.30, cd = 1.35, reach = 8.5, hit_range = 0.0,
        gold = 3, gauge = 2.6,
    },
    charger = {
        name = "enemy.charger.name", hp = 48, speed = 2.9, radius = 0.56, size = 0.98,
        color = { 0.96, 0.66, 0.20 }, core = { 1.0, 0.96, 0.62 }, damage = 15,
        windup = 0.58, recover = 0.55, cd = 2.1, reach = 8.0, hit_range = 0.0,
        gold = 4, gauge = 3.0,
    },
    bomber = {
        name = "enemy.bomber.name", hp = 26, speed = 6.1, radius = 0.42, size = 0.74,
        color = { 1.0, 0.40, 0.52 }, core = { 1.0, 0.92, 0.62 }, damage = 17,
        windup = 0.62, recover = 0.2, cd = 0.4, reach = 2.0, hit_range = 2.6,
        gold = 3, gauge = 2.4,
    },
    warden = {
        name = "enemy.warden.name", hp = 112, speed = 2.45, radius = 0.82, size = 1.32,
        color = { 0.60, 0.36, 0.98 }, core = { 1.0, 0.74, 0.96 }, damage = 19,
        windup = 0.78, recover = 0.55, cd = 1.4, reach = 3.0, hit_range = 3.25,
        gold = 7, gauge = 4.2,
    },
    shade = {
        name = "enemy.shade.name", hp = 40, speed = 4.3, radius = 0.45, size = 0.84,
        color = { 0.42, 0.48, 0.96 }, core = { 0.82, 0.88, 1.0 }, damage = 13,
        windup = 0.32, recover = 0.45, cd = 2.4, reach = 6.5, hit_range = 1.9,
        gold = 4, gauge = 3.2,
    },
}

D.ENEMY_POOL = { mite = 16, spitter = 6, charger = 5, bomber = 6, warden = 4, shade = 6 }
D.ELITE_HP_MUL = 2.4
D.ELITE_DMG_MUL = 1.3
D.ELITE_SIZE_MUL = 1.28
D.ELITE_GOLD_MUL = 4

-- ---------------------------------------------------------------------------------------------
-- Bosses: one per depth. `patterns` is cycled in order (phase 2 shortens the gaps and adds
-- extra volleys). `phase2` triggers at 50% HP.
-- ---------------------------------------------------------------------------------------------
D.BOSSES = {
    {
        id = "cinder", name = "boss.cinder.name", hp = 520, speed = 2.5, radius = 1.18, size = 1.9,
        color = { 0.96, 0.42, 0.16 }, core = { 1.0, 0.90, 0.52 }, damage = 18,
        patterns = { "slam", "charge", "ring", "summon" },
        summons = { "mite", 3 }, idle = 1.05, p2_idle = 0.70,
    },
    {
        id = "rime", name = "boss.rime.name", hp = 700, speed = 2.7, radius = 1.15, size = 1.85,
        color = { 0.30, 0.74, 0.98 }, core = { 0.90, 0.98, 1.0 }, damage = 19,
        patterns = { "spiral", "lance", "blink", "summon" },
        summons = { "shade", 2 }, idle = 0.95, p2_idle = 0.64,
    },
    {
        id = "hollow", name = "boss.hollow.name", hp = 880, speed = 2.9, radius = 1.25, size = 2.05,
        color = { 0.78, 0.26, 0.92 }, core = { 1.0, 0.84, 0.50 }, damage = 21,
        patterns = { "beams", "nova", "charge", "ring", "summon" },
        summons = { "shade", 3 }, idle = 0.88, p2_idle = 0.58,
    },
}

-- ---------------------------------------------------------------------------------------------
-- Depth themes: palette + lighting per floor.
-- ---------------------------------------------------------------------------------------------
D.THEMES = {
    {
        id = "cinder", name = "depth.1.name", sub = "depth.1.sub",
        clear = { 0.020, 0.012, 0.012 },
        floor = { 0.060, 0.040, 0.036 }, floor_b = { 0.085, 0.052, 0.044 },
        wall = { 0.075, 0.050, 0.046 }, trim = { 1.0, 0.56, 0.20 },
        crystal = { 0.24, 0.86, 0.86 }, crystal_b = { 0.40, 0.62, 1.0 },
        dir = { 0.30, -1.0, 0.42 }, dir_color = { 1.0, 0.80, 0.62 }, dir_intensity = 0.92,
        exposure = 1.0, bloom = 0.44, ssr = 0.16, ibl = 0.58,
        ambient = { 1.0, 0.62, 0.34 },
    },
    {
        id = "rime", name = "depth.2.name", sub = "depth.2.sub",
        clear = { 0.010, 0.016, 0.030 },
        floor = { 0.036, 0.050, 0.074 }, floor_b = { 0.048, 0.068, 0.098 },
        wall = { 0.044, 0.058, 0.088 }, trim = { 0.36, 0.84, 1.0 },
        crystal = { 0.62, 0.52, 1.0 }, crystal_b = { 0.44, 0.88, 1.0 },
        dir = { -0.28, -1.0, 0.38 }, dir_color = { 0.74, 0.88, 1.0 }, dir_intensity = 0.96,
        exposure = 1.0, bloom = 0.46, ssr = 0.20, ibl = 0.62,
        ambient = { 0.46, 0.78, 1.0 },
    },
    {
        id = "hollow", name = "depth.3.name", sub = "depth.3.sub",
        clear = { 0.018, 0.008, 0.026 },
        floor = { 0.052, 0.030, 0.070 }, floor_b = { 0.072, 0.040, 0.096 },
        wall = { 0.060, 0.034, 0.082 }, trim = { 0.98, 0.30, 0.78 },
        crystal = { 1.0, 0.78, 0.32 }, crystal_b = { 0.94, 0.40, 0.86 },
        dir = { 0.24, -1.0, 0.44 }, dir_color = { 0.92, 0.78, 1.0 }, dir_intensity = 0.94,
        exposure = 1.02, bloom = 0.48, ssr = 0.20, ibl = 0.60,
        ambient = { 0.86, 0.46, 1.0 },
    },
}

-- ---------------------------------------------------------------------------------------------
-- Room types (drive door colours, minimap glyphs and rewards).
-- ---------------------------------------------------------------------------------------------
D.ROOM_TYPES = {
    start = { color = { 0.62, 0.72, 0.86 }, glyph = "S", label = "room.start" },
    combat = { color = { 1.0, 0.46, 0.34 }, glyph = "C", label = "room.combat" },
    elite = { color = { 1.0, 0.80, 0.30 }, glyph = "E", label = "room.elite" },
    treasure = { color = { 0.72, 0.52, 1.0 }, glyph = "T", label = "room.treasure" },
    rest = { color = { 0.44, 1.0, 0.66 }, glyph = "R", label = "room.rest" },
    shop = { color = { 0.40, 0.88, 1.0 }, glyph = "$", label = "room.shop" },
    boss = { color = { 1.0, 0.28, 0.52 }, glyph = "B", label = "room.boss" },
}

-- Wave recipes per depth: each entry is { kind, count }. Elite rooms use D.ELITE_WAVES.
D.WAVES = {
    {
        { { "mite", 4 }, { "spitter", 1 } },
        { { "mite", 3 }, { "spitter", 1 } },
        { { "mite", 3 }, { "charger", 1 }, { "bomber", 1 } },
    },
    {
        { { "mite", 3 }, { "spitter", 2 } },
        { { "charger", 1 }, { "bomber", 2 }, { "mite", 2 } },
        { { "shade", 2 }, { "spitter", 1 }, { "mite", 2 } },
    },
    {
        { { "shade", 2 }, { "bomber", 2 } },
        { { "warden", 1 }, { "spitter", 1 }, { "mite", 2 } },
        { { "warden", 1 }, { "charger", 1 }, { "shade", 1 } },
    },
}

D.ELITE_WAVES = {
    { { "charger", 1 }, { "mite", 3 } },
    { { "warden", 1 }, { "bomber", 2 }, { "mite", 2 } },
    { { "shade", 2 }, { "warden", 1 }, { "spitter", 2 } },
}

-- Obstacle layouts. Each entry is a list of { x, z } pillar positions (room half-size is 10).
D.PATTERNS = {
    open = {},
    four = { { -4.6, -4.6 }, { 4.6, -4.6 }, { -4.6, 4.6 }, { 4.6, 4.6 } },
    ring = { { 6.2, 0.0 }, { 3.1, 5.4 }, { -3.1, 5.4 }, { -6.2, 0.0 }, { -3.1, -5.4 }, { 3.1, -5.4 } },
    cross = { { -6.2, -1.9 }, { 6.2, 1.9 }, { -1.9, 6.2 }, { 1.9, -6.2 } },
    pillars = { { -3.6, -3.6 }, { 3.6, -3.6 }, { -3.6, 3.6 }, { 3.6, 3.6 }, { -7.2, 0.0 }, { 7.2, 0.0 } },
    lanes = { { -6.4, -6.4 }, { 6.4, -6.4 }, { -6.4, 6.4 }, { 6.4, 6.4 },
              { -3.2, -7.0 }, { 3.2, -7.0 }, { -3.2, 7.0 }, { 3.2, 7.0 } },
}

D.PATTERN_NAMES = { "open", "four", "ring", "cross", "pillars", "lanes" }

D.PILLAR_RADIUS = 0.92
D.DOOR_HALF = 1.55

-- Ember vents: periodic eruptions in deeper rooms.
D.VENT = {
    cycle = 3.4, idle = 2.0, warn = 0.75, burst = 0.30,
    radius = 1.95, damage = 12,
}

D.DEPTH_COUNT = 3
D.LEGACY_DAMAGE = 0.04
D.LEGACY_HP = 3

return D
