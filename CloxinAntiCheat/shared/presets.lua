-- Tuning presets applied on top of shared/config.lua at startup.
-- Set CloxinConfig.profile in config.lua to "relaxed", "standard" or "strict".
-- Presets never touch enableAutoBan: that stays an explicit operator choice.
CloxinPresets = {
    relaxed = {
        sampleIntervalMs = 3000,
        maxHealPerSecond = 100,
        healTolerance = 40,
        maxOnFootSpeed = 35,
        maxVehicleSpeed = 120,
        teleportSpeed = 600,
        violationCooldownMs = 20000,
        kickThreshold = 50,
        banThreshold = 999,
    },
    standard = {
        sampleIntervalMs = 2000,
        maxHealPerSecond = 50,
        healTolerance = 20,
        maxOnFootSpeed = 25,
        maxVehicleSpeed = 95,
        teleportSpeed = 400,
        violationCooldownMs = 10000,
        kickThreshold = 30,
        banThreshold = 60,
    },
    strict = {
        sampleIntervalMs = 1000,
        maxHealPerSecond = 25,
        healTolerance = 10,
        maxOnFootSpeed = 18,
        maxVehicleSpeed = 75,
        teleportSpeed = 250,
        violationCooldownMs = 5000,
        kickThreshold = 20,
        banThreshold = 40,
    },
}
