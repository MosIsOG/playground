-- Crow Dispatch Speed Boost
-- Paste this into your executor WHILE the crow mission is active.
-- Hooks into RenderStepped AFTER the game's flight loop so our position
-- stacks on top of the crow's natural movement, then re-sends the position
-- to the server via the same CrowMissionEvent the game uses.

local RunService = game:GetService("RunService")
local RS         = game:GetService("ReplicatedStorage")

-- ── CONFIG ──────────────────────────────────────────────────────────────────
local EXTRA_SPEED = 60   -- extra studs/second forward (tune up/down freely)
-- ────────────────────────────────────────────────────────────────────────────

local CrowMissionEvent = RS.EVENTS:FindFirstChild("CrowMissionEvent")
if not CrowMissionEvent then
    warn("[CrowBoost] CrowMissionEvent not found — are you in a crow mission?")
    return
end

local conn
conn = RunService.RenderStepped:Connect(function(dt)
    local thrown = workspace:FindFirstChild("Thrown")
    if not thrown then return end

    local crow = thrown:FindFirstChild("CrowMission_ActiveCrow")
    if not crow or not crow.PrimaryPart then return end

    local pp = crow.PrimaryPart

    -- The game's flight loop already ran this frame (it connected earlier).
    -- We now push the crow further in the direction it's already facing.
    local fwd    = pp.CFrame.LookVector
    local nudge  = fwd * (EXTRA_SPEED * dt)
    local newCF  = pp.CFrame + nudge

    pp.CFrame = newCF

    -- Tell the server about the boosted position (same call the game uses).
    pcall(CrowMissionEvent.FireServer, CrowMissionEvent, "crowPosition", newCF.Position)
end)

-- Auto-stop when the mission ends (crow removed from Thrown)
local removeConn
local thrown = workspace:FindFirstChild("Thrown")
if thrown then
    removeConn = thrown.ChildRemoved:Connect(function(child)
        if child.Name == "CrowMission_ActiveCrow" then
            conn:Disconnect()
            removeConn:Disconnect()
            print("[CrowBoost] Mission ended — boost stopped.")
        end
    end)
end

print(string.format("[CrowBoost] Active — +%.0f studs/s. Set _G.CrowBoostStop = true to stop early.", EXTRA_SPEED))

-- Manual stop: set _G.CrowBoostStop = true in the console
task.spawn(function()
    while conn.Connected do
        task.wait(1)
        if _G.CrowBoostStop then
            conn:Disconnect()
            if removeConn then pcall(function() removeConn:Disconnect() end) end
            print("[CrowBoost] Stopped manually.")
            _G.CrowBoostStop = false
            break
        end
    end
end)
