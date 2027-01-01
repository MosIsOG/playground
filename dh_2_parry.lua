-- dh_2_parry.lua
local S=getgenv().__DH
local Config=S.Config; local ConfigFolder=S.ConfigFolder; local HttpService=S.HttpService
local ReplicatedStorage=S.ReplicatedStorage; local VirtualInputManager=S.VirtualInputManager
local RunService=S.RunService; local Workspace=S.Workspace; local LocalPlayer=S.LocalPlayer
local Players=S.Players; local Connections=S.Connections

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
    ["Muzan BDA"] = { delay = 0.3, anims = {
        ["Swing 1"] = 80171917152178,
        ["Swing 2"] = 85878027087029,
        ["Swing 3"] = 85882075992564,
        ["MuzanTentacleM1"] = 119590689966678,
    } },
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
        ["Charged Strike"]           = 78276636693839,
        ["LateralWheel"]             = 93502856786121,
        ["Crosscut"]                 = 105864439668467,
        ["Right Blade Sweep"]        = 83477095064393,
        ["Dashing Vertical Strike"]  = 139566551106205,
        ["Shifting Thrust"]          = 111262299858742,
        ["Thrust"]                   = 119743876975903,
        ["Dashing Strike"]           = 112945367118544,
        ["Vertical Slash"]           = 104594614993155,
        ["Dashing Draw"]             = 116351523989705,
        ["Razor Slash"]              = 129979814269477,
        ["Bisection"]                = 94875958382680,
        ["Right Ascending Slash"]    = 118458817131541,
        ["Wheelcut"]                 = 102688228343773,
        ["Left Blade Sweep"]         = 123489467717732,
        ["Fancy Draw"]               = 97663328200199,
        ["Whirling Rising Slash"]    = 139827274631896,
        ["Surface Slash"]            = 80812885747182,
        ["360 Slash"]                = 138006268699237,
        ["Horizontal Cut"]           = 127889462510427,
        ["Rising Vertical Slash"]    = 109723145745607,
        ["Blade Screen"]             = 132752614630493,
        ["Cleave"]                   = 92533536977293,
        ["Reverse Deflecting Slash"] = 105055975605365,
        ["Leap Cut"]                 = 128496462597825,
        ["Left Ascending Slash"]     = 72642790606502 } },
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

-- Effect-based entries (workspace.Thrown watchers) — editable in the ParryTable UI
-- like any animation entry. Registered here so LoadOverrides() can apply saved tweaks.
RegisterAnim("Effect", "Puppet",      "effect:Puppet",    0, 7,  "parry")
RegisterAnim("Effect", "Temari Ball", "effect:TemariBall", 0, 7,  "parry")
RegisterAnim("Projectile", "Temari Projectiles", "projectile:Temari", 0, 7, "parry")
RegisterAnim("Effect", "WindBDA",     "effect:WindBDA",    0, 250, "dodge")

-- Tool-based moves.  These skills are removed from the attacker's Backpack
-- when cast, then recreated with a Cooldown child.  The removal is the cast
-- signal, so these deliberately respond immediately (no animation delay).
-- They are normal ParryData entries, which means the Parry Table can change
-- enabled/action/cooldown settings without changing the watcher below.
RegisterAnim("Tool", "Pillar Smash", "tool:Pillar Smash", 0, nil, "dodge")
RegisterAnim("Tool", "Summon Door",  "tool:Summon Door",  0, nil, "dodge")

-- Biwa Door animations are stored outside Assets.Animations.Skills.
for _, move in ipairs({
    { "Biwa Door Open",     139809163081397, 15711239214, 70419109278484 },
    { "Biwa Door Open New", 137312607338749, 93113653755046, 110501018067237 },
}) do
    for index = 2, #move do
        local id = tostring(move[index])
        if not ParryData[id] then
            RegisterAnim("Tool", move[1] .. " " .. (index - 1), id, 0, nil, "dodge")
        end
    end
end

-- SkillTree moves that are not all exposed as named Animation instances.
-- Blood Barrage has a dedicated animation plus two replicated variants;
-- Kick Course and Blood Grab are also registered by track name below.
RegisterAnim("Skills", "Blood Barrage",       74209773625238, 0.28)
RegisterAnim("Skills", "Blood Barrage Variant 1", 122649715590125, 0.28)
RegisterAnim("Skills", "Blood Barrage Variant 2", 108444615887358, 0.28)
RegisterAnim("Skills", "Kick Course",  "track:Kick Course",  0.20)
RegisterAnim("Skills", "Blood Grab",   "track:Blood Grab",   0.28)
RegisterAnim("Skills", "Blood Barrage Track", "track:Blood Barrage", 0.28)
ParryData["track:Kick Course"].multiHit = true
ParryData["track:Kick Course"].hitInterval = 0.18

-- Kick Course plays three separate attack tracks. Register their numeric IDs
-- before the general Skills scan so every kick uses the requested table delay.
-- Each track receives one timed response; there is no artificial flurry loop
-- on these individual sweeps.
RegisterAnim("Kick Course", "Sweep 1", 105194802958536, 0.20)
RegisterAnim("Kick Course", "Sweep 2", 137833605474742, 0.20)
RegisterAnim("Kick Course", "Sweep 3", 113266577472054, 0.20)

-- Register the remaining skill animations without duplicating any existing
-- numeric entry.  A skill folder also contains setup, victim, idle, and
-- reload animations; those are excluded because they are not incoming hits.
local SkillAnimationExclusions = {
    "idle", "victim", "startup", "start", "reload", "loop", "pose",
    "grabbed", "enemy", "running", "roar", "counter",
}
local function IsExcludedSkillAnimation(name)
    local lower = name:lower()
    for _, word in ipairs(SkillAnimationExclusions) do
        if lower:find(word, 1, true) then return true end
    end
    return false
end

local skillAnimations = ReplicatedStorage:FindFirstChild("Assets")
    and ReplicatedStorage.Assets:FindFirstChild("Animations")
    and ReplicatedStorage.Assets.Animations:FindFirstChild("Skills")
if skillAnimations then
    for _, animation in ipairs(skillAnimations:GetChildren()) do
        if animation:IsA("Animation") and not IsExcludedSkillAnimation(animation.Name) then
            local id = tostring(animation.AnimationId):match("%d+$")
            if id and not ParryData[id] then
                local entry = RegisterAnim("SkillAnimation", animation.Name, id, 0.3)
                local lower = animation.Name:lower()
                if lower:find("barrage", 1, true) or lower:find("course", 1, true)
                    or lower:find("combo", 1, true) or lower:find("flurry", 1, true) then
                    entry.multiHit = true
                    entry.hitInterval = 0.18
                end
            end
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
        or d.rangeOverride ~= nil
        or d.action ~= f.action
        or d.trigger ~= f.trigger
        or math.abs(d.delay - f.delay) > 1e-4
        or math.abs(d.distance - f.distance) > 1e-4
end

local function Snapshot(d)
    return {
        enabled = d.enabled, action = d.action, delay = d.delay,
        trigger = d.trigger, distance = d.distance, rangeOverride = d.rangeOverride,
    }
end

local function ApplyOverride(d, ov)
    local range = tonumber(ov.rangeOverride)
    if range and range > 0 and range < math.huge then d.rangeOverride = range end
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
    d.rangeOverride = nil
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
local RecentCandidates = setmetatable({}, { __mode = "k" }) -- [model] = {[id] = time}
local UnknownSeen, UnknownLog = {}, {}
local LastParry = 0
local LastDodge = 0
local ApAlive = true
local PingEwma = nil
local PendingParries = {}
local AdaptiveStep = 0.02
local AdaptiveMin = 0.03
local AdaptiveMax = 1.5

-- args for the Block remote (check with the BlockSpy script if parries don't register)
local PressArgs = { true }
local ReleaseArgs = { false }
local BlockRemote

local function dbg(...)
    if Config.ParryDebug then print("[AutoParry]", ...) end
end

-- Player:GetNetworkPing() is the current round-trip latency in seconds.
-- Smooth it so one bad sample cannot move a parry by a whole frame.
local function GetPingCompMs()
    local ok, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
    if ok and type(ping) == "number" and ping >= 0 then
        PingEwma = PingEwma and (PingEwma * 0.85 + ping * 0.15) or ping
    end
    if Config.AutoPingCompensation == false then
        return tonumber(Config.PingComp) or 0
    end
    local estimated = (PingEwma or 0) * 500 -- half of RTT, in milliseconds
    return math.clamp(estimated + (tonumber(Config.PingComp) or 0), 0, 250)
end

-- Prefer an explicit impact keyframe when the animation provides one.  Older
-- moves do not expose markers, so the editable Parry Table delay remains the
-- fallback and nothing breaks when a keyframe lookup fails.
local ImpactKeyframes = { "Hit", "Damage", "Impact", "Strike", "Parry" }
local function ResolveImpactTime(track, data)
    for _, name in ipairs(ImpactKeyframes) do
        local ok, t = pcall(track.GetTimeOfKeyframe, track, name)
        if ok and type(t) == "number" and t > 0 then
            return t
        end
    end
    return data.delay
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

local SlayerRanks = {
    Mizunoto = true, Mizunoe = true, Kanoto = true, Kanoe = true,
    Tsuchinoto = true, Tsuchinoe = true, Hinoto = true, Hinoe = true,
    Kinoto = true, Kinoe = true,
}

local function IsDemonPlayer(player)
    if not player then return false end
    return not SlayerRanks[tostring(player:GetAttribute("RankLadderName") or "")]
end

local function IsOppositeTeam(model)
    if not Config.OppositeTeamParry then return true end
    local other = Players:GetPlayerFromCharacter(model)
    if not other then return false end
    return IsDemonPlayer(other) ~= IsDemonPlayer(LocalPlayer)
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

-- Verified via OpenDex: EffectRunner.Once({ Timeout = 0.5 }) in Parry Effect module.
-- The game keeps parry state active for 0.5 s — use that as the recovery window.
local PARRY_RECOVERY = 0.5

-- picks parry or dodge and applies the cooldown.
-- If a parry was just attempted and another attack lands within the recovery window
-- (failed-parry recovery), we dodge instead of doing nothing.
local function Respond(data)
    local now = os.clock()
    if data.action == "dodge" then
        if now - LastDodge < Config.ParryCooldown then return end
        LastDodge = now
        DoDodge()
    else
        local sinceLast = now - LastParry
        -- Only enter dodge-fallback if the feature is enabled
        if Config.PostParryDodge and sinceLast < PARRY_RECOVERY then
            -- Still in post-parry window: parry is unavailable, dodge as fallback
            if now - LastDodge < Config.ParryCooldown then return end
            LastDodge = now
            dbg("post-parry dodge fallback (", string.format("%.2f", sinceLast), "s since last parry)")
            DoDodge()
            return
        end
        LastParry = now
        if Config.AutoTuneParry ~= false and tostring(data.id or ""):match("^%d+$") then
            PendingParries[data.id] = { at = now, data = data }
        end
        DoParry()
    end
end

local function AdaptFailedParry()
    if Config.AutoTuneParry == false then return end
    local now = os.clock()
    local best
    for id, pending in pairs(PendingParries) do
        local age = now - pending.at
        if age > 0.8 then
            PendingParries[id] = nil
        elseif not best or pending.at > best.at then
            best = pending
        end
    end
    if not best then return end

    -- Damage after our press means we parried too early: move the target
    -- timing later. Damage just before the press means it was too late.
    local offset = now - best.at
    local adjustment
    if offset > 0.08 then
        adjustment = AdaptiveStep
    elseif offset < -0.04 then
        adjustment = -AdaptiveStep
    else
        return
    end

    local data = best.data
    local old = data.delay
    data.delay = math.clamp(old + adjustment, AdaptiveMin, AdaptiveMax)
    Touch(data)
    PendingParries[data.id] = nil
    dbg("adaptive timing:", data.style, data.name,
        string.format("%.3f -> %.3f", old, data.delay),
        adjustment > 0 and "later" or "earlier")
end

-- TRIGGER: wait for the delay, watch every frame for a feint
local function HandleSwing(track, model, data)
    if not track.IsPlaying then return end

    local dist = Distance(model)
    if not dist or dist > (data.rangeOverride or Config.ParryRange) then return end
    if Config.FacingCheck and not IsFacingMe(model) then return end

    local speed = math.max(track.Speed, 0.05)
    local impactTime = ResolveImpactTime(track, data)
    local untilParry = (impactTime - track.TimePosition) / speed
    if untilParry < -0.15 then return end -- already past the window
    untilParry = math.max(untilParry - GetPingCompMs() / 1000, 0)

    local fireAt = os.clock() + untilParry
    -- Once this close to impact, always commit. Animation blending/stopping
    -- during the final window is too ambiguous to call a feint safely.
    local commitAt = fireAt - math.min(0.12, untilParry * 0.5)
    local feinted = false

    -- check every frame so a feint is caught the moment it starts
    while os.clock() < fireAt do
        if not ApAlive or not Config.AutoParry or not Config.Enabled then return end
        if not track.IsPlaying then
            if os.clock() >= commitAt then
                break
            end
            -- A normal attack ending is not a feint. Only treat an early
            -- stop as a feint; finished tracks commonly blend their weight
            -- out on the same frame as the hit window.
            local nearNaturalEnd = track.Length > 0
                and track.TimePosition >= track.Length - 0.08
            if nearNaturalEnd then return end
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
    if not d or d > (data.rangeOverride or Config.ParryRange) then return end

    dbg("respond:", data.style, data.name, data.action, string.format("%.1f studs", d))
    Respond(data)
end

-- Kick Course is a flurry rather than a single hit. After the first timed
-- response, keep responding while the same attack track is active so each
-- hit gets a chance to be blocked. The interval is intentionally editable on
-- the entry and is bounded to avoid a runaway loop on malformed tracks.
local function HandleMultiHit(track, model, data)
    HandleSwing(track, model, data)
    -- Speed Up changes AnimationTrack.Speed; shorten the repeat interval by
    -- the same factor so faster Kick Course variants are not under-parried.
    local interval = math.max(0.05, (tonumber(data.hitInterval) or 0.18)
        / math.max(track.Speed, 0.05))
    local deadline = os.clock() + 2.5
    while ApAlive and track.IsPlaying and os.clock() < deadline do
        if not Config.AutoParry or not Config.Enabled then return end
        if not model.Parent or not IsAlive(model) then return end
        local dist = Distance(model)
        if dist and dist <= (data.rangeOverride or Config.ParryRange)
            and (not Config.FacingCheck or IsFacingMe(model)) then
            Respond(data)
        end
        task.wait(interval)
    end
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
local TemariRangedAnimationIds = {
    ["90012386860338"] = true, -- Play Ball
    ["88592438513905"] = true, -- Sixfold Temari
    ["91385431699352"] = true, -- Temari Barrage
}
for _, animation in pairs(ParryStyles["Hiasobi Temari"].anims) do
    TemariRangedAnimationIds[tostring(type(animation) == "table" and animation.id or animation)] = true
end

local function consider(track, model)
    if Handled[track] then return end
    local anim = track.Animation
    if not anim then return end
    Handled[track] = true

    if model == LocalPlayer.Character then return end
    if Config.ParryPlayersOnly and not Players:GetPlayerFromCharacter(model) then return end
    if not IsOppositeTeam(model) then return end

    local id = tostring(anim.AnimationId):match("%d+$")
    if Config.TemariProjectileParry and TemariRangedAnimationIds[id]
        and (Distance(model) or math.huge) > 5 then return end
    local data = id and ParryData[id]

    -- Some SkillTree moves play embedded/anonymous animations.  Their
    -- AnimationTrack name still carries the move name, so use it only as a
    -- fallback when the numeric animation lookup misses.
    if not data then
        local trackName = tostring(track.Name):lower()
        if trackName:find("kick course", 1, true) then
            data = ParryData["track:Kick Course"]
        elseif trackName:find("blood grab", 1, true) then
            data = ParryData["track:Blood Grab"]
        elseif trackName:find("blood barrage", 1, true) then
            data = ParryData["track:Blood Barrage"]
        end
    end

    if data then
        -- AnimationPlayed and the polling fallback can observe equivalent
        -- tracks in the same frame. Suppress only near-identical candidates;
        -- later legitimate combo swings remain eligible.
        local recent = RecentCandidates[model]
        if not recent then
            recent = {}
            RecentCandidates[model] = recent
        end
        local now = os.clock()
        if id and recent[id] and now - recent[id] < 0.10 then return end
        if id then recent[id] = now end
        if data.enabled and Config.AutoParry and Config.Enabled then
            -- read trigger at the moment the animation starts so edits apply live
            local handler = data.trigger == "distance" and HandleProximity
                or (data.multiHit and HandleMultiHit or HandleSwing)
            task.spawn(handler, track, model, data)
        end
    elseif id and Config.ParryDebug and not UnknownSeen[id] then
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

-- The game exposes a local confirmation event when a block actually parries.
-- Use it to clear the recovery gate immediately instead of waiting for an
-- effect clone (which can be delayed or absent on low-detail clients).
task.spawn(function()
    local live = Workspace:WaitForChild("Live", 30)
    local model = live and live:WaitForChild(LocalPlayer.Name, 10)
    local events = model and model:FindFirstChild("CustomEvents")
    local parried = events and events:FindFirstChild("Parried")
    if not (parried and parried:IsA("BindableEvent")) then return end

    table.insert(ApConns, parried.Event:Connect(function()
        LastParry = 0
        LastDodge = 0
        for id in pairs(PendingParries) do PendingParries[id] = nil end
        dbg("parry confirmed by CustomEvents.Parried")
    end))

    local damaged = events:FindFirstChild("Damaged")
    if damaged and damaged:IsA("BindableEvent") then
        table.insert(ApConns, damaged.Event:Connect(function()
            AdaptFailedParry()
        end))
    end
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

-- ==================== EFFECT-BASED DETECTION (workspace.Thrown watchers) ====================
-- These moves have no detectable cast animation. Each entry maps to a ParryData entry
-- (registered above) so delay/action/distance are all editable in the Parry Table UI.

local EffectTriggers = {
    {
        id     = "effect:Puppet",
        -- Puppet clones Start2/Shoot/Start/shootBeams from RS into workspace.Thrown.
        detect = function(child)
            if not child:IsA("BasePart") then return false end
            return child.Name == "Start2" or child.Name == "Shoot"
                or child.Name == "Start"  or child.Name == "shootBeams"
        end,
    },
}

task.spawn(function()
    local Thrown = Workspace:WaitForChild("Thrown", 30)
    if not Thrown or not ApAlive then  -- bail if unloaded during wait
        if not Thrown then warn("[EffectParry] workspace.Thrown not found — effect detection disabled") end
        return
    end

    table.insert(ApConns, Thrown.ChildAdded:Connect(function(child)
        -- Parry success detection: the Parry Effect module clones a BasePart into
        -- workspace.Thrown with WeldConstraint.Part0 == our HumanoidRootPart.
        -- When we see that, the server confirmed our parry landed → reset LastParry
        -- so the next parry is available instantly (no cooldown on successful parries).
        if Config.Enabled and Config.AutoParry then
            task.defer(function()
                if not child.Parent then return end
                if not child:IsA("BasePart") then return end
                local wc = child:FindFirstChildOfClass("WeldConstraint")
                local root = MyRoot()
                if wc and root and wc.Part0 == root then
                    LastParry = 0
                    dbg("parry success confirmed — cooldown reset, re-parry instant")
                    return -- not an incoming attack, skip EffectTriggers
                end
            end)
        end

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
            for _, et in ipairs(EffectTriggers) do
                local d = ParryData[et.id]
                if not d or not d.enabled then continue end
                local threshold = d.dist or Config.EffectRange
                if effectPos and (root.Position - effectPos).Magnitude > threshold then
                    continue
                end
                local ok, matched = pcall(et.detect, child)
                if ok and matched then
                    dbg("effect detected:", d.name, "→", d.action)
                    if et.onMatch then
                        -- custom multi-parry handler (e.g. Ice Buddha waves)
                        et.onMatch(child, d)
                    else
                        if d.delay > 0 then task.wait(d.delay) end
                        if Config.Enabled and Config.EffectParry and ApAlive then
                            Respond({ action = d.action })
                        end
                    end
                    break
                end
            end
        end)
    end))
end)

-- ==================== TOOL MOVE DETECTION ====================
-- A cast removes the skill Tool from the attacker's Backpack.  Do not wait
-- for the replacement Tool: by then the move has already started.  The
-- attacker's character is used as the proximity/facing gate so a distant
-- player's loadout changes cannot trigger a dodge.
local ToolMoveNames = {
    ["Pillar Smash"] = "tool:Pillar Smash",
    ["Summon Door"] = "tool:Summon Door",
}
local WatchedBackpacks = setmetatable({}, { __mode = "k" })

local function WatchBackpack(player, backpack)
    if player == LocalPlayer or not backpack or WatchedBackpacks[backpack] then return end
    WatchedBackpacks[backpack] = true

    table.insert(ApConns, backpack.ChildRemoved:Connect(function(child)
        if not ApAlive or not Config.Enabled or not Config.AutoParry then return end
        if not child:IsA("Tool") then return end

        local id = ToolMoveNames[child.Name]
        local data = id and ParryData[id]
        if not data or not data.enabled then return end

        local model = player.Character
        if not model or not model.Parent or not IsAlive(model) then return end
        local dist = Distance(model)
        if not dist or dist > Config.ParryRange then return end
        if Config.FacingCheck and not IsFacingMe(model) then return end

        dbg("tool move detected:", child.Name, "→", data.action,
            string.format("%.1f studs", dist))
        -- No task.wait here: the removal itself is the earliest cast signal.
        Respond({ action = data.action })
    end))
end

local function WatchPlayer(player)
    if player == LocalPlayer then return end
    local backpack = player:FindFirstChildOfClass("Backpack")
    if backpack then WatchBackpack(player, backpack) end
    table.insert(ApConns, player.ChildAdded:Connect(function(child)
        if child:IsA("Backpack") then WatchBackpack(player, child) end
    end))
end

for _, player in ipairs(Players:GetPlayers()) do WatchPlayer(player) end
table.insert(ApConns, Players.PlayerAdded:Connect(WatchPlayer))

-- ==================== BIWA EFFECT DETECTION ====================
-- These effects are visual-only: DemonDoorSmall_New disables touch/query/
-- collision, while Summon Door emits a Part named Slam under Workspace.
-- ChildAdded is therefore the reliable cast signal.
local SeenBiwaEffects = setmetatable({}, { __mode = "k" })
local function BiwaEffectPosition(object)
    if object:IsA("BasePart") then return object.Position end
    if object:IsA("Model") then
        local part = object.PrimaryPart or object:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position
    end
end

local function TryBiwaEffect(object)
    if not ApAlive or SeenBiwaEffects[object] then return end
    if not Config.Enabled or not Config.AutoParry then return end
    local action
    local isPillar = object.Name == "DemonDoorSmall_New"
        or object:FindFirstChild("Pillar_Visual", true) ~= nil
    local isDoor = object:IsA("BasePart") and object.Name == "Slam"
    local isWind = object.Name == "WindBDA"
        or object:FindFirstChild("WindAOE", true) ~= nil
    if isPillar then action = "tool:Pillar Smash"
    elseif isDoor then action = "tool:Summon Door"
    elseif isWind then action = "effect:WindBDA"
    else return end

    local data = ParryData[action]
    if not data or not data.enabled then return end
    local root = MyRoot()
    local position = BiwaEffectPosition(object)
    local maxRange = tonumber(Config.BiwaEffectRange) or 250
    if root and position and (root.Position - position).Magnitude > maxRange then return end
    SeenBiwaEffects[object] = true
    dbg("Biwa effect detected:", data.name, "->", data.action)
    Respond({ action = data.action })
end

table.insert(ApConns, Workspace.ChildAdded:Connect(function(child)
    task.defer(function() if child.Parent then TryBiwaEffect(child) end end)
end))

task.spawn(function()
    local thrown = Workspace:FindFirstChild("Thrown") or Workspace:WaitForChild("Thrown", 30)
    if not thrown then return end
    table.insert(ApConns, thrown.ChildAdded:Connect(function(child)
        task.defer(function() if child.Parent then TryBiwaEffect(child) end end)
    end))
end)

-- ==================== PLAYER TEMARI PROJECTILES ====================
-- clientProjectile is a lagged visual copy, deliberately excluded.
-- BallNew and TemariSpikeVolley are moved by scripts/tweens, so estimate
-- velocity from successive positions instead of AssemblyLinearVelocity.
local function TemariArrival(relative, velocity, radius)
    local speedSquared = velocity:Dot(velocity)
    local approach = -relative:Dot(velocity)
    if speedSquared < 1 or approach <= 0 then return nil end
    local distanceSquared = relative:Dot(relative)
    if distanceSquared <= radius * radius then return 0 end
    local discriminant = approach * approach - speedSquared * (distanceSquared - radius * radius)
    if discriminant < 0 then return nil end
    return (approach - math.sqrt(discriminant)) / speedSquared
end

task.spawn(function()
    local thrown = Workspace:FindFirstChild("Thrown") or Workspace:WaitForChild("Thrown", 30)
    if not thrown or not ApAlive then return end
    local tracked = {}
    local templates = ReplicatedStorage:FindFirstChild("Assets")
    templates = templates and templates:FindFirstChild("LocalEffects")
    templates = templates and templates:FindFirstChild("Hiasobi Temari")
    local ballTemplate = templates and templates:FindFirstChild("BallNew")
    local lastResponse = -math.huge

    local function findOwner(part, infer)
        for _, name in ipairs({"Owner", "Caster", "Character"}) do
            local ref = part:FindFirstChild(name)
            local value = ref and ref:IsA("ObjectValue") and ref.Value
            if value then
                if value:IsA("Player") then return value.Character end
                if value:IsA("Model") then return value end
            end
        end
        -- Only infer at spawn, close to a known Temari user's launch point.
        if infer then
            local best, bestDistance, secondDistance = nil, math.huge, math.huge
            for _, player in ipairs(Players:GetPlayers()) do
                local model = player.Character
                local root = model and ModelRoot(model)
                if root and model:GetAttribute("StyleBDA") == "Hiasobi Temari" then
                    local distance = (root.Position - part.Position).Magnitude
                    if distance < bestDistance then
                        secondDistance, bestDistance, best = bestDistance, distance, model
                    elseif distance < secondDistance then secondDistance = distance end
                end
            end
            if best and bestDistance <= 12 and secondDistance - bestDistance >= 3 then return best end
        end
    end

    local function watch(part, infer)
        if not part:IsA("BasePart") or tracked[part] then return end
        local name = part.Name
        local matches = name == "Play Ball Projectile" or name == "Sixfold Temari Projectile"
            or name == "TemariSpikeVolley"
        if name == "BallNew" and ballTemplate and part:IsA("MeshPart")
            and ballTemplate:IsA("MeshPart") then
            matches = part.MeshId == ballTemplate.MeshId
        end
        if not matches then return end
        tracked[part] = {
            position = part.Position, at = os.clock(), born = os.clock(),
            owner = findOwner(part, infer), fired = false,
        }
    end
    for _, part in ipairs(thrown:GetChildren()) do watch(part, false) end
    table.insert(ApConns, thrown.ChildAdded:Connect(function(part)
        task.defer(function() if ApAlive and part.Parent then watch(part, true) end end)
    end))
    table.insert(ApConns, thrown.ChildRemoved:Connect(function(part) tracked[part] = nil end))
    table.insert(ApConns, RunService.Heartbeat:Connect(function()
        local now = os.clock()
        local root = MyRoot()
        local entry = ParryData["projectile:Temari"]
        local nearest, nearestArrival
        local incoming = {}
        for part, state in pairs(tracked) do
            if not part.Parent or now - state.born > 15 then
                tracked[part] = nil
            else
                local position = part.Position
                local dt = now - state.at
                local step = position - state.position
                state.position, state.at = position, now
                if dt > 0 and dt < 0.15 and root and not state.fired
                    and Config.Enabled and Config.AutoParry and Config.TemariProjectileParry
                    and entry and entry.enabled and IsAlive(LocalPlayer.Character)
                    and not part:GetAttribute("RayHit") and not part:GetAttribute("RayTerminated") then
                    local owner = state.owner
                    local ownerAllowed = owner ~= LocalPlayer.Character
                        and (not Config.OppositeTeamParry or (owner and IsOppositeTeam(owner)))
                    -- A nearby identified caster is handled by the animation path.
                    local closeCaster = owner and (Distance(owner) or math.huge) <= 5
                    if ownerAllowed and not closeCaster and step.Magnitude / dt < 2000 then
                        local radius = math.clamp(tonumber(entry.distance) or 7, 1, 30)
                        local relative = position - root.Position
                        local velocity = step / dt - root.AssemblyLinearVelocity
                        local eta = TemariArrival(relative, velocity, radius)
                        local lead = math.max(0, GetPingCompMs() / 1000 + 0.045 - entry.delay)
                        if eta and eta <= lead and (not nearestArrival or eta < nearestArrival) then
                            nearest, nearestArrival = state, eta
                        end
                        if eta and eta <= lead then table.insert(incoming, state) end
                    end
                end
            end
        end
        -- Group simultaneous balls into one input without queuing delayed tasks.
        if nearest and now - lastResponse >= math.max(0.05, tonumber(Config.ParryCooldown) or 0.1) then
            for _, state in ipairs(incoming) do state.fired = true end
            lastResponse = now
            dbg("Temari incoming:", nearest.owner and nearest.owner.Name or "unknown caster",
                string.format("%.3fs", nearestArrival))
            Respond(entry)
        end
    end))
end)

-- ==================== TEMARI BALL DETECTION ====================
-- workspace.TemariBallArena_Live.EventBall_Live.Ball (MeshPart) moves around the arena.
-- BladeBallTargetUserId attribute tells us who it's targeting.
-- Only parry when it's coming FOR US and within the configured distance.
task.spawn(function()
    local function watchBall(arena)
        local ball = arena:WaitForChild("EventBall_Live", 30)
        if not ball or not ApAlive then return end  -- bail if unloaded during wait
        local ballPart = ball.PrimaryPart
        if not ballPart then return end

        local d = ParryData["effect:TemariBall"]
        local lastFired = 0

        local conn
        conn = RunService.Heartbeat:Connect(function()
            if not Config.Enabled or not Config.EffectParry or not ApAlive then return end
            if not d or not d.enabled then return end
            if not ball.Parent then conn:Disconnect(); return end

            -- only react when the ball is targeting us
            if ball:GetAttribute("BladeBallTargetUserId") ~= LocalPlayer.UserId then return end

            local root = MyRoot()
            if not root then return end

            local threshold = d.dist or 7
            if (root.Position - ballPart.Position).Magnitude > threshold then return end

            local now = os.clock()
            if now - lastFired < Config.ParryCooldown then return end
            lastFired = now

            dbg("Temari Ball in range → " .. d.action)
            if d.delay > 0 then task.wait(d.delay) end
            if Config.Enabled and Config.EffectParry and ApAlive then
                Respond({ action = d.action })
            end
        end)

        table.insert(ApConns, conn)
    end

    local function onChild(child)
        if child.Name == "TemariBallArena_Live" then
            watchBall(child)
        end
    end

    -- catch arena if it already exists
    local existing = Workspace:FindFirstChild("TemariBallArena_Live")
    if existing then
        task.spawn(watchBall, existing)
    end

    table.insert(ApConns, Workspace.ChildAdded:Connect(onChild))
end)

S.ParryData=ParryData; S.ParryStyles=ParryStyles
S.DoParry=DoParry; S.DoDodge=DoDodge; S.GetRemote=GetRemote
S.UnknownLog=UnknownLog; S.RegisterAnim=RegisterAnim
S.Touch=Touch; S.ResetEntry=ResetEntry; S.IsModified=IsModified
S.Overrides=Overrides; S.CustomEntries=CustomEntries
S.QueueOverrideSave=QueueOverrideSave; S.SaveOverrides=SaveOverrides
print('[DH] Parry loaded')
