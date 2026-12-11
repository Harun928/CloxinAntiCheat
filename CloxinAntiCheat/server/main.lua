-- CloxinAntiCheat server core: authoritative sampling + violation scoring.
-- Detection is scoring-based (log -> kick -> optional ban), never a single
-- heuristic acting alone unless the configured thresholds say so.

local scores = {}
local recentViolations = {}
local states = {}
local lastViolationAt = {}
local bans = {}
local scoresByLicense = {}
local activeSessions = {}
local bannedWeaponSet = {}
local rebuildDerivedSets
local applyConfigProfile
local lastCommandAt = {}
local lastHeartbeatAt = {}
local blockedExplosionSet = {}
local blacklistedPedSet = {}
local perWeaponDamageCaps = {}
local perWeaponDistanceCaps = {}
local unarmedHash = joaat("WEAPON_UNARMED")
local entityCreateLog = {}
local lastReportAt = {}
local lastScreenshotAt = {}
local aimbotLog = {}
local snapPrev = {}
local snapLog = {}
local damageRateWindows = {}
local damageTakenLog = {}
local vehicleDamageLog = {}
local explosionRateWindows = {}
local blockedEntityModelSet = {}

local function saveBans()
    local ok, err = pcall(function()
        SaveResourceFile(GetCurrentResourceName(), "bans.json", json.encode(bans), -1)
    end)
    if not ok then
        print(("[CloxinAntiCheat] WARN could not save bans: %s"):format(tostring(err)))
    end
end

local function loadBans()
    local content = LoadResourceFile(GetCurrentResourceName(), "bans.json")
    if not content or content == "" then
        return
    end
    local ok, decoded = pcall(json.decode, content)
    if ok and type(decoded) == "table" then
        bans = decoded
    end
end

local function licenseOf(playerId)
    local ids = GetPlayerIdentifiers(playerId) or {}
    for _, ident in ipairs(ids) do
        if type(ident) == "string" and string.sub(ident, 1, 8) == "license:" then
            return ident
        end
    end
    return nil
end

local function saveScores()
    local ok, err = pcall(function()
        SaveResourceFile(GetCurrentResourceName(), "scores.json", json.encode(scoresByLicense), -1)
    end)
    if not ok then
        print(("[CloxinAntiCheat] WARN could not save scores: %s"):format(tostring(err)))
    end
end

local function loadScores()
    local content = LoadResourceFile(GetCurrentResourceName(), "scores.json")
    if not content or content == "" then
        return
    end
    local ok, decoded = pcall(json.decode, content)
    if ok and type(decoded) == "table" then
        scoresByLicense = decoded
    end
end

local function identifierSet(playerId)
    local set = {}
    local ids = GetPlayerIdentifiers(playerId) or {}
    for _, ident in ipairs(ids) do
        set[ident] = true
    end
    return set
end

local function findBan(playerId)
    local ids = identifierSet(playerId)
    for _, ban in ipairs(bans) do
        for _, ident in ipairs(ban.identifiers or {}) do
            if ids[ident] then
                return ban
            end
        end
    end
    return nil
end

local function isExempt(playerId)
    local secrets = CloxinServerSecrets or {}
    local list = secrets.exemptIdentifiers or {}
    if #list == 0 then
        return false
    end
    local ids = identifierSet(playerId)
    for _, ident in ipairs(list) do
        if ids[ident] then
            return true
        end
    end
    return false
end

local function sendWebhook(playerId, violationType, points, details, total)
    local secrets = CloxinServerSecrets or {}
    local url = secrets.discordWebhookUrl
    if not url or url == "" or type(PerformHttpRequest) ~= "function" then
        return
    end
    local payload = {
        username = "CloxinAntiCheat",
        embeds = {
            {
                title = "Violation flagged",
                description = ("Player %s (%s) +%d points, score now %d. %s"):format(
                    tostring(playerId), tostring(GetPlayerName(playerId)), points, total, tostring(details or "")),
                color = 16711680,
            },
        },
    }
    pcall(PerformHttpRequest, url, function() end, "POST", json.encode(payload), { ["Content-Type"] = "application/json" })
end

local banPlayer
banPlayer = function(targetId, reason, bannedBy)
    targetId = tonumber(targetId)
    if not targetId then
        return false
    end
    local identifiers = GetPlayerIdentifiers(targetId) or {}
    if #identifiers == 0 then
        print(("[CloxinAntiCheat] WARN cannot ban player %s: no identifiers (offline?)"):format(tostring(targetId)))
        return false
    end
    bans[#bans + 1] = {
        identifiers = identifiers,
        reason = reason or "banned",
        bannedBy = bannedBy or "console",
        ts = os.time(),
    }
    saveBans()
    print(("[CloxinAntiCheat] BAN player=%s reason=%s by=%s"):format(tostring(targetId), tostring(reason), tostring(bannedBy)))
    DropPlayer(targetId, "CloxinAntiCheat: banned - " .. tostring(reason or ""))
    return true
end

local function requestEvidenceScreenshot(playerId, violationType, total)
    local cfg = CloxinConfig
    if not cfg.enableScreenshotEvidence then
        return
    end
    if type(GetResourceState) ~= "function" or GetResourceState("screenshot-basic") ~= "started" then
        return
    end
    local now = GetGameTimer()
    local cooldown = cfg.screenshotCooldownMs or 60000
    if lastScreenshotAt[playerId] and (now - lastScreenshotAt[playerId]) < cooldown then
        return
    end
    lastScreenshotAt[playerId] = now
    local fileName = ("cache/cloxin-%s-%s.jpg"):format(tostring(playerId), tostring(os.time()))
    local ok, err = pcall(function()
        exports["screenshot-basic"]:requestClientScreenshot(playerId, { fileName = fileName }, function(sErr, data)
            if sErr then
                print(("[CloxinAntiCheat] WARN screenshot failed player=%s err=%s"):format(tostring(playerId), tostring(sErr)))
            elseif type(data) == "string" and #data > 200 then
                print(("[CloxinAntiCheat] screenshot evidence player=%s type=%s score=%d saved=%s bytes=%d"):format(tostring(playerId), violationType, total, fileName, #data))
            else
                print(("[CloxinAntiCheat] screenshot evidence player=%s type=%s score=%d data=%s"):format(tostring(playerId), violationType, total, tostring(data)))
            end
        end)
    end)
    if not ok then
        print(("[CloxinAntiCheat] WARN screenshot export error player=%s err=%s"):format(tostring(playerId), tostring(err)))
    end
end

local function addScore(playerId, violationType, details)
    if isExempt(playerId) then
        return false
    end
    local cfg = CloxinConfig
    local now = GetGameTimer()
    local key = tostring(playerId) .. ":" .. violationType
    if lastViolationAt[key] and (now - lastViolationAt[key]) < cfg.violationCooldownMs then
        return false
    end
    lastViolationAt[key] = now
    local points = (cfg.weights and cfg.weights[violationType]) or 5
    scores[playerId] = (scores[playerId] or 0) + points
    print(("[CloxinAntiCheat] FLAG player=%s (%s) type=%s +%d score=%d %s"):format(
        tostring(playerId), tostring(GetPlayerName(playerId)), violationType, points, scores[playerId], tostring(details or "")))
    recentViolations[#recentViolations + 1] = {
        ts = now, playerId = playerId, name = GetPlayerName(playerId),
        type = violationType, points = points, score = scores[playerId], details = details,
    }
    while #recentViolations > (cfg.maxRecentViolations or 100) do
        table.remove(recentViolations, 1)
    end
    sendWebhook(playerId, violationType, points, details, scores[playerId])
    if scores[playerId] >= cfg.kickThreshold then
        requestEvidenceScreenshot(playerId, violationType, scores[playerId])
    end
    if cfg.persistScores then
        local lic = licenseOf(playerId)
        if lic then
            scoresByLicense[lic] = scores[playerId]
            saveScores()
        end
    end
    if scores[playerId] >= cfg.banThreshold and cfg.enableAutoBan then
        banPlayer(playerId, "auto ban: score " .. tostring(scores[playerId]) .. " (" .. violationType .. ")", "CloxinAntiCheat")
    elseif scores[playerId] >= cfg.kickThreshold then
        DropPlayer(playerId, "CloxinAntiCheat: violation score " .. tostring(scores[playerId]) .. " (" .. violationType .. ")")
    end
    return true
end

local function samplePlayer(playerId)
    local ped = GetPlayerPed(playerId)
    if ped == 0 or ped == nil then
        return
    end
    local cfg = CloxinConfig
    local now = GetGameTimer()
    local pos = GetEntityCoords(ped)
    local health = GetEntityHealth(ped)
    local armour = GetPedArmour(ped)
    local weapon = GetSelectedPedWeapon(ped)
    local vehicleHandle = 0
    local vehicleHealth = nil
    local prev = states[playerId]

    if health > cfg.maxHealth or health < 0 then
        addScore(playerId, "invalid_health", "health=" .. tostring(health))
    end
    if armour > cfg.maxArmour or armour < 0 then
        addScore(playerId, "invalid_armour", "armour=" .. tostring(armour))
    end
    -- Server-side GetSelectedPedWeapon is the CFX alias of GetCurrentPedWeapon:
    -- it reports the equipped (synced) weapon, not the weapon-wheel selection.
    if CloxinChecks.isBannedWeapon(weapon, bannedWeaponSet) then
        addScore(playerId, "banned_weapon", "weapon=" .. tostring(weapon))
    end
    if cfg.weaponOwnershipExport and cfg.weaponOwnershipExport ~= "" and weapon ~= 0 and weapon ~= unarmedHash and type(GetResourceState) == "function" and GetResourceState(cfg.weaponOwnershipExport) == "started" then
        local ownedOk, owned = pcall(function()
            return exports[cfg.weaponOwnershipExport]:IsWeaponOwned(playerId, weapon)
        end)
        if ownedOk and owned == false then
            addScore(playerId, "unowned_weapon", "weapon=" .. tostring(weapon))
        end
    end
    if cfg.enableInvincibleCheck and type(GetPlayerInvincible) == "function" and GetPlayerInvincible(tostring(playerId)) then
        addScore(playerId, "invincible_flag", "GetPlayerInvincible returned true")
    end
    if GetEntityModel then
        local pedModel = GetEntityModel(ped)
        if blacklistedPedSet[pedModel] then
            addScore(playerId, "blacklisted_ped", "model=" .. tostring(pedModel))
        end
    end

    local decayAt = now
    local verticalStreak = 0
    if prev then
        local dt = math.max(now - prev.time, 1)
        decayAt = prev.decayAt or prev.time
        local decayRate = cfg.scoreDecayPerMinute or 0
        if decayRate > 0 and scores[playerId] then
            local whole = math.floor(((now - decayAt) / 60000) * decayRate)
            if whole > 0 then
                scores[playerId] = math.max(0, scores[playerId] - whole)
                decayAt = decayAt + (whole / decayRate) * 60000
            end
        end
        local healthInBoundsNow = health >= 0 and health <= cfg.maxHealth
        if cfg.enableGodmodeCheck and healthInBoundsNow then
            local taken = 0
            for _, ts in ipairs(damageTakenLog[playerId] or {}) do
                if ts > prev.time and ts <= now then
                    taken = taken + 1
                end
            end
            local prevTotal = (prev.health or 0) + (prev.armour or 0)
            local nowTotal = health + armour
            if taken >= (cfg.godmodeMinDamageEvents or 10) and nowTotal >= prevTotal - (cfg.godmodeHealthTolerance or 5) then
                addScore(playerId, "godmode_suspect", ("damageEvents=%d healthArmour %d->%d"):format(taken, prevTotal, nowTotal))
            end
        end
        local healthInBounds = health >= 0 and health <= cfg.maxHealth
        if healthInBounds and CloxinChecks.isSuddenHeal(prev.health, health, dt, cfg.maxHealPerSecond, cfg.healTolerance) then
            addScore(playerId, "sudden_heal", ("health %s->%s in %dms"):format(tostring(prev.health), tostring(health), dt))
        end
        local inVehicle = (GetVehiclePedIsIn and GetVehiclePedIsIn(ped, false) or 0) ~= 0
        if inVehicle then
            vehicleHandle = GetVehiclePedIsIn(ped, false) or 0
            if vehicleHandle ~= 0 then
                vehicleHealth = GetEntityHealth(vehicleHandle)
            end
        end
        local vSpeed = CloxinChecks.verticalSpeed(prev.pos, prev.time, pos, now)
        verticalStreak = prev.verticalStreak or 0
        if cfg.enableNoclipCheck and not inVehicle and vSpeed > (cfg.maxVerticalSpeed or 20) then
            verticalStreak = verticalStreak + 1
            if verticalStreak >= (cfg.noclipMinConsecutiveSamples or 3) then
                addScore(playerId, "noclip_suspect", ("verticalSpeed=%.1f streak=%d"):format(vSpeed, verticalStreak))
            end
        else
            verticalStreak = 0
        end
        if cfg.enableFallCheck and not inVehicle then
            local drop = CloxinChecks.verticalDrop(prev.pos, pos)
            local prevTotal = (prev.health or 0) + (prev.armour or 0)
            if drop > (cfg.fallDropThresholdM or 40) and (health + armour) >= prevTotal - (cfg.fallHealthTolerance or 5) then
                addScore(playerId, "fall_bypass", ("drop=%.0fm healthArmour %d->%d"):format(drop, prevTotal, health + armour))
            end
        end
        local maxSpeed = inVehicle and cfg.maxVehicleSpeed or cfg.maxOnFootSpeed
        local isTele, speed = CloxinChecks.isTeleport(prev.pos, prev.time, pos, now, cfg.teleportSpeed)
        if isTele then
            addScore(playerId, "teleport", ("speed=%.1f m/s"):format(speed))
        elseif speed > maxSpeed then
            addScore(playerId, "speed", ("speed=%.1f max=%.1f vehicle=%s"):format(speed, maxSpeed, tostring(inVehicle)))
        end
    end

    if cfg.enableVehicleGodmodeCheck and prev and prev.vehicle and prev.vehicle ~= 0 and vehicleHandle == prev.vehicle and vehicleHealth ~= nil and prev.vehicleHealth ~= nil then
        local taken = 0
        for _, ts in ipairs(vehicleDamageLog[vehicleHandle] or {}) do
            if ts > prev.time and ts <= now then
                taken = taken + 1
            end
        end
        if taken >= (cfg.vehicleGodmodeMinDamageEvents or 10) and vehicleHealth >= prev.vehicleHealth - (cfg.vehicleGodmodeHealthTolerance or 5) then
            addScore(playerId, "vehicle_godmode_suspect", ("damageEvents=%d vehicleHealth %s->%s"):format(taken, tostring(prev.vehicleHealth), tostring(vehicleHealth)))
        end
    end
    states[playerId] = { pos = pos, time = now, health = health, armour = armour, decayAt = decayAt, verticalStreak = verticalStreak, vehicle = vehicleHandle, vehicleHealth = vehicleHealth }
end

AddEventHandler("playerConnecting", function(playerName, setKickReason, deferrals)
    local playerId = tonumber(source)
    if not playerId then
        return
    end
    if deferrals then
        deferrals.defer("Checking ban list...")
    end
    local function reject(msg)
        if deferrals then
            deferrals.done(msg)
        else
            CancelEvent(msg)
        end
    end
    local ban = findBan(playerId)
    if ban then
        reject("CloxinAntiCheat: banned - " .. tostring(ban.reason or ""))
        return
    end
    local lic = licenseOf(playerId)
    if CloxinConfig.enableDuplicateSessionCheck and lic then
        local active = activeSessions[lic]
        if active and active ~= playerId then
            reject("CloxinAntiCheat: duplicate session for this license is already connected")
            return
        end
    end
    if lic then
        activeSessions[lic] = playerId
        if CloxinConfig.persistScores and scoresByLicense[lic] then
            scores[playerId] = tonumber(scoresByLicense[lic]) or 0
            print(("[CloxinAntiCheat] restored score %d for player=%s license=%s"):format(scores[playerId], tostring(playerId), lic))
        end
    end
    if deferrals then
        deferrals.done()
    end
end)

AddEventHandler("playerDropped", function(reason)
    local playerId = tonumber(source)
    if not playerId then
        return
    end
    if CloxinConfig.persistScores and scores[playerId] then
        local lic = licenseOf(playerId)
        if lic then
            scoresByLicense[lic] = scores[playerId]
            saveScores()
        end
    end
    local activeLic = licenseOf(playerId)
    if activeLic and activeSessions[activeLic] == playerId then
        activeSessions[activeLic] = nil
    end
    states[playerId] = nil
    scores[playerId] = nil
    for key in pairs(entityCreateLog) do
        if string.find(key, "^" .. tostring(playerId) .. ":", 1, false) then
            entityCreateLog[key] = nil
        end
    end
    lastReportAt[playerId] = nil
    lastScreenshotAt[playerId] = nil
    aimbotLog[playerId] = nil
    snapPrev[playerId] = nil
    snapLog[playerId] = nil
    damageRateWindows[playerId] = nil
    damageTakenLog[playerId] = nil
    explosionRateWindows[playerId] = nil
    lastCommandAt[playerId] = nil
    lastHeartbeatAt[playerId] = nil
    for key in pairs(lastViolationAt) do
        if string.find(key, "^" .. tostring(playerId) .. ":", 1, false) then
            lastViolationAt[key] = nil
        end
    end
end)

RegisterServerEvent("CloxinAntiCheat:reportResources")
AddEventHandler("CloxinAntiCheat:reportResources", function(names)
    local playerId = tonumber(source)
    if not playerId or type(names) ~= "table" then
        return
    end
    local now = GetGameTimer()
    local cooldown = CloxinConfig.reportResourcesCooldownMs or 5000
    if lastReportAt[playerId] and (now - lastReportAt[playerId]) < cooldown then
        return
    end
    lastReportAt[playerId] = now
    local checked = 0
    local limit = CloxinConfig.maxReportedResources or 256
    for _, name in pairs(names) do
        checked = checked + 1
        if checked > limit then
            break
        end
        if type(name) == "string" and #name <= 128 then
            local hit, pat = CloxinChecks.matchesSuspiciousResource(name, CloxinConfig.suspiciousResourcePatterns)
            if hit then
                addScore(playerId, "suspicious_resource", "resource=" .. name .. " pattern=" .. tostring(pat))
                break
            end
        end
    end
end)

RegisterServerEvent("CloxinAntiCheat:heartbeat")
AddEventHandler("CloxinAntiCheat:heartbeat", function(coords, health, armour, weapon)
    local playerId = tonumber(source)
    if not playerId or not CloxinConfig.enableHeartbeatCheck then
        return
    end
    if type(coords) ~= "table" or type(coords.x) ~= "number" or type(coords.y) ~= "number" or type(coords.z) ~= "number" then
        return
    end
    local now = GetGameTimer()
    local interval = CloxinConfig.heartbeatIntervalMs or 5000
    if lastHeartbeatAt[playerId] and (now - lastHeartbeatAt[playerId]) < (interval * 0.5) then
        return
    end
    lastHeartbeatAt[playerId] = now
    local state = states[playerId]
    if not state then
        return
    end
    local ageSec = math.max((now - state.time) / 1000.0, 0)
    local allowedDist = (CloxinConfig.heartbeatToleranceM or 25) + ageSec * (CloxinConfig.maxVehicleSpeed or 95)
    local dist = CloxinChecks.distance(state.pos, coords)
    if dist > allowedDist then
        addScore(playerId, "heartbeat_mismatch", ("heartbeat dist=%.0fm allowed=%.0fm age=%.1fs"):format(dist, allowedDist, ageSec))
        return
    end
    local claimedHealth = tonumber(health)
    if claimedHealth and math.abs(claimedHealth - state.health) > (CloxinConfig.heartbeatHealthTolerance or 75) then
        addScore(playerId, "heartbeat_mismatch", ("heartbeat health=%s sampled=%s"):format(tostring(claimedHealth), tostring(state.health)))
    end
end)

-- entityCreating: cancelable server event (handle) fired before an entity
-- clone is passed. The creator is identified via the event source when
-- present; server/script-created entities without a player source skip
-- the per-player flood accounting.
AddEventHandler("entityCreating", function(entity)
    local playerId = tonumber(source)
    if type(GetEntityModel) == "function" then
        local model = GetEntityModel(entity)
        if blockedEntityModelSet[model] then
            CancelEvent()
            if playerId and playerId ~= 0 then
                addScore(playerId, "blocked_entity", "model=" .. tostring(model))
            end
            return
        end
    end
    if not CloxinConfig.enableEntitySpam then
        return
    end
    if not playerId or playerId == 0 then
        return
    end
    local etype = 0
    if type(GetEntityType) == "function" then
        etype = tonumber(GetEntityType(entity)) or 0
    end
    local key = tostring(playerId) .. ":" .. tostring(etype)
    local now = GetGameTimer()
    local window = CloxinConfig.entitySpamWindowMs or 10000
    local kept = {}
    for _, ts in ipairs(entityCreateLog[key] or {}) do
        if now - ts < window then
            kept[#kept + 1] = ts
        end
    end
    kept[#kept + 1] = now
    entityCreateLog[key] = kept
    local limit = (CloxinConfig.entityTypeLimits and CloxinConfig.entityTypeLimits[etype]) or CloxinConfig.maxEntitiesPerWindow or 30
    if #kept > limit then
        CancelEvent()
        addScore(playerId, "entity_spam", ("count=%d type=%s window=%dms"):format(#kept, tostring(etype), window))
    end
end)

local function trackExplosionRate(playerId)
    local now = GetGameTimer()
    local window = explosionRateWindows[playerId]
    if not window or (now - window.start) >= 1000 then
        window = { start = now, count = 0 }
        explosionRateWindows[playerId] = window
    end
    window.count = window.count + 1
    return window.count > (CloxinConfig.maxExplosionsPerSecond or 10)
end

-- explosionEvent: OneSync parsed game event, handler(sender, ev) with
-- ev.explosionType / ev.damageScale / ev.posX... Cancelable server-side.
AddEventHandler("explosionEvent", function(sender, ev)
    if type(ev) ~= "table" then
        return
    end
    local rateExceeded = false
    if CloxinConfig.enableExplosionRateCheck then
        local ratePlayer = tonumber(sender)
        if ratePlayer and ratePlayer ~= 0 then
            rateExceeded = trackExplosionRate(ratePlayer)
        end
    end
    local reason = nil
    if rateExceeded then
        reason = "explosion rate over limit"
    end
    local exType = tonumber(ev.explosionType)
    if not reason and exType and blockedExplosionSet[exType] then
        reason = "blocked explosion type " .. tostring(exType)
    end
    local scaleLimit = CloxinConfig.maxExplosionDamageScale or 0
    local scale = tonumber(ev.damageScale)
    if not reason and scaleLimit > 0 and scale and scale > scaleLimit then
        reason = ("damageScale %.2f over limit %.2f"):format(scale, scaleLimit)
    end
    if reason then
        CancelEvent()
        local playerId = tonumber(sender)
        if playerId and playerId ~= 0 then
            addScore(playerId, rateExceeded and "explosion_spam" or "explosion_abuse", reason)
        end
    end
end)

local function trackSnap(playerId, data)
    if type(GetEntityHeading) ~= "function" then
        return
    end
    local ped = GetPlayerPed(playerId)
    if not ped or ped == 0 then
        return
    end
    local now = GetGameTimer()
    local heading = GetEntityHeading(ped)
    local prev = snapPrev[playerId]
    snapPrev[playerId] = { time = now, heading = heading }
    if not prev then
        return
    end
    local interval = CloxinConfig.snapIntervalMs or 100
    if not CloxinChecks.isSnap(prev.heading, heading, now - prev.time, interval, CloxinConfig.snapAngleDeg or 150) then
        return
    end
    local window = CloxinConfig.snapCountWindowMs or 60000
    local kept = {}
    for _, ts in ipairs(snapLog[playerId] or {}) do
        if now - ts < window then
            kept[#kept + 1] = ts
        end
    end
    kept[#kept + 1] = now
    snapLog[playerId] = kept
    if #kept >= (CloxinConfig.snapMinCount or 10) then
        addScore(playerId, "snap_suspect", ("heading snaps=%d window=%dms"):format(#kept, window))
    end
end

local function trackAimbot(playerId, data)
    if not data.willKill then
        return
    end
    local now = GetGameTimer()
    local window = CloxinConfig.aimbotWindowMs or 60000
    local kept = {}
    for _, e in ipairs(aimbotLog[playerId] or {}) do
        if now - e.time < window then
            kept[#kept + 1] = e
        end
    end
    kept[#kept + 1] = { time = now, head = tonumber(data.hitComponent) == (CloxinConfig.headBoneId or 31086) }
    aimbotLog[playerId] = kept
    local heads = 0
    for _, e in ipairs(kept) do
        if e.head then
            heads = heads + 1
        end
    end
    local minHeads = CloxinConfig.aimbotMinHeadshots or 20
    local minRatio = CloxinConfig.aimbotHeadshotRatio or 0.8
    if heads >= minHeads and #kept > 0 and (heads / #kept) >= minRatio then
        addScore(playerId, "aimbot_suspect", ("headshots=%d kills=%d window=%dms"):format(heads, #kept, window))
    end
end

local function trackDamageRate(playerId)
    local now = GetGameTimer()
    local window = damageRateWindows[playerId]
    if not window or (now - window.start) >= 1000 then
        window = { start = now, count = 0 }
        damageRateWindows[playerId] = window
    end
    window.count = window.count + 1
    return window.count > (CloxinConfig.maxDamageEventsPerSecond or 80)
end

local function damageDistanceImpossible(sender, data)
    if type(NetworkGetEntityFromNetworkId) ~= "function" then
        return false
    end
    local netId = tonumber(data.hitGlobalId)
    if not netId or netId == 0 then
        return false
    end
    local attackerPed = GetPlayerPed(sender)
    if not attackerPed or attackerPed == 0 then
        return false
    end
    local victim = NetworkGetEntityFromNetworkId(netId)
    if not victim or victim == 0 then
        return false
    end
    local cap = perWeaponDistanceCaps[tonumber(data.weaponType)]
    if cap == nil then
        cap = CloxinConfig.maxDamageDistance or 1000
    end
    return CloxinChecks.isImpossibleDistance(GetEntityCoords(attackerPed), GetEntityCoords(victim), cap)
end

local function recordVehicleDamage(data)
    if type(NetworkGetEntityFromNetworkId) ~= "function" then
        return
    end
    local netId = tonumber(data.hitGlobalId)
    if not netId or netId == 0 then
        return
    end
    local handle = NetworkGetEntityFromNetworkId(netId)
    if not handle or handle == 0 then
        return
    end
    if type(GetEntityType) == "function" and GetEntityType(handle) ~= 2 then
        return
    end
    local now = GetGameTimer()
    local kept = {}
    for _, ts in ipairs(vehicleDamageLog[handle] or {}) do
        if now - ts < 60000 then
            kept[#kept + 1] = ts
        end
    end
    kept[#kept + 1] = now
    vehicleDamageLog[handle] = kept
end

local function victimPlayerId(data)
    if type(NetworkGetEntityFromNetworkId) ~= "function" or type(NetworkGetEntityOwner) ~= "function" then
        return nil
    end
    local netId = tonumber(data.hitGlobalId)
    if not netId or netId == 0 then
        return nil
    end
    local handle = NetworkGetEntityFromNetworkId(netId)
    if not handle or handle == 0 then
        return nil
    end
    if type(GetEntityType) == "function" and GetEntityType(handle) ~= 1 then
        return nil
    end
    local owner = tonumber(NetworkGetEntityOwner(handle))
    if not owner or owner == 0 then
        return nil
    end
    return owner
end

-- weaponDamageEvent: OneSync parsed event, handler(sender, data), cancelable.
-- data.weaponType is the weapon hash, data.weaponDamage the claimed damage.
AddEventHandler("weaponDamageEvent", function(sender, data)
    if type(data) ~= "table" then
        return
    end
    local reason = nil
    local vtype = "damage_anomaly"
    local victimId = victimPlayerId(data)
    local attackerDead = false
    if CloxinConfig.enableDeadAttackerCheck then
        local attackerPed = GetPlayerPed(sender)
        if attackerPed and attackerPed ~= 0 and GetEntityHealth(attackerPed) <= 0 then
            attackerDead = true
        end
    end
    local bucketMismatch = false
    if CloxinConfig.enableDamageBucketCheck and victimId and type(GetPlayerRoutingBucket) == "function" then
        local aBucket = tonumber(GetPlayerRoutingBucket(tostring(sender)))
        local vBucket = tonumber(GetPlayerRoutingBucket(tostring(victimId)))
        bucketMismatch = aBucket ~= nil and vBucket ~= nil and aBucket ~= vBucket
    end
    local rateExceeded = false
    if CloxinConfig.enableDamageRateCheck then
        local ratePlayer = tonumber(sender)
        if ratePlayer and ratePlayer ~= 0 then
            rateExceeded = trackDamageRate(ratePlayer)
        end
    end
    if CloxinChecks.isBannedWeapon(data.weaponType, bannedWeaponSet) then
        reason = "damage with banned weapon " .. tostring(data.weaponType)
        vtype = "banned_weapon"
    elseif rateExceeded then
        reason = "damage event rate over limit"
        vtype = "rapid_fire"
    elseif attackerDead then
        reason = "damage claimed from a dead ped"
        vtype = "dead_attacker"
    elseif bucketMismatch then
        reason = "damage across routing buckets"
        vtype = "impossible_distance"
    elseif CloxinConfig.enableDamageDistanceCheck and damageDistanceImpossible(sender, data) then
        local dist = CloxinChecks.distance(
            GetEntityCoords(GetPlayerPed(sender)),
            GetEntityCoords(NetworkGetEntityFromNetworkId(tonumber(data.hitGlobalId))))
        local effectiveCap = perWeaponDistanceCaps[tonumber(data.weaponType)] or CloxinConfig.maxDamageDistance or 1000
        reason = ("impossible damage distance %.0f m over limit %.0f m"):format(dist, effectiveCap)
        vtype = "impossible_distance"
    elseif data.overrideDefaultDamage then
        local dmg = tonumber(data.weaponDamage)
        local over, cap = CloxinChecks.weaponDamageExceeded(data.weaponType, dmg, CloxinConfig.maxWeaponDamage or 0, perWeaponDamageCaps)
        if over then
            reason = ("weaponDamage %.1f over limit %.1f"):format(dmg, cap)
        end
    end
    if not reason then
        recordVehicleDamage(data)
        -- victimId computed above
        if victimId then
            local log = damageTakenLog[victimId] or {}
            log[#log + 1] = GetGameTimer()
            damageTakenLog[victimId] = log
        end
    end
    if not reason and CloxinConfig.enableSnapHeuristic then
        local snapPlayer = tonumber(sender)
        if snapPlayer and snapPlayer ~= 0 then
            trackSnap(snapPlayer, data)
        end
    end
    if not reason and CloxinConfig.enableAimbotHeuristic then
        local aimPlayer = tonumber(sender)
        if aimPlayer and aimPlayer ~= 0 then
            trackAimbot(aimPlayer, data)
        end
    end
    if reason then
        CancelEvent()
        local playerId = tonumber(sender)
        if playerId and playerId ~= 0 then
            addScore(playerId, vtype, reason)
        end
    end
end)

-- giveWeaponEvent: client trying to hand a weapon to a (networked) ped.
-- Servers should grant weapons from server code, so this is cancelable and
-- scored when the operator opts in with blockClientGiveWeapon.
AddEventHandler("giveWeaponEvent", function(sender, data)
    if not CloxinConfig.blockClientGiveWeapon then
        return
    end
    CancelEvent()
    local playerId = tonumber(sender)
    if playerId and playerId ~= 0 then
        addScore(playerId, "give_weapon", "client attempted to give weapon " .. tostring(data and data.weaponType))
    end
end)

-- onResourceStarting is cancelable: block configured resource-name patterns
-- from starting at all (resource-level policy, no player is scored).
AddEventHandler("onResourceStarting", function(resourceName)
    if type(resourceName) ~= "string" then
        return
    end
    local hit, pat = CloxinChecks.matchesSuspiciousResource(resourceName, CloxinConfig.blockedResourceStartPatterns or {})
    if hit then
        CancelEvent()
        print(("[CloxinAntiCheat] BLOCKED resource start %s pattern=%s"):format(resourceName, tostring(pat)))
    end
end)

local function commandRateLimited(src)
    if src == 0 then
        return false
    end
    local now = GetGameTimer()
    if CloxinChecks.isRateLimited(lastCommandAt[src], now, CloxinConfig.commandCooldownMs or 1000) then
        return true
    end
    lastCommandAt[src] = now
    return false
end

local function isAdmin(src)
    return src == 0 or IsPlayerAceAllowed(src, "cloxinanticheat.admin")
end

RegisterCommand("cloxinstatus", function(src, args)
    if commandRateLimited(src) then
        return
    end
    if not isAdmin(src) then
        print("[CloxinAntiCheat] DENIED cloxinstatus (ace cloxinanticheat.admin required)")
        return
    end
    local tracked = 0
    for _ in pairs(states) do tracked = tracked + 1 end
    local scored = 0
    for _ in pairs(scores) do scored = scored + 1 end
    print(("[CloxinAntiCheat] status: tracked=%d scored=%d bans=%d banned_weapons=%d"):format(tracked, scored, #bans, #CloxinConfig.bannedWeapons))
end, false)

RegisterCommand("cloxinban", function(src, args)
    if commandRateLimited(src) then
        return
    end
    if not isAdmin(src) then
        print("[CloxinAntiCheat] DENIED cloxinban (ace cloxinanticheat.admin required)")
        return
    end
    local targetId = tonumber(args[1])
    if not targetId then
        print("[CloxinAntiCheat] usage: cloxinban <playerId> [reason...]")
        return
    end
    local reason = table.concat(args, " ", 2)
    if reason == "" then
        reason = "manual ban"
    end
    banPlayer(targetId, reason, src == 0 and "console" or tostring(src))
end, false)

RegisterCommand("cloxinunban", function(src, args)
    if commandRateLimited(src) then
        return
    end
    if not isAdmin(src) then
        print("[CloxinAntiCheat] DENIED cloxinunban (ace cloxinanticheat.admin required)")
        return
    end
    local ident = args[1]
    if not ident then
        print("[CloxinAntiCheat] usage: cloxinunban <identifier>")
        return
    end
    local kept = {}
    local removed = 0
    for _, ban in ipairs(bans) do
        local match = false
        for _, v in ipairs(ban.identifiers or {}) do
            if v == ident then
                match = true
            end
        end
        if match then
            removed = removed + 1
        else
            kept[#kept + 1] = ban
        end
    end
    bans = kept
    saveBans()
    print(("[CloxinAntiCheat] unban identifier=%s removed=%d"):format(ident, removed))
end, false)

RegisterCommand("cloxinscan", function(src, args)
    if commandRateLimited(src) then
        return
    end
    if not isAdmin(src) then
        print("[CloxinAntiCheat] DENIED cloxinscan (ace cloxinanticheat.admin required)")
        return
    end
    for _, pidStr in ipairs(GetPlayers()) do
        samplePlayer(tonumber(pidStr))
    end
    print("[CloxinAntiCheat] manual scan complete")
end, false)

RegisterCommand("cloxinreport", function(src, args)
    if commandRateLimited(src) then
        return
    end
    if not isAdmin(src) then
        print("[CloxinAntiCheat] DENIED cloxinreport (ace cloxinanticheat.admin required)")
        return
    end
    local limit = tonumber(args[1]) or 10
    if limit < 1 then limit = 1 end
    if limit > #recentViolations then limit = #recentViolations end
    if #recentViolations == 0 then
        print("[CloxinAntiCheat] no violations recorded")
        return
    end
    print(("[CloxinAntiCheat] last %d violation(s):"):format(limit))
    for i = #recentViolations - limit + 1, #recentViolations do
        local r = recentViolations[i]
        print(("  #%d player=%s (%s) type=%s +%d score=%d %s"):format(i, tostring(r.playerId), tostring(r.name), r.type, r.points, r.score, tostring(r.details or "")))
    end
end, false)

RegisterCommand("cloxinexportlogs", function(src, args)
    if commandRateLimited(src) then
        return
    end
    if not isAdmin(src) then
        print("[CloxinAntiCheat] DENIED cloxinexportlogs (ace cloxinanticheat.admin required)")
        return
    end
    local ok = pcall(function()
        SaveResourceFile(GetCurrentResourceName(), "violations.json", json.encode(recentViolations), -1)
    end)
    if ok then
        print(("[CloxinAntiCheat] exported %d violation(s) to violations.json"):format(#recentViolations))
    else
        print("[CloxinAntiCheat] WARN exportlogs save failed")
    end
end, false)

RegisterCommand("cloxinreload", function(src, args)
    if commandRateLimited(src) then
        return
    end
    if not isAdmin(src) then
        print("[CloxinAntiCheat] DENIED cloxinreload (ace cloxinanticheat.admin required)")
        return
    end
    local content = LoadResourceFile(GetCurrentResourceName(), "shared/config.lua")
    if not content then
        print("[CloxinAntiCheat] WARN reload failed: shared/config.lua not readable")
        return
    end
    local chunk, loadErr = load(content)
    if not chunk then
        print(("[CloxinAntiCheat] WARN reload failed: %s"):format(tostring(loadErr)))
        return
    end
    chunk()
    applyConfigProfile()
    rebuildDerivedSets()
    print(("[CloxinAntiCheat] config reloaded profile=%s kick=%s ban=%s"):format(
        tostring(CloxinConfig.profile), tostring(CloxinConfig.kickThreshold), tostring(CloxinConfig.banThreshold)))
end, false)

exports("GetViolationScore", function(playerId)
    return scores[tonumber(playerId)] or 0
end)

exports("GetRecentViolations", function(limit)
    local n = #recentViolations
    local wanted = tonumber(limit) or 10
    if wanted < 1 then wanted = 1 end
    if wanted > n then wanted = n end
    local out = {}
    for i = n - wanted + 1, n do
        out[#out + 1] = recentViolations[i]
    end
    return out
end)

-- Other server resources can call this after a legitimate teleport
-- (admin TP, instance warp) so the next sample starts a fresh baseline
-- instead of scoring the jump as a teleport violation.
exports("MarkTrustedTeleport", function(playerId)
    local pid = tonumber(playerId)
    if pid then
        states[pid] = nil
    end
    return true
end)

exports("IsWithinDistanceOfPed", function(playerId, coords, maxDistance)
    local ped = GetPlayerPed(tonumber(playerId))
    if ped == 0 or ped == nil or type(coords) ~= "table" then
        return false
    end
    return CloxinChecks.distance(GetEntityCoords(ped), coords) <= (tonumber(maxDistance) or 0)
end)

local lastSampleErrorLog = 0
CreateThread(function()
    while true do
        for _, pidStr in ipairs(GetPlayers()) do
            local ok, err = pcall(samplePlayer, tonumber(pidStr))
            if not ok then
                local now = GetGameTimer()
                if now - lastSampleErrorLog > 60000 then
                    lastSampleErrorLog = now
                    print(("[CloxinAntiCheat] WARN sample error: %s"):format(tostring(err)))
                end
            end
        end
        local playerCount = #GetPlayers()
        local intervalMult = (playerCount > 50 and 3) or (playerCount > 25 and 2) or 1
        Wait(CloxinConfig.sampleIntervalMs * intervalMult)
    end
end)

applyConfigProfile = function()
    local appliedConfig, profileApplied = CloxinChecks.applyProfile(CloxinConfig, CloxinConfig.profile)
    CloxinConfig = appliedConfig
    if not profileApplied then
        print(("[CloxinAntiCheat] WARN unknown profile %q, using config values as-is"):format(tostring(CloxinConfig.profile)))
    end
end

rebuildDerivedSets = function()
    bannedWeaponSet = {}
    blockedExplosionSet = {}
    blacklistedPedSet = {}
    perWeaponDamageCaps = {}
    perWeaponDistanceCaps = {}
    blockedEntityModelSet = {}
    for _, name in ipairs(CloxinConfig.bannedWeapons or {}) do
        bannedWeaponSet[joaat(name)] = true
    end
    for _, exType in ipairs(CloxinConfig.blockedExplosionTypes or {}) do
        blockedExplosionSet[tonumber(exType)] = true
    end
    for _, name in ipairs(CloxinConfig.blacklistedPedModels or {}) do
        blacklistedPedSet[joaat(name)] = true
    end
    for name, cap in pairs(CloxinConfig.maxWeaponDamageByWeapon or {}) do
        perWeaponDamageCaps[joaat(name)] = tonumber(cap)
    end
    for name, cap in pairs(CloxinConfig.maxDamageDistanceByWeapon or {}) do
        perWeaponDistanceCaps[joaat(name)] = tonumber(cap)
    end
    for _, name in ipairs(CloxinConfig.blockedEntityModels or {}) do
        blockedEntityModelSet[joaat(name)] = true
    end
end

applyConfigProfile()
for _, warning in ipairs(CloxinChecks.validateConfig(CloxinConfig)) do
    print(("[CloxinAntiCheat] CONFIG WARN %s"):format(warning))
end
loadScores()
loadBans()
rebuildDerivedSets()
print(("[CloxinAntiCheat] loaded: bans=%d banned_weapons=%d kick=%d ban=%d auto_ban=%s profile=%s blocked_explosions=%d blacklisted_peds=%d"):format(
    #bans, #CloxinConfig.bannedWeapons, CloxinConfig.kickThreshold, CloxinConfig.banThreshold, tostring(CloxinConfig.enableAutoBan), tostring(CloxinConfig.profile), #(CloxinConfig.blockedExplosionTypes or {}), #(CloxinConfig.blacklistedPedModels or {})))
