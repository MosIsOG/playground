-- Headless runtime for dh_external_app.py. No Linoria or in-game GUI.
local S = getgenv().__DH
S.ExternalOnly = true
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local UserInputService = game:GetService("UserInputService")
local Connections = {}
local ConfigFolder = "MissionHunterESP"
local DefaultConfig = {
    Enabled = true,
    ShowNames = true,
    ShowBars = true,
    ShowNPCs = true,
    ShowValues = true,
    ESPThroughWalls = false,
    Fullbright = false,
    FullbrightIntensity = 50,
    ShowWalkspeed = true,
    WalkspeedMultiplier = 1.0,
    MaxDistance = 1500,
    TextSize = 14,
    BarWidth = 160,
    BarHeight = 7,
    YOffset = 60,

    AutoParry = false,
    ParryRange = 20,
    ParryCooldown = 0.4,
    PingComp = 0,
    FeintCancel = true,
    AutoTuneParry = true,
    UseImpactKeyframes = false,
    FeintRadius = 15,
    FacingCheck = true,
    ParryPlayersOnly = true,
    OppositeTeamParry = false,
    ParryMethod = "Key",     -- "Key" or "Remote"
    ParryKey = "F",
    ParryHold = 0.08,
    ParryDebug = false,
    DodgeDirection = "Right",
    DodgeTime = 0.35,

    EffectParry = true,
    TemariProjectileParry = true,
    EffectRange = 35,  -- max studs from player for an effect to be considered targeting us
    PostParryDodge = false,  -- dodge incoming attacks during the 0.5s failed-parry recovery window

    WalkspeedMode = "Direct",   -- "Direct" (plain WalkSpeed) or "Velocity" (BodyVelocity bypass)
    WalkspeedThreshold = 1.5,   -- Direct→Velocity crossover in Auto; also the safe Direct cap

    PayloadFarm = false,        -- auto-hold LMB to keep bar on marker in Payload Cart minigame
    GourdFarm = false,          -- auto-complete Gourd Training
}


local function copyTable(t)
    local c = {}
    for k,v in pairs(t) do c[k] = v end
    return c
end
local function readJSON(path)
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
    if ok and type(data) == "table" then return data end
end
local saved = readJSON(ConfigFolder .. "/external_configs.json")
    or readJSON(ConfigFolder .. "/configs.json") or {}
local Configs = saved.Configs or {}
S.CurrentConfig = saved.CurrentConfig or "Default"
if not Configs.Default then Configs.Default = copyTable(DefaultConfig) end
if not Configs[S.CurrentConfig] then S.CurrentConfig = "Default" end
local Config = copyTable(DefaultConfig)
for key,value in pairs(Configs[S.CurrentConfig]) do
    if type(value) == type(DefaultConfig[key]) then Config[key] = value end
end
Config.OverlayESP = true
local desiredEnabled = Config.Enabled
Config.Enabled = false -- Features wait for the renderer's live acknowledgement.
local function SaveConfigs()
    local snapshot = copyTable(Config)
    snapshot.Enabled = desiredEnabled
    Configs[S.CurrentConfig] = snapshot
    writefile(ConfigFolder .. "/external_configs.json",
        HttpService:JSONEncode({CurrentConfig=S.CurrentConfig, Configs=Configs}))
end
local function QueueSave() pcall(SaveConfigs) end
local fullbrightApplied = false
local originalLighting

local function SetFullbright(enabled)
    if enabled and not fullbrightApplied then
        originalLighting = { Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
            Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
            FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows }
        fullbrightApplied = true
    elseif not enabled and fullbrightApplied then
        for property, value in pairs(originalLighting) do Lighting[property] = value end
        originalLighting, fullbrightApplied = nil, false
        return
    end
    if enabled then
        local alpha = math.clamp((tonumber(Config.FullbrightIntensity) or 50) / 100, 0, 1)
        Lighting.Ambient = originalLighting.Ambient:Lerp(Color3.new(1, 1, 1), alpha)
        Lighting.OutdoorAmbient = originalLighting.OutdoorAmbient:Lerp(Color3.new(1, 1, 1), alpha)
        Lighting.Brightness = originalLighting.Brightness + (3 - originalLighting.Brightness) * alpha
        Lighting.ClockTime = originalLighting.ClockTime + (14 - originalLighting.ClockTime) * alpha
        Lighting.FogEnd = originalLighting.FogEnd + (100000 - originalLighting.FogEnd) * alpha
        Lighting.GlobalShadows = false
    end
end


local WalkConn, WalkBase, WalkApplied
local WalkBoostBV  -- BodyVelocity used in Velocity mode

local function GetHumanoid()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function DestroyBoostBV()
    if WalkBoostBV then
        WalkBoostBV:Destroy()
        WalkBoostBV = nil
    end
end

local function StopWalkspeed(restore)
    if WalkConn then
        WalkConn:Disconnect()
        WalkConn = nil
    end
    DestroyBoostBV()
    if restore then
        local h = GetHumanoid()
        if h then
            local base = h:GetAttribute("WalkSpeed") or WalkBase
            if base then h.WalkSpeed = base end
        end
    end
    WalkBase, WalkApplied = nil, nil
end

local function StartWalkspeed()
    StopWalkspeed(false)
    WalkConn = RunService.RenderStepped:Connect(function()
        if not Config.Enabled or not Config.ShowWalkspeed then
            DestroyBoostBV()
            return
        end
        local h = GetHumanoid()
        if not h then return end
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")

        local ws = h.WalkSpeed
        local attr = h:GetAttribute("WalkSpeed")

        if attr then
            WalkBase = attr
        elseif not WalkBase or not WalkApplied or math.abs(ws - WalkApplied) > 0.01 then
            -- game changed speed itself → treat as new base (prevents compounding)
            WalkBase = ws
        end

        local mult = Config.WalkspeedMultiplier
        local useVelocity = Config.WalkspeedMode == "Velocity"
            or (Config.WalkspeedMode == "Auto" and mult > Config.WalkspeedThreshold)

        if not useVelocity then
            -- ── Direct mode ──────────────────────────────────────────────────────
            -- Plain WalkSpeed change. Works fine below the game's anti-cheat threshold.
            -- Above that threshold the server rejects position deltas → rubber band.
            DestroyBoostBV()
            local target = WalkBase * mult
            if math.abs(ws - target) > 0.01 then
                h.WalkSpeed = target
            end
            WalkApplied = target
        else
            -- ── Velocity mode ─────────────────────────────────────────────────────
            -- Keep WalkSpeed at the server-safe base so position-delta validation
            -- passes, then push extra speed via BodyVelocity. Bypasses anti-cheats
            -- that only validate the WalkSpeed *property*, not raw velocity.
            -- If the game validates raw velocity too, lower WalkspeedMultiplier until
            -- rubber banding stops — there is no way past a strict velocity check.
            if math.abs(ws - WalkBase) > 0.01 then
                h.WalkSpeed = WalkBase  -- restore base so server validation agrees
            end
            WalkApplied = WalkBase

            if hrp then
                if not WalkBoostBV or not WalkBoostBV.Parent then
                    WalkBoostBV = Instance.new("BodyVelocity")
                    WalkBoostBV.Name = "WalkBoost"
                    WalkBoostBV.MaxForce = Vector3.new(1e5, 0, 1e5)
                    WalkBoostBV.P = 1e4
                    WalkBoostBV.Parent = hrp
                end

                local moveDir = h.MoveDirection
                if moveDir.Magnitude > 0.1 then
                    -- Full desired speed in movement direction (overrides Humanoid physics)
                    WalkBoostBV.Velocity = moveDir.Unit * (WalkBase * mult)
                else
                    WalkBoostBV.Velocity = Vector3.zero
                end
            end
        end
    end)
end

table.insert(Connections, LocalPlayer.CharacterAdded:Connect(function()
    -- BodyVelocity lives in the old character; it's already gone on respawn, just nil the ref
    WalkBoostBV = nil
    if Config.ShowWalkspeed then
        task.wait(0.1)
        StartWalkspeed()
    end
end))


-- UI-free consumers of the existing autofarm and Chase code.
do
    local VIM       = game:GetService("VirtualInputManager")
    local mouseHeld = false
    local lastBarCenter, lastSample = nil, nil
    local barVelocity = 0

    local function getBarHolder()
        local gui = LocalPlayer.PlayerGui
        local f = gui:FindFirstChild("HUD_Stay_IgnoreInset")
        f = f and f:FindFirstChild("Interactions")
        f = f and f:FindFirstChild("Minigames")
        f = f and f:FindFirstChild("KeepBarOverLine")
        f = f and f:FindFirstChild("Main")
        f = f and f:FindFirstChild("MainBarHolder")
        return f
    end

    local afConn = RunService.Heartbeat:Connect(function()
        if not Config.Enabled or not Config.PayloadFarm then
            if mouseHeld then VIM:SendMouseButtonEvent(1, 1, 0, false, game, 0); mouseHeld = false end
            return
        end

        local holder = getBarHolder()
        if not holder then
            lastBarCenter, lastSample, barVelocity = nil, nil, 0
            if mouseHeld then VIM:SendMouseButtonEvent(1, 1, 0, false, game, 0); mouseHeld = false end
            return
        end

        local bar    = holder:FindFirstChild("Bar")
        local marker = holder:FindFirstChild("Marker")
        if not bar or not marker then
            lastBarCenter, lastSample, barVelocity = nil, nil, 0
            if mouseHeld then VIM:SendMouseButtonEvent(1, 1, 0, false, game, 0); mouseHeld = false end
            return
        end

        local barSize = bar.Size.X.Scale
        if barSize <= 0 then
            if mouseHeld then VIM:SendMouseButtonEvent(1, 1, 0, false, game, 0); mouseHeld = false end
            return
        end

        -- Predict the white bar's next position from its recent direction and
        -- speed. This handles reversals/acceleration better than a position-
        -- only check and gives the input a small latency lead.
        local barPos      = bar.Position.X.Scale
        local markerPos   = marker.Position.X.Scale
        local markerSize  = marker.Size.X.Scale
        local now = os.clock()
        if lastBarCenter and lastSample then
            local dt = math.clamp(now - lastSample, 1 / 240, 0.10)
            local instantVelocity = (barPos - lastBarCenter) / dt
            barVelocity = barVelocity * 0.65 + instantVelocity * 0.35
        end
        lastBarCenter, lastSample = barPos, now
        local lookAhead = math.clamp(0.055 + math.abs(barVelocity) * 0.012, 0.055, 0.16)
        local predictedPos = math.clamp(barPos + barVelocity * lookAhead, 0, 1)
        local barLeft     = predictedPos - barSize / 2
        local barRight    = predictedPos + barSize / 2
        local markerLeft  = markerPos - markerSize / 2
        local markerRight = markerPos + markerSize / 2
        local margin      = math.min(0.01, markerSize * 0.12)

        local shouldHold
        -- Hysteresis: enter the green range before releasing, and do not
        -- immediately reverse direction while the edges are touching.
        if barRight < markerLeft + margin then
            shouldHold = true
        elseif barLeft > markerRight - margin then
            shouldHold = false
        else
            shouldHold = mouseHeld  -- inside bar: keep current state
        end

        if shouldHold then
            VIM:SendMouseButtonEvent(1, 1, 0, true, game, 0)  -- resend every frame to prevent auto-release
            mouseHeld = true
        else
            if mouseHeld then VIM:SendMouseButtonEvent(1, 1, 0, false, game, 0); mouseHeld = false end
        end
    end)

    table.insert(Connections, afConn)
end

-- ==================== CHASE KEYBIND ====================
-- Chase is stored as a skillTemplate in the Backpack. Resolve it by its
-- ToolName attribute so it does not need to occupy a main/loadout slot.
do
    local chaseBusy = false

    local function findChaseTool()
        local character = LocalPlayer.Character
        local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")

        for _, container in ipairs({ character, backpack }) do
            if container then
                for _, tool in ipairs(container:GetChildren()) do
                    if tool:IsA("Tool") and tool:GetAttribute("ToolName") == "Chase" then
                        return tool
                    end
                end
            end
        end
    end

    local chaseConn = UserInputService.InputBegan:Connect(function(input, processed)
        if not Config.Enabled or processed or chaseBusy or input.KeyCode ~= Enum.KeyCode.Z then return end

        local character = LocalPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local chase = findChaseTool()
        if not humanoid or not chase then return end

        chaseBusy = true
        humanoid:EquipTool(chase)
        task.wait()
        if chase.Parent == character then
            chase:Activate()
        end
        task.delay(0.25, function()
            chaseBusy = false
        end)
    end)
    table.insert(Connections, chaseConn)
end

-- ==================== GOURD TRAINING AUTOFARM ====================
do
    local VIM = game:GetService("VirtualInputManager")
    local handledPrompts = setmetatable({}, { __mode = "k" })
    local lastMash = 0
    local keys = { W = Enum.KeyCode.W, A = Enum.KeyCode.A, S = Enum.KeyCode.S, D = Enum.KeyCode.D }

    local function pressGourdKey(keyCode, hold)
        VIM:SendKeyEvent(true, keyCode, false, game)
        task.delay(hold or 0.035, function()
            VIM:SendKeyEvent(false, keyCode, false, game)
        end)
    end

    local gourdConn = RunService.Heartbeat:Connect(function()
        if not Config.Enabled or not Config.GourdFarm then return end

        local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local training = gui and gui:FindFirstChild("BreathTraining")
        if not training or not training.Enabled then return end

        local directions = {
            training:FindFirstChild("Top"), training:FindFirstChild("Left"),
            training:FindFirstChild("Bottom"), training:FindFirstChild("Right"),
        }
        local foundPrompt = false

        for _, direction in ipairs(directions) do
            if direction and direction.Visible then
                for _, prompt in ipairs(direction:GetChildren()) do
                    if prompt.Name == "Hit" and prompt:IsA("GuiObject") and not handledPrompts[prompt] then
                        local label = prompt:FindFirstChild("TextLabel", true)
                        local keyCode = label and keys[label.Text:upper()]
                        if keyCode then
                            foundPrompt = true
                            local targetCenter = direction.AbsolutePosition + direction.AbsoluteSize / 2
                            local promptCenter = prompt.AbsolutePosition + prompt.AbsoluteSize / 2
                            local distance = (promptCenter - targetCenter).Magnitude
                            if distance <= math.max(14, direction.AbsoluteSize.X * 0.08) then
                                handledPrompts[prompt] = true
                                pressGourdKey(keyCode)
                            end
                        end
                    end
                end
            end
        end

        local mash = training:FindFirstChild("Mash")
        if mash and mash.Visible and not foundPrompt then
            local now = os.clock()
            if now - lastMash >= 0.045 then
                lastMash = now
                pressGourdKey(Enum.KeyCode.W, 0.025)
            end
        end
    end)
    table.insert(Connections, gourdConn)
end


-- Release held inputs when closing this runtime.
table.insert(Connections, {
    Disconnect = function()
        VirtualInputManager:SendMouseButtonEvent(1, 1, 0, false, game, 0)
        for _, key in ipairs({Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
            Enum.KeyCode.F, Enum.KeyCode.Q}) do
            VirtualInputManager:SendKeyEvent(false, key, false, game)
        end
    end,
})
S.Config, S.DefaultConfig, S.Configs = Config, DefaultConfig, Configs
S.ConfigFolder, S.copyTable, S.Connections = ConfigFolder, copyTable, Connections
S.SaveConfigs, S.QueueSave = SaveConfigs, QueueSave
S.Players, S.LocalPlayer, S.Workspace = Players, LocalPlayer, Workspace
S.RunService, S.HttpService, S.ReplicatedStorage = RunService, HttpService, ReplicatedStorage
S.VirtualInputManager = VirtualInputManager
S.Toggles, S.Options = {}, {}
S.SettingsSchema = {
    ParryMethod={values={"Key","Remote"}}, DodgeDirection={values={"Right","Left","Front","Back"}},
    WalkspeedMode={values={"Direct","Velocity","Auto"}},
}
local function refreshFeatures()
    Config.Enabled = S.RendererConnected == true and desiredEnabled
    Config.OverlayESP = true
    if Config.Enabled and Config.ShowWalkspeed then StartWalkspeed() else StopWalkspeed(true) end
    SetFullbright(Config.Enabled and Config.Fullbright)
end
S.SetRendererConnected = function(value)
    if S.RendererConnected ~= value then S.RendererConnected = value refreshFeatures() end
end
S.DesktopConfig = function()
    local c = copyTable(Config)
    c.Enabled = desiredEnabled
    return c
end
S.ApplyDesktopSettings = function(patch)
    if patch.Enabled ~= nil then desiredEnabled = patch.Enabled end
    for key,value in pairs(patch) do Config[key] = value end
    refreshFeatures()
    SaveConfigs()
end
S.ApplyDesktopProfile = function(name)
    S.CurrentConfig = name
    for key,value in pairs(DefaultConfig) do
        local savedValue = Configs[name][key]
        Config[key] = type(savedValue) == type(value) and savedValue or value
        if type(value) == "boolean" and savedValue == false then Config[key] = false end
    end
    desiredEnabled = Config.Enabled
    refreshFeatures()
    SaveConfigs()
end
table.insert(Connections, RunService.Heartbeat:Connect(function()
    SetFullbright(Config.Enabled and Config.Fullbright)
end))
S.Unload = function()
    Config.Enabled = false
    pcall(SaveConfigs)
    if S.SaveOverrides then pcall(S.SaveOverrides) end
    if getgenv().__DHExternalESPStop then getgenv().__DHExternalESPStop() end
    for _, connection in ipairs(Connections) do pcall(function() connection:Disconnect() end) end
    table.clear(Connections)
    StopWalkspeed(true)
    SetFullbright(false)
    if getgenv().__DH == S then getgenv().__DH = nil end
end
