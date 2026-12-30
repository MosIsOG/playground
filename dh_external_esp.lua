-- Start external_esp.py first. F6 toggles this external ESP.
-- End this bridge with getgenv().__DHExternalESPStop().
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local Input = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local env = getgenv()
if env.__DHExternalESPStop then env.__DHExternalESPStop() end
local synAPI = env["syn"]
local sendRequest = request or http_request or (synAPI and synAPI.request)
assert(sendRequest and readfile, "External ESP requires executor HTTP requests and readfile")
local connection = HttpService:JSONDecode(readfile("MissionHunterESP/external_esp_connection.json"))
assert(connection.url:match("^http://127%.0%.0%.1:%d+/snapshot$"), "Expected localhost renderer URL")
local camera = workspace.CurrentCamera
assert(camera, "External ESP requires a camera")
local response = sendRequest({
    Url = connection.url, Method = "POST",
    Headers = {["Content-Type"]="application/json", Authorization="Bearer " .. connection.token},
    Body = HttpService:JSONEncode({
        width=camera.ViewportSize.X, height=camera.ViewportSize.Y,
        pid=tonumber(env.__DHExternalESPPid) or 0, entities={},
    }),
})
assert(response and tonumber(response.StatusCode) == 204, "Renderer unavailable or token expired")
local enabled, running = true, true
local options = {
    MaxDistance = 1500, ShowNPCs = true, ESPThroughWalls = false, YOffset = 60,
}
local slayerRanks = {
    Mizunoto=true, Mizunoe=true, Kanoto=true, Kanoe=true, Tsuchinoto=true,
    Tsuchinoe=true, Hinoto=true, Hinoe=true, Kinoto=true, Kinoe=true,
}
-- Apply the active main-script profile when available.
pcall(function()
    local saved = HttpService:JSONDecode(readfile("MissionHunterESP/configs.json"))
    local profile = saved.Configs[saved.CurrentConfig or "Default"] or {}
    for key in pairs(options) do
        if type(profile[key]) == type(options[key]) then options[key] = profile[key] end
    end
end)
local hotkey = Input.InputBegan:Connect(function(input, processed)
    if env.__DH and env.__DH.ExternalOnly then return end
    if not processed and not Input:GetFocusedTextBox() and input.KeyCode == Enum.KeyCode.F6 then
        local main = env.__DH
        if main and main.SetOverlayESP and main.Toggles.OverlayESP then
            main.Toggles.OverlayESP:SetValue(false)
            return
        end
        enabled = not enabled
        print("[External ESP] " .. (enabled and "ON" or "OFF"))
    end
end)
env.__DHExternalESPStop = function()
    running, enabled = false, false
    hotkey:Disconnect()
end

-- Optional PID restriction for users with multiple Roblox clients.
-- With zero, the renderer follows the foreground Roblox window.
local pid = tonumber(env.__DHExternalESPPid) or 0
local sendInterval = 1 / 60
local visibility = setmetatable({}, {__mode = "k"})
local function readStat(model, container, name)
    local stat = model:FindFirstChild(name) or container:FindFirstChild(name)
    if not stat or not (stat:IsA("NumberValue") or stat:IsA("IntValue")
        or stat:IsA("DoubleConstrainedValue") or stat:IsA("IntConstrainedValue")) then return nil end
    local minimum, maximum = stat:GetAttribute("MinValue"), stat:GetAttribute("MaxValue")
    if stat:IsA("DoubleConstrainedValue") or stat:IsA("IntConstrainedValue") then
        minimum, maximum = minimum or stat.MinValue, maximum or stat.MaxValue
    end
    return {value = stat.Value, min = minimum or 0, max = maximum or 100}
end
local function readPlayerStats(model, container)
    local stats = {
        LF = readStat(model, container, "Lifeforce"),
        PT = readStat(model, container, "Posture"),
    }
    return next(stats) and stats or nil
end

task.spawn(function()
    while running do
        local frameStarted = os.clock()
        local camera = workspace.CurrentCamera
        local character = player.Character
        local live = workspace:FindFirstChild("Live")
        local entities = {}
        local config = env.__DH and env.__DH.Config or options
        local viewport = camera and camera.ViewportSize
        local externalOnly = env.__DH and env.__DH.ExternalOnly
        if enabled and (externalOnly or config.Enabled ~= false) and camera and character and live then
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = {character, camera}
            params.IgnoreWater = true
            for _, child in ipairs(live:GetChildren()) do
                local model = child:IsA("Model") and child or child:FindFirstChildWhichIsA("Model")
                if model and model ~= character then
                    local head = model:FindFirstChild("Head")
                    local humanoid = model:FindFirstChildOfClass("Humanoid")
                    local other = Players:GetPlayerFromCharacter(model)
                    if head and humanoid and humanoid.Health > 0 and (other or config.ShowNPCs) then
                        local point, onScreen = camera:WorldToViewportPoint(head.Position)
                        local direction = head.Position - camera.CFrame.Position
                        if onScreen and point.Z > 0 and direction.Magnitude <= config.MaxDistance then
                            local visible = true
                            if not config.ESPThroughWalls then
                                local cached = visibility[model]
                                if not cached or cached.camera ~= camera or cached.character ~= character
                                    or frameStarted >= cached.expires then
                                    local hit = workspace:Raycast(camera.CFrame.Position, direction, params)
                                    cached = {visible = not hit or hit.Instance:IsDescendantOf(model),
                                        expires = frameStarted + 0.075, camera = camera, character = character}
                                    visibility[model] = cached
                                end
                                visible = cached.visible
                            end
                            if visible then
                                local team = other and (slayerRanks[other:GetAttribute("RankLadderName")] and "Slayer" or "Demon") or "NPC"
                                table.insert(entities, {
                                    id = model.Name,
                                    name = other and other.DisplayName or model.Name, team = team,
                                    x = point.X, y = point.Y - config.YOffset,
                                    hp = humanoid.Health, maxHP = humanoid.MaxHealth,
                                    stats = other and readPlayerStats(model, child) or nil,
                                })
                            end
                        end
                    end
                end
            end
        end
        if viewport and viewport.X > 0 and viewport.Y > 0 then
            local sent, response = pcall(sendRequest, {
                Url = connection.url, Method = "POST",
                Headers = {["Content-Type"]="application/json", Authorization="Bearer " .. connection.token},
                Body = HttpService:JSONEncode({
                    width=viewport.X, height=viewport.Y, pid=tonumber(pid), entities=entities,
                    style={
                        showNames=config.ShowNames ~= false, showBars=config.ShowBars ~= false,
                        showValues=config.ShowValues ~= false, barWidth=config.BarWidth or 160,
                        barHeight=config.BarHeight or 7, textSize=config.TextSize or 14,
                    },
                }),
            })
            local main = env.__DH
            local connected = sent and response and tonumber(response.StatusCode) == 204
            if main and main.SetRendererConnected then main.SetRendererConnected(connected == true) end
            if not connected then
                pcall(function()
                    local updated = HttpService:JSONDecode(readfile("MissionHunterESP/external_esp_connection.json"))
                    if updated.url:match("^http://127%.0%.0%.1:%d+/snapshot$") then connection = updated end
                end)
                task.wait(0.5)
            end
        end
        -- Include HTTP time in the frame budget. Never queue overlapping requests.
        repeat RunService.Heartbeat:Wait() until not running or os.clock() - frameStarted >= sendInterval
    end
end)
