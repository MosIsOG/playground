-- Jitler Hub ESP (merged + fixed, v4)
-- Players = HP / LF / PT bars (Drawing overlay) + Walkspeed Multiplier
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
    ESPValueTextSize = 18,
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
    Tooltip = "On: external desktop overlay (start external_esp.py). Off: built-in Drawing ESP.",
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

BarGroup:AddSlider("ESPValueTextSize", {
    Text = "Stat Number Size",
    Default = Config.ESPValueTextSize,
    Min = 12, Max = 28, Rounding = 0, Suffix = "px",
    Callback = function(v) Config.ESPValueTextSize = v QueueSave() end,
})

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

-- ==================== ESP SYSTEM (Drawing overlay) ====================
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
-- Drawing objects use screen coordinates. GuiParent remains available to dh_3_ui.lua.
local GuiParent = (gethui and gethui()) or game:GetService("CoreGui")
local DrawingAPI = Drawing
local DrawingAvailable = DrawingAPI and type(DrawingAPI.new) == "function"
if not DrawingAvailable then
    warn("[DH] Drawing library unavailable. ESP requires Drawing support.")
end

local function HideESP(entry)
    for _, object in ipairs(entry.Objects) do
        if object.Visible then object.Visible = false end
    end
end

local function RemoveESP(model)
    local entry = ESP_Cache[model]
    if not entry then return end
    for _, object in ipairs(entry.Objects) do object:Remove() end
    ESP_Cache[model] = nil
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

local function NewDrawing(entry, kind, properties)
    local object = DrawingAPI.new(kind)
    table.insert(entry.Objects, object)
    object.Visible = false
    object.Transparency = 1
    for property, value in pairs(properties) do object[property] = value end
    return object
end

local function NewText(entry, text, color, centered)
    return NewDrawing(entry, "Text", {
        Text = text, Color = color, Center = centered or false,
        Outline = true, OutlineColor = Color3.new(0, 0, 0),
        Font = 2, Size = Config.TextSize, ZIndex = 3,
    })
end

local function NewRow(entry, title, color)
    return {
        Entry = entry,
        Label = NewText(entry, title, color),
        Value = NewText(entry, "", Color3.new(1, 1, 1)),
        Back = NewDrawing(entry, "Square", {
            Filled = true, Color = Color3.fromRGB(20, 20, 24), ZIndex = 1,
        }),
        Fill = NewDrawing(entry, "Square", {
            Filled = true, Color = color, ZIndex = 2,
        }),
    }
end

local function BuildESP(model, head, isNPC)
    local entry = { Head = head, IsNPC = isNPC, Objects = {}, Rows = {}, Seen = true, Desired = {} }
    -- Clean up partially allocated objects if the executor rejects a property.
    local ok, err = pcall(function()
        entry.Panel = NewDrawing(entry, "Square", {
            Filled = true, Color = Color3.fromRGB(12, 15, 22), Transparency = 0.78, ZIndex = 0,
        })
        entry.Border = NewDrawing(entry, "Square", {
            Filled = false, Color = Color3.fromRGB(55, 65, 80), Thickness = 1, ZIndex = 1,
        })
        if not isNPC then entry.Name = NewText(entry, "", Color3.new(1, 1, 1), true) end
        entry.Rows.HP = NewRow(entry, "HP", isNPC and Colors.NPC or Colors.HP)
        if not isNPC then
            entry.Rows.LF = NewRow(entry, "LF", Colors.LF)
            entry.Rows.PT = NewRow(entry, "PT", Colors.PT)
        end
    end)
    if not ok then
        for _, object in ipairs(entry.Objects) do object:Remove() end
        DrawingAvailable = false
        warn("[DH] Drawing ESP initialization failed: " .. tostring(err))
        return nil
    end
    return entry
end

local function DrawRow(row, current, minimum, maximum, x, y, dt)
    local span = maximum - minimum
    local percent = span > 0 and math.clamp((current - minimum) / span, 0, 1) or 0
    row.Percent = row.Percent and row.Percent + (percent - row.Percent) * (1 - math.exp(-dt / 0.15)) or percent
    local width, height = Config.BarWidth, math.max(8, Config.BarHeight)
    local valueSize = Config.ESPValueTextSize or 18
    local labelSize = math.max(14, Config.TextSize)
    local rowHeight = math.max(valueSize + 4, labelSize + 4, height + 8)
    local barY = y + (rowHeight - height) / 2
    row.Label.Position = Vector2.new(x + 8, y + (rowHeight - labelSize) / 2)
    row.Label.Size = labelSize
    row.Entry.Desired[row.Label] = true
    row.Back.Position = Vector2.new(x + 37, barY)
    row.Back.Size = Vector2.new(width, height)
    row.Entry.Desired[row.Back] = true
    row.Fill.Position = Vector2.new(x + 38, barY + 1)
    row.Fill.Size = Vector2.new(math.max(0, (width - 2) * row.Percent), height - 2)
    row.Entry.Desired[row.Fill] = row.Percent > 0
    local valueText = string.format("%.0f / %.0f", current, maximum)
    if row.Value.Text ~= valueText then row.Value.Text = valueText end
    row.Value.Size = valueSize
    row.Value.Position = Vector2.new(x + 37 + width + 10, y + (rowHeight - valueSize) / 2)
    row.Entry.Desired[row.Value] = Config.ShowValues
    return rowHeight + 4
end

local EspConn = RunService.RenderStepped:Connect(function(dt)
    SetFullbright(Config.Fullbright)
    local myChar = LocalPlayer.Character
    local camera = Workspace.CurrentCamera
    if Config.OverlayESP or not Config.Enabled or not DrawingAvailable or not myChar
        or not myChar:FindFirstChild("HumanoidRootPart") then
        ClearESP()
        return
    end
    if not camera then
        for _, entry in pairs(ESP_Cache) do HideESP(entry) end
        return
    end

    if not LiveFolder or not LiveFolder.Parent then LiveFolder = Workspace:FindFirstChild("Live") end
    if not LiveFolder then ClearESP() return end
    for _, entry in pairs(ESP_Cache) do
        entry.Seen = false
        table.clear(entry.Desired)
    end
    local now = os.clock()
    local cameraPosition = camera.CFrame.Position
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    -- Ignore local accessories and camera attachments when checking visibility.
    rayParams.FilterDescendantsInstances = { LiveFolder, myChar, camera }
    rayParams.IgnoreWater = true

    for _, folder in ipairs(LiveFolder:GetChildren()) do
        local model = folder:IsA("Model") and folder or folder:FindFirstChildWhichIsA("Model")
        if model and model ~= myChar then
            local head = model:FindFirstChild("Head")
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local player = Players:GetPlayerFromCharacter(model)
            local isNPC = player == nil
            if head and head:IsA("BasePart") and humanoid and humanoid.Health > 0
                and (not isNPC or Config.ShowNPCs) then
                local entry = ESP_Cache[model]
                if entry and (entry.Head ~= head or entry.IsNPC ~= isNPC) then
                    RemoveESP(model)
                    entry = nil
                end
                local distance = (cameraPosition - head.Position).Magnitude
                local screen, onScreen = camera:WorldToViewportPoint(head.Position)
                if not entry and onScreen and screen.Z > 0 and distance <= Config.MaxDistance then
                    entry = BuildESP(model, head, isNPC)
                    ESP_Cache[model] = entry
                    if not DrawingAvailable then ClearESP() return end
                end
                if entry then
                    entry.Seen = true
                    if onScreen and screen.Z > 0 and distance <= Config.MaxDistance then
                        -- Drawing always overlays walls. Raycasts implement the visibility toggle.
                        if not Config.ESPThroughWalls and
                            (entry.Camera ~= camera or now >= (entry.NextRaycast or 0)) then
                            local hit = Workspace:Raycast(cameraPosition, head.Position - cameraPosition, rayParams)
                            entry.Unobstructed = not hit or hit.Instance:IsDescendantOf(model)
                            entry.Camera = camera
                            entry.NextRaycast = now + 0.1
                        elseif Config.ESPThroughWalls then
                            entry.NextRaycast = 0
                        end
                        if Config.ESPThroughWalls or entry.Unobstructed then
                            local valueWidth = Config.ShowValues and math.max(90, (Config.ESPValueTextSize or 18) * 6.5) or 0
                            local totalWidth = 37 + Config.BarWidth + 18 + valueWidth
                            local nameSize = math.max(16, Config.TextSize + 2)
                            if entry.Name and Config.ShowNames then
                                local displayName = player.DisplayName ~= "" and player.DisplayName or player.Name
                                entry.Name.Text = displayName .. " | " .. GetPlayerTeamName(player)
                                entry.Name.Size = nameSize
                                totalWidth = math.max(totalWidth, entry.Name.TextBounds.X + 20)
                            end
                            local x = screen.X - totalWidth / 2
                            local y = screen.Y - Config.YOffset
                            local panelTop = y - 8
                            if entry.Name and Config.ShowNames then
                                local team = GetPlayerTeamName(player)
                                entry.Name.Text = (player.DisplayName ~= "" and player.DisplayName or player.Name)
                                    .. " | " .. team
                                entry.Name.Color = Colors[team]
                                entry.Name.Size = nameSize
                                entry.Name.Position = Vector2.new(screen.X, y)
                                entry.Desired[entry.Name] = true
                                y = y + nameSize + 8
                            end
                            if Config.ShowBars then
                                y = y + DrawRow(entry.Rows.HP, humanoid.Health, 0, humanoid.MaxHealth, x, y, dt)
                                if not isNPC then
                                    for _, pair in ipairs({ { "Lifeforce", "LF" }, { "Posture", "PT" } }) do
                                        local stat = folder:FindFirstChild(pair[1]) or model:FindFirstChild(pair[1])
                                        if stat and (stat:IsA("NumberValue") or stat:IsA("IntValue")
                                            or stat:IsA("DoubleConstrainedValue") or stat:IsA("IntConstrainedValue")) then
                                            local minimum, maximum = getBounds(stat)
                                            y = y + DrawRow(entry.Rows[pair[2]], stat.Value, minimum, maximum, x, y, dt)
                                        end
                                    end
                                end
                            end
                            if y > panelTop + 8 then
                                entry.Panel.Position = Vector2.new(x, panelTop)
                                entry.Panel.Size = Vector2.new(totalWidth, y - panelTop + 4)
                                entry.Border.Position = entry.Panel.Position
                                entry.Border.Size = entry.Panel.Size
                                entry.Desired[entry.Panel] = true
                                entry.Desired[entry.Border] = true
                            end
                        end
                    end
                end
            end
        end
    end
    for model, entry in pairs(ESP_Cache) do
        if not entry.Seen then
            RemoveESP(model)
        else
            -- Commit visibility once after updating positions and text.
            for _, object in ipairs(entry.Objects) do
                local visible = entry.Desired[object] == true
                if object.Visible ~= visible then object.Visible = visible end
            end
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
