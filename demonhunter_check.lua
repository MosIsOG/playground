-- Jitler Hub ESP (merged + fixed, v4)
-- Players = HP / LF / PT bars (BillboardGui style) + Walkspeed Multiplier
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
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-- ==================== CONFIG ====================
local DefaultConfig = {
    Enabled = true,
    ShowNames = true,
    ShowBars = true,
    ShowNPCs = true,
    ShowValues = true,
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
    FeintRadius = 15,
    FacingCheck = true,
    ParryPlayersOnly = true,
    ParryMethod = "Key",     -- "Key" or "Remote"
    ParryKey = "F",
    ParryHold = 0.08,
    ParryDebug = false,
    DodgeDirection = "Right",
    DodgeTime = 0.35,

    EffectParry = true,
    EffectRange = 35,  -- max studs from player for an effect to be considered targeting us

    WalkspeedMode = "Direct",   -- "Direct" (plain WalkSpeed) or "Velocity" (BodyVelocity bypass)
    WalkspeedThreshold = 1.5,   -- Direct→Velocity crossover in Auto; also the safe Direct cap
}

local function copyTable(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

local Config = copyTable(DefaultConfig)
local Configs = {}
local CurrentConfig = "Default"

local ConfigFolder = "MissionHunterESP"
local ConfigFile = "configs.json"

-- ==================== STATE ====================
local ESP_Cache = {}
local LiveFolder = Workspace:FindFirstChild("Live")
local Connections = {}

-- ==================== CONFIG SAVE / LOAD ====================
local function SaveConfigs()
    local ok, err = pcall(function()
        if makefolder and isfolder and not isfolder(ConfigFolder) then
            makefolder(ConfigFolder)
        end
        Configs[CurrentConfig] = copyTable(Config)
        writefile(
            ConfigFolder .. "/" .. ConfigFile,
            HttpService:JSONEncode({ CurrentConfig = CurrentConfig, Configs = Configs })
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
            CurrentConfig = data.CurrentConfig or "Default"
            if not Configs[CurrentConfig] then CurrentConfig = "Default" end
        end
    end)
    if not ok then warn("Failed to load configs: " .. tostring(err)) end

    if not Configs["Default"] then
        Configs["Default"] = copyTable(DefaultConfig)
    end
    -- merge saved values over defaults so new keys always exist
    Config = copyTable(DefaultConfig)
    for k, v in pairs(Configs[CurrentConfig] or {}) do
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
    AutoShow = true,
    TabPadding = 8,
    MenuFadeTime = 0.2,
})

local Tabs = {
    Main = Window:AddTab("Main"),
    Parry = Window:AddTab("Auto Parry"),
    ParryList = Window:AddTab("Parry Table"),
    Join = Window:AddTab("Advanced Join"),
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
}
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
    }, "|")
    if entry.Style == sig then return end
    entry.Style = sig

    local barW, barH = Config.BarWidth, Config.BarHeight
    local rowH = math.max(16, barH + 4)
    local totalW = 37 + barW + 5 + 53

    entry.Gui.Size = UDim2.fromOffset(totalW, 120)
    entry.Gui.StudsOffset = Vector3.new(0, Config.YOffset / 17, 0)
    entry.Gui.MaxDistance = Config.MaxDistance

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
    if not Config.Enabled then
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
                            entry.Name.Text = (dn and dn ~= "" and dn) or player.Name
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

-- ==================== AUTO PARRY ====================

-- Style = { delay = default seconds, anims = { ["Name"] = animId } }
-- A single animation can override: ["Swing 1"] = { id = 123, delay = 0.25 }
--   dist   = 5        -> parry when attacker gets within 5 studs (ignores delay)
--   action = "dodge"  -> fires the dash remote instead of blocking
-- These are the DEFAULTS. Edits made in the Parry Table are saved separately
-- (MissionHunterESP/parry_overrides.json) and applied on top of these.
local ParryStyles = {
    ["Zohakuten"] = { delay = 0.3, anims = {
        ["Swing 1"] = 94743470142079, ["Swing 2"] = 116348744452098, ["Swing 3"] = 103483862078181 } },
    ["HairoForm"] = { delay = 0.3, anims = {
        ["Swing 1"] = 134929736595308, ["Swing 2"] = 81779390960559, ["Swing 3"] = 134854562885949 } },
    ["Obi"] = { delay = 0.3, anims = {
        ["Swing 1"] = 103392604743092, ["Swing 2"] = 132226941300083, ["Swing 3"] = 101906411866165 } },
    ["Hantengu"] = { delay = 0.3, anims = {
        ["Swing 1"] = 129491950553351, ["Swing 2"] = 104266093870045, ["Swing 3"] = 73932785329033 } },
    ["Akaza"] = { delay = 0.3, anims = {
        ["Swing 1"] = 114963944500430, ["Swing 2"] = 140516316607535, ["Swing 3"] = 110422029540939 } },
    ["WindFan"] = { delay = 0.3, anims = {
        ["Swing 1"] = 110942134194602, ["Swing 2"] = 131714791842980, ["Swing 3"] = 73069323228951 } },
    ["BloodScythe"] = { delay = 0.3, anims = {
        ["Swing 1"] = 136002081462705, ["Swing 2"] = 118748761326059, ["Swing 3"] = 82751510798029 } },
    ["Staff"] = { delay = 0.3, anims = {
        ["Swing 1"] = 101090686670599, ["Swing 2"] = 80457823911514,
        ["Swing 3"] = 95017028127543, ["Swing 4"] = 85095741237424 } },
    ["Enmu"] = { delay = 0.3, anims = {
        ["TentacleSwing 1"] = 87278558209945, ["TentacleSwing 2"] = 114747878732868,
        ["TentacleSwing 3"] = 117323285054877, ["Swing 1"] = 104501855908218,
        ["Swing 2"] = 108085668986090, ["Swing 3"] = 109389209093322 } },
    ["String"] = { delay = 0.3, anims = {
        ["Swing 1"] = 138743272746288, ["Swing 2"] = 96544456803887, ["Swing 3"] = 108722662056522 } },
    ["Lightning"] = { delay = 0.3, anims = {
        ["Swing 1"] = 130144241017237, ["Swing 2"] = 133137627707113, ["Swing 3"] = 78327356937686 } },
    ["Sonic"] = { delay = 0.3, anims = {
        ["Swing 1"] = 136415704944403, ["Swing 2"] = 114120072757764, ["Swing 3"] = 96987598064367 } },
    ["Douma"] = { delay = 0.3, anims = {
        ["Swing 1"] = 131018898540176, ["Swing 2"] = 87050600796543, ["Swing 3"] = 133467971807935 } },
    ["Spike"] = { delay = 0.3, anims = {
        ["Swing 1"] = 138456227461905, ["Swing 2"] = 107784518416060, ["Swing 3"] = 133158254031903 } },
    ["Biwa"] = { delay = 0.3, anims = {
        ["Swing 1"] = 90794013898855, ["Swing 2"] = 94955230561615, ["Swing 3"] = 78970968124809 } },
    ["RockSpike"] = { delay = 0.3, anims = {
        ["Swing 1"] = 90341621448829, ["Swing 2"] = 99724603421632, ["Swing 3"] = 98383348511613 } },
    ["Fist"] = { delay = 0.3, anims = {
        ["Swing 1"] = 136896697359366, ["Swing 2"] = 85951209744804, ["Swing 3"] = 71699905210172 } },
    ["MuzanFF"] = { delay = 0.3, anims = {
        ["Swing 1"] = 94965198201580, ["Swing 2"] = 116085977835739, ["Swing 3"] = 125459345265734 } },
    ["Hiasobi Temari"] = { delay = 0.3, anims = {
        ["Swing 1"] = 115303424547856, ["Swing 2"] = 125418011270929, ["Swing 3"] = 120259486116215,
        ["Swing 4"] = 94317075057628, ["Swing 5"] = 130259369625634 } },
    ["Speed Augmentation"] = { delay = 0.3, anims = {
        ["Swing 1"] = 114088259546637, ["Swing 2"] = 106533517596001,
        ["Swing 3"] = 128265585313187, ["Swing 4"] = 129454469366608 } },
    ["Arrow"] = { delay = 0.3, anims = {
        ["Swing 1"] = 117495825093770, ["Swing 2"] = 84167779514722,
        ["Swing 3"] = 116193058630291, ["Swing 4"] = 105005281614769 } },
    ["Demon Flames"] = { delay = 0.3, anims = {
        ["Swing 1"] = 122957609064426, ["Swing 2"] = 70730933037601,
        ["Swing 3"] = 129977521732344, ["Swing 4"] = 93509317884368 } },
    ["Spider"] = { delay = 0.3, anims = {
        ["Swing 1"] = 97906627974769, ["Swing 2"] = 123630253663381, ["Swing 3"] = 97338764506248 } },
    ["Gyokko"] = { delay = 0.3, anims = {
        ["Swing 1"] = 72073358962771, ["Swing 2"] = 81015250378796, ["Swing 3"] = 96218306799741 } },
    ["Naginata"] = { delay = 0.3, anims = {
        ["Swing 1"] = 83483440924341, ["Swing 2"] = 87449532757549, ["Swing 3"] = 72560267200339 } },
    ["Katana"] = { delay = 0.3, anims = {
        ["Swing 1"] = 96747725033769, ["Swing 2"] = 126497145789890, ["Swing 3"] = 82783009023595 } },
    ["Stinger Katana"] = { delay = 0.3, anims = {
        ["Swing 1"] = 122249028818150, ["Swing 2"] = 82107891348605 } },
    ["Dual Katanas"] = { delay = 0.3, anims = {
        ["Swing 1"] = 128960804765215, ["Swing 2"] = 79852390175718, ["Swing 3"] = 139523947244480 } },
    ["Skills"] = { delay = 0.3, anims = {
        ["Gyokko Leap of Faith"]     = { id = 129848424776188, delay = 0.4 },
        ["LungStrike"]               = { id = 94328035844734,  delay = 0.25 },
        ["IceSpikeSlam"]             = { id = 86095885131773,  delay = 0.3 },
        ["8LayeredObi"]              = { id = 72563736191373,  delay = 0.4 },
        ["Kick"]                     = { id = 121116125803094, delay = 0.2 },
        ["AkazaRun"]                 = { id = 123311655775258, dist = 5 },
        ["Smash"]                    = { id = 83663416771947,  delay = 0.2, action = "dodge" },
        ["Throat Slice User"]        = { id = 80539941713416,  delay = 1.1 },
        ["Scratch1"]                 = { id = 109276407900412, delay = 0.1 },
        ["Scratch2"]                 = { id = 116296922464690, delay = 0.2 },
        ["360° Slash"]               = { id = 96957897890995,  delay = 0.25 },
        ["Right Ascending Slash"]    = { id = 122967157784719, delay = 0.2 },
        ["Vertical Slash"]           = { id = 92450137405039,  delay = 0.2 },
        ["Rising Vertical Slash"]    = { id = 100436114818064, delay = 0.2 },
        ["Low Sweep"]                = { id = 73300071471229,  delay = 0.2 },
        ["Blade Screen"]             = { id = 120798496842118, delay = 0.2 },
        ["Charged Strike"]           = { id = 110463530377535, delay = 0.7 },
        ["Razor Slash"]              = { id = 109862351425934, delay = 0.2 },
        ["Surface Slash"]            = { id = 110459686571998, delay = 0.2 },
        ["Thrust"]                   = { id = 110295561450800, delay = 0.4 },
        ["Right Blade Sweep"]        = { id = 72522149225706,  delay = 0.1 },
        ["Dashing Strike"]           = { id = 86538140927802,  delay = 0.4 },
        ["Reverse Deflecting Slash"] = { id = 77377502968818,  delay = 0.1 },
        ["Deflecting Slash"]         = { id = 118385876741193, delay = 0.1 },
        ["Shifting Thrust"]          = { id = 72320572966654,  delay = 0.1 },
        ["Left Ascending Slash"]     = { id = 83954113772334,  delay = 0.1 },
        ["Horizontal Cut"]           = { id = 70850582197552,  delay = 0.1 },
        ["Leap Cut"]                 = { id = 94974349145857,  delay = 0.25 },
        ["Dashing Vertical Strike"]  = { id = 93668794419491,  delay = 0.1 },
        ["Bisection"]                = { id = 81141273169812,  delay = 0.25 },
        ["Left Blade Sweep"]         = { id = 92483985212649,  delay = 0.1 },
        ["Dashing Draw"]             = { id = 137849748189124, delay = 0.1 },
        ["Fancy Draw"]               = { id = 135126991448456, delay = 0.3 },
        ["Wheelcut"]                 = { id = 96650971986904,  delay = 0.1 },
        ["Skyscraper"]               = { id = 116634767170748, delay = 0.1 },
        ["Whirling Rising Slash"]    = { id = 134511187868427, delay = 0.23 },
        ["Cleave"]                   = { id = 89817371365365,  delay = 0.25 },
    } },
}

-- flat lookup by animation id (each entry is editable at runtime)
--   enabled  : respond to this animation at all
--   action   : "parry" | "dodge"
--   trigger  : "delay" (wait `delay` seconds) | "distance" (respond at `distance` studs)
--   dist     : derived from trigger/distance (nil when trigger == "delay")
--   def      : the defaults from ParryStyles, used by Reset
local ParryData = {}

local function SyncEntry(d)
    d.dist = (d.trigger == "distance") and d.distance or nil
end

local function RegisterAnim(style, name, id, delay, dist, action)
    id = tostring(id)
    local d = {
        id = id,
        style = style,
        name = name,
        enabled = true,
        action = (action == "dodge") and "dodge" or "parry",
        delay = tonumber(delay) or 0.3,
        trigger = dist and "distance" or "delay",
        distance = tonumber(dist) or 5,
    }
    d.def = {
        enabled = true, action = d.action, delay = d.delay,
        trigger = d.trigger, distance = d.distance,
    }
    SyncEntry(d)
    ParryData[id] = d
    return d
end

for style, data in pairs(ParryStyles) do
    for name, entry in pairs(data.anims) do
        if type(entry) == "table" then
            RegisterAnim(style, name, entry.id, entry.delay or data.delay, entry.dist, entry.action)
        else
            RegisterAnim(style, name, entry, data.delay)
        end
    end
end

-- ---------- saved edits (overrides + custom animations) ----------
local OverrideFile = ConfigFolder .. "/parry_overrides.json"
local Overrides = {}       -- [id] = { enabled, action, delay, trigger, distance }
local CustomEntries = {}   -- [id] = { name, delay, action, dist }

local function IsModified(d)
    local f = d.def
    return d.enabled ~= f.enabled
        or d.action ~= f.action
        or d.trigger ~= f.trigger
        or math.abs(d.delay - f.delay) > 1e-4
        or math.abs(d.distance - f.distance) > 1e-4
end

local function Snapshot(d)
    return {
        enabled = d.enabled, action = d.action, delay = d.delay,
        trigger = d.trigger, distance = d.distance,
    }
end

local function ApplyOverride(d, ov)
    if type(ov.enabled) == "boolean" then d.enabled = ov.enabled end
    if ov.action == "parry" or ov.action == "dodge" then d.action = ov.action end
    if tonumber(ov.delay) then d.delay = tonumber(ov.delay) end
    if ov.trigger == "delay" or ov.trigger == "distance" then d.trigger = ov.trigger end
    if tonumber(ov.distance) then d.distance = tonumber(ov.distance) end
    SyncEntry(d)
end

local function SaveOverrides()
    pcall(function()
        if makefolder and isfolder and not isfolder(ConfigFolder) then
            makefolder(ConfigFolder)
        end
        writefile(OverrideFile, HttpService:JSONEncode({
            overrides = Overrides,
            custom = CustomEntries,
        }))
    end)
end

local ovQueued = false
local function QueueOverrideSave()
    if ovQueued then return end
    ovQueued = true
    task.delay(0.5, function()
        ovQueued = false
        SaveOverrides()
    end)
end

-- call after changing an entry
local function Touch(d)
    SyncEntry(d)
    Overrides[d.id] = IsModified(d) and Snapshot(d) or nil
    QueueOverrideSave()
end

local function ResetEntry(d)
    local f = d.def
    d.enabled, d.action, d.delay = f.enabled, f.action, f.delay
    d.trigger, d.distance = f.trigger, f.distance
    SyncEntry(d)
    Overrides[d.id] = nil
end

local function LoadOverrides()
    local ok, data = pcall(function()
        if isfile and isfile(OverrideFile) then
            return HttpService:JSONDecode(readfile(OverrideFile))
        end
    end)
    if not ok or type(data) ~= "table" then return end

    for id, c in pairs(data.custom or {}) do
        id = tostring(id)
        if type(c) == "table" and not ParryData[id] then
            local name = tostring(c.name or ("Custom " .. id))
            local delay = tonumber(c.delay) or 0.3
            local dist = tonumber(c.dist)
            local action = (c.action == "dodge") and "dodge" or "parry"
            RegisterAnim("Custom", name, id, delay, dist, action)
            CustomEntries[id] = { name = name, delay = delay, action = action, dist = dist }
        end
    end

    for id, ov in pairs(data.overrides or {}) do
        id = tostring(id)
        local d = ParryData[id]
        if d and type(ov) == "table" then
            ApplyOverride(d, ov)
            if IsModified(d) then Overrides[id] = Snapshot(d) end
        end
    end
end

LoadOverrides()

-- state
local ApConns = {}
local ApAnimators = setmetatable({}, { __mode = "k" }) -- [animator] = model
local ApHooked = setmetatable({}, { __mode = "k" })
local Handled = setmetatable({}, { __mode = "k" })     -- [track] = true
local UnknownSeen, UnknownLog = {}, {}
local LastParry = 0
local LastDodge = 0
local ApAlive = true

-- args for the Block remote (check with the BlockSpy script if parries don't register)
local PressArgs = { true }
local ReleaseArgs = { false }
local BlockRemote

local function dbg(...)
    if Config.ParryDebug then print("[AutoParry]", ...) end
end

-- helpers
local function MyRoot()
    local c = LocalPlayer.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function ModelRoot(model)
    return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
end

local function Distance(model)
    local a, b = MyRoot(), ModelRoot(model)
    if a and b then return (a.Position - b.Position).Magnitude end
end

local function IsAlive(model)
    local h = model:FindFirstChildOfClass("Humanoid")
    return h ~= nil and h.Health > 0
end

local function IsFacingMe(model)
    local a, b = MyRoot(), ModelRoot(model)
    if not (a and b) then return false end
    local toMe = Vector3.new(a.Position.X - b.Position.X, 0, a.Position.Z - b.Position.Z)
    if toMe.Magnitude < 0.5 then return true end
    local look = Vector3.new(b.CFrame.LookVector.X, 0, b.CFrame.LookVector.Z)
    if look.Magnitude < 0.01 then return true end
    return look.Unit:Dot(toMe.Unit) > 0
end

local function GetRemote(name, ...)
    local node = ReplicatedStorage:FindFirstChild("EVENTS")
    if not node then return nil end
    for _, part in ipairs({ ... }) do
        node = node and node:FindFirstChild(part)
    end
    return node and node:FindFirstChild(name)
end

-- EFFECT: block via key press
local function PressKey()
    local name = tostring(Config.ParryKey or "F")
    local ok, key = pcall(function() return Enum.KeyCode[name] end)
    if not ok or not key then
        ok, key = pcall(function() return Enum.KeyCode[name:upper()] end)
    end
    if not ok or not key then
        warn("[AutoParry] Invalid key: " .. name)
        return
    end

    VirtualInputManager:SendKeyEvent(true, key, false, game)
    task.delay(Config.ParryHold, function()
        VirtualInputManager:SendKeyEvent(false, key, false, game)
    end)
end

-- EFFECT: block via remote (falls back to key)
local function DoParry()
    if Config.ParryMethod == "Remote" then
        if not (BlockRemote and BlockRemote.Parent) then
            BlockRemote = GetRemote("Block")
        end
        if BlockRemote then
            BlockRemote:FireServer(unpack(PressArgs))
            task.delay(Config.ParryHold, function()
                BlockRemote:FireServer(unpack(ReleaseArgs))
            end)
            return
        end
        warn("[AutoParry] Block remote not found, using key press")
    end
    PressKey()
end

-- EFFECT: dash/dodge remote
local function DoDodge()
    -- Press D (hold)
    VirtualInputManager:SendKeyEvent(true, "D", false, game)

    -- Press Q while D is held
    VirtualInputManager:SendKeyEvent(true, "Q", false, game)
    task.wait(0.05) -- brief hold so the game registers the combo
    VirtualInputManager:SendKeyEvent(false, "Q", false, game)

    -- Release D
    VirtualInputManager:SendKeyEvent(false, "D", false, game)
end

-- picks parry or dodge and applies the cooldown
local function Respond(data)
    local now = os.clock()
    if data.action == "dodge" then
        if now - LastDodge < Config.ParryCooldown then return end
        LastDodge = now
        DoDodge()
    else
        if now - LastParry < Config.ParryCooldown then return end
        LastParry = now
        DoParry()
    end
end

-- TRIGGER: wait for the delay, watch every frame for a feint
local function HandleSwing(track, model, data)
    if not track.IsPlaying then return end

    local dist = Distance(model)
    if not dist or dist > Config.ParryRange then return end
    if Config.FacingCheck and not IsFacingMe(model) then return end

    local speed = math.max(track.Speed, 0.05)
    local untilParry = (data.delay - track.TimePosition) / speed
    if untilParry < -0.15 then return end -- already past the window
    untilParry = math.max(untilParry - Config.PingComp / 1000, 0)

    local fireAt = os.clock() + untilParry
    local feinted = false

    -- check every frame so a feint is caught the moment it starts
    while os.clock() < fireAt do
        if not ApAlive or not Config.AutoParry or not Config.Enabled then return end
        if not track.IsPlaying or track.WeightTarget <= 0 then
            feinted = true
            break
        end
        RunService.Heartbeat:Wait()
    end

    if feinted then
        local d0 = Distance(model)
        -- feint inside the radius -> cancel
        if Config.FeintCancel and d0 and d0 <= Config.FeintRadius then
            dbg("feint cancelled:", data.style, data.name, string.format("%.1f studs", d0))
            return
        end
        -- feint from farther away -> still respond at the original time
        local remaining = fireAt - os.clock()
        if remaining > 0 then task.wait(remaining) end
    end

    if not ApAlive or not Config.AutoParry or not Config.Enabled then return end
    if not model.Parent or not IsAlive(model) then return end

    local d = Distance(model)
    if not d or d > Config.ParryRange then return end

    dbg("respond:", data.style, data.name, data.action, string.format("%.1f studs", d))
    Respond(data)
end

-- distance trigger: respond the moment the attacker closes to data.dist studs
local function HandleProximity(track, model, data)
    while track.IsPlaying and ApAlive do
        if not Config.AutoParry or not Config.Enabled then return end
        if not model.Parent or not IsAlive(model) then return end

        local d = Distance(model)
        if d and d <= (data.dist or data.distance) and (not Config.FacingCheck or IsFacingMe(model)) then
            dbg("proximity respond:", data.style, data.name, string.format("%.1f studs", d))
            Respond(data)
            return
        end

        RunService.Heartbeat:Wait()
    end
end

-- DETECTION: look at a track and decide if it's one we care about
local function consider(track, model)
    if Handled[track] then return end
    local anim = track.Animation
    if not anim then return end
    Handled[track] = true

    if model == LocalPlayer.Character then return end
    if Config.ParryPlayersOnly and not Players:GetPlayerFromCharacter(model) then return end

    local id = tostring(anim.AnimationId):match("%d+$")
    if not id then return end

    local data = ParryData[id]
    if data then
        if data.enabled and Config.AutoParry and Config.Enabled then
            -- read trigger at the moment the animation starts so edits apply live
            task.spawn(data.trigger == "distance" and HandleProximity or HandleSwing, track, model, data)
        end
    elseif Config.ParryDebug and not UnknownSeen[id] then
        local d = Distance(model)
        if d and d <= Config.ParryRange + 10 and track.Length < 2.5 then
            UnknownSeen[id] = true
            local line = string.format("rbxassetid://%s | %s | %s | len=%.2f", id, track.Name, model.Name, track.Length)
            table.insert(UnknownLog, line)
            print("[AutoParry] unknown anim: " .. line)
        end
    end
end

local function hookAnimator(animator, model)
    if ApHooked[animator] then return end
    ApHooked[animator] = true
    ApAnimators[animator] = model
    table.insert(ApConns, animator.AnimationPlayed:Connect(function(track)
        consider(track, model)
    end))
end

local function hookModel(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("Animator") then hookAnimator(d, model) end
    end
    table.insert(ApConns, model.DescendantAdded:Connect(function(d)
        if d:IsA("Animator") then hookAnimator(d, model) end
    end))
end

local function hookChild(child)
    if child:IsA("Model") then
        hookModel(child)
    else
        local m = child:FindFirstChildWhichIsA("Model")
        if m then hookModel(m) end
    end
end

task.spawn(function()
    local live = Workspace:WaitForChild("Live", 30)
    if not live then return end
    for _, c in ipairs(live:GetChildren()) do hookChild(c) end
    table.insert(ApConns, live.ChildAdded:Connect(function(c)
        task.wait(0.2)
        hookChild(c)
    end))
end)

-- polling fallback (catches tracks the event misses)
table.insert(ApConns, RunService.Heartbeat:Connect(function()
    if not Config.Enabled or not Config.AutoParry then return end
    for animator, model in pairs(ApAnimators) do
        if not animator.Parent or not model.Parent then
            ApAnimators[animator] = nil
        else
            local d = Distance(model)
            if d and d <= Config.ParryRange + 10 then
                for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                    consider(track, model)
                end
            end
        end
    end
end))

table.insert(Connections, {
    Disconnect = function()
        ApAlive = false
        for _, c in ipairs(ApConns) do pcall(function() c:Disconnect() end) end
    end,
})

-- ==================== EFFECT-BASED DETECTION (Puppet / Birdcage) ====================
-- These moves have no detectable cast animation, so we watch workspace.Thrown instead.
-- Each entry defines how to identify the effect part when it appears and what to do.
--
-- Birdcage: fires EARLY — the initial ring of 30+ bird-parts spawns ~0.5–1 s before
--           the cage converges on the player, giving time to dodge.
-- Puppet:   fires AT IMPACT — the spinning Start disc (MeshId 16745512890) only appears
--           in workspace.Thrown when the hit lands, so the response is reactive.
--
-- detect(child) is called after one task.defer so descendants have time to populate.
-- It must return true quickly; throw any error and it is silently skipped.

local EffectTriggers = {
    {
        label  = "Birdcage",
        action = "dodge",
        delay  = 0,
        -- The birdCage module clones a Part into workspace.Thrown, then immediately
        -- fills it with 35 bird-Parts (CreateCircle call runs synchronously).
        -- After one defer those children exist → count them.
        detect = function(child)
            return child:IsA("BasePart") and #child:GetChildren() >= 30
        end,
    },
    {
        label  = "Puppet",
        action = "dodge",
        delay  = 0,
        -- The Puppet module's "Start" Part carries a SpecialMesh with this ID.
        -- It spawns positioned at the target's HumanoidRootPart; we confirm
        -- proximity in the watcher before trusting this match.
        detect = function(child)
            if not child:IsA("BasePart") then return false end
            for _, d in ipairs(child:GetDescendants()) do
                if (d:IsA("SpecialMesh") or d:IsA("FileMesh"))
                    and tostring(d.MeshId):find("16745512890", 1, true) then
                    return true
                end
            end
            return false
        end,
    },
}

task.spawn(function()
    local Thrown = Workspace:WaitForChild("Thrown", 30)
    if not Thrown then
        warn("[EffectParry] workspace.Thrown not found — Birdcage/Puppet detection disabled")
        return
    end

    table.insert(ApConns, Thrown.ChildAdded:Connect(function(child)
        if not Config.Enabled or not Config.EffectParry then return end

        -- defer one frame so synchronous child-population (Birdcage's 35 parts) finishes
        task.defer(function()
            if not child.Parent or not ApAlive then return end

            -- proximity gate: effect must be near our character
            local root = MyRoot()
            if not root then return end

            local effectPos
            if child:IsA("BasePart") then
                effectPos = child.Position
            else
                local bp = child:FindFirstChildOfClass("BasePart")
                effectPos = bp and bp.Position
            end
            if effectPos and (root.Position - effectPos).Magnitude > Config.EffectRange then
                return
            end

            for _, et in ipairs(EffectTriggers) do
                local ok, matched = pcall(et.detect, child)
                if ok and matched then
                    dbg("effect detected:", et.label, "→", et.action)
                    if et.delay > 0 then task.wait(et.delay) end
                    if Config.Enabled and Config.EffectParry and ApAlive then
                        Respond({ action = et.action })
                    end
                    break
                end
            end
        end)
    end))
end)

-- ==================== AUTO PARRY TAB (UI) ====================
local ParryGroup = Tabs.Parry:AddLeftGroupbox("Auto Parry")
local ParryTune = Tabs.Parry:AddRightGroupbox("Tuning")

ParryGroup:AddToggle("AutoParry", {
    Text = "Auto Parry",
    Default = Config.AutoParry,
    Callback = function(v) Config.AutoParry = v QueueSave() end,
})

ParryGroup:AddToggle("ParryPlayersOnly", {
    Text = "Players Only",
    Default = Config.ParryPlayersOnly,
    Callback = function(v) Config.ParryPlayersOnly = v QueueSave() end,
})

ParryGroup:AddToggle("FacingCheck", {
    Text = "Attacker Must Face Me",
    Default = Config.FacingCheck,
    Callback = function(v) Config.FacingCheck = v QueueSave() end,
})

ParryGroup:AddToggle("FeintCancel", {
    Text = "Cancel On Feint",
    Default = Config.FeintCancel,
    Tooltip = "If the attack animation stops inside the delay window, don't parry",
    Callback = function(v) Config.FeintCancel = v QueueSave() end,
})

ParryGroup:AddToggle("ParryDebug", {
    Text = "Debug Prints",
    Default = Config.ParryDebug,
    Tooltip = "Prints parries, cancelled feints and unknown attack animations",
    Callback = function(v) Config.ParryDebug = v QueueSave() end,
})

ParryGroup:AddDropdown("ParryMethod", {
    Text = "Parry Method",
    Values = { "Key", "Remote" },
    Default = Config.ParryMethod,
    Tooltip = "Key simulates the keybind, Remote fires EVENTS.Block",
    Callback = function(v) Config.ParryMethod = v QueueSave() end,
})

ParryGroup:AddInput("ParryKey", {
    Text = "Parry Key",
    Default = Config.ParryKey,
    Placeholder = "F",
    Finished = true,
    Callback = function(v)
        if v and v ~= "" then
            Config.ParryKey = v
            QueueSave()
        end
    end,
})

ParryGroup:AddDropdown("DodgeDirection", {
    Text = "Dodge Direction",
    Values = { "Right", "Left", "Front", "Back" },
    Default = Config.DodgeDirection,
    Callback = function(v) Config.DodgeDirection = v QueueSave() end,
})

ParryGroup:AddToggle("EffectParry", {
    Text = "Effect Detection (Puppet/Birdcage)",
    Default = Config.EffectParry,
    Tooltip = "Detect moves with no cast animation by watching workspace.Thrown for effect parts",
    Callback = function(v) Config.EffectParry = v QueueSave() end,
})

ParryGroup:AddButton({
    Text = "Test Parry",
    Func = DoParry,
})

ParryGroup:AddButton({
    Text = "Test Dodge",
    Func = DoDodge,
})

ParryGroup:AddButton({
    Text = "Feint (fire remote)",
    Func = function()
        local feint = GetRemote("Feint")
        if feint then feint:FireServer() end
    end,
})

ParryTune:AddSlider("ParryRange", {
    Text = "Parry Range",
    Default = Config.ParryRange,
    Min = 5, Max = 60, Rounding = 0, Suffix = " studs",
    Callback = function(v) Config.ParryRange = v QueueSave() end,
})

ParryTune:AddSlider("EffectRange", {
    Text = "Effect Detection Range",
    Default = Config.EffectRange,
    Min = 5, Max = 100, Rounding = 0, Suffix = " studs",
    Tooltip = "Max distance from you for a Birdcage/Puppet effect to count as targeting you",
    Callback = function(v) Config.EffectRange = v QueueSave() end,
})

ParryTune:AddSlider("FeintRadius", {
    Text = "Feint Cancel Radius",
    Default = Config.FeintRadius,
    Min = 5, Max = 60, Rounding = 0, Suffix = " studs",
    Callback = function(v) Config.FeintRadius = v QueueSave() end,
})

ParryTune:AddSlider("ParryCooldown", {
    Text = "Cooldown",
    Default = Config.ParryCooldown,
    Min = 0.1, Max = 2, Rounding = 2, Suffix = "s",
    Callback = function(v) Config.ParryCooldown = v QueueSave() end,
})

ParryTune:AddSlider("PingComp", {
    Text = "Ping Compensation",
    Default = Config.PingComp,
    Min = 0, Max = 300, Rounding = 0, Suffix = "ms",
    Tooltip = "Parry this much earlier to offset latency",
    Callback = function(v) Config.PingComp = v QueueSave() end,
})

ParryTune:AddSlider("ParryHold", {
    Text = "Key Hold Time",
    Default = Config.ParryHold,
    Min = 0.02, Max = 0.3, Rounding = 2, Suffix = "s",
    Callback = function(v) Config.ParryHold = v QueueSave() end,
})

ParryTune:AddSlider("DodgeTime", {
    Text = "Dodge Duration Arg",
    Default = Config.DodgeTime,
    Min = 0.1, Max = 1, Rounding = 2, Suffix = "s",
    Callback = function(v) Config.DodgeTime = v QueueSave() end,
})

ParryTune:AddButton({
    Text = "Copy Unknown Anims",
    Func = function()
        if #UnknownLog == 0 then
            Library:Notify("Nothing logged yet (turn on Debug Prints)", 3)
        elseif setclipboard then
            setclipboard(table.concat(UnknownLog, "\n"))
            Library:Notify(string.format("Copied %d animations", #UnknownLog), 3)
        end
    end,
})

-- ==================== PARRY TABLE (custom spreadsheet-style window) ====================
local DARK = false -- set to true for a dark table

local Pal = DARK and {
    bg = Color3.fromRGB(24, 26, 31),
    panel = Color3.fromRGB(33, 36, 43),
    text = Color3.fromRGB(236, 238, 242),
    sub = Color3.fromRGB(140, 146, 158),
    line = Color3.fromRGB(46, 50, 58),
    input = Color3.fromRGB(36, 39, 46),
    stroke = Color3.fromRGB(64, 69, 80),
    disabled = Color3.fromRGB(30, 32, 38),
    disabledText = Color3.fromRGB(95, 100, 110),
    accent = Color3.fromRGB(76, 139, 255),
    danger = Color3.fromRGB(235, 90, 100),
} or {
    bg = Color3.fromRGB(255, 255, 255),
    panel = Color3.fromRGB(246, 247, 250),
    text = Color3.fromRGB(32, 34, 40),
    sub = Color3.fromRGB(125, 130, 140),
    line = Color3.fromRGB(234, 236, 240),
    input = Color3.fromRGB(255, 255, 255),
    stroke = Color3.fromRGB(208, 212, 220),
    disabled = Color3.fromRGB(244, 245, 247),
    disabledText = Color3.fromRGB(176, 180, 188),
    accent = Color3.fromRGB(60, 120, 245),
    danger = Color3.fromRGB(220, 65, 75),
}

local ACTIONS = { "Parry", "Dodge", "Parry (Dist)", "Dodge (Dist)" }
local SHOW_OPTIONS = { "All", "Parry", "Dodge", "Distance trigger", "Disabled", "Modified" }

-- column layout (x offsets inside a row)
local COL = { on = 16, name = 46, act = 270, delay = 414, dist = 514, reset = 614, del = 682 }

local function fmt(n)
    return tostring(math.floor(n * 1000 + 0.5) / 1000)
end

local function num(text)
    return tonumber((tostring(text or ""):gsub("%s+", "")))
end

local function ActionLabel(d)
    local base = (d.action == "dodge") and "Dodge" or "Parry"
    if d.trigger == "distance" then base = base .. " (Dist)" end
    return base
end

local function SortedEntries()
    local arr = {}
    for _, d in pairs(ParryData) do arr[#arr + 1] = d end
    table.sort(arr, function(a, b)
        if a.style ~= b.style then return a.style < b.style end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return arr
end

local function StyleNames()
    local names, seen = { "All", "Custom" }, { Custom = true }
    local rest = {}
    for style in pairs(ParryStyles) do
        if not seen[style] then
            seen[style] = true
            rest[#rest + 1] = style
        end
    end
    table.sort(rest)
    for _, s in ipairs(rest) do names[#names + 1] = s end
    return names
end

-- tiny GUI helpers
local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end

local function corner(o, r)
    return mk("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o)
end

local function outline(o, color)
    return mk("UIStroke", {
        Color = color or Pal.stroke, Thickness = 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end

local function label(parent, props)
    props.BackgroundTransparency = 1
    props.Font = props.Font or Enum.Font.GothamMedium
    props.TextColor3 = props.TextColor3 or Pal.text
    props.TextSize = props.TextSize or 13
    props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    return mk("TextLabel", props, parent)
end

local function pillButton(parent, text, x, y, w, h, primary)
    local b = mk("TextButton", {
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(w, h),
        BackgroundColor3 = primary and Pal.accent or Pal.input,
        Text = text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextColor3 = primary and Color3.new(1, 1, 1) or Pal.text,
        AutoButtonColor = true,
        BorderSizePixel = 0,
    }, parent)
    corner(b, math.floor(h / 2))
    if not primary then outline(b) end
    return b
end

local function styledBox(parent, x, y, w, h, placeholder)
    local tb = mk("TextBox", {
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(w, h),
        BackgroundColor3 = Pal.input,
        Text = "",
        PlaceholderText = placeholder or "",
        PlaceholderColor3 = Pal.disabledText,
        ClearTextOnFocus = false,
        Font = Enum.Font.Gotham,
        TextSize = 14,
        TextColor3 = Pal.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BorderSizePixel = 0,
    }, parent)
    corner(tb, math.floor(h / 2))
    local st = outline(tb)
    mk("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 10) }, tb)
    return tb, st
end

local function dropdownButton(parent, x, y, w, h)
    local b = mk("TextButton", {
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(w, h),
        BackgroundColor3 = Pal.input,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, parent)
    corner(b, math.floor(h / 2))
    outline(b)
    local t = label(b, {
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -40, 1, 0),
        TextSize = 14,
        Font = Enum.Font.Gotham,
    })
    label(b, {
        Position = UDim2.new(1, -28, 0, 0),
        Size = UDim2.fromOffset(18, h),
        Text = "v",
        TextColor3 = Pal.sub,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    return b, t
end

-- ---------- window ----------
local TableGui = mk("ScreenGui", {
    Name = "ParryTable",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    IgnoreGuiInset = true,
    DisplayOrder = 50,
}, GuiParent)

local Main = mk("Frame", {
    Name = "Main",
    Size = UDim2.fromOffset(760, 580),
    Position = UDim2.new(0.5, -380, 0.5, -290),
    BackgroundColor3 = Pal.bg,
    BorderSizePixel = 0,
    Visible = false,
    Active = true,
}, TableGui)
corner(Main, 14)
outline(Main)

-- title bar (drag handle)
local TitleBar = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 48),
    BackgroundTransparency = 1,
    Active = true,
}, Main)
label(TitleBar, {
    Text = "Parry Table",
    Position = UDim2.fromOffset(20, 0),
    Size = UDim2.fromOffset(300, 48),
    Font = Enum.Font.GothamBold,
    TextSize = 18,
})
label(TitleBar, {
    Text = "Edits save automatically",
    Position = UDim2.new(1, -330, 0, 0),
    Size = UDim2.fromOffset(240, 48),
    TextColor3 = Pal.sub,
    TextSize = 12,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Right,
})
local CloseBtn = mk("TextButton", {
    Position = UDim2.new(1, -52, 0, 10),
    Size = UDim2.fromOffset(32, 28),
    BackgroundColor3 = Pal.panel,
    Text = "X",
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = Pal.sub,
    AutoButtonColor = true,
    BorderSizePixel = 0,
}, TitleBar)
corner(CloseBtn, 8)

do
    local dragging, dragStart, startPos
    TitleBar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = i.Position
            startPos = Main.Position
            i.Changed:Connect(function()
                if i.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    table.insert(Connections, UserInputService.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch) then
            local delta = i.Position - dragStart
            Main.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end))
end

-- toolbar
local Search = styledBox(Main, 20, 54, 200, 34, "Search name, style, id")
local StyleBtn, StyleText = dropdownButton(Main, 230, 54, 140, 34)
local ShowBtn, ShowText = dropdownButton(Main, 380, 54, 150, 34)
local AddBtn = pillButton(Main, "+ Add", 540, 54, 66, 34, true)
local CopyBtn = pillButton(Main, "Copy", 614, 54, 62, 34)
local ResetAllBtn = pillButton(Main, "Reset all", 684, 54, 62, 34)
ResetAllBtn.TextSize = 12

-- column headers
local function header(text, x)
    label(Main, {
        Text = text,
        Position = UDim2.fromOffset(x + 4, 100),
        Size = UDim2.fromOffset(120, 22),
        TextColor3 = Pal.text,
        Font = Enum.Font.Gotham,
        TextSize = 14,
    })
end
header("On", COL.on - 4)
header("Animation", COL.name)
header("Action", COL.act)
header("Delay (s)", COL.delay)
header("Distance", COL.dist)
mk("Frame", {
    Position = UDim2.fromOffset(0, 126), Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = Pal.line, BorderSizePixel = 0,
}, Main)

-- scrolling rows
local Scroll = mk("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 128),
    Size = UDim2.new(1, 0, 1, -164),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 5,
    ScrollBarImageColor3 = Pal.stroke,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(),
}, Main)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, Scroll)

local LoadingLabel = label(Main, {
    Text = "Loading animations...",
    Position = UDim2.fromOffset(0, 200),
    Size = UDim2.new(1, 0, 0, 30),
    TextColor3 = Pal.sub,
    TextXAlignment = Enum.TextXAlignment.Center,
    Visible = false,
})

-- footer
mk("Frame", {
    Position = UDim2.new(0, 0, 1, -36), Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = Pal.line, BorderSizePixel = 0,
}, Main)
local CountLabel = label(Main, {
    Text = "",
    Position = UDim2.new(0, 20, 1, -34),
    Size = UDim2.fromOffset(200, 32),
    TextColor3 = Pal.sub,
    TextSize = 12,
    Font = Enum.Font.Gotham,
})
label(Main, {
    Text = "(Dist) actions use the Distance column, others use Delay",
    Position = UDim2.new(1, -420, 1, -34),
    Size = UDim2.fromOffset(400, 32),
    TextColor3 = Pal.sub,
    TextSize = 12,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Right,
})

-- ---------- popup menu (shared by every dropdown) ----------
local Blocker = mk("TextButton", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Text = "",
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 50,
}, TableGui)

local Menu = mk("Frame", {
    BackgroundColor3 = Pal.bg,
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 100,
}, TableGui)
corner(Menu, 10)
outline(Menu)

local MenuScroll = mk("ScrollingFrame", {
    Position = UDim2.fromOffset(4, 4),
    Size = UDim2.new(1, -8, 1, -8),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = Pal.stroke,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(),
}, Menu)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, MenuScroll)

local function CloseMenu()
    Menu.Visible = false
    Blocker.Visible = false
end
Blocker.MouseButton1Click:Connect(CloseMenu)

local function OpenMenu(anchor, options, current, onPick)
    for _, c in ipairs(MenuScroll:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end

    for i, opt in ipairs(options) do
        local isCurrent = (opt == current)
        local b = mk("TextButton", {
            LayoutOrder = i,
            Size = UDim2.new(1, -2, 0, 28),
            BackgroundColor3 = isCurrent and Pal.panel or Pal.bg,
            Text = opt,
            Font = isCurrent and Enum.Font.GothamBold or Enum.Font.Gotham,
            TextSize = 13,
            TextColor3 = isCurrent and Pal.accent or Pal.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            AutoButtonColor = false,
            BorderSizePixel = 0,
        }, MenuScroll)
        corner(b, 6)
        mk("UIPadding", { PaddingLeft = UDim.new(0, 10) }, b)
        b.MouseEnter:Connect(function() b.BackgroundColor3 = Pal.panel end)
        b.MouseLeave:Connect(function() b.BackgroundColor3 = isCurrent and Pal.panel or Pal.bg end)
        b.MouseButton1Click:Connect(function()
            CloseMenu()
            onPick(opt)
        end)
    end

    local w = math.max(anchor.AbsoluteSize.X, 150)
    local h = math.min(#options * 30 + 10, 280)
    local vp = TableGui.AbsoluteSize
    local pos = anchor.AbsolutePosition
    local x = math.clamp(pos.X, 8, math.max(8, vp.X - w - 8))
    local y = pos.Y + anchor.AbsoluteSize.Y + 4
    if y + h > vp.Y - 8 then y = pos.Y - h - 4 end
    y = math.max(8, y)

    Menu.Size = UDim2.fromOffset(w, h)
    Menu.Position = UDim2.fromOffset(x, y)
    MenuScroll.CanvasPosition = Vector2.zero
    Blocker.Visible = true
    Menu.Visible = true
end

-- ---------- filters ----------
local Rows = {}
local filterText, styleFilter, showFilter = "", "All", "All"

local function Passes(d, f)
    if styleFilter ~= "All" and d.style ~= styleFilter then return false end
    if showFilter == "Parry" and d.action ~= "parry" then return false end
    if showFilter == "Dodge" and d.action ~= "dodge" then return false end
    if showFilter == "Distance trigger" and d.trigger ~= "distance" then return false end
    if showFilter == "Disabled" and d.enabled then return false end
    if showFilter == "Modified" and not IsModified(d) then return false end
    if f ~= "" then
        local hit = d.name:lower():find(f, 1, true)
            or d.style:lower():find(f, 1, true)
            or d.id:find(f, 1, true)
        if not hit then return false end
    end
    return true
end

local function ApplyFilter()
    local f = filterText:lower()
    local shown, total, order = 0, 0, 0
    for _, d in ipairs(SortedEntries()) do
        total += 1
        local obj = Rows[d.id]
        if obj then
            order += 1
            obj.Row.LayoutOrder = order
            local pass = Passes(d, f)
            obj.Row.Visible = pass
            if pass then shown += 1 end
        end
    end
    CountLabel.Text = string.format("%d of %d animations shown", shown, total)
end

-- ---------- rows ----------
local function setBox(box, stroke, text, editable)
    box.Text = text
    box.TextEditable = editable
    box.TextColor3 = editable and Pal.text or Pal.disabledText
    box.BackgroundColor3 = editable and Pal.input or Pal.disabled
    stroke.Color = editable and Pal.stroke or Pal.line
end

local function BuildRow(d)
    if Rows[d.id] then return Rows[d.id] end

    local row = mk("Frame", {
        Name = d.id,
        Size = UDim2.new(1, -8, 0, 54),
        BackgroundTransparency = 1,
    }, Scroll)
    mk("Frame", {
        Size = UDim2.new(1, -24, 0, 1), Position = UDim2.new(0, 12, 1, -1),
        BackgroundColor3 = Pal.line, BorderSizePixel = 0,
    }, row)

    -- enabled checkbox
    local box = mk("TextButton", {
        Position = UDim2.fromOffset(COL.on, 18), Size = UDim2.fromOffset(20, 20),
        BackgroundColor3 = Pal.input, Text = "", AutoButtonColor = false, BorderSizePixel = 0,
    }, row)
    corner(box, 6)
    outline(box)
    local dot = mk("Frame", {
        Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(12, 12),
        BackgroundColor3 = Pal.accent, BorderSizePixel = 0,
    }, box)
    corner(dot, 4)

    -- name + id
    local nameL = label(row, {
        Position = UDim2.fromOffset(COL.name, 9), Size = UDim2.fromOffset(214, 18),
        Font = Enum.Font.GothamBold, TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local subL = label(row, {
        Position = UDim2.fromOffset(COL.name, 28), Size = UDim2.fromOffset(214, 16),
        Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Pal.sub,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })

    -- action dropdown
    local act, actText = dropdownButton(row, COL.act, 10, 132, 34)

    -- delay / distance boxes
    local delayBox, delayStroke = styledBox(row, COL.delay, 10, 88, 34)
    local distBox, distStroke = styledBox(row, COL.dist, 10, 88, 34)

    -- reset button (only visible when modified)
    local resetBtn = mk("TextButton", {
        Position = UDim2.fromOffset(COL.reset, 15), Size = UDim2.fromOffset(58, 24),
        BackgroundColor3 = Pal.panel, Text = "Reset", Font = Enum.Font.GothamMedium,
        TextSize = 12, TextColor3 = Pal.sub, AutoButtonColor = true, BorderSizePixel = 0, Visible = false,
    }, row)
    corner(resetBtn, 12)

    -- delete (custom animations only)
    local delBtn
    if d.style == "Custom" then
        delBtn = mk("TextButton", {
            Position = UDim2.fromOffset(COL.del, 15), Size = UDim2.fromOffset(46, 24),
            BackgroundColor3 = Pal.panel, Text = "Del", Font = Enum.Font.GothamMedium,
            TextSize = 12, TextColor3 = Pal.danger, AutoButtonColor = true, BorderSizePixel = 0,
        }, row)
        corner(delBtn, 12)
    end

    local obj = { Row = row, Data = d }

    function obj.Refresh()
        nameL.Text = d.name
        subL.Text = d.id .. "   |   " .. d.style
        dot.Visible = d.enabled
        local fade = d.enabled and 0 or 0.55
        nameL.TextTransparency = fade
        subL.TextTransparency = fade
        actText.Text = ActionLabel(d)
        local isDist = d.trigger == "distance"
        setBox(delayBox, delayStroke, isDist and "—" or fmt(d.delay), not isDist)
        setBox(distBox, distStroke, isDist and fmt(d.distance) or "—", isDist)
        resetBtn.Visible = IsModified(d)
    end

    box.MouseButton1Click:Connect(function()
        d.enabled = not d.enabled
        Touch(d)
        obj.Refresh()
        ApplyFilter()
    end)

    act.MouseButton1Click:Connect(function()
        OpenMenu(act, ACTIONS, ActionLabel(d), function(choice)
            d.action = choice:find("Dodge") and "dodge" or "parry"
            d.trigger = choice:find("Dist") and "distance" or "delay"
            Touch(d)
            obj.Refresh()
            ApplyFilter()
        end)
    end)

    delayBox.FocusLost:Connect(function()
        if d.trigger ~= "distance" then
            local n = num(delayBox.Text)
            if n and n >= 0 and n <= 10 then
                d.delay = math.floor(n * 1000 + 0.5) / 1000
                Touch(d)
            else
                Library:Notify("Delay must be 0 - 10 seconds", 3)
            end
        end
        obj.Refresh()
        ApplyFilter()
    end)

    distBox.FocusLost:Connect(function()
        if d.trigger == "distance" then
            local n = num(distBox.Text)
            if n and n > 0 and n <= 100 then
                d.distance = math.floor(n * 1000 + 0.5) / 1000
                Touch(d)
            else
                Library:Notify("Distance must be 1 - 100 studs", 3)
            end
        end
        obj.Refresh()
        ApplyFilter()
    end)

    resetBtn.MouseButton1Click:Connect(function()
        ResetEntry(d)
        QueueOverrideSave()
        obj.Refresh()
        ApplyFilter()
    end)

    if delBtn then
        local armed = false
        delBtn.MouseButton1Click:Connect(function()
            if not armed then
                armed = true
                delBtn.Text = "Sure?"
                task.delay(2, function()
                    armed = false
                    if delBtn.Parent then delBtn.Text = "Del" end
                end)
                return
            end
            ParryData[d.id] = nil
            CustomEntries[d.id] = nil
            Overrides[d.id] = nil
            QueueOverrideSave()
            Rows[d.id] = nil
            row:Destroy()
            ApplyFilter()
        end)
    end

    obj.Refresh()
    Rows[d.id] = obj
    return obj
end

-- build rows lazily the first time the window opens
local built, building = false, false
local function EnsureBuilt()
    if built or building then return end
    building = true
    task.spawn(function()
        LoadingLabel.Visible = true
        local n = 0
        for _, d in ipairs(SortedEntries()) do
            if not TableGui.Parent then return end
            if not Rows[d.id] then BuildRow(d) end
            n += 1
            if n % 12 == 0 then task.wait() end
        end
        built, building = true, false
        LoadingLabel.Visible = false
        ApplyFilter()
    end)
end

-- ---------- toolbar actions ----------
Search:GetPropertyChangedSignal("Text"):Connect(function()
    filterText = Search.Text
    ApplyFilter()
end)

StyleText.Text = "Style: All"
StyleBtn.MouseButton1Click:Connect(function()
    OpenMenu(StyleBtn, StyleNames(), styleFilter, function(v)
        styleFilter = v
        StyleText.Text = "Style: " .. v
        ApplyFilter()
    end)
end)

ShowText.Text = "Show: All"
ShowBtn.MouseButton1Click:Connect(function()
    OpenMenu(ShowBtn, SHOW_OPTIONS, showFilter, function(v)
        showFilter = v
        ShowText.Text = "Show: " .. v
        ApplyFilter()
    end)
end)

local function CopySettings()
    local out = {}
    for _, d in ipairs(SortedEntries()) do
        out[#out + 1] = string.format("[%s] %s | %s | %s | %s | %s",
            d.style, d.name, d.id, d.enabled and "on" or "OFF", ActionLabel(d),
            d.trigger == "distance" and (fmt(d.distance) .. " studs") or (fmt(d.delay) .. "s"))
    end
    if setclipboard then
        setclipboard(table.concat(out, "\n"))
        Library:Notify(string.format("Copied %d animations", #out), 3)
    else
        Library:Notify("Executor has no setclipboard", 3)
    end
end
CopyBtn.MouseButton1Click:Connect(CopySettings)

do
    local armed = false
    ResetAllBtn.MouseButton1Click:Connect(function()
        if not armed then
            armed = true
            ResetAllBtn.Text = "Sure?"
            task.delay(2, function()
                armed = false
                ResetAllBtn.Text = "Reset all"
            end)
            return
        end
        armed = false
        ResetAllBtn.Text = "Reset all"
        for _, d in pairs(ParryData) do ResetEntry(d) end
        Overrides = {}
        QueueOverrideSave()
        for _, obj in pairs(Rows) do obj.Refresh() end
        ApplyFilter()
        Library:Notify("All animations reset to defaults", 3)
    end)
end

-- ---------- add-animation dialog ----------
local Overlay = mk("TextButton", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.new(0, 0, 0),
    BackgroundTransparency = 0.55,
    Text = "",
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 25,
    BorderSizePixel = 0,
}, Main)
corner(Overlay, 14)

local Dialog = mk("Frame", {
    Size = UDim2.fromOffset(430, 340),
    Position = UDim2.new(0.5, -215, 0.5, -170),
    BackgroundColor3 = Pal.bg,
    Visible = false,
    ZIndex = 30,
    BorderSizePixel = 0,
}, Main)
corner(Dialog, 14)
outline(Dialog)

label(Dialog, {
    Text = "Add animation", Position = UDim2.fromOffset(20, 14), Size = UDim2.fromOffset(300, 26),
    Font = Enum.Font.GothamBold, TextSize = 17,
})

local function dlabel(text, x, y)
    label(Dialog, {
        Text = text, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(150, 18),
        TextColor3 = Pal.sub, TextSize = 12, Font = Enum.Font.Gotham,
    })
end

dlabel("Animation ID", 20, 52)
local dId = styledBox(Dialog, 20, 72, 390, 34, "numbers only")
dlabel("Name (optional)", 20, 116)
local dName = styledBox(Dialog, 20, 136, 390, 34, "e.g. Boss Slam")
dlabel("Action", 20, 180)
local dAct, dActText = dropdownButton(Dialog, 20, 200, 170, 34)
dlabel("Delay (s)", 204, 180)
local dDelay = styledBox(Dialog, 204, 200, 96, 34, "0.3")
dlabel("Distance", 312, 180)
local dDist = styledBox(Dialog, 312, 200, 98, 34, "5")
dDelay.Text = "0.3"
dDist.Text = "5"

local addAction = "Parry"
dActText.Text = addAction
dAct.MouseButton1Click:Connect(function()
    OpenMenu(dAct, ACTIONS, addAction, function(choice)
        addAction = choice
        dActText.Text = choice
    end)
end)

local dCancel = pillButton(Dialog, "Cancel", 20, 276, 120, 36)
local dAdd = pillButton(Dialog, "Add", 290, 276, 120, 36, true)

local function CloseDialog()
    Dialog.Visible = false
    Overlay.Visible = false
end
dCancel.MouseButton1Click:Connect(CloseDialog)
Overlay.MouseButton1Click:Connect(CloseDialog)

AddBtn.MouseButton1Click:Connect(function()
    dId.Text = ""
    dName.Text = ""
    Overlay.Visible = true
    Dialog.Visible = true
end)

dAdd.MouseButton1Click:Connect(function()
    local id = tostring(dId.Text or ""):match("%d+")
    if not id then
        Library:Notify("Enter an animation ID first", 3)
        return
    end
    if ParryData[id] then
        Library:Notify("That ID is already in the table - search it there", 4)
        return
    end

    local name = tostring(dName.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then name = "Custom " .. id end

    local isDist = addAction:find("Dist") ~= nil
    local action = addAction:find("Dodge") and "dodge" or "parry"
    local delay = num(dDelay.Text) or 0.3
    local dist = num(dDist.Text) or 5

    local d = RegisterAnim("Custom", name, id, delay, isDist and dist or nil, action)
    CustomEntries[id] = { name = name, delay = delay, action = action, dist = isDist and dist or nil }
    QueueOverrideSave()

    BuildRow(d)
    CloseDialog()
    Search.Text = id -- jump straight to the new row
    ApplyFilter()
    Library:Notify("Added " .. name, 3)
end)

-- ---------- show / hide ----------
local function SetTableVisible(v)
    Main.Visible = v
    if v then
        EnsureBuilt()
    else
        CloseMenu()
        CloseDialog()
    end
end

CloseBtn.MouseButton1Click:Connect(function()
    if Toggles.PL_Open then
        Toggles.PL_Open:SetValue(false)
    else
        SetTableVisible(false)
    end
end)

-- ----- Linoria tab: open button + keybind -----
local PTGroup = Tabs.ParryList:AddLeftGroupbox("Parry Table")
PTGroup:AddLabel("Spreadsheet-style editor for every parry / dodge animation: action, delay, distance, on/off.", true)

PTGroup:AddToggle("PL_Open", {
    Text = "Show Parry Table",
    Default = false,
    Callback = function(v) SetTableVisible(v) end,
})
Toggles.PL_Open:AddKeyPicker("PL_Key", {
    Default = "F7",
    SyncToggleState = true,
    Mode = "Toggle",
    Text = "Parry Table",
    NoUI = false,
})

PTGroup:AddButton({
    Text = "Copy all settings",
    Func = CopySettings,
})

local apCount = 0
for _ in pairs(ParryData) do apCount += 1 end
print("[AutoParry] loaded " .. apCount .. " animations")

-- ==================== ADVANCED JOIN TAB ====================
local JobGroup = Tabs.Join:AddLeftGroupbox("Join by Job ID")
local PlayerGroup = Tabs.Join:AddLeftGroupbox("Join by Player")
local BrowserGroup = Tabs.Join:AddRightGroupbox("Server Browser")

local targetPlaceId, targetJobId

JobGroup:AddLabel("You need BOTH Place ID and Job ID", true)

JobGroup:AddInput("JoinPlaceId", {
    Text = "Place ID",
    Default = "",
    Placeholder = "Place ID (required)",
    Numeric = true,
    Finished = true,
    Callback = function(v) targetPlaceId = tonumber(v) end,
})

JobGroup:AddInput("JoinJobId", {
    Text = "Job ID",
    Default = "",
    Placeholder = "Job ID (required)",
    Finished = true,
    Callback = function(v) targetJobId = v end,
})

JobGroup:AddButton({
    Text = "Join by Job ID",
    Func = function()
        if not targetPlaceId then
            Library:Notify("Place ID is required!", 3)
            return
        end
        if not targetJobId or targetJobId == "" then
            Library:Notify("Job ID is required!", 3)
            return
        end
        Library:Notify("Joining server...", 2)
        task.wait(0.5)
        local ok, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, targetPlaceId, targetJobId, LocalPlayer)
        if not ok then Library:Notify("Failed: " .. tostring(err), 4) end
    end,
})

JobGroup:AddDivider()
JobGroup:AddLabel("Job ID: " .. game.JobId:sub(1, 12) .. "...")
JobGroup:AddLabel("Place ID: " .. game.PlaceId)

JobGroup:AddButton({
    Text = "Copy Current Job ID",
    Func = function()
        if setclipboard then
            setclipboard(game.JobId)
            Library:Notify("Job ID copied!", 2)
        else
            Library:Notify("Executor has no setclipboard", 3)
        end
    end,
})

JobGroup:AddButton({
    Text = "Copy Current Place ID",
    Func = function()
        if setclipboard then
            setclipboard(tostring(game.PlaceId))
            Library:Notify("Place ID copied!", 2)
        else
            Library:Notify("Executor has no setclipboard", 3)
        end
    end,
})

local targetPlayerInput
PlayerGroup:AddLabel("Only works if Roblox exposes their server\n(e.g. friends)", true)

PlayerGroup:AddInput("JoinPlayerName", {
    Text = "Username or User ID",
    Default = "",
    Placeholder = "username or user id",
    Finished = true,
    Callback = function(v) targetPlayerInput = v end,
})

PlayerGroup:AddButton({
    Text = "Find & Join Player",
    Func = function()
        task.spawn(function()
            local input = targetPlayerInput
            if not input or input == "" then
                Library:Notify("Enter a username or user ID!", 3)
                return
            end

            local userId = tonumber(input)
            if not userId then
                local ok, id = pcall(Players.GetUserIdFromNameAsync, Players, input)
                if not ok or not id then
                    Library:Notify("Could not find that user!", 3)
                    return
                end
                userId = id
            end

            -- returns: currentInstance, errorMessage, placeId, instanceId
            local ok, _, errMsg, placeId, jobId = pcall(
                TeleportService.GetPlayerPlaceInstanceAsync, TeleportService, userId
            )
            if ok and placeId and jobId then
                Library:Notify("Found! Joining...", 2)
                task.wait(0.5)
                pcall(TeleportService.TeleportToPlaceInstance, TeleportService, placeId, jobId, LocalPlayer)
            else
                Library:Notify(errMsg and tostring(errMsg) or "Player not in a joinable server!", 4)
            end
        end)
    end,
})

local browsePlaceId = game.PlaceId
local ServerMap = {}

BrowserGroup:AddInput("BrowsePlaceId", {
    Text = "Place ID to browse",
    Default = tostring(game.PlaceId),
    Placeholder = "Place ID",
    Numeric = true,
    Finished = true,
    Callback = function(v) browsePlaceId = tonumber(v) or game.PlaceId end,
})

BrowserGroup:AddDropdown("ServerList", {
    Text = "Servers",
    Values = { "Fetch servers first" },
    Default = 1,
    Tooltip = "Pick a server then press Join",
})

BrowserGroup:AddButton({
    Text = "Fetch Active Servers",
    Func = function()
        task.spawn(function()
            Library:Notify("Getting server list...", 2)
            local servers = fetchServers(browsePlaceId)
            if #servers == 0 then
                Library:Notify("No active servers found!", 3)
                return
            end

            ServerMap = {}
            local labels = {}
            for i, s in ipairs(servers) do
                local lbl = string.format("#%d  %d/%d players", i, s.playing or 0, s.maxPlayers or 0)
                if s.id == game.JobId then lbl = lbl .. " (current)" end
                ServerMap[lbl] = s.id
                table.insert(labels, lbl)
            end

            Options.ServerList:SetValues(labels)
            Options.ServerList:SetValue(labels[1])
            Library:Notify(string.format("Found %d servers", #servers), 3)
        end)
    end,
})

BrowserGroup:AddButton({
    Text = "Join Selected Server",
    Func = function()
        local jobId = ServerMap[Options.ServerList.Value]
        if not jobId then
            Library:Notify("Fetch and select a server first!", 3)
            return
        end
        Library:Notify("Joining server...", 2)
        task.wait(0.5)
        local ok, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, browsePlaceId, jobId, LocalPlayer)
        if not ok then Library:Notify("Failed: " .. tostring(err), 4) end
    end,
})

BrowserGroup:AddButton({
    Text = "Copy Selected Job ID",
    Func = function()
        local jobId = ServerMap[Options.ServerList.Value]
        if not jobId then
            Library:Notify("No server selected!", 3)
        elseif setclipboard then
            setclipboard(jobId)
            Library:Notify("Job ID copied!", 2)
        else
            Library:Notify("Executor has no setclipboard", 3)
        end
    end,
})

-- ==================== CONFIG TAB ====================
local ConfigGroup = Tabs.Config:AddLeftGroupbox("Config Management")
local CurrentLabel = ConfigGroup:AddLabel("Current Config: " .. CurrentConfig)

local function configNames()
    local names = {}
    for name in pairs(Configs) do table.insert(names, name) end
    table.sort(names)
    return names
end

local applyingConfig = false
local function ApplyNamedConfig(name)
    if not Configs[name] then return end
    applyingConfig = true

    CurrentConfig = name
    Config = copyTable(DefaultConfig)
    for k, v in pairs(Configs[name]) do
        if DefaultConfig[k] ~= nil then Config[k] = v end
    end

    -- push values into the UI
    for k, v in pairs(Config) do
        if Toggles[k] then
            Toggles[k]:SetValue(v)
        elseif Options[k] then
            Options[k]:SetValue(v)
        end
    end

    applyingConfig = false

    if Config.ShowWalkspeed then StartWalkspeed() else StopWalkspeed(true) end
    CurrentLabel:SetText("Current Config: " .. name)
    SaveConfigs()
end

ConfigGroup:AddDropdown("ConfigSelector", {
    Text = "Select Config",
    Values = configNames(),
    Default = CurrentConfig,
    Tooltip = "Choose a config to load",
    Callback = function(value)
        if applyingConfig or value == CurrentConfig then return end
        ApplyNamedConfig(value)
        Library:Notify("Config '" .. value .. "' loaded!", 2)
    end,
})

ConfigGroup:AddDivider()

ConfigGroup:AddButton({
    Text = "Save Current Config",
    Tooltip = "Settings also autosave to the selected config",
    Func = function()
        SaveConfigs()
        Library:Notify("Config saved!", 2)
    end,
})

local newConfigName = ""
ConfigGroup:AddInput("NewConfigName", {
    Text = "New Config Name",
    Default = "",
    Placeholder = "Enter config name",
    Finished = true,
    Callback = function(v) newConfigName = v end,
})

ConfigGroup:AddButton({
    Text = "Create New Config",
    Func = function()
        local name = (newConfigName or ""):gsub("%s+", "")
        if name == "" then
            Library:Notify("Enter a name first!", 3)
            return
        end
        if Configs[name] then
            Library:Notify("Config name already exists!", 3)
            return
        end

        Configs[name] = copyTable(Config)
        CurrentConfig = name
        SaveConfigs()

        Options.ConfigSelector:SetValues(configNames())
        applyingConfig = true
        Options.ConfigSelector:SetValue(name)
        applyingConfig = false
        CurrentLabel:SetText("Current Config: " .. name)
        Library:Notify("Config '" .. name .. "' created!", 2)
    end,
})

ConfigGroup:AddButton({
    Text = "Delete Current Config",
    Func = function()
        if CurrentConfig == "Default" then
            Library:Notify("Cannot delete default config!", 3)
            return
        end

        Configs[CurrentConfig] = nil
        Options.ConfigSelector:SetValues(configNames())
        applyingConfig = true
        Options.ConfigSelector:SetValue("Default")
        applyingConfig = false
        ApplyNamedConfig("Default")
        Library:Notify("Config deleted!", 2)
    end,
})

local MenuGroup = Tabs.Config:AddLeftGroupbox("Menu")
MenuGroup:AddLabel("Menu bind"):AddKeyPicker("MenuKeybind", {
    Default = "F4",
    NoUI = true,
    Text = "Menu keybind",
})
Library.ToggleKeybind = Options.MenuKeybind

MenuGroup:AddButton({
    Text = "Unload Script",
    Func = function() Library:Unload() end,
})

-- ==================== THEME / SAVE MANAGER ====================
Library:SetWatermark("Jitler Hub ESP")
Library:SetWatermarkVisibility(true)

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)

SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({
    "MenuKeybind", "ConfigSelector", "NewConfigName", "CustomPlaceId",
    "JoinPlaceId", "JoinJobId", "JoinPlayerName", "BrowsePlaceId", "ServerList",
    "PL_Open", "PL_Key",
})

ThemeManager:SetFolder("MissionHunterESP")
SaveManager:SetFolder("MissionHunterESP")

ThemeManager:ApplyToTab(Tabs.Theme)
SaveManager:BuildConfigSection(Tabs.Config)

if SaveManager.LoadAutoloadConfig then
    SaveManager:LoadAutoloadConfig()
end

-- ==================== CLEANUP ====================
Library:OnUnload(function()
    SaveOverrides()
    for _, c in ipairs(Connections) do
        pcall(function() c:Disconnect() end)
    end
    pcall(function() TableGui:Destroy() end)
    StopWalkspeed(true)
    ClearESP()
    Library.Unloaded = true
end)

print("=== Jitler Hub ESP Loaded ===")
print("- Players: HP / Lifeforce / Posture bars")
print("- NPCs: green HP bar (no name)")
print("- Walkspeed multiplier (no compounding)")
print("- Auto Parry / Dodge + Parry Table (F7), Teleport, Advanced Join, Server Browser")