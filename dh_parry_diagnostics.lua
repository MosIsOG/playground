-- dh_parry_diagnostics.lua
-- Standalone timing/feint logger. It observes only; it does not parry or dodge.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local RANGE = 30
local MAX_TRACK_LOGS = 500
local alive = true
local connections = {}
local tracked = setmetatable({}, { __mode = "k" })
local logCount = 0
local lastFrame = os.clock()

local function log(...)
    logCount += 1
    if logCount <= MAX_TRACK_LOGS then
        print("[ParryDiag]", ...)
    end
end

local function rootOf(model)
    return model and (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart)
end

local function nearby(model)
    local mine = rootOf(LocalPlayer.Character)
    local theirs = rootOf(model)
    return mine and theirs and (mine.Position - theirs.Position).Magnitude <= RANGE
end

local function stateValue(model, name)
    local states = model:FindFirstChild("States")
    local value = states and states:FindFirstChild(name)
    return value and value:IsA("BoolValue") and value.Value
end

local function watchAnimator(animator, model)
    if animator:GetAttribute("ParryDiagWatched") then return end
    animator:SetAttribute("ParryDiagWatched", true)

    table.insert(connections, animator.AnimationPlayed:Connect(function(track)
        if model == LocalPlayer.Character or not nearby(model) then return end
        local animation = track.Animation
        local id = animation and animation.AnimationId or ""
        local started = os.clock()
        tracked[track] = { model = model, started = started, id = id }
        log("START", model.Name, track.Name, id,
            "len", string.format("%.3f", track.Length),
            "speed", string.format("%.3f", track.Speed))

        table.insert(connections, track.Stopped:Connect(function()
            local elapsed = os.clock() - started
            local early = track.Length > 0 and track.TimePosition < track.Length - 0.08
            log(early and "EARLY_STOP" or "STOP", model.Name, track.Name,
                "elapsed", string.format("%.3f", elapsed),
                "pos", string.format("%.3f", track.TimePosition),
                "len", string.format("%.3f", track.Length),
                "speed", string.format("%.3f", track.Speed),
                "early", early)
            tracked[track] = nil
        end))
    end))
end

local function watchModel(model)
    if not model:IsA("Model") then return end
    for _, object in ipairs(model:GetDescendants()) do
        if object:IsA("Animator") then watchAnimator(object, model) end
    end
    table.insert(connections, model.DescendantAdded:Connect(function(object)
        if object:IsA("Animator") then watchAnimator(object, model) end
    end))

    local states = model:FindFirstChild("States")
    if states then
        for _, name in ipairs({ "M1", "Blocking", "Running" }) do
            local value = states:FindFirstChild(name)
            if value and value:IsA("BoolValue") then
                table.insert(connections, value.Changed:Connect(function(nextValue)
                    if nearby(model) then log("STATE", model.Name, name, tostring(nextValue)) end
                end))
            end
        end
    end
end

local live = Workspace:FindFirstChild("Live")
if not live then
    warn("[ParryDiag] workspace.Live not found")
    return
end

for _, model in ipairs(live:GetChildren()) do watchModel(model) end
table.insert(connections, live.ChildAdded:Connect(function(model)
    task.wait(0.1)
    watchModel(model)
end))

table.insert(connections, RunService.Heartbeat:Connect(function()
    local now = os.clock()
    local frame = now - lastFrame
    lastFrame = now
    if frame > 0.05 then
        log("FRAME_STALL", string.format("%.1fms", frame * 1000))
    end
    for track, info in pairs(tracked) do
        if track.IsPlaying and nearby(info.model) then
            local speed = track.Speed
            if speed ~= info.speed then
                log("SPEED_CHANGE", info.model.Name, track.Name,
                    string.format("%.3f -> %.3f", info.speed or 0, speed))
                info.speed = speed
            end
        end
    end
end))

log("started; range", RANGE, "studs")

getgenv().__DH_PARryDiagStop = function()
    alive = false
    for _, connection in ipairs(connections) do pcall(function() connection:Disconnect() end) end
    table.clear(connections)
    print("[ParryDiag] stopped")
end

