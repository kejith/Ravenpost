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

-- "open", "toast" or "silent" for the place the player is in.
function Notify.Mode()
    local s = ns.settings
    if s.dnd then return "silent" end
    if InCombatLockdown() or UnitAffectingCombat("player") then return s.whenCombat end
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
    local mentioned = group
        and ns.Lower(ns.Text.Plain(m.x)):find(ns.Lower((UnitName("player")) or "\0"), 1, true) ~= nil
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
    if mode == "open" and not group then
        -- Without the keyboard: whoever is running must not end up typing.
        ns.UI.OpenWindow(chat, false)
    else
        ns.Fire("TOAST", chat, m)
    end
end)

ns.Listen("SENT", function()
    if ns.settings.sentSound then Notify.Play("Sent") end
end)

-- After the fight: one summary instead of a pile of toasts.
ns.On("PLAYER_REGEN_ENABLED", function()
    C_Timer.After(1, function()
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
