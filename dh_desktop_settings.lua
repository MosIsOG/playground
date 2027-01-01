-- Run after the hub. The desktop app installs this file into Wave Workspace.
local env = getgenv()
local S = env.__DH
if not (S and S.Config and S.ParryData) then
    -- Older desktop shortcuts may invoke this module before the game runtime.
    -- The external launcher starts this module again in the correct order.
    local source
    if readfile then
        local ok, content = pcall(readfile, "MissionHunterESP/external/dh_autoexecute.lua")
        if ok then source = content end
    end
    source = source or game:HttpGet("https://raw.githubusercontent.com/MosIsOG/playground/main/dh_autoexecute.lua")
    if source:sub(1,3) == "\239\187\191" then source = source:sub(4) end
    local fn, err = loadstring(source, "dh_autoexecute.lua")
    assert(fn, err)
    fn()
    return
end
if S.StopDesktopSettings then S.StopDesktopSettings() end
local Http = game:GetService("HttpService")
local player = game:GetService("Players").LocalPlayer
local folder = S.ConfigFolder
local commandPath = folder .. "/desktop_command_" .. player.Name .. ".json"
local statusPath = folder .. "/desktop_status_" .. player.Name .. ".json"
local session = Http:GenerateGUID(false)
local running, lastCommand, lastError = true, "", ""
local function readJSON(path)
    local ok, result = pcall(function() return Http:JSONDecode(readfile(path)) end)
    if ok and type(result) == "table" then return result end
end
local old = readJSON(commandPath)
if old then lastCommand = tostring(old.id or "") end

local function applyConfig(patch)
    assert(type(patch) == "table", "Settings must be an object")
    for key, value in pairs(patch) do
        local default = S.DefaultConfig[key]
        assert(default ~= nil and type(value) == type(default), "Invalid setting: " .. tostring(key))
        if type(value) == "number" then
            assert(value == value and math.abs(value) < 1e8, "Invalid number")
        end
        if key == "ParryKey" then assert(Enum.KeyCode[value], "Invalid parry key") end
        local control = S.Toggles[key] or S.Options[key]
        local schema = S.SettingsSchema and S.SettingsSchema[key]
        if schema and schema.values then assert(table.find(schema.values, value), "Invalid choice: " .. key) end
        if control then
            if control.Values then
                assert(table.find(control.Values, value), "Invalid choice: " .. key)
            end
        end
    end
    if S.ApplyDesktopSettings then S.ApplyDesktopSettings(patch) return end
    for key, value in pairs(patch) do
        local control = S.Toggles[key] or S.Options[key]
        if control then control:SetValue(value) else S.Config[key] = value end
    end
    S.SaveConfigs()
end

local function handle(command)
    if command.action == "settings" then
        applyConfig(command.patch)
    elseif command.action == "profile" then
        local name = command.profile
        assert(type(name) == "string" and #name > 0 and #name <= 80, "Invalid profile name")
        if command.create then
            assert(not S.Configs[name], "Profile already exists")
            S.Configs[name] = S.copyTable(S.DesktopConfig and S.DesktopConfig() or S.Config)
        end
        assert(S.Configs[name], "Profile missing")
        if S.ApplyDesktopProfile then S.ApplyDesktopProfile(name) return end
        local names = {}
        for key in pairs(S.Configs) do table.insert(names, key) end
        table.sort(names)
        S.Options.ConfigSelector:SetValues(names)
        S.Options.ConfigSelector:SetValue(name)
    elseif command.action == "parry" then
        local entry = S.ParryData[tostring(command.entry)]
        assert(entry, "Parry entry no longer exists")
        if command.reset then
            S.ResetEntry(entry)
            S.QueueOverrideSave()
        else
            local patch = command.patch
            assert(type(patch) == "table" and type(patch.enabled) == "boolean", "Invalid parry patch")
            assert(patch.action == "parry" or patch.action == "dodge", "Invalid parry action")
            assert(patch.trigger == "delay" or patch.trigger == "distance", "Invalid trigger")
            assert(type(patch.delay) == "number" and patch.delay >= 0 and patch.delay <= 10, "Delay must be 0–10")
            assert(type(patch.distance) == "number" and patch.distance > 0 and patch.distance < math.huge,
                "Distance must be a positive finite number")
            if patch.distance ~= entry.distance then entry.rangeOverride = patch.distance end
            for _, key in ipairs({"enabled", "action", "trigger", "delay", "distance"}) do
                entry[key] = patch[key]
            end
            S.Touch(entry)
        end
        if S.RefreshParryTable then S.RefreshParryTable() end
    else
        error("Unknown desktop action")
    end
end

S.StopDesktopSettings = function() running = false end
table.insert(S.Connections, {Disconnect = S.StopDesktopSettings})
task.spawn(function()
    while running do
        local command = readJSON(commandPath)
        if command and command.session == session and type(command.id) == "string"
            and command.id ~= lastCommand then
            lastCommand = command.id
            local ok, err = pcall(handle, command)
            lastError = ok and "" or tostring(err)
        end
        local entries, profiles, metadata = {}, {}, S.SettingsSchema or {}
        for name in pairs(S.Configs) do table.insert(profiles, name) end
        table.sort(profiles)
        for id, entry in pairs(S.ParryData) do
            table.insert(entries, {id=id, name=entry.name, style=entry.style,
                enabled=entry.enabled, action=entry.action, trigger=entry.trigger,
                delay=entry.delay, distance=entry.distance})
        end
        table.sort(entries, function(a,b) return a.style .. a.name < b.style .. b.name end)
        for key in pairs(S.DefaultConfig) do
            local option = S.Options[key]
            if option then
                metadata[key] = {
                    min = type(option.Min) == "number" and option.Min or nil,
                    max = type(option.Max) == "number" and option.Max or nil,
                    values = type(option.Values) == "table" and option.Values or nil,
                }
            end
        end
        pcall(writefile, statusPath, Http:JSONEncode({
            session=session, username=player.Name, updated=os.time(),
            config=S.DesktopConfig and S.DesktopConfig() or S.Config,
            defaults=S.DefaultConfig, profiles=profiles,
            profile=S.CurrentConfig, parries=entries, metadata=metadata,
            lastCommand=lastCommand, error=lastError,
            externalOnly=S.ExternalOnly == true, rendererConnected=S.RendererConnected,
        }))
        task.wait(0.5)
    end
end)
