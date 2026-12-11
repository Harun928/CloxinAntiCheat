-- Pure check helpers shared by server logic and the standalone lua tests.
CloxinChecks = CloxinChecks or {}

function CloxinChecks.distance(a, b)
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    local dz = (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function CloxinChecks.speedBetween(prevPos, prevMs, pos, nowMs)
    local dt = (nowMs - prevMs) / 1000.0
    if dt <= 0 then
        return 0.0
    end
    return CloxinChecks.distance(prevPos, pos) / dt
end

function CloxinChecks.isTeleport(prevPos, prevMs, pos, nowMs, maxSpeed)
    local speed = CloxinChecks.speedBetween(prevPos, prevMs, pos, nowMs)
    return speed > maxSpeed, speed
end

function CloxinChecks.isSuddenHeal(prevHealth, health, dtMs, maxPerSecond, tolerance)
    if health <= prevHealth then
        return false
    end
    local allowed = (maxPerSecond * (dtMs / 1000.0)) + (tolerance or 0)
    return (health - prevHealth) > allowed
end

function CloxinChecks.isBannedWeapon(weaponHash, bannedSet)
    if not bannedSet then
        return false
    end
    return bannedSet[weaponHash] == true
end

function CloxinChecks.matchesSuspiciousResource(name, patterns)
    if type(name) ~= "string" or type(patterns) ~= "table" then
        return false, nil
    end
    local lower = string.lower(name)
    for _, pat in ipairs(patterns) do
        if type(pat) == "string" and pat ~= "" then
            if string.find(lower, string.lower(pat), 1, true) then
                return true, pat
            end
        end
    end
    return false, nil
end


-- Returns a shallow copy of config with the named preset applied.
-- Second return value is true when the preset existed and was applied.
function CloxinChecks.applyProfile(config, profileName, presets)
    local out = {}
    for k, v in pairs(config or {}) do
        out[k] = v
    end
    local all = presets or CloxinPresets
    local preset = all and profileName and all[profileName]
    if type(preset) ~= "table" then
        return out, false
    end
    for k, v in pairs(preset) do
        out[k] = v
    end
    return out, true
end


function CloxinChecks.weaponDamageExceeded(weaponType, damage, globalCap, perWeaponCaps)
    if type(damage) ~= "number" then
        return false, nil
    end
    local cap = perWeaponCaps and perWeaponCaps[weaponType]
    if cap == nil then
        cap = globalCap
    end
    if not cap or cap <= 0 then
        return false, nil
    end
    return damage > cap, cap
end


function CloxinChecks.isImpossibleDistance(attackerPos, victimPos, maxDistance)
    if not attackerPos or not victimPos or not maxDistance or maxDistance <= 0 then
        return false
    end
    return CloxinChecks.distance(attackerPos, victimPos) > maxDistance
end


function CloxinChecks.verticalSpeed(prevPos, prevMs, pos, nowMs)
    local dt = (nowMs - prevMs) / 1000.0
    if dt <= 0 then
        return 0.0
    end
    return ((pos.z or 0) - (prevPos.z or 0)) / dt
end


function CloxinChecks.headingDelta(a, b)
    local diff = math.abs((a or 0) - (b or 0)) % 360.0
    if diff > 180.0 then
        diff = 360.0 - diff
    end
    return diff
end

function CloxinChecks.isSnap(prevHeading, heading, dtMs, maxIntervalMs, minAngleDeg)
    if dtMs <= 0 or dtMs > maxIntervalMs then
        return false
    end
    return CloxinChecks.headingDelta(prevHeading, heading) >= minAngleDeg
end


function CloxinChecks.validateConfig(cfg)
    local warnings = {}
    if not cfg then
        return { "config is nil" }
    end
    if (cfg.sampleIntervalMs or 2000) < 100 then
        warnings[#warnings + 1] = "sampleIntervalMs below 100"
    end
    if (cfg.kickThreshold or 30) <= 0 then
        warnings[#warnings + 1] = "kickThreshold must be positive"
    end
    if (cfg.banThreshold or 60) < (cfg.kickThreshold or 30) then
        warnings[#warnings + 1] = "banThreshold below kickThreshold"
    end
    if (cfg.maxDamageDistance or 1000) < 0 then
        warnings[#warnings + 1] = "maxDamageDistance is negative"
    end
    if (cfg.scoreDecayPerMinute or 0) < 0 then
        warnings[#warnings + 1] = "scoreDecayPerMinute is negative"
    end
    if cfg.schemaVersion ~= nil and cfg.schemaVersion ~= 1 then
        warnings[#warnings + 1] = "unsupported config schemaVersion " .. tostring(cfg.schemaVersion) .. " (expected 1)"
    end
    return warnings
end


function CloxinChecks.verticalDrop(prevPos, pos)
    return (prevPos.z or 0) - (pos.z or 0)
end


function CloxinChecks.isRateLimited(lastAt, now, cooldownMs)
    if lastAt == nil then
        return false
    end
    return (now - lastAt) < (cooldownMs or 0)
end
