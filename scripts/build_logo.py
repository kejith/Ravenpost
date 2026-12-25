#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow", "numpy"]
# ///
"""Draws the logo: a raven in front of the moon with a sealed letter in its beak. All art is original and made here.

    uv run scripts/build_logo.py

logo.png            square, for CurseForge and GitHub
Media/Logo.tga      the same, small, for the addon list of the game
Media/Minimap.tga   round, closer and with fewer details, for the minimap button
Media/Icons/Mark.tga  one color, for the title bar
"""
import math
import pathlib
import re

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
N = 2048  # everything is drawn this large and scaled down

# Shapes on a 100 unit grid, in the notation of SVG paths (absolute M, L, C, Z).
BODY = """M -6 106 C -4 84 3 66 12 52 C 18 37 29 25.5 43 22.5 C 53 20.4 61 22.5 66.5 27.5 L 67 48
C 65 52 63.5 54 63 56.5 L 66.5 63 L 59.5 61.5 L 62 70.5 L 55 68.5 L 58 79 L 50.5 76.5 L 54 88 L 47.5 85.5 C 50 92 52 99 53 106 Z"""
# The same head for one color, ending in feathers instead of the edge of a picture.
HEAD = """M 3 86 C 3 72 6 61 12 52 C 18 37 29 25.5 43 22.5 C 53 20.4 61 22.5 66.5 27.5 L 67 48 C 65 52 63.5 54 63 56.5
L 59 62 L 58.5 73 L 52 70 L 50 84 L 43 79 L 38 95 L 31 85 L 23 98 L 18.5 86 L 9 95 L 9.5 82 Z"""
UPPER = "M 60 26.5 C 68 24.5 80 27 88 35.5 C 92.5 40.5 93.5 46 91.5 51.5 C 89 46.5 84.5 43.8 78 43.2 C 71 42.6 65 43.2 58.5 44.5 Z"
LOWER = "M 58 44 C 66 43.4 76 43.6 84.5 49 C 78 52.6 69 53.2 61 51.5 Z"
SHINE = "M 63 28.8 C 71 27.6 80 30.2 86.5 37 C 79.5 33 71 31.6 63.5 32.6 Z"
CROWN = "M 13.5 53 C 19.5 38.5 30 27 43.5 24 C 52 22.2 58.5 23.4 63 26.6 C 53 25.6 43 27.6 34.5 33.4 C 26 39.2 19.5 46 13.5 53 Z"
FEATHERS = [
    "M 22 58 C 27 50 33 45.5 40 43 C 35.5 48.5 31.5 55 29.5 62.5 C 28 59.5 25.5 58 22 58 Z",
    "M 13 75 C 18 66 25 60.5 33 58 C 28.5 64 25 71.5 23.5 80 C 21.5 76.5 18 74.8 13 75 Z",
    "M 33 72 C 36.5 64.5 42 59.5 49 57 C 45 62.5 42.5 69 42 76.5 C 39.8 73.4 37 72 33 72 Z",
    "M 21 92 C 25.5 84 31.5 79 39 76.5 C 34.5 82 32 89 31.5 97 C 29 93.5 25.5 91.8 21 92 Z",
]


def points(path, move=lambda x, y: (x, y)):
    out, nums, at = [], [], (0, 0)
    for command, rest in re.findall(r"([MLCZ])([^MLCZ]*)", path):
        nums = [float(v) for v in rest.split()]
        pairs = list(zip(nums[::2], nums[1::2]))
        if command == "C":
            for i in range(0, len(pairs), 3):
                a, b, c = pairs[i : i + 3]
                for step in range(1, 41):
                    t = step / 40
                    k = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t**3)
                    out.append(tuple(sum(w * p[j] for w, p in zip(k, (at, a, b, c))) for j in (0, 1)))
                at = c
        elif command != "Z":
            out += pairs
            at = pairs[-1]
    return [move(x, y) for x, y in out]


class Canvas:
    """`zoom` and `shift` place the grid; colors are given from top to bottom of a shape or as one color."""

    def __init__(self, zoom=1.0, shift=(0.0, 0.0)):
        self.zoom, self.shift = zoom, shift
        self.img = Image.new("RGBA", (N, N), (0, 0, 0, 0))

    def at(self, x, y):
        return ((x - 50) * self.zoom + 50 + self.shift[0]) * N / 100, ((y - 50) * self.zoom + 50 + self.shift[1]) * N / 100

    def mask(self, pts):
        m = Image.new("L", (N, N), 0)
        ImageDraw.Draw(m).polygon(pts, fill=255)
        return m

    def shape(self, path, *colors, blur=0.0, clip=None, turn=None):
        def move(x, y):
            return self.at(*(turn(x, y) if turn else (x, y)))

        self.fill(self.mask(points(path, move)), *colors, blur=blur, clip=clip)

    def dot(self, x, y, r, *colors, blur=0.0):
        (cx, cy), k = self.at(x, y), r * self.zoom * N / 100
        self.fill(self.mask([(cx + k * math.cos(a * math.tau / 180), cy + k * math.sin(a * math.tau / 180)) for a in range(180)]), *colors, blur=blur)

    def line(self, pts, width, color, clip=None):
        m = Image.new("L", (N, N), 0)
        d, w = ImageDraw.Draw(m), width * self.zoom * N / 100
        p = [self.at(*q) for q in pts]
        d.line(p, fill=255, width=round(w), joint="curve")
        for x, y in (p[0], p[-1]):
            d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=255)
        self.fill(m, color, clip=clip)

    def fill(self, mask, *colors, blur=0.0, clip=None):
        if blur:
            mask = mask.filter(ImageFilter.GaussianBlur(blur * self.zoom * N / 100))
        if clip:
            mask = ImageChops.multiply(mask, clip)
        box = mask.getbbox()
        if not box:
            return
        colors = [rgba(c) for c in colors]
        if len(colors) == 1:
            colors *= 2
        ramp = np.linspace(0, len(colors) - 1, max(1, box[3] - box[1]))
        low = np.minimum(ramp.astype(int), len(colors) - 2)
        table = np.array(colors, float)
        rows = table[low] + (table[low + 1] - table[low]) * (ramp - low)[:, None]
        area = Image.fromarray(np.repeat(rows[:, None, :], box[2] - box[0], axis=1).round().astype("uint8"), "RGBA")
        area.putalpha(ImageChops.multiply(area.getchannel("A"), mask.crop(box)))
        layer = Image.new("RGBA", (N, N), (0, 0, 0, 0))
        layer.paste(area, box[:2])
        self.img.alpha_composite(layer)

    def glow(self, x, y, r, stops):
        """Radial gradient over everything; stops = [(0..1, color), ...]."""
        cx, cy = self.at(x, y)
        yy, xx = np.mgrid[0:N, 0:N]
        dist = np.hypot(xx - cx, yy - cy) / (r * self.zoom * N / 100)
        place = [s for s, _ in stops]
        bands = [np.interp(dist, place, [rgba(c)[i] for _, c in stops]) for i in range(4)]
        self.img.alpha_composite(Image.fromarray(np.stack(bands, -1).round().astype("uint8"), "RGBA"))


def rgba(c):
    if isinstance(c, tuple):
        return c
    return tuple(int(c[i : i + 2], 16) for i in range(0, 6, 2)) + ((int(c[6:8], 16),) if len(c) > 6 else (255,))


def tilted(cx, cy, degrees, scale=1.0):
    a = math.radians(degrees)
    return lambda x, y: (cx + scale * (x * math.cos(a) - y * math.sin(a)), cy + scale * (x * math.sin(a) + y * math.cos(a)))


def letter(c, cx, cy, degrees, scale, simple=False):
    t = tilted(cx, cy, degrees, scale)
    c.shape("M -19 -12 L 19 -12 L 19 14 L -19 14 Z", "00000090", blur=1.6, turn=t)
    c.shape("M -19 -13 L 19 -13 L 19 13 L -19 13 Z", "6b4a22", turn=t)
    c.shape("M -17.8 -11.8 L 17.8 -11.8 L 17.8 11.8 L -17.8 11.8 Z", "fff3d2", "ecd3a0", turn=t)
    if not simple:
        c.shape("M -17.8 11.8 L -3 -0.5 L 3 -0.5 L 17.8 11.8 Z", "e6cb94", "f6e3b8", turn=t)
        for side in (-1, 1):
            c.line([t(side * 17.8, 11.8), t(side * 3, -0.5)], 0.9 * scale, "a9854b")
    c.shape("M -17.8 -11.8 L 17.8 -11.8 L 0 4.6 Z", "fffaea", "f3dfb3", turn=t)
    for side in (-1, 1):
        c.line([t(side * 17.8, -11.8), t(0, 4.6)], (1.7 if simple else 1.1) * scale, "9c783f")
    x, y = t(0, 2.6)
    r = (7.4 if simple else 5.9) * scale
    c.dot(x + 0.3, y + 0.7, r, "00000070", blur=0.7)
    c.dot(x, y, r, "e2382c", "a01410", "6d0a08")
    if not simple:
        c.dot(x, y, r * 0.7, "8d100d", "c4261d")
        # A feather pressed into the wax.
        c.line([(x - 1.9 * scale, y + 2.3 * scale), (x + 1.9 * scale, y - 2.3 * scale)], 0.9 * scale, "ffb39a")


def raven(c, simple=False):
    c.shape(LOWER, "3a3c48", "15161c")
    # Held by its upper edge: in front of the lower half of the beak, behind the upper one.
    letter(c, 76.5, 57.5, 11, 0.92 if simple else 0.86, simple)
    body = c.mask(points(BODY, c.at))
    c.shape(BODY, "343b4e", "1b1e2a", "0f1017", "0b0b10")
    c.shape(CROWN, "9fb4dc", "4a5878", clip=body)
    if not simple:
        for f in FEATHERS:
            c.shape(f, "46526e", "1b1f2b", clip=body)
    c.shape(UPPER, "5a5e6e", "26272f", "101116")
    c.shape(SHINE, "d5dcef", "7d859c")
    r = 5.4 if simple else 4.5
    c.dot(52.5, 34.5, r, "07070a")
    c.dot(52.5, 34.5, r * 0.8, "ffe07a", "f09a1a")
    c.dot(53.1, 34.7, r * 0.42, "07070a")
    c.dot(51.4, 33.0, r * 0.2, "ffffff")


SKY = [(0, "fff2bd"), (0.45, "ffd873"), (0.72, "f0a637"), (0.9, "c9701f"), (1.0, "8c3d14"), (1.35, "3b1710"), (2.0, "1a0b0a")]
BRONZE = ["f7dc9c", "b9813a", "6d431b", "a8743a", "5a3516"]


def square():
    c = Canvas(zoom=0.94, shift=(-1.5, 0))
    c.glow(56, 45, 44, SKY)
    raven(c)
    c.zoom, c.shift = 1, (0, 0)

    def frame(out, inner, *colors):
        m = Image.new("L", (N, N), 0)
        d, k = ImageDraw.Draw(m), N / 100
        d.rounded_rectangle((out * k, out * k, N - out * k - 1, N - out * k - 1), (9 - out * 0.7) * k, fill=255)
        d.rounded_rectangle((inner * k, inner * k, N - inner * k - 1, N - inner * k - 1), (9 - inner * 0.7) * k, fill=0)
        c.fill(m, *colors)

    frame(4.6, 5.8, "00000080")
    frame(0, 5.0, "1a0e07")
    frame(0.8, 4.2, *BRONZE)
    frame(1.9, 2.5, "ffeec080", "ffd98a30")
    m = Image.new("L", (N, N), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, N - 1, N - 1), 9 * N / 100, fill=255)
    c.img.putalpha(ImageChops.multiply(c.img.getchannel("A"), m))
    return c.img


def disc():
    c = Canvas(zoom=0.86, shift=(-3, 2))
    c.glow(56, 45, 52, SKY)
    raven(c, simple=True)
    c.zoom, c.shift = 1, (0, 0)

    def ring(out, inner, *colors):
        m = c.mask([(N / 2 + out * N / 100 * math.cos(a * math.tau / 720), N / 2 + out * N / 100 * math.sin(a * math.tau / 720)) for a in range(720)])
        cut = c.mask([(N / 2 + inner * N / 100 * math.cos(a * math.tau / 720), N / 2 + inner * N / 100 * math.sin(a * math.tau / 720)) for a in range(720)])
        c.fill(ImageChops.subtract(m, cut), *colors)

    ring(50, 41.5, "160b06")
    ring(48, 43, *BRONZE)
    outer = Image.new("L", (N, N), 0)
    ImageDraw.Draw(outer).ellipse((0, 0, N - 1, N - 1), fill=255)
    c.img.putalpha(ImageChops.multiply(c.img.getchannel("A"), outer))
    return c.img


def mark():
    """White silhouette: the head with an open eye, and the letter set off by a gap."""
    c = Canvas(zoom=0.99, shift=(-0.5, -8))
    t = tilted(77, 61, 11, 1.02)
    m = c.mask(points(HEAD, c.at))
    for path in (UPPER, LOWER):
        m = ImageChops.lighter(m, c.mask(points(path, c.at)))

    def cut(pts):
        return ImageChops.subtract(m, c.mask(pts))

    m = cut(points("M -22 -15 L 22 -15 L 22 17 L -22 17 Z", lambda x, y: c.at(*t(x, y))))
    m = ImageChops.lighter(m, c.mask(points("M -18 -11 L 18 -11 L 18 13 L -18 13 Z", lambda x, y: c.at(*t(x, y)))))
    beak = c.mask(points(UPPER, c.at))
    gap = beak.filter(ImageFilter.MaxFilter(9)).resize((N // 8, N // 8)).filter(ImageFilter.MaxFilter(7)).resize((N, N)).point(lambda v: 255 if v > 127 else 0)
    below = c.mask([c.at(66, 30), c.at(110, 30), c.at(110, 90), c.at(66, 90)])
    m = ImageChops.lighter(ImageChops.subtract(m, ImageChops.multiply(gap, below)), beak)
    d = ImageDraw.Draw(m)
    d.line([c.at(*t(*p)) for p in ((-18, -10), (0, 5), (18, -10))], fill=0, width=round(3.6 * N / 100), joint="curve")
    x, y = c.at(51.5, 35)
    r = 5 * N / 100
    d.ellipse((x - r, y - r, x + r, y + r), fill=0)
    img = Image.new("RGBA", (N, N), (255, 255, 255, 0))
    img.putalpha(m)
    return img


def save(img, size, path):
    # Scaled with premultiplied alpha, so that no dark fringe appears at the edges.
    small = img.convert("RGBa").resize((size, size), Image.LANCZOS).convert("RGBA")
    if path == "Media/Icons/Mark.tga":
        small = Image.merge("RGBA", [Image.new("L", small.size, 255)] * 3 + [small.getchannel("A")])
    small.save(ROOT / path, **({"compression": None} if path.endswith(".tga") else {"optimize": True}))


if __name__ == "__main__":
    big = square()
    save(big, 512, "logo.png")
    save(big, 128, "Media/Logo.tga")
    save(disc(), 128, "Media/Minimap.tga")
    save(mark(), 64, "Media/Icons/Mark.tga")
