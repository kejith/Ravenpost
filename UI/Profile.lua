-- Panel over the right part of a conversation: who it is, shared links and items, and the history by day.
local _, ns = ...
local L = ns.L
local W, Theme, Text, Store = ns.W, ns.Theme, ns.Text, ns.Store

local Profile = {}
ns.Profile = Profile

local TABS = { { "info", L["Info"] }, { "links", L["Links"] }, { "items", L["Items"] }, { "days", L["History"] } }

local function lineRow(panel, index)
    local row = panel.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, panel.scroll.child)
    row.hover = W.Fill(row, "hover")
    row.hover:SetAllPoints()
    row.hover:Hide()
    row.title = W.Text(row, "label", "text")
    row.title:SetPoint("TOPLEFT", 10, -4)
    row.detail = W.Text(row, "small", "muted")
    row.detail:SetPoint("BOTTOMLEFT", 10, 4)
    row.remove = W.IconButton(row, "Trash", 18, L["Delete this day"], function() row.item.remove() end)
    row.remove:SetPoint("RIGHT", -9, 0)
    row:SetScript("OnEnter", function(self) self.hover:SetShown(self.item.run ~= nil) end)
    row:SetScript("OnLeave", function(self) self.hover:Hide() end)
    row:SetScript("OnClick", function(self)
        if self.item.run then self.item.run(self) end
    end)
    panel.rows[index] = row
    return row
end

local function infoItems(chat)
    local items = {}
    local function add(title, detail)
        if title and title ~= "" then items[#items + 1] = { title = title, detail = detail } end
    end
    if chat.kind == "whisper" then
        local e = ns.Players.Get(chat.target) or {}
        add(e.level and tostring(e.level), L["Level"])
        add(
            e.class or e.classFile and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.classFile],
            L["Class"]
        )
        add(e.race, L["Race"])
        add(e.guild, L["Guild"])
        add(e.zone, L["Zone"])
        add(e.note, L["Note"])
    elseif chat.kind == "bn" then
        local info = ns.Players.BNetByTag(chat.target)
        local game = info and info.gameAccountInfo
        add(chat.target, "BattleTag")
        if game then
            add(game.characterName, L["Character"])
            add(game.characterLevel and game.characterLevel > 0 and tostring(game.characterLevel), L["Level"])
            add(game.className, L["Class"])
            add(game.areaName, L["Zone"])
        end
        add(info and info.note, L["Note"])
    end
    local own, other = 0, 0
    for _, m in ipairs(chat.messages) do
        if m.o then
            own = own + 1
        elseif m.k ~= "sys" then
            other = other + 1
        end
    end
    add(L["%d received, %d sent"]:format(other, own), L["Messages"])
    if ns.Comm.HasPeer(chat) then add(L["Typing, read receipts, reactions"], L["Also uses Ravenpost"]) end
    return items
end

local function collect(chat, find, run)
    local items, seen = {}, {}
    for i = #chat.messages, 1, -1 do
        local m = chat.messages[i]
        for _, value in ipairs(find(m.x)) do
            if not seen[value] and #items < 150 then
                seen[value] = true
                items[#items + 1] = {
                    title = value,
                    detail = (m.o and L["You"] or Theme.Named(
                        m.s or chat.name,
                        m.c or ns.Players.ClassOf(m.s or chat.name, chat)
                    )) .. " · " .. ns.ListTime(m.t),
                    run = function() run(value) end,
                }
            end
        end
    end
    return items
end

local function content(panel)
    local chat, tab = panel.pane.chat, panel.tab
    if tab == "links" then
        return collect(chat, Text.Urls, function(url) W.CopyText(L["Open link"], url) end)
    elseif tab == "items" then
        return collect(chat, Text.ItemLinks, function(link) SetItemRef(link:match("|H(.-)|h"), link, "LeftButton") end)
    elseif tab == "days" then
        local items = {}
        for _, day in ipairs(Store.Days(chat)) do
            items[#items + 1] = {
                title = ns.DayLabel(day.t),
                detail = L["%d messages"]:format(day.count),
                run = function() panel.pane.messages:Jump(day.index) end,
                remove = function()
                    W.Confirm(
                        L["Delete this day"],
                        L["%d messages of %s are deleted. This cannot be undone."]:format(day.count, ns.DayLabel(day.t)),
                        L["Delete"],
                        function() Store.DeleteDay(chat, day.key) end
                    )
                end,
            }
        end
        return items
    end
    return infoItems(chat)
end

function Profile.Refresh(panel)
    local chat = panel.pane.chat
    if not chat or not panel:IsShown() then return end
    panel.name:SetText(chat.name)
    Theme.PaintName(panel.name, (ns.Players.Who(chat)))
    W.SetDot(panel.dot, (ns.Players.Presence(chat)))
    panel.status:SetPoint("TOPLEFT", panel.dot:IsShown() and 20 or 10, -25)
    local status, key = ns.StatusLine(chat)
    panel.status:SetText(status)
    Theme.Paint(panel.status, key)
    panel.tabs:Refresh()
    for _, row in ipairs(panel.rows) do
        row:Hide()
    end
    local items = content(panel)
    for i, item in ipairs(items) do
        local row = lineRow(panel, i)
        row.item = item
        row:SetHeight(32)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * 32)
        row.title:SetText(item.title)
        row.title:SetPoint("TOPRIGHT", item.remove and -30 or -10, -4)
        row.detail:SetText(item.detail)
        row.remove:SetShown(item.remove ~= nil)
        row:Show()
    end
    panel.scroll:SetContent(#items * 32 + 4)
    panel.empty:SetShown(#items == 0)
end

local function create(pane)
    local p = CreateFrame("Frame", nil, pane.frame)
    pane.profile = p
    p.pane, p.rows, p.tab = pane, {}, "info"
    p:SetPoint("TOPRIGHT")
    p:SetPoint("BOTTOMRIGHT")
    p:SetFrameLevel(pane.frame:GetFrameLevel() + 60)
    p:EnableMouse(true)
    p:EnableMouseWheel(true)
    W.Fill(p, "cover"):SetAllPoints()
    local line = W.Fill(p, "line", "BORDER")
    line:SetPoint("TOPLEFT")
    line:SetPoint("BOTTOMLEFT")
    line:SetWidth(1)
    p.close = W.IconButton(p, "Close", 20, L["Close"], function() p:Hide() end)
    p.close:SetPoint("TOPRIGHT", -6, -6)
    p.name = W.Text(p, "title", "text")
    p.name:SetPoint("TOPLEFT", 10, -8)
    p.name:SetPoint("TOPRIGHT", -30, -8)
    p.dot = W.Dot(p)
    p.dot:SetPoint("TOPLEFT", 10, -28)
    p.status = W.Text(p, "small", "muted")
    p.status:SetPoint("TOPRIGHT", -10, -25)
    p.tabs = W.Choice(p, TABS, function() return p.tab end, function(tab)
        p.tab = tab
        p.scroll:ScrollTo(0, true)
        Profile.Refresh(p)
    end)
    p.tabs:SetPoint("TOP", 0, -44)
    p.scroll = W.Scroll(p)
    p.scroll:SetPoint("TOPLEFT", 1, -69)
    p.scroll:SetPoint("BOTTOMRIGHT")
    p.empty = W.Text(p, "label", "muted", "CENTER")
    p.empty:SetPoint("CENTER", p.scroll)
    p.empty:SetText(L["Nothing here yet"])
    p:Hide()
    return p
end

function Profile.Toggle(pane, show)
    local p = pane.profile or create(pane)
    if show == nil then show = not p:IsShown() end
    p:SetShown(show)
    if show then
        p:SetWidth(math.min(230, pane.frame:GetWidth()))
        Profile.Refresh(p)
    end
end

for _, message in ipairs({ "HISTORY", "CHATS", "PRESENCE", "PEOPLE", "THEME", "TYPING" }) do
    ns.Listen(message, function()
        for _, pane in ipairs(ns.Pane.all) do
            if pane.profile then
                if pane.chat then
                    Profile.Refresh(pane.profile)
                else
                    pane.profile:Hide()
                end
            end
        end
    end)
end
