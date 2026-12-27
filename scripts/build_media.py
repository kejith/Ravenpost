#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow", "numpy", "soundfile", "fonttools"]
# ///
"""Draws the textures and synthesizes the sounds of the addon, apart from the logo (build_logo.py). All art is original.

    uv run scripts/build_media.py [--font path/to/Inter[opsz,wght].ttf]

The fonts are only rebuilt when the variable Inter font (SIL Open Font License) is passed.
"""
import argparse
import math
import pathlib

import numpy as np
import soundfile
from PIL import Image, ImageChops, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "Media"
SS = 8  # supersampling
WHITE = (255, 255, 255, 255)
CLEAR = (255, 255, 255, 0)


def save(img, name):
    path = MEDIA / f"{name}.tga"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.convert("RGBA").save(path, compression=None)


def white(mask):
    """White texture with the mask as alpha: tinted in the game, no dark fringe."""
    img = Image.new("RGBA", mask.size, CLEAR)
    img.putalpha(mask)
    return img


def shape(size, draw_fn):
    m = Image.new("L", (size * SS, size * SS), 0)
    draw_fn(ImageDraw.Draw(m), SS)
    return m.resize((size, size), Image.LANCZOS)


# --- Surfaces -------------------------------------------------------------------------------------------------


def surfaces():
    save(white(shape(64, lambda d, s: d.ellipse((0, 0, 64 * s - 1, 64 * s - 1), fill=255))), "Circle")
    save(Image.new("RGBA", (8, 8), CLEAR), "Blank")


# --- Icons ----------------------------------------------------------------------------------------------------


def icon(name, fn, size=64):
    def run(d, s):
        k = s * size / 24  # icons are designed on a 24 unit grid

        class Pen:
            def line(self, *pts, w=2.0):
                p = [(x * k, y * k) for x, y in pts]
                d.line(p, fill=255, width=round(w * k), joint="curve")
                for x, y in p:
                    self.dot(x / k, y / k, w / 2)

            def dot(self, x, y, r):
                d.ellipse(((x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k), fill=255)

            def ring(self, x, y, r, w=2.0):
                d.ellipse(((x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k), outline=255, width=round(w * k))

            def arc(self, x, y, r, a, b, w=2.0):
                d.arc(((x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k), a, b, fill=255, width=round(w * k))

            def poly(self, *pts, v=255):
                d.polygon([(x * k, y * k) for x, y in pts], fill=v)

            def box(self, x0, y0, x1, y1, r=2.0, w=2.0, fill=None):
                d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), r * k, fill=fill, outline=255, width=round(w * k))

            def cut(self, x, y, r):
                d.ellipse(((x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k), fill=0)

        fn(Pen())

    save(white(shape(size, run)), f"Icons/{name}")


def icons():
    icon("Menu", lambda p: [p.line((4, y), (20, y)) for y in (7, 12, 17)])
    icon("Close", lambda p: (p.line((6, 6), (18, 18)), p.line((18, 6), (6, 18))))
    icon("CloseAll", lambda p: (p.line((8.5, 4), (20, 4), (20, 15.5)), p.box(4, 8, 16, 20), p.line((7.5, 11.5), (12.5, 16.5)), p.line((12.5, 11.5), (7.5, 16.5))))
    icon("Minimize", lambda p: p.line((6, 17), (18, 17)))
    icon("Back", lambda p: (p.line((20, 12), (5, 12)), p.line((11, 5.5), (4.5, 12), (11, 18.5))))
    icon("Search", lambda p: (p.ring(10.5, 10.5, 6.5), p.line((15.5, 15.5), (20, 20), w=2.4)))
    icon("More", lambda p: [p.dot(12, y, 1.8) for y in (5.5, 12, 18.5)])
    icon("Send", lambda p: (p.line((12, 19), (12, 6), w=2.6), p.line((6, 11.5), (12, 5.5), (18, 11.5), w=2.6)))
    icon("Smile", lambda p: (p.ring(12, 12, 9), p.dot(9, 10, 1.3), p.dot(15, 10, 1.3), p.arc(12, 12, 5, 20, 160)))
    icon("Reply", lambda p: (p.line((9.5, 6), (4, 11), (9.5, 16)), p.line((4.5, 11), (14, 11), (18, 13), (20, 18))))
    icon("Copy", lambda p: (p.box(8, 8, 20, 20), p.line((5, 15), (4.5, 5), (15, 4.5))))
    icon("Trash", lambda p: (p.line((4, 6.5), (20, 6.5)), p.line((9, 6), (9.5, 3.5), (14.5, 3.5), (15, 6)), p.line((6, 7), (7, 20), (17, 20), (18, 7)), p.line((10.3, 10.5), (10.5, 16.5), w=1.6), p.line((13.7, 10.5), (13.5, 16.5), w=1.6)))
    icon("Pin", lambda p: (p.poly((9, 3), (15, 3), (14.4, 10), (18, 14), (6, 14), (9.6, 10)), p.line((12, 14), (12, 21.5), w=1.8)))
    icon("Mute", lambda p: (p.poly((3, 9), (7, 9), (12, 4.5), (12, 19.5), (7, 15), (3, 15)), p.line((15.5, 9.5), (20.5, 14.5), w=1.9), p.line((20.5, 9.5), (15.5, 14.5), w=1.9)))
    icon("Bell", lambda p: (p.poly((5, 17), (7, 14), (7, 10), (8.5, 6.6), (12, 5), (15.5, 6.6), (17, 10), (17, 14), (19, 17)), p.dot(12, 4.6, 1.4), p.dot(12, 19.3, 2)))
    icon("PopOut", lambda p: (p.line((13, 5), (5, 5), (5, 19), (19, 19), (19, 11)), p.line((11.5, 12.5), (19.5, 4.5)), p.line((15.5, 4), (20, 4), (20, 8.5))))
    icon("Edit", lambda p: (p.line((4.5, 19.5), (5.5, 15), (16, 4.5), (19.5, 8), (9, 18.5), (4.5, 19.5)), p.line((13.5, 7), (17, 10.5))))
    icon("Info", lambda p: (p.ring(12, 12, 9), p.dot(12, 7.8, 1.3), p.line((12, 11.5), (12, 16.5))))
    icon("Archive", lambda p: (p.box(3.5, 4, 20.5, 9, 1), p.line((5.5, 9.5), (5.5, 20), (18.5, 20), (18.5, 9.5)), p.line((10, 13), (14, 13))))

    def gear(p):
        for i in range(8):
            a = math.pi / 4 * i
            p.line((12 + 6 * math.cos(a), 12 + 6 * math.sin(a)), (12 + 8.4 * math.cos(a), 12 + 8.4 * math.sin(a)), w=3.6)
        p.dot(12, 12, 7)
        p.cut(12, 12, 3)

    icon("Settings", gear)
    icon("Down", lambda p: p.line((5.5, 9), (12, 15.5), (18.5, 9), w=2.4))
    icon("Up", lambda p: p.line((5.5, 15), (12, 8.5), (18.5, 15), w=2.4))
    icon("Clock", lambda p: (p.ring(12, 12, 8), p.line((12, 7.5), (12, 12), (15.2, 13.6))))
    icon("Check", lambda p: p.line((5, 12.5), (10, 17.5), (19.5, 7), w=2.2))
    icon("CheckDouble", lambda p: (p.line((1.8, 12.5), (6.6, 17.5), (15.5, 7), w=2.2), p.line((11.2, 16.6), (12.2, 17.5), (21.8, 7), w=2.2)))
    icon("Failed", lambda p: (p.dot(12, 12, 9), p.cut(12, 17, 1.5), [p.cut(12, 7 + i * 0.25, 1.3) for i in range(26)]))
    icon("Add", lambda p: (p.line((12, 5), (12, 19)), p.line((5, 12), (19, 12))))
    icon("People", lambda p: (p.dot(9, 8, 3.6), p.poly((2.5, 19), (3.5, 15), (6, 13.2), (12, 13.2), (14.5, 15), (15.5, 19)), p.dot(17, 9, 2.7), p.poly((16, 13.6), (19.5, 13.8), (21.5, 16), (22, 19), (17, 19))))
    icon("Person", lambda p: (p.dot(12, 8, 4.2), p.poly((4, 20), (5, 15.5), (8, 13.6), (16, 13.6), (19, 15.5), (20, 20))))
    icon("Hash", lambda p: (p.line((9.5, 4), (7.5, 20)), p.line((16.5, 4), (14.5, 20)), p.line((4.5, 9), (20, 9)), p.line((4, 15), (19.5, 15))))
    icon("Shield", lambda p: p.poly((12, 2.5), (20, 5.5), (19.5, 13), (16.5, 18), (12, 21.5), (7.5, 18), (4.5, 13), (4, 5.5)))
    icon("Lock", lambda p: (p.box(5, 10.5, 19, 20.5, 2, fill=255), p.arc(12, 10.5, 4.6, 180, 360, w=2.2)))
    icon("Link", lambda p: (p.line((10, 14), (14, 10)), p.line((11, 7), (14, 4.5), (18, 5), (19.5, 9), (17, 12.5)), p.line((13, 17), (10, 19.5), (6, 19), (4.5, 15), (7, 11.5))))
    icon("Eraser", lambda p: (p.line((4, 14), (13, 5), (20, 12), (12, 20), (8, 20), (4, 14)), p.line((9, 9.5), (16, 16)), p.line((12, 20), (20, 20))))
    icon("Bolt", lambda p: p.poly((13.5, 2.5), (5, 13.5), (11, 13.5), (10, 21.5), (19, 10), (12.8, 10)))
    icon("Moon", lambda p: (p.dot(11, 12, 8.5), p.cut(15.5, 9, 7)))


# --- Emoji ----------------------------------------------------------------------------------------------------

DARK = (74, 48, 20, 255)


def emoji(name, fn):
    n = 64 * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    fn(ImageDraw.Draw(img), n / 32, img)
    save(img.resize((64, 64), Image.LANCZOS), f"Emoji/{name}")


def ell(d, k, x, y, rx, ry=None, fill=DARK):
    ry = ry or rx
    d.ellipse(((x - rx) * k, (y - ry) * k, (x + rx) * k, (y + ry) * k), fill=fill)


def stroke(d, k, pts, w, fill=DARK):
    d.line([(x * k, y * k) for x, y in pts], fill=fill, width=round(w * k), joint="curve")
    for x, y in (pts[0], pts[-1]):
        ell(d, k, x, y, w / 2, fill=fill)


def arc(d, k, x, y, r, a, b, w=2, fill=DARK):
    pts = [(x + r * math.cos(math.radians(a + (b - a) * i / 24)), y + r * math.sin(math.radians(a + (b - a) * i / 24))) for i in range(25)]
    stroke(d, k, pts, w, fill)


def poly(d, k, pts, fill):
    d.polygon([(x * k, y * k) for x, y in pts], fill=fill)


def heart_pts(cx, cy, s):
    out = []
    for i in range(72):
        t = math.tau * i / 72
        out.append((cx + s * 16 * math.sin(t) ** 3, cy - s * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))))
    return out


def face(eyes, mouth, color=(255, 204, 61), extra=None):
    def run(d, k, img):
        low = tuple(int(c * 0.86) for c in color) + (255,)
        ell(d, k, 16, 16, 14.5, fill=low)
        ell(d, k, 16, 15.4, 14, fill=color + (255,))
        eyes(d, k)
        mouth(d, k)
        if extra:
            extra(d, k)

    return run


def emojis():
    dots = lambda d, k: (ell(d, k, 11, 13, 1.9, 2.5), ell(d, k, 21, 13, 1.9, 2.5))
    happy = lambda d, k: (arc(d, k, 10.6, 14, 2.8, 190, 350), arc(d, k, 21.4, 14, 2.8, 190, 350))
    big = lambda d, k: (d.pieslice((8 * k, 9 * k, 24 * k, 26 * k), 0, 180, fill=DARK), d.pieslice((11 * k, 20 * k, 21 * k, 28 * k), 180, 360, fill=(235, 90, 90, 255)))
    smile = lambda d, k: arc(d, k, 16, 15, 7, 25, 155)
    frown = lambda d, k: arc(d, k, 16, 26, 6, 215, 325)
    flat = lambda d, k: stroke(d, k, [(11, 21.5), (21, 21.5)], 2)
    TEAR = (92, 170, 240, 255)
    RED = (229, 62, 74, 255)

    emoji("smile", face(dots, smile))
    emoji("grin", face(dots, big))
    emoji("laugh", face(happy, big, extra=lambda d, k: (ell(d, k, 4.5, 17.5, 2.4, 3.2, TEAR), ell(d, k, 27.5, 17.5, 2.4, 3.2, TEAR))))
    emoji("wink", face(lambda d, k: (ell(d, k, 11, 13, 1.9, 2.5), arc(d, k, 21, 14.5, 3, 200, 340)), smile))
    emoji("tongue", face(dots, lambda d, k: (smile(d, k), d.rounded_rectangle((15 * k, 21 * k, 21 * k, 28 * k), 3 * k, fill=(240, 98, 110, 255)))))
    emoji("cool", face(lambda d, k: (d.rounded_rectangle((5 * k, 10 * k, 15 * k, 16.5 * k), 2.6 * k, fill=(38, 38, 48, 255)), d.rounded_rectangle((17 * k, 10 * k, 27 * k, 16.5 * k), 2.6 * k, fill=(38, 38, 48, 255)), stroke(d, k, [(4, 11), (28, 11)], 1.8, (38, 38, 48, 255))), smile))
    emoji("sad", face(dots, frown))
    emoji("cry", face(happy, frown, extra=lambda d, k: (d.rounded_rectangle((8.8 * k, 15 * k, 12 * k, 28 * k), 1.5 * k, fill=TEAR), d.rounded_rectangle((20 * k, 15 * k, 23.2 * k, 28 * k), 1.5 * k, fill=TEAR))))
    emoji("angry", face(lambda d, k: (dots(d, k), stroke(d, k, [(7.5, 8.5), (13.5, 11.2)], 2), stroke(d, k, [(24.5, 8.5), (18.5, 11.2)], 2)), frown, (245, 118, 78)))
    emoji("wow", face(dots, lambda d, k: ell(d, k, 16, 22.3, 3.1, 4)))
    emoji("neutral", face(dots, flat))
    emoji("unsure", face(dots, lambda d, k: stroke(d, k, [(11, 23), (21, 19.8)], 2)))
    emoji("love", face(lambda d, k: (poly(d, k, heart_pts(10.4, 12.8, 0.26), RED), poly(d, k, heart_pts(21.6, 12.8, 0.26), RED)), big))
    emoji("kiss", face(lambda d, k: (ell(d, k, 11, 13, 1.9, 2.5), arc(d, k, 21, 14.5, 3, 200, 340)), lambda d, k: poly(d, k, heart_pts(17, 22, 0.24), RED)))
    emoji("sleepy", face(lambda d, k: (arc(d, k, 10.6, 12.5, 2.8, 20, 160), arc(d, k, 21.4, 12.5, 2.8, 20, 160)), lambda d, k: ell(d, k, 16, 22, 2.4, 2.8), (150, 190, 240)))
    emoji("devil", lambda d, k, img: (poly(d, k, [(4, 1), (11, 5), (5, 11)], (120, 60, 170, 255)), poly(d, k, [(28, 1), (21, 5), (27, 11)], (120, 60, 170, 255)), face(lambda d2, k2: (dots(d2, k2), stroke(d2, k2, [(7.5, 8.5), (13.5, 11.2)], 2), stroke(d2, k2, [(24.5, 8.5), (18.5, 11.2)], 2)), smile, (165, 100, 215))(d, k, img)))

    def skull(d, k, img):
        bone, hole = (236, 232, 222, 255), (52, 48, 56, 255)
        ell(d, k, 16, 13.5, 12, 11.5, bone)
        d.rounded_rectangle((9.5 * k, 19 * k, 22.5 * k, 29 * k), 3 * k, fill=bone)
        ell(d, k, 11.3, 14.5, 3.2, 3.6, hole), ell(d, k, 20.7, 14.5, 3.2, 3.6, hole)
        poly(d, k, [(16, 17.5), (14.4, 21), (17.6, 21)], hole)
        for x in (13, 16, 19):
            stroke(d, k, [(x, 24.5), (x, 28)], 1.1, hole)

    emoji("skull", skull)
    emoji("heart", lambda d, k, img: poly(d, k, heart_pts(16, 14.8, 0.86), RED))
    emoji("broken", lambda d, k, img: (poly(d, k, heart_pts(16, 14.8, 0.86), RED), d.line([(x * k, y * k) for x, y in [(16, 4), (13, 11), (18.5, 15), (14, 20), (16.5, 30)]], fill=(0, 0, 0, 0), width=round(2.2 * k), joint="curve")))

    def thumb(up):
        def run(d, k, img):
            skin, shade = (255, 204, 61, 255), (219, 165, 38, 255)
            d.rounded_rectangle((2.5 * k, 14 * k, 8.5 * k, 28.5 * k), 1.6 * k, fill=(76, 134, 214, 255))
            poly(d, k, [(10, 15), (14.5, 8.5), (15, 3.5), (17.5, 2.6), (20, 5), (19.8, 9), (18.6, 13), (27, 13), (27, 28), (13, 28), (10, 26.5)], skin)
            for i in range(4):
                y = 12.6 + i * 4
                d.rounded_rectangle((18.5 * k, y * k, (29.5 - i * 0.8) * k, (y + 4) * k), 2 * k, fill=skin)
                if i:
                    stroke(d, k, [(20.5, y), (28 - i * 0.8, y)], 0.7, shade)
            if not up:
                flipped = img.transpose(Image.FLIP_TOP_BOTTOM)
                img.paste(flipped, (0, 0))

        return run

    emoji("up", thumb(True))
    emoji("down", thumb(False))

    def fire(d, k, img):
        poly(d, k, [(16, 1.5), (19, 7), (24.5, 12), (27, 19), (24.5, 26.5), (19, 30.5), (12.5, 30.5), (7, 26.5), (5, 19.5), (7.5, 13), (10, 15.5), (11, 9)], (240, 98, 42, 255))
        poly(d, k, [(16.5, 13), (20.8, 19), (21.5, 24), (18.8, 29), (13.4, 29), (10.5, 24.5), (12, 19.5), (14, 21)], (255, 200, 60, 255))

    emoji("fire", fire)

    def star(d, k, img):
        pts = [(16 + (15 if i % 2 == 0 else 6.4) * math.sin(math.pi * i / 5), 17 - (15 if i % 2 == 0 else 6.4) * math.cos(math.pi * i / 5)) for i in range(10)]
        poly(d, k, pts, (255, 196, 46, 255))

    emoji("star", star)
    emoji("yes", lambda d, k, img: (d.rounded_rectangle((2 * k, 2 * k, 30 * k, 30 * k), 7 * k, fill=(70, 176, 92, 255)), stroke(d, k, [(8.5, 16.5), (14, 22), (24, 10.5)], 3.6, WHITE)))
    emoji("no", lambda d, k, img: (d.rounded_rectangle((2 * k, 2 * k, 30 * k, 30 * k), 7 * k, fill=(222, 70, 70, 255)), stroke(d, k, [(10, 10), (22, 22)], 3.6, WHITE), stroke(d, k, [(22, 10), (10, 22)], 3.6, WHITE)))
    emoji("coin", lambda d, k, img: (ell(d, k, 16, 16, 14, fill=(196, 140, 28, 255)), ell(d, k, 16, 15.4, 13, fill=(255, 208, 74, 255)), ell(d, k, 16, 15.6, 9.6, fill=(230, 172, 44, 255)), stroke(d, k, [(16, 10), (16, 21)], 2.6, (255, 232, 150, 255))))

    def sword(d, k, img):
        steel, edge, wood = (206, 214, 226, 255), (150, 162, 180, 255), (128, 80, 44, 255)
        poly(d, k, [(29.5, 2.5), (29, 8), (13.5, 23), (9, 18.5), (24, 3)], steel)
        poly(d, k, [(29.5, 2.5), (29, 8), (13.5, 23), (11.2, 20.8)], edge)
        stroke(d, k, [(6.5, 15.5), (16.5, 25.5)], 3, (222, 170, 58, 255))
        stroke(d, k, [(9.5, 22.5), (4.5, 27.5)], 3.4, wood)

    emoji("sword", sword)
    emoji("shield", lambda d, k, img: (poly(d, k, [(16, 1.5), (28, 5.5), (27, 17), (23, 25), (16, 30.5), (9, 25), (5, 17), (4, 5.5)], (222, 170, 58, 255)), poly(d, k, [(16, 5), (25, 8), (24.2, 16.5), (21, 23), (16, 27), (11, 23), (7.8, 16.5), (7, 8)], (62, 104, 180, 255)), poly(d, k, [(16, 5), (25, 8), (24.2, 16.5), (21, 23), (16, 27)], (84, 130, 210, 255))))

    def beer(d, k, img):
        arc(d, k, 24, 18, 5, -80, 80, 2.6, (216, 170, 96, 255))
        d.rounded_rectangle((5 * k, 8 * k, 24 * k, 30 * k), 3 * k, fill=(240, 172, 44, 255))
        for x in (10, 14.5, 19):
            stroke(d, k, [(x, 14), (x, 26)], 1.4, (255, 206, 104, 255))
        for x, y, r in ((7.5, 8, 4), (13, 6, 4.6), (19, 7, 4.4), (23, 9, 3)):
            ell(d, k, x, y, r, fill=(252, 248, 238, 255))

    emoji("beer", beer)
    emoji("potion", lambda d, k, img: (d.rounded_rectangle((12 * k, 2 * k, 20 * k, 6.5 * k), 1.4 * k, fill=(150, 98, 56, 255)), d.rectangle((13 * k, 6 * k, 19 * k, 13 * k), fill=(200, 222, 236, 255)), ell(d, k, 16, 20.5, 10, fill=(200, 222, 236, 255)), d.pieslice((7.6 * k, 12 * k, 24.4 * k, 29 * k), -8, 188, fill=(214, 58, 84, 255)), ell(d, k, 12.5, 23, 1.6, fill=(255, 150, 165, 255))))
    emoji("gift", lambda d, k, img: (d.rounded_rectangle((4 * k, 14 * k, 28 * k, 30 * k), 2 * k, fill=(214, 66, 82, 255)), d.rounded_rectangle((2.5 * k, 9 * k, 29.5 * k, 15.5 * k), 1.6 * k, fill=(236, 92, 106, 255)), d.rectangle((13.6 * k, 9 * k, 18.4 * k, 30 * k), fill=(255, 208, 74, 255)), arc(d, k, 11.5, 6, 3.4, 60, 380, 2.2, (255, 208, 74, 255)), arc(d, k, 20.5, 6, 3.4, 160, 480, 2.2, (255, 208, 74, 255))))

    def clover(d, k, img):
        stroke(d, k, [(16, 17), (18, 24), (21, 30)], 2.2, (44, 120, 60, 255))
        for i in range(4):
            a = math.pi / 4 + i * math.pi / 2
            x, y = 16 + 7 * math.cos(a), 14.5 + 7 * math.sin(a)
            ell(d, k, x, y, 6.2, fill=(66, 168, 84, 255))
        ell(d, k, 16, 14.5, 2.2, fill=(130, 212, 130, 255))

    emoji("clover", clover)
    emoji("party", lambda d, k, img: (poly(d, k, [(3, 29.5), (9.5, 12), (20.5, 23)], (240, 178, 54, 255)), poly(d, k, [(6.2, 21), (11, 26.5), (7, 28), (4.6, 25.5)], (214, 80, 96, 255)), [ell(d, k, x, y, 1.8, fill=c) for x, y, c in ((16, 5, (92, 170, 240, 255)), (24, 9, (229, 62, 74, 255)), (28, 17, (70, 176, 92, 255)), (21, 16, (165, 100, 215, 255)), (27, 3, (255, 208, 74, 255)))]))


# --- Sounds ---------------------------------------------------------------------------------------------------

RATE = 44100


def tone(freqs, length, decay, glide=0.0, harmonics=((1, 1.0),)):
    t = np.arange(int(RATE * length)) / RATE
    out = np.zeros_like(t)
    for start, f in freqs:
        local = np.clip(t - start, 0, None)
        env = np.where(t >= start, np.exp(-local * decay) * np.minimum(local * 400, 1), 0)
        phase = 2 * np.pi * (f * local + glide * local**2 / 2)
        for h, amp in harmonics:
            out += amp * env * np.sin(phase * h)
    out *= np.minimum((length - t) * 60, 1)
    return out / np.abs(out).max() * 0.55


def caw(length=0.62):
    """Two short calls of a raven: a rough voice with formants that sinks at the end of each call."""
    t = np.arange(int(RATE * length)) / RATE
    rng = np.random.default_rng(3)
    out = np.zeros_like(t)
    for start, span, pitch in ((0.0, 0.24, 1.0), (0.31, 0.28, 0.92)):
        x = np.clip((t - start) / span, 0, 1)
        env = np.where((t >= start) & (x < 1), np.sin(np.pi * x**0.6) ** 0.7, 0)
        f = pitch * (430 + 90 * np.sin(np.pi * x) - 120 * x)
        # A slow, irregular flutter of the voice makes it hoarse.
        flutter = np.interp(t, np.linspace(0, length, 90), rng.normal(0, 1, 90))
        phase = 2 * np.pi * np.cumsum(f * (1 + 0.035 * flutter)) / RATE
        voice = np.zeros_like(t)
        for h in range(1, 15):
            loud = np.exp(-(((f * h - 1250) / 420) ** 2)) + 0.55 * np.exp(-(((f * h - 2500) / 600) ** 2)) + 0.18 / h
            voice += loud * np.sin(phase * h)
        rasp = 0.62 + 0.38 * np.sign(np.sin(phase / 6)) * np.abs(np.sin(phase / 6)) ** 0.5
        out += env * voice * rasp
    noise = np.convolve(rng.normal(0, 1, len(t)), np.hanning(9) / 4, "same")
    out += noise * np.abs(out) * 0.18
    out *= np.minimum((length - t) * 60, 1)
    return out / np.abs(out).max() * 0.55


def flute(notes, length):
    """Soft notes one after the other, with breath and a little vibrato."""
    t = np.arange(int(RATE * length)) / RATE
    breath = np.convolve(np.random.default_rng(5).normal(0, 1, len(t)), np.hanning(25) / 12, "same")
    out = np.zeros_like(t)
    for start, span, f in notes:
        x = t - start
        env = np.clip(x / 0.035, 0, 1) * np.clip((start + span - t) / 0.12, 0, 1)
        phase = 2 * np.pi * f * x + 0.12 * np.sin(2 * np.pi * 5.5 * x)
        out += env * (np.sin(phase) + 0.22 * np.sin(2 * phase) + 0.07 * np.sin(3 * phase) + 0.05 * breath)
    # Held notes sound louder than the others, which fade right away.
    return out / np.abs(out).max() * 0.24


def sounds(only=None):
    bell = ((1, 1.0), (2.76, 0.35), (5.4, 0.12))
    string = tuple((h, 0.62 ** (h - 1)) for h in range(1, 7))
    todo = {
        "Pop": tone([(0, 420)], 0.22, 26, glide=2600),
        "Chime": tone([(0, 880), (0.09, 1318.5)], 0.9, 6.5, harmonics=bell),
        "Knock": tone([(0, 190), (0.13, 160)], 0.4, 34, harmonics=((1, 1.0), (2.3, 0.4))),
        "Droplet": tone([(0, 1250), (0.08, 940)], 0.4, 17, glide=-1500),
        "Raven": caw(),
        "Bell": tone([(0, 392)], 1.5, 3.4, harmonics=((0.5, 0.35), (1, 1.0), (1.19, 0.3), (2.0, 0.45), (2.74, 0.25), (4.1, 0.1))),
        "Harp": tone([(0, 523.3), (0.07, 659.3), (0.14, 784), (0.21, 1046.5)], 1.0, 5.5, harmonics=string),
        "Flute": flute([(0, 0.2, 784), (0.17, 0.42, 1174.7)], 0.62),
        "Glass": tone([(0, 2093), (0.06, 2637)], 0.7, 9, harmonics=((1, 1.0), (2.32, 0.4), (4.25, 0.15))),
        "Drum": tone([(0, 118), (0.16, 118), (0.27, 150)], 0.6, 15, glide=-60, harmonics=((1, 1.0), (1.59, 0.5), (2.14, 0.3), (2.9, 0.12))),
        "Sent": tone([(0, 640)], 0.14, 38, glide=3400) * 0.5,
    }
    for name, data in todo.items():
        if only and name not in only:
            continue
        soundfile.write(MEDIA / "Sounds" / f"{name}.ogg", data.astype("float32"), RATE, format="OGG", subtype="VORBIS")


def fonts(source):
    from fontTools.ttLib import TTFont
    from fontTools.varLib import instancer

    for style, wght in (("Regular", 430), ("SemiBold", 620)):
        font = instancer.instantiateVariableFont(TTFont(source), {"wght": wght, "opsz": 14})
        # Renamed as the license asks of modified versions that keep no reserved name.
        for rec in font["name"].names:
            if rec.nameID in (1, 4, 6, 16):
                rec.string = f"Ravenpost Inter {style}" if rec.nameID != 6 else f"RavenpostInter-{style}"
        font.save(MEDIA / "Fonts" / f"Inter-{style}.ttf")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--font")
    ap.add_argument("--sounds", nargs="+", metavar="NAME", help="only write these sounds")
    args = ap.parse_args()
    if args.sounds:
        sounds(args.sounds)
        raise SystemExit
    surfaces()
    icons()
    emojis()
    sounds()
    if args.font:
        fonts(args.font)
