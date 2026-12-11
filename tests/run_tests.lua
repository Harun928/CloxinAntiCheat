dofile("CloxinAntiCheat/shared/presets.lua")
dofile("CloxinAntiCheat/shared/checks.lua")

local function assertTrue(cond, msg)
    if not cond then
        error("ASSERT FAILED: " .. msg)
    end
end
local function assertEq(a, b, msg)
    if a ~= b then
        error("ASSERT FAILED: " .. msg .. " expected " .. tostring(b) .. " got " .. tostring(a))
    end
end

local a = { x = 0, y = 0, z = 0 }
local b = { x = 3, y = 4, z = 0 }
assertEq(CloxinChecks.distance(a, b), 5.0, "distance 3-4-5")
assertEq(CloxinChecks.speedBetween(a, 0, b, 1000), 5.0, "speed m/s")
assertEq(CloxinChecks.speedBetween(a, 1000, b, 1000), 0.0, "zero dt speed")

local tele, speed = CloxinChecks.isTeleport(a, 0, { x = 1000, y = 0, z = 0 }, 1000, 400)
assertTrue(tele and speed > 400, "teleport detected over threshold")
local walkTele = CloxinChecks.isTeleport(a, 0, b, 1000, 400)
assertTrue(not walkTele, "normal movement is not a teleport")

assertTrue(CloxinChecks.isSuddenHeal(100, 200, 100, 50, 20), "instant full heal flagged")
assertTrue(not CloxinChecks.isSuddenHeal(100, 120, 1000, 50, 20), "gradual heal allowed")
assertTrue(not CloxinChecks.isSuddenHeal(150, 140, 1000, 50, 20), "damage is not healing")

local banned = { [12345] = true }
assertTrue(CloxinChecks.isBannedWeapon(12345, banned), "banned weapon hash flagged")
assertTrue(not CloxinChecks.isBannedWeapon(999, banned), "normal weapon allowed")

local hit, pat = CloxinChecks.matchesSuspiciousResource("My_CheatMenu", { "cheat", "aimbot" })
assertTrue(hit and pat == "cheat", "suspicious substring matched case-insensitively")
local miss = CloxinChecks.matchesSuspiciousResource("admin-menu", { "cheat", "aimbot" })
assertTrue(not miss, "benign resource not matched")
local dotted = CloxinChecks.matchesSuspiciousResource("xcheat.y", { "cheat" })
assertTrue(dotted, "plain substring match ignores pattern magic")

local baseCfg = { sampleIntervalMs = 2000, kickThreshold = 30, enableAutoBan = false }
local relaxed, appliedRelaxed = CloxinChecks.applyProfile(baseCfg, "relaxed")
assertTrue(appliedRelaxed, "relaxed preset applied")
assertEq(relaxed.sampleIntervalMs, 3000, "relaxed overrides sample interval")
assertEq(relaxed.kickThreshold, 50, "relaxed overrides kick threshold")
assertEq(relaxed.enableAutoBan, false, "preset never touches enableAutoBan")
assertEq(baseCfg.sampleIntervalMs, 2000, "applyProfile does not mutate the input config")
local unknownCfg, appliedUnknown = CloxinChecks.applyProfile(baseCfg, "does-not-exist")
assertTrue(not appliedUnknown, "unknown preset reported as not applied")
assertEq(unknownCfg.sampleIntervalMs, 2000, "unknown preset keeps config values")

assertTrue(not CloxinChecks.weaponDamageExceeded(888, 10, 0, nil), "no cap means never exceeded")
local overCap, capUsed = CloxinChecks.weaponDamageExceeded(888, 50, 0, { [888] = 40.0 })
assertTrue(overCap and capUsed == 40.0, "per-weapon cap exceeded")
local overGlobal = CloxinChecks.weaponDamageExceeded(888, 50, 30, {})
assertTrue(overGlobal, "global cap exceeded")
assertTrue(not CloxinChecks.weaponDamageExceeded(888, nil, 30, {}), "missing damage never exceeds")

assertTrue(not CloxinChecks.isImpossibleDistance({ x = 0, y = 0, z = 0 }, { x = 900, y = 0, z = 0 }, 1000), "900m claim within limit")
assertTrue(CloxinChecks.isImpossibleDistance({ x = 0, y = 0, z = 0 }, { x = 1500, y = 0, z = 0 }, 1000), "1500m claim impossible")

assertEq(CloxinChecks.verticalSpeed({ x = 0, y = 0, z = 0 }, 0, { x = 0, y = 0, z = 100 }, 2000), 50.0, "vertical speed up")
assertEq(CloxinChecks.verticalSpeed({ x = 0, y = 0, z = 100 }, 0, { x = 0, y = 0, z = 50 }, 2000), -25.0, "vertical speed falling")

assertEq(CloxinChecks.headingDelta(350, 10), 20.0, "heading delta wraps around")
assertEq(CloxinChecks.headingDelta(0, 180), 180.0, "heading delta opposite")
assertTrue(CloxinChecks.isSnap(0, 170, 50, 100, 150), "fast extreme turn is a snap")
assertTrue(not CloxinChecks.isSnap(0, 170, 500, 100, 150), "slow turn is not a snap")

local badWarnings = CloxinChecks.validateConfig({ sampleIntervalMs = 10, kickThreshold = 0, banThreshold = -5, maxDamageDistance = -1, scoreDecayPerMinute = -2 })
assertTrue(#badWarnings >= 4, "invalid config produces warnings")
local goodWarnings = CloxinChecks.validateConfig({ sampleIntervalMs = 2000, kickThreshold = 30, banThreshold = 60, maxDamageDistance = 1000, scoreDecayPerMinute = 1 })
assertEq(#goodWarnings, 0, "valid config produces no warnings")

assertEq(CloxinChecks.verticalDrop({ x = 0, y = 0, z = 300 }, { x = 0, y = 0, z = 200 }), 100.0, "vertical drop amount")

assertTrue(not CloxinChecks.isRateLimited(nil, 1000, 1000), "no previous call is never rate limited")
assertTrue(CloxinChecks.isRateLimited(1000, 1500, 1000), "within cooldown is limited")
assertTrue(not CloxinChecks.isRateLimited(1000, 2000, 1000), "at cooldown boundary is allowed")

local schemaWarnings = CloxinChecks.validateConfig({ sampleIntervalMs = 2000, kickThreshold = 30, banThreshold = 60, maxDamageDistance = 1000, scoreDecayPerMinute = 1, schemaVersion = 99 })
assertTrue(#schemaWarnings >= 1 and string.find(schemaWarnings[1], "schemaVersion", 1, true) ~= nil, "unsupported schema warns")

print("ALL_LUA_TESTS_OK")
