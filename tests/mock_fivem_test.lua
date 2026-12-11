-- Mock FiveM server environment: loads the real resource scripts in
-- manifest order with stubbed natives, then exercises handlers end to end.
-- This catches nil-call and logic errors without a live FXServer; it does
-- NOT prove the natives exist on a real build (see README limitations).

local mockNow = 100000
local mockCoords = { x = 0, y = 0, z = 0 }
local mockVictimCoords = { x = 0, y = 0, z = 0 }
local mockHealth = 150
local mockVehicleHealth = 500
local mockArmour = 50
local mockWeapon = 1
local mockPedModel = 111
local mockInvincible = false
local mockHeading = 0
local mockVehicle = 0
local dropCalls = {}
local savedFiles = {}
local handlers = {}
local commands = {}
local exportFns = {}
local deferralDone = "__unset__"

function GetCurrentResourceName() return "CloxinAntiCheat" end
function LoadResourceFile(res, file)
    if file == "shared/config.lua" then
        return 'CloxinConfig.bannedWeapons = { "WEAPON_TEST" }'
    end
    return "{}"
end
function SaveResourceFile(res, file, data, len) savedFiles[file] = data; return true end
json = { encode = function(v) return "{}" end, decode = function(s) return {} end }
function joaat(name) if name == "WEAPON_TEST" or name == "PED_TEST" then return 777 end return 888 end
function GetPlayers() return { "1" } end
function GetPlayerPed(id) return 42 end
function GetPlayerName(id) return "Tester" end
function GetPlayerIdentifiers(id) return { "license:abc" } end
function GetEntityCoords(handle)
    local src = (handle == 999) and mockVictimCoords or mockCoords
    return { x = src.x, y = src.y, z = src.z }
end
function NetworkGetEntityFromNetworkId(netId) if netId == 555 then return 999 elseif netId == 556 then return 888 end return 0 end
function GetEntityHealth(handle) return handle == 888 and mockVehicleHealth or mockHealth end
function GetPedArmour(ped) return mockArmour end
function GetSelectedPedWeapon(ped) return mockWeapon end
function GetEntityModel(ped) return mockPedModel end
local mockBuckets = {}
function GetPlayerRoutingBucket(src) return mockBuckets[tonumber(src)] or 0 end
function GetPlayerInvincible(src) return mockInvincible end
function GetEntityHeading(ped) return mockHeading end
function GetEntityType(handle) return handle == 999 and 1 or 2 end
function NetworkGetEntityOwner(handle) return handle == 999 and 1 or 0 end
function GetVehiclePedIsIn(ped, last) return mockVehicle end
function GetResourceState(name) return "started" end
function IsPlayerAceAllowed(src, ace) return true end
function DropPlayer(id, reason) dropCalls[#dropCalls + 1] = { id = id, reason = reason } end
local webhookCalls = {}
function PerformHttpRequest(url, cb, method, data, headers) webhookCalls[#webhookCalls + 1] = { url = url, method = method, data = data } end
function GetGameTimer() return mockNow end
function CreateThread(fn) _G.__threadFn = fn end
function Wait(ms) end
function RegisterServerEvent(name) end
function AddEventHandler(name, fn) handlers[name] = fn end
function RegisterCommand(name, fn, restricted) commands[name] = fn end
local screenshotCalls = 0
local screenshotExport = setmetatable({}, { __call = function(_, name, fn) exportFns[name] = fn end })
screenshotExport["mockinv"] = { IsWeaponOwned = function(self, playerId, hash) return hash ~= 4242 end }
screenshotExport["screenshot-basic"] = {
    requestClientScreenshot = function(self, player, options, cb)
        screenshotCalls = screenshotCalls + 1
        cb(false, "cache/cloxin-test.jpg")
    end,
}
exports = screenshotExport
local cancelCalls = 0
function CancelEvent(msg) cancelCalls = cancelCalls + 1; deferralDone = msg end

local function assertTrue(cond, msg)
    if not cond then error("ASSERT FAILED: " .. msg) end
end
local function assertEq(a, b, msg)
    if a ~= b then error("ASSERT FAILED: " .. msg .. " expected " .. tostring(b) .. " got " .. tostring(a)) end
end

dofile("CloxinAntiCheat/shared/config.lua")
CloxinConfig.bannedWeapons = { "WEAPON_TEST" }
CloxinConfig.weaponOwnershipExport = "mockinv"
CloxinConfig.blockedExplosionTypes = { 5 }
CloxinConfig.blacklistedPedModels = { "PED_TEST" }
CloxinConfig.maxWeaponDamageByWeapon = { WEAPON_CAP_TEST = 40.0 }
CloxinConfig.maxDamageDistanceByWeapon = { WEAPON_CAP_TEST = 100.0 }
CloxinConfig.blockedResourceStartPatterns = { "evil" }
CloxinConfig.blockedEntityModels = { "PED_TEST" }
CloxinConfig.enableAimbotHeuristic = false
dofile("CloxinAntiCheat/shared/checks.lua")
dofile("CloxinAntiCheat/server/secrets.lua")
dofile("CloxinAntiCheat/server/main.lua")

local function scan() commands["cloxinscan"](0, {}) end
local function score() return exportFns.GetViolationScore(1) end
local function advance(ms) mockNow = mockNow + ms end

assertEq(score(), 0, "initial score")
scan()
assertEq(score(), 0, "first sample only stores state")

mockCoords.x = 1000
advance(2000)
scan()
assertEq(score(), 10, "teleport scores 10")

mockHealth = 999
advance(2000)
scan()
assertEq(score(), 20, "invalid health adds 10")

mockHealth = 150
mockCoords.x = mockCoords.x + 500
mockVehicle = 99
advance(10000)
scan()
assertEq(score(), 20, "vehicle speed 50 m/s under vehicle cap")

mockCoords.x = mockCoords.x + 500
mockVehicle = 0
advance(10000)
scan()
assertEq(score(), 25, "on-foot speed 50 m/s over foot cap adds 5")

mockWeapon = 777
advance(10000)
scan()
assertEq(score(), 40, "banned equipped weapon adds 15")
assertTrue(#dropCalls >= 1, "kick threshold reached drops the player")

mockWeapon = 1
advance(10000)
source = 1
handlers["CloxinAntiCheat:reportResources"]({ "MyCheatMenu" })
assertEq(score(), 55, "suspicious resource report adds 15")

handlers["CloxinAntiCheat:reportResources"]({ "MyCheatMenu" })
assertEq(score(), 55, "immediate repeat report is rate-limited")

commands["cloxinban"](0, { "1", "manual", "reason" })
assertTrue(savedFiles["bans.json"] ~= nil, "ban persisted via SaveResourceFile")

source = 1
local deferrals = {
    defer = function(msg) end,
    done = function(msg) deferralDone = msg end,
}
deferralDone = "__unset__"
handlers["playerConnecting"]("Tester", function() end, deferrals)
assertTrue(type(deferralDone) == "string" and string.find(deferralDone, "banned", 1, true) ~= nil, "banned player rejected at connecting")

commands["cloxinunban"](0, { "license:abc" })
deferralDone = "__unset__"
handlers["playerConnecting"]("Tester", function() end, deferrals)
assertTrue(deferralDone == nil, "unbanned player allowed at connecting")

CloxinServerSecrets.discordWebhookUrl = "https://discord.test/hook"
mockCoords.x = mockCoords.x + 5000
advance(2000)
scan()
assertEq(score(), 65, "teleport after webhook setup scores 10 more")
assertTrue(#webhookCalls >= 1 and webhookCalls[#webhookCalls].url == "https://discord.test/hook", "discord webhook called on violation")

CloxinServerSecrets.exemptIdentifiers = { "license:abc" }
mockCoords.x = mockCoords.x + 1000
advance(10000)
scan()
assertEq(score(), 65, "exempt identifier is not scored")

advance(600000)
scan()
assertEq(score(), 55, "score decays by 10 over ten clean minutes")

CloxinServerSecrets.exemptIdentifiers = {}
local cancelsBeforeExplosion = cancelCalls
handlers["explosionEvent"](1, { explosionType = 5, damageScale = 1.0 })
assertEq(score(), 65, "blocked explosion type adds 10")
assertTrue(cancelCalls > cancelsBeforeExplosion, "blocked explosion event is canceled")

CloxinConfig.enableEntitySpam = true
source = 1
for i = 1, 31 do
    handlers["entityCreating"](1000 + i)
end
assertEq(score(), 75, "entity flood over the window adds 10")

mockPedModel = 777
scan()
assertEq(score(), 85, "blacklisted ped model adds 10")

local cancelsBeforeDamage = cancelCalls
handlers["weaponDamageEvent"](1, { weaponType = 777, weaponDamage = 50 })
assertEq(score(), 100, "damage with banned weapon adds 15")
assertTrue(cancelCalls > cancelsBeforeDamage, "banned weapon damage event is canceled")

CloxinConfig.blockClientGiveWeapon = true
handlers["giveWeaponEvent"](1, { pedId = 42, weaponType = 123, ammo = 10 })
assertEq(score(), 110, "client give-weapon attempt adds 10")

mockPedModel = 111
CloxinConfig.enableScreenshotEvidence = true
advance(20000)
handlers["weaponDamageEvent"](1, { weaponType = 777, weaponDamage = 50 })
assertEq(score(), 125, "banned weapon damage after cooldown adds 15")
assertEq(screenshotCalls, 1, "screenshot evidence requested at kick threshold")

CloxinConfig.scoreDecayPerMinute = 0
mockCoords.x = mockCoords.x + 1000
advance(2000)
assertTrue(exportFns.MarkTrustedTeleport(1), "trusted teleport export runs")
scan()
assertEq(score(), 125, "trusted teleport does not score on the next sample")

local cancelsBeforeCap = cancelCalls
handlers["weaponDamageEvent"](1, { weaponType = 888, weaponDamage = 50, overrideDefaultDamage = true })
assertEq(score(), 135, "per-weapon damage cap exceeded adds 10")
assertTrue(cancelCalls > cancelsBeforeCap, "over-cap damage event is canceled")

local cancelsBeforeBlock = cancelCalls
handlers["onResourceStarting"]("evil-menu")
assertTrue(cancelCalls > cancelsBeforeBlock, "blocked resource start is canceled")
assertEq(score(), 135, "resource start block does not score a player")

CloxinConfig.enableAimbotHeuristic = true
for i = 1, 20 do
    handlers["weaponDamageEvent"](1, { weaponType = 999, weaponDamage = 10, willKill = true, hitComponent = 31086 })
end
assertEq(score(), 140, "20 headshot kills in window adds aimbot suspicion")

for i = 1, 81 do
    handlers["weaponDamageEvent"](1, { weaponType = 999, weaponDamage = 10, willKill = false })
end
assertEq(score(), 150, "damage event flood over the 1s rate limit adds 10")

mockVictimCoords.x = mockCoords.x + 1500
advance(2000)
handlers["weaponDamageEvent"](1, { weaponType = 999, weaponDamage = 10, hitGlobalId = 555 })
assertEq(score(), 160, "impossible damage distance adds 10")

CloxinConfig.enableGodmodeCheck = true
mockVictimCoords.x = mockCoords.x
for i = 1, 10 do
    handlers["weaponDamageEvent"](2, { weaponType = 999, weaponDamage = 10, hitGlobalId = 555 })
end
advance(2000)
scan()
assertEq(score(), 170, "undamaged after 10 targeted damage events adds godmode_suspect")

for i = 1, 3 do
    mockCoords.z = mockCoords.z + 100
    advance(2000)
    scan()
end
assertEq(score(), 185, "sustained vertical flight adds speed once, then noclip_suspect")

CloxinConfig.enableInvincibleCheck = true
mockInvincible = true
advance(2000)
scan()
assertEq(score(), 200, "server invincible flag adds 15")

CloxinConfig.enableSnapHeuristic = true
mockHeading = 0
handlers["weaponDamageEvent"](1, { weaponType = 999, weaponDamage = 10 })
for i = 1, 10 do
    mockHeading = (i % 2 == 0) and 0 or 180
    advance(50)
    handlers["weaponDamageEvent"](1, { weaponType = 999, weaponDamage = 10 })
end
assertEq(score(), 205, "repeated heading snaps add snap_suspect")

CloxinConfig.enableVehicleGodmodeCheck = true
mockVehicle = 888
mockVehicleHealth = 500
advance(2000)
scan()
advance(2000)
for i = 1, 10 do
    handlers["weaponDamageEvent"](2, { weaponType = 999, weaponDamage = 10, hitGlobalId = 556 })
end
scan()
assertEq(score(), 215, "undamaged vehicle after 10 targeted hits adds vehicle_godmode_suspect")

for i = 1, 11 do
    handlers["explosionEvent"](1, { explosionType = 9, damageScale = 1.0 })
end
assertEq(score(), 225, "explosion flood over the 1s rate limit adds 10")

mockVictimCoords.x = mockCoords.x + 150
handlers["weaponDamageEvent"](1, { weaponType = 888, weaponDamage = 10, hitGlobalId = 555 })
assertEq(score(), 235, "per-weapon distance cap exceeded adds impossible_distance")

mockHealth = 0
handlers["weaponDamageEvent"](1, { weaponType = 999, weaponDamage = 10 })
assertEq(score(), 245, "damage from dead ped adds dead_attacker")

mockHealth = 150
mockVictimCoords.x = mockCoords.x
mockBuckets[1] = 1
handlers["weaponDamageEvent"](2, { weaponType = 999, weaponDamage = 10, hitGlobalId = 555 })
assertEq(score(), 245, "cross-bucket damage does not score the victim")
assertEq(exportFns.GetViolationScore(2), 10, "cross-bucket damage adds impossible_distance to the attacker")

source = 1
for i = 1, 11 do
    handlers["entityCreating"](2000 + i)
end
assertEq(score(), 255, "vehicle creation flood over per-type limit adds entity_spam")

mockPedModel = 777
handlers["entityCreating"](3001)
assertEq(score(), 265, "blocked entity model creation is canceled and scored")

source = 1
handlers["playerDropped"]("quit")
source = 7
deferralDone = "__unset__"
handlers["playerConnecting"]("Tester2", function() end, deferrals)
assertEq(exportFns.GetViolationScore(7), 265, "score restored by license on reconnect")

source = 8
deferralDone = "__unset__"
handlers["playerConnecting"]("Tester3", function() end, deferrals)
assertTrue(type(deferralDone) == "string" and string.find(deferralDone, "duplicate session", 1, true) ~= nil, "duplicate license session rejected")

mockWeapon = 4242
mockInvincible = false
mockPedModel = 111
advance(2000)
scan()
assertEq(score(), 15, "checker-reported unowned weapon adds 15 to the fresh session")
mockWeapon = 1

CloxinConfig.maxOnFootSpeed = 100
mockVehicle = 0
mockCoords.z = mockCoords.z - 100
advance(2000)
scan()
assertEq(score(), 25, "large drop without health loss adds fall_bypass")

local recent = exportFns.GetRecentViolations(1)
assertTrue(#recent == 1 and recent[1].type == "fall_bypass", "recent violations export returns the fall flag")
commands["cloxinreport"](0, { "5" })
commands["cloxinexportlogs"](0, {})
assertTrue(savedFiles["violations.json"] ~= nil, "exportlogs writes violations.json")

commands["cloxinreload"](0, {})
mockWeapon = 777
advance(20000)
handlers["weaponDamageEvent"](1, { weaponType = 777, weaponDamage = 10 })
assertEq(score(), 40, "banned weapon still blocked after config reload")


mockInvincible = false
scan()
advance(2000)
source = 1
handlers["CloxinAntiCheat:heartbeat"]({ x = mockCoords.x + 500, y = mockCoords.y, z = mockCoords.z }, 150, 50, 1)
assertEq(score(), 50, "heartbeat position far from sampled state adds mismatch")

advance(10000)
handlers["CloxinAntiCheat:heartbeat"]({ x = mockCoords.x, y = mockCoords.y, z = mockCoords.z }, 0, 50, 1)
assertEq(score(), 60, "heartbeat health far from sampled state adds mismatch")

print("MOCK_FIVEM_TESTS_OK")
