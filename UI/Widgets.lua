-- Building blocks of the interface. Every color goes through Theme.Paint so a theme change needs no rebuild.
local _, ns = ...
local L = ns.L
local Theme, Skin = ns.Theme, ns.Skin

local W = {}
ns.W = W

local function crisp(tex)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    return tex
end

function W.Fill(parent, key, layer, sub)
    local tex = crisp(parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0))
    return Theme.Paint(tex, key)
end

function W.Image(parent, file, key, layer, sub)
    local tex = crisp(parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0))
    tex.rpTexture = true
    tex:SetTexture(ns.MEDIA .. file)
    if key then Theme.Paint(tex, key) end
    return tex
end

-- Crisp 1px frame around a region, `out` pixels outside of it.
function W.Edge(parent, key, region, out)
    region, out = region or parent, out or 0
    local lines = {}
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local tex = crisp(parent:CreateTexture(nil, "BORDER", nil, 2))
        if i <= 2 then
            local y = i == 1 and out or -out
            tex:SetPoint(side .. "LEFT", region, side .. "LEFT", -out, y)
            tex:SetPoint(side .. "RIGHT", region, side .. "RIGHT", out, y)
            tex:SetHeight(1)
        else
            local x = i == 3 and -out or out
            tex:SetPoint("TOP" .. side, region, "TOP" .. side, x, out - 1)
            tex:SetPoint("BOTTOM" .. side, region, "BOTTOM" .. side, x, 1 - out)
            tex:SetWidth(1)
        end
        lines[i] = tex
    end
    function lines:Paint(color)
        for _, tex in ipairs(self) do
            Theme.Paint(tex, color)
        end
    end
    function lines:SetShown(on)
        for _, tex in ipairs(self) do
            tex:SetShown(on)
        end
    end
    if key then lines:Paint(key) end
    return lines
end

-- Flat area with a frame, filling its parent.
function W.Box(parent, key, edge, layer)
    local tex = W.Fill(parent, key, layer)
    tex:SetAllPoints()
    tex.edge = W.Edge(parent, edge)
    return tex
end

-- Hides the flat look of a box while the game's own art takes its place.
local function flat(box, on)
    box:SetShown(on)
    box.edge:SetShown(on)
end

-- Floating surface: framed, with a black line outside that sets it off from the game world. `kind` is the frame of the
-- game that it gets in the native look: "window", "dialog", "toast" or "menu".
function W.Panel(parent, key, kind)
    local outer = W.Edge(parent, nil, nil, 1)
    for _, tex in ipairs(outer) do
        tex:SetColorTexture(0, 0, 0, 0.85)
    end
    local box = W.Box(parent, key, "border")
    Skin.Bind(function(on)
        if on and not box.art then box.art = Skin.Border(parent, kind) end
        if box.art then box.art:SetShown(on) end
        outer:SetShown(not on)
        box.edge:SetShown(not on)
        -- The background of a menu is part of the art.
        box:SetShown(not (on and kind == "menu"))
    end)
    return box
end

function W.Icon(parent, name, size, key, layer, sub)
    local tex = W.Image(parent, "Icons\\" .. name, key, layer, sub)
    tex:SetSize(size, size)
    return tex
end

function W.SetIcon(tex, name) tex:SetTexture(ns.MEDIA .. "Icons\\" .. name) end

function W.Text(parent, font, key, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(Theme.Fonts[font])
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    if key then Theme.Paint(fs, key) end
    return fs
end

-- Tooltips ----------------------------------------------------------------------------------------------------------------------

function W.ShowTip(owner, title, body)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
    if body then GameTooltip:AddLine(body, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
end

function W.Tip(frame, title, body)
    frame:HookScript(
        "OnEnter",
        function(self) W.ShowTip(self, type(title) == "function" and title() or title, body) end
    )
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Buttons -------------------------------------------------------------------------------------------------------------------------

function W.IconButton(parent, icon, size, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.hover = W.Fill(b, "hover")
    b.hover:SetAllPoints()
    b.hover:Hide()
    b.icon = W.Icon(b, icon, math.floor(size * 0.66), "muted")
    b.icon:SetPoint("CENTER")
    function b:SetActive(on)
        self.active = on
        Theme.Paint(self.icon, on and "accent" or "muted")
    end
    b:SetScript("OnEnter", function(self)
        self.hover:Show()
        if not self.active then Theme.Paint(self.icon, "text") end
    end)
    b:SetScript("OnLeave", function(self)
        self.hover:Hide()
        Theme.Paint(self.icon, self.active and "accent" or "muted")
    end)
    b:SetScript("OnClick", onClick)
    if tip then W.Tip(b, tip) end
    return b
end

-- Framed button with an icon; `primary` fills it with the action color. In the native look it is the game's red or gray
-- button; in a title bar (`inBar`) the bare icon, or the button `atlas` of the game's windows.
function W.IconBox(parent, icon, size, primary, tip, onClick, inBar, atlas)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.bg = W.Box(b, "ghost", "border")
    b.icon = W.Icon(b, icon, math.floor(size * 0.62), "muted")
    b.icon:SetPoint("CENTER")
    b.primary = primary
    function b:Repaint()
        Theme.Paint(self.bg, self.primary and "button" or "ghost")
        self.bg.edge:Paint(self.over and "borderHi" or self.primary and "buttonEdge" or "border")
        local lit = self.active or self.over
        Theme.Paint(self.icon, self.primary and "onAccent" or lit and "accent" or "muted")
        local on = Skin.On()
        flat(self.bg, not on)
        if on and not self.red then
            self.red, self.square = Skin.RedButton(self, size / 2), Skin.Square(self, size)
            if atlas then self.title = Skin.TitleButton(self, atlas) end
        end
        if not self.red then return end
        self.red:SetShown(on and self.primary == true)
        self.square:SetShown(on and not self.primary and not inBar)
        self.square:Light(lit == true)
        if self.title then self.title:SetShown(on) end
        self.icon:SetShown(not (on and self.title))
    end
    function b:SetActive(on)
        self.active = on
        self:Repaint()
    end
    function b:SetPrimary(on)
        self.primary = on
        self:Repaint()
    end
    b:SetScript("OnEnter", function(self)
        self.over = true
        self:Repaint()
    end)
    b:SetScript("OnLeave", function(self)
        self.over = nil
        self:Repaint()
    end)
    b:SetScript("OnClick", onClick)
    if tip then W.Tip(b, tip) end
    Skin.Bind(function() b:Repaint() end)
    return b
end

function W.BarButton(bar, icon, tip, onClick, atlas) return W.IconBox(bar, icon, 17, false, tip, onClick, true, atlas) end

function W.Button(parent, text, primary, onClick)
    local b = CreateFrame("Button", nil, parent)
    local edge = primary and "buttonEdge" or "border"
    b.bg = W.Box(b, primary and "button" or "ghost", edge)
    b.label = W.Text(b, "label", primary and "onAccent" or "text", "CENTER")
    b.label:SetPoint("CENTER")
    function b:SetLabel(value)
        self.label:SetText(value)
        self:SetSize(math.ceil(self.label:GetStringWidth()) + 20, 22)
    end
    b:SetLabel(text)
    b:SetScript("OnEnter", function(self) self.bg.edge:Paint("borderHi") end)
    b:SetScript("OnLeave", function(self) self.bg.edge:Paint(edge) end)
    b:SetScript("OnClick", onClick)
    Skin.Bind(function(on)
        if on and not b.red then b.red = Skin.RedButton(b) end
        if b.red then b.red:SetShown(on) end
        flat(b.bg, not on)
        Theme.Paint(b.label, (primary or on) and "onAccent" or "text")
    end)
    return b
end

-- Presence: a small dot, hidden while somebody is offline or unknown. ------------------------------------------------------------

function W.Dot(parent)
    local dot = W.Image(parent, "Circle", "online", "OVERLAY")
    dot:SetSize(6, 6)
    dot:Hide()
    return dot
end

function W.SetDot(dot, state)
    dot:SetShown(state == "online" or state == "away" or state == "busy")
    if state == "away" then
        Theme.PaintRaw(dot, 0.95, 0.72, 0.25)
    else
        Theme.Paint(dot, state == "busy" and "danger" or "online")
    end
end

-- Unread counter ---------------------------------------------------------------------------------------------------------------------

function W.Badge(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(16, 14)
    b.bg = W.Fill(b, "button", "ARTWORK")
    b.bg:SetAllPoints()
    b.text = W.Text(b, "badge", "onAccent", "CENTER")
    b.text:SetPoint("CENTER", 0, 0)
    function b:Set(count, muted)
        self:SetShown(count > 0)
        if count == 0 then return end
        self.text:SetText(count > 999 and "999+" or tostring(count))
        self:SetWidth(math.max(16, math.ceil(self.text:GetStringWidth()) + 8))
        Theme.Paint(self.bg, muted and "quiet" or "button")
        Theme.Paint(self.text, muted and "knob" or "onAccent")
    end
    return b
end

-- One line input ----------------------------------------------------------------------------------------------------------------------

function W.Field(parent, placeholder, icon)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(24)
    f.bg = W.Box(f, "field", "border")
    local left = 8
    if icon then
        f.icon = W.Icon(f, icon, 12, "muted")
        f.icon:SetPoint("LEFT", 7, 0)
        left = 24
    end
    local e = CreateFrame("EditBox", nil, f)
    e:SetPoint("TOPLEFT", left, 0)
    e:SetPoint("BOTTOMRIGHT", -22, 0)
    e:SetFontObject(Theme.Fonts.label)
    e:SetAutoFocus(false)
    Theme.Paint(e, "text")
    f.edit = e
    f.hint = W.Text(f, "label", "muted")
    f.hint:SetPoint("LEFT", left, 0)
    f.hint:SetPoint("RIGHT", -6, 0)
    f.hint:SetText(placeholder)
    f.clear = W.IconButton(f, "Close", 16, nil, function()
        e:SetText("")
        e:ClearFocus()
    end)
    f.clear:SetPoint("RIGHT", -4, 0)
    f.clear:Hide()
    e:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        f.hint:SetShown(text == "")
        f.clear:SetShown(text ~= "")
        if f.OnChange then f.OnChange(text) end
    end)
    e:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        if f.OnEscape then f.OnEscape() end
    end)
    e:SetScript("OnEnterPressed", function(self)
        if f.OnEnter then f.OnEnter(self:GetText()) end
    end)
    e:HookScript("OnEditFocusGained", function() f.bg.edge:Paint("borderHi") end)
    e:HookScript("OnEditFocusLost", function() f.bg.edge:Paint("border") end)
    Skin.Bind(function(on)
        if on and not f.art then f.art = Skin.Field(f) end
        if f.art then f.art:SetShown(on) end
        flat(f.bg, not on)
    end)
    return f
end

-- Smooth scrolling area with a slim bar -----------------------------------------------------------------------------------------------------

function W.Scroll(parent)
    local s = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, s)
    child:SetSize(10, 10)
    s:SetScrollChild(child)
    s.child, s.offset, s.target, s.max = child, 0, 0, 0

    local bar = CreateFrame("Button", nil, s)
    bar:SetWidth(8)
    bar.fill = W.Fill(bar, "quiet", "OVERLAY")
    bar.fill:SetPoint("TOPLEFT", 3, 0)
    bar.fill:SetPoint("BOTTOMRIGHT", -1, 0)
    bar:SetAlpha(0.8)
    bar:Hide()
    s.bar = bar
    Skin.Bind(function(on)
        if on and not bar.art then bar.art = Skin.ScrollThumb(bar) end
        if bar.art then bar.art:SetShown(on) end
        bar.fill:SetShown(not on)
    end)

    local function place()
        s:SetVerticalScroll(s.offset)
        local view = s:GetHeight()
        bar:SetShown(s.max > 1 and view > 40)
        if s.max > 1 then
            local size = math.max(28, view * view / (view + s.max))
            bar:SetHeight(size)
            bar:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, -(view - size) * (s.offset / s.max))
        end
        if s.OnScroll then s.OnScroll(s.offset) end
    end

    local function step(self, elapsed)
        local diff = self.target - self.offset
        if math.abs(diff) < 0.5 then
            self.offset = self.target
            self:SetScript("OnUpdate", nil)
        else
            self.offset = self.offset + diff * math.min(1, elapsed * 16)
        end
        place()
    end

    function s:ScrollTo(y, instant)
        self.target = math.max(0, math.min(self.max, y))
        if instant then
            self.offset = self.target
            self:SetScript("OnUpdate", nil)
            place()
        else
            self:SetScript("OnUpdate", step)
        end
    end
    function s:SetContent(height)
        child:SetSize(math.max(1, self:GetWidth()), math.max(1, height))
        self.max = math.max(0, height - self:GetHeight())
        self:ScrollTo(self.target, true)
    end
    function s:AtEnd() return self.target >= self.max - 4 end

    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta) self:ScrollTo(self.target - delta * 56) end)

    bar:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
    bar:SetScript("OnLeave", function(self)
        if not self.dragging then self:SetAlpha(0.8) end
    end)
    bar:SetScript("OnMouseDown", function(self)
        self.dragging = true
        local startY, startOffset = select(2, GetCursorPosition()), s.offset
        self:SetScript("OnUpdate", function()
            local moved = (startY - select(2, GetCursorPosition())) / s:GetEffectiveScale()
            local track = s:GetHeight() - self:GetHeight()
            if track > 0 then s:ScrollTo(startOffset + moved / track * s.max, true) end
        end)
    end)
    local function release(self)
        self.dragging = nil
        self:SetScript("OnUpdate", nil)
        self:SetAlpha(0.8)
    end
    bar:SetScript("OnMouseUp", release)
    bar:SetScript("OnHide", release)
    return s
end

-- Context menu ------------------------------------------------------------------------------------------------------------------------------------

local menu, catcher

local function buildMenu()
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:RegisterForClicks("AnyDown")
    catcher:SetScript("OnClick", function() W.HideMenu() end)
    catcher:Hide()
    menu = CreateFrame("Frame", "RavenpostMenu", catcher)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    W.Panel(menu, "menu", "menu")
    menu.rows = {}
    menu.reactions = {}
    table.insert(UISpecialFrames, "RavenpostMenu")
    menu:SetScript("OnHide", function() catcher:Hide() end)
end

local function menuRow(index)
    local row = menu.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, menu)
    row:SetHeight(21)
    row.hover = W.Fill(row, "hover")
    row.hover:SetPoint("TOPLEFT", 1, 0)
    row.hover:SetPoint("BOTTOMRIGHT", -1, 0)
    row.hover:Hide()
    row.icon = W.Icon(row, "Info", 13, "muted")
    row.icon:SetPoint("LEFT", 9, 0)
    row.label = W.Text(row, "label", "text")
    row.label:SetPoint("LEFT", 29, 0)
    row:SetScript("OnEnter", function(self) self.hover:Show() end)
    row:SetScript("OnLeave", function(self) self.hover:Hide() end)
    row:SetScript("OnClick", function(self)
        W.HideMenu()
        self.item.run()
    end)
    -- Some actions are closed to addons. There the click runs a command of the game through Blizzard's own button code.
    row.command = CreateFrame("Button", nil, row, "InsecureActionButtonTemplate")
    row.command:SetAllPoints()
    row.command:RegisterForClicks("LeftButtonUp")
    row.command:SetAttribute("type", "macro")
    row.command:SetAttribute("useOnKeyDown", false)
    row.command:SetScript("OnEnter", function() row.hover:Show() end)
    row.command:SetScript("OnLeave", function() row.hover:Hide() end)
    row.command:HookScript("OnClick", function()
        W.HideMenu()
        if InCombatLockdown() then ns.Print(L["The game does not allow this in combat."]) end
    end)
    menu.rows[index] = row
    return row
end

-- items = { { text, icon, run or command, danger, heading }, ... }; a command is a slash command of the game.
-- opts.reactions = function(emoji) adds a row of quick reactions.
function W.Menu(items, opts)
    if not menu then buildMenu() end
    for _, row in ipairs(menu.rows) do
        row:Hide()
    end
    for _, b in ipairs(menu.reactions) do
        b:Hide()
    end
    local y, width = 4, 120
    if opts and opts.reactions then
        for i, name in ipairs(ns.Text.REACTIONS) do
            local b = menu.reactions[i]
            if not b then
                b = CreateFrame("Button", nil, menu)
                b:SetSize(23, 23)
                b.hover = W.Fill(b, "hover")
                b.hover:SetAllPoints()
                b.hover:Hide()
                b.tex = W.Image(b, "Emoji\\" .. name)
                b.tex:SetPoint("CENTER")
                b.tex:SetSize(17, 17)
                b:SetScript("OnEnter", function(self) self.hover:Show() end)
                b:SetScript("OnLeave", function(self) self.hover:Hide() end)
                menu.reactions[i] = b
            end
            b:SetPoint("TOPLEFT", 5 + (i - 1) * 24, -5)
            b:SetScript("OnClick", function()
                W.HideMenu()
                opts.reactions(name)
            end)
            b:Show()
        end
        y, width = 31, 10 + 24 * #ns.Text.REACTIONS
    end
    for i, item in ipairs(items) do
        local row = menuRow(i)
        row.item = item
        row:EnableMouse(not item.heading)
        row.command:SetShown(item.command ~= nil)
        if item.command then row.command:SetAttribute("macrotext", item.command) end
        row.label:SetText(item.text)
        Theme.Paint(row.label, item.heading and "accent" or item.danger and "danger" or "text")
        Theme.Paint(row.icon, item.danger and "danger" or "muted")
        row.icon:SetShown(item.icon ~= nil and item.icon ~= "Blank")
        if row.icon:IsShown() then W.SetIcon(row.icon, item.icon) end
        row.label:SetPoint("LEFT", item.icon and 29 or 10, 0)
        row.hover:Hide()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row:Show()
        width = math.max(width, math.ceil(row.label:GetStringWidth()) + (item.icon and 41 or 22))
        y = y + 21
    end
    menu:SetSize(width, y + 4)
    menu:ClearAllPoints()
    if opts and opts.anchor then
        menu:SetPoint(opts.point or "TOPRIGHT", opts.anchor, opts.relative or "BOTTOMRIGHT", 0, -2)
    else
        local x, cy = GetCursorPosition()
        local scale = menu:GetEffectiveScale()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, cy / scale)
    end
    catcher:Show()
    menu:Show()
    menu:Raise()
    return menu
end

function W.HideMenu()
    if menu then
        menu:Hide()
        catcher:Hide()
    end
end

-- Dialog: a question, or a text to copy out of the game ----------------------------------------------------------------------------------------------

local dialog

local function buildDialog()
    dialog = CreateFrame("Frame", "RavenpostDialog", UIParent)
    dialog:SetFrameStrata("FULLSCREEN")
    dialog:SetPoint("CENTER", 0, 80)
    dialog:EnableMouse(true)
    W.Panel(dialog, "menu", "dialog")
    dialog.title = W.Text(dialog, "title", "accent")
    dialog.title:SetPoint("TOPLEFT", 14, -11)
    dialog.body = W.Text(dialog, "label", "muted")
    dialog.body:SetPoint("TOPLEFT", 14, -32)
    dialog.body:SetPoint("TOPRIGHT", -14, -32)
    dialog.body:SetWordWrap(true)

    dialog.box = CreateFrame("Frame", nil, dialog)
    dialog.box:SetPoint("TOPLEFT", 14, -52)
    dialog.box:SetPoint("BOTTOMRIGHT", -14, 42)
    W.Box(dialog.box, "field", "border")
    dialog.scroll = W.Scroll(dialog.box)
    dialog.scroll:SetPoint("TOPLEFT", 7, -6)
    dialog.scroll:SetPoint("BOTTOMRIGHT", -3, 6)
    local e = CreateFrame("EditBox", nil, dialog.scroll.child)
    e:SetPoint("TOPLEFT")
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    e:SetFontObject(Theme.Fonts.label)
    Theme.Paint(e, "text")
    e:SetScript("OnEscapePressed", function() dialog:Hide() end)
    -- Read only: anything typed is put back.
    e:SetScript("OnTextChanged", function(self, user)
        if user then
            self:SetText(dialog.content)
            self:HighlightText()
        end
        dialog.scroll:SetContent(self:GetHeight())
    end)
    dialog.edit = e

    dialog.ok = W.Button(dialog, L["OK"], true, function()
        dialog:Hide()
        if dialog.run then dialog.run() end
    end)
    dialog.ok:SetPoint("BOTTOMRIGHT", -14, 12)
    dialog.cancel = W.Button(dialog, L["Cancel"], false, function() dialog:Hide() end)
    dialog.cancel:SetPoint("RIGHT", dialog.ok, "LEFT", -6, 0)
    table.insert(UISpecialFrames, "RavenpostDialog")
end

function W.Confirm(title, body, label, run)
    if not dialog then buildDialog() end
    dialog.run = run
    dialog.title:SetText(title)
    dialog.body:SetText(body)
    dialog.box:Hide()
    dialog.cancel:Show()
    dialog.ok:SetLabel(label)
    dialog:SetWidth(300)
    dialog:SetHeight(32 + math.ceil(dialog.body:GetStringHeight()) + 46)
    dialog:Show()
    return dialog
end

function W.CopyText(title, text)
    if not dialog then buildDialog() end
    dialog.run = nil
    dialog.content = text
    dialog.title:SetText(title)
    dialog.body:SetText(L["Press Ctrl+C to copy"])
    dialog.cancel:Hide()
    dialog.ok:SetLabel(L["Done"])
    local long = text:find("\n") ~= nil or #text > 120
    dialog:SetSize(long and 480 or 360, long and 360 or 124)
    dialog.box:Show()
    dialog:Show()
    dialog.edit:SetWidth(dialog:GetWidth() - 48)
    dialog.edit:SetText(text)
    dialog.scroll:SetContent(dialog.edit:GetHeight())
    dialog.scroll:ScrollTo(0, true)
    dialog.edit:SetFocus()
    dialog.edit:HighlightText()
    return dialog
end

-- Settings controls ------------------------------------------------------------------------------------------------------------------------------------------

function W.Switch(parent, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(28, 14)
    b.track = W.Box(b, "field", "border")
    b.knob = W.Fill(b, "muted", "ARTWORK")
    b.knob:SetSize(11, 8)
    function b:Refresh()
        local on = get()
        if self.check then self.check:SetShown(Skin.On() and on == true) end
        Theme.Paint(self.track, on and "button" or "field")
        self.track.edge:Paint(on and "buttonEdge" or "border")
        Theme.Paint(self.knob, on and "onAccent" or "muted")
        self.knob:ClearAllPoints()
        self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -3 or 3, 0)
    end
    b:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
    end)
    -- The game has check boxes instead.
    Skin.Bind(function(on)
        if on and not b.box then
            b.box, b.check = Skin.Check(b)
        end
        if b.box then b.box:SetShown(on) end
        b:SetSize(on and 22 or 28, on and 21 or 14)
        flat(b.track, not on)
        b.knob:SetShown(not on)
        b:Refresh()
    end)
    return b
end

-- Segments side by side; options = { { value, label }, ... }. SetCompact turns them into one button with a menu, where
-- an option { heading = text } starts a section.
function W.Choice(parent, entries, get, set)
    local options = {}
    for _, entry in ipairs(entries) do
        if not entry.heading then options[#options + 1] = entry end
    end
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(20)
    f.bg = W.Box(f, "field", "border")
    f.items = {}
    local function pick(value)
        set(value)
        f:Refresh()
    end
    for i, option in ipairs(options) do
        local b = CreateFrame("Button", nil, f)
        b.mark = W.Fill(b, "button")
        b.mark:SetAllPoints()
        b.label = W.Text(b, "small", "muted", "CENTER")
        b.label:SetPoint("CENTER")
        b.label:SetText(option[2])
        b:SetScript("OnClick", function() pick(option[1]) end)
        f.items[i] = b
    end
    local one = CreateFrame("Button", nil, f)
    one:SetAllPoints()
    one.label = W.Text(one, "small", "text")
    one.label:SetPoint("LEFT", 8, 0)
    one.icon = W.Icon(one, "Down", 10, "muted")
    one.icon:SetPoint("RIGHT", -6, 0)
    one:SetScript("OnClick", function(self)
        local list = {}
        for _, option in ipairs(entries) do
            list[#list + 1] = option.heading and { text = option.heading, heading = true }
                or {
                    text = option[2],
                    icon = get() == option[1] and "Check" or "Blank",
                    run = function() pick(option[1]) end,
                }
        end
        W.Menu(list, { anchor = self })
    end)
    one:Hide()

    -- Width of the segments, whatever is shown right now.
    function f:FullWidth()
        local x = 2
        for _, b in ipairs(self.items) do
            x = x + math.ceil(b.label:GetStringWidth()) + 14
        end
        return x
    end
    function f:SetCompact(on)
        self.compact = on
        self:Refresh()
    end
    function f:Refresh()
        local x = 1
        for i, b in ipairs(self.items) do
            local on, width = get() == options[i][1], math.ceil(b.label:GetStringWidth()) + 14
            b:SetSize(width, 18)
            b:SetPoint("LEFT", x, 0)
            x = x + width
            b.mark:SetShown(on)
            Theme.Paint(b.label, on and "onAccent" or "muted")
            b:SetShown(not self.compact)
            if on then one.label:SetText(options[i][2]) end
        end
        one:SetShown(self.compact == true)
        self:SetWidth(self.compact and math.ceil(one.label:GetStringWidth()) + 26 or x + 1)
    end
    f:Refresh()
    return f
end

-- `late`: the value counts only when the mouse is released, for settings that move the slider itself.
function W.Slider(parent, low, high, stepSize, get, set, show, late)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(156, 18)
    f.value = W.Text(f, "small", "muted", "RIGHT")
    f.value:SetPoint("RIGHT")
    f.value:SetWidth(36)
    local s = CreateFrame("Slider", nil, f)
    s:SetPoint("LEFT")
    s:SetSize(114, 16)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(low, high)
    s:SetValueStep(stepSize)
    s:SetObeyStepOnDrag(true)
    s.track = W.Fill(s, "quiet")
    s.track:SetPoint("LEFT")
    s.track:SetPoint("RIGHT")
    s.track:SetHeight(3)
    local thumb = W.Fill(s, "accent", "OVERLAY")
    s:SetThumbTexture(thumb)
    Skin.Bind(function(on)
        if on and not s.art then s.art = Skin.SliderTrack(s) end
        if s.art then s.art:SetShown(on) end
        s.track:SetShown(not on)
        thumb:SetSize(on and 16 or 6, on and 15 or 12)
        if on then thumb:SetAtlas("Minimal_SliderBar_Button") end
    end)
    function f:Refresh()
        s:SetValue(get())
        self.value:SetText(show(get()))
    end
    s:SetScript("OnValueChanged", function(_, value, user)
        value = math.floor(value / stepSize + 0.5) * stepSize
        f.value:SetText(show(value))
        if not user then return end
        s.picked = value
        if not late and value ~= get() then set(value) end
    end)
    s:SetScript("OnMouseUp", function()
        if late and s.picked and s.picked ~= get() then set(s.picked) end
        s.picked = nil
    end)
    f:Refresh()
    f.slider = s
    return f
end

-- Small "?" that explains a setting on hover.
function W.Help(parent, title, body)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(14, 14)
    b.text = W.Text(b, "small", "borderHi", "CENTER")
    b.text:SetPoint("CENTER")
    b.text:SetText("?")
    b:SetScript("OnEnter", function() Theme.Paint(b.text, "accent") end)
    b:SetScript("OnLeave", function() Theme.Paint(b.text, "borderHi") end)
    W.Tip(b, title, body)
    return b
end

-- Links inside messages ------------------------------------------------------------------------------------------------------------------------------------------

-- `frame` must be the direct parent of the text: the client looks for the scripts nowhere else.
function W.LinkScripts(frame, onRightClick)
    frame:SetHyperlinksEnabled(true)
    frame:SetScript("OnHyperlinkClick", function(self, link, text, button)
        if button == "RightButton" then return onRightClick() end
        local line = tonumber(link:match("^censoredmessage:(%d+)"))
        if line and self.Reveal then self.Reveal(line) end
        local url = link:match("^rpurl:(.+)$")
        if url then
            W.CopyText(L["Open link"], url)
        else
            SetItemRef(link, text, button, self)
        end
    end)
    frame:SetScript("OnHyperlinkEnter", function(self, link)
        local kind = link:match("^(%a+):")
        if kind == "rpurl" then
            W.ShowTip(self, link:sub(7), L["Click to copy"])
        elseif
            kind == "item"
            or kind == "spell"
            or kind == "quest"
            or kind == "enchant"
            or kind == "achievement"
            or kind == "talent"
        then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetHyperlink(link)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
end
