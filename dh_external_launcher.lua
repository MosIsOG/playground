-- Installed by dh_external_app.py. This launcher never loads Linoria.
local env = getgenv()
local Http = game:GetService("HttpService")
local files = {"dh_external_runtime.lua", "dh_2_parry.lua", "dh_external_esp.lua", "dh_desktop_settings.lua"}
local compiled = {}
for _, name in ipairs(files) do
    local source = readfile("MissionHunterESP/external/" .. name)
    if source:sub(1,3) == "\239\187\191" then source = source:sub(4) end
    local fn, err = loadstring(source, name)
    assert(fn, err)
    table.insert(compiled, fn)
end
-- Confirm the renderer before enabling any gameplay feature.
local requestAPI = request or http_request or (env.syn and env.syn.request)
assert(requestAPI, "Executor HTTP requests are required")
local connection = Http:JSONDecode(readfile("MissionHunterESP/external_esp_connection.json"))
assert(connection.url:match("^http://127%.0%.0%.1:%d+/snapshot$"), "Expected localhost renderer")
local response = requestAPI({
    Url=connection.url, Method="POST",
    Headers={["Content-Type"]="application/json", Authorization="Bearer " .. connection.token},
    Body='{"width":1,"height":1,"pid":0,"entities":[]}',
})
assert(response and tonumber(response.StatusCode) == 204, "Start dh_external_app.py first")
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
