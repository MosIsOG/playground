-- Jitler Hub ESP — Launcher
-- Paste only this into your executor. Parts load from GitHub.
getgenv().__DH = {}
local base = "https://raw.githubusercontent.com/MosIsOG/playground/main/"
local function L(f)
    local src = game:HttpGet(base .. f)
    -- Strip UTF-8 BOM (EF BB BF) if present — prevents "got Unicode U+FEFF" parse errors
    if src:sub(1, 3) == "\239\187\191" then src = src:sub(4) end
    local fn, compErr = loadstring(src, f)
    if not fn then warn("[DH] " .. f .. " compile: " .. tostring(compErr)); return end
    local ok, runErr = pcall(fn)
    if not ok then warn("[DH] " .. f .. " runtime: " .. tostring(runErr)) end
end
L("dh_1_core.lua")
L("dh_2_parry.lua")
L("dh_3_ui.lua")
