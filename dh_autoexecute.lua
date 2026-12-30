-- External-only autoexecute entry. Safe to run before the desktop app starts.
-- No Linoria, Drawing or BillboardGui fallback is loaded.
local env = getgenv()
local token = {}
env.__DHExternalAutoToken = token
local old = env.__DH
if old and old.ExternalOnly and old.ParryData and old.StopDesktopSettings then return end
if old and old.Library then
    pcall(function() old.Library:Unload() end)
elseif old and old.Unload then
    pcall(old.Unload)
end
local remoteSource
task.spawn(function()
    local lastError
    while env.__DHExternalAutoToken == token do
        local active = env.__DH
        if active and active.ExternalOnly and active.ParryData and active.StopDesktopSettings then return end
        local ok, err = pcall(function()
            local source
            if readfile then
                local found, content = pcall(readfile, "MissionHunterESP/external/dh_external_launcher.lua")
                if found then source = content end
            end
            if not source then
                if not remoteSource then
                    remoteSource = game:HttpGet(
                        "https://raw.githubusercontent.com/MosIsOG/playground/main/dh_external_launcher.lua")
                end
                source = remoteSource
            end
            if source:sub(1,3) == "\239\187\191" then source = source:sub(4) end
            local fn, compileError = loadstring(source, "dh_external_launcher.lua")
            assert(fn, compileError)
            if env.__DHExternalAutoToken ~= token then return end
            fn()
        end)
        if ok and env.__DH and env.__DH.ExternalOnly
            and env.__DH.ParryData and env.__DH.StopDesktopSettings then return end
        if not ok and tostring(err) ~= lastError then
            lastError = tostring(err)
            warn("[DH External] Waiting for the desktop app: " .. lastError)
        end
        task.wait(2)
    end
end)
