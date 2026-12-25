"""Host side of tests/wowsim.lua: loads the addon, measures text with the real fonts and paints screenshots."""
from __future__ import annotations

import functools
import pathlib
import re
import time

from lupa.lua51 import LuaRuntime
from PIL import Image, ImageChops, ImageDraw, ImageFont

import gameart

ROOT = pathlib.Path(__file__).resolve().parent.parent
PREFIX = "Interface\\AddOns\\Ravenpost\\"
SCALE = 2

ESCAPE = re.compile(
    r"\|T(?P<tex>[^|]*)\|t|\|A[^|]*\|a|\|cn[^:|]*:|\|c(?P<color>[0-9a-fA-F]{8})|(?P<reset>\|r)|\|H.*?\|h|\|h|\|K(?P<k>.*?)\|k|(?P<pipe>\|\|)", re.S
)


def addon_path(name: str) -> pathlib.Path | None:
    if not name.startswith(PREFIX):
        return None
    path = ROOT / name[len(PREFIX) :].replace("\\", "/")
    return path if path.suffix else path.with_suffix(".tga")


@functools.lru_cache(None)
def font(name: str, size: float, scale: int = 1):
    path = addon_path(name) or gameart.game_font()
    return ImageFont.truetype(str(path or ROOT / "Media/Fonts/Inter-Regular.ttf"), round(size * scale))


@functools.lru_cache(200000)
def width(text: str, name: str, size: float) -> float:
    return font(name, size, 8).getlength(text) / 8


def pieces(text: str):
    """Yields (kind, value, color): kind is "text" or "tex"."""
    pos, color = 0, None
    for m in ESCAPE.finditer(text):
        if m.start() > pos:
            yield "text", text[pos : m.start()], color
        pos = m.end()
        if m.group("tex") is not None:
            parts = m.group("tex").split(":")
            h = float(parts[1])
            yield "tex", (parts[0], float(parts[2]) if len(parts) > 2 else h, h), color
        elif m.group("color"):
            c = m.group("color")
            color = tuple(int(c[i : i + 2], 16) for i in (2, 4, 6))
        elif m.group("reset"):
            color = None
        elif m.group("k") is not None:
            yield "text", "BNet", color
        elif m.group("pipe"):
            yield "text", "|", color
    if pos < len(text):
        yield "text", text[pos:], color


@functools.lru_cache(20000)
def flow(text: str, name: str, size: float, limit: float):
    """Breaks text into lines of (kind, value, color, width)."""
    words = []
    for kind, value, color in pieces(text):
        if kind == "tex":
            words.append((kind, value, color, value[1]))
            continue
        for part in re.findall(r"\n|[^\S\n]+|\S+", value):
            words.append(("text", part, color, 0 if part == "\n" else width(part, name, size)))
    lines, line, used = [], [], 0.0
    for word in words:
        kind, value, color, w = word
        if value == "\n":
            lines.append(line)
            line, used = [], 0.0
            continue
        space = kind == "text" and value.isspace()
        if used + w > limit + 0.01 and line and not space:
            while line and line[-1][0] == "text" and line[-1][1].isspace():
                line.pop()
            lines.append(line)
            line, used = [], 0.0
        if w > limit and kind == "text":
            chunk = ""
            for ch in value:
                if width(chunk + ch, name, size) > limit and chunk:
                    lines.append([("text", chunk, color, width(chunk, name, size))])
                    chunk = ""
                chunk += ch
            value, w = chunk, width(chunk, name, size)
        line.append((kind, value, color, w))
        used += w
    lines.append(line)
    return lines


class Game:
    def __init__(self, locale="enUS", db=None, epoch=None, surnames=False, who_formats=(None, None)):
        self.lua = LuaRuntime(unpack_returned_tuples=True, encoding="utf-8")
        self.errors = []
        host = self.lua.table_from(
            {
                "locale": locale,
                "surnames": surnames,
                "whoFormat": who_formats[0],
                "whoGuildFormat": who_formats[1],
                "epoch": epoch or time.time(),
                "measure": lambda t, f, s: sum(w for *_, w in flow(t, f, s, 1e9)[0]),
                "wrap": self.wrap,
                "atlas": gameart.size,
                "has_file": lambda f: addon_path(f).is_file() if addon_path(f) else True,
            }
        )
        self.g = self.lua.globals()
        self.sim = self.lua.eval("function(src, host) return assert(loadstring(src, '@wowsim.lua'))(host) end")(
            (ROOT / "tests/wowsim.lua").read_text(encoding="utf-8"), host
        )
        if db is not None:
            self.g.RavenpostDB = db
        self.ns = self.lua.table()
        self.guard_globals()
        load = self.lua.eval("function(src, name, ns) return assert(loadstring(src, '@' .. name))('Ravenpost', ns) end")
        for line in (ROOT / "Ravenpost.toc").read_text(encoding="utf-8").splitlines():
            if line.strip().endswith(".lua"):
                path = ROOT / line.strip().replace("\\", "/")
                load(path.read_text(encoding="utf-8"), str(path.relative_to(ROOT)), self.ns)

    def wrap(self, text, name, size, limit):
        lines = flow(text, name, size, limit)
        return max(sum(w for *_, w in line) for line in lines), len(lines)

    def guard_globals(self):
        """Reading an undefined global or leaking one is an error, apart from what the client really leaves nil."""
        self.lua.execute(
            """
            local known = { RavenpostDB = true, StackSplitFrame = true, BINDING_HEADER_RAVENPOST = true, SLASH_RAVENPOST1 = true, SLASH_RAVENPOST2 = true }
            setmetatable(_G, {
                __index = function(_, k)
                    if not known[k] and not k:match("^ChatFrame%d") then error("undefined global " .. tostring(k), 2) end
                end,
                __newindex = function(t, k, v)
                    if not known[k] and not k:match("^Ravenpost") and not k:match("^BINDING_NAME_RAVENPOST") then
                        error("leaked global " .. tostring(k), 2)
                    end
                    rawset(t, k, v)
                end,
            })
            """
        )

    def login(self):
        self.sim.Fire("ADDON_LOADED", "Ravenpost")
        self.sim.loggedIn = True
        self.sim.Fire("PLAYER_LOGIN")
        self.sim.Fire("PLAYER_ENTERING_WORLD")
        self.sim.Advance(5)
        return self

    def advance(self, seconds):
        self.sim.Advance(seconds)

    # Painting -------------------------------------------------------------------------------------------------------

    def render(self, base):
        """Paints the interface over a picture of 1366 x 768 units."""
        for item in self.sim.Draw().values():
            self.paint(base, item)
        return base

    def screenshot(self, path, background=(38, 52, 44), crop=None):
        w, h = 1366 * SCALE, 768 * SCALE
        base = Image.new("RGB", (w, h), background)
        ground = ImageDraw.Draw(base)
        for y in range(0, h, 4):
            t = y / h
            ground.rectangle((0, y, w, y + 4), fill=tuple(round(c * (1.25 - 0.6 * t)) for c in background))
        self.render(base)
        if crop:
            l, b, r, t = self.sim.rect(crop)
            base = base.crop((int(l - 30) * SCALE, int(768 - t - 30) * SCALE, int(r + 30) * SCALE, int(768 - b + 30) * SCALE))
        base.save(path)

    def paint(self, base, i):
        W, H = base.size
        box = [round(i.l * SCALE), round(H - i.t * SCALE), round(i.r * SCALE), round(H - i.b * SCALE)]
        c = i.clip
        clip = (max(0, round(c[1] * SCALE)), max(0, round(H - c[4] * SCALE)), min(W, round(c[3] * SCALE)), min(H, round(H - c[2] * SCALE)))
        if clip[2] <= clip[0] or clip[3] <= clip[1] or i.a <= 0:
            return
        if i.kind == "tex":
            bw, bh = box[2] - box[0], box[3] - box[1]
            if bw <= 0 or bh <= 0 or box[2] <= clip[0] or box[0] >= clip[2] or box[3] <= clip[1] or box[1] >= clip[3]:
                return
            if i.atlas or i.file and not addon_path(i.file):
                coords = tuple(i.coords[k] for k in (1, 2, 3, 4)) if i.coords else None
                art = gameart.piece(i.atlas, bw, bh, SCALE * i.scale) if i.atlas else gameart.file(i.file, coords, bw, bh)
                if art is None:
                    return
                tint = self.rgba(i)
                rgba = Image.merge("RGBA", [band.point(lambda v, t=t: v * t // 255) for band, t in zip(art.split(), tint)])
            elif i.file is None:
                rgba = Image.new("RGBA", (bw, bh), self.rgba(i))
            else:
                rgba = self.texture(i, bw, bh)
            self.blend(base, rgba, box[0], box[1], clip)
        else:
            self.text(base, i, clip)

    @staticmethod
    def rgba(i):
        return tuple(max(0, min(255, round(v * 255))) for v in (i.r1, i.g1, i.b1, i.a))

    def texture(self, i, bw, bh):
        src = image(i.file)
        if i.slice:
            m = [i.slice[k] for k in (1, 2, 3, 4)]
            src = nine_cached(i.file, bw, bh, *m, SCALE * i.scale)
        else:
            src = src.resize((bw, bh), Image.LANCZOS)
        r, g, b, a = src.split()
        if i.gradient:
            low, high = i.gradient[2], i.gradient[3]
            ramp = Image.linear_gradient("L").resize((bw, bh))
            top = Image.new("RGB", (bw, bh), tuple(round(high[k] * 255) for k in "rgb"))
            bottom = Image.new("RGB", (bw, bh), tuple(round(low[k] * 255) for k in "rgb"))
            rgb = Image.composite(bottom, top, ramp)
            tint = (255, 255, 255, round(i.a * 255))
        else:
            rgb = Image.merge("RGB", (r, g, b))
            tint = self.rgba(i)
        rgb = ImageChops.multiply(rgb, Image.new("RGB", (bw, bh), tint[:3]))
        rgb.putalpha(a.point(lambda v: v * tint[3] // 255))
        return rgb

    @staticmethod
    def blend(base, rgba, x, y, clip):
        l, t, r, b = max(x, clip[0]), max(y, clip[1]), min(x + rgba.width, clip[2]), min(y + rgba.height, clip[3])
        if r <= l or b <= t:
            return
        part = rgba.crop((l - x, t - y, r - x, b - y))
        base.paste(part.convert("RGB"), (l, t), part.getchannel("A"))

    def text(self, base, i, clip):
        size, k = i.size * i.scale, SCALE
        limit = (i.r - i.l) / i.scale
        lines = flow(i.text, i.font, i.size, limit + 0.6 if i.wrap else 1e9)
        f = font(i.font, size, k)
        step = (round(i.size * 1.21) + i.spacing) * i.scale
        height = step * len(lines) - i.spacing * i.scale
        top = i.t if i.top else (i.t + i.b) / 2 + height / 2
        color = self.rgba(i)
        layer = Image.new("RGBA", (clip[2] - clip[0], clip[3] - clip[1]), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        H = base.size[1]
        for n, line in enumerate(lines):
            total = sum(w for *_, w in line)
            if not i.wrap and total > limit + 1:
                line = ellipsis(line, limit, i.font, i.size)
                total = sum(w for *_, w in line)
            x = i.l if i.justify == "LEFT" else i.r - total * i.scale if i.justify == "RIGHT" else (i.l + i.r - total * i.scale) / 2
            y = H - (top - n * step) * k
            for kind, value, own, w in line:
                px = round(x * k) - clip[0]
                if kind == "tex":
                    file, tw, th = value
                    if "Blank" not in file:
                        tex = image(file).resize((round(tw * k * i.scale), round(th * k * i.scale)), Image.LANCZOS)
                        spare = Image.new("RGBA", layer.size, (0, 0, 0, 0))
                        spare.paste(tex, (px, round(y - clip[1] + (step * k - tex.height) / 2)))
                        layer.alpha_composite(spare)
                else:
                    if i.shadow:
                        d.text((px + k, round(y - clip[1] + step * k / 2) + k), value, font=f, fill=(0, 0, 0, color[3]), anchor="lm")
                    d.text((px, round(y - clip[1] + step * k / 2)), value, font=f, fill=(own or color[:3]) + (color[3],), anchor="lm")
                x += w * i.scale
        base.paste(layer.convert("RGB"), clip[:2], layer.getchannel("A"))


def ellipsis(line, limit, name, size):
    out, used, dots = [], 0.0, width("...", name, size)
    for kind, value, color, w in line:
        if used + w + dots <= limit:
            out.append((kind, value, color, w))
            used += w
            continue
        if kind == "text":
            while value and used + width(value, name, size) + dots > limit:
                value = value[:-1]
            out.append((kind, value + "...", color, width(value + "...", name, size)))
        break
    return out


@functools.lru_cache(None)
def image(name):
    path = addon_path(name)
    return Image.open(path).convert("RGBA") if path else Image.new("RGBA", (8, 8), (255, 0, 255, 255))


@functools.lru_cache(4000)
def nine_cached(name, bw, bh, l, t, r, b, k):
    dl, dt, dr, db = (max(1, round(v * k)) for v in (l, t, r, b))
    if dl + dr > bw:
        dl, dr = bw // 2, bw - bw // 2
    if dt + db > bh:
        dt, db = bh // 2, bh - bh // 2
    src = image(name)
    w, h = src.size
    out = Image.new("RGBA", (bw, bh), (255, 255, 255, 0))
    xs, ys = ((0, l, 0, dl), (l, w - r, dl, bw - dr), (w - r, w, bw - dr, bw)), ((0, t, 0, dt), (t, h - b, dt, bh - db), (h - b, h, bh - db, bh))
    for x0, x1, dx0, dx1 in xs:
        for y0, y1, dy0, dy1 in ys:
            if dx1 > dx0 and dy1 > dy0:
                out.paste(src.crop((x0, y0, x1, y1)).resize((dx1 - dx0, dy1 - dy0), Image.BICUBIC), (dx0, dy0))
    return out
