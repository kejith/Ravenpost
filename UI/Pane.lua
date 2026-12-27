-- One conversation: header, messages and the input. Used by the main window and by popped out windows.
local _, ns = ...
local L = ns.L
local W, Theme, Text, Store = ns.W, ns.Theme, ns.Text, ns.Store

local Pane = {}
Pane.__index = Pane
ns.Pane = Pane
Pane.all = {}

local HEADER, SEARCH, INPUT, REPLY = 36, 32, 32, 32
local sentHistory, MAX_SENT = {}, 30

-- Title and status line -------------------------------------------------------------------------------------------------------------

local function groupStatus(chat)
    if chat.kind == "guild" or chat.kind == "officer" then
        local online = 0
        for _, member in pairs(ns.Players.guild) do
            if member.state ~= "offline" then online = online + 1 end
        end
        return online > 0 and L["%d online"]:format(online) or ""
    elseif chat.kind == "party" or chat.kind == "raid" or chat.kind == "instance" then
        local count = GetNumGroupMembers()
        return count > 0 and L["%d members"]:format(count) or L["not in a group"]
    elseif chat.kind == "channel" then
        return L["Channel"]
    elseif chat.kind == "nearby" then
        return L["Say and yell around you"]
    end
    return L["Community"]
end

function ns.StatusLine(chat)
    if ns.Comm.IsTyping(chat) then return L["typing…"], "accent" end
    if Store.IsGroup(chat) then return groupStatus(chat), "muted" end
    local state, text = ns.Players.Presence(chat)
    if text == "" then
        local e = ns.Players.Get(chat.target or chat.name)
        text = e and e.class or ""
    end
    return text, state == "online" and "accent" or "muted"
end

-- Construction ---------------------------------------------------------------------------------------------------------------------------

function Pane.Create(parent, opts)
    local pane = setmetatable({ opts = opts or {} }, Pane)
    local frame = CreateFrame("Frame", nil, parent)
    pane.frame = frame
    if pane.opts.bar then
        pane:BuildBar(pane.opts.bar)
    else
        pane:BuildHeader()
    end
    pane.messages = ns.Messages.Create(pane)
    pane:BuildComposer()
    pane.messages.frame:SetPoint("BOTTOMRIGHT", pane.composer, "TOPRIGHT", 0, 0)
    pane:BuildSearch()
    Pane.all[#Pane.all + 1] = pane
    pane:SetChat(nil)
    return pane
end

-- A window of its own needs no header: its title bar says who it is and carries the buttons.
function Pane:BuildBar(bar)
    self.header = bar
    bar.dot = W.Dot(bar)
    bar.status = W.Text(bar, "small", "muted")
    bar.more = W.BarButton(bar, "More", L["More"], function(b) self:ChatMenu(b) end)
    bar.more:SetPoint("RIGHT", bar.dock, "LEFT", -3, 0)
    bar.search = W.BarButton(bar, "Search", L["Search in this chat"], function() self:ToggleSearch() end)
    bar.search:SetPoint("RIGHT", bar.more, "LEFT", -3, 0)
    bar:SetScript("OnClick", function()
        if self.chat then ns.UI.ToggleProfile(self) end
    end)
    bar:SetScript("OnSizeChanged", function() self:PlaceHeader() end)
end

function Pane:BuildHeader()
    local h = CreateFrame("Button", nil, self.frame)
    self.header = h
    h:SetPoint("TOPLEFT")
    h:SetPoint("TOPRIGHT")
    h:SetHeight(HEADER)
    W.Fill(h, "header"):SetAllPoints()
    local line = W.Fill(h, "line", "BORDER")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)

    h.back = W.IconButton(h, "Back", 22, L["Back"], function() self.opts.onBack() end)
    h.back:SetPoint("LEFT", 5, 0)
    h.back:Hide()
    h.title = W.Text(h, "strong", "text")
    h.dot = W.Dot(h)
    h.status = W.Text(h, "small", "muted")

    h.more = W.IconButton(h, "More", 22, L["More"], function(b) self:ChatMenu(b) end)
    h.more:SetPoint("RIGHT", -6, 0)
    h.pop = W.IconButton(h, "PopOut", 22, L["Open in its own window"], function()
        local chat = self.chat
        if chat then ns.UI.PopOut(chat, true) end
    end)
    h.pop:SetPoint("RIGHT", h.more, "LEFT", -1, 0)
    h.search = W.IconButton(h, "Search", 22, L["Search in this chat"], function() self:ToggleSearch() end)
    h.search:SetPoint("RIGHT", h.pop, "LEFT", -1, 0)
    h:SetScript("OnClick", function()
        if self.chat then ns.UI.ToggleProfile(self) end
    end)
    self:SetCompact(false)
end

function Pane:SetCompact(on)
    local h = self.header
    h.back:SetShown(on)
    h.left = on and 32 or 9
    self:PlaceHeader()
end

function Pane:PlaceHeader()
    if self.opts.bar then return self:PlaceBar() end
    local h = self.header
    h.title:SetPoint("TOPLEFT", h.left, -4)
    h.title:SetPoint("TOPRIGHT", -80, -4)
    h.dot:SetPoint("BOTTOMLEFT", h.left, 7)
    h.status:SetPoint("BOTTOMLEFT", h.left + (h.dot:IsShown() and 10 or 0), 4)
    h.status:SetPoint("BOTTOMRIGHT", -80, 4)
end

-- Name, presence and status in one line. The status gives way to a long name, except while the other side is typing.
function Pane:PlaceBar()
    local bar = self.header
    local dot = bar.dot:IsShown() and 11 or 0
    local buttons = bar.closeAll and bar.closeAll:IsShown() and 110 or 90
    local room = bar:GetWidth() - 9 - buttons - dot
    local status = math.ceil(bar.status:GetUnboundedStringWidth()) + 1
    local typing = self.chat and ns.Comm.IsTyping(self.chat)
    local name = math.ceil(bar.title:GetUnboundedStringWidth()) + 1
    name = math.max(20, math.min(name, typing and room - status - 7 or room))
    bar.title:SetWidth(name)
    bar.dot:SetPoint("LEFT", bar.title, "RIGHT", 6, 0)
    local left = math.min(status, room - name - 7)
    bar.status:SetShown(left >= math.min(status, 30))
    bar.status:SetPoint("LEFT", bar.title, "RIGHT", dot + 7, 0)
    bar.status:SetWidth(math.max(1, left))
end

-- What is above the messages: the header, or in a window of its own only the open search.
function Pane:PlaceMessages()
    local top = 0
    if self.opts.bar then
        top = self.searchBar:IsShown() and SEARCH or 0
    elseif self.chat then
        top = HEADER
    end
    self.messages.frame:SetPoint("TOPLEFT", 0, -top)
end

-- Search inside the chat: replaces the header while it is open, or opens below the title bar.
function Pane:BuildSearch()
    local inBar = self.opts.bar ~= nil
    local bar = CreateFrame("Frame", nil, inBar and self.frame or self.header)
    self.searchBar = bar
    if inBar then
        bar:SetPoint("TOPLEFT")
        bar:SetPoint("TOPRIGHT")
        bar:SetHeight(SEARCH)
        local line = W.Fill(bar, "line", "BORDER")
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(1)
    else
        bar:SetAllPoints()
        bar:SetFrameLevel(self.header:GetFrameLevel() + 10)
    end
    bar:EnableMouse(true)
    local back = W.Fill(bar, "cover")
    back:SetPoint("TOPLEFT")
    back:SetPoint("BOTTOMRIGHT", 0, 1)
    bar.close = W.IconButton(bar, "Close", 22, L["Close"], function() self:ToggleSearch(false) end)
    bar.close:SetPoint("RIGHT", -6, 0)
    bar.next = W.IconButton(bar, "Down", 22, L["Newer hit"], function() self:Hit(-1) end)
    bar.next:SetPoint("RIGHT", bar.close, "LEFT", -1, 0)
    bar.prev = W.IconButton(bar, "Up", 22, L["Older hit"], function() self:Hit(1) end)
    bar.prev:SetPoint("RIGHT", bar.next, "LEFT", -1, 0)
    bar.count = W.Text(bar, "small", "muted", "RIGHT")
    bar.count:SetPoint("RIGHT", bar.prev, "LEFT", -6, 0)
    bar.count:SetWidth(50)
    bar.field = W.Field(bar, L["Search in this chat"], "Search")
    bar.field:SetPoint("LEFT", 8, 0)
    bar.field:SetPoint("RIGHT", bar.count, "LEFT", -8, 0)
    bar.field.OnChange = function(text)
        self.hits = self.chat and Store.Search(text, self.chat) or {}
        self.hit = 0
        self:Hit(1)
    end
    bar.field.OnEnter = function() self:Hit(IsShiftKeyDown() and -1 or 1) end
    bar.field.OnEscape = function() self:ToggleSearch(false) end
    bar:Hide()
end

function Pane:ToggleSearch(on)
    if on == nil then on = not self.searchBar:IsShown() end
    if on and not self.chat then return end
    self.searchBar:SetShown(on)
    self.header.search:SetActive(on)
    self:PlaceMessages()
    self.searchBar.count:SetText("")
    if on then
        self.searchBar.field.edit:SetFocus()
    else
        self.searchBar.field.edit:SetText("")
        self.searchBar.field.edit:ClearFocus()
    end
end

function Pane:Hit(step)
    local hits = self.hits or {}
    if #hits == 0 then
        self.searchBar.count:SetText(self.searchBar.field.edit:GetText() ~= "" and L["No hits"] or "")
        return
    end
    self.hit = (self.hit + step - 1) % #hits + 1
    self.searchBar.count:SetText(L["%d of %d"]:format(self.hit, #hits))
    self.messages:Jump(hits[self.hit].index)
end

-- Input ------------------------------------------------------------------------------------------------------------------------------------------

function Pane:BuildComposer()
    local c = CreateFrame("Frame", nil, self.frame)
    self.composer = c
    c:SetPoint("BOTTOMLEFT")
    c:SetPoint("BOTTOMRIGHT")
    W.Fill(c, "header"):SetAllPoints()

    c.emoji = W.IconButton(c, "Smile", 22, L["Emoji and quick replies"], function(b) ns.Emoji.Toggle(self, b) end)
    c.emoji:SetPoint("BOTTOMLEFT", 5, 5)
    c.send = W.IconBox(c, "Send", 22, true, L["Send"], function() self:Submit() end)
    c.send:SetPoint("BOTTOMRIGHT", -14, 5)
    c.parts = W.Text(c, "tiny", "muted", "CENTER")
    c.parts:SetPoint("BOTTOM", c.send, "TOP", 0, 2)

    c.scroll = W.Scroll(c)
    c.scroll:SetPoint("BOTTOMLEFT", 32, 7)
    c.scroll:SetPoint("BOTTOMRIGHT", -42, 7)
    local e = CreateFrame("EditBox", nil, c.scroll.child)
    c.edit = e
    e:SetPoint("TOPLEFT")
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    e:SetFontObject(Theme.Fonts.body)
    e:SetSpacing(2)
    Theme.Paint(e, "text")
    c.hint = W.Text(c, "body", "muted")
    c.hint:SetPoint("LEFT", c.scroll, "LEFT", 0, 0)
    c.hint:SetPoint("RIGHT", c.scroll, "RIGHT", 0, 0)
    c.scroll:EnableMouse(true)
    c.scroll:SetScript("OnMouseDown", function() e:SetFocus() end)

    e:SetScript("OnTextChanged", function(_, user) self:TextChanged(user) end)
    e:SetScript("OnEnterPressed", function() self:Submit() end)
    e:SetScript("OnEscapePressed", function()
        if self.reply then
            self:ReplyTo(nil)
        else
            e:ClearFocus()
        end
    end)
    e:SetScript("OnTabPressed", function() ns.UI.NextUnread(self.opts.bar == nil) end)
    e:SetScript("OnArrowPressed", function(_, key) self:Recall(key) end)
    e:SetScript("OnEditFocusGained", function()
        ns.UI.focused = self
        if self.chat and self.messages:AtEnd() then Store.MarkRead(self.chat) end
    end)
    e:SetScript("OnEditFocusLost", function()
        if self.chat then ns.Comm.SendTyping(self.chat, false) end
    end)
    e:SetScript("OnCursorChanged", function(_, _, y, _, height)
        local top, s = -y, c.scroll
        if top < s.offset then
            s:ScrollTo(top, true)
        elseif top + height > s.offset + s:GetHeight() then
            s:ScrollTo(top + height - s:GetHeight(), true)
        end
    end)

    -- Reply strip above the input.
    local r = CreateFrame("Frame", nil, c)
    c.reply = r
    r:SetPoint("TOPLEFT")
    r:SetPoint("TOPRIGHT")
    r:SetHeight(REPLY)
    r.icon = W.Icon(r, "Reply", 14, "accent")
    r.icon:SetPoint("LEFT", 9, 0)
    r.bar = W.Fill(r, "accent", "ARTWORK")
    r.bar:SetPoint("LEFT", 32, 0)
    r.bar:SetSize(2, 24)
    r.name = W.Text(r, "small", "accent")
    r.name:SetPoint("TOPLEFT", 39, -4)
    r.text = W.Text(r, "small", "text")
    r.text:SetPoint("BOTTOMLEFT", 39, 4)
    r.text:SetPoint("BOTTOMRIGHT", -42, 4)
    r.close = W.IconButton(r, "Close", 18, L["Cancel"], function() self:ReplyTo(nil) end)
    r.close:SetPoint("RIGHT", -16, 0)
    r:Hide()

    -- Shown instead of the input when the chat cannot be written to.
    c.blocked = CreateFrame("Frame", nil, c)
    c.blocked:SetAllPoints()
    c.blocked:SetFrameLevel(c:GetFrameLevel() + 20)
    c.blocked:EnableMouse(true)
    W.Fill(c.blocked, "cover"):SetAllPoints()
    c.blocked.text = W.Text(c.blocked, "label", "muted", "CENTER")
    c.blocked.text:SetPoint("CENTER", 10, 0)
    c.blocked.icon = W.Icon(c.blocked, "Lock", 12, "muted")
    c.blocked.icon:SetPoint("RIGHT", c.blocked.text, "LEFT", -6, 0)
    c.blocked:Hide()

    local line = W.Fill(c, "line", "BORDER")
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(1)
    c:SetHeight(INPUT)
    c:SetScript("OnSizeChanged", function() self:FitComposer() end)
end

-- The input grows with its text, up to six lines.
function Pane:FitComposer()
    local c = self.composer
    local width = math.floor(c:GetWidth()) - 74
    if width < 40 then return end
    c.edit:SetWidth(width)
    local line = ns.settings.fontSize + 5
    local text = math.max(line, c.edit:GetHeight())
    local shown = math.min(text, line * 6)
    c.scroll:SetHeight(shown)
    local bottom = math.floor((INPUT - line) / 2)
    c.scroll:SetPoint("BOTTOMLEFT", 32, bottom)
    c.scroll:SetPoint("BOTTOMRIGHT", -42, bottom)
    c.scroll:SetContent(text)
    local height = math.max(INPUT, shown + INPUT - line) + (self.reply and REPLY or 0)
    if math.abs(height - c:GetHeight()) > 0.5 then
        local atEnd = self.messages and self.messages:AtEnd()
        c:SetHeight(height)
        if atEnd then self.messages:Render(true) end
    end
end

function Pane:TextChanged(user)
    local c, text = self.composer, self.composer.edit:GetText()
    c.hint:SetShown(text == "")
    local empty = ns.Trim(text) == ""
    c.send:SetPrimary(not empty)
    local parts = #text > Text.MAX_BYTES and #Text.Split(text) or 1
    c.parts:SetText(parts > 1 and "×" .. parts or "")
    self:FitComposer()
    if not user or not self.chat then return end
    -- A command is not typing to the other side.
    if not empty and text:sub(1, 1) ~= "/" then ns.Comm.SendTyping(self.chat, true) end
end

-- Text an addon puts into the game's chat input is tainted: the game may then block the command, or later actions of
-- that input. So a command stays where it was typed, marked for copying.
function Pane.RefuseCommand(edit, text)
    if ns.Trim(text):sub(1, 1) ~= "/" then return false end
    edit:HighlightText()
    ns.Print(L["Commands do not run here. Copy the text (Ctrl+C) and paste it into the game's chat."])
    return true
end

function Pane:Submit()
    local e, chat = self.composer.edit, self.chat
    local text = ns.Trim(e:GetText())
    if not chat then return end
    if text == "" then
        e:ClearFocus()
        return
    end
    if Pane.RefuseCommand(e, text) then return end
    local ok, why = ns.Engine.Send(chat, text, self.reply)
    if not ok then
        if why then ns.Print(why) end
        return
    end
    if sentHistory[#sentHistory] ~= text then table.insert(sentHistory, text) end
    if #sentHistory > MAX_SENT then table.remove(sentHistory, 1) end
    self.recall = nil
    e:SetText("")
    chat.draft = nil
    self:ReplyTo(nil)
    self.messages:ToEnd()
end

function Pane:Recall(key)
    if key ~= "UP" and key ~= "DOWN" then return end
    local e = self.composer.edit
    if not self.recall and e:GetText() ~= "" then return end
    local index = (self.recall or #sentHistory + 1) + (key == "UP" and -1 or 1)
    if index < 1 then return end
    self.recall = index <= #sentHistory and index or nil
    e:SetText(self.recall and sentHistory[self.recall] or "")
end

function Pane:ReplyTo(m)
    self.reply = m
    local r = self.composer.reply
    r:SetShown(m ~= nil)
    if m then
        local name = m.o and ns.PlayerName() or m.s or self.chat.name
        r.name:SetText(name)
        Theme.PaintName(r.name, m.c or ns.Players.ClassOf(name, self.chat), "accent")
        r.text:SetText(Text.Preview(m.x))
        self:Focus()
    end
    self:FitComposer()
end

function Pane:Focus()
    if self.chat and not self.composer.blocked:IsShown() then self.composer.edit:SetFocus() end
end

function Pane:Insert(text)
    self.composer.edit:Insert(text)
    self:Focus()
end

-- State --------------------------------------------------------------------------------------------------------------------------------------------------

function Pane:SaveDraft()
    if not self.chat then return end
    local text = self.composer.edit:GetText()
    local draft = ns.Trim(text) ~= "" and text or nil
    if draft ~= self.chat.draft then
        self.chat.draft = draft
        ns.Fire("CHATS")
    end
end

function Pane:SetChat(chat, index)
    if self.chat ~= chat then
        self:SaveDraft()
        self.reply = nil
        self.composer.reply:Hide()
        if self.searchBar:IsShown() then self:ToggleSearch(false) end
        self.chat = chat
        self.composer.edit:SetText(chat and chat.draft or "")
        self.recall = nil
    end
    self.header:SetShown(chat ~= nil)
    self.composer:SetShown(chat ~= nil)
    self:PlaceMessages()
    self:RefreshHeader()
    self:RefreshBlocked()
    self:FitComposer()
    self.messages:SetChat(chat, index)
    if chat and self:IsActive() and self.messages:AtEnd() then Store.MarkRead(chat) end
end

function Pane:IsActive() return self.frame:IsVisible() and not Store.ReadOnly() end

function Pane:RefreshHeader()
    local chat = self.chat
    if not chat then return end
    local h = self.header
    local classFile, level = ns.Players.Who(chat)
    h.title:SetText(Theme.WithLevel(chat.name, level))
    Theme.PaintName(h.title, classFile, self.opts.bar and "accent")
    W.SetDot(h.dot, (ns.Players.Presence(chat)))
    local text, key = ns.StatusLine(chat)
    h.status:SetText(text)
    -- Next to the name in the title bar the dot is enough color; only typing stands out.
    if self.opts.bar and not ns.Comm.IsTyping(chat) then key = "muted" end
    Theme.Paint(h.status, key)
    self:PlaceHeader()
end

function Pane:RefreshBlocked()
    local chat, b = self.chat, self.composer.blocked
    if not chat then return end
    local ok, why = ns.Engine.CanSend(chat)
    b:SetShown(not ok)
    if not ok then
        b.text:SetText(why)
        self.composer.edit:ClearFocus()
    end
    local hint = Store.IsGroup(chat) and L["Message to %s"]:format(chat.name) or L["Message"]
    self.composer.hint:SetText(hint)
end

-- Menus ----------------------------------------------------------------------------------------------------------------------------------------------------

function ns.PersonItems(name, classic)
    -- Commands take a surname only in the spelling of links: "First-Last".
    local linkName = C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator(name)
    local items = {
        {
            text = L["Invite to group"],
            icon = "Add",
            run = function() C_PartyInfo.InviteUnit(name) end,
        },
        {
            text = L["Who is this?"],
            icon = "Search",
            command = ("%s %s%s"):format(SLASH_WHO1 or "/who", WHO_TAG_EXACT or "x-", linkName),
        },
    }
    if not ns.Players.friends[ns.Lower(ns.CleanName(name))] then
        local legacy = C_FriendList.IsLegacyFriendSystemEnabled()
        table.insert(items, {
            text = L["Add friend"],
            icon = "Person",
            command = legacy and (SLASH_FRIENDS1 or "/friend") .. " " .. linkName or nil,
            run = function() C_BattleNet.SendTitleFriendInviteByName(name) end,
        })
    end
    if classic then
        table.insert(items, {
            text = L["Ignore player"],
            icon = "Mute",
            danger = true,
            run = function()
                W.Confirm(
                    L["Ignore player"],
                    L["%s can no longer write to you."]:format(name),
                    L["Ignore"],
                    function() C_FriendList.AddIgnore(name) end
                )
            end,
        })
    end
    return items
end

function Pane:PersonMenu(m)
    if Store.ReadOnly() or self.chat.kind == "community" then return end
    local items = ns.PersonItems(m.s, true)
    table.insert(items, 1, {
        text = L["Whisper to %s"]:format(m.s),
        icon = "Person",
        run = function() ns.UI.OpenChat(Store.WhisperChat(m.s), true) end,
    })
    W.Menu(items)
end

function Pane:ChatMenu(anchor)
    if self.chat then W.Menu(ns.ChatItems(self.chat, self), { anchor = anchor }) end
end

function ns.ChatItems(chat, pane)
    local items = {}
    local function add(text, icon, run, danger)
        items[#items + 1] = { text = text, icon = icon, run = run, danger = danger }
    end
    if pane then
        add(L["Info"], "Info", function() ns.UI.ToggleProfile(pane, true) end)
    else
        add(L["Open in its own window"], "PopOut", function() ns.UI.PopOut(chat, true) end)
    end
    if chat.unread > 0 then add(L["Mark as read"], "CheckDouble", function() Store.MarkRead(chat) end) end
    add(chat.pinned and L["Unpin"] or L["Pin"], "Pin", function() Store.Toggle(chat, "pinned") end)
    add(
        chat.muted and L["Unmute"] or L["Mute"],
        chat.muted and "Bell" or "Mute",
        function() Store.Toggle(chat, "muted") end
    )
    add(
        chat.archived and L["Take out of archive"] or L["Archive"],
        "Archive",
        function() Store.Toggle(chat, "archived") end
    )
    if chat.kind == "whisper" and pane and not Store.ReadOnly() then
        for _, item in ipairs(ns.PersonItems(chat.target, true)) do
            items[#items + 1] = item
        end
    end
    add(L["Copy as text"], "Copy", function() W.CopyText(chat.name, Text.Export(chat, chat.messages, "text")) end)
    add(L["Copy as BBCode"], "Copy", function() W.CopyText(chat.name, Text.Export(chat, chat.messages, "bbcode")) end)
    add(L["Clear history"], "Eraser", function()
        W.Confirm(
            L["Clear history"],
            L["All messages with %s are deleted. This cannot be undone."]:format(chat.name),
            L["Clear"],
            function() Store.Clear(chat) end
        )
    end, true)
    add(L["Delete chat"], "Trash", function()
        W.Confirm(
            L["Delete chat"],
            L["The chat with %s and its history are deleted. This cannot be undone."]:format(chat.name),
            L["Delete"],
            function() Store.DeleteChat(chat) end
        )
    end, true)
    return items
end

-- Updates from the rest of the addon ---------------------------------------------------------------------------------------------------------------------------

local function each(fn)
    for _, pane in ipairs(Pane.all) do
        if pane.chat then fn(pane) end
    end
end

ns.Listen("MESSAGE", function(chat, m)
    each(function(pane)
        if pane.chat == chat then
            pane.messages:Added(m)
            pane:RefreshHeader()
        end
    end)
end)
local function rerender(chat)
    each(function(pane)
        if pane.chat == chat then pane.messages:Render(pane.messages:AtEnd()) end
    end)
end
ns.Listen("MESSAGE_CHANGED", rerender)
ns.Listen("HISTORY", rerender)
ns.Listen("CHAT_DELETED", function(chat)
    each(function(pane)
        if pane.chat == chat then pane:SetChat(nil) end
    end)
end)
ns.Listen("TYPING", function(chat)
    each(function(pane)
        if pane.chat == chat then pane:RefreshHeader() end
    end)
end)
ns.Listen("PRESENCE", function() each(Pane.RefreshHeader) end)
ns.Listen("PEOPLE", function(keys)
    each(function(pane)
        pane:RefreshHeader()
        if pane.messages:Shows(keys) then pane.messages:Render(pane.messages:AtEnd()) end
    end)
end)
ns.Listen("CHATS", function() each(Pane.RefreshHeader) end)
ns.Listen("LOCK", function() each(Pane.RefreshBlocked) end)
ns.Listen("THEME", function()
    each(function(pane)
        pane:RefreshHeader()
        pane:TextChanged()
        pane.messages:Render(pane.messages:AtEnd())
    end)
end)
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE" }) do
    ns.On(event, function()
        each(Pane.RefreshBlocked)
        each(Pane.RefreshHeader)
    end)
end
