-- Settings, chats and messages in the saved variables, plus search and retention.
--
-- RavenpostDB = {
--   settings = {}, filters = {}, quick = {}, peers = {},
--   shared = { chats = {} },              Battle.net chats, the same on every character
--   chars = { ["Name-Realm"] = { chats = {} } },
-- }
-- chat = { key, kind, name, target, messages, unread, last, pinned, muted, archived, draft, class, level }
-- message = { t = epoch, x = text, s = sender, o = own, c = class, k = "sys", q = { s, x }, r = { emoji = { names } },
--             st = 0 waiting, 1 sent, 2 read, 3 failed, n = names the player }
local _, ns = ...
local L = ns.L

local Store = {}
ns.Store = Store

ns.DEFAULTS = {
    theme = "forever",
    fontSize = 12,
    scale = 1,
    alpha = 1,
    compactList = false,
    clock12 = false,
    emoji = true,
    -- What an incoming message may do in each situation: "open", "toast", "silent".
    whenWorld = "open",
    whenCity = "open",
    whenInstance = "open",
    whenCombat = "open",
    hideInCombat = true,
    sound = "Chime",
    bnSound = "Harp",
    mentionSound = "Bell",
    guildSound = "none",
    groupSound = "none",
    sentSound = false,
    toastCorner = "TOPRIGHT",
    toastSeconds = 6,
    flash = true,
    dnd = false,
    quietStrangers = false,
    takeOver = true,
    hideDefault = true,
    showGuild = true,
    showOfficer = true,
    showParty = true,
    showRaid = true,
    showInstance = true,
    showCommunity = true,
    showNearby = false,
    showChannels = false,
    notifyGroups = false,
    typing = true,
    receipts = true,
    keepDays = 0,
    keepMessages = 2000,
    keepGroupMessages = 500,
    minimapAngle = 205,
    minimapHide = false,
}

function Store.Init()
    RavenpostDB = RavenpostDB or {}
    local db = RavenpostDB
    ns.db = db
    db.v = 1
    for _, key in ipairs({ "settings", "filters", "peers", "shared", "chars" }) do
        db[key] = db[key] or {}
    end
    db.shared.chats = db.shared.chats or {}
    db.quick = db.quick
        or { L["On my way!"], L["One moment, I'm in combat."], L["Thanks for the group!"], L["Can you invite me?"] }
    setmetatable(db.settings, { __index = ns.DEFAULTS })
    ns.settings = db.settings

    Store.me = ns.CharKey()
    -- The first version knew neither surname nor realm and filed everything under "First-".
    local old = ((UnitName("player")) or "?") .. "-"
    if ns.HasSurnames() and old ~= Store.me and db.chars[old] and not db.chars[Store.me] then
        db.chars[Store.me], db.chars[old] = db.chars[old], nil
    end
    db.chars[Store.me] = db.chars[Store.me] or { chats = {} }
    Store.viewing = Store.me

    for _, list in ipairs(Store.Buckets(Store.me)) do
        for _, chat in pairs(list) do
            -- Battle.net communities show protected names that mean nothing in the next session.
            if chat.volatile then
                chat.messages, chat.unread = {}, 0
            end
            for _, m in ipairs(chat.messages) do
                -- A message that was still waiting at logout never got its answer.
                if m.st == 0 then m.st = 3 end
            end
        end
    end
    Store.PruneAll()
end

function Store.Set(key, value)
    if value == ns.DEFAULTS[key] then value = nil end
    ns.db.settings[key] = value
    ns.Fire("SETTING", key)
end

-- Chats -----------------------------------------------------------------------------------------------------------

function Store.Buckets(char) return { ns.db.chars[char].chats, ns.db.shared.chats } end

function Store.IsGroup(chat) return chat.kind ~= "whisper" and chat.kind ~= "bn" end

function Store.ReadOnly() return Store.viewing ~= Store.me end

local function bucketFor(kind) return kind == "bn" and ns.db.shared.chats or ns.db.chars[Store.me].chats end

function Store.Find(key) return ns.db.chars[Store.me].chats[key] or ns.db.shared.chats[key] end

function Store.Open(key, kind, name, target)
    local bucket = bucketFor(kind)
    local chat = bucket[key]
    if not chat then
        chat = { key = key, kind = kind, name = name, target = target, messages = {}, unread = 0, last = 0 }
        bucket[key] = chat
        ns.Fire("CHATS")
    end
    if name and name ~= "" and chat.name ~= name then
        chat.name = name
        ns.Fire("CHATS")
    end
    chat.target = target or chat.target
    return chat
end

function Store.WhisperChat(name)
    name = ns.CleanName(name)
    local key = "w:" .. ns.Lower(name)
    local chat = Store.Find(key)
    -- Keep the spelling the server used over the one somebody typed.
    return Store.Open(key, "whisper", chat and #chat.messages > 0 and chat.name or name, chat and chat.target or name)
end

-- Folder: "all", "personal", "groups", "unread", "archive".
function Store.List(folder, query)
    local out = {}
    query = query and query ~= "" and ns.Lower(query) or nil
    for _, bucket in ipairs(Store.Buckets(Store.viewing)) do
        for _, chat in pairs(bucket) do
            local group = Store.IsGroup(chat)
            local ok
            if query then
                ok = ns.Lower(chat.name):find(query, 1, true) ~= nil
            elseif folder == "archive" then
                ok = chat.archived
            elseif chat.archived then
                ok = false
            elseif folder == "personal" then
                ok = not group
            elseif folder == "groups" then
                ok = group
            elseif folder == "unread" then
                ok = chat.unread > 0
            else
                ok = true
            end
            if ok then out[#out + 1] = chat end
        end
    end
    table.sort(out, function(a, b)
        if (a.pinned or false) ~= (b.pinned or false) then return a.pinned == true end
        if a.last ~= b.last then return a.last > b.last end
        return a.key < b.key
    end)
    return out
end

function Store.Unread(folder)
    local loud, quiet = 0, 0
    for _, chat in ipairs(Store.List(folder or "all")) do
        if chat.unread > 0 then
            if chat.muted then
                quiet = quiet + chat.unread
            else
                loud = loud + chat.unread
            end
        end
    end
    return loud, quiet
end

-- What the minimap button counts: whispers, and of the groups only what names the player, unless every group
-- message is to be notified.
function Store.Calls()
    local count = 0
    for _, chat in ipairs(Store.List("all")) do
        if chat.unread > 0 and not chat.muted then
            if not Store.IsGroup(chat) or ns.settings.notifyGroups then
                count = count + chat.unread
            else
                local left = chat.unread
                for i = #chat.messages, 1, -1 do
                    local m = chat.messages[i]
                    if left == 0 then break end
                    if not m.o and m.k ~= "sys" then
                        left = left - 1
                        if m.n then count = count + 1 end
                    end
                end
            end
        end
    end
    return count
end

function Store.MarkRead(chat)
    if chat.unread == 0 then return end
    chat.unread = 0
    ns.Fire("READ", chat)
    ns.Fire("CHATS")
end

function Store.Toggle(chat, field)
    chat[field] = not chat[field] or nil
    ns.Fire("CHATS")
end

function Store.DeleteChat(chat)
    for _, bucket in ipairs(Store.Buckets(Store.viewing)) do
        if bucket[chat.key] == chat then bucket[chat.key] = nil end
    end
    ns.Fire("CHAT_DELETED", chat)
    ns.Fire("CHATS")
end

function Store.View(char)
    if not ns.db.chars[char] then return end
    Store.viewing = char
    ns.Fire("VIEW")
    ns.Fire("CHATS")
end

function Store.Characters()
    local out = {}
    for char in pairs(ns.db.chars) do
        out[#out + 1] = char
    end
    table.sort(out)
    return out
end

-- Messages --------------------------------------------------------------------------------------------------------

function Store.Append(chat, m)
    m.t = m.t or time()
    chat.messages[#chat.messages + 1] = m
    chat.last = math.max(chat.last, m.t)
    if #chat.messages > Store.Limit(chat) + 100 then Store.Prune(chat) end
    ns.Fire("MESSAGE", chat, m)
    return m
end

local function removeWhere(chat, test)
    local kept, removed = {}, 0
    for _, m in ipairs(chat.messages) do
        if test(m) then
            removed = removed + 1
        else
            kept[#kept + 1] = m
        end
    end
    if removed > 0 then
        -- The same table stays in place: open windows hold on to the chat, not to the list.
        chat.messages = kept
        if #kept < chat.unread then chat.unread = #kept end
        ns.Fire("HISTORY", chat)
        ns.Fire("CHATS")
    end
    return removed
end

function Store.DeleteMessage(chat, target)
    return removeWhere(chat, function(m) return m == target end)
end

function Store.DeleteDay(chat, day)
    return removeWhere(chat, function(m) return ns.DayKey(m.t) == day end)
end

function Store.Clear(chat)
    return removeWhere(chat, function() return true end)
end

function Store.Days(chat)
    local out, last = {}, nil
    for i, m in ipairs(chat.messages) do
        local key = ns.DayKey(m.t)
        if not last or last.key ~= key then
            last = { key = key, t = m.t, index = i, count = 0 }
            table.insert(out, 1, last)
        end
        last.count = last.count + 1
    end
    return out
end

function Store.Limit(chat) return Store.IsGroup(chat) and ns.settings.keepGroupMessages or ns.settings.keepMessages end

function Store.Prune(chat)
    local limit, days = Store.Limit(chat), ns.settings.keepDays
    local cut = #chat.messages - limit
    local oldest = days > 0 and time() - days * 86400 or 0
    local index = 0
    if cut <= 0 and (days == 0 or not chat.messages[1] or chat.messages[1].t >= oldest) then return end
    removeWhere(chat, function(m)
        index = index + 1
        return index <= cut or m.t < oldest
    end)
end

function Store.PruneAll()
    for char in pairs(ns.db.chars) do
        for _, chat in pairs(ns.db.chars[char].chats) do
            Store.Prune(chat)
        end
    end
    for _, chat in pairs(ns.db.shared.chats) do
        Store.Prune(chat)
    end
end

function Store.Count()
    local chats, messages = 0, 0
    local function add(bucket)
        for _, chat in pairs(bucket) do
            chats, messages = chats + 1, messages + #chat.messages
        end
    end
    for _, char in pairs(ns.db.chars) do
        add(char.chats)
    end
    add(ns.db.shared.chats)
    return chats, messages
end

-- Search: newest hits first, over one chat or all chats of the viewed character. ---------------------------------

function Store.Search(query, chat, limit)
    query = ns.Lower(ns.Trim(query))
    local hits = {}
    if query == "" then return hits end
    for _, c in ipairs(chat and { chat } or Store.List("all")) do
        for i = #c.messages, 1, -1 do
            local m = c.messages[i]
            if ns.Lower(ns.Text.Plain(m.x)):find(query, 1, true) then
                hits[#hits + 1] = { chat = c, message = m, index = i }
            end
        end
    end
    if not chat then table.sort(hits, function(a, b) return a.message.t > b.message.t end) end
    for i = #hits, (limit or 200) + 1, -1 do
        hits[i] = nil
    end
    return hits
end
