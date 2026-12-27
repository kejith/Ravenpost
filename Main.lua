-- Startup, slash commands, key bindings and the hand-over from the game's own chat.
local _, ns = ...
local L = ns.L
local Store, UI = ns.Store, ns.UI

BINDING_HEADER_RAVENPOST = "Ravenpost"
BINDING_NAME_RAVENPOST_TOGGLE = L["Open or close the window"]
BINDING_NAME_RAVENPOST_REPLY = L["Answer the latest whisper"]
BINDING_NAME_RAVENPOST_NEXT = L["Next unread chat"]
BINDING_NAME_RAVENPOST_CLEAR = L["Hide or bring back all windows"]
BINDING_NAME_RAVENPOST_CLOSEALL = L["Close all windows"]
BINDING_NAME_RAVENPOST_DND = L["Do not disturb"]

function Ravenpost_Binding(action)
    if action == "toggle" then
        UI.Toggle()
    elseif action == "reply" then
        UI.ReplyLast()
    elseif action == "next" then
        UI.NextUnread()
    elseif action == "clear" then
        UI.ClearScreen()
    elseif action == "closeall" then
        UI.CloseAll()
    elseif action == "dnd" then
        Store.Set("dnd", not ns.settings.dnd)
    end
end

-- Addon compartment --------------------------------------------------------------------------------------------------------------------

function Ravenpost_OnCompartmentClick() UI.Toggle() end

function Ravenpost_OnCompartmentEnter(_, frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    ns.TooltipLines(GameTooltip)
    GameTooltip:Show()
end

function Ravenpost_OnCompartmentLeave() GameTooltip:Hide() end

-- Slash commands --------------------------------------------------------------------------------------------------------------------------

SLASH_RAVENPOST1 = "/raven"
SLASH_RAVENPOST2 = "/ravenpost"
SlashCmdList.RAVENPOST = function(input)
    input = ns.Trim(input or "")
    local command, rest = input:match("^(%S*)%s*(.-)$")
    local lower = ns.Lower(command)
    if lower == "" then
        UI.Toggle()
    elseif lower == "settings" or lower == "config" then
        UI.OpenSettings()
    elseif lower == "dnd" then
        Store.Set("dnd", not ns.settings.dnd)
        ns.Print(ns.settings.dnd and L["Do not disturb is on"] or L["Do not disturb is off"])
    elseif lower == "clear" then
        UI.ClearScreen()
    elseif lower == "search" then
        UI.Create():Show()
        UI.CloseSettings()
        ns.List.search.edit:SetText(rest)
    elseif lower == "help" then
        ns.Print(L["/raven [name] [text], /raven settings, dnd, clear, search <text>"])
    else
        local name
        name, rest = ns.SplitTarget(input)
        local chat = Store.WhisperChat(name)
        UI.OpenChat(chat, true)
        if rest ~= "" then
            local ok, why = ns.Engine.Send(chat, rest)
            if not ok and why then ns.Print(why) end
        end
    end
end

-- Hand-over: as soon as the game's input turns to a whisper, the chat opens here instead. ---------------------------------------------------

local function takeOver(box)
    if not ns.settings.takeOver or ns.Locked() or not box:IsShown() then return end
    local kind, target = box:GetAttribute("chatType"), box:GetAttribute("tellTarget")
    if (kind ~= "WHISPER" and kind ~= "BN_WHISPER") or ns.IsSecret(kind, target) or not target or target == "" then
        return
    end
    local chat
    if kind == "BN_WHISPER" then
        local id = BNet_GetBNetIDAccount(target)
        chat = id and ns.Engine.BNetChat(ns.Players.BNetById(id))
    else
        chat = Store.WhisperChat(target)
    end
    if not chat then return end
    local text = box:GetText() or ""
    if ns.IsSecret(text) or text:sub(1, 1) == "/" then text = "" end
    box:ClearChat()
    local pane = UI.OpenWindow(chat, true)
    if text ~= "" and pane.composer.edit:GetText() == "" then pane:Insert(text) end
end

local hooked = {}
local function hookBox(box)
    if not box or hooked[box] or not box.UpdateHeader then return end
    hooked[box] = true
    local waiting
    hooksecurefunc(box, "UpdateHeader", function(self)
        if waiting or not ns.settings then return end
        local kind = self:GetAttribute("chatType")
        if ns.IsSecret(kind) or (kind ~= "WHISPER" and kind ~= "BN_WHISPER") then return end
        waiting = true
        -- Let the game finish what it is doing with its input first.
        C_Timer.After(0, function()
            waiting = nil
            takeOver(self)
        end)
    end)
end

local function hookAll()
    for _, name in ipairs(CHAT_FRAMES or {}) do
        local frame = _G[name]
        hookBox(frame and frame.editBox or _G[name .. "EditBox"])
    end
end

-- Shift-click on an item, quest or player while writing here puts the link here.
local function linkInserted(link)
    local pane = UI.focused
    if not link or not pane or not pane.composer.edit:HasFocus() then return end
    pane.composer.edit:Insert(link)
    -- The game offers to split the stack when no input of its own took the link.
    C_Timer.After(0, function()
        if StackSplitFrame and StackSplitFrame:IsShown() then StackSplitFrame:Hide() end
    end)
end

-- Startup ----------------------------------------------------------------------------------------------------------------------------------------

-- Not earlier: before the login the client knows neither surname nor realm of the character.
ns.On("PLAYER_LOGIN", function()
    Store.Init()
    ns.Theme.ApplyFonts()
    ns.Comm.Init()
    ns.Engine.Init()
    ns.CreateMinimapButton()
    hookAll()
    hooksecurefunc("FCF_OpenTemporaryWindow", hookAll)
    hooksecurefunc(ChatFrameUtil, "InsertLink", linkInserted)
    if C_AddOns.IsAddOnLoaded("WIM") then
        ns.Print(L["WIM is active as well, so every whisper opens twice. Turn one of the two off in the addon list."])
    end
end)

-- The game itself says only that some addon failed, and only once.
ns.On("ADDON_ACTION_BLOCKED", function(_, addon, action)
    if addon == "Ravenpost" then ns.Print(L["The game blocked an action: %s"]:format(action)) end
end)

ns.On("PLAYER_LOGOUT", function()
    for _, pane in ipairs(ns.Pane.all) do
        if pane.chat then
            local text = ns.Trim(pane.composer.edit:GetText())
            pane.chat.draft = text ~= "" and text or nil
        end
    end
end)
