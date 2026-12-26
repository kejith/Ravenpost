-- Decides what an incoming message may do right now: open the window, show a toast, or only count up.
local _, ns = ...
local L = ns.L

local Notify = { held = 0, heldChats = {} }
ns.Notify = Notify

-- A name is a file of the addon, a number a sound of the game (SoundKitID). `heading` starts a section of the menu.
Notify.SOUNDS = {
    { "none", L["None"] },
    { heading = "Ravenpost" },
    { "Chime", L["Chime"] },
    { "Pop", L["Pop"] },
    { "Droplet", L["Droplet"] },
    { "Knock", L["Knock"] },
    { "Raven", L["Raven call"] },
    { "Bell", L["Bell"] },
    { "Harp", L["Harp"] },
    { "Flute", L["Flute"] },
    { "Glass", L["Glass"] },
    { "Drum", L["Drum"] },
    { heading = L["From the game"] },
    { 3332, L["Somebody comes online"] },
    { 3081, L["Whisper"] },
    { 18019, L["Battle.net notice"] },
    { 880, L["Invitation"] },
    { 5274, L["Auction house"] },
    { 8960, L["Ready check"] },
    { 8959, L["Raid warning"] },
}

-- Which setting holds the sound for a kind of chat. Party, raid and everything else that is a group use `groupSound`.
local SOUND_OF = {
    whisper = "sound",
    bn = "bnSound",
    guild = "guildSound",
    officer = "guildSound",
    community = "guildSound",
}

function Notify.SoundFor(chat, mentioned)
    return ns.settings[mentioned and "mentionSound" or SOUND_OF[chat.kind] or "groupSound"]
end

function Notify.Play(name)
    if type(name) == "number" then
        PlaySound(name, "Master")
    elseif name and name ~= "none" then
        PlaySoundFile(ns.MEDIA .. "Sounds\\" .. name .. ".ogg", "Master")
    end
end

-- A letter or digit, told by the first byte of a UTF-8 character. Punctuation such as quotes and dashes is not one.
local function inWord(char)
    local byte = char and char:byte(1)
    if not byte then return false end
    return char:find("^%w") ~= nil or byte >= 195 and byte <= 223
end

-- Whether a group message calls the player by name: at the start of a word, so "Ann" is not called by "planned".
-- What follows stays open, because names get endings: "Anns", or the cases of languages such as Russian.
function Notify.Mentions(text)
    local me = ns.Lower((UnitName("player")) or "")
    if me == "" then return false end
    local s = ns.Lower(ns.Text.Plain(text))
    local from = s:find(me, 1, true)
    while from do
        local before = s:sub(1, from - 1):match("[^\128-\191][\128-\191]*$")
        if not inWord(before) then return true end
        from = s:find(me, from + 1, true)
    end
    return false
end

local function fighting() return InCombatLockdown() or UnitAffectingCombat("player") end

-- Chats whose window would have opened while the screen is kept clear for a fight.
local waiting = {}

-- "open", "toast" or "silent" for the place the player is in.
function Notify.Mode()
    local s = ns.settings
    if s.dnd then return "silent" end
    if fighting() then return s.whenCombat end
    local inside, kind = IsInInstance()
    if inside and kind ~= "none" then return s.whenInstance end
    if IsResting() then return s.whenCity end
    return s.whenWorld
end

ns.Listen("INCOMING", function(chat, m, quiet)
    local group = ns.Store.IsGroup(chat)
    local reading = ns.UI.IsReading(chat)
    if reading then
        ns.Store.MarkRead(chat)
        -- The window of a whisper may stand open unnoticed. Only while writing in it no sound is needed.
        if group or ns.UI.IsWriting(chat) then return end
    end
    local mentioned = group and m.n == true
    if quiet or chat.muted or (group and not ns.settings.notifyGroups and not mentioned) then return end

    local mode = Notify.Mode()
    if mode == "silent" then
        if reading then return end
        if not ns.settings.dnd then
            Notify.held = Notify.held + 1
            Notify.heldChats[chat.key] = chat
        end
        return
    end
    Notify.Play(Notify.SoundFor(chat, mentioned))
    if ns.settings.flash and FlashClientIcon then FlashClientIcon() end
    if reading then return end
    local opens = mode == "open" and not group
    if opens and ns.settings.hideInCombat and fighting() then
        waiting[chat.key] = chat
        opens = false
    end
    if opens then
        -- Without the keyboard: whoever is running must not end up typing.
        ns.UI.OpenWindow(chat, false)
    else
        ns.Fire("TOAST", chat, m)
    end
end)

ns.Listen("SENT", function()
    if ns.settings.sentSound then Notify.Play("Sent") end
end)

local function openWaiting()
    -- The next fight has begun already: they wait for its end.
    if fighting() then return end
    local list = waiting
    waiting = {}
    if ns.settings.dnd then return end
    for key, chat in pairs(list) do
        -- Answered in the toast, muted or deleted in the meantime: nothing to show any more.
        if chat.unread > 0 and not chat.muted and ns.Store.Find(key) == chat then ns.UI.OpenWindow(chat, false) end
    end
end

-- After the fight: the windows that waited, and one summary instead of a pile of toasts.
ns.On("PLAYER_REGEN_ENABLED", function()
    C_Timer.After(1, function()
        openWaiting()
        if Notify.held == 0 or Notify.Mode() == "silent" then return end
        local count, chats, last = 0, 0, nil
        for _, chat in pairs(Notify.heldChats) do
            if chat.unread > 0 then
                chats, count = chats + 1, count + chat.unread
                if not last or chat.last > last.last then last = chat end
            end
        end
        Notify.held, Notify.heldChats = 0, {}
        if last then
            Notify.Play(Notify.SoundFor(last))
            ns.Fire("TOAST_SUMMARY", last, count, chats)
        end
    end)
end)
