-- Installed by dh_external_app.py. This launcher never loads Linoria.
local env = getgenv()
local files = {"dh_external_runtime.lua", "dh_2_parry.lua", "dh_desktop_settings.lua"}
local compiled = {}
for _, name in ipairs(files) do
    local source = readfile("MissionHunterESP/external/" .. name)
    if source:sub(1,3) == "\239\187\191" then source = source:sub(4) end
    local fn, err = loadstring(source, name)
    assert(fn, err)
    table.insert(compiled, fn)
end
if env.__DH and env.__DH.Unload then
    env.__DH.Unload()
elseif env.__DH and env.__DH.Library then
    env.__DH.Library:Unload()
end
if env.__DHExternalESPStop then env.__DHExternalESPStop() end
env.__DH = {}
for index, fn in ipairs(compiled) do
    local ok, err = pcall(fn)
    if not ok then
        if env.__DH and env.__DH.Unload then env.__DH.Unload() end
        error(files[index] .. ": " .. tostring(err))
    end
end

-- Retry only the renderer bridge. Internal modules above remain running.
local runtime = env.__DH
task.spawn(function()
    while env.__DH == runtime do
        local ok = pcall(function()
            local source = readfile("MissionHunterESP/external/dh_external_esp.lua")
            if source:sub(1,3) == "\239\187\191" then source = source:sub(4) end
            local fn, err = loadstring(source, "dh_external_esp.lua")
            assert(fn, err)
            fn()
        end)
        if ok then return end
        runtime.RendererConnected = false
        task.wait(2)
    end
end)
