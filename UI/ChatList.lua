-- Left side: search, folders and the list of chats. Only visible rows exist.
local _, ns = ...
local L = ns.L
local W, Theme, Text, Store = ns.W, ns.Theme, ns.Text, ns.Store

local List = { folder = "all", rows = {}, items = {} }
ns.List = List

local FOLDERS =
    { { "all", L["All"] }, { "personal", L["Personal"] }, { "groups", L["Groups"] }, { "unread", L["Unread"] } }
local HEADER_HEIGHT = 20
local LEFT = 9

-- Two lines, or a single one in the compact list.
local function rowHeight(single) return single and ns.settings.fontSize + 10 or ns.settings.fontSize * 2 + 16 end

-- Rows -------------------------------------------------------------------------------------------------------------------------------------

local function createRow()
    local row = CreateFrame("Button", nil, List.scroll.child)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.back = W.Fill(row, "hover")
    row.back:SetAllPoints()
    row.mark = W.Fill(row, "accent", "ARTWORK")
    row.mark:SetPoint("TOPLEFT")
    row.mark:SetPoint("BOTTOMLEFT")
    row.mark:SetWidth(2)
    row.name = W.Text(row, "name", "text")
    row.levelText = W.Text(row, "name", "muted")
    row.dot = W.Dot(row)
    row.time = W.Text(row, "small", "muted", "RIGHT")
    row.text = W.Text(row, "preview", "muted")
    row.badge = W.Badge(row)
    row.pin = W.Icon(row, "Pin", 10, "muted")
    row.mute = W.Icon(row, "Mute", 10, "muted")
    row.tick = W.Icon(row, "Check", 11, "accent")
    row.section = W.Text(row, "small", "muted")
    row.section:SetPoint("LEFT", 9, 0)
    row:SetScript("OnEnter", function(self)
        self.over = true
        List.Paint(self)
    end)
    row:SetScript("OnLeave", function(self)
        self.over = nil
        List.Paint(self)
    end)
    row:SetScript("OnClick", function(self, button)
        local item = self.item
        if item.kind == "chat" and button == "RightButton" then
            W.Menu(ns.ChatItems(item.chat))
        elseif button == "LeftButton" and item.run then
            item.run()
        elseif button == "LeftButton" and item.chat then
            ns.UI.OpenChat(item.chat, true, item.index)
        end
    end)
    return row
end

function List.Paint(row)
    local item = row.item
    local selected = item.kind == "chat" and List.selected == item.chat
    row.back:SetShown(item.kind ~= "header" and (selected or row.over == true))
    Theme.Paint(row.back, selected and "selected" or "hover")
    row.mark:SetShown(selected)
    Theme.PaintName(row.name, item.class, selected and "selText" or "text")
    Theme.Paint(row.levelText, selected and "selMuted" or "muted")
    Theme.Paint(row.time, selected and "selMuted" or "muted")
    Theme.Paint(row.text, selected and "selMuted" or row.textKey or "muted")
    Theme.Paint(row.tick, selected and "selMuted" or "muted")
    for _, icon in ipairs({ row.pin, row.mute }) do
        Theme.Paint(icon, selected and "selMuted" or "muted")
    end
end

-- Name, level and presence in a row. A long name is cut, the level after it stays.
local function placeName(row, level, room)
    row.levelText:SetShown(level ~= nil)
    row.levelText:SetText(level and tostring(level) or "")
    row.levelText:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
    row.dot:SetPoint("LEFT", level and row.levelText or row.name, "RIGHT", 5, 0)
    if level then room = room - math.ceil(row.levelText:GetStringWidth()) - 4 end
    row.name:SetWidth(math.max(20, math.min(room, math.ceil(row.name:GetStringWidth()) + 1)))
end

-- What the next region in the row follows.
local function nameEnd(row)
    return row.dot:IsShown() and row.dot or row.levelText:IsShown() and row.levelText or row.name
end

local TICKS = { [0] = "Clock", [1] = "Check", [2] = "CheckDouble", [3] = "Failed" }

local function withSender(m, text)
    return (m.o and L["You"] or Theme.Named(m.s or "?", m.c or m.s and ns.Players.ClassOf(m.s))) .. ": " .. text
end

local function previewOf(chat)
    if ns.Comm.IsTyping(chat) then return L["typing…"], "accent" end
    if chat.draft and List.selected ~= chat then return L["Draft: %s"]:format(Text.Preview(chat.draft)), "danger" end
    local m = chat.messages[#chat.messages]
    if not m then return L["No messages yet"], "muted" end
    local text = Text.Preview(m.x)
    if m.k == "sys" then return text, "muted", m end
    if Store.IsGroup(chat) then text = withSender(m, text) end
    return text, "muted", m
end

local function fillChat(row, item)
    local chat, compact = item.chat, ns.settings.compactList
    local level
    item.class, level = ns.Players.Who(chat)
    W.SetDot(row.dot, (ns.Players.Presence(chat)))

    local message = item.message
    local text, key, m
    if message then
        text, key = Text.Preview(message.x), "muted"
        if Store.IsGroup(chat) or message.o then text = withSender(message, text) end
    else
        text, key, m = previewOf(chat)
    end
    row.time:SetText((message or chat.last > 0) and ns.ListTime(message and message.t or chat.last) or "")
    row.time:Show()
    row.tick:SetShown(m ~= nil and m.o == true)
    if row.tick:IsShown() then W.SetIcon(row.tick, TICKS[m.st or 1]) end
    row.name:SetText(chat.name)
    row.mute:SetShown(chat.muted == true)
    row.badge:Set(message and 0 or chat.unread, chat.muted)
    row.pin:SetShown(chat.pinned == true and chat.unread == 0 and not message)
    for _, region in ipairs({
        row.time,
        row.tick,
        row.name,
        row.levelText,
        row.dot,
        row.mute,
        row.badge,
        row.pin,
        row.text,
    }) do
        region:ClearAllPoints()
    end
    row.name:SetWidth(0)

    -- Counter or pin: end of the second line, or of the only one.
    local side = row.badge:IsShown() and row.badge:GetWidth() + 5 or row.pin:IsShown() and 14 or 0
    local used = math.ceil(row.time:GetStringWidth())
        + (row.tick:IsShown() and 14 or 0)
        + (chat.muted and 13 or 0)
        + (row.dot:IsShown() and 11 or 0)
        + (compact and side or 0)
        + 14
    local room = List.width - LEFT - used
    placeName(row, level, compact and math.floor(room * 0.65) or room)
    row.mute:SetPoint("LEFT", nameEnd(row), "RIGHT", 3, 0)
    row.tick:SetPoint("RIGHT", row.time, "LEFT", -3, 0)
    if compact then
        row.badge:SetPoint("RIGHT", -8, 0)
        row.pin:SetPoint("RIGHT", -8, 0)
        row.time:SetPoint("RIGHT", -8 - side, 0)
        row.name:SetPoint("LEFT", LEFT, 0)
        row.text:SetPoint("LEFT", chat.muted and row.mute or nameEnd(row), "RIGHT", 6, 0)
        row.text:SetPoint("RIGHT", row.tick:IsShown() and row.tick or row.time, "LEFT", -6, 0)
    else
        row.badge:SetPoint("BOTTOMRIGHT", -8, 6)
        row.pin:SetPoint("BOTTOMRIGHT", -8, 7)
        row.time:SetPoint("TOPRIGHT", -8, -6)
        row.name:SetPoint("TOPLEFT", LEFT, -5)
        row.text:SetPoint("BOTTOMLEFT", LEFT, 6)
        row.text:SetPoint("BOTTOMRIGHT", -8 - side, 6)
    end
    row.text:SetText(text)
    row.text:Show()
    row.textKey = key
end

-- One line: name, level, presence and at the end where the person is.
local function fillPerson(row, item)
    for _, region in ipairs({ row.name, row.levelText, row.dot, row.time }) do
        region:ClearAllPoints()
    end
    for _, region in ipairs({ row.text, row.tick, row.mute, row.pin, row.badge }) do
        region:Hide()
    end
    W.SetDot(row.dot, item.state)
    row.name:SetWidth(0)
    row.name:SetText(item.title or item.name)
    row.name:SetPoint("LEFT", LEFT, 0)
    placeName(row, item.level, List.width - LEFT - 20)
    row.time:SetText(item.detail or "")
    row.time:SetShown(item.detail ~= nil)
    row.time:SetPoint("LEFT", item.level and row.levelText or row.name, "RIGHT", 18, 0)
    row.time:SetPoint("RIGHT", -8, 0)
end

local function fill(row, item)
    row.item = item
    local header = item.kind == "header"
    row.section:SetShown(header)
    row:EnableMouse(not header)
    row.name:SetShown(not header)
    if header then
        row.section:SetText(item.text)
        for _, region in ipairs({ row.levelText, row.dot, row.time, row.text, row.tick, row.mute, row.pin, row.badge }) do
            region:Hide()
        end
    elseif item.kind == "chat" or item.kind == "hit" then
        fillChat(row, item)
    else
        fillPerson(row, item)
    end
    List.Paint(row)
end

-- Content -------------------------------------------------------------------------------------------------------------------------------------

local function openPerson(name, bn)
    local chat = bn and ns.Engine.BNetChat(bn) or Store.WhisperChat(name)
    List.search.edit:SetText("")
    List.search.edit:ClearFocus()
    ns.UI.OpenChat(chat, true)
end

local function build(query)
    local items = {}
    local function add(item) items[#items + 1] = item end
    if query == "" and not List.composing then
        for _, chat in ipairs(Store.List(List.folder)) do
            add({ kind = "chat", chat = chat })
        end
        return items
    end
    local taken = {}
    if query ~= "" then
        local chats = Store.List("all", query)
        if #chats > 0 then add({ kind = "header", text = L["Chats"] }) end
        for _, chat in ipairs(chats) do
            taken[chat.key] = true
            add({ kind = "chat", chat = chat })
        end
    end
    if not Store.ReadOnly() then
        local people = {}
        for _, p in ipairs(ns.Players.Suggest(query, 30)) do
            local key = p.bn and "bn:" .. ns.Lower(p.bn.battleTag) or "w:" .. ns.Lower(p.name)
            if not taken[key] then people[#people + 1] = p end
        end
        if #people > 0 then add({ kind = "header", text = L["Friends and guild"] }) end
        for _, p in ipairs(people) do
            local e = not p.bn and ns.Players.Get(p.name) or {}
            local class, level = e.classFile, e.level
            if p.bn then
                class, level = ns.Players.BNetCharacter(p.bn)
            end
            add({
                kind = "person",
                name = p.name,
                bn = p.bn,
                state = p.state,
                class = class,
                level = level,
                detail = p.bn and "Battle.net" or e.zone,
                run = function() openPerson(p.name, p.bn) end,
            })
        end
        local complete = query:match(ns.HasSurnames() and "^%S+[ %-]%S+$" or "^%S+$")
        if
            #query > 1
            and complete
            and not query:find("[%d#@]")
            and not taken["w:" .. ns.Lower(ns.CleanName(query))]
        then
            local name = ns.CleanName(query):gsub("%S+", function(word)
                local first = ns.FirstChar(word)
                return ns.Upper(first) .. word:sub(#first + 1)
            end)
            add({ kind = "header", text = L["New chat"] })
            add({
                kind = "person",
                name = name,
                title = L["Whisper to %s"]:format(Theme.Named(name, ns.Players.ClassOf(name))),
                run = function() openPerson(name) end,
            })
        end
    end
    if #query > 1 then
        local hits = Store.Search(query, nil, 60)
        if #hits > 0 then add({ kind = "header", text = L["Messages"] }) end
        for _, hit in ipairs(hits) do
            add({ kind = "hit", chat = hit.chat, message = hit.message, index = hit.index })
        end
    end
    return items
end

local function place()
    local offset, height = List.scroll.offset, List.scroll:GetHeight()
    local index = 0
    for _, item in ipairs(List.items) do
        if item.y + item.height > offset and item.y < offset + height then
            index = index + 1
            local row = List.rows[index]
            if not row then
                row = createRow()
                List.rows[index] = row
            end
            row:SetHeight(item.height)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -item.y)
            row:SetPoint("TOPRIGHT", 0, -item.y)
            fill(row, item)
            row:Show()
        end
    end
    for i = index + 1, #List.rows do
        List.rows[i]:Hide()
    end
end

function List.Refresh()
    if not List.frame or not List.frame:IsVisible() then return end
    local query = ns.Trim(List.search.edit:GetText())
    List.width = math.floor(List.scroll:GetWidth())
    List.items = build(query)
    local y = 0
    for _, item in ipairs(List.items) do
        item.y = y
        item.height = item.kind == "header" and HEADER_HEIGHT
            or rowHeight(item.kind == "person" or item.kind == "chat" and ns.settings.compactList)
        y = y + item.height
    end
    List.scroll:SetContent(y + 2)
    place()
    List.empty:SetShown(#List.items == 0)
    List.empty:SetText(
        query ~= "" and L["Nothing found"]
            or List.folder == "unread" and L["All caught up"]
            or List.folder == "archive" and L["The archive is empty"]
            or L["No chats yet"]
    )

    local searching = query ~= "" or List.composing
    for i, tab in ipairs(List.tabs) do
        local on = FOLDERS[i][1] == List.folder and not searching
        Theme.Paint(tab.label, on and "accent" or "muted")
        tab.mark:SetShown(on)
    end
    local loud = Store.Unread("all")
    List.tabs[4].count:Set(loud)
    List.tabs[4].label:SetPoint("CENTER", loud > 0 and -9 or 0, 0)
    List.new:SetShown(not Store.ReadOnly())
    List.view:SetShown(Store.ReadOnly() or List.folder == "archive")
    if Store.ReadOnly() then
        List.view.text:SetText(Store.viewing)
    else
        List.view.text:SetText(L["Archive"])
    end
    List.Anchor()
end

function List.Anchor() List.scroll:SetPoint("TOPLEFT", 0, List.view:IsShown() and -78 or -57) end

function List.SetFolder(folder)
    List.folder, List.composing = folder, nil
    List.search.edit:SetText("")
    List.scroll:ScrollTo(0, true)
    List.Refresh()
end

function List.Compose()
    List.composing = true
    List.search.edit:SetFocus()
    List.Refresh()
end

-- Construction --------------------------------------------------------------------------------------------------------------------------------------

function List.Create(parent)
    local f = CreateFrame("Frame", nil, parent)
    List.frame = f
    W.Fill(f, "list"):SetAllPoints()

    List.menuButton = W.IconBox(f, "Menu", 22, false, L["Menu"], function(b) ns.UI.MainMenu(b) end)
    List.menuButton:SetPoint("TOPLEFT", 6, -6)
    List.search = W.Field(f, L["Search or start a chat"], "Search")
    List.search:SetHeight(22)
    List.search:SetPoint("TOPLEFT", 32, -6)
    List.search:SetPoint("TOPRIGHT", -32, -6)
    List.search.OnChange = function()
        List.scroll:ScrollTo(0, true)
        List.Refresh()
    end
    List.search.OnEscape = function()
        List.composing = nil
        List.Refresh()
    end
    List.search.edit:HookScript("OnEditFocusLost", function(self)
        if self:GetText() == "" and List.composing then
            -- A click on a suggestion takes the focus first; let it land.
            C_Timer.After(0.2, function()
                if self:GetText() == "" then
                    List.composing = nil
                    List.Refresh()
                end
            end)
        end
    end)
    List.search.OnEnter = function()
        for _, item in ipairs(List.items) do
            if item.run then return item.run() end
            if item.chat then
                List.search.edit:SetText("")
                List.search.edit:ClearFocus()
                return ns.UI.OpenChat(item.chat, true, item.index)
            end
        end
    end

    List.tabs = {}
    local previous
    for i, folder in ipairs(FOLDERS) do
        local tab = CreateFrame("Button", nil, f)
        tab.label = W.Text(tab, "small", "muted", "CENTER")
        tab.label:SetText(folder[2])
        tab.label:SetPoint("CENTER")
        tab:SetSize(math.ceil(tab.label:GetStringWidth()) + 12 + (i == 4 and 18 or 0), 22)
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT", 0, 0)
        else
            tab:SetPoint("TOPLEFT", 3, -33)
        end
        tab.mark = W.Fill(tab, "accent", "ARTWORK")
        tab.mark:SetPoint("BOTTOMLEFT", 5, 0)
        tab.mark:SetPoint("BOTTOMRIGHT", -5, 0)
        tab.mark:SetHeight(2)
        tab:SetScript("OnClick", function() List.SetFolder(folder[1]) end)
        if i == 4 then
            tab.count = W.Badge(tab)
            tab.count:SetPoint("LEFT", tab.label, "RIGHT", 3, 0)
        end
        List.tabs[i] = tab
        previous = tab
    end
    local line = W.Fill(f, "line", "BORDER")
    line:SetPoint("TOPLEFT", 0, -55)
    line:SetPoint("TOPRIGHT", 0, -55)
    line:SetHeight(1)

    -- Strip that says what is shown when it is not the normal list.
    List.view = CreateFrame("Button", nil, f)
    List.view:SetPoint("TOPLEFT", 0, -56)
    List.view:SetPoint("TOPRIGHT", 0, -56)
    List.view:SetHeight(21)
    W.Fill(List.view, "ghost"):SetAllPoints()
    List.view.icon = W.Icon(List.view, "Back", 12, "accent")
    List.view.icon:SetPoint("LEFT", 9, 0)
    List.view.text = W.Text(List.view, "label", "accent")
    List.view.text:SetPoint("LEFT", 27, 0)
    List.view.text:SetPoint("RIGHT", -10, 0)
    List.view:SetScript("OnClick", function()
        if Store.ReadOnly() then Store.View(Store.me) end
        List.SetFolder("all")
    end)
    List.view:Hide()

    List.scroll = W.Scroll(f)
    List.scroll:SetPoint("TOPLEFT", 0, -57)
    List.scroll:SetPoint("BOTTOMRIGHT")
    List.scroll.OnScroll = place
    List.empty = W.Text(f, "label", "muted", "CENTER")
    List.empty:SetPoint("CENTER", List.scroll, "CENTER", 0, 20)

    List.new = W.IconBox(f, "Edit", 22, true, L["New chat"], List.Compose)
    List.new:SetPoint("TOPRIGHT", -6, -6)
    f:SetScript("OnSizeChanged", List.Refresh)
    f:SetScript("OnShow", List.Refresh)
    return f
end

for _, message in ipairs({ "CHATS", "PRESENCE", "PEOPLE", "THEME", "TYPING", "MESSAGE_CHANGED", "HISTORY", "VIEW" }) do
    ns.Listen(message, function() List.Refresh() end)
end
