-- Minimal client reporter: sends the locally visible resource names to the
-- server once, a few seconds after joining. The server treats the sender as
-- the source (it never trusts a claimed player id from the client), and a
-- tampered client can simply skip this - which is why this is only one
-- scoring signal among the server-side checks, never a sole ban reason.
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
end)
