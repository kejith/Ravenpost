-- Main window, popped out conversations and everything that opens or closes them.
local _, ns = ...
local L = ns.L
local W, Theme, Skin, Store = ns.W, ns.Theme, ns.Skin, ns.Store

local UI = { pops = {} }
ns.UI = UI

local BAR, LIST_WIDTH, NARROW = 25, 216, 480
local POP_WIDTH, POP_HEIGHT, POP_MIN_WIDTH, POP_MIN_HEIGHT = 320, 300, 240, 180

-- Window shell: shadow, title bar, moving, resizing and remembering where it was. ------------------------------------------------------

local function savePlace(f)
    ns.db.windows = ns.db.windows or {}
    ns.db.windows[f.placeKey] = { x = f:GetLeft(), y = f:GetTop(), w = f:GetWidth(), h = f:GetHeight() }
end

local function shell(name, key, width, height, minWidth, minHeight)
    local f = CreateFrame("Frame", name, UIParent)
    f.placeKey = key
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetResizeBounds(minWidth, minHeight)
    local place = ns.db.windows and ns.db.windows[key]
    if place and place.x and place.y then
        f:SetSize(math.max(minWidth, place.w), math.max(minHeight, place.h))
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", place.x, place.y)
    else
        f:SetSize(width, height)
        f:SetPoint("CENTER")
    end
    local surface = W.Panel(f, "window", "window")
    -- The content covers the frame of the window, so it is drawn once more above everything.
    f.rim = CreateFrame("Frame", nil, f)
    f.rim:SetAllPoints()
    f.rim:SetFrameLevel(f:GetFrameLevel() + 95)
    W.Edge(f.rim, "border")

    local bar = CreateFrame("Button", nil, f)
    f.bar = bar
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(BAR)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        savePlace(f)
    end)
    local back = W.Fill(bar, "bar")
    back:SetAllPoints()
    local line = W.Fill(bar, "border", "BORDER")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    bar.title = W.Text(bar, "strong", "accent")
    bar.title:SetPoint("LEFT", 9, 0)
    bar.close = W.BarButton(bar, "Close", L["Close"], function() f:Hide() end, "RedButton-Exit")

    -- In the native look the frame of the game's windows lies above the content, with its own strip for the title.
    Skin.Bind(function(on)
        if surface.art then surface.art:SetFrameLevel(f:GetFrameLevel() + 95) end
        bar:SetFrameLevel(f:GetFrameLevel() + (on and 97 or 1))
        f.rim:SetShown(not on)
        back:SetShown(not on)
        line:SetShown(not on)
        bar.close:SetSize(on and 24 or 17, on and 24 or 17)
        bar.close:SetPoint("RIGHT", on and 4 or -5, on and 1 or 0)
    end)

    local grip = CreateFrame("Button", nil, f)
    f.grip = grip
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT")
    grip:SetFrameLevel(f:GetFrameLevel() + 100)
    for i = 0, 2 do
        local dot = W.Fill(grip, "borderHi", "OVERLAY")
        dot:SetSize(2, 2)
        dot:SetPoint("BOTTOMRIGHT", -3 - i * 4, 3)
        if i < 2 then
            local upper = W.Fill(grip, "borderHi", "OVERLAY")
            upper:SetSize(2, 2)
            upper:SetPoint("BOTTOMRIGHT", -3, 7 + i * 4)
        end
    end
    grip:SetAlpha(0.7)
    grip:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
    grip:SetScript("OnLeave", function(self) self:SetAlpha(0.7) end)
    local function stop()
        f:StopMovingOrSizing()
        savePlace(f)
        -- Every window popped out from now on opens in this size; the main window has a layout of its own.
        if f.placeKey ~= "main" then ns.db.popSize = { w = f:GetWidth(), h = f:GetHeight() } end
    end
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", stop)

    -- Fades while the mouse is elsewhere, never while typing.
    local wait = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        wait = wait + elapsed
        if wait < 0.15 then return end
        wait = 0
        local edit = f.pane and f.pane.composer.edit
        local active = self:IsMouseOver() or (edit and edit:HasFocus())
        self:SetAlpha(active and 1 or ns.settings.alpha)
    end)
    f:Hide()
    return f
end

-- Offered in every title bar as soon as there is more than one window to close.
local function closeAllButton(bar, neighbour)
    bar.closeAll = W.BarButton(bar, "CloseAll", L["Close all windows"], function() UI.CloseAll() end)
    bar.closeAll:SetPoint("RIGHT", neighbour, "LEFT", -3, 0)
    bar.closeAll:Hide()
end

-- Main window ---------------------------------------------------------------------------------------------------------------------------------------

function UI.Create()
    if UI.frame then return UI.frame end
    local f = shell("RavenpostFrame", "main", 640, 420, 280, 240)
    UI.frame = f
    f:SetScale(ns.settings.scale)
    table.insert(UISpecialFrames, "RavenpostFrame")
    f.bar.title:SetText("Ravenpost")
    local logo = W.Icon(f.bar, "Mark", 14, "accent")
    logo:SetPoint("LEFT", 8, 0)
    Skin.Bind(function(on)
        logo:SetShown(not on)
        f.bar.title:ClearAllPoints()
        f.bar.title:SetPoint(on and "CENTER" or "LEFT", on and 0 or 27, on and 1 or 0)
        UI.ShowLock()
    end)

    f.bar.dnd = W.BarButton(
        f.bar,
        "Bell",
        function() return ns.settings.dnd and L["Do not disturb is on"] or L["Do not disturb is off"] end,
        function() Store.Set("dnd", not ns.settings.dnd) end
    )
    f.bar.dnd:SetPoint("RIGHT", f.bar.close, "LEFT", -3, 0)
    closeAllButton(f.bar, f.bar.dnd)
    f.bar.lock = CreateFrame("Frame", nil, f.bar)
    f.bar.lock:SetSize(200, BAR)
    f.bar.lock:SetPoint("CENTER")
    f.bar.lock.text = W.Text(f.bar.lock, "small", "danger", "CENTER")
    f.bar.lock.text:SetPoint("CENTER", 9, 0)
    f.bar.lock.text:SetText(L["Chat is locked by the game"])
    f.bar.lock.icon = W.Icon(f.bar.lock, "Lock", 11, "danger")
    f.bar.lock.icon:SetPoint("RIGHT", f.bar.lock.text, "LEFT", -5, 0)
    UI.ShowLock()

    f.list = ns.List.Create(f)
    f.list:SetPoint("TOPLEFT", 0, -BAR)
    f.list:SetPoint("BOTTOMLEFT")
    f.pane = ns.Pane.Create(f, { onBack = function() UI.CloseChat() end })
    f.pane.frame:SetPoint("BOTTOMRIGHT")
    f.divider = W.Fill(f, "line", "BORDER", 2)
    f.divider:SetWidth(1)
    f.settings = ns.SettingsPage.Create(f)
    f.settings:SetPoint("TOPLEFT", 0, -BAR)
    f.settings:SetPoint("BOTTOMRIGHT")
    f.settings:SetFrameLevel(f:GetFrameLevel() + 80)
    -- Nothing may shine through where the window is translucent.
    local function cover(on)
        for _, region in ipairs({ f.list, f.pane.frame, f.divider }) do
            region:SetAlpha(on and 0 or 1)
        end
    end
    f.settings:SetScript("OnShow", function() cover(true) end)
    f.settings:SetScript("OnHide", function() cover(false) end)

    f:SetScript("OnSizeChanged", UI.Fit)
    f:SetScript("OnShow", function()
        UI.Fit()
        ns.List.Refresh()
        local chat = f.pane.chat
        if chat and not UI.opening then f.pane:SetChat(chat) end
        PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN or 839)
        UI.ShowCloseAll()
    end)
    f:SetScript("OnHide", function()
        f:StopMovingOrSizing()
        f.pane:SaveDraft()
        f.pane.composer.edit:ClearFocus()
        ns.Emoji.Hide()
        W.HideMenu()
        UI.ShowCloseAll()
    end)
    UI.Fit()
    UI.ShowDnd()
    return f
end

-- Wide: list and chat side by side. Narrow: one of the two.
function UI.Fit()
    local f = UI.frame
    local width = f:GetWidth()
    local narrow = width < NARROW
    local open = f.pane.chat ~= nil
    f.list:SetWidth(narrow and width or math.min(LIST_WIDTH + (width - NARROW) * 0.12, 300))
    f.list:SetShown(not narrow or not open)
    f.pane.frame:ClearAllPoints()
    f.pane.frame:SetPoint("BOTTOMRIGHT")
    if narrow then
        f.pane.frame:SetPoint("TOPLEFT", 0, -BAR)
    else
        f.pane.frame:SetPoint("TOPLEFT", f.list, "TOPRIGHT", 1, 0)
        f.divider:ClearAllPoints()
        f.divider:SetPoint("TOPLEFT", f.list, "TOPRIGHT")
        f.divider:SetPoint("BOTTOMLEFT", f.list, "BOTTOMRIGHT")
    end
    f.divider:SetShown(not narrow)
    f.pane.frame:SetShown(not narrow or open)
    f.pane:SetCompact(narrow)
    if f.pane.profile and f.pane.profile:IsShown() then
        f.pane.profile:SetWidth(math.min(230, f.pane.frame:GetWidth()))
    end
end

function UI.Toggle()
    local f = UI.Create()
    f:SetShown(not f:IsShown())
end

function UI.IsWriting(chat)
    for _, pane in ipairs(ns.Pane.all) do
        if pane.chat == chat and pane.composer.edit:HasFocus() then return true end
    end
    return false
end

function UI.IsShown() return UI.frame ~= nil and UI.frame:IsShown() end

function UI.OpenChat(chat, focus, index)
    local pop = UI.pops[chat.key]
    if pop and pop:IsShown() and pop.pane.chat == chat then
        if index then pop.pane.messages:Jump(index) end
        pop:Raise()
        if focus then pop.pane:Focus() end
        return pop.pane
    end
    local f = UI.Create()
    ns.List.selected = chat
    UI.CloseSettings()
    -- The chat that was open last time must not count as read on the way.
    UI.opening = true
    f:Show()
    UI.opening = nil
    f:Raise()
    f.pane:SetChat(chat, index)
    UI.Fit()
    ns.List.Refresh()
    if focus then f.pane:Focus() end
    return f.pane
end

-- A whisper from outside of the main window gets a window of its own. Groups stay in the main window.
function UI.OpenWindow(chat, focus)
    if Store.IsGroup(chat) then return UI.OpenChat(chat, focus) end
    local pane = UI.IsShown() and not UI.frame.settings:IsShown() and UI.frame.pane
    if not pane or pane.chat ~= chat then return UI.PopOut(chat, focus).pane end
    if focus then pane:Focus() end
    return pane
end

function UI.CloseChat()
    ns.List.selected = nil
    UI.frame.pane:SetChat(nil)
    UI.Fit()
    ns.List.Refresh()
end

function UI.NextUnread(inMain)
    for _, chat in ipairs(Store.List("all")) do
        if chat.unread > 0 and not chat.muted then return (inMain and UI.OpenChat or UI.OpenWindow)(chat, true) end
    end
end

function UI.ReplyLast()
    for _, chat in ipairs(Store.List("personal")) do
        local latest
        for i = #chat.messages, 1, -1 do
            if not chat.messages[i].o and chat.messages[i].k ~= "sys" then
                latest = chat.messages[i].t
                break
            end
        end
        if latest and (not UI.replyTime or latest > UI.replyTime) then
            UI.replyTime, UI.replyChat = latest, chat
        end
    end
    local chat = UI.replyChat
    UI.replyTime, UI.replyChat = nil, nil
    if chat then UI.OpenWindow(chat, true) end
end

-- True while the player looks at the end of this chat.
function UI.IsReading(chat)
    for _, pane in ipairs(ns.Pane.all) do
        if pane.chat == chat and pane:IsActive() and pane.messages:AtEnd() then
            local covered = UI.frame and pane == UI.frame.pane and UI.frame.settings:IsShown()
            if not covered then return true end
        end
    end
    return false
end

function UI.ToggleProfile(pane, show) ns.Profile.Toggle(pane, show) end

function UI.OpenSettings(section)
    local f = UI.Create()
    f:Show()
    f:Raise()
    f.settings:Show()
    ns.SettingsPage.Show(section)
end

function UI.CloseSettings()
    if UI.frame then UI.frame.settings:Hide() end
end

function UI.MainMenu(anchor)
    local items = {
        { text = L["Settings"], icon = "Settings", run = function() UI.OpenSettings() end },
        { text = L["Archive"], icon = "Archive", run = function() ns.List.SetFolder("archive") end },
        {
            text = L["Mark all as read"],
            icon = "CheckDouble",
            run = function()
                for _, chat in ipairs(Store.List("all")) do
                    Store.MarkRead(chat)
                end
            end,
        },
        {
            text = ns.settings.dnd and L["Turn off do not disturb"] or L["Do not disturb"],
            icon = "Bell",
            run = function() Store.Set("dnd", not ns.settings.dnd) end,
        },
    }
    if IsInGuild() then
        table.insert(items, 1, {
            text = L["Guild chat"],
            icon = "Shield",
            run = function() UI.OpenChat(ns.Engine.FixedChat("guild"), true) end,
        })
    end
    for _, char in ipairs(Store.Characters()) do
        if char ~= Store.viewing then
            items[#items + 1] = {
                text = char == Store.me and L["Back to %s"]:format(char) or L["History of %s"]:format(char),
                icon = "Person",
                run = function()
                    if UI.frame.pane.chat then UI.CloseChat() end
                    Store.View(char)
                    ns.List.SetFolder("all")
                end,
            }
        end
    end
    W.Menu(items, { anchor = anchor, point = "TOPLEFT", relative = "BOTTOMLEFT" })
end

-- The notice takes the place of a title in the middle.
function UI.ShowLock()
    local bar, locked = UI.frame.bar, ns.Engine.locked == true
    if bar.lock then bar.lock:SetShown(locked) end
    bar.title:SetShown(not (locked and Skin.On()))
end

function UI.ShowDnd()
    local b = UI.frame and UI.frame.bar.dnd
    if not b then return end
    W.SetIcon(b.icon, ns.settings.dnd and "Mute" or "Bell")
    b:SetActive(ns.settings.dnd)
end

-- Popped out conversations ---------------------------------------------------------------------------------------------------------------------------------

local popCount, spare = 0, {}

-- A closed window gives up its chat and waits for the next one.
local function release(f)
    local current = f.pane.chat
    f.pane:SetChat(nil)
    if current then UI.pops[current.key] = nil end
    spare[#spare + 1] = f
end

-- A window opens where its slot was last, in the size last given to any popped out window.
local function placePop(f)
    local size = ns.db.popSize
    local place = ns.db.windows and ns.db.windows[f.placeKey]
    f:ClearAllPoints()
    if place and place.x and place.y then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", place.x, place.y)
    else
        -- On the left above the game's chat, not in the middle where the character stands.
        local step = (f.slot - 1) % 8 * 26
        f:SetPoint("BOTTOMLEFT", 40 + step, 330 - step)
    end
    f:SetSize(
        math.max(POP_MIN_WIDTH, size and size.w or POP_WIDTH),
        math.max(POP_MIN_HEIGHT, size and size.h or POP_HEIGHT)
    )
end

function UI.PopOut(chat, focus)
    local f = UI.pops[chat.key]
    if not f then
        f = table.remove(spare)
        if not f then
            popCount = popCount + 1
            f = shell(
                "RavenpostPop" .. popCount,
                "pop" .. popCount,
                POP_WIDTH,
                POP_HEIGHT,
                POP_MIN_WIDTH,
                POP_MIN_HEIGHT
            )
            f.slot = popCount
            f.bar.dock = W.BarButton(f.bar, "Back", L["Back into the main window"], function()
                local current = f.pane.chat
                f:Hide()
                UI.OpenChat(current, true)
            end, "RedButton-Condense")
            Skin.Bind(function(on)
                f.bar.dock:SetSize(on and 26 or 17, on and 24 or 17)
                f.bar.dock:SetPoint("RIGHT", f.bar.close, "LEFT", on and -1 or -3, 0)
            end)
            f.pane = ns.Pane.Create(f, { bar = f.bar })
            f.pane.frame:SetPoint("TOPLEFT", 0, -BAR)
            f.pane.frame:SetPoint("BOTTOMRIGHT")
            closeAllButton(f.bar, f.bar.search)
            f:SetScript("OnShow", function() UI.ShowCloseAll() end)
            f:SetScript("OnHide", function()
                f:StopMovingOrSizing()
                if not UI.hiding then release(f) end
                UI.ShowCloseAll()
            end)
        end
        placePop(f)
        UI.pops[chat.key] = f
    end
    if UI.frame and UI.frame.pane.chat == chat then UI.CloseChat() end
    f:SetScale(ns.settings.scale)
    local open = f:IsShown() and f.pane.chat == chat
    f:Show()
    if not open then f.pane:SetChat(chat) end
    if focus then f.pane:Focus() end
    f:Raise()
    return f
end

local function shownWindows()
    local count = UI.IsShown() and 1 or 0
    for _, f in pairs(UI.pops) do
        if f:IsShown() then count = count + 1 end
    end
    return count
end

function UI.ShowCloseAll()
    local several = shownWindows() > 1
    if UI.frame then UI.frame.bar.closeAll:SetShown(several) end
    for _, f in pairs(UI.pops) do
        -- Not yet there while the window is being built.
        if f.bar.closeAll then
            f.bar.closeAll:SetShown(several)
            f.pane:PlaceHeader()
        end
    end
end

-- Close every window for good, as its own close button would. Those hidden for the moment do not come back.
function UI.CloseAll()
    local pops = {}
    for _, f in pairs(UI.pops) do
        pops[#pops + 1] = f
    end
    UI.hidden, UI.combatHid = nil, nil
    for _, f in ipairs(pops) do
        -- A hidden frame gets no OnHide from hiding it again.
        if f:IsShown() then
            f:Hide()
        else
            release(f)
        end
    end
    if UI.frame then UI.frame:Hide() end
end

-- Clear the screen: all windows go, the same key brings them back. --------------------------------------------------------------------------------------------

function UI.HideAll()
    local list = {}
    UI.hidden = list
    if UI.IsShown() then list[#list + 1] = UI.frame end
    for _, f in pairs(UI.pops) do
        if f:IsShown() then list[#list + 1] = f end
    end
    UI.hiding = true
    for _, f in ipairs(list) do
        f:Hide()
    end
    UI.hiding = nil
    if #list == 0 then UI.hidden = nil end
    return #list > 0
end

function UI.Restore()
    local list = UI.hidden
    UI.hidden = nil
    for _, f in ipairs(list or {}) do
        -- A window closed in the meantime has given up its chat.
        if f == UI.frame or f.pane.chat then f:Show() end
    end
    return list ~= nil
end

function UI.ClearScreen()
    if not UI.Restore() then UI.HideAll() end
end

ns.On("PLAYER_REGEN_DISABLED", function()
    if ns.settings and ns.settings.hideInCombat and not UI.hidden then UI.combatHid = UI.HideAll() end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if UI.combatHid then
        UI.combatHid = nil
        UI.Restore()
    end
end)

-- Reactions to settings -------------------------------------------------------------------------------------------------------------------------------------------

ns.Listen("SETTING", function(key)
    if key == "theme" or key == "emoji" or key == "clock12" or key == "compactList" then
        if key == "theme" then Theme.ApplyFonts() end
        Theme.Refresh()
        if UI.frame and UI.frame.settings:IsShown() then ns.SettingsPage.Show() end
    elseif key == "fontSize" then
        Theme.ApplyFonts()
        Theme.Refresh()
    elseif key == "scale" then
        if UI.frame then UI.frame:SetScale(ns.settings.scale) end
        for _, f in pairs(UI.pops) do
            f:SetScale(ns.settings.scale)
        end
    elseif key == "dnd" then
        UI.ShowDnd()
        ns.Fire("CHATS")
    end
end)
ns.Listen("LOCK", function()
    if UI.frame then UI.ShowLock() end
end)
ns.Listen("CHAT_DELETED", function(chat)
    if ns.List.selected == chat then
        ns.List.selected = nil
        if UI.frame then UI.Fit() end
    end
    local pop = UI.pops[chat.key]
    if pop then pop:Hide() end
end)
