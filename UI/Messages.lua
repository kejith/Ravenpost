-- The message area of one chat: bubbles, day separators, scrolling, reactions and the context menu.
local _, ns = ...
local L = ns.L
local W, Theme, Text, Store = ns.W, ns.Theme, ns.Text, ns.Store

local PAGE, WINDOW = 60, 240
local PAD, SIDE = 7, 8
local BIG_EMOJI = 32
local QUOTE = 29
local TICKS = { [0] = "Clock", [1] = "Check", [2] = "CheckDouble", [3] = "Failed" }

local Messages = {}
Messages.__index = Messages

local function tooltipNames(emoji, names, chat)
    local out = {}
    for i, name in ipairs(names) do
        out[i] = Theme.Named(name, ns.Players.ClassOf(name, chat))
    end
    return Text.EmojiTag(emoji, 16) .. "  " .. table.concat(out, ", ")
end

-- Rows ---------------------------------------------------------------------------------------------------------------------------

local function createRow(view)
    local row = CreateFrame("Frame", nil, view.scroll.child)
    row:EnableMouse(true)
    row.flash = W.Fill(row, "accent", "BACKGROUND", -2)
    row.flash:SetAllPoints()
    row.flash:SetAlpha(0)

    local b = CreateFrame("Frame", nil, row)
    row.bubble = b
    b.bg = W.Box(b, "inb", "inEdge")

    b.name = W.Text(b, "name")
    b.name:SetPoint("TOPLEFT", PAD, -4)
    -- The name of the sender opens the menu for that person.
    b.who = CreateFrame("Button", nil, b)
    b.who:SetPoint("TOPLEFT", b.name, "TOPLEFT", -2, 2)
    b.who:SetPoint("BOTTOMRIGHT", b.name, "BOTTOMRIGHT", 2, -1)
    b.who:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.who:SetScript("OnClick", function() view.pane:PersonMenu(row.message) end)
    b.text = W.Text(b, "body", "text")
    b.text:SetWordWrap(true)
    b.text:SetSpacing(2)
    b.text:SetNonSpaceWrap(true)
    b.time = W.Text(b, "tiny", "muted", "RIGHT")
    b.tick = W.Icon(b, "Check", 11, "outMuted", "OVERLAY")
    b.tick:SetPoint("BOTTOMRIGHT", -5, 4)

    local q = CreateFrame("Button", nil, b)
    q:SetHeight(QUOTE)
    q.bg = W.Fill(q, "accent")
    q.bg:SetAllPoints()
    q.bg:SetAlpha(0.14)
    q.bar = W.Fill(q, "accent", "ARTWORK")
    q.bar:SetPoint("TOPLEFT", 0, 0)
    q.bar:SetPoint("BOTTOMLEFT", 0, 0)
    q.bar:SetWidth(2)
    q.name = W.Text(q, "small", "accent")
    q.name:SetPoint("TOPLEFT", 7, -2)
    q.name:SetPoint("TOPRIGHT", -5, -2)
    q.text = W.Text(q, "small", "text")
    q.text:SetPoint("BOTTOMLEFT", 7, 3)
    q.text:SetPoint("BOTTOMRIGHT", -5, 3)
    q:SetScript("OnClick", function() view:JumpToText(row.message.q.x, row.message) end)
    b.quote = q

    row.reactions = {}

    local function released(_, button)
        if button == "RightButton" then
            view:Menu(row.message)
        elseif button == "LeftButton" then
            local now = GetTime()
            if row.clicked and now - row.clicked < 0.35 then
                row.clicked = nil
                view.pane:ReplyTo(row.message)
            else
                row.clicked = now
            end
        end
    end
    row:SetScript("OnMouseUp", released)
    -- Links work only on the frame that owns the text, which then takes the mouse as well.
    b:EnableMouse(true)
    b:SetScript("OnMouseUp", released)
    W.LinkScripts(b, function() view:Menu(row.message) end)
    b.Reveal = function(line) ns.Engine.Reveal(row.chat, row.message, line) end
    return row
end

local function createLabel(view)
    local f = CreateFrame("Frame", nil, view.scroll.child)
    f.strip = W.Fill(f, "service", "BACKGROUND")
    f.strip:SetAllPoints()
    f.bg = W.Fill(f, "service")
    f.text = W.Text(f, "small", "muted", "CENTER")
    f.text:SetPoint("CENTER")
    f.bg:SetPoint("TOPLEFT", f.text, "TOPLEFT", -7, 2)
    f.bg:SetPoint("BOTTOMRIGHT", f.text, "BOTTOMRIGHT", 7, -2)
    return f
end

local function layoutReactions(row, m, width)
    local x, b = PAD, row.bubble
    for _, r in ipairs(row.reactions) do
        r:Hide()
    end
    if not m.r then return 0 end
    local index = 0
    for _, name in ipairs(Text.REACTIONS) do
        local names = m.r[name]
        if names then
            index = index + 1
            local r = row.reactions[index]
            if not r then
                r = CreateFrame("Button", nil, b)
                r:SetHeight(16)
                r.bg = W.Fill(r, "accent")
                r.bg:SetAllPoints()
                r.tex = W.Image(r, "Emoji\\up")
                r.tex:SetSize(12, 12)
                r.tex:SetPoint("LEFT", 4, 0)
                r.count = W.Text(r, "small", "text")
                r.count:SetPoint("LEFT", 19, 0)
                r:SetScript(
                    "OnEnter",
                    function(self) W.ShowTip(self, tooltipNames(self.emoji, self.names, row.chat)) end
                )
                r:SetScript("OnLeave", function() GameTooltip:Hide() end)
                r:SetScript("OnClick", function(self) ns.Comm.React(row.chat, row.message, self.emoji) end)
                row.reactions[index] = r
            end
            local mine = false
            for _, who in ipairs(names) do
                mine = mine or who == ns.PlayerName()
            end
            r.emoji, r.names = name, names
            r.tex:SetTexture(ns.MEDIA .. "Emoji\\" .. name)
            r.count:SetText(#names)
            Theme.Paint(r.bg, "accent")
            r.bg:SetAlpha(mine and 0.3 or 0.14)
            Theme.Paint(r.count, m.o and "outText" or "text")
            r:SetWidth(24 + math.ceil(r.count:GetStringWidth()))
            r:ClearAllPoints()
            r:SetPoint("BOTTOMLEFT", x, 4)
            r:Show()
            x = x + r:GetWidth() + 3
        end
    end
    return x - PAD + (width or 0)
end

-- Fills a row and returns its height. `first` marks the start of a run of messages by the same person.
local function layoutRow(view, row, m, first)
    local chat = view.chat
    local b, own = row.bubble, m.o == true
    local group = Store.IsGroup(chat)
    row.message, row.chat = m, chat

    local width = view.width
    local room = math.min(ns.settings.fontSize * 33, math.floor((width - SIDE * 2 - 4) * 0.85)) - PAD * 2

    local back, fore, dim = own and "outb" or "inb", own and "outText" or "text", own and "outMuted" or "muted"
    b.time:SetText(ns.Clock(m.t))
    local tick = own and TICKS[m.st or 1]
    local timeWidth = math.ceil(b.time:GetStringWidth()) + (tick and 14 or 0)

    local body, only = Text.Render(m.x, {
        emojiSize = ns.settings.fontSize + 3,
        bigSize = BIG_EMOJI,
        linkColor = Theme.Get(own and "outLink" or "link"),
        noEmoji = not ns.settings.emoji,
    })
    local hasReactions = m.r ~= nil
    -- The spacer reserves room for the time at the end of the last line, or wraps to a line of its own.
    if not only and not hasReactions then body = ("%s |T%sBlank:1:%d|t"):format(body, ns.MEDIA, timeWidth) end
    b.text:SetWidth(0)
    b.text:SetText(body)
    local textWidth = math.ceil(b.text:GetUnboundedStringWidth()) + 1
    if textWidth > room then
        b.text:SetWidth(room)
        textWidth = math.min(room, math.ceil(b.text:GetWrappedWidth()) + 2)
    end
    b.text:SetWidth(textWidth)
    -- A lone emoji is taller than its line, which the font string does not count.
    local textHeight = only and BIG_EMOJI + 2 or math.ceil(b.text:GetStringHeight())
    local lift = only and math.floor((textHeight - b.text:GetStringHeight()) / 2) or 0

    local y = 4
    local inner = textWidth
    local named = group and not own and first
    b.name:SetShown(named)
    b.who:SetShown(named)
    if named then
        local e = ns.Players.Get(m.s or "?")
        b.name:SetText(Theme.WithLevel(m.s or "?", e and e.level))
        Theme.PaintName(b.name, m.c or e and e.classFile)
        inner = math.max(inner, math.ceil(b.name:GetStringWidth()))
        y = y + ns.settings.fontSize + 3
    end
    b.quote:SetShown(m.q ~= nil)
    if m.q then
        b.quote:SetPoint("TOPLEFT", PAD, -y)
        b.quote:SetPoint("TOPRIGHT", -PAD, -y)
        b.quote.name:SetText(m.q.s)
        b.quote.text:SetText(Text.Preview(m.q.x))
        for _, region in ipairs({ b.quote.bar, b.quote.bg }) do
            Theme.Paint(region, own and "outText" or "accent")
        end
        local classFile = view.classes[m.q.s] or ns.Players.ClassOf(m.q.s, chat)
        Theme.PaintName(b.quote.name, classFile, own and "outText" or "accent")
        b.quote.bg:SetAlpha(0.1)
        Theme.Paint(b.quote.text, fore)
        local wanted = math.max(
            math.ceil(b.quote.text:GetUnboundedStringWidth()),
            math.ceil(b.quote.name:GetUnboundedStringWidth())
        ) + 14
        inner = math.max(inner, math.min(room, wanted))
        y = y + QUOTE + 3
    end
    b.text:ClearAllPoints()
    b.text:SetPoint("TOPLEFT", PAD, -y - lift)
    y = y + textHeight + 4

    local reactions = layoutReactions(row, m)
    if hasReactions then
        inner = math.max(inner, reactions + timeWidth + 8)
        y = y + 18
    elseif only then
        y = y + 12
        inner = math.max(inner, timeWidth)
    end

    b:SetSize(inner + PAD * 2, y)
    b:ClearAllPoints()
    if own then
        b:SetPoint("TOPRIGHT", -SIDE - 4, 0)
    else
        b:SetPoint("TOPLEFT", SIDE, 0)
    end
    Theme.Paint(b.bg, back)
    Theme.Paint(b.text, fore)
    Theme.Paint(b.time, only and "muted" or dim)
    b.bg:SetShown(only == nil)
    b.bg.edge:SetShown(only == nil)
    b.bg.edge:Paint(own and "outEdge" or "inEdge")
    b.tick:SetShown(own)
    b.time:ClearAllPoints()
    b.time:SetPoint("BOTTOMRIGHT", tick and -18 or -6, 4)
    if tick then
        W.SetIcon(b.tick, tick)
        Theme.Paint(b.tick, m.st == 3 and "danger" or only and "muted" or dim)
    end
    return y
end

-- View ---------------------------------------------------------------------------------------------------------------------------------

function Messages.Create(pane)
    local view = setmetatable(
        { pane = pane, rows = {}, free = {}, labels = {}, positions = {}, classes = {}, below = 0, width = 300 },
        Messages
    )
    local frame = CreateFrame("Frame", nil, pane.frame)
    view.frame = frame
    W.Fill(frame, "bg"):SetAllPoints()
    view.scroll = W.Scroll(frame)
    view.scroll:SetAllPoints()

    view.empty = CreateFrame("Frame", nil, frame)
    view.empty:SetSize(10, 10)
    view.empty:SetPoint("CENTER")
    view.empty.text = W.Text(view.empty, "label", "text", "CENTER")
    view.empty.text:SetPoint("CENTER")
    view.empty.bg = W.Fill(view.empty, "service")
    view.empty.bg:SetPoint("TOPLEFT", view.empty.text, "TOPLEFT", -10, 5)
    view.empty.bg:SetPoint("BOTTOMRIGHT", view.empty.text, "BOTTOMRIGHT", 10, -5)

    -- Everything that floats above the bubbles.
    local over = CreateFrame("Frame", nil, frame)
    over:SetAllPoints()
    over:SetFrameLevel(view.scroll:GetFrameLevel() + 20)
    view.day = createLabel({ scroll = { child = over } })
    view.day:SetPoint("TOPLEFT", 0, -4)
    view.day:SetPoint("TOPRIGHT", 0, -4)
    view.day:SetHeight(18)
    view.day.strip:Hide()
    view.day:Hide()

    view.down = W.IconBox(over, "Down", 24, false, L["Newest message"], function() view:ToEnd() end)
    view.down:SetPoint("BOTTOMRIGHT", -14, 8)
    view.downBadge = W.Badge(view.down)
    view.downBadge:SetPoint("CENTER", view.down, "TOP", 0, 0)
    view.down:Hide()

    view.scroll.OnScroll = function() view:Scrolled() end
    frame:SetScript("OnSizeChanged", function()
        local width = math.floor(frame:GetWidth())
        if view.chat and (width ~= view.width or view.height ~= frame:GetHeight()) then
            view:Render(view.scroll:AtEnd())
        end
    end)
    return view
end

function Messages:SetChat(chat, index)
    if self.chat then self.day:Hide() end
    self.chat = chat
    self.below = 0
    self.divider = nil
    if not chat then
        self:Render()
        return
    end
    local count = #chat.messages
    if chat.unread > 0 and chat.unread <= count then self.divider = chat.messages[count - chat.unread + 1] end
    self.last = count
    self.first = math.max(1, count - PAGE + 1)
    if index then
        self:Jump(index)
        return
    end
    if self.divider and chat.unread > 8 then
        self.first = math.max(1, math.min(self.first, count - chat.unread - 10))
        self:Render(true)
        local y = self.positions[self.divider]
        if y then self.scroll:ScrollTo(y - 60, true) end
        return
    end
    self:Render(true)
end

function Messages:Release()
    for m, row in pairs(self.rows) do
        row:Hide()
        self.free[#self.free + 1] = row
        self.rows[m] = nil
    end
end

local function sameRun(a, b)
    return a
        and b
        and a.k ~= "sys"
        and b.k ~= "sys"
        and a.o == b.o
        and a.s == b.s
        and math.abs(b.t - a.t) < 300
        and ns.DayKey(a.t) == ns.DayKey(b.t)
end

function Messages:Label(index, text, strip, y)
    local label = self.labels[index]
    if not label then
        label = createLabel(self)
        self.labels[index] = label
    end
    label.text:SetWidth(0)
    label.text:SetWordWrap(false)
    label.text:SetText(text)
    if label.text:GetStringWidth() > self.width - 60 then
        label.text:SetWordWrap(true)
        label.text:SetWidth(self.width - 60)
    end
    label.strip:SetShown(strip)
    label.bg:SetShown(not strip)
    local height = math.max(18, math.ceil(label.text:GetStringHeight()) + 5)
    label:SetHeight(height)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", 0, -y)
    label:SetPoint("TOPRIGHT", 0, -y)
    label:Show()
    return height
end

function Messages:Render(toEnd)
    local chat = self.chat
    self.width = math.floor(self.frame:GetWidth())
    self.height = self.frame:GetHeight()
    if self.width < 50 then return end
    for _, label in ipairs(self.labels) do
        label:Hide()
    end
    if not chat or #chat.messages == 0 then
        self:Release()
        wipe(self.positions)
        self.scroll:SetContent(0)
        self.down:Hide()
        self.empty:Show()
        self.empty.text:SetText(chat and L["No messages yet"] or L["Select a chat"])
        return
    end
    self.empty:Hide()

    -- Keep the topmost visible message where it is.
    local anchor, anchorShift
    if not toEnd then
        for m, y in pairs(self.positions) do
            if y >= self.scroll.offset and (not anchor or y < self.positions[anchor]) then anchor = m end
        end
        if anchor then anchorShift = self.positions[anchor] - self.scroll.offset end
    end

    local list = chat.messages
    self.last = math.min(self.last, #list)
    self.first = math.max(1, math.min(self.first, self.last))
    local used, positions, labels, y = {}, {}, 0, 6
    self.dayMarks = {}
    for i = self.first, self.last do
        local m, previous = list[i], list[i - 1]
        if i == self.first or not previous or ns.DayKey(previous.t) ~= ns.DayKey(m.t) then
            labels = labels + 1
            self.dayMarks[#self.dayMarks + 1] = { y = y, t = m.t }
            y = y + self:Label(labels, ns.DayLabel(m.t), false, y) + 4
            previous = nil
        end
        if m == self.divider then
            labels = labels + 1
            y = y + self:Label(labels, L["Unread messages"], true, y) + 5
            previous = nil
        end
        positions[m] = y
        if m.k == "sys" then
            labels = labels + 1
            y = y + self:Label(labels, Text.Preview(m.x), false, y) + 4
        else
            local first = not sameRun(previous, m)
            local last = not sameRun(m, i < #list and list[i + 1] ~= self.divider and list[i + 1] or nil)
            local row = self.rows[m] or table.remove(self.free) or createRow(self)
            used[m] = row
            self.rows[m] = nil
            if m.c and m.s then self.classes[m.s] = m.c end
            local height = layoutRow(self, row, m, first)
            row:SetHeight(height)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", 0, -y)
            row:Show()
            y = y + height + (last and 6 or 2)
        end
    end
    self:Release()
    self.rows, self.positions = used, positions

    -- A short chat sits at the bottom, next to the input.
    local total, view = y + 4, self.scroll:GetHeight()
    self.scroll:SetContent(math.max(total, view))
    local shift = math.max(0, view - total)
    if shift ~= self.shift then self.shift = shift end
    if shift > 0 then
        for m, row in pairs(used) do
            row:SetPoint("TOPLEFT", 0, -positions[m] - shift)
            row:SetPoint("TOPRIGHT", 0, -positions[m] - shift)
        end
        for i = 1, labels do
            local label = self.labels[i]
            local _, _, _, _, top = label:GetPoint(1)
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 0, top - shift)
            label:SetPoint("TOPRIGHT", 0, top - shift)
        end
    end
    if toEnd then
        self.scroll:ScrollTo(self.scroll.max, true)
    elseif anchor and positions[anchor] then
        self.scroll:ScrollTo(positions[anchor] - anchorShift, true)
    end
end

-- Whether one of these people is named in a visible message; keys as in Players.info.
function Messages:Shows(keys)
    if not self.chat or not Store.IsGroup(self.chat) then return false end
    for m in pairs(self.rows) do
        if m.s and not m.o and keys[ns.Lower(ns.CleanName(m.s))] then return true end
    end
    return false
end

function Messages:Scrolled()
    if not self.chat or self.busy then return end
    local s, count = self.scroll, #self.chat.messages
    self.busy = true
    if s.offset < 200 and self.first > 1 and s.max > 0 then
        self.first = math.max(1, self.first - PAGE)
        if self.last - self.first > WINDOW then self.last = self.first + WINDOW end
        self:Render()
    elseif s.max - s.offset < 200 and self.last < count then
        self.last = math.min(count, self.last + PAGE)
        if self.last - self.first > WINDOW then self.first = self.last - WINDOW end
        self:Render()
    end
    self.busy = nil

    local atEnd = self.last >= count and s:AtEnd()
    if atEnd and (self.below > 0 or self.chat.unread > 0) then
        self.below = 0
        if self.pane:IsActive() then Store.MarkRead(self.chat) end
    end
    self.down:SetShown(not atEnd)
    self.downBadge:Set(self.below)

    -- The day of the topmost message floats along while scrolling.
    local current
    for _, mark in ipairs(self.dayMarks or {}) do
        if mark.y + 8 < s.offset then current = mark end
    end
    if current and not atEnd then
        self.day.text:SetText(ns.DayLabel(current.t))
        self.day:Show()
        self.dayToken = (self.dayToken or 0) + 1
        local token = self.dayToken
        C_Timer.After(1.5, function()
            if token == self.dayToken then self.day:Hide() end
        end)
    else
        self.day:Hide()
    end
end

function Messages:AtEnd() return self.chat ~= nil and (self.last or 0) >= #self.chat.messages and self.scroll:AtEnd() end

function Messages:ToEnd()
    if not self.chat then return end
    local count = #self.chat.messages
    if self.last < count then
        self.last, self.first = count, math.max(1, count - PAGE + 1)
        self:Render(true)
    else
        self.scroll:ScrollTo(self.scroll.max)
    end
end

function Messages:Added(m)
    local wasEnd = self.last >= #self.chat.messages - 1 and self.scroll:AtEnd()
    if wasEnd or m.o then
        self.last = #self.chat.messages
        if self.last - self.first > WINDOW then self.first = self.last - PAGE end
        if m.o then self.divider = nil end
        local from = self.scroll.offset
        self:Render(true)
        if wasEnd and from < self.scroll.max and from > 0 then
            self.scroll:ScrollTo(from, true)
            self.scroll:ScrollTo(self.scroll.max)
        end
    else
        self.below = self.below + 1
        if self.last == #self.chat.messages - 1 then
            self.last = #self.chat.messages
            self:Render()
        end
        self.down:Show()
        self.downBadge:Set(self.below)
    end
end

function Messages:Jump(index)
    local list = self.chat.messages
    local m = list[index]
    if not m then return end
    self.first = math.max(1, index - 30)
    self.last = math.min(#list, index + 40)
    self.busy = true
    self:Render(true)
    self.scroll:ScrollTo((self.positions[m] or 0) - self.scroll:GetHeight() / 3, true)
    self.busy = nil
    self:Scrolled()
    local row = self.rows[m]
    if not row then return end
    local left = 1.4
    row:SetScript("OnUpdate", function(_, elapsed)
        left = left - elapsed
        row.flash:SetAlpha(math.max(0, math.min(0.28, left * 0.28)))
        if left <= 0 then row:SetScript("OnUpdate", nil) end
    end)
end

function Messages:JumpToText(text, before)
    local list, from = self.chat.messages, nil
    for i = #list, 1, -1 do
        if list[i] == before then from = i - 1 end
        if from and i <= from and list[i].x == text then
            self:Jump(i)
            return
        end
    end
end

function Messages:Menu(m)
    local chat, pane = self.chat, self.pane
    local items = {}
    local function add(text, icon, run, danger)
        items[#items + 1] = { text = text, icon = icon, run = run, danger = danger }
    end
    local readOnly = Store.ReadOnly()
    if m.st == 3 and not readOnly then add(L["Send again"], "Send", function() ns.Engine.Resend(chat, m) end) end
    if not readOnly then add(L["Reply"], "Reply", function() pane:ReplyTo(m) end) end
    add(L["Copy text"], "Copy", function() W.CopyText(L["Copy text"], (Text.Plain(m.x):gsub("||", "|"))) end)
    local urls = Text.Urls(m.x)
    if urls[1] then add(L["Copy link"], "Link", function() W.CopyText(L["Open link"], urls[1]) end) end
    if Store.IsGroup(chat) and not m.o and chat.kind ~= "community" and not readOnly then
        add(L["Whisper to %s"]:format(m.s), "Person", function() ns.UI.OpenChat(Store.WhisperChat(m.s), true) end)
    end
    add(L["Delete"], "Trash", function() Store.DeleteMessage(chat, m) end, true)
    W.Menu(items, {
        reactions = not readOnly and ns.Comm.CanReact(chat) and function(emoji) ns.Comm.React(chat, m, emoji) end
            or nil,
    })
end

ns.Messages = Messages
