"""The pieces of the game's interface that UI/Skin.lua names: their size, and where a local export of the art has them.

The art belongs to Blizzard and is not part of this repository. Without the export (build/gameart, git-ignored) the
simulation knows the sizes and refuses unknown names, but paints nothing for them.
"""
import functools
import pathlib

from PIL import Image

EXPORT = pathlib.Path(__file__).resolve().parent.parent / "build/gameart"
METAL, METAL_H, METAL_V = (f"framegeneral/uiframemetal{part}2xc60" for part in ("", "horizontal", "vertical"))
DIAMOND, DIAMOND_V = "framegeneral/uiframediamondmetal2xc60", "framegeneral/uiframediamondmetalvertical2xc60"
TIP, TIP_V = "tooltips/uiframetooltipc60", "tooltips/uiframetooltipverticalc60"
DROPDOWN, RED, SEARCH = "common/commondropdown2xc60", "buttons/redbuttons2xc60", "shop/catalogshopc60"
SLIDER, THUMB, THUMB_V = "buttons/minimalsliderbarc60", "buttons/minimalscrollbarsmallproportionalc60", "buttons/minimalscrollbarsmallverticalc60"

# name: (sheet, (left, top, right, bottom), pixels per unit, tiling, slice margin)
ATLAS = {
    "UI-Frame-Metal-CornerTopLeft": (METAL, (193, 1, 383, 191), 2),
    "UI-Frame-Metal-CornerTopRight": (METAL, (193, 193, 383, 383), 2),
    "UI-Frame-Metal-CornerBottomLeft": (METAL, (1, 1, 191, 201), 2),
    "UI-Frame-Metal-CornerBottomRight": (METAL, (1, 203, 191, 403), 2),
    "_UI-Frame-Metal-EdgeTop": (METAL_H, (0, 203, 256, 393), 2, "x"),
    "_UI-Frame-Metal-EdgeBottom": (METAL_H, (0, 1, 256, 201), 2, "x"),
    "!UI-Frame-Metal-EdgeLeft": (METAL_V, (1, 0, 191, 256), 2, "y"),
    "!UI-Frame-Metal-EdgeRight": (METAL_V, (193, 0, 383, 256), 2, "y"),
    "UI-Frame-DiamondMetal-CornerTopLeft": (DIAMOND, (1, 521, 129, 649), 2),
    "UI-Frame-DiamondMetal-CornerTopRight": (DIAMOND, (1, 651, 129, 779), 2),
    "UI-Frame-DiamondMetal-CornerBottomLeft": (DIAMOND, (1, 261, 129, 389), 2),
    "UI-Frame-DiamondMetal-CornerBottomRight": (DIAMOND, (1, 391, 129, 519), 2),
    "_UI-Frame-DiamondMetal-EdgeTop": (DIAMOND, (0, 131, 128, 259), 2, "x"),
    "_UI-Frame-DiamondMetal-EdgeBottom": (DIAMOND, (0, 1, 128, 129), 2, "x"),
    "!UI-Frame-DiamondMetal-EdgeLeft": (DIAMOND_V, (1, 0, 129, 128), 2, "y"),
    "!UI-Frame-DiamondMetal-EdgeRight": (DIAMOND_V, (131, 0, 259, 128), 2, "y"),
    "Tooltip-NineSlice-CornerTopLeft": (TIP, (1, 37, 8, 44), 1),
    "Tooltip-NineSlice-CornerTopRight": (TIP, (1, 46, 8, 53), 1),
    "Tooltip-NineSlice-CornerBottomLeft": (TIP, (1, 19, 8, 26), 1),
    "Tooltip-NineSlice-CornerBottomRight": (TIP, (1, 28, 8, 35), 1),
    "_Tooltip-NineSlice-EdgeTop": (TIP, (0, 10, 16, 17), 1, "x"),
    "_Tooltip-NineSlice-EdgeBottom": (TIP, (0, 1, 16, 8), 1, "x"),
    "!Tooltip-NineSlice-EdgeLeft": (TIP_V, (1, 0, 8, 16), 1, "y"),
    "!Tooltip-NineSlice-EdgeRight": (TIP_V, (10, 0, 17, 16), 1, "y"),
    "Tooltip-NineSlice-Center": ("tooltips/uiframetooltipbackgroundc60", (0, 0, 64, 64), 1),
    "common-dropdown-bg": (DROPDOWN, (183, 1, 319, 137), 2, None, 24),
    "common-dropdown-c-button": (DROPDOWN, (431, 1, 509, 79), 2),
    "common-dropdown-c-button-hover-1": (DROPDOWN, (401, 85, 479, 163), 2),
    "common-search-border-left": (SEARCH, (227, 1, 243, 41), 2),
    "common-search-border-middle": (SEARCH, (1, 1, 225, 41), 2),
    "common-search-border-right": (SEARCH, (1, 43, 17, 83), 2),
    "RedButton-Exit": (RED, (67, 1, 131, 65), 2),
    "RedButton-Exit-Pressed": (RED, (67, 133, 131, 197), 2),
    "RedButton-Condense": (RED, (1, 1, 65, 65), 2),
    "RedButton-Condense-Pressed": (RED, (1, 133, 65, 197), 2),
    "RedButton-Highlight": (RED, (199, 1, 263, 65), 2),
    "checkbox-minimal": ("common/minimalcheckboxc60", (1, 1, 31, 30), 1),
    "checkmark-minimal": ("common/minimalcheckbox", (1, 32, 31, 61), 1),
    "Minimal_SliderBar_Left": (SLIDER, (14, 41, 25, 58), 1),
    "Minimal_SliderBar_Right": (SLIDER, (1, 62, 12, 79), 1),
    "_Minimal_SliderBar_Middle": (SLIDER, (0, 1, 1, 18), 1),
    "Minimal_SliderBar_Button": (SLIDER, (1, 20, 21, 39), 1),
    "minimal-scrollbar-small-thumb-top": (THUMB, (20, 54, 28, 62), 1),
    "minimal-scrollbar-small-thumb-middle": (THUMB_V, (11, 1, 19, 716), 1),
    "minimal-scrollbar-small-thumb-bottom": (THUMB, (39, 31, 47, 39), 1),
}


def size(name):
    """Width and height of an atlas piece in interface units, or None for a name the game does not have."""
    if name not in ATLAS:
        return None
    _, (left, top, right, bottom), density, *_ = ATLAS[name]
    return (right - left) / density, (bottom - top) / density


@functools.lru_cache(None)
def sheet(path):
    file = EXPORT / "interface" / f"{path}.png"
    return Image.open(file).convert("RGBA") if file.is_file() else None


@functools.lru_cache(4000)
def piece(name, width, height, scale):
    """The atlas piece in the given pixel size, tiled or sliced as the client does it; None without the export."""
    path, box, density, tiling, margin = (*ATLAS[name], None, None)[:5]
    src = sheet(path)
    if src is None:
        return None
    src = src.crop(box)
    zoom = scale / density
    if tiling:
        along = max(1, round((src.width if tiling == "x" else src.height) * zoom))
        tile = src.resize((along, height) if tiling == "x" else (width, along), Image.LANCZOS)
        out = Image.new("RGBA", (width, height))
        for at in range(0, width if tiling == "x" else height, along):
            out.paste(tile, (at, 0) if tiling == "x" else (0, at))
        return out
    if margin:
        m, d = margin * density, round(margin * scale)
        d = min(d, width // 2, height // 2)
        out = Image.new("RGBA", (width, height))
        xs = ((0, m, 0, d), (m, src.width - m, d, width - d), (src.width - m, src.width, width - d, width))
        ys = ((0, m, 0, d), (m, src.height - m, d, height - d), (src.height - m, src.height, height - d, height))
        for x0, x1, dx0, dx1 in xs:
            for y0, y1, dy0, dy1 in ys:
                if dx1 > dx0 and dy1 > dy0:
                    out.paste(src.crop((x0, y0, x1, y1)).resize((dx1 - dx0, dy1 - dy0), Image.LANCZOS), (dx0, dy0))
        return out
    return src.resize((width, height), Image.LANCZOS)


def file(name, coords, width, height):
    """A texture file of the game such as Interface\\Buttons\\UI-Panel-Button-Up, cut to its texture coordinates."""
    src = sheet(name.replace("\\", "/").lower().removeprefix("interface/"))
    if src is None:
        return None
    left, right, top, bottom = coords or (0, 1, 0, 1)
    box = tuple(round(v) for v in (left * src.width, top * src.height, right * src.width, bottom * src.height))
    return src.crop(box).resize((width, height), Image.LANCZOS)


def game_font():
    path = EXPORT / "FRIZQT__.TTF"
    return path if path.is_file() else None
