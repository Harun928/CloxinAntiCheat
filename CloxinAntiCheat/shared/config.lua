CloxinConfig = {
    -- Tuning preset: "relaxed" | "standard" | "strict" (see shared/presets.lua).
    -- Applied at startup over the values below; unknown names keep these values.
    profile = "standard",
    -- Config schema version. validateConfig warns when this is present
    -- but unsupported; absent means a legacy (pre-v10) config, defaults apply.
    schemaVersion = 1,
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
    -- Sustained upward vertical speed on foot (noclip/fly style movement):
    enableNoclipCheck = true,
    maxVerticalSpeed = 20,
    -- Large vertical drops with no health/armour loss between samples:
    enableFallCheck = true,
    fallDropThresholdM = 40,
    fallHealthTolerance = 5,
    maxRecentViolations = 100,
    noclipMinConsecutiveSamples = 3,
    -- Server-side player-invincible flag (GetPlayerInvincible). Opt-in:
    -- spawn protection and admin states legitimately set this.
    enableInvincibleCheck = false,

    -- Entity-creation flood protection (opt-in: enable only after staging,
    -- creation attribution relies on the event source being the creator):
    enableEntitySpam = false,
    entitySpamWindowMs = 10000,
    maxEntitiesPerWindow = 30,
    -- Per-type creation limits override the global one (1=ped, 2=vehicle, 3=object):
    entityTypeLimits = { [1] = 30, [2] = 10, [3] = 100 },
    -- Entity model names that may never be created (matched via GetEntityModel):
    blockedEntityModels = {},

    -- Explosion blocking by type id (0=grenade, 4=rocket, 5=tank shell, ...):
    blockedExplosionTypes = {},
    maxExplosionDamageScale = 0,
    enableExplosionRateCheck = true,
    maxExplosionsPerSecond = 10,

    -- Ped model names that are never legitimately used by players here:
    blacklistedPedModels = {},

    -- weaponDamageEvent damage cap (0 = disabled). Values are
    -- weapon-specific in GTA, so only enable with a tested threshold.
    maxWeaponDamage = 0,
    -- Per-weapon caps override the global cap, e.g. { WEAPON_RPG = 100.0 }:
    maxWeaponDamageByWeapon = {},
    -- Resource-name substrings whose start is canceled (onResourceStarting):
    blockedResourceStartPatterns = {},
    -- Cancel client-originated giveWeaponEvent attempts (opt-in).
    blockClientGiveWeapon = false,
    -- Statistical aimbot suspicion from weaponDamageEvent headshots.
    -- Opt-in only: skilled players exist, so this scores slowly and
    -- should be log-reviewed before any automatic action is trusted.
    enableAimbotHeuristic = false,
    -- Damage-event flood / impossible-hit-rate guard (fixed 1s window):
    enableDamageRateCheck = true,
    maxDamageEventsPerSecond = 80,
    -- Damage claimed from farther than this (attacker ped to victim
    -- entity, both read server-side at event time) is impossible.
    enableDamageDistanceCheck = true,
    -- Godmode suspicion: many damage events targeted at a player while
    -- their combined health+armour never drops between samples. Opt-in.
    enableGodmodeCheck = false,
    godmodeMinDamageEvents = 10,
    godmodeHealthTolerance = 5,
    -- Vehicle godmode suspicion: many damage events targeted at the
    -- player's vehicle while its health never drops between samples. Opt-in.
    enableVehicleGodmodeCheck = false,
    vehicleGodmodeMinDamageEvents = 10,
    vehicleGodmodeHealthTolerance = 5,
    maxDamageDistance = 1000,
    -- Per-weapon distance caps override the global cap, e.g. { WEAPON_PISTOL = 100.0 }:
    maxDamageDistanceByWeapon = {},
    enableDeadAttackerCheck = true,
    enableDamageBucketCheck = true,
    aimbotWindowMs = 60000,
    aimbotMinHeadshots = 20,
    aimbotHeadshotRatio = 0.8,
    headBoneId = 31086,
    -- Heading-snap suspicion: repeated extreme heading jumps between
    -- consecutive damage events. Opt-in and statistical (silent aim
    -- does not rotate the ped, so this only catches snap-style aimbots).
    enableSnapHeuristic = false,
    snapIntervalMs = 100,
    snapAngleDeg = 150,
    snapCountWindowMs = 60000,
    snapMinCount = 10,
    -- Optional screenshot evidence via screenshot-basic (server export)
    -- when a violation reaches the kick threshold. Per-player cooldown applies.
    enableScreenshotEvidence = false,
    screenshotCooldownMs = 60000,

    -- Bounds for the client resource-report surface:
    maxReportedResources = 256,
    reportResourcesCooldownMs = 5000,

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
        entity_spam = 10,
        explosion_abuse = 10,
        explosion_spam = 10,
        fall_bypass = 10,
        blocked_entity = 10,
        unowned_weapon = 15,
        heartbeat_mismatch = 10,
        dead_attacker = 10,
        blacklisted_ped = 10,
        damage_anomaly = 10,
        give_weapon = 10,
        aimbot_suspect = 5,
        rapid_fire = 10,
        impossible_distance = 10,
        godmode_suspect = 10,
        noclip_suspect = 10,
        invincible_flag = 15,
        snap_suspect = 5,
        vehicle_godmode_suspect = 10,
    },
    kickThreshold = 30,
    banThreshold = 60,
    enableAutoBan = false,
    -- External inventory checker resource exposing IsWeaponOwned(playerId, weaponHash) -> true/false/nil.
    -- Empty disables the ownership check. Nil (unknown) never scores.
    weaponOwnershipExport = "",
    -- Persist violation scores by license identifier across reconnects,
    -- and reject a second simultaneous session for the same license:
    persistScores = true,
    commandCooldownMs = 1000,
    -- Client heartbeat cross-check against server-sampled state:
    enableHeartbeatCheck = true,
    heartbeatIntervalMs = 5000,
    heartbeatToleranceM = 25,
    heartbeatHealthTolerance = 75,
    enableDuplicateSessionCheck = true,
}
