-- dh_event_detector.lua
-- Standalone event-server detector.  This is intentionally separate from the
-- DH modules until the event markers are confirmed across all event types.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local FLAG_FILE = "dh_event_" .. LocalPlayer.Name .. ".txt"
local POLL_SECONDS = 1

local function writeState(inEvent)
    local value = inEvent and ("in_event:" .. os.time()) or ""
    local ok, err = pcall(writefile, FLAG_FILE, value)
    if not ok then
        warn("[EventDetector] writefile failed:", tostring(err))
    end
end

local function attr(name)
    return Workspace:GetAttribute(name)
end

local function isEventServer()
    -- ActiveEvent is the primary marker observed in the live non-Gauntlet
    -- event server.  EventSignup covers SECURE-style events, while
    -- ScheduledEvent is a useful fallback for event instances that have not
    -- replicated ActiveEvent yet.
    local active = attr("ActiveEvent") == true
    local secure = tostring(attr("EventSignup") or ""):upper() == "SECURE"
    local scheduled = type(attr("ScheduledEvent")) == "string"
        and attr("ScheduledEvent") ~= ""
    local reserved = attr("isReserved") == true

    return reserved and (active or secure or scheduled), active, secure, scheduled
end

local lastState
local function update()
    local event, active, secure, scheduled = isEventServer()
    if event == lastState then return end
    lastState = event

    writeState(event)
    print(string.format(
        "[EventDetector] %s | ActiveEvent=%s EventSignup=%s ScheduledEvent=%s isReserved=%s",
        event and "EVENT SERVER" or "NORMAL SERVER",
        tostring(active), tostring(secure), tostring(scheduled), tostring(attr("isReserved"))
    ))
end

print("[EventDetector] started for " .. LocalPlayer.Name .. " | PlaceId=" .. tostring(game.PlaceId))
update()

for _, name in ipairs({ "ActiveEvent", "EventSignup", "ScheduledEvent", "isReserved" }) do
    Workspace:GetAttributeChangedSignal(name):Connect(update)
end

task.spawn(function()
    while true do
        task.wait(POLL_SECONDS)
        update()
    end
end)

