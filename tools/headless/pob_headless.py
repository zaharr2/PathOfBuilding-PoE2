"""Run a Lua script inside PoB's own LuaJIT (runtime/lua51.dll) with the headless wrapper.

Usage (from the repository root, Windows only):
    python tools/headless/pob_headless.py <script.lua> [args...]

The script runs with cwd = <repo_root>/src, after HeadlessWrapper.lua is loaded.
Extra args are available in Lua as the global table `scriptArgs`.
"""
import ctypes
import os
import sys

repo = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
script = os.path.abspath(sys.argv[1])
extra = sys.argv[2:]
runtime = os.path.join(repo, "runtime")

os.add_dll_directory(runtime)
os.chdir(os.path.join(repo, "src"))

lua = ctypes.CDLL(os.path.join(runtime, "lua51.dll"))
lua.luaL_newstate.restype = ctypes.c_void_p
lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
lua.luaL_loadstring.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
lua.lua_tolstring.restype = ctypes.c_char_p
lua.lua_close.argtypes = [ctypes.c_void_p]

L = lua.luaL_newstate()
lua.luaL_openlibs(L)


def lua_str(s):
    return "[==[" + s + "]==]"


# Main.lua reads the global `arg` (a build URL in arg[1]), so it must stay an empty table.
boot = """
package.path = "../runtime/lua/?.lua;../runtime/lua/?/init.lua;" .. package.path
package.cpath = "../runtime/?.dll;" .. package.cpath
arg = { }
scriptArgs = { %s }
local ok, err = xpcall(function()
    dofile("HeadlessWrapper.lua")
    dofile(%s)
end, debug.traceback)
io.stdout:flush()
if not ok then error(err, 0) end
""" % (", ".join(lua_str(a) for a in extra), lua_str(script.replace("\\", "/")))

rc = lua.luaL_loadstring(L, boot.encode("utf-8"))
if rc == 0:
    rc = lua.lua_pcall(L, 0, 0, 0)
if rc != 0:
    msg = lua.lua_tolstring(L, -1, None)
    sys.stderr.write("LUA ERROR: " + (msg.decode("utf-8", "replace") if msg else "?") + "\n")
lua.lua_close(L)
sys.exit(1 if rc else 0)
