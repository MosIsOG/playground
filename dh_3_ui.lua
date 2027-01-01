-- dh_3_ui.lua
local S=getgenv().__DH
local Config=S.Config; local DefaultConfig=S.DefaultConfig; local copyTable=S.copyTable
local Configs=S.Configs; local QueueSave=S.QueueSave; local SaveConfigs=S.SaveConfigs
local Library=S.Library; local ThemeManager=S.ThemeManager; local SaveManager=S.SaveManager
local Options=S.Options; local Toggles=S.Toggles; local Connections=S.Connections
local Tabs=S.Tabs; local GuiParent=S.GuiParent
local Players=S.Players; local RunService=S.RunService; local Workspace=S.Workspace
local TweenService=S.TweenService; local UserInputService=S.UserInputService
local ReplicatedStorage=S.ReplicatedStorage; local TeleportService=S.TeleportService
local HttpService=S.HttpService; local LocalPlayer=S.LocalPlayer
local StartWalkspeed=S.StartWalkspeed; local StopWalkspeed=S.StopWalkspeed; local fetchServers=S.fetchServers
local VirtualInputManager=S.VirtualInputManager
local ClearESP=S.ClearESP; local RemoveESP=S.RemoveESP
local ParryData=S.ParryData; local ParryStyles=S.ParryStyles
local DoParry=S.DoParry; local DoDodge=S.DoDodge; local GetRemote=S.GetRemote
local UnknownLog=S.UnknownLog; local RegisterAnim=S.RegisterAnim
local Touch=S.Touch; local ResetEntry=S.ResetEntry; local IsModified=S.IsModified
local Overrides=S.Overrides; local CustomEntries=S.CustomEntries
local QueueOverrideSave=S.QueueOverrideSave; local SaveOverrides=S.SaveOverrides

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

ParryGroup:AddToggle("OppositeTeamParry", {
    Text = "Parry Opposite Team Only",
    Default = Config.OppositeTeamParry,
    Tooltip = "Only auto-parry players whose Slayer/Demon type differs from yours",
    Callback = function(v) Config.OppositeTeamParry = v QueueSave() end,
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

ParryGroup:AddToggle("TemariProjectileParry", {
    Text = "Temari Projectile Prediction",
    Default = Config.TemariProjectileParry,
    Tooltip = "Within 5 studs use animations. Farther away predict incoming Temari projectile arrival.",
    Callback = function(v) Config.TemariProjectileParry = v QueueSave() end,
})

ParryGroup:AddToggle("PostParryDodge", {
    Text = "Post-Parry Dodge Fallback",
    Default = Config.PostParryDodge,
    Tooltip = "Dodge instead of parry during the 0.5s recovery window after a failed parry",
    Callback = function(v) Config.PostParryDodge = v QueueSave() end,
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
    Text = "Distance is editable for every move; timed moves use it as their range limit",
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
        setBox(distBox, distStroke, fmt(d.rangeOverride or d.distance), true)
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
        do
            local n = num(distBox.Text)
            if n and n > 0 and n < math.huge then
                d.distance = n
                d.rangeOverride = d.distance
                Touch(d)
            else
                Library:Notify("Distance must be a positive finite number of studs", 3)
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
local CurrentLabel = ConfigGroup:AddLabel("Current Config: " .. S.CurrentConfig)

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

    S.CurrentConfig = name
    for k in pairs(Config) do Config[k]=nil end
    for k,v in pairs(DefaultConfig) do Config[k]=v end
    for k,v in pairs(Configs[name]) do if DefaultConfig[k]~=nil then Config[k]=v end end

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
    Default = S.CurrentConfig,
    Tooltip = "Choose a config to load",
    Callback = function(value)
        if applyingConfig or value == S.CurrentConfig then return end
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
        S.CurrentConfig = name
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
        if S.CurrentConfig == "Default" then
            Library:Notify("Cannot delete default config!", 3)
            return
        end

        Configs[S.CurrentConfig] = nil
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

ThemeManager:SetFolder("MissionHunterESP")
SaveManager:SetFolder("MissionHunterESP")

ThemeManager:ApplyToTab(Tabs.Theme)
SaveManager:BuildConfigSection(Tabs.Config)

if SaveManager.LoadAutoloadConfig then
    SaveManager:LoadAutoloadConfig()
end

-- ==================== AUTOFARM TAB ====================
local AFGroup = Tabs.Autofarm:AddLeftGroupbox("KeepBarOverLine (Universal)")

AFGroup:AddToggle("PayloadFarm", {
    Text    = "Auto Minigame (Keep Bar on Line)",
    Default = Config.PayloadFarm,
    Tooltip = "Watches KeepBarOverLine UI; holds/releases LMB via VIM to keep the bar over the white marker",
    Callback = function(v)
        Config.PayloadFarm = v
        QueueSave()
    end,
})

AFGroup:AddToggle("GourdFarm", {
    Text = "Auto Gourd Training",
    Default = Config.GourdFarm,
    Tooltip = "Presses directional gourd prompts and completes the W mash phase",
    Callback = function(v)
        Config.GourdFarm = v
        QueueSave()
    end,
})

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

        local barPos    = bar.Position.X.Scale
        local markerPos = marker.Position.X.Scale
        local now = os.clock()
        if lastBarCenter and lastSample then
            local dt = math.clamp(now - lastSample, 1 / 240, 0.10)
            local instantVelocity = (barPos - lastBarCenter) / dt
            barVelocity = barVelocity * 0.65 + instantVelocity * 0.35
        end
        lastBarCenter, lastSample = barPos, now
        local lookAhead = math.clamp(0.055 + math.abs(barVelocity) * 0.012, 0.055, 0.16)
        local predictedPos = math.clamp(barPos + barVelocity * lookAhead, 0, 1)
        local barLeft   = predictedPos - barSize / 2
        local barRight  = predictedPos + barSize / 2
        local markerLeft  = markerPos - marker.Size.X.Scale / 2
        local markerRight = markerPos + marker.Size.X.Scale / 2
        local margin = math.min(0.01, marker.Size.X.Scale * 0.12)

        local shouldHold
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
        if processed or chaseBusy or input.KeyCode ~= Enum.KeyCode.Z then return end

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

-- ==================== CLEANUP ====================
Library:OnUnload(function()
    -- 1. save state
    pcall(SaveOverrides)
    pcall(SaveConfigs)

    -- 2. disconnect every tracked connection
    --    (handles RBXScriptConnection and custom {Disconnect=fn} tables from parry)
    for _, c in ipairs(Connections) do
        if type(c) == "table" then
            pcall(c.Disconnect, c)
        else
            pcall(function() c:Disconnect() end)
        end
    end
    table.clear(Connections)

    -- 3. destroy extra GUIs
    pcall(function() TableGui:Destroy() end)

    -- 4. restore walkspeed
    pcall(StopWalkspeed, true)

    -- 5. clear all ESP billboards
    pcall(ClearESP)

    pcall(function()
        if S.SetFullbright then S.SetFullbright(false) end
    end)

    -- 6. wipe shared global — re-injection starts completely fresh
    getgenv().__DH = nil
end)

print("=== Jitler Hub ESP Loaded ===")
print("- Players: HP / Lifeforce / Posture bars")
print("- NPCs: green HP bar (no name)")
print("- Walkspeed multiplier (no compounding)")
print("- Auto Parry / Dodge + Parry Table (F7), Teleport, Advanced Join, Server Browser")
