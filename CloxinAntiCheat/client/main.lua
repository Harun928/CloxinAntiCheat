-- Minimal client reporter: sends the locally visible resource names to the
-- server once, a few seconds after joining, then periodic heartbeats with
-- the client's own view of position/health/armour/weapon. The server treats
-- the sender as the source (it never trusts a claimed player id), compares
-- heartbeat claims against its own sampled state, and a tampered client
-- can simply skip or forge these - which is why they are only one scoring
-- signal among the server-side checks, never a sole ban reason.
local reported = false

local function scanAndReport()
    if reported then
        return
    end
    reported = true
    local names = {}
    for i = 0, GetNumResources() - 1 do
        local name = GetResourceByFindIndex(i)
        if name then
            names[#names + 1] = name
        end
    end
    TriggerServerEvent("CloxinAntiCheat:reportResources", names)
end

CreateThread(function()
    Wait(3000)
    scanAndReport()
    while true do
        Wait(CloxinConfig.heartbeatIntervalMs or 5000)
        local ped = PlayerPedId()
        if ped and ped ~= 0 then
            local coords = GetEntityCoords(ped)
            TriggerServerEvent(
                "CloxinAntiCheat:heartbeat",
                { x = coords.x, y = coords.y, z = coords.z },
                GetEntityHealth(ped),
                GetPedArmour(ped),
                GetSelectedPedWeapon(ped)
            )
        end
    end
end)
