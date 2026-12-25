#@ SimpleGraphic
-- Dev-only entry point. Not part of the program; keep it out of upstream pull requests.
-- Runs the normal Launch.lua, then installs the live command hook from tools/live/hook.lua,
-- so a running window can be driven by Lua commands instead of mouse input.
-- Start with: runtime/Path{space}of{space}Building-PoE2.exe src/LiveLaunch.lua

-- Focus guard: the PoB window must open without becoming the active window, not even for a moment.
-- PoB creates, shows and focuses its window inside RenderInit and then loads for several seconds
-- without processing window messages, so nothing outside the process can undo an activation.
-- Three layers, all inside the process:
-- 1. A thread-local WH_CBT hook refuses HCBT_ACTIVATE, so no window of this thread gets activated.
-- 2. LockSetForegroundWindow blocks the SetForegroundWindow call that GLFW makes for a new window.
-- 3. Fallback: if PoB still has the foreground, hand it back to the window that had it before.
-- The guard ends one second after the first frame; after that a click activates PoB as usual.
-- The window stays open and is not minimized. The log goes to tools/live/focus_log.txt.
local ffi = require("ffi")
for _, decl in ipairs({
	"void* GetForegroundWindow(void);",
	"uint32_t GetWindowThreadProcessId(void* hwnd, uint32_t* pid);",
	"uint32_t GetCurrentProcessId(void);",
	"uint32_t GetCurrentThreadId(void);",
	"int SetForegroundWindow(void* hwnd);",
	"int LockSetForegroundWindow(uint32_t lockCode);",
	"int IsWindow(void* hwnd);",
	"typedef intptr_t (__stdcall *LiveCbtProc)(int code, uintptr_t wParam, intptr_t lParam);",
	"void* SetWindowsHookExW(int idHook, LiveCbtProc proc, void* module, uint32_t threadId);",
	"int UnhookWindowsHookEx(void* hook);",
	"intptr_t CallNextHookEx(void* hook, int code, uintptr_t wParam, intptr_t lParam);",
}) do
	pcall(ffi.cdef, decl)
end
local WH_CBT, HCBT_ACTIVATE = 5, 5
local LSFW_LOCK, LSFW_UNLOCK = 1, 2
local pidBox = ffi.new("uint32_t[1]")
local focusLog = { }
__liveFocusLog = focusLog -- also readable through the live channel: return table.concat(__liveFocusLog, "\n")

local function note(text)
	focusLog[#focusLog + 1] = string.format("%d ms: %s", GetTime(), text)
end

local function saveLog()
	local file = io.open("../tools/live/focus_log.txt", "w")
	if file then
		file:write(table.concat(focusLog, "\n"), "\n")
		file:close()
	end
end

local function isOwnWindow(hwnd)
	if hwnd == nil then
		return false
	end
	ffi.C.GetWindowThreadProcessId(hwnd, pidBox)
	return pidBox[0] == ffi.C.GetCurrentProcessId()
end

local function describeForeground()
	local hwnd = ffi.C.GetForegroundWindow()
	if hwnd == nil then
		return "none"
	end
	return isOwnWindow(hwnd) and "PoB" or ("other window " .. tostring(hwnd))
end

-- The window the user works in: the last foreground window that is not a PoB window
local previousWindow = ffi.C.GetForegroundWindow()
if isOwnWindow(previousWindow) then
	previousWindow = nil
end
note("start: foreground window " .. tostring(previousWindow))

-- Layer 2 state: true while this process holds the SetForegroundWindow lock
local locked = false

local function unlock()
	if locked then
		ffi.C.LockSetForegroundWindow(LSFW_UNLOCK)
		locked = false
	end
end

-- Layer 3. Returns true when PoB had the foreground, or had left it empty, and handed it back.
-- A refused activation that came from SetForegroundWindow can leave the foreground empty.
local handBacks = 0
local function giveFocusBack(where)
	local foreground = ffi.C.GetForegroundWindow()
	if foreground ~= nil and not isOwnWindow(foreground) then
		previousWindow = foreground -- the user is in another window: follow it
		return false
	end
	if previousWindow == nil or handBacks >= 5 then
		return false
	end
	if ffi.C.IsWindow(previousWindow) == 0 then
		note(where .. ": foreground is " .. describeForeground() .. ", the previous window is gone")
		return false
	end
	handBacks = handBacks + 1
	local was = describeForeground()
	unlock()
	local result = ffi.C.SetForegroundWindow(previousWindow)
	note(where .. ": foreground was " .. was .. ", handed it back, result " .. result .. ", now " .. describeForeground())
	return true
end

-- Layer 1: refuse activation of every window of this thread while the guard is on
local vetoes = 0
local cbtProc, cbtHook
local hookOk, hookErr = pcall(function()
	cbtProc = ffi.cast("LiveCbtProc", function(code, wParam, lParam)
		if code == HCBT_ACTIVATE then
			vetoes = vetoes + 1
			pcall(giveFocusBack, "activation hook")
			return 1
		end
		return ffi.C.CallNextHookEx(nil, code, wParam, lParam)
	end)
	cbtHook = ffi.C.SetWindowsHookExW(WH_CBT, cbtProc, nil, ffi.C.GetCurrentThreadId())
end)
note("activation hook installed: " .. tostring(hookOk and cbtHook ~= nil) .. (hookOk and "" or (" (" .. tostring(hookErr) .. ")")))

local function endGuard()
	if cbtHook ~= nil then
		ffi.C.UnhookWindowsHookEx(cbtHook)
		cbtHook = nil
		cbtProc:free()
	end
	unlock()
	note("guard ended: activation refused " .. vetoes .. " times, handed back " .. handBacks .. " times, foreground " .. describeForeground())
	saveLog()
end

local renderInit = RenderInit
function RenderInit(...)
	RenderInit = renderInit
	locked = ffi.C.LockSetForegroundWindow(LSFW_LOCK) ~= 0
	note("RenderInit: SetForegroundWindow lock taken: " .. tostring(locked))
	local ok, err = pcall(renderInit, ...)
	note("after RenderInit: activation refused " .. vetoes .. " times, foreground " .. describeForeground())
	giveFocusBack("after RenderInit")
	saveLog()
	if not ok then
		error(err, 0)
	end
end

dofile("Launch.lua")

local hook = assert(loadfile("../tools/live/hook.lua"))()
local onFrame = launch.OnFrame
local guardOn, guardEnd = true, nil
function launch:OnFrame()
	onFrame(self)
	if guardOn then
		local now = GetTime()
		if not guardEnd then
			guardEnd = now + 1000
			note("first frame: activation refused " .. vetoes .. " times, foreground " .. describeForeground())
		end
		if now > guardEnd then
			guardOn = false
			endGuard()
		else
			giveFocusBack("frame")
		end
	end
	hook()
end

-- The hook procedure is a Lua callback, and LuaJIT cannot enter a callback from compiled code,
-- so the functions that make window calls while the hook is installed stay interpreted.
for _, func in ipairs({ giveFocusBack, endGuard, unlock, launch.OnFrame }) do
	jit.off(func)
end
