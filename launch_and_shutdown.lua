local Players       = game:GetService("Players")
local RS            = game:GetService("ReplicatedStorage")
local HttpService   = game:GetService("HttpService")
local EVENTS        = RS.EVENTS
local LocalPlayer   = Players.LocalPlayer

local BASE_URL  = "http://127.0.0.1:48010"
local FLAG_FILE = "dh_event_" .. LocalPlayer.Name .. ".txt"
local FLAG_TTL  = 7200

local PLACE_MENU     = 11641576792
local PLACE_TOKYO    = 14220581261
local PLACE_GAUNTLET = 99787704841368  -- "Loadable" — Gauntlet / World Event server

local function isNonGauntletEventServer()
    local active = Workspace:GetAttribute("ActiveEvent") == true
    local secure = tostring(Workspace:GetAttribute("EventSignup") or ""):upper() == "SECURE"
    local scheduled = type(Workspace:GetAttribute("ScheduledEvent")) == "string"
        and Workspace:GetAttribute("ScheduledEvent") ~= ""
    local reserved = Workspace:GetAttribute("isReserved") == true
    return reserved and (active or secure or scheduled)
end

local function ping()
    pcall(request, { Url = BASE_URL .. "/ping?account=" .. LocalPlayer.Name, Method = "GET" })
end

-- ── Spam ping immediately regardless of PlaceId so Python watchdog confirms ─
task.spawn(function()
    for _ = 1, 5 do
        ping()
        task.wait(1)
    end
end)

-- ── Anti-AFK — fire jump every 4 minutes to prevent kick ─────────────────
task.spawn(function()
    local VIM = game:GetService("VirtualInputManager")
    while true do
        task.wait(240)
        VIM:SendKeyEvent(true,  Enum.KeyCode.Space, false, game)
        task.wait(0.1)
        VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
    end
end)

-- ── Performance — Wave handles FPS cap, nothing else ─────────────────────
if setfpscap then setfpscap(30) end

-- ── Helpers ───────────────────────────────────────────────────────────────
local function readFlag()
    local ok, v = pcall(readfile, FLAG_FILE)
    if not ok or not v then return "" end
    local state, ts = v:match("^([^:]+):?(%d*)$")
    if state == "in_event" then
        local tsNum = tonumber(ts)
        if not tsNum or os.time() - tsNum > FLAG_TTL then
            pcall(writefile, FLAG_FILE, "")
            return ""
        end
    end
    return state or ""
end

local function writeFlag(v)
    local val = (v == "in_event") and ("in_event:" .. os.time()) or v
    pcall(writefile, FLAG_FILE, val)
end

local function shutdown()
    local ok, resp = pcall(request, {
        Url = BASE_URL .. "/session?account=" .. LocalPlayer.Name,
        Method = "GET"
    })
    if not ok then warn("[shutdown] request error:", tostring(resp)); return end
    print("[shutdown] session status:", resp.StatusCode, resp.Body)
    if resp.StatusCode ~= 200 then warn("[shutdown] no active session"); return end
    local s = HttpService:JSONDecode(resp.Body)
    local r = request({
        Url = BASE_URL .. "/shutdown?token=" .. s.token .. "&account=" .. s.account,
        Method = "GET"
    })
    print("[shutdown]", r.StatusCode, r.Body)
end

-- Joinable if non-nil and not already joining/cancelling
local function tryJoin()
    local action = LocalPlayer:GetAttribute("GauntletAction")
    if not action then return end
    if action:find("Joining", 1, true) then return end
    if action:find("Cancel",  1, true) then return end
    local gq = RS.EVENTS:FindFirstChild("GauntletQueue")
    if not gq then warn("[event] GauntletQueue not found"); return end
    print("[event] auto-joining:", action)
    gq:FireServer("join")
end

-- ── Main ──────────────────────────────────────────────────────────────────
local placeId = game.PlaceId
print("[state] PlaceId:", placeId)

if placeId == PLACE_MENU then
    print("[state] MENU — will auto-launch slot 1")
    writeFlag("")

    task.spawn(function()
        -- Spam pings while in menu so Python watchdog confirms the executor is running.
        -- Stop once we successfully launch into the game.
        local pinging = true
        task.spawn(function()
            while pinging do
                    ping()
                task.wait(2)
            end
        end)

        task.wait(10)
        while true do
            pcall(request, { Url = BASE_URL .. "/ping?account=" .. LocalPlayer.Name, Method = "GET" })
            local ok, result = pcall(function() return EVENTS.Slots:InvokeServer(1) end)            if ok and result then
                pinging = false  -- stop pinging once slot launched
                EVENTS.Menu:FireServer("Play")
                print("[autolaunch] slot 1 launched")
                break
            else
                print("[autolaunch] rejected, retrying...")
                task.wait(10)
            end
        end
    end)

elseif placeId == PLACE_TOKYO then
    -- Wait for the player to be fully loaded in this server before proceeding
    local deadline = tick() + 30
    while not LocalPlayer:GetAttribute("Loaded") and tick() < deadline do
        task.wait(0.5)
    end
    if not LocalPlayer:GetAttribute("Loaded") then
        warn("[state] TOKYO — player never finished loading, skipping")
    else
        print("[state] TOKYO — player loaded")
    end

    if isNonGauntletEventServer() then
        print("[state] TOKYO - non-Gauntlet event server detected")
        writeFlag("in_event")
        pcall(request, { Url = BASE_URL .. "/in_event?account=" .. LocalPlayer.Name, Method = "GET" })
        return
    end

    local flag = readFlag()
    print("[state] TOKYO — flag:", flag)
    writeFlag("")

    if flag == "in_event" then
        task.wait(3)
        if game.PlaceId ~= PLACE_TOKYO then return end
        print("[state] returned from event — shutting down")
        shutdown()
    else
        local minute = tonumber(os.date("%M"))
        if minute ~= nil and minute > 18 then
            print("[state] TOKYO past :18 (" .. minute .. ") — no event window, shutting down")
            shutdown()
        else
            print("[state] fresh Tokyo (minute :" .. tostring(minute) .. ") — setting up automation")

            LocalPlayer:GetAttributeChangedSignal("GauntletAction"):Connect(function()
                local v = tostring(LocalPlayer:GetAttribute("GauntletAction"))
                print("[event] GauntletAction →", v)
                tryJoin()
            end)
            tryJoin()

            workspace:GetAttributeChangedSignal("EventSignup"):Connect(function()
                print("[event] EventSignup →", tostring(workspace:GetAttribute("EventSignup")))
            end)
            workspace:GetAttributeChangedSignal("ActiveGauntlet"):Connect(function()
                print("[gauntlet] ActiveGauntlet →", tostring(workspace:GetAttribute("ActiveGauntlet")))
                tryJoin()
            end)
        end
    end

elseif placeId == PLACE_GAUNTLET then
    -- Tell Python we're in the event so it won't kill us at :18
    pcall(request, { Url = BASE_URL .. "/in_event?account=" .. LocalPlayer.Name, Method = "GET" })
    print("[state] GAUNTLET/EVENT SERVER — writing flag, waiting to return to Tokyo")
    writeFlag("in_event")

else
    -- Any other PlaceId — treat as event server (safe fallback)
    print("[state] UNKNOWN PlaceId=" .. placeId .. " — writing flag")
    writeFlag("in_event")
end
