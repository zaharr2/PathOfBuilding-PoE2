"""Send a Lua command to a running PoB window started with src/LiveLaunch.lua.

Usage (from the repository root):
    python tools/live/pob_live.py "<lua code>"
    python tools/live/pob_live.py -f <script.lua>

The code runs inside the live program. `build` is the open build; `print` output and
return values come back on stdout. Exit code 1 means a Lua error or no answer.
"""
import os
import sys
import time

here = os.path.dirname(os.path.abspath(__file__))
cmd_path = os.path.join(here, "cmd.lua")
res_path = os.path.join(here, "result.txt")

if len(sys.argv) >= 3 and sys.argv[1] == "-f":
    with open(sys.argv[2], "r", encoding="utf-8") as f:
        code = f.read()
else:
    code = " ".join(sys.argv[1:])

if os.path.exists(res_path):
    os.remove(res_path)
tmp_path = cmd_path + ".tmp"
with open(tmp_path, "w", encoding="utf-8", newline="\n") as f:
    f.write(code)
os.replace(tmp_path, cmd_path)

deadline = time.time() + 30
while time.time() < deadline:
    if os.path.exists(res_path):
        with open(res_path, "r", encoding="utf-8", errors="replace") as f:
            result = f.read()
        os.remove(res_path)
        sys.stdout.write(result)
        sys.exit(0 if result.startswith("OK") else 1)
    time.sleep(0.05)

if os.path.exists(cmd_path):
    os.remove(cmd_path)
sys.stderr.write("No answer in 30 s. Is PoB running with src/LiveLaunch.lua?\n")
sys.exit(1)
