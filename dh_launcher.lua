-- Jitler Hub ESP — Launcher
-- Paste only this into your executor. Parts load from GitHub.
local env = getgenv()
if env.__DH and env.__DH.Library then pcall(function() env.__DH.Library:Unload() end) end
if env.__DHExternalESPStop then env.__DHExternalESPStop() end
env.__DH = {}
local base = "https://raw.githubusercontent.com/MosIsOG/playground/main/"
local function L(f)
    local okFetch, src = pcall(game.HttpGet, game, base .. f)
    if not okFetch then return false, tostring(src) end
    -- Strip UTF-8 BOM (EF BB BF) if present — prevents "got Unicode U+FEFF" parse errors
    if src:sub(1, 3) == "\239\187\191" then src = src:sub(4) end
    local fn, compErr = loadstring(src, f)
    if not fn then return false, tostring(compErr) end
    local ok, runErr = pcall(fn)
    return ok, runErr
end
for _, file in ipairs({"dh_1_core.lua", "dh_2_parry.lua", "dh_3_ui.lua"}) do
    local ok, err = L(file)
    if not ok then warn("[DH] " .. file .. ": " .. tostring(err)) return end
end

local S = env.__DH
local loading = false
S.SetOverlayESP = function(wanted)
    if not wanted then
        if env.__DHExternalESPStop then env.__DHExternalESPStop() end
        return
    end
    if loading then return end
    loading = true
    task.spawn(function()
        local ok, err = L("dh_external_esp.lua")
        loading = false
        if S.OverlayUnloaded or not S.Config.OverlayESP then
            if env.__DHExternalESPStop then env.__DHExternalESPStop() end
            return
        end
        if not ok then
            S.Toggles.OverlayESP:SetValue(false)
            S.Library:Notify("External ESP could not start. Run external_esp.py first.", 6)
            warn("[DH] External ESP: " .. tostring(err))
        end
    end)
end
if S.Config.OverlayESP then S.SetOverlayESP(true) end
