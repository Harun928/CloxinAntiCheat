CloxinConfig = {
    -- Tuning preset: "relaxed" | "standard" | "strict" (see shared/presets.lua).
    -- Applied at startup over the values below; unknown names keep these values.
    profile = "standard",
    -- Sampling and sanity bounds (GTA ped health is 100..200 alive, armour 0..100).
    sampleIntervalMs = 2000,
    maxHealth = 200,
    maxArmour = 100,

    -- Healing / movement heuristics. Keep these generous on a live server and
    -- tune per framework (heals, teleports from other resources are common FP sources).
    maxHealPerSecond = 50,
    healTolerance = 20,
    maxOnFootSpeed = 25,
    maxVehicleSpeed = 95,
    teleportSpeed = 400,

    -- Weapon names (e.g. "WEAPON_MINIGUN") matched against the equipped
    -- weapon the server can see (GetSelectedPedWeapon server alias of
    -- GetCurrentPedWeapon). Empty by default: enable only weapons your
    -- server never legitimately grants.
    bannedWeapons = {},

    -- Plain substrings (case-insensitive) matched against client-reported
    -- resource names. Keep this list tight to avoid false positives.
    suspiciousResourcePatterns = {
        "cheat",
        "aimbot",
        "injector",
        "executor",
    },

    -- Scoring: each violation type can score at most once per cooldown window.
    violationCooldownMs = 10000,
    -- Violation scores decay by this many points per minute of clean time.
    scoreDecayPerMinute = 1,
    weights = {
        invalid_health = 10,
        invalid_armour = 10,
        sudden_heal = 5,
        teleport = 10,
        speed = 5,
        banned_weapon = 15,
        suspicious_resource = 15,
    },
    kickThreshold = 30,
    banThreshold = 60,
    enableAutoBan = false,
}
