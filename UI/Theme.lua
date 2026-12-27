-- Colors, fonts and the registry that repaints everything when the theme changes.
local _, ns = ...
local L = ns.L

local Theme = {}
ns.Theme = Theme

local function rgb(hex, a)
    return {
        tonumber(hex:sub(1, 2), 16) / 255,
        tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255,
        a or 1,
    }
end

Theme.ORDER = { "forever", "stone", "night", "day", "fel" }
Theme.NAMES = {
    forever = L["WoW Forever"],
    night = L["Night"],
    day = L["Day"],
    stone = L["Dark stone"],
    fel = L["Fel"],
}

-- `window` fills a whole window, `cover` a panel lying over other content and `page` the settings. Solid unless given.
local PALETTES = {
    -- The game's own windows: their frames, buttons and font (see Skin.lua) over a dark, translucent surface. Areas inside
    -- the window only tint it, so the opacity of `window` is what shows.
    forever = {
        native = true,
        window = rgb("0d0a07", 0.78),
        cover = rgb("17110b"),
        page = rgb("000000", 0.18),
        bg = rgb("000000", 0.18),
        list = rgb("000000", 0),
        bar = rgb("000000", 0),
        header = rgb("4a3018", 0.22),
        field = rgb("000000", 0.4),
        hover = rgb("ffd100", 0.08),
        selected = rgb("ffd100", 0.16),
        line = rgb("8a6234", 0.5),
        inb = rgb("1f1811", 0.85),
        outb = rgb("4b3012", 0.85),
        text = rgb("ffffff"),
        muted = rgb("b8aa94"),
        outText = rgb("ffffff"),
        outMuted = rgb("d6bd8e"),
        selText = rgb("ffd100"),
        selMuted = rgb("d9c9a4"),
        accent = rgb("ffd100"),
        onAccent = rgb("ffd100"),
        button = rgb("7d0f0a"),
        quiet = rgb("5c4730"),
        service = rgb("120d08", 0.85),
        danger = rgb("ff5a4d"),
        online = rgb("4fd04a"),
        menu = rgb("0e0a07", 0.94),
        inEdge = rgb("5a4429", 0.8),
        outEdge = rgb("8f6a38", 0.9),
        buttonEdge = rgb("b48c4c"),
        border = rgb("6e4e2b"),
        borderHi = rgb("c79c52"),
        ghost = rgb("1c150e", 0.8),
        knob = rgb("ffffff"),
        link = "ffffcf70",
        outLink = "ffffe3a8",
    },
    -- The look of the author's other addons.
    stone = {
        bg = rgb("0b0907"),
        list = rgb("110e0a"),
        bar = rgb("16120d"),
        header = rgb("14100c"),
        field = rgb("0b0907"),
        hover = rgb("241d12"),
        selected = rgb("33270c"),
        line = rgb("2f271e"),
        inb = rgb("1c1610"),
        outb = rgb("38290f"),
        text = rgb("f1eadd"),
        muted = rgb("a8998a"),
        outText = rgb("f8f1e2"),
        outMuted = rgb("c4a970"),
        selText = rgb("ffd100"),
        selMuted = rgb("c9b68d"),
        accent = rgb("ffd100"),
        onAccent = rgb("ffd100"),
        button = rgb("6e1915"),
        quiet = rgb("4a3922"),
        service = rgb("19140f", 0.94),
        danger = rgb("f05454"),
        online = rgb("5fce5a"),
        menu = rgb("14100c"),
        inEdge = rgb("33291d"),
        outEdge = rgb("6b5124"),
        buttonEdge = rgb("9a7840"),
        border = rgb("5c4628"),
        borderHi = rgb("9a7840"),
        ghost = rgb("201a13"),
        knob = rgb("f1eadd"),
        link = "ffffcf70",
        outLink = "ffffe3a8",
    },
    night = {
        bg = rgb("10141d"),
        list = rgb("181d29"),
        bar = rgb("131722"),
        header = rgb("181d29"),
        field = rgb("232a3a"),
        hover = rgb("212838"),
        selected = rgb("2b2a42"),
        line = rgb("0b0e15"),
        inb = rgb("212838"),
        outb = rgb("453a80"),
        text = rgb("f1f3f8"),
        muted = rgb("8490a6"),
        outText = rgb("ffffff"),
        outMuted = rgb("c3b9ee"),
        selText = rgb("ffffff"),
        selMuted = rgb("b3a9dc"),
        accent = rgb("9d86e9"),
        onAccent = rgb("ffffff"),
        button = rgb("7560cf"),
        quiet = rgb("45506a"),
        service = rgb("232a3a", 0.92),
        danger = rgb("ee6a73"),
        online = rgb("4fcf7f"),
        menu = rgb("212736"),
        inEdge = rgb("2b3448"),
        outEdge = rgb("7a66cc"),
        border = rgb("39435a"),
        borderHi = rgb("8f7ae0"),
        ghost = rgb("232a3a"),
        buttonEdge = rgb("9a86ea"),
        knob = rgb("ffffff"),
        link = "ff8fc3ff",
        outLink = "ffd8ecff",
    },
    day = {
        bg = rgb("e6e3f2"),
        list = rgb("ffffff"),
        bar = rgb("f3f1fa"),
        header = rgb("ffffff"),
        field = rgb("efedf6"),
        hover = rgb("f3f1fa"),
        selected = rgb("e6e0fa"),
        line = rgb("dcd8ea"),
        inb = rgb("ffffff"),
        outb = rgb("dcd2fb"),
        text = rgb("1d1b26"),
        muted = rgb("7d7a8d"),
        outText = rgb("1d1b26"),
        outMuted = rgb("7864bd"),
        selText = rgb("1d1b26"),
        selMuted = rgb("6b5fa0"),
        accent = rgb("6a53c8"),
        onAccent = rgb("ffffff"),
        button = rgb("7560cf"),
        quiet = rgb("b4b0c4"),
        service = rgb("ffffff", 0.85),
        danger = rgb("d0434e"),
        online = rgb("2fae62"),
        menu = rgb("ffffff"),
        inEdge = rgb("d9d5e8"),
        outEdge = rgb("bfb0ee"),
        border = rgb("c3bdd8"),
        borderHi = rgb("7560cf"),
        ghost = rgb("f3f1fa"),
        buttonEdge = rgb("5a45b8"),
        knob = rgb("ffffff"),
        link = "ff2f6fc4",
        outLink = "ff2f5fb4",
    },
    fel = {
        bg = rgb("0b1210"),
        list = rgb("121c19"),
        bar = rgb("0d1513"),
        header = rgb("121c19"),
        field = rgb("1b2a25"),
        hover = rgb("1a2823"),
        selected = rgb("1b362a"),
        line = rgb("070c0a"),
        inb = rgb("1a2823"),
        outb = rgb("17483a"),
        text = rgb("ecf5f0"),
        muted = rgb("83988f"),
        outText = rgb("ffffff"),
        outMuted = rgb("a9dcc2"),
        selText = rgb("ffffff"),
        selMuted = rgb("9ccbb3"),
        accent = rgb("52d694"),
        onAccent = rgb("06170f"),
        button = rgb("3cc07f"),
        quiet = rgb("3b5148"),
        service = rgb("1b2a25", 0.92),
        danger = rgb("f0716c"),
        online = rgb("7be35d"),
        menu = rgb("192621"),
        inEdge = rgb("263b33"),
        outEdge = rgb("2f8a61"),
        border = rgb("2f4a3f"),
        borderHi = rgb("52d694"),
        ghost = rgb("1b2a25"),
        buttonEdge = rgb("6fe0a8"),
        knob = rgb("ffffff"),
        link = "ff86e0ff",
        outLink = "ffc9f3ff",
    },
}

for _, palette in pairs(PALETTES) do
    palette.window = palette.window or palette.bg
    palette.cover = palette.cover or palette.header
    palette.page = palette.page or palette.header
end

function Theme.Get(key)
    local default = ns.DEFAULTS.theme
    local palette = PALETTES[ns.settings and ns.settings.theme or default] or PALETTES[default]
    return palette[key]
end

function Theme.IsLight() return ns.settings.theme == "day" end

-- Paint registry: remembers which color each region uses. -----------------------------------------------------------------

local painted = setmetatable({}, { __mode = "k" })

local function apply(region, key)
    local c = Theme.Get(key)
    if region.rpTexture then
        region:SetVertexColor(c[1], c[2], c[3], c[4])
    elseif region:GetObjectType() == "Texture" then
        region:SetColorTexture(c[1], c[2], c[3], c[4])
    else
        region:SetTextColor(c[1], c[2], c[3], c[4])
    end
end

function Theme.Paint(region, key)
    painted[region] = key
    apply(region, key)
    return region
end

-- A color outside the palette, e.g. a class color. It survives a theme change.
function Theme.PaintRaw(region, r, g, b, a)
    painted[region] = nil
    if region.rpTexture then
        region:SetVertexColor(r, g, b, a or 1)
    else
        region:SetTextColor(r, g, b, a or 1)
    end
end

function Theme.Refresh()
    for region, key in pairs(painted) do
        apply(region, key)
    end
    ns.Skin.Refresh()
    ns.Fire("THEME")
end

-- Fonts ---------------------------------------------------------------------------------------------------------------------

local ASIAN = { koKR = true, zhCN = true, zhTW = true }
local FACES = { regular = ns.MEDIA .. "Fonts\\Inter-Regular.ttf", semibold = ns.MEDIA .. "Fonts\\Inter-SemiBold.ttf" }
if ASIAN[GetLocale()] then FACES = { regular = STANDARD_TEXT_FONT, semibold = STANDARD_TEXT_FONT } end

-- name = { face, size, scales with the text size setting }
local FONTS = {
    body = { "regular", 0, true },
    name = { "semibold", 0, true },
    preview = { "regular", -1, true },
    small = { "regular", 10 },
    tiny = { "regular", 9 },
    label = { "regular", 11 },
    strong = { "semibold", 12 },
    title = { "semibold", 13 },
    badge = { "semibold", 9 },
}
-- A font file has the letters of some alphabets only, and a name or message may be in any of them. Like the game's own
-- fonts, every font here is a family: the client takes the member that matches the text. Inter has Cyrillic itself.
local families = {}
local function family(key, native, face, size)
    local name = ("RavenpostFamily%s%s%d"):format(key, native and "Game" or "Inter", size)
    if not families[name] then
        local roman = native and STANDARD_TEXT_FONT or FACES[face]
        local members = {}
        for alphabet, file in pairs({
            roman = roman,
            russian = native and "Fonts\\FRIZQT___CYR.TTF" or roman,
            korean = "Fonts\\2002.TTF",
            simplifiedchinese = "Fonts\\ARKai_T.ttf",
            traditionalchinese = "Fonts\\blei00d.TTF",
        }) do
            members[#members + 1] = { alphabet = alphabet, file = file, height = size, flags = "" }
        end
        families[name] = CreateFontFamily(name, members)
    end
    return families[name]
end

Theme.Fonts = {}
for key in pairs(FONTS) do
    Theme.Fonts[key] = CreateFont("RavenpostFont" .. key:sub(1, 1):upper() .. key:sub(2))
end

function Theme.ApplyFonts()
    local native = Theme.Get("native") == true
    for key, def in pairs(FONTS) do
        local size = def[3] and ns.settings.fontSize + def[2] or def[2]
        local font = Theme.Fonts[key]
        font:SetFontObject(family(key, native, def[1], size))
        -- The game's own texts have a shadow.
        font:SetShadowOffset(1, -1)
        font:SetShadowColor(0, 0, 0, native and 1 or 0)
    end
end

function Theme.Face(which) return FACES[which] end

-- Colors of people -------------------------------------------------------------------------------------------------------------

local function classColor(classFile)
    local c = classFile
        and (
            C_ClassColor and C_ClassColor.GetClassColor(classFile)
            or RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
        )
    if not c then return end
    -- The pale classes would vanish on a light background.
    local dim = Theme.IsLight() and math.min(1, 1.15 / (c.r + c.g + c.b)) or 1
    return c.r * dim, c.g * dim, c.b * dim
end

local function code(r, g, b) return ("|cff%02x%02x%02x"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5) end

-- Names always have the color of the class; `key` is for groups and for people whose class is unknown.
function Theme.PaintName(region, classFile, key)
    local r, g, b = classColor(classFile)
    if r then
        Theme.PaintRaw(region, r, g, b)
    else
        Theme.Paint(region, key or "text")
    end
end

-- The same for a name inside a line of text.
function Theme.Named(name, classFile)
    local r, g, b = classColor(classFile)
    return r and code(r, g, b) .. name .. "|r" or name
end

function Theme.WithLevel(name, level, key)
    if not level then return name end
    local c = Theme.Get(key or "muted")
    return ("%s %s%d|r"):format(name, code(c[1], c[2], c[3]), level)
end
