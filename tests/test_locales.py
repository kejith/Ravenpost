#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = ["lupa>=2.0"]
# ///
"""Every English text has a German one, no translation is left over, and placeholders match."""
import pathlib
import re
import sys

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent
KEY = re.compile(r'L\["((?:[^"\\]|\\.)*)"\]')
HOLDER = re.compile(r"%(?:(\d)\$)?([-\d.]*[a-zA-Z%])")


def holders(text):
    found = HOLDER.findall(text)
    return sorted((int(n) if n else i + 1, kind) for i, (n, kind) in enumerate(found) if kind != "%")


def main():
    lua = LuaRuntime()
    lua.execute('function GetLocale() return "deDE" end')
    ns = lua.table()
    lua.eval("function(src, ns) return assert(loadstring(src))('Ravenpost', ns) end")((ROOT / "Locales.lua").read_text(encoding="utf-8"), ns)
    german = dict(ns.deDE.items())
    used, problems = set(), []
    for path in [*ROOT.glob("*.lua"), *ROOT.glob("Core/*.lua"), *ROOT.glob("UI/*.lua")]:
        source = path.read_text(encoding="utf-8")
        if path.name != "Locales.lua":
            used |= {lua.eval(f'"{k}"') for k in KEY.findall(source)}
            for number, line in enumerate(source.splitlines(), 1):
                if re.search("[äöüßÄÖÜ]", line):
                    problems.append(f"{path.name}:{number}: German outside the catalog")
    problems += [f"missing: {k}" for k in sorted(used - german.keys())]
    problems += [f"unused: {k}" for k in sorted(german.keys() - used)]
    problems += [f"placeholders differ: {k}" for k, v in german.items() if not k.startswith("%m/") and holders(k) != holders(v)]
    print("\n".join(problems) or f"{len(used)} texts, all translated")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
