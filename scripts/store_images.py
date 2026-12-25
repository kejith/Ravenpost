#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = ["lupa>=2.0", "pillow", "numpy"]
# ///
"""Paints the banner and the pictures for the project page into docs/store.

    uv run scripts/store_images.py            renew the pictures that look different now
    uv run scripts/store_images.py --check    only say which ones would change

The interface comes from the simulated client and shows the real layout of the addon with made-up conversations. The frames of
the game need the local export of its art in build/gameart (see tests/gameart.py). Scenery and banner are original.
"""
import argparse
import io
import math
import pathlib
import sys
import urllib.request

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "tests"), str(ROOT / "scripts")]
import build_logo  # noqa: E402
import gameart  # noqa: E402
from scene import evening  # noqa: E402
from simhost import SCALE, Game  # noqa: E402

STORE = ROOT / "docs/store"
FULL = (1366 * SCALE, 768 * SCALE)
SIZE = (1600, 900)
BANNER = (1600, 400)
GOLD, PALE = (255, 214, 92), (232, 220, 200)
TITLE_FONT = "https://raw.githubusercontent.com/google/fonts/main/ofl/cinzel/Cinzel%5Bwght%5D.ttf"


def title_font(size):
    """Cinzel, under the SIL Open Font License. Only used for these pictures, not part of the addon."""
    path = ROOT / "build/Cinzel.ttf"
    if not path.is_file():
        path.parent.mkdir(exist_ok=True)
        with urllib.request.urlopen(TITLE_FONT, timeout=60) as r:
            path.write_bytes(r.read())
    font = ImageFont.truetype(str(path), size)
    font.set_variation_by_axes([700])
    return font


def text_font(size):
    return ImageFont.truetype(str(ROOT / "Media/Fonts/Inter-Regular.ttf"), size)


# --- Scenery ---------------------------------------------------------------------------------------------------


def ridge(width, seed, rough):
    """Heights of a mountain line between 0 and 1: a few octaves of smooth noise."""
    rng, x, out = np.random.default_rng(seed), np.linspace(0, 1, width), np.zeros(width)
    for octave in range(1, 8):
        n = 2**octave + 2
        out += np.interp(x * (n - 1), np.arange(n), rng.random(n)) * rough**octave
    out -= out.min()
    return out / out.max()


def raven(d, x, y, s, lift, color):
    """A bird far away, seen from the side: head with beak, body, fanned tail and two raised wings with open tips."""
    near = [(0.12, 0.02), (0.02, -0.3 - lift), (-0.16, -0.72 - lift), (-0.24, -0.66 - lift), (-0.28, -0.74 - lift), (-0.34, -0.62 - lift), (-0.42, -0.64 - lift), (-0.4, -0.45 - lift), (-0.3, -0.18), (-0.2, 0.06)]
    far = [(0.2, 0.0), (0.3, -0.3 - lift), (0.46, -0.62 - lift), (0.38, -0.6 - lift), (0.34, -0.66 - lift), (0.26, -0.52 - lift), (0.12, -0.24), (0.04, 0.02)]
    body = [(0.62, -0.02), (0.44, -0.1), (0.3, -0.08), (0.05, -0.05), (-0.3, 0.02), (-0.72, 0.02), (-0.78, 0.12), (-0.7, 0.2), (-0.3, 0.13), (0.0, 0.16), (0.3, 0.09), (0.44, 0.03)]
    for part in (far, near, body):
        d.polygon([(x + a * s, y + b * s) for a, b in part], fill=color)


def scenery(size, moon, seed=7, birds=()):
    w, h = size
    yy, xx = np.mgrid[0:h, 0:w].astype("float32")
    stops = [0, 0.35, 0.62, 0.8, 1]
    sky = np.stack([np.interp(yy / h, stops, c) for c in ((15, 34, 92, 168, 120), (18, 32, 58, 96, 62), (36, 50, 58, 60, 44))], -1)
    mx, my, mr = moon[0] * w, moon[1] * h, moon[2] * h
    dist = np.hypot(xx - mx, yy - my)
    glow = np.exp(-dist / (mr * 2.6))[..., None] * np.array([190, 120, 46])
    sky += glow
    disc = np.clip((mr - dist) / 2 + 0.5, 0, 1)[..., None]
    face = np.array([255, 226, 150]) - (dist / mr)[..., None] * np.array([18, 40, 60])
    sky = sky * (1 - disc) + face * disc
    img = Image.fromarray(np.clip(sky, 0, 255).astype("uint8"), "RGB")
    d = ImageDraw.Draw(img, "RGBA")
    rng = np.random.default_rng(seed)
    for _ in range(int(w * h / 14000)):
        x, y = rng.random() * w, rng.random() ** 1.6 * h * 0.5
        if math.hypot(x - mx, y - my) > mr * 1.6:
            r = rng.random() * h * 0.0011 + h * 0.0005
            d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 240, 215, int(60 + 150 * rng.random())))
    for bx, by, s, lift in birds:
        raven(d, bx * w, by * h, s * h, lift, (18, 14, 20, 255))
    layers = [(0.60, 0.26, (96, 62, 62)), (0.70, 0.22, (62, 42, 50)), (0.80, 0.18, (36, 27, 36)), (0.90, 0.12, (17, 14, 20))]
    for i, (base, tall, color) in enumerate(layers):
        line = (base - ridge(w, seed * 31 + i, 0.52) * tall + tall * 0.35) * h
        if i >= 2:
            # Pines on the near hills.
            step = max(3, int(h * (0.012 if i == 2 else 0.02)))
            for x in range(0, w, step):
                size_ = h * (0.035 if i == 2 else 0.07) * (0.5 + rng.random())
                for lx in range(max(0, int(x - size_ * 0.2)), min(w, int(x + size_ * 0.2))):
                    line[lx] = min(line[lx], line[x] - size_ * (1 - abs(lx - x) / (size_ * 0.2)) * 0.9)
        d.polygon([(0, h), *((x, float(line[x])) for x in range(0, w, 2)), (w, h)], fill=color + (255,))
        haze = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(haze).rectangle((0, int((base + 0.02) * h), w, h), fill=(190, 110, 60, 26 if i < 3 else 0))
        img.paste(haze.convert("RGB"), (0, 0), haze.getchannel("A").filter(ImageFilter.GaussianBlur(h * 0.03)))
        d = ImageDraw.Draw(img, "RGBA")
    return img


def shade(img, side, reach, strength):
    """Darkens one side of a picture so that text on it can be read."""
    w, h = img.size
    ramp = np.linspace(1, 0, h if side == "top" else w)
    ramp = np.clip((ramp - (1 - reach)) / reach, 0, 1) ** 1.2 * 255 * strength
    a = np.repeat(ramp[:, None], w, 1) if side == "top" else np.repeat(ramp[None, :], h, 0)
    img.paste(Image.new("RGB", (w, h), (10, 7, 8)), (0, 0), Image.fromarray(a.astype("uint8"), "L"))


def write(img, xy, text, font, color, anchor="la", blur=6):
    shadow = Image.new("L", img.size, 0)
    ImageDraw.Draw(shadow).text((xy[0], xy[1] + 3), text, font=font, fill=230, anchor=anchor)
    img.paste(Image.new("RGB", img.size, (0, 0, 0)), (0, 0), shadow.filter(ImageFilter.GaussianBlur(blur)))
    ImageDraw.Draw(img).text(xy, text, font=font, fill=color, anchor=anchor)


# --- Pictures ----------------------------------------------------------------------------------------------------


def banner():
    k = 2
    img = scenery((BANNER[0] * k, BANNER[1] * k), (0.8, 0.42, 0.27), seed=11, birds=((0.7, 0.24, 0.1, 0.0), (0.915, 0.2, 0.07, -0.25), (0.955, 0.34, 0.05, 0.05)))
    shade(img, "left", 0.75, 0.75)
    logo = build_logo.square().convert("RGBa").resize((272 * k, 272 * k), Image.LANCZOS).convert("RGBA")
    glow = Image.new("L", img.size, 0)
    glow.paste(logo.getchannel("A"), (72 * k, 68 * k))
    img.paste(Image.new("RGB", img.size, (0, 0, 0)), (0, 0), glow.filter(ImageFilter.GaussianBlur(14 * k)).point(lambda v: v * 7 // 10))
    img.paste(logo, (72 * k, 64 * k), logo)
    write(img, (392 * k, 92 * k), "RAVENPOST", title_font(104 * k), GOLD, blur=10)
    write(img, (396 * k, 222 * k), "Whispers, Battle.net and group chat", text_font(37 * k), PALE)
    write(img, (396 * k, 272 * k), "in one window, made for WoW: Forever", text_font(37 * k), PALE)
    return img.resize(BANNER, Image.LANCZOS)


class Stage:
    """The addon on an evening with some conversations; every picture starts from here."""

    def __init__(self, scale=1.5):
        self.game = Game("enUS")
        evening(self.game)
        self.ns, self.store = self.game.ns, self.game.ns.Store
        self.store.Set("theme", "forever")
        self.store.Set("minimapHide", True)
        self.store.Set("scale", scale)
        self.clear()

    def clear(self):
        for toast in list(self.ns.Toast.active.values()):
            self.ns.Toast.Close(toast)

    def chat(self, key):
        return self.store.Find(key)

    def talk(self):
        """The conversation with Mirelle, with a reaction, an answer and read receipts."""
        ns, chat = self.ns, self.chat("w:mirelle")
        ns.Comm.Receive(chat, "Mirelle", "H")
        pane = ns.UI.OpenChat(chat, True)
        ns.Comm.React(chat, chat.messages[5], "fire")
        pane.ReplyTo(pane, chat.messages[7])
        edit = pane.composer.edit
        edit.Type(edit, "Thanks, I will have a look!")
        edit.Press(edit, "Enter")
        self.game.sim.Echo()
        ns.Comm.Receive(chat, "Mirelle", "R" + ns.Text.Hash("Thanks, I will have a look!"))
        self.game.advance(1)
        self.clear()
        return pane

    def main(self, x, y, w=640, h=400):
        """Places the main window; x and y are the upper left corner in screen units."""
        f = self.ns.UI.frame
        f.SetSize(f, w, h)
        self.place(f, x, y)
        return f

    def place(self, f, x, y):
        s = f.GetScale(f)
        f.ClearAllPoints(f)
        f.SetPoint(f, "TOPLEFT", self.game.g.UIParent, "TOPLEFT", x / s, -y / s)

    def picture(self, title, line, seed, moon):
        self.game.advance(0.5)
        base = scenery(FULL, moon, seed)
        shade(base, "top", 0.3, 0.8)
        self.game.render(base)
        img = base.resize(SIZE, Image.LANCZOS)
        write(img, (SIZE[0] // 2, 26), title, title_font(46), GOLD, anchor="ma")
        write(img, (SIZE[0] // 2, 88), line, text_font(24), PALE, anchor="ma")
        return img


def window():
    s = Stage()
    s.talk()
    s.main(203, 126)
    return s.picture("One window for every chat", "Whispers, Battle.net friends, guild and groups, with history, emoji and reactions", 7, (0.86, 0.3, 0.13))


def windows():
    s = Stage(1.4)
    ns = s.ns
    s.talk()
    ns.UI.CloseChat()
    ns.UI.frame.Hide(ns.UI.frame)
    for key, x, y, w, h in (("guild", 70, 170, 340, 330), ("w:mirelle", 520, 150, 350, 380), ("bn:nachteule#21337", 985, 210, 250, 240)):
        pop = ns.UI.PopOut(s.chat(key))
        pop.SetSize(pop, w * 0.88, h * 0.98)
        s.place(pop, x, y)
    return s.picture("Any chat in its own window", "Move and resize them as you like, and clear the screen with a key of your choice", 19, (0.5, 0.2, 0.12))


def toasts():
    s = Stage(1.6)
    ns = s.ns
    s.store.Set("toastCorner", "TOPRIGHT")
    ns.Toast.Show(s.chat("guild"), "Nightwatch", ns.Theme.Named("Falkrin", "HUNTER") + ": Anyone up for Dire Maul?")
    first = ns.Toast.Show(s.chat("w:knarx"), "Knarx", "Can you summon me? I am still in Winterspring.")
    ns.Toast.Show(s.chat("w:dorn"), "Dorn", "Are you still selling the arcanite bar?")
    first.reply.Click(first.reply)
    first.edit.Type(first.edit, "On my way, invite me!")
    f = ns.UI.OpenSettings("notify") or ns.UI.frame
    ns.UI.frame.SetScale(ns.UI.frame, 1.35)
    s.main(70, 150, 520, 420)
    assert f
    img = s.picture("Quiet when it matters", "Window, toast or silent for each situation. Answer right inside the toast", 23, (0.78, 0.62, 0.1))
    return img


def search():
    s = Stage()
    pane = s.talk()
    s.main(203, 126)
    edit = s.ns.List.search.edit
    edit.Type(edit, "i will")
    s.ns.UI.ToggleProfile(pane, True)
    return s.picture("Find it again, know who it is", "Search over the whole history. Level, class, guild and zone at a glance", 31, (0.12, 0.34, 0.12))


def themes():
    shots = {}
    for theme in ("forever", "stone", "night", "day", "fel"):
        s = Stage(1)
        s.store.Set("theme", theme)
        s.talk()
        f = s.main(80, 80, 480, 330)
        s.game.advance(0.5)
        # Twice over different grounds: the difference is the transparency of the window.
        dark, light = (s.game.render(Image.new("RGB", FULL, c)) for c in ((0, 0, 0), (255, 255, 255)))
        gap = ImageChops.difference(light, dark).convert("L")
        a = np.asarray(ImageChops.invert(gap), "float32") / 255
        rgb = np.asarray(dark, "float32") / np.maximum(a, 1e-3)[..., None]
        rgba = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), a * 255]).astype("uint8"), "RGBA")
        assert f
        shots[theme] = rgba.crop((60 * SCALE, 60 * SCALE, 580 * SCALE, 430 * SCALE))
    img = scenery(FULL, (0.5, 0.26, 0.13), 43)
    shade(img, "top", 0.3, 0.8)
    spots = (("night", 40, 168, 0.8), ("fel", 912, 168, 0.8), ("stone", 40, 450, 0.8), ("day", 912, 450, 0.8), ("forever", 390, 215, 1.13))
    for theme, x, y, k in spots:
        shot = shots[theme]
        shot = shot.convert("RGBa").resize((round(shot.width * k), round(shot.height * k)), Image.LANCZOS).convert("RGBA")
        dark = Image.new("L", img.size, 0)
        dark.paste(shot.getchannel("A"), (x * SCALE, y * SCALE + 12))
        img.paste(Image.new("RGB", img.size, (0, 0, 0)), (0, 0), dark.filter(ImageFilter.GaussianBlur(22)).point(lambda v: v * 6 // 10))
        img.paste(shot, (x * SCALE, y * SCALE), shot)
    img = img.resize(SIZE, Image.LANCZOS)
    write(img, (SIZE[0] // 2, 26), "The look of the game, or your own", title_font(46), GOLD, anchor="ma")
    write(img, (SIZE[0] // 2, 88), "Five themes. The default is made of the game's own window frames", text_font(24), PALE, anchor="ma")
    return img


PICTURES = {"banner": banner, "1-window": window, "2-toasts": toasts, "3-windows": windows, "4-search": search, "5-themes": themes}


def differs(new, path):
    if not path.is_file():
        return True
    old = Image.open(path).convert("RGB")
    if old.size != new.size:
        return True
    # Compared after the same compression; single pixels and rounding do not count.
    packed = Image.open(io.BytesIO(pack(new))).convert("RGB")
    gap = np.asarray(ImageChops.difference(old, packed).convert("L"))
    return int((gap > 24).sum()) > 60


def pack(img):
    out = io.BytesIO()
    img.save(out, "JPEG", quality=91, subsampling=0, optimize=True)
    return out.getvalue()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*", help="only these pictures")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    if gameart.sheet(gameart.METAL) is None or gameart.game_font() is None:
        sys.exit("build/gameart is missing: without the art of the game the default theme has no frames.")
    STORE.mkdir(parents=True, exist_ok=True)
    changed = []
    for name, draw in PICTURES.items():
        if args.names and name not in args.names:
            continue
        img, path = draw().convert("RGB"), STORE / f"{name}.jpg"
        if differs(img, path):
            changed.append(path.name)
            if not args.check:
                path.write_bytes(pack(img))
    word = "would change" if args.check else "renewed"
    print(f"{word}: {', '.join(changed)}" if changed else "all pictures are up to date")


if __name__ == "__main__":
    main()
