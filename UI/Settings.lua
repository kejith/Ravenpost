-- Settings page inside the main window. Explanations sit behind the "?" next to a setting.
local _, ns = ...
local L = ns.L
local W, Theme, Store = ns.W, ns.Theme, ns.Store

local Settings = { section = "look" }
ns.SettingsPage = Settings

local SECTIONS = {
    { "look", L["Appearance"], "Moon" },
    { "notify", L["Notifications"], "Bell" },
    { "chats", L["Chats"], "People" },
    { "privacy", L["Privacy"], "Lock" },
    { "filters", L["Filters"], "Shield" },
    { "quick", L["Quick replies"], "Bolt" },
    { "history", L["History"], "Clock" },
}

-- Page building ------------------------------------------------------------------------------------------------------------------------------

local function page(key)
    local p = CreateFrame("Frame", nil, Settings.scroll.child)
    p:SetPoint("TOPLEFT")
    p:SetPoint("TOPRIGHT")
    p.items, p.controls = {}, {}
    Settings.pages[key] = p
    return p
end

local MARGIN = 12

local function row(p, title, help, control, height)
    local r = CreateFrame("Frame", nil, p)
    r.height, r.control = height or 26, control
    r.title = W.Text(r, "label", "text")
    r.title:SetText(title)
    if help then
        r.help = W.Help(r, title, help)
        r.help:SetPoint("LEFT", r.title, "RIGHT", 4, 0)
    end
    control:SetParent(r)
    p.controls[#p.controls + 1] = control
    p.items[#p.items + 1] = r
    return r
end

local function heading(p, text)
    local r = CreateFrame("Frame", nil, p)
    r.height = 25
    r.title = W.Text(r, "strong", "accent")
    r.title:SetPoint("TOPLEFT", MARGIN, -8)
    r.title:SetText(text)
    p.items[#p.items + 1] = r
end

-- One line per setting. Where that gets too tight, choices turn into a menu, and the control goes below its title.
local function arrangeRow(r, width)
    local help = r.help and 18 or 0
    r.title:SetWidth(0)
    local title, space = math.ceil(r.title:GetStringWidth()), width - 2 * MARGIN
    if r.control.SetCompact then
        r.control:SetCompact(r.control.long or title + help + 10 + r.control:FullWidth() > space)
    end
    r.title:SetWidth(math.min(title, space - help))
    r.title:ClearAllPoints()
    r.control:ClearAllPoints()
    if title + help + 10 + r.control:GetWidth() <= space then
        r.title:SetPoint("LEFT", MARGIN, 0)
        r.control:SetPoint("RIGHT", -MARGIN, 0)
        return r.height
    end
    r.title:SetPoint("TOPLEFT", MARGIN, -4)
    r.control:SetPoint("TOPLEFT", MARGIN, -20)
    return 44
end

local function arrange(p)
    local width, y = math.floor(Settings.scroll:GetWidth()), 4
    for _, r in ipairs(p.items) do
        local height = r.control and arrangeRow(r, width) or r.height
        r:SetHeight(height)
        r:SetPoint("TOPLEFT", 0, -y)
        r:SetPoint("TOPRIGHT", 0, -y)
        y = y + height
    end
    if p.Tail then y = p:Tail(y) end
    p.y = y
    p:SetHeight(y)
end

local function switch(p, key, title, help)
    return row(p, title, help, W.Switch(p, function() return ns.settings[key] end, function(v) Store.Set(key, v) end))
end

local function choice(p, key, title, options, help)
    local control = W.Choice(p, options, function() return ns.settings[key] end, function(v) Store.Set(key, v) end)
    return row(p, title, help, control)
end

local function slider(p, key, title, low, high, step, show, help, late)
    return row(
        p,
        title,
        help,
        W.Slider(
            p,
            low,
            high,
            step,
            function() return ns.settings[key] end,
            function(v) Store.Set(key, v) end,
            show,
            late
        )
    )
end

local percent = function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end

-- Pages ----------------------------------------------------------------------------------------------------------------------------------------

local function buildLook()
    local p = page("look")
    local themes = {}
    for _, key in ipairs(Theme.ORDER) do
        themes[#themes + 1] = { key, Theme.NAMES[key] }
    end
    choice(p, "theme", L["Theme"], themes)
    slider(p, "fontSize", L["Text size"], 10, 20, 1, function(v) return ("%d"):format(v) end)
    slider(p, "scale", L["Window size"], 0.7, 1.5, 0.05, percent, nil, true)
    slider(p, "alpha", L["Opacity"], 0.4, 1, 0.05, percent, L["Of the window while the mouse is somewhere else."])
    switch(p, "compactList", L["Compact chat list"])
    switch(
        p,
        "emoji",
        L["Show smileys as emoji"],
        L["Only changes how messages look here. Others always receive plain text such as :)"]
    )
    switch(p, "clock12", L["12-hour clock"])
    switch(p, "minimapHide", L["Hide the minimap button"])
end

local MODES = { { "open", L["Open"] }, { "toast", L["Toast"] }, { "silent", L["Silent"] } }

local function buildNotify()
    local p = page("notify")
    switch(p, "dnd", L["Do not disturb"], L["No toasts and no sounds. Messages are still counted."])
    heading(p, L["When a whisper arrives"])
    local help =
        L["Open: the chat comes up in its own window. Toast: a small preview you can answer in. Silent: only the counter goes up."]
    choice(p, "whenWorld", L["Out in the world"], MODES, help)
    choice(p, "whenCity", L["In a city or inn"], MODES, help)
    choice(p, "whenInstance", L["In dungeons, raids and battlegrounds"], MODES, help)
    choice(p, "whenCombat", L["In combat"], MODES, L["Silent messages are summed up in one toast after the fight."])
    switch(
        p,
        "hideInCombat",
        L["Hide the window in combat"],
        L["It comes back after the fight. A whisper that would open a window shows as a toast until then."]
    )
    heading(p, L["Sounds"])
    local function sound(key, title, about)
        local control = W.Choice(p, ns.Notify.SOUNDS, function() return ns.settings[key] end, function(v)
            Store.Set(key, v)
            ns.Notify.Play(v)
        end)
        control.long = true
        row(p, title, about, control)
    end
    local groups = L["Only heard when you are notified for every group message."]
    sound("sound", L["Whispers"])
    sound("bnSound", L["Battle.net friends"])
    sound("mentionSound", L["Your name in a group"])
    sound("guildSound", L["Guild and communities"], groups)
    sound("groupSound", L["Party, raid and channels"], groups)
    switch(p, "sentSound", L["Sound when sending"])
    switch(
        p,
        "notifyGroups",
        L["Notify for every group message"],
        L["When off, groups only notify, and only count on the minimap button, when somebody writes your name."]
    )
    heading(p, L["Toasts"])
    choice(p, "toastCorner", L["Toast position"], {
        { "TOPLEFT", L["Top left"] },
        { "TOPRIGHT", L["Top right"] },
        { "BOTTOMLEFT", L["Bottom left"] },
        { "BOTTOMRIGHT", L["Bottom right"] },
    })
    slider(p, "toastSeconds", L["Toast duration"], 2, 20, 1, function(v) return L["%d s"]:format(v) end)
    switch(p, "flash", L["Flash the taskbar icon"])
end

local function buildChats()
    local p = page("chats")
    heading(p, L["Whispers"])
    switch(
        p,
        "takeOver",
        L["Answer whispers here"],
        L["Whispers you start from the chat, the friends list or with the reply key open in Ravenpost. Off: the game's own input is used."]
    )
    switch(
        p,
        "hideDefault",
        L["Hide whispers in the default chat"],
        L["While the game locks chat in some fights, they always appear there."]
    )
    heading(p, L["Show as chats"])
    switch(p, "showGuild", L["Guild"])
    switch(p, "showOfficer", L["Officers"])
    switch(p, "showParty", L["Party"])
    switch(p, "showRaid", L["Raid"])
    switch(p, "showInstance", L["Instance"])
    switch(p, "showCommunity", L["Communities"])
    switch(p, "showNearby", L["Say and yell"])
    switch(p, "showChannels", L["Channels such as Trade"])
end

local function buildPrivacy()
    local p = page("privacy")
    local both = L["Only exchanged with players who use Ravenpost too."]
    switch(p, "typing", L["Show others that I am typing"], both)
    switch(p, "receipts", L["Send read receipts"], both)
    switch(
        p,
        "quietStrangers",
        L["File whispers from strangers silently"],
        L["Strangers are players who are not a friend, in your guild or group, and whom you never wrote to."]
    )
end

-- Editable list used by filters and quick replies.
local function listRow(p, index, height)
    local r = p.rows[index]
    if r then return r end
    r = CreateFrame("Frame", nil, p)
    r:SetHeight(height)
    r.text = W.Text(r, "label", "text")
    r.text:SetPoint("LEFT", MARGIN, 0)
    r.info = W.Text(r, "small", "muted", "RIGHT")
    r.remove = W.IconButton(r, "Trash", 18, L["Delete"], function() r.onRemove() end)
    r.remove:SetPoint("RIGHT", -MARGIN, 0)
    r.toggle = W.Switch(r, function() return r.isOn and r.isOn() end, function(v) r.setOn(v) end)
    r.toggle:SetPoint("RIGHT", r.remove, "LEFT", -6, 0)
    p.rows[index] = r
    return r
end

local function placeRows(p, top, count, height)
    for i, r in ipairs(p.rows) do
        r:SetShown(i <= count)
        r:SetPoint("TOPLEFT", 0, -top - (i - 1) * height)
        r:SetPoint("TOPRIGHT", 0, -top - (i - 1) * height)
    end
    return top + count * height + 8
end

local BY = { text = L["Text"], sender = L["Sender"], pattern = L["Lua pattern"] }

local function buildFilters()
    local p = page("filters")
    p.rows = {}
    local draft = { by = "text", action = "block" }
    local by = W.Choice(
        p,
        { { "text", BY.text }, { "sender", BY.sender }, { "pattern", BY.pattern } },
        function() return draft.by end,
        function(v) draft.by = v end
    )
    row(p, L["Look at"], L["Lua pattern is for experts, e.g. %d+g for amounts of gold."], by)
    local action = W.Choice(
        p,
        { { "block", L["Drop"] }, { "mute", L["File silently"] } },
        function() return draft.action end,
        function(v) draft.action = v end
    )
    row(p, L["Then"], L["Dropped messages also disappear from the default chat and are not saved."], action)
    p.field = W.Field(p, L["Word, name or part of it"])
    p.add = W.Button(p, L["Add"], true, function() p.field.OnEnter(p.field.edit:GetText()) end)
    p.field:SetPoint("TOPRIGHT", p.add, "TOPLEFT", -6, 1)
    p.field.OnEnter = function(text)
        local rule = { text = ns.Trim(text), by = draft.by, action = draft.action }
        if not ns.Filters.Valid(rule) then
            if rule.text ~= "" then ns.Print(L["This is not a valid pattern."]) end
            return
        end
        p.field.edit:SetText("")
        ns.Filters.Add(rule)
    end
    function p:Tail(y)
        self.field:SetPoint("TOPLEFT", MARGIN, -y - 4)
        self.add:SetPoint("TOPRIGHT", -MARGIN, -y - 5)
        return placeRows(self, y + 34, #ns.db.filters, 24)
    end
    function p:Update()
        for i, rule in ipairs(ns.db.filters) do
            local r = listRow(p, i, 24)
            r.text:SetText(rule.text)
            r.info:ClearAllPoints()
            r.info:SetPoint("RIGHT", r.toggle, "LEFT", -12, 0)
            r.text:SetPoint("RIGHT", r.info, "LEFT", -10, 0)
            r.info:SetText(BY[rule.by] .. " · " .. (rule.action == "block" and L["Drop"] or L["File silently"]))
            r.isOn = function() return not rule.off end
            r.setOn = function(on) rule.off = not on or nil end
            r.onRemove = function() ns.Filters.Remove(i) end
            r.toggle:Refresh()
        end
    end
    ns.Listen("FILTERS", function() Settings.Fit() end)
end

local function buildQuick()
    local p = page("quick")
    p.rows = {}
    p.field = W.Field(p, L["New quick reply"])
    p.field:SetPoint("TOPLEFT", MARGIN, -8)
    p.add = W.Button(p, L["Add"], true, function() p.field.OnEnter(p.field.edit:GetText()) end)
    p.add:SetPoint("TOPRIGHT", -MARGIN, -9)
    p.field:SetPoint("TOPRIGHT", p.add, "TOPLEFT", -6, 1)
    p.field.OnEnter = function(text)
        text = ns.Trim(text)
        if text == "" then return end
        table.insert(ns.db.quick, text)
        p.field.edit:SetText("")
        Settings.Fit()
    end
    function p:Update()
        for i, text in ipairs(ns.db.quick) do
            local r = listRow(p, i, 24)
            r.text:SetText(text)
            r.text:SetPoint("RIGHT", r.remove, "LEFT", -10, 0)
            r.toggle:Hide()
            r.onRemove = function()
                table.remove(ns.db.quick, i)
                Settings.Fit()
            end
        end
    end
    function p:Tail() return placeRows(self, 38, #ns.db.quick, 24) end
end

local function buildHistory()
    local p = page("history")
    local count = function(v) return ("%d"):format(v) end
    slider(p, "keepMessages", L["Messages kept per whisper"], 200, 10000, 200, count)
    slider(p, "keepGroupMessages", L["Messages kept per group"], 100, 5000, 100, count)
    slider(
        p,
        "keepDays",
        L["Delete after days"],
        0,
        365,
        5,
        function(v) return v == 0 and L["never"] or ("%d"):format(v) end
    )
    local apply = W.Button(p, L["Clean up now"], false, function()
        W.Confirm(
            L["Clean up now"],
            L["Messages beyond these limits are deleted. This cannot be undone."],
            L["Clean up"],
            function()
                Store.PruneAll()
                p:Update()
            end
        )
    end)
    row(p, L["Apply the limits"], L["Otherwise this happens at the next login."], apply, 28)
    p.total = W.Text(p, "small", "muted")
    function p:Tail(y)
        self.total:SetPoint("TOPLEFT", MARGIN, -y - 5)
        return y + 22
    end
    function p:Update()
        local chats, messages = Store.Count()
        p.total:SetText(L["%d messages in %d chats on this account"]:format(messages, chats))
    end
end

-- Frame -----------------------------------------------------------------------------------------------------------------------------------------------

function Settings.Create(parent)
    local f = CreateFrame("Frame", nil, parent)
    Settings.frame = f
    Settings.pages, Settings.tabs = {}, {}
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    W.Fill(f, "page"):SetAllPoints()
    local side = CreateFrame("Frame", nil, f)
    Settings.side = side
    side:SetPoint("TOPLEFT")
    side:SetPoint("BOTTOMLEFT")
    W.Fill(side, "bar"):SetAllPoints()

    local back = CreateFrame("Button", nil, side)
    Settings.back = back
    back:SetPoint("TOPLEFT", 0, -3)
    back:SetPoint("TOPRIGHT", 0, -3)
    back:SetHeight(26)
    back.icon = W.Icon(back, "Back", 14, "muted")
    back.icon:SetPoint("LEFT", 11, 0)
    back.label = W.Text(back, "strong", "text")
    back.label:SetPoint("LEFT", 32, 0)
    back.label:SetText(L["Settings"])
    back:SetScript("OnClick", function() ns.UI.CloseSettings() end)

    for i, section in ipairs(SECTIONS) do
        local tab = CreateFrame("Button", nil, side)
        tab:SetHeight(24)
        tab:SetPoint("TOPLEFT", 0, -32 - (i - 1) * 24)
        tab:SetPoint("TOPRIGHT", 0, -32 - (i - 1) * 24)
        tab.back = W.Fill(tab, "selected")
        tab.back:SetAllPoints()
        tab.mark = W.Fill(tab, "accent", "ARTWORK")
        tab.mark:SetPoint("TOPLEFT")
        tab.mark:SetPoint("BOTTOMLEFT")
        tab.mark:SetWidth(2)
        tab.icon = W.Icon(tab, section[3], 13, "muted")
        tab.icon:SetPoint("LEFT", 12, 0)
        tab.label = W.Text(tab, "label", "text")
        tab.label:SetPoint("LEFT", 32, 0)
        tab.label:SetPoint("RIGHT", -4, 0)
        tab.label:SetText(section[2])
        tab:SetScript("OnClick", function() Settings.Show(section[1]) end)
        Settings.tabs[section[1]] = tab
    end

    local line = W.Fill(side, "line", "BORDER")
    line:SetPoint("TOPRIGHT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetWidth(1)

    Settings.scroll = W.Scroll(f)
    Settings.scroll:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, -2)
    Settings.scroll:SetPoint("BOTTOMRIGHT", 0, 2)
    buildLook()
    buildNotify()
    buildChats()
    buildPrivacy()
    buildFilters()
    buildQuick()
    buildHistory()
    f:SetScript("OnSizeChanged", Settings.Fit)
    f:Hide()
    return f
end

-- In a narrow window only the icons of the sections remain.
function Settings.Fit()
    local narrow = Settings.frame:GetWidth() < 440
    Settings.side:SetWidth(narrow and 37 or 138)
    Settings.back.label:SetShown(not narrow)
    for _, tab in pairs(Settings.tabs) do
        tab.label:SetShown(not narrow)
    end
    local p = Settings.pages[Settings.section]
    if p.Update then p:Update() end
    arrange(p)
    Settings.scroll:SetContent(p.y)
end

function Settings.Show(section)
    Settings.section = section or Settings.section
    for key, p in pairs(Settings.pages) do
        p:SetShown(key == Settings.section)
        local tab = Settings.tabs[key]
        local on = key == Settings.section
        tab.back:SetShown(on)
        tab.mark:SetShown(on)
        Theme.Paint(tab.icon, on and "selText" or "muted")
        Theme.Paint(tab.label, on and "selText" or "text")
    end
    local p = Settings.pages[Settings.section]
    for _, control in ipairs(p.controls) do
        if control.Refresh then control:Refresh() end
    end
    Settings.scroll:ScrollTo(0, true)
    Settings.Fit()
end
