#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = ["lupa>=2.0"]
# ///
"""Every English text has a translation in every language, none is left over, and placeholders match."""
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


def load():
    """The catalogs as the client sees them: Locales.lua first, then every Locale_<code>.lua of the .toc."""
    lua = LuaRuntime()
    lua.execute('function GetLocale() return "enUS" end')
    ns = lua.table()
    run = lua.eval("function(src, ns) return assert(loadstring(src))('Ravenpost', ns) end")
    listed = [line.strip() for line in (ROOT / "Ravenpost.toc").read_text(encoding="utf-8").splitlines()]
    files = [line for line in listed if re.fullmatch(r"Locales?(_[a-z]{2}[A-Z]{2})?\.lua", line)]
    for name in files:
        run((ROOT / name).read_text(encoding="utf-8"), ns)
    return lua, files, {code: dict(texts.items()) for code, texts in ns.translations.items()}


def main():
    lua, files, catalogs = load()
    used, problems = set(), []
    problems += [f"{p.name}: not listed in the .toc" for p in ROOT.glob("Locale_*.lua") if p.name not in files]
    for path in [*ROOT.glob("*.lua"), *ROOT.glob("Core/*.lua"), *ROOT.glob("UI/*.lua")]:
        if path.name in files:
            continue
        source = path.read_text(encoding="utf-8")
        used |= {lua.eval(f'"{k}"') for k in KEY.findall(source)}
        for number, line in enumerate(source.splitlines(), 1):
            if re.search("[äöüßÄÖÜ]", line):
                problems.append(f"{path.name}:{number}: German outside the catalog")
    for code, texts in sorted(catalogs.items()):
        problems += [f"{code}: missing: {k}" for k in sorted(used - texts.keys())]
        problems += [f"{code}: unused: {k}" for k in sorted(texts.keys() - used)]
        problems += [f"{code}: placeholders differ: {k}" for k, v in texts.items() if not k.startswith("%m/") and holders(k) != holders(v)]
    print("\n".join(problems) or f"{len(used)} texts, all translated into {', '.join(sorted(catalogs))}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
