-- Dev-only live command channel for a running PoB window.
-- Installed by src/LiveLaunch.lua. Each poll it looks for tools/live/cmd.lua, runs it inside the
-- live program, and writes the outcome to tools/live/result.txt.
-- Commands see all PoB globals, plus `build` (the open build) and a `print` that goes to the result.

local dir = "../tools/live/"
local cmdPath = dir .. "cmd.lua"
local resPath = dir .. "result.txt"
local nextPoll = 0

-- Keep-alive: SimpleGraphic skips the Lua OnFrame call while the window is in the background (not
-- focused, cursor not over it), unless a subscript runs or a Lua coroutine is in the yielded state.
-- One parked coroutine keeps frames, and so this channel, running without focus. With that gate open
-- SimpleGraphic never sleeps, so this hook sleeps 100 ms per frame while PoB is in the background and
-- has no work of its own (about 10 frames a second).
local ffi = require("ffi")
for _, decl in ipairs({
	"void Sleep(uint32_t ms);",
	"void* GetForegroundWindow(void);",
	"uint32_t GetWindowThreadProcessId(void* hwnd, uint32_t* pid);",
	"uint32_t GetCurrentProcessId(void);",
}) do
	pcall(ffi.cdef, decl)
end
local keepAlive
local pidBox = ffi.new("uint32_t[1]")

local function installKeepAlive()
	-- Must use PoB's coroutine.create (Modules/Common.lua), which registers the coroutine in coroutine._list
	keepAlive = coroutine.create(function()
		while true do
			coroutine.yield()
		end
	end)
	coroutine.resume(keepAlive)
	__liveKeepAlive = keepAlive
end

local function isActive()
	local foreground = ffi.C.GetForegroundWindow()
	if foreground == nil then
		return false
	end
	ffi.C.GetWindowThreadProcessId(foreground, pidBox)
	return pidBox[0] == ffi.C.GetCurrentProcessId()
end

local function hasOwnWork()
	if launch.subScripts and next(launch.subScripts) then
		return true
	end
	for co in pairs(coroutine._list()) do
		if co ~= keepAlive and coroutine.status(co) == "suspended" then
			return true
		end
	end
	return false
end

local function poll()
	local now = GetTime()
	if now < nextPoll then
		return
	end
	nextPoll = now + 100

	local file = io.open(cmdPath, "r")
	if not file then
		return
	end
	local code = file:read("*a")
	file:close()
	os.remove(cmdPath)

	local out = { }
	local env = setmetatable({
		print = function(...)
			local parts = { }
			for i = 1, select("#", ...) do
				parts[i] = tostring((select(i, ...)))
			end
			out[#out + 1] = table.concat(parts, "\t")
		end,
		build = launch.main and launch.main.modes and launch.main.modes["BUILD"],
	}, { __index = _G, __newindex = _G })

	local ok = false
	local chunk, err = loadstring(code, "=cmd")
	if chunk then
		setfenv(chunk, env)
		local ret = { xpcall(chunk, debug.traceback) }
		ok = ret[1]
		for i = 2, table.maxn(ret) do
			out[#out + 1] = (ok and "=> " or "") .. tostring(ret[i])
		end
	else
		out[#out + 1] = err
	end

	local tmpPath = resPath .. ".tmp"
	local res = io.open(tmpPath, "w")
	res:write(ok and "OK\n" or "ERROR\n", table.concat(out, "\n"), "\n")
	res:close()
	os.remove(resPath)
	os.rename(tmpPath, resPath)
end

return function()
	-- coroutine._list exists once Modules/Common.lua is loaded; __liveKeepAlive may come from an injected command
	if not keepAlive and coroutine._list then
		if rawget(_G, "__liveKeepAlive") then
			keepAlive = __liveKeepAlive
		else
			installKeepAlive()
		end
	end
	poll()
	if keepAlive and not isActive() and not hasOwnWork() then
		ffi.C.Sleep(100)
	end
end
