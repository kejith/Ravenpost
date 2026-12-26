-- Extras between two players who both run Ravenpost: typing, read receipts, reactions and replies.
--
-- Wire format, one letter plus payload:
--   H hello, A answer to a hello      T1 / T0 typing started / stopped
--   R<hash> read up to that message   E<hash>:<emoji> reaction (empty emoji takes it back)
--   Q<hash>:<hash> message is a reply to another message
-- A message is named by the hash of its text, so both ends find it without sharing ids. In personal chats nothing is
-- sent before the other side has shown that it runs the addon; the hello itself waits for a whisper to go through.
local _, ns = ...

local Comm = { typing = {} }
ns.Comm = Comm

local PREFIX = "Ravenpost"
local GROUP_CHANNEL =
    { guild = "GUILD", officer = "OFFICER", party = "PARTY", raid = "RAID", instance = "INSTANCE_CHAT" }
local peers, greeted = {}, {}
local pendingReplies = {}

local function hash(text) return ns.Text.Hash(ns.Text.Plain(text)) end

local function bnetGameAccount(chat)
    local info = ns.Players.BNetByTag(chat.target)
    local game = info and info.gameAccountInfo
    if game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW then return game.gameAccountID end
end

local function send(chat, payload)
    if ns.Locked() then return end
    if chat.kind == "bn" then
        local id = bnetGameAccount(chat)
        if id then C_BattleNet.SendGameData(id, PREFIX, payload) end
    elseif chat.kind == "whisper" then
        C_ChatInfo.SendAddonMessage(PREFIX, payload, "WHISPER", chat.target)
    elseif GROUP_CHANNEL[chat.kind] then
        C_ChatInfo.SendAddonMessage(PREFIX, payload, GROUP_CHANNEL[chat.kind])
    end
end

function Comm.HasPeer(chat) return peers[chat.key] == true end

function Comm.CanReact(chat) return peers[chat.key] == true or GROUP_CHANNEL[chat.kind] ~= nil end

-- Called after a whisper went through in either direction: the other side is certainly online now.
function Comm.Greet(chat)
    if greeted[chat.key] or ns.Store.IsGroup(chat) then return end
    greeted[chat.key] = true
    send(chat, "H")
end

-- Offline: an addon message now would only make the game report that nobody of that name is playing.
function Comm.Forget(chat)
    peers[chat.key], greeted[chat.key], Comm.typing[chat.key] = nil, nil, nil
end

-- Typing ---------------------------------------------------------------------------------------------------------------

local lastTyping = {}

function Comm.SendTyping(chat, on)
    if not ns.settings.typing or not peers[chat.key] then return end
    local now = GetTime()
    if on then
        if lastTyping[chat.key] and now - lastTyping[chat.key] < 4 then return end
        lastTyping[chat.key] = now
        send(chat, "T1")
    elseif lastTyping[chat.key] then
        lastTyping[chat.key] = nil
        send(chat, "T0")
    end
end

function Comm.IsTyping(chat)
    local since = Comm.typing[chat.key]
    return since ~= nil and GetTime() - since < 7
end

-- Read receipts ----------------------------------------------------------------------------------------------------------

ns.Listen("READ", function(chat)
    if not ns.settings.receipts or not peers[chat.key] then return end
    for i = #chat.messages, 1, -1 do
        local m = chat.messages[i]
        if not m.o and m.k ~= "sys" then
            send(chat, "R" .. hash(m.x))
            return
        end
    end
end)

-- Reactions and replies ----------------------------------------------------------------------------------------------------

local function findByHash(chat, wanted, own)
    for i = #chat.messages, math.max(1, #chat.messages - 200), -1 do
        local m = chat.messages[i]
        if m.k ~= "sys" and (own == nil or (m.o == true) == own) and hash(m.x) == wanted then return m, i end
    end
end

-- One reaction per person and message, as in every other messenger.
local function react(chat, m, who, emoji)
    local had
    for name, list in pairs(m.r or {}) do
        for i = #list, 1, -1 do
            if list[i] == who then
                table.remove(list, i)
                had = name
            end
        end
        if #list == 0 then m.r[name] = nil end
    end
    if emoji and emoji ~= "" and emoji ~= had then
        m.r = m.r or {}
        m.r[emoji] = m.r[emoji] or {}
        table.insert(m.r[emoji], who)
    else
        emoji = ""
    end
    if m.r and not next(m.r) then m.r = nil end
    ns.Fire("MESSAGE_CHANGED", chat, m)
    return emoji
end

function Comm.React(chat, m, emoji)
    local result = react(chat, m, ns.PlayerName(), emoji)
    if Comm.CanReact(chat) then send(chat, "E" .. hash(m.x) .. ":" .. result) end
end

function Comm.SendReply(chat, text, original)
    if Comm.CanReact(chat) then send(chat, "Q" .. hash(text) .. ":" .. hash(original.x)) end
end

-- A reply may arrive before or after the message it belongs to.
ns.Listen("MESSAGE", function(chat, m)
    local waiting = pendingReplies[chat.key]
    if not waiting or m.o or m.k == "sys" then return end
    local original = waiting[hash(m.x)]
    if original then
        waiting[hash(m.x)] = nil
        m.q = original
        ns.Fire("MESSAGE_CHANGED", chat, m)
    end
end)

-- Receiving ------------------------------------------------------------------------------------------------------------------

function Comm.Receive(chat, sender, payload)
    local op, rest = payload:sub(1, 1), payload:sub(2)
    if op == "H" or op == "A" then
        peers[chat.key] = true
        ns.Fire("PRESENCE")
        if op == "H" then
            greeted[chat.key] = true
            send(chat, "A")
        end
    elseif op == "T" then
        Comm.typing[chat.key] = rest == "1" and GetTime() or nil
        ns.Fire("TYPING", chat)
        if rest == "1" then
            C_Timer.After(7.1, function()
                if not Comm.IsTyping(chat) then ns.Fire("TYPING", chat) end
            end)
        end
    elseif op == "R" then
        local _, index = findByHash(chat, rest, true)
        for i = index or 0, 1, -1 do
            local m = chat.messages[i]
            if m.o and m.st == 2 then break end
            if m.o and m.st == 1 then
                m.st = 2
                ns.Fire("MESSAGE_CHANGED", chat, m)
            end
        end
    elseif op == "E" then
        local id, emoji = rest:match("^(%x+):(%a*)$")
        local m = id and findByHash(chat, id)
        if m and (emoji == "" or ns.Text.IsEmoji(emoji)) then react(chat, m, sender, emoji) end
    elseif op == "Q" then
        local id, originalId = rest:match("^(%x+):(%x+)$")
        local original = id and findByHash(chat, originalId)
        if not original then return end
        local quote = { s = original.o and ns.PlayerName() or original.s or chat.name, x = original.x }
        local m = findByHash(chat, id, false)
        if m and time() - m.t < 10 then
            m.q = quote
            ns.Fire("MESSAGE_CHANGED", chat, m)
        else
            pendingReplies[chat.key] = pendingReplies[chat.key] or {}
            pendingReplies[chat.key][id] = quote
        end
    end
end

local KIND = { GUILD = "guild", OFFICER = "officer", PARTY = "party", RAID = "raid", INSTANCE_CHAT = "instance" }

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
    if ns.IsSecret(prefix, text, channel, sender) or prefix ~= PREFIX then return end
    sender = ns.CleanName(sender)
    if channel == "WHISPER" then
        local chat = ns.Store.Find("w:" .. ns.Lower(sender))
        -- Strangers cannot create chats through the addon channel.
        if chat then Comm.Receive(chat, sender, text) end
    elseif KIND[channel] and ns.Lower(sender) ~= ns.Lower(ns.PlayerName()) then
        local chat = ns.Store.Find(KIND[channel])
        local op = text:sub(1, 1)
        if chat and (op == "E" or op == "Q") then Comm.Receive(chat, sender, text) end
    end
end)

ns.On("BN_CHAT_MSG_ADDON", function(_, prefix, text, _, senderID)
    if ns.IsSecret(prefix, text, senderID) or prefix ~= PREFIX then return end
    local info = C_BattleNet.GetGameAccountInfoByID(senderID)
    local account = info and info.playerGuid and C_BattleNet.GetAccountInfoByGUID(info.playerGuid)
    local chat = account and account.battleTag and ns.Store.Find("bn:" .. ns.Lower(account.battleTag))
    if chat then Comm.Receive(chat, chat.name, text) end
end)

function Comm.Init() C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
