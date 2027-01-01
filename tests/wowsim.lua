-- A small World of Warcraft client for tests: frames with real anchor layout, fonts measured by the host, timers,
-- events and enough of the chat API. Unknown methods and globals raise an error, so typos surface here.
local host = ...
local Sim = {
    frames = {},
    timers = {},
    now = 1000,
    epoch = host.epoch,
    sent = {},
    addon = {},
    prints = {},
    sounds = {},
    hooks = {},
}

local floor, max, min = math.floor, math.max, math.min

-- WoW's string.format knows positional arguments.
local rawFormat = string.format
function string.format(fmt, ...)
    if fmt:find("%%%d%$") then
        local args, order = { ... }, {}
        fmt = fmt:gsub("%%(%d)%$", function(i)
            order[#order + 1] = args[tonumber(i)]
            return "%"
        end)
        return rawFormat(fmt, unpack(order))
    end
    return rawFormat(fmt, ...)
end
format, strlower, strupper, tinsert, tremove = string.format, string.lower, string.upper, table.insert, table.remove
function wipe(t)
    for k in pairs(t) do
        t[k] = nil
    end
    return t
end

-- Regions ------------------------------------------------------------------------------------------------------------------

local Region, Frame, Texture, FontString, EditBox = {}, {}, {}, {}, {}
local order = 0

local function new(class, kind, parent, name)
    order = order + 1
    local o = setmetatable({
        kind = kind,
        parent = parent,
        name = name,
        shown = true,
        points = {},
        w = 0,
        h = 0,
        alpha = 1,
        scale = 1,
        order = order,
        scripts = {},
        children = {},
        regions = {},
        level = parent and (parent.level or 0) + 1 or 0,
    }, class)
    return o
end

local dirty = 0
local function touch() dirty = dirty + 1 end

local FRACTION = {
    TOPLEFT = { 0, 1 },
    TOP = { 0.5, 1 },
    TOPRIGHT = { 1, 1 },
    LEFT = { 0, 0.5 },
    CENTER = { 0.5, 0.5 },
    RIGHT = { 1, 0.5 },
    BOTTOMLEFT = { 0, 0 },
    BOTTOM = { 0.5, 0 },
    BOTTOMRIGHT = { 1, 0 },
}

-- Rectangle in the coordinates of UIParent: left, bottom, right, top; nil without anchors.
local function rect(o)
    if o.cacheAt == dirty then
        if o.cache == false then return nil end
        return unpack(o.cache)
    end
    if o.solving then error("anchor loop at " .. tostring(o.name or o.kind)) end
    o.solving = true
    local s = o:GetEffectiveScale()
    local l, b, r, t, cx, cy
    if o.isRoot then
        l, b, r, t = 0, 0, o.w, o.h
    else
        for _, p in ipairs(o.points) do
            local rl, rb, rr, rt = rect(p.rel)
            if not rl then
                o.solving = nil
                o.cache, o.cacheAt = false, dirty
                return nil
            end
            local fx, fy = unpack(FRACTION[p.relPoint])
            local x, y = rl + (rr - rl) * fx + p.x * s, rb + (rt - rb) * fy + p.y * s
            local mine = FRACTION[p.point]
            if mine[1] == 0 then
                l = x
            elseif mine[1] == 1 then
                r = x
            else
                cx = x
            end
            if mine[2] == 0 then
                b = y
            elseif mine[2] == 1 then
                t = y
            else
                cy = y
            end
        end
        if #o.points == 0 then
            o.solving = nil
            o.cache, o.cacheAt = false, dirty
            return nil
        end
        local function axis(lo, hi, mid, size)
            if mid and (lo or hi) then
                error("corner and edge anchors mixed at " .. tostring(o.name or o.text or o.kind))
            end
            if lo and hi then return lo, hi end
            if lo and mid then return lo, 2 * mid - lo end
            if hi and mid then return 2 * mid - hi, hi end
            if lo then return lo, lo + size end
            if hi then return hi - size, hi end
            return mid - size / 2, mid + size / 2
        end
        local w, h = o.w * s, o.h * s
        if o.kind == "FontString" then
            if l and r then
                o.fixedW = (r - l) / s
            else
                o.fixedW = nil
            end
            if w == 0 then w = o:NaturalWidth() * s end
            if h == 0 then h = o:GetStringHeight() * s end
        elseif o.kind == "EditBox" and o.multi and h == 0 then
            h = o:GetHeight() * s
        end
        l, r = axis(l, r, cx or (not l and not r and 0) or nil, w)
        b, t = axis(b, t, cy or (not b and not t and 0) or nil, h)
    end
    o.solving = nil
    o.cache, o.cacheAt = { l, b, r, t }, dirty
    return l, b, r, t
end
Sim.rect = rect

function Region:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
function Region:SetPoint(point, a, b, c, d)
    local rel, relPoint, x, y
    if type(a) == "table" then
        rel, relPoint, x, y = a, b, c, d
        if type(b) == "number" then
            relPoint, x, y = point, b, c
        end
    elseif type(a) == "number" then
        rel, relPoint, x, y = self.parent, point, a, b
    else
        assert(a == nil, "bad anchor " .. tostring(a))
        rel, relPoint, x, y = self.parent, b or point, c, d
    end
    assert(FRACTION[point], "bad point " .. tostring(point))
    assert(rel, "no anchor frame")
    local p = { point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0 }
    for i, old in ipairs(self.points) do
        if old.point == point then
            if old.rel == p.rel and old.relPoint == p.relPoint and old.x == p.x and old.y == p.y then return end
            self.points[i] = p
            touch()
            return Sim.Resized(self)
        end
    end
    self.points[#self.points + 1] = p
    touch()
    Sim.Resized(self)
end
function Region:ClearAllPoints()
    self.points = {}
    touch()
end
function Region:SetAllPoints(rel)
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", rel or self.parent, "TOPLEFT", 0, 0)
    self:SetPoint("BOTTOMRIGHT", rel or self.parent, "BOTTOMRIGHT", 0, 0)
end
function Region:GetPoint(i)
    local p = self.points[i or 1]
    if p then return p.point, p.rel, p.relPoint, p.x, p.y end
end
function Region:SetSize(w, h)
    if self.w == w and self.h == h then return end
    self.w, self.h = w, h
    touch()
    Sim.Resized(self)
end
function Region:SetWidth(w) self:SetSize(w, self.h) end
function Region:SetHeight(h) self:SetSize(self.w, h) end
function Region:GetWidth()
    local l, _, r = rect(self)
    return l and (r - l) / self:GetEffectiveScale() or self.w
end
function Region:GetHeight()
    local _, b, _, t = rect(self)
    return b and (t - b) / self:GetEffectiveScale() or self.h
end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:GetLeft() return (rect(self)) / self:GetEffectiveScale() end
function Region:GetTop() return select(4, rect(self)) / self:GetEffectiveScale() end
function Region:GetCenter()
    local l, b, r, t = rect(self)
    local s = self:GetEffectiveScale()
    return (l + r) / 2 / s, (b + t) / 2 / s
end
function Region:IsShown() return self.shown end
function Region:IsVisible() return self.shown and (self.parent == nil or self.parent:IsVisible()) end
function Region:Show() self:SetShown(true) end
function Region:Hide() self:SetShown(false) end
function Region:SetShown(on)
    assert(type(on) == "boolean", "SetShown needs a boolean, got " .. type(on))
    if self.shown == on then return end
    local was = self:IsVisible()
    self.shown = on
    if self:IsVisible() ~= was then Sim.Visibility(self, on) end
end
function Region:SetAlpha(a)
    assert(type(a) == "number")
    self.alpha = a
end
function Region:GetAlpha() return self.alpha end
function Region:GetObjectType() return self.kind end
function Region:GetName() return self.name end
function Region:GetParent() return self.parent end
function Region:SetParent(p)
    if self.parent then
        for i, c in ipairs(self.parent.children) do
            if c == self then
                table.remove(self.parent.children, i)
                break
            end
        end
    end
    self.parent = p
    if self.scripts then p.children[#p.children + 1] = self end
    touch()
end
function Region:IsMouseOver() return Sim.mouse == self end

function Sim.Visibility(o, on)
    local fn = o.scripts[on and "OnShow" or "OnHide"]
    if fn then fn(o) end
    for _, child in ipairs({ unpack(o.children) }) do
        if child.shown then Sim.Visibility(child, on) end
    end
end

-- OnSizeChanged is delivered when the layout settles, as in the client.
function Sim.Resized() Sim.sizeDirty = true end
function Sim.Settle()
    for _ = 1, 12 do
        if not Sim.sizeDirty then return end
        Sim.sizeDirty = nil
        for _, f in ipairs(Sim.frames) do
            if f.scripts.OnSizeChanged and f:IsVisible() then
                local w, h = f:GetSize()
                if w ~= f.lastW or h ~= f.lastH then
                    f.lastW, f.lastH = w, h
                    f.scripts.OnSizeChanged(f, w, h)
                end
            end
        end
    end
end

-- Frames ----------------------------------------------------------------------------------------------------------------------------

local NOOP = {
    "SetClampedToScreen",
    "SetToplevel",
    "RegisterForDrag",
    "RegisterForClicks",
    "SetMovable",
    "SetResizable",
    "StartMoving",
    "StartSizing",
    "StopMovingOrSizing",
    "EnableMouseWheel",
    "SetClipsChildren",
}
for _, name in ipairs(NOOP) do
    Frame[name] = function() end
end
function Frame:EnableMouse(on) self.mouse = on end
function Frame:SetHyperlinksEnabled(on) self.links = on end
-- A click on the first link of a text. Only the frame that owns the text hears of it.
function Sim.ClickLink(text, button)
    local owner = text.parent
    local link, shown = text:GetText():match("|H(.-)|h(.-)|h")
    assert(link and owner:IsVisible(), "no link to click on")
    if owner.links and owner.scripts.OnHyperlinkClick then
        owner.scripts.OnHyperlinkClick(owner, link, ("|H%s|h%s|h"):format(link, shown), button or "LeftButton")
    end
    Sim.Settle()
end
function Frame:SetResizeBounds(w, h)
    self.minW, self.minH = w, h
end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:SetFrameLevel(l)
    local shift = l - self.level
    self.level = l
    for _, c in ipairs(self.children) do
        c:SetFrameLevel(c.level + shift)
    end
end
local function highest(f)
    local top = f.level
    for _, c in ipairs(f.children) do
        top = max(top, highest(c))
    end
    return top
end
function Frame:Raise()
    local top = 0
    for _, other in ipairs(self.parent.children) do
        if other ~= self and other.strata == self.strata and other.shown then top = max(top, highest(other)) end
    end
    if self.level <= top then self:SetFrameLevel(top + 1) end
end
function Frame:GetFrameLevel() return self.level end
function Frame:SetScale(s)
    assert(s > 0)
    self.scale = s
    touch()
    Sim.sizeDirty = true
end
function Frame:GetScale() return self.scale end
local SCRIPTS = {}
for s in
    ("OnEvent OnUpdate OnShow OnHide OnClick OnEnter OnLeave OnMouseDown OnMouseUp OnMouseWheel OnDragStart OnDragStop OnSizeChanged OnTextChanged OnEnterPressed OnEscapePressed OnTabPressed OnArrowPressed OnEditFocusGained OnEditFocusLost OnCursorChanged OnValueChanged OnHyperlinkClick OnHyperlinkEnter OnHyperlinkLeave"):gmatch(
        "%S+"
    )
do
    SCRIPTS[s] = true
end
function Frame:SetScript(name, fn)
    assert(SCRIPTS[name], "unknown script " .. name)
    self.scripts[name] = fn
end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:HookScript(name, fn)
    local old = self.scripts[name]
    self:SetScript(name, old and function(...)
        old(...)
        fn(...)
    end or fn)
end
function Frame:RegisterEvent(e)
    self.events = self.events or {}
    self.events[e] = true
end
function Frame:CreateTexture(name, layer, _, sub)
    local t = new(Texture, "Texture", self, name)
    t.layer, t.sub, t.color = layer or "ARTWORK", sub or 0, { 1, 1, 1, 1 }
    self.regions[#self.regions + 1] = t
    return t
end
function Frame:CreateFontString(name, layer)
    local t = new(FontString, "FontString", self, name)
    t.layer, t.sub, t.color, t.text, t.justify = layer or "ARTWORK", 0, { 1, 1, 1, 1 }, "", "CENTER"
    t.wrap, t.spacing = true, 0
    self.regions[#self.regions + 1] = t
    return t
end
function Frame:Click(button)
    assert(self:IsVisible(), "click on a hidden button")
    if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end
    Sim.Settle()
end
function Frame:SetAttribute(k, v)
    self.attributes = self.attributes or {}
    self.attributes[k] = v
end
function Frame:GetAttribute(k) return self.attributes and self.attributes[k] end
-- ScrollFrame
function Frame:SetScrollChild(c)
    self.scrollChild = c
    c.scrollParent = self
    c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
end
-- The client only shifts the child. A child whose anchors were cleared is gone from the screen, as in the game.
function Frame:SetVerticalScroll(v)
    assert(v == v and v >= 0, "bad scroll")
    if #self.scrollChild.points == 0 then return end
    self.scrollChild:SetPoint("TOPLEFT", self, "TOPLEFT", 0, v)
end
-- Slider
function Frame:SetOrientation() end
function Frame:SetMinMaxValues(a, b)
    self.low, self.high = a, b
end
function Frame:SetValueStep() end
function Frame:SetObeyStepOnDrag() end
function Frame:SetThumbTexture(t) self.thumb = t end
function Frame:SetValue(v)
    v = max(self.low, min(self.high, v))
    self.value = v
    self.thumb:ClearAllPoints()
    self.thumb:SetPoint("CENTER", self, "LEFT", 7 + (v - self.low) / (self.high - self.low) * (self.w - 14), 0)
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v, false) end
end

-- Textures
function Texture:SetTexture(f)
    self.file, self.atlas = f, nil
    assert(host.has_file(f), "missing texture " .. tostring(f))
end
function Texture:SetColorTexture(r, g, b, a)
    self.file, self.atlas, self.color = nil, nil, { r, g, b, a or 1 }
    self.solid = true
end
function Texture:SetAtlas(name, useSize)
    local w, h = host.atlas(name)
    assert(w, "unknown atlas " .. tostring(name))
    self.atlas, self.file, self.solid, self.color = name, nil, nil, { 1, 1, 1, 1 }
    if useSize then self:SetSize(w, h) end
end
function Texture:SetTexCoord(l, r, t, b) self.coords = { l, r, t, b } end
function Texture:SetBlendMode() end
function Texture:SetDesaturated(on)
    assert(type(on) == "boolean")
    self.gray = on
end
function Texture:SetVertexColor(r, g, b, a)
    self.color = { r, g, b, a or 1 }
    self.gradient = nil
end
function Texture:SetGradient(dir, a, b) self.gradient = { dir, a, b } end
function Texture:SetTextureSliceMargins(l, t, r, b) self.slice = { l, t, r, b } end
function Texture:SetSnapToPixelGrid() end
function Texture:SetTexelSnappingBias() end

-- Font strings
function FontString:SetFontObject(f)
    self.font = f
    touch()
end
function FontString:SetFont(file, size)
    self.font = { file = file, size = size }
    touch()
end
function FontString:GetFont() return self.font.file, self.font.size end
function FontString:SetText(t)
    assert(self.font, "Font not set")
    t = t == nil and "" or tostring(t)
    if t ~= self.text then
        self.text = t
        touch()
    end
end
function FontString:GetText() return self.text end
function FontString:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function FontString:SetJustifyH(j) self.justify = j end
function FontString:SetWordWrap(on)
    self.wrap = on
    touch()
end
function FontString:SetNonSpaceWrap(on) self.nonSpace = on end
function FontString:SetSpacing(s)
    self.spacing = s
    touch()
end
function FontString:Lines(width)
    if width == 0 or not self.wrap then width = 100000 end
    return host.wrap(self.text, self.font.file, self.font.size, width)
end
function FontString:NaturalWidth() return self:GetUnboundedStringWidth() end
function FontString:Limit() return self.w > 0 and self.w or self.fixedW or 0 end
function FontString:GetUnboundedStringWidth() return (host.measure(self.text, self.font.file, self.font.size)) end
function FontString:GetStringWidth()
    local limit = self:Limit()
    local w = self:GetUnboundedStringWidth()
    return limit > 0 and min(limit, w) or w
end
function FontString:GetWrappedWidth() return (self:Lines(self:Limit())) end
function FontString:GetStringHeight()
    if #self.points > 0 and self.w == 0 and self.cacheAt ~= dirty and not self.solving then rect(self) end
    local _, n = self:Lines(self:Limit())
    return n * (floor(self.font.size * 1.21 + 0.5) + self.spacing) - self.spacing
end

-- Edit boxes
function EditBox:SetMultiLine(on) self.multi = on end
function EditBox:SetAutoFocus() end
function EditBox:SetFontObject(f) self.font = f end
function EditBox:SetSpacing(s) self.spacing = s end
function EditBox:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function EditBox:HighlightText() end
function EditBox:GetText() return self.text or "" end
function EditBox:SetText(t, user)
    self.text = t or ""
    touch()
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, user == true) end
end
function EditBox:Type(t)
    self:SetText(t, true)
    Sim.Settle()
end
function EditBox:Insert(t) self:SetText(self:GetText() .. t, true) end
function EditBox:GetCursorPosition() return #self:GetText() end
function EditBox:SetFocus()
    if Sim.focus == self then return end
    if Sim.focus then Sim.focus:ClearFocus() end
    Sim.focus = self
    if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
end
function EditBox:ClearFocus()
    if Sim.focus ~= self then return end
    Sim.focus = nil
    if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function EditBox:HasFocus() return Sim.focus == self end
function EditBox:Press(key)
    self.scripts["On" .. key .. "Pressed"](self)
    Sim.Settle()
end
function EditBox:GetHeight()
    if not self.multi then return Region.GetHeight(self) end
    local _, n = host.wrap(self:GetText(), self.font.file, self.font.size, self.w > 0 and self.w or 100000)
    return n * (floor(self.font.size * 1.21 + 0.5) + (self.spacing or 0))
end

-- Optional callbacks the addon puts on its own frames.
local OPTIONAL = {
    OnScroll = true,
    OnChange = true,
    OnPick = true,
    OnClose = true,
    OnSubmit = true,
    OnEscape = true,
    SetCompact = true,
}

local function strict(class, name, bases)
    class.__index = function(_, key)
        local v = rawget(class, key)
        for _, base in ipairs(bases) do
            if v == nil then v = rawget(base, key) end
        end
        if v == nil and type(key) == "string" and not OPTIONAL[key] and key:match("^%u%l+%u") then
            error(name .. " has no method " .. key, 2)
        end
        return v
    end
end
strict(Frame, "Frame", { Region })
strict(EditBox, "EditBox", { Frame, Region })
strict(Texture, "Texture", { Region })
strict(FontString, "FontString", { Region })

UIParent = new(Frame, "Frame", nil, "UIParent")
UIParent.isRoot, UIParent.w, UIParent.h = true, 1366, 768
Minimap = new(Frame, "Frame", UIParent, "Minimap")
Minimap:SetSize(140, 140)
Minimap:SetPoint("TOPRIGHT", -20, -20)
Minimap.strata = "LOW"
UIParent.children[1] = Minimap

-- Stands in for the game's slash commands, the only way to what addons must not call.
local function runCommand(text)
    local command, rest = text:match("^(%S+)%s*(.*)$")
    if command == "/who" then
        Sim.who = rest
    elseif command == "/friend" then
        Sim.addedFriend = rest:match("%S+")
    else
        error("unknown command " .. text)
    end
end

function CreateFrame(kind, name, parent, template)
    assert(template == nil or template == "InsecureActionButtonTemplate", template)
    assert(kind == "Frame" or kind == "Button" or kind == "EditBox" or kind == "ScrollFrame" or kind == "Slider", kind)
    local f = new(kind == "EditBox" and EditBox or Frame, kind, parent, name)
    if kind == "Button" or kind == "EditBox" or kind == "Slider" then f.mouse = true end
    if kind == "EditBox" then f.color = { 1, 1, 1, 1 } end
    Sim.frames[#Sim.frames + 1] = f
    if parent then parent.children[#parent.children + 1] = f end
    if name then _G[name] = f end
    if template then
        f.scripts.OnClick = function(self)
            if InCombatLockdown() then return end
            assert(self:GetAttribute("type") == "macro" and self:GetAttribute("useOnKeyDown") == false)
            runCommand(self:GetAttribute("macrotext"))
        end
    end
    return f
end
function CreateFontFamily(name, members)
    assert(not rawget(_G, name), "font name taken " .. name)
    local f = { name = name, members = {} }
    for _, member in ipairs(members) do
        assert(host.has_file(member.file), "missing font " .. member.file)
        assert(member.height > 0 and member.flags, "incomplete member")
        f.members[member.alphabet] = member
    end
    for _, alphabet in ipairs({ "roman", "korean", "simplifiedchinese", "traditionalchinese", "russian" }) do
        assert(f.members[alphabet], "the client wants a member for " .. alphabet)
    end
    _G[name] = f
    return f
end
function CreateFont(name)
    local f = { name = name }
    function f:SetFont(file, size)
        assert(host.has_file(file), "missing font " .. file)
        self.file, self.size = file, size
        touch()
    end
    -- A font that inherits from a family keeps one file for every alphabet.
    function f:SetFontObject(family)
        self.members, self.file, self.size = family.members, family.members.roman.file, family.members.roman.height
        touch()
    end
    function f:SetShadowOffset() end
    function f:SetShadowColor(_, _, _, a) self.shadow = a > 0 end
    _G[name] = f
    return f
end

-- The frames of the game's windows, as Blizzard_SharedXML lays them out in Forever: atlas and offset of each piece.
local PIECES = {
    { "TopLeftCorner", "TOPLEFT" },
    { "TopRightCorner", "TOPRIGHT" },
    { "BottomLeftCorner", "BOTTOMLEFT" },
    { "BottomRightCorner", "BOTTOMRIGHT" },
    { "TopEdge", "TOPLEFT", "TOPRIGHT", "TopLeftCorner", "TopRightCorner" },
    { "BottomEdge", "BOTTOMLEFT", "BOTTOMRIGHT", "BottomLeftCorner", "BottomRightCorner" },
    { "LeftEdge", "TOPLEFT", "BOTTOMLEFT", "TopLeftCorner", "BottomLeftCorner" },
    { "RightEdge", "TOPRIGHT", "BOTTOMRIGHT", "TopRightCorner", "BottomRightCorner" },
}
local LAYOUTS = {
    ButtonFrameTemplateNoPortrait = {
        kit = "UI-Frame-Metal-",
        layer = "OVERLAY",
        offsets = {
            TopLeftCorner = { -8, 16 },
            TopRightCorner = { 2, 16 },
            BottomLeftCorner = { -8, -8 },
            BottomRightCorner = { 2, -8 },
        },
    },
    Dialog = { kit = "UI-Frame-DiamondMetal-", layer = "BORDER", offsets = {} },
    TooltipDefaultLayout = { kit = "Tooltip-NineSlice-", layer = "BORDER", offsets = {}, center = true },
}
NineSliceUtil = {
    ApplyLayoutByName = function(f, name)
        local layout = assert(LAYOUTS[name], name)
        for _, p in ipairs(PIECES) do
            local tex = f:CreateTexture(nil, layout.layer)
            f[p[1]] = tex
            local side, corner = p[1]:match("^(%a+)Edge$"), p[1]:match("^(%a+)Corner$")
            local tile = (side == "Top" or side == "Bottom") and "_" or side and "!" or ""
            tex:SetAtlas(tile .. layout.kit .. (side and "Edge" .. side or "Corner" .. corner), true)
            if side then
                tex:SetPoint(p[2], f[p[4]], p[3])
                tex:SetPoint(p[3], f[p[5]], p[2])
            else
                local at = layout.offsets[p[1]] or { 0, 0 }
                tex:SetPoint(p[2], f, p[2], at[1], at[2])
            end
        end
        if layout.center then
            f.Center = f:CreateTexture(nil, "BACKGROUND")
            f.Center:SetAllPoints()
            f.Center:SetAtlas(layout.kit .. "Center")
        end
    end,
}
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end

-- Time and events --------------------------------------------------------------------------------------------------------------------

function GetTime() return Sim.now end
function time(t) return t and os.time(t) or floor(Sim.epoch) end
date = os.date
C_Timer = {
    After = function(delay, fn) Sim.timers[#Sim.timers + 1] = { at = Sim.now + delay, fn = fn } end,
}
function Sim.Advance(seconds)
    local goal = Sim.now + seconds
    while Sim.now < goal - 1e-6 do
        local dt = min(0.05, goal - Sim.now)
        Sim.now, Sim.epoch = Sim.now + dt, Sim.epoch + dt
        local due = {}
        for i = #Sim.timers, 1, -1 do
            if Sim.timers[i].at <= Sim.now + 1e-6 then table.insert(due, 1, table.remove(Sim.timers, i)) end
        end
        for _, t in ipairs(due) do
            t.fn()
        end
        for _, f in ipairs({ unpack(Sim.frames) }) do
            if f.scripts.OnUpdate and f:IsVisible() then f.scripts.OnUpdate(f, dt) end
        end
        Sim.Settle()
    end
end
function Sim.Fire(event, ...)
    for _, f in ipairs({ unpack(Sim.frames) }) do
        if f.events and f.events[event] then f.scripts.OnEvent(f, event, ...) end
    end
    Sim.Settle()
end

-- Secret values: wrapped, any use but passing them on is an error. ---------------------------------------------------------------------

local secretMeta = {}
for _, op in ipairs({ "__index", "__concat", "__len", "__eq", "__lt", "__le", "__add", "__call", "__tostring" }) do
    secretMeta[op] = function() error("tried to look into a secret value", 2) end
end
function Sim.Secret(v) return setmetatable({ v }, secretMeta) end
function issecretvalue(v) return type(v) == "table" and getmetatable(v) == secretMeta end

-- The game around it --------------------------------------------------------------------------------------------------------------------------

Sim.state = {
    guild = "Nightwatch",
    inGuild = true,
    party = 0,
    raid = false,
    combat = false,
    resting = false,
    instance = "none",
    locked = false,
    lines = {},
}
local S = Sim.state
Sim.people = {}
Sim.friends, Sim.guildList, Sim.bnet, Sim.whoList = {}, {}, {}, {}

GetLocale = function() return host.locale end
GetNormalizedRealmName = function() return not host.surnames and "Rabenfels" or nil end
GetRealmName = function() return host.surnames and "" or "Rabenfels" end
RegionalUniqueNamesEnabled = function() return host.surnames end
Enum = { SocialWhoOrigin = { Chat = 2 } }
UnitName = function(u)
    if u == "player" then return "Testheld", host.surnames and Sim.loggedIn and "Winterborn" or nil end
    local p = Sim.units and Sim.units[u]
    if p then return p.name, p.surname end
end
UnitClass = function() return "Warlock", "WARLOCK" end
UnitExists = function(u) return Sim.units ~= nil and Sim.units[u] ~= nil end
UnitIsPlayer = UnitExists
UnitGUID = function(u) return "Player-1-" .. (u == "player" and "Testheld" or Sim.units[u].name) end
UnitTokenFromGUID = function(guid)
    for unit in pairs(Sim.units or {}) do
        if UnitGUID(unit) == guid then return unit end
    end
end
WOW_PROJECT_ID = 99
UnitLevel = function(u) return u == "player" and 60 or Sim.units[u].level end
GetGuildInfo = function(u)
    if u == "player" then return S.inGuild and S.guild or nil end
    return Sim.units[u].guild
end
UnitInParty = function() return false end
UnitInRaid = function() return nil end
UnitAffectingCombat = function() return S.combat end
InCombatLockdown = function() return S.combat end
IsInInstance = function() return S.instance ~= "none", S.instance end
IsResting = function() return S.resting end
IsInGuild = function() return S.inGuild end
IsInRaid = function() return S.raid end
LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
IsInGroup = function(category) return S.party > 0 and category ~= 2 end
GetNumGroupMembers = function() return S.party end
GetPlayerInfoByGUID = function(guid)
    local p = Sim.people[guid:match("%-([^%-]+)$")]
    if p then return p.class, p.classFile, p.race, "x", 2, p.name, "" end
end
GetNumGuildMembers = function() return #Sim.guildList end
GetGuildRosterInfo = function(i)
    local g = Sim.guildList[i]
    return g.name, "Rank", 3, g.level, g.class, g.zone, "", "", g.online, g.status or 0, g.classFile
end
C_GuildInfo = { GuildRoster = function() Sim.Fire("GUILD_ROSTER_UPDATE") end }
C_FriendList = {
    GetNumFriends = function() return #Sim.friends end,
    GetFriendInfoByIndex = function(i) return Sim.friends[i] end,
    ShowFriends = function() end,
    IsLegacyFriendSystemEnabled = function() return Sim.legacyFriends ~= false end,
    GetNumWhoResults = function() return #Sim.whoList, #Sim.whoList end,
    GetWhoInfo = function(i) return Sim.whoList[i] end,
    SendWho = function() error("blocked for addons") end,
    AddFriend = function() error("blocked for addons") end,
    AddIgnore = function(n) Sim.ignored = n end,
}
SLASH_WHO1, SLASH_FRIENDS1, WHO_TAG_EXACT = "/who", "/friend", "x-"
C_NameUtil = {
    ReplaceSurnameSeparatorWithLinkSeparator = function(name) return (name:gsub(" ", "-", 1)) end,
}
C_PartyInfo = { InviteUnit = function(n) Sim.invited = n end }
BNConnected = function() return true end
BNGetNumFriends = function() return #Sim.bnet, #Sim.bnet end
BNET_CLIENT_WOW = "WoW"
BNet_GetBNetIDAccount = function(token)
    for _, b in ipairs(Sim.bnet) do
        if b.accountName == token then return b.bnetAccountID end
    end
end
local function bnetById(id)
    for _, b in ipairs(Sim.bnet) do
        if b.bnetAccountID == id then return b end
    end
end
C_BattleNet = {
    GetFriendAccountInfo = function(i) return Sim.bnet[i] end,
    GetAccountInfoByID = bnetById,
    GetAccountInfoByGUID = function(guid)
        for _, b in ipairs(Sim.bnet) do
            if b.gameAccountInfo.playerGuid == guid then return b end
        end
    end,
    GetGameAccountInfoByID = function(id)
        for _, b in ipairs(Sim.bnet) do
            if b.gameAccountInfo.gameAccountID == id then return b.gameAccountInfo end
        end
    end,
    SendWhisper = function(id, text)
        assert(not S.locked, "blocked")
        assert(#text <= 255)
        Sim.sent[#Sim.sent + 1] = { type = "BN_WHISPER", target = id, text = text }
    end,
    SendGameData = function(id, prefix, data) Sim.addon[#Sim.addon + 1] = { target = id, text = data } end,
}
C_ChatInfo = {
    InChatMessagingLockdown = function() return S.locked end,
    RegisterAddonMessagePrefix = function(p) assert(#p <= 16) end,
    SendAddonMessage = function(prefix, text, channel, target)
        assert(not S.locked, "blocked")
        assert(#text <= 255)
        Sim.addon[#Sim.addon + 1] = { text = text, channel = channel, target = target }
    end,
    SendChatMessage = function(text, kind, _, target)
        assert(not S.locked, "blocked")
        assert(#text > 0 and #text <= 255, "message length " .. #text)
        Sim.sent[#Sim.sent + 1] = { type = kind, target = target, text = text }
    end,
    ReplaceIconAndGroupExpressions = function(t) return t end,
    GetChatLineText = function(id) return S.lines[id] and S.lines[id][1] end,
    GetChatLineSenderName = function(id) return S.lines[id] and S.lines[id][2] end,
    -- A held back line: the third field is what it really says.
    UncensorChatLine = function(id)
        local line = S.lines[id]
        if line and line[3] then
            line[1], line[3] = line[3], nil
        end
    end,
}
C_Club = {
    GetClubInfo = function() return { name = "Raid night", shortName = "" } end,
    GetStreamInfo = function() return { name = "General" } end,
    SendMessage = function(c, s, t) Sim.sent[#Sim.sent + 1] = { type = "CLUB", target = c .. ":" .. s, text = t } end,
}
C_AddOns = { IsAddOnLoaded = function() return false end }
GetChannelName = function(n) return n == "Trade" and 2 or 0, n end
ERR_CHAT_PLAYER_NOT_FOUND_S = host.locale == "deDE" and "Es gibt zurzeit keinen Spieler namens '%s'."
    or "No player named '%s' is currently playing."
ERR_FRIEND_ONLINE_SS = host.locale == "deDE" and "|Hplayer:%1$s|h[%2$s]|h ist jetzt online."
    or "|Hplayer:%s|h[%s]|h has come online."
ERR_FRIEND_OFFLINE_S = host.locale == "deDE" and "%s ist jetzt offline." or "%s has gone offline."
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
local CLASS = {
    WARLOCK = { 0.53, 0.53, 0.93 },
    PRIEST = { 1, 1, 1 },
    MAGE = { 0.25, 0.78, 0.92 },
    WARRIOR = { 0.78, 0.61, 0.43 },
    DRUID = { 1, 0.49, 0.04 },
    ROGUE = { 1, 0.96, 0.41 },
    HUNTER = { 0.67, 0.83, 0.45 },
    PALADIN = { 0.96, 0.55, 0.73 },
    SHAMAN = { 0, 0.44, 0.87 },
}
RAID_CLASS_COLORS = {}
C_ClassColor = {
    GetClassColor = function(c)
        local v = CLASS[c]
        return v and { r = v[1], g = v[2], b = v[3] }
    end,
}
local german = host.locale == "deDE"
LOCALIZED_CLASS_NAMES_MALE = german and { MAGE = "Magier", DRUID = "Druide", PRIEST = "Priester" }
    or { MAGE = "Mage", DRUID = "Druid", PRIEST = "Priest" }
LOCALIZED_CLASS_NAMES_FEMALE = german and { MAGE = "Magierin", DRUID = "Druidin", PRIEST = "Priesterin" }
    or LOCALIZED_CLASS_NAMES_MALE
WHO_LIST_FORMAT = host.whoFormat or ("|Hplayer:%s|h[%s]|h: " .. (german and "Stufe" or "Level") .. " %d %s %s - %s")
WHO_LIST_GUILD_FORMAT = host.whoGuildFormat
    or ("|Hplayer:%s|h[%s]|h: " .. (german and "Stufe" or "Level") .. " %d %s %s <%s> - %s")
UISpecialFrames, SlashCmdList = {}, {}
SOUNDKIT = { IG_CHARACTER_INFO_OPEN = 839 }
PlaySound = function(kit, channel)
    assert(type(kit) == "number", "PlaySound wants a SoundKitID")
    if channel == "Master" then Sim.sounds[#Sim.sounds + 1] = kit end
end
PlaySoundFile = function(f)
    assert(host.has_file(f), "missing sound " .. f)
    Sim.sounds[#Sim.sounds + 1] = f:match("([^\\]+)%.ogg$")
end
FlashClientIcon = function() Sim.flashed = true end
IsShiftKeyDown = function() return false end
GetCursorPosition = function() return Sim.cursorX or 600, Sim.cursorY or 400 end
SetItemRef = function(link) Sim.itemRef = link end
StackSplitFrame = nil
GameTooltip = { lines = {} }
for _, m in ipairs({ "SetOwner", "Show", "Hide", "SetHyperlink" }) do
    GameTooltip[m] = function() end
end
function GameTooltip:SetText(t) self.lines = { t } end
function GameTooltip:AddLine(t) self.lines[#self.lines + 1] = t end
function GameTooltip:AddDoubleLine(a, b) self.lines[#self.lines + 1] = a .. " " .. b end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) Sim.prints[#Sim.prints + 1] = t end }
print = function(t) Sim.prints[#Sim.prints + 1] = tostring(t) end

function hooksecurefunc(a, b, c)
    local tbl, name, fn = a, b, c
    if type(a) == "string" then
        tbl, name, fn = _G, a, b
    end
    local old = tbl[name]
    assert(type(old) == "function", "nothing to hook: " .. name)
    tbl[name] = function(...)
        local r = { old(...) }
        fn(...)
        return unpack(r)
    end
end

-- The game's own input, reduced to what the hand-over needs.
CHAT_FRAMES = { "ChatFrame1" }
ChatFrame1 = { editBox = CreateFrame("EditBox", "ChatFrame1EditBox", UIParent) }
ChatFrame1.editBox.font = { file = STANDARD_TEXT_FONT, size = 12 }
local box = ChatFrame1.editBox
box.shown = false
function box.UpdateHeader() end
function box:ClearChat()
    self:SetAttribute("chatType", "SAY")
    self:SetText("")
    self:Hide()
end
FCF_OpenTemporaryWindow = function() end
Sim.filters = {}
ChatFrameUtil = {
    AddMessageEventFilter = function(e, fn) Sim.filters[e] = fn end,
    InsertLink = function() return false end,
    OpenChat = function(t) Sim.openedChat = t end,
    SetLastTellTarget = function(who, kind) Sim.lastTell = { who, kind } end,
}
function Sim.GameWhisper(target, text)
    box:Show()
    box:SetAttribute("chatType", "WHISPER")
    box:SetAttribute("tellTarget", target)
    box:SetText(text or "")
    box:UpdateHeader()
end

-- A chat event the way the client sends it; own lines come back from the server.
local line = 0
function Sim.Chat(event, text, sender, extra)
    line = line + 1
    -- A held back line: the event carries the note of the game, with the line number in its link.
    if extra and extra.held then
        text = text:format(line)
        S.lines[line] = { text, sender, extra.held }
    end
    extra = extra or {}
    local short = sender and sender:match("^[^%- ]+")
    local a = {
        text,
        sender or "",
        "",
        extra.channel or "",
        "",
        "",
        extra.zone or 0,
        extra.index or 0,
        extra.base or "",
        0,
        line,
        extra.guid or short and "Player-1-" .. short or "",
        extra.bn or 0,
        false,
        false,
        false,
        false,
    }
    if S.locked then
        S.lines[line] = extra.recoverable and { text, sender } or nil
        for i = 1, 13 do
            if not (extra.recoverable and i == 11) then a[i] = Sim.Secret(a[i]) end
        end
    end
    local shownInDefault = true
    if Sim.filters["CHAT_MSG_" .. event] and not S.locked then
        shownInDefault = not Sim.filters["CHAT_MSG_" .. event](nil, "CHAT_MSG_" .. event, unpack(a, 1, 17))
    end
    Sim.Fire("CHAT_MSG_" .. event, unpack(a, 1, 17))
    return shownInDefault
end
function Sim.Echo()
    local list = Sim.sent
    Sim.sent = {}
    for _, m in ipairs(list) do
        if m.type == "WHISPER" then
            Sim.Chat(
                "WHISPER_INFORM",
                m.text,
                m.target .. ((host.surnames or m.target:find("-", 1, true)) and "" or "-Rabenfels")
            )
        elseif m.type == "BN_WHISPER" then
            Sim.Chat("BN_WHISPER_INFORM", m.text, "|Kq1|k", { bn = m.target })
        else
            Sim.Chat(m.type, m.text, host.surnames and "Testheld Winterborn" or "Testheld-Rabenfels")
        end
    end
    return list
end

-- Drawing list for the host --------------------------------------------------------------------------------------------------------------------------

local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local STRATA = { LOW = 1, MEDIUM = 2, HIGH = 3, DIALOG = 4, FULLSCREEN = 5, FULLSCREEN_DIALOG = 6 }

function Sim.Draw()
    Sim.Settle()
    local out = {}
    local function visit(f, alpha, clip, strata)
        if not f.shown then return end
        alpha = alpha * f.alpha
        strata = f.strata and STRATA[f.strata] or strata
        if f.scrollParent then
            local l, b, r, t = rect(f.scrollParent)
            clip = l and { max(clip[1], l), max(clip[2], b), min(clip[3], r), min(clip[4], t) } or clip
        end
        local s = f:GetEffectiveScale()
        local function add(o, item)
            local l, b, r, t = rect(o)
            if not l or r <= l and o.kind ~= "FontString" then return end
            item.l, item.b, item.r, item.t, item.clip, item.scale = l, b, r, t, clip, s
            item.key =
                { strata, f.level, LAYER[o.layer or "ARTWORK"], o.sub or 0, o.kind == "FontString" and 1 or 0, o.order }
            out[#out + 1] = item
        end
        for _, o in ipairs(f.regions) do
            if o.shown and alpha * o.alpha > 0 and o.layer ~= "HIGHLIGHT" then
                local c = o.color
                if o.kind == "Texture" then
                    if o.file or o.solid or o.atlas then
                        add(o, {
                            kind = "tex",
                            file = o.file,
                            atlas = o.atlas,
                            coords = o.coords,
                            r1 = c[1],
                            g1 = c[2],
                            b1 = c[3],
                            a = c[4] * alpha * o.alpha,
                            slice = o.slice,
                            gradient = o.gradient,
                        })
                    end
                elseif o.text ~= "" then
                    add(o, {
                        kind = "text",
                        text = o.text,
                        font = o.font.file,
                        size = o.font.size,
                        shadow = o.font.shadow,
                        r1 = c[1],
                        g1 = c[2],
                        b1 = c[3],
                        a = c[4] * alpha * o.alpha,
                        justify = o.justify,
                        wrap = o.wrap,
                        spacing = o.spacing,
                    })
                end
            end
        end
        if f.kind == "EditBox" and f:GetText() ~= "" then
            add(f, {
                kind = "text",
                text = f:GetText(),
                font = f.font.file,
                size = f.font.size,
                shadow = f.font.shadow,
                r1 = f.color[1],
                g1 = f.color[2],
                b1 = f.color[3],
                a = alpha,
                justify = "LEFT",
                wrap = f.multi or false,
                spacing = f.spacing or 0,
                top = f.multi,
            })
        end
        for _, c in ipairs(f.children) do
            visit(c, alpha, clip, strata)
        end
    end
    visit(UIParent, 1, { 0, 0, UIParent.w, UIParent.h }, 2)
    table.sort(out, function(x, y)
        for i = 1, 6 do
            if x.key[i] ~= y.key[i] then return x.key[i] < y.key[i] end
        end
        return false
    end)
    return out
end

-- Text that is cut off or sticks out of its window, found from the real layout.
function Sim.Overflow(root)
    local bad = {}
    local L, B, R, T = rect(root)
    local function visit(f)
        if not f.shown then return end
        for _, o in ipairs(f.regions) do
            if o.shown and o.kind == "FontString" and o.text ~= "" then
                local l, b, r, t = rect(o)
                if l and not f.scrollParent and (l < L - 1 or r > R + 1) then bad[#bad + 1] = "outside: " .. o.text end
                if l and r <= l then bad[#bad + 1] = "no room: " .. o.text end
            end
        end
        for _, c in ipairs(f.children) do
            visit(c)
        end
    end
    visit(root)
    return bad
end

return Sim
