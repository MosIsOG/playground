-- Default entry point is external-only, including autoexecute.
local env = getgenv()
if env.__DH and env.__DH.Library then pcall(function() env.__DH.Library:Unload() end) end
local source = game:HttpGet("https://raw.githubusercontent.com/MosIsOG/playground/main/dh_autoexecute.lua")
if source:sub(1,3) == "\239\187\191" then source = source:sub(4) end
local fn, err = loadstring(source, "dh_autoexecute.lua")
assert(fn, err)
fn()
