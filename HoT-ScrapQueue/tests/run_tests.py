#!/usr/bin/env python3
"""Runs the scenario files in tests/scenarios against HoT_ScrapQueue.lua using a fake WoW API.

    pip install lupa
    python tests/run_tests.py            # all scenarios
    python tests/run_tests.py keep       # only scenarios whose file name contains "keep"

Each scenario runs in a fresh Lua 5.1 state (the version WoW 3.3.5a uses).
"""
import pathlib
import sys

try:
    from lupa.lua51 import LuaRuntime
except ImportError:
    sys.exit("This needs the 'lupa' package:  pip install lupa")

HERE = pathlib.Path(__file__).resolve().parent
ADDON = HERE.parent / "HoT_ScrapQueue" / "HoT_ScrapQueue.lua"


def run_scenario(path, addon_src, mock_src):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().ADDON_SRC = addon_src
    try:
        lua.execute(mock_src)
        lua.execute(path.read_text(encoding="utf-8"))
        total = lua.eval("RESULTS")
        fails = [str(lua.eval("FAILS")[i]) for i in range(1, len(lua.eval("FAILS")) + 1)]
        return total, fails
    except Exception as exc:  # a Lua error inside the addon or scenario
        return 0, [f"ERROR: {exc}"]


def main():
    wanted = sys.argv[1] if len(sys.argv) > 1 else ""
    addon_src = ADDON.read_text(encoding="utf-8")
    mock_src = (HERE / "mock_wow.lua").read_text(encoding="utf-8")

    lua = LuaRuntime()
    ok = lua.eval('function(s) local f, e = loadstring(s, "HoT_ScrapQueue.lua"); return f and "OK" or e end')(addon_src)
    if ok != "OK":
        sys.exit(f"Syntax error in HoT_ScrapQueue.lua: {ok}")

    scenarios = sorted(p for p in (HERE / "scenarios").glob("*.lua") if wanted in p.name)
    failed = 0
    checks = 0
    for path in scenarios:
        total, fails = run_scenario(path, addon_src, mock_src)
        checks += total
        status = "FAIL" if fails else "ok  "
        print(f"{status} {path.stem}  ({total} checks)")
        for line in fails:
            print(f"       - {line}")
        failed += bool(fails)
    print(f"\n{len(scenarios) - failed}/{len(scenarios)} scenarios passed, {checks} checks")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
