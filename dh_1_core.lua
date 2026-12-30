-- Jitler Hub ESP (merged + fixed, v4)
-- Players = HP / LF / PT bars (BillboardGui) + Walkspeed Multiplier
-- NPCs    = Green HP bar, no name
-- Auto Parry / Dodge tab + Parry Table window (spreadsheet-style editor)
-- Menu key: F4 (changeable in Config tab) | Parry Table key: F7

-- ==================== REMOTE LOADER ====================
local loader = loadstring or load
local function safeRequire(url)
    if not loader then
        warn("Executor has no loadstring; skipping remote script: " .. url)
        return
    end

    local okFetch, srcOrErr = pcall(game.HttpGet, game, url)
    if not okFetch then
        warn("Failed to fetch remote script: " .. tostring(srcOrErr))
        return
    end

    local fn, compileErr = loader(srcOrErr)
    if not fn then
        warn("Failed to compile remote script: " .. tostring(compileErr))
        return
    end

    local okRun, runErr = pcall(fn)
    if not okRun then
        warn("Remote script error: " .. tostring(runErr))
    end
end

safeRequire("https://raw.githubusercontent.com/MosIsOG/playground/main/mod_detector.txt")

-- ==================== LIBRARIES ====================
local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()

local Options = Library.Options or getgenv().Options
local Toggles = Library.Toggles or getgenv().Toggles

-- ==================== SERVICES ====================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local S = getgenv().__DH

-- ==================== CONFIG ====================
local DefaultConfig = {
    Enabled = true,
    ShowNames = true,
    ShowBars = true,
    ShowNPCs = true,
    ShowValues = true,
    ESPThroughWalls = false,
    OverlayESP = false,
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
    for k, v in pairs(t) do c[k] = v end
    return c
end

local Config = copyTable(DefaultConfig)
local Configs = {}
S.CurrentConfig = S.CurrentConfig or "Default"

local ConfigFolder = "MissionHunterESP"
local ConfigFile = "configs.json"

-- ==================== STATE ====================
local ESP_Cache = {}
local LiveFolder = Workspace:FindFirstChild("Live")
local Connections = {}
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

-- ==================== CONFIG SAVE / LOAD ====================
local function SaveConfigs()
    local ok, err = pcall(function()
        if makefolder and isfolder and not isfolder(ConfigFolder) then
            makefolder(ConfigFolder)
        end
        Configs[S.CurrentConfig] = copyTable(Config)
        writefile(
            ConfigFolder .. "/" .. ConfigFile,
            HttpService:JSONEncode({ CurrentConfig = S.CurrentConfig, Configs = Configs })
        )
    end)
    if not ok then warn("Failed to save configs: " .. tostring(err)) end
end

-- debounced so dragging a slider doesn't spam writefile
local saveQueued = false
local function QueueSave()
    if saveQueued then return end
    saveQueued = true
    task.delay(0.5, function()
        saveQueued = false
        SaveConfigs()
    end)
end

local function LoadConfigs()
    local ok, err = pcall(function()
        local path = ConfigFolder .. "/" .. ConfigFile
        if isfile and isfile(path) then
            local data = HttpService:JSONDecode(readfile(path))
            Configs = data.Configs or {}
            S.CurrentConfig = data.CurrentConfig or "Default"
            if not Configs[S.CurrentConfig] then S.CurrentConfig = "Default" end
        end
    end)
    if not ok then warn("Failed to load configs: " .. tostring(err)) end

    if not Configs["Default"] then
        Configs["Default"] = copyTable(DefaultConfig)
    end
    -- merge saved values over defaults so new keys always exist
    Config = copyTable(DefaultConfig)
    for k, v in pairs(Configs[S.CurrentConfig] or {}) do
        if DefaultConfig[k] ~= nil then Config[k] = v end
    end
end

LoadConfigs()

-- ==================== WALKSPEED ====================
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

-- ==================== HTTP HELPER ====================
local function httpGet(url)
    local req = (syn and syn.request) or http_request or request
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET" })
        if ok and res and res.Body and (res.StatusCode == nil or res.StatusCode == 200) then
            return res.Body
        end
    end
    local ok, body = pcall(game.HttpGet, game, url)
    if ok then return body end
    return nil
end

local function fetchServers(placeId)
    local body = httpGet(string.format(
        "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", placeId
    ))
    if not body then return {} end
    local ok, decoded = pcall(HttpService.JSONDecode, HttpService, body)
    if ok and decoded and decoded.data then return decoded.data end
    return {}
end

-- ==================== WINDOW / TABS ====================
local Window = Library:CreateWindow({
    Title = "Jitler Hub ESP",
    Center = true,
    AutoShow = false,
    TabPadding = 8,
    MenuFadeTime = 0.2,
})

local Tabs = {
    Main = Window:AddTab("Main"),
    Parry = Window:AddTab("Auto Parry"),
    ParryList = Window:AddTab("Parry Table"),
    Join = Window:AddTab("Advanced Join"),
    Autofarm = Window:AddTab("Autofarm"),
    Config = Window:AddTab("Config"),
    Theme = Window:AddTab("Theme"),
}

-- ==================== MAIN TAB ====================
local MainGroup = Tabs.Main:AddLeftGroupbox("Settings")

MainGroup:AddToggle("Enabled", {
    Text = "Master Enabled",
    Default = Config.Enabled,
    Tooltip = "Enable/disable all features",
    Callback = function(v)
        Config.Enabled = v
        QueueSave()
    end,
})

MainGroup:AddDivider()

MainGroup:AddToggle("ShowNames", {
    Text = "Show Player Names",
    Default = Config.ShowNames,
    Callback = function(v) Config.ShowNames = v QueueSave() end,
})

MainGroup:AddToggle("ShowNPCs", {
    Text = "Show NPCs (No Names)",
    Default = Config.ShowNPCs,
    Callback = function(v) Config.ShowNPCs = v QueueSave() end,
})

MainGroup:AddToggle("ShowBars", {
    Text = "Show Health Bars",
    Default = Config.ShowBars,
    Callback = function(v) Config.ShowBars = v QueueSave() end,
})

MainGroup:AddToggle("ShowValues", {
    Text = "Show Bar Values",
    Default = Config.ShowValues,
    Callback = function(v) Config.ShowValues = v QueueSave() end,
})

MainGroup:AddToggle("ESPThroughWalls", {
    Text = "ESP Through Walls",
    Default = Config.ESPThroughWalls,
    Tooltip = "Keep ESP visible through walls",
    Callback = function(v) Config.ESPThroughWalls = v QueueSave() end,
})

MainGroup:AddToggle("OverlayESP", {
    Text = "Overlay ESP",
    Default = Config.OverlayESP,
    Tooltip = "On: external desktop overlay (start external_esp.py). Off: built-in BillboardGui ESP.",
    Callback = function(v)
        Config.OverlayESP = v
        if S.SetOverlayESP then S.SetOverlayESP(v) end
        QueueSave()
    end,
})

MainGroup:AddToggle("Fullbright", {
    Text = "Fullbright / Night Vision",
    Default = Config.Fullbright,
    Tooltip = "Brighten the game and remove darkness and fog",
    Callback = function(v)
        Config.Fullbright = v
        SetFullbright(v)
        QueueSave()
    end,
})

MainGroup:AddSlider("FullbrightIntensity", {
    Text = "Fullbright Intensity",
    Default = Config.FullbrightIntensity,
    Min = 0, Max = 100, Rounding = 0, Suffix = "%",
    Callback = function(v)
        Config.FullbrightIntensity = v
        if Config.Fullbright then SetFullbright(true) end
        QueueSave()
    end,
})

MainGroup:AddToggle("ShowWalkspeed", {
    Text = "Enable Walkspeed Multiplier",
    Default = Config.ShowWalkspeed,
    Tooltip = "Apply multiplier to walkspeed",
    Callback = function(v)
        Config.ShowWalkspeed = v
        if v then
            StartWalkspeed()
        else
            StopWalkspeed(true)
        end
        QueueSave()
    end,
})

MainGroup:AddSlider("WalkspeedMultiplier", {
    Text = "Walkspeed Multiplier",
    Default = Config.WalkspeedMultiplier,
    Min = 0.5, Max = 5, Rounding = 1, Suffix = "x",
    Callback = function(v) Config.WalkspeedMultiplier = v QueueSave() end,
})

MainGroup:AddDropdown("WalkspeedMode", {
    Text = "Speed Mode",
    Values = { "Direct", "Velocity", "Auto" },
    Default = Config.WalkspeedMode,
    Tooltip = "Direct: plain WalkSpeed (can rubber-band above threshold). Velocity: BodyVelocity bypass (keeps WalkSpeed at base, moves via physics force). Auto: Direct below threshold, Velocity above.",
    Callback = function(v) Config.WalkspeedMode = v QueueSave() end,
})

MainGroup:AddSlider("WalkspeedThreshold", {
    Text = "Direct→Velocity Threshold",
    Default = Config.WalkspeedThreshold,
    Min = 1.0, Max = 3.0, Rounding = 1, Suffix = "x",
    Tooltip = "Auto mode switches to Velocity above this multiplier. Set to your rubber-band limit.",
    Callback = function(v) Config.WalkspeedThreshold = v QueueSave() end,
})

MainGroup:AddSlider("MaxDistance", {
    Text = "Max Distance",
    Default = Config.MaxDistance,
    Min = 100, Max = 5000, Rounding = 0, Suffix = " studs",
    Callback = function(v) Config.MaxDistance = v QueueSave() end,
})

MainGroup:AddSlider("TextSize", {
    Text = "Text Size",
    Default = Config.TextSize,
    Min = 8, Max = 24, Rounding = 0, Suffix = "px",
    Callback = function(v) Config.TextSize = v QueueSave() end,
})

local BarGroup = Tabs.Main:AddRightGroupbox("Bar Customization")

BarGroup:AddSlider("BarWidth", {
    Text = "Bar Width",
    Default = Config.BarWidth,
    Min = 50, Max = 300, Rounding = 0, Suffix = "px",
    Callback = function(v) Config.BarWidth = v QueueSave() end,
})

BarGroup:AddSlider("BarHeight", {
    Text = "Bar Height",
    Default = Config.BarHeight,
    Min = 2, Max = 20, Rounding = 0, Suffix = "px",
    Callback = function(v) Config.BarHeight = v QueueSave() end,
})

BarGroup:AddSlider("YOffset", {
    Text = "Vertical Offset",
    Default = Config.YOffset,
    Min = 20, Max = 200, Rounding = 0, Suffix = "px",
    Callback = function(v) Config.YOffset = v QueueSave() end,
})

-- ==================== ESP SYSTEM (BillboardGui) ====================
local Colors = {
    HP = Color3.fromRGB(85, 223, 140),
    LF = Color3.fromRGB(237, 73, 103),
    PT = Color3.fromRGB(255, 218, 96),
    NPC = Color3.fromRGB(85, 223, 140),
    Slayer = Color3.fromRGB(0, 220, 255),
    Demon = Color3.fromRGB(220, 35, 45),
}
local SlayerRanks = {
    Mizunoto = true, Mizunoe = true, Kanoto = true, Kanoe = true,
    Tsuchinoto = true, Tsuchinoe = true, Hinoto = true, Hinoe = true,
    Kinoto = true, Kinoe = true,
}

local function GetPlayerTeamName(player)
    if not player then return "" end
    return SlayerRanks[tostring(player:GetAttribute("RankLadderName") or "")] and "Slayer" or "Demon"
end
local AnimationSpeed = 0.15
local GuiParent = (gethui and gethui()) or game:GetService("CoreGui")

local function RemoveESP(model)
    local entry = ESP_Cache[model]
    if entry then
        if entry.Gui then entry.Gui:Destroy() end
        ESP_Cache[model] = nil
    end
end

local function ClearESP()
    for model in pairs(ESP_Cache) do RemoveESP(model) end
end

local function getBounds(stat)
    local minimum = stat:GetAttribute("MinValue")
    local maximum = stat:GetAttribute("MaxValue")
    if stat:IsA("DoubleConstrainedValue") or stat:IsA("IntConstrainedValue") then
        minimum = minimum or stat.MinValue
        maximum = maximum or stat.MaxValue
    end
    return minimum or 0, maximum or 100
end

local function createText(parent, text, size)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextSize = size
    label.Font = Enum.Font.GothamMedium
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0.6
    label.Parent = parent
    return label
end

local function createRow(container, title, color, order)
    local row = Instance.new("Frame")
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Visible = false
    row.Parent = container

    local label = createText(row, title, 12)
    label.TextColor3 = color
    label.Font = Enum.Font.GothamBold
    label.TextXAlignment = Enum.TextXAlignment.Left

    local track = Instance.new("Frame")
    track.BackgroundTransparency = 1
    track.BorderSizePixel = 0
    track.ClipsDescendants = true
    track.Parent = row

    local fill = Instance.new("Frame")
    fill.BackgroundColor3 = color
    fill.BorderSizePixel = 0
    fill.Size = UDim2.fromScale(0, 1)
    fill.Parent = track

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 2)
    corner.Parent = fill

    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 220, 220)),
    })
    gradient.Parent = fill

    local value = createText(row, "", 12)
    value.TextXAlignment = Enum.TextXAlignment.Right

    local obj = {
        Frame = row, Label = label, Track = track, Fill = fill, Value = value,
        _pct = -1, _text = "", _tween = nil,
    }

    function obj.Set(current, minimum, maximum)
        local range = maximum - minimum
        local pct = range > 0 and math.clamp((current - minimum) / range, 0, 1) or 0

        if pct ~= obj._pct then
            obj._pct = pct
            if obj._tween then obj._tween:Cancel() end
            obj._tween = TweenService:Create(
                fill,
                TweenInfo.new(AnimationSpeed, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                { Size = UDim2.fromScale(pct, 1) }
            )
            obj._tween:Play()
        end

        local text = string.format("%.0f/%.0f", current, maximum)
        if text ~= obj._text then
            obj._text = text
            value.Text = text
        end
    end

    return obj
end

local function BuildESP(model, head, isNPC)
    local gui = Instance.new("BillboardGui")
    gui.Name = "CombatDisplay"
    gui.Adornee = head
    gui.AlwaysOnTop = false
    gui.LightInfluence = 0
    gui.ResetOnSpawn = false
    gui.Parent = GuiParent

    local container = Instance.new("Frame")
    container.Size = UDim2.fromScale(1, 1)
    container.BackgroundTransparency = 1
    container.Parent = gui

    local layout = Instance.new("UIListLayout")
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout.Parent = container

    local nameLabel
    if not isNPC then
        nameLabel = createText(container, "", Config.TextSize)
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.LayoutOrder = 0
    end

    local rows = { HP = createRow(container, "HP", isNPC and Colors.NPC or Colors.HP, 1) }
    if not isNPC then
        rows.LF = createRow(container, "LF", Colors.LF, 2)
        rows.PT = createRow(container, "PT", Colors.PT, 3)
    end

    return {
        Model = model, Head = head, IsNPC = isNPC,
        Gui = gui, Name = nameLabel, Rows = rows,
        Seen = true, Style = "",
    }
end

local function ApplyStyle(entry)
    local sig = table.concat({
        Config.BarWidth, Config.BarHeight, Config.TextSize, Config.YOffset, Config.MaxDistance,
        tostring(Config.ESPThroughWalls),
    }, "|")
    if entry.Style == sig then return end
    entry.Style = sig

    local barW, barH = Config.BarWidth, Config.BarHeight
    local rowH = math.max(16, barH + 4)
    local totalW = 37 + barW + 5 + 53

    entry.Gui.Size = UDim2.fromOffset(totalW, 120)
    entry.Gui.StudsOffset = Vector3.new(0, Config.YOffset / 17, 0)
    entry.Gui.MaxDistance = Config.MaxDistance
    entry.Gui.AlwaysOnTop = Config.ESPThroughWalls

    if entry.Name then
        entry.Name.Size = UDim2.fromOffset(totalW, 22)
        entry.Name.TextSize = Config.TextSize + 1
    end

    for _, r in pairs(entry.Rows) do
        r.Frame.Size = UDim2.fromOffset(totalW, rowH)
        r.Label.Position = UDim2.fromOffset(5, 0)
        r.Label.Size = UDim2.fromOffset(25, rowH)
        r.Label.TextSize = Config.TextSize - 2
        r.Track.Position = UDim2.fromOffset(37, math.floor((rowH - barH) / 2))
        r.Track.Size = UDim2.fromOffset(barW, barH)
        r.Value.Position = UDim2.fromOffset(37 + barW + 5, 0)
        r.Value.Size = UDim2.fromOffset(53, rowH)
        r.Value.TextSize = Config.TextSize - 2
    end
end

local EspConn = RunService.RenderStepped:Connect(function()
    SetFullbright(Config.Fullbright)
    if Config.OverlayESP or not Config.Enabled then
        ClearESP()
        return
    end

    if not LiveFolder then
        LiveFolder = Workspace:FindFirstChild("Live")
        return
    end

    local myChar = LocalPlayer.Character
    if not myChar or not myChar:FindFirstChild("HumanoidRootPart") then
        ClearESP()
        return
    end

    local camera = Workspace.CurrentCamera
    if not camera then return end

    for _, entry in pairs(ESP_Cache) do entry.Seen = false end

    for _, folder in ipairs(LiveFolder:GetChildren()) do
        local model = folder:IsA("Model") and folder or folder:FindFirstChildWhichIsA("Model")

        if model and model ~= myChar then
            local head = model:FindFirstChild("Head")
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local player = Players:GetPlayerFromCharacter(model)
            local isNPC = not player

            if isNPC and not Config.ShowNPCs then
                RemoveESP(model)
                continue
            end

            if head and humanoid then
                local entry = ESP_Cache[model]
                if entry and (entry.Head ~= head or not entry.Gui.Parent) then
                    RemoveESP(model)
                    entry = nil
                end
                if not entry then
                    entry = BuildESP(model, head, isNPC)
                    ESP_Cache[model] = entry
                end
                entry.Seen = true
                ApplyStyle(entry)

                local distance = (camera.CFrame.Position - head.Position).Magnitude
                local inRange = distance <= Config.MaxDistance
                entry.Gui.Enabled = inRange

                if inRange then
                    if entry.Name then
                        entry.Name.Visible = Config.ShowNames
                        if Config.ShowNames then
                            local dn = player.DisplayName
                            local displayName = (dn and dn ~= "" and dn) or player.Name
                            local teamName = GetPlayerTeamName(player)
                            entry.Name.Text = displayName .. " | " .. teamName
                            entry.Name.TextColor3 = teamName == "Slayer" and Colors.Slayer or Colors.Demon
                        end
                    end

                    local hp = entry.Rows.HP
                    hp.Frame.Visible = Config.ShowBars
                    hp.Value.Visible = Config.ShowValues
                    hp.Set(humanoid.Health, 0, humanoid.MaxHealth)

                    if not isNPC then
                        for statName, key in pairs({ Lifeforce = "LF", Posture = "PT" }) do
                            local row = entry.Rows[key]
                            local stat = folder:FindFirstChild(statName) or model:FindFirstChild(statName)
                            local valid = stat and (
                                stat:IsA("NumberValue") or stat:IsA("IntValue")
                                or stat:IsA("DoubleConstrainedValue") or stat:IsA("IntConstrainedValue")
                            )
                            if valid and Config.ShowBars then
                                local mn, mx = getBounds(stat)
                                row.Frame.Visible = true
                                row.Value.Visible = Config.ShowValues
                                row.Set(stat.Value, mn, mx)
                            else
                                row.Frame.Visible = false
                            end
                        end
                    end
                end
            end
        end
    end

    for model, entry in pairs(ESP_Cache) do
        if not entry.Seen or not model or not model.Parent then
            RemoveESP(model)
        end
    end
end)
table.insert(Connections, EspConn)
table.insert(Connections, {
    Disconnect = function()
        S.OverlayUnloaded = true
        if getgenv().__DHExternalESPStop then getgenv().__DHExternalESPStop() end
    end,
})


S.Config=Config; S.DefaultConfig=DefaultConfig; S.copyTable=copyTable
S.Configs=Configs; S.ConfigFolder=ConfigFolder; S.QueueSave=QueueSave; S.SaveConfigs=SaveConfigs
S.Library=Library; S.ThemeManager=ThemeManager; S.SaveManager=SaveManager
S.Options=Options; S.Toggles=Toggles; S.Connections=Connections
S.Tabs=Tabs; S.GuiParent=GuiParent
S.Players=Players; S.RunService=RunService; S.Workspace=Workspace
S.TweenService=TweenService; S.UserInputService=UserInputService
S.ReplicatedStorage=ReplicatedStorage; S.TeleportService=TeleportService
S.HttpService=HttpService; S.VirtualInputManager=VirtualInputManager; S.LocalPlayer=LocalPlayer
S.GetHumanoid=GetHumanoid; S.StartWalkspeed=StartWalkspeed; S.StopWalkspeed=StopWalkspeed
S.ClearESP=ClearESP; S.RemoveESP=RemoveESP
S.SetFullbright=SetFullbright
S.fetchServers=fetchServers
print('[DH] Core loaded')
