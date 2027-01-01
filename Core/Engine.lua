-- Chat events in, chat messages out, and what happens to the default chat window meanwhile.
local _, ns = ...
local L = ns.L
local Store, Text = ns.Store, ns.Text

local Engine = { waiting = {}, missed = 0 }
ns.Engine = Engine

-- Which event belongs to which chat -----------------------------------------------------------------------------------

local EVENTS = {
    CHAT_MSG_WHISPER = { kind = "whisper" },
    CHAT_MSG_WHISPER_INFORM = { kind = "whisper", own = true },
    CHAT_MSG_BN_WHISPER = { kind = "bn" },
    CHAT_MSG_BN_WHISPER_INFORM = { kind = "bn", own = true },
    CHAT_MSG_GUILD = { kind = "guild", setting = "showGuild" },
    CHAT_MSG_GUILD_DISCORD = { kind = "guild", setting = "showGuild" },
    CHAT_MSG_OFFICER = { kind = "officer", setting = "showOfficer" },
    CHAT_MSG_PARTY = { kind = "party", setting = "showParty" },
    CHAT_MSG_PARTY_LEADER = { kind = "party", setting = "showParty" },
    CHAT_MSG_RAID = { kind = "raid", setting = "showRaid" },
    CHAT_MSG_RAID_LEADER = { kind = "raid", setting = "showRaid" },
    CHAT_MSG_RAID_WARNING = { kind = "raid", setting = "showRaid" },
    CHAT_MSG_INSTANCE_CHAT = { kind = "instance", setting = "showInstance" },
    CHAT_MSG_INSTANCE_CHAT_LEADER = { kind = "instance", setting = "showInstance" },
    CHAT_MSG_COMMUNITIES_CHANNEL = { kind = "community", setting = "showCommunity" },
    CHAT_MSG_CHANNEL = { kind = "channel", setting = "showChannels" },
    CHAT_MSG_SAY = { kind = "nearby", setting = "showNearby" },
    CHAT_MSG_YELL = { kind = "nearby", setting = "showNearby" },
}

local FIXED = {
    guild = L["Guild"],
    officer = L["Officers"],
    party = L["Party"],
    raid = L["Raid"],
    instance = L["Instance"],
    nearby = L["Nearby"],
}

function Engine.BNetChat(info)
    if not info or not info.battleTag or info.battleTag == "" or ns.IsSecret(info.battleTag) then return end
    local short = info.battleTag:match("^[^#]+") or info.battleTag
    return Store.Open("bn:" .. ns.Lower(info.battleTag), "bn", short, info.battleTag)
end

function Engine.FixedChat(kind)
    local name = FIXED[kind]
    if kind == "guild" then name = (GetGuildInfo("player")) or name end
    return Store.Open(kind, kind, name)
end

local function resolveChat(kind, a)
    if kind == "whisper" then return Store.WhisperChat(a[2]) end
    if kind == "bn" then return Engine.BNetChat(ns.Players.BNetById(a[13])) end
    if FIXED[kind] then return Engine.FixedChat(kind) end
    if kind == "community" then
        local club, stream = (a[9] or ""):match("^Community:(%d+):(%d+)$")
        if not club then
            club, stream = (a[4] or ""):match("Community:(%d+):(%d+)")
        end
        if not club then return end
        local clubInfo = C_Club.GetClubInfo(club)
        local streamInfo = C_Club.GetStreamInfo(club, stream)
        local name = clubInfo
                and (clubInfo.shortName and clubInfo.shortName ~= "" and clubInfo.shortName or clubInfo.name)
            or L["Community"]
        if ns.IsSecret(name) then name = L["Community"] end
        if streamInfo and streamInfo.name and not ns.IsSecret(streamInfo.name) and streamInfo.name ~= "" then
            name = name .. " · " .. streamInfo.name
        end
        return Store.Open("club:" .. club .. ":" .. stream, "community", name, club .. ":" .. stream)
    end
    if kind == "channel" then
        local zone, base = a[7] or 0, a[9] ~= "" and a[9] or a[4]
        local chat = Store.Open("c:" .. (zone > 0 and "z" .. zone or ns.Lower(base)), "channel", base, base)
        chat.index = a[8]
        return chat
    end
end

-- Incoming ---------------------------------------------------------------------------------------------------------------

local function confirmOwn(chat, text)
    for i, entry in ipairs(Engine.waiting) do
        if entry.chat == chat then
            table.remove(Engine.waiting, i)
            local m = entry.message
            m.st, m.x = 1, text
            chat.last = math.max(chat.last, time())
            ns.Fire("MESSAGE_CHANGED", chat, m)
            ns.Fire("CHATS")
            return m
        end
    end
    -- The answer came after the send had been given up.
    for i = #chat.messages, math.max(1, #chat.messages - 10), -1 do
        local m = chat.messages[i]
        if m.o and m.st == 3 and m.x == text then
            m.st = 1
            ns.Fire("MESSAGE_CHANGED", chat, m)
            return m
        end
    end
end

-- Whether an event of a group or community is the echo of what the player said. Community senders are not always a
-- name, so the GUID decides first. In whispers the event itself tells the direction.
local function isOwn(def, sender, guid)
    if def.own then return true end
    if def.kind == "whisper" or def.kind == "bn" then return false end
    local me = UnitGUID("player")
    if me and not ns.IsSecret(me) and guid == me then return true end
    return def.kind ~= "community" and ns.Lower(ns.CleanName(sender)) == ns.Lower(ns.PlayerName())
end

function Engine.Handle(event, ...)
    local def = EVENTS[event]
    if def.setting and not ns.settings[def.setting] then return end
    local a = { ... }
    local text, sender = a[1], a[2]
    if not text or text == "" then return end

    local own = isOwn(def, sender, a[12])
    local verdict = not own and ns.Filters.Check(sender, text) or nil
    if verdict == "block" then return end

    local chat = resolveChat(def.kind, a)
    if not chat then return end
    if (sender:find("|K", 1, true) and def.kind ~= "bn") or text:find("|K", 1, true) then chat.volatile = true end

    local player
    if a[12] and def.kind ~= "bn" then player = ns.Players.FromGUID(sender, a[12]) end
    ns.Players.Who(chat)

    if def.kind == "whisper" or def.kind == "bn" then ns.Comm.Greet(chat) end
    if own then
        if confirmOwn(chat, text) then return end
        Store.Append(chat, { x = text, o = true, s = ns.PlayerName(), c = select(2, UnitClass("player")), st = 1 })
        -- Whoever answers from elsewhere has read the chat.
        Store.MarkRead(chat)
        ns.Fire("CHATS")
        return
    end

    ns.Comm.typing[chat.key] = nil
    local m = {
        x = text,
        s = def.kind == "bn" and chat.name or ns.CleanName(sender),
        c = player and player.classFile or nil,
    }
    if Store.IsGroup(chat) and ns.Notify.Mentions(text) then m.n = true end
    -- Counted before the message is announced: a visible chat marks itself read again right away.
    chat.unread = chat.unread + 1
    local known = def.kind ~= "whisper" or ns.Players.IsKnown(sender, chat)
    Store.Append(chat, m)
    if chat.archived and not chat.muted then chat.archived = nil end
    ns.Fire("INCOMING", chat, m, verdict == "mute" or (ns.settings.quietStrangers and not known))
    ns.Fire("CHATS")
end

-- A message the game holds back as offensive arrives as a note with a link. The game's handler of that link rewrites only
-- its own chat windows, so the saved text is replaced here. Line numbers start over with a new session, and the note is
-- saved: only a line of the same person is taken.
function Engine.Reveal(chat, m, line)
    local ok, sender = pcall(C_ChatInfo.GetChatLineSenderName, line)
    if not ok or not sender or ns.IsSecret(sender) then return end
    if chat.kind == "bn" then
        if not sender:find("|K", 1, true) then return end
    elseif ns.Lower(ns.CleanName(sender)) ~= ns.Lower(m.s or "") then
        return
    end
    pcall(C_ChatInfo.UncensorChatLine, line)
    local ok2, text = pcall(C_ChatInfo.GetChatLineText, line)
    if not ok2 or not text or ns.IsSecret(text) or text == "" then return end
    m.x = text
    ns.Fire("MESSAGE_CHANGED", chat, m)
    ns.Fire("CHATS")
end

-- Chat lockdown: the client hides who writes what. Such messages stay in the default chat; what can be read once the
-- lockdown is over is filed afterwards. -------------------------------------------------------------------------------------

local queue = {}

local function readable(a)
    for i = 1, 13 do
        if ns.IsSecret(a[i]) then return false end
    end
    return true
end

local function recover(entry)
    local a = entry.args
    if readable(a) then return true end
    local line = a[11]
    if not line or ns.IsSecret(line) then return false end
    local ok, text = pcall(C_ChatInfo.GetChatLineText, line)
    local ok2, sender = pcall(C_ChatInfo.GetChatLineSenderName, line)
    if not ok or not ok2 or not text or not sender or ns.IsSecret(text, sender) then return false end
    a[1], a[2] = text, sender
    for i = 3, 13 do
        if ns.IsSecret(a[i]) then a[i] = nil end
    end
    return EVENTS[entry.event].kind ~= "bn" or a[13] ~= nil
end

function Engine.CheckLock()
    local locked = ns.Locked()
    if locked ~= Engine.locked then
        Engine.locked = locked
        ns.Fire("LOCK", locked)
    end
    if locked then return end
    local list = queue
    queue = {}
    for _, entry in ipairs(list) do
        if recover(entry) then
            Engine.Handle(entry.event, unpack(entry.args, 1, 13))
        else
            Engine.missed = Engine.missed + 1
        end
    end
    if Engine.missed > 0 then
        ns.Print(
            L["%d messages arrived during the chat lockdown and are only in the default chat."]:format(Engine.missed)
        )
        Engine.missed = 0
    end
end

local polling
local function watchLock()
    if polling then return end
    polling = true
    local function tick()
        Engine.CheckLock()
        if Engine.locked then
            C_Timer.After(2, tick)
        else
            polling = nil
        end
    end
    tick()
end

local function onChat(event, ...)
    if not ns.settings then return end
    if ns.IsSecret(...) then
        local def = EVENTS[event]
        if not def.setting or ns.settings[def.setting] then queue[#queue + 1] = { event = event, args = { ... } } end
        watchLock()
        return
    end
    Engine.Handle(event, ...)
end

for event in pairs(EVENTS) do
    ns.On(event, onChat)
end
ns.On("ADDON_RESTRICTION_STATE_CHANGED", function() C_Timer.After(0.1, watchLock) end)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, watchLock) end)

-- Away notes, "not online" and friends coming and going ----------------------------------------------------------------------

local function note(chat, text)
    local last = chat.messages[#chat.messages]
    if last and last.k == "sys" and last.x == text and time() - last.t < 600 then return end
    Store.Append(chat, { k = "sys", x = text })
end

local function autoReply(kind)
    return function(_, text, sender)
        if ns.IsSecret(text, sender) then return end
        local chat = Store.Find("w:" .. ns.Lower(ns.CleanName(sender)))
        if chat then note(chat, (kind == "AFK" and L["Away: %s"] or L["Busy: %s"]):format(text)) end
    end
end
ns.On("CHAT_MSG_AFK", autoReply("AFK"))
ns.On("CHAT_MSG_DND", autoReply("DND"))

local function pattern(template)
    if not template then return end
    local p = template
        :gsub("%%%d%$s", "%%s")
        :gsub("|H.-|h(.-)|h", "%1")
        :gsub("[%(%)%.%[%]%*%+%-%?%^%$%%]", "%%%0")
        :gsub("%%%%s", "(.-)")
    return "^" .. p .. "$"
end
local NOT_FOUND, ONLINE, OFFLINE =
    pattern(ERR_CHAT_PLAYER_NOT_FOUND_S), pattern(ERR_FRIEND_ONLINE_SS), pattern(ERR_FRIEND_OFFLINE_S)

local function failWaiting(chat)
    for i = #Engine.waiting, 1, -1 do
        local entry = Engine.waiting[i]
        if entry.chat == chat then
            entry.message.st = 3
            table.remove(Engine.waiting, i)
            ns.Fire("MESSAGE_CHANGED", chat, entry.message)
        end
    end
end

ns.On("CHAT_MSG_SYSTEM", function(_, text)
    if ns.IsSecret(text) then return end
    local plain = Text.Plain(text)
    local function find(p)
        local name = p and plain:match(p)
        return name and Store.Find("w:" .. ns.Lower(ns.CleanName((name:gsub("[%[%]]", "")))))
    end
    local chat = find(NOT_FOUND)
    if chat then
        ns.Comm.Forget(chat)
        failWaiting(chat)
        note(chat, L["%s is not online."]:format(chat.name))
        return
    end
    chat = find(ONLINE)
    if chat and chat.last > time() - 86400 then note(chat, L["%s is online."]:format(chat.name)) end
    chat = find(OFFLINE)
    if chat then ns.Comm.Forget(chat) end
    if chat and chat.last > time() - 86400 then note(chat, L["%s went offline."]:format(chat.name)) end
end)

ns.On("CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE", function(_, ...)
    if ns.IsSecret(...) then return end
    local chat = Engine.BNetChat(ns.Players.BNetById((select(13, ...))))
    if chat then
        ns.Comm.Forget(chat)
        failWaiting(chat)
        note(chat, L["%s is not online."]:format(chat.name))
    end
end)

-- Outgoing ------------------------------------------------------------------------------------------------------------------------

local SEND_TYPE =
    { guild = "GUILD", officer = "OFFICER", party = "PARTY", raid = "RAID", instance = "INSTANCE_CHAT", nearby = "SAY" }

local function transmit(chat, text)
    if chat.kind == "whisper" then
        C_ChatInfo.SendChatMessage(text, "WHISPER", nil, chat.target)
    elseif chat.kind == "bn" then
        local info = ns.Players.BNetByTag(chat.target)
        if not info then return false end
        C_BattleNet.SendWhisper(info.bnetAccountID, text)
    elseif chat.kind == "community" then
        local club, stream = chat.target:match("^(%d+):(%d+)$")
        C_Club.SendMessage(club, stream, text)
    elseif chat.kind == "channel" then
        local index = GetChannelName(chat.target)
        if not index or index == 0 then index = chat.index end
        if not index or index == 0 then return false end
        C_ChatInfo.SendChatMessage(text, "CHANNEL", nil, index)
    else
        C_ChatInfo.SendChatMessage(text, SEND_TYPE[chat.kind])
    end
    return true
end

-- Whether the chat can be written to right now, and if not, why.
function Engine.CanSend(chat)
    if Store.ReadOnly() then return false, L["History of another character"] end
    if ns.Locked() then return false, L["Chat is locked by the game during this fight"] end
    if chat.kind == "guild" or chat.kind == "officer" then
        if not IsInGuild() then return false, L["You are not in a guild"] end
    elseif chat.kind == "party" then
        if not IsInGroup(LE_PARTY_CATEGORY_HOME) then return false, L["You are not in a party"] end
    elseif chat.kind == "raid" then
        if not IsInRaid() then return false, L["You are not in a raid"] end
    elseif chat.kind == "instance" then
        if not IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return false, L["You are not in an instance group"] end
    end
    return true
end

function Engine.Send(chat, text, replyTo)
    local ok, why = Engine.CanSend(chat)
    if not ok then return false, why end
    local parts = Text.Split(text)
    if #parts == 0 then return false end
    for i, part in ipairs(parts) do
        local m = { x = part, o = true, s = ns.PlayerName(), c = select(2, UnitClass("player")), st = 0 }
        if i == 1 and replyTo then
            m.q = { s = replyTo.o and ns.PlayerName() or replyTo.s or chat.name, x = replyTo.x }
            ns.Comm.SendReply(chat, part, replyTo)
        end
        Store.Append(chat, m)
        local entry = { chat = chat, message = m }
        table.insert(Engine.waiting, entry)
        if not transmit(chat, part) then failWaiting(chat) end
        C_Timer.After(15, function()
            if m.st ~= 0 then return end
            m.st = 3
            for index, other in ipairs(Engine.waiting) do
                if other == entry then
                    table.remove(Engine.waiting, index)
                    break
                end
            end
            ns.Fire("MESSAGE_CHANGED", chat, m)
        end)
    end
    chat.archived = nil
    ns.Comm.SendTyping(chat, false)
    Store.MarkRead(chat)
    ns.Fire("SENT", chat)
    ns.Fire("CHATS")
    return true
end

function Engine.Resend(chat, m)
    if m.st ~= 3 then return end
    if not Engine.CanSend(chat) then return end
    Store.DeleteMessage(chat, m)
    Engine.Send(chat, m.x, m.q)
end

-- Default chat ----------------------------------------------------------------------------------------------------------------------

-- The client does not call filters for protected messages, so nothing is ever hidden that Ravenpost cannot show.
local function chatFilter(_, event, text, sender, ...)
    if not ns.settings or ns.IsSecret(text, sender, ...) then return false end
    local def = EVENTS[event]
    if not isOwn(def, sender, (select(10, ...))) and ns.Filters.Check(sender, text) == "block" then return true end
    if not ns.settings.hideDefault or ns.Locked() then return false end
    if def.kind == "bn" then
        -- Hide only what has a chat here; without a BattleTag there is none.
        if not Engine.BNetChat(ns.Players.BNetById((select(11, ...)))) then return false end
    elseif def.kind ~= "whisper" then
        return false
    end
    -- The game notes who to answer only for messages it shows. Without this its reply key would have no target.
    if not def.own then ChatFrameUtil.SetLastTellTarget(sender, def.kind == "bn" and "BN_WHISPER" or "WHISPER") end
    return true
end

function Engine.Init()
    for event in pairs(EVENTS) do
        ChatFrameUtil.AddMessageEventFilter(event, chatFilter)
    end
end
