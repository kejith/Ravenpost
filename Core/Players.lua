-- Who is on the other end: class, level, guild and whether they are around. Filled from what the game shows anyway.
local _, ns = ...
local L = ns.L

local Players = { info = {} }
ns.Players = Players
local guild, friends = {}, {}
Players.guild, Players.friends = guild, friends

local function entry(name)
    local key = ns.Lower(ns.CleanName(name))
    local e = Players.info[key]
    if not e then
        e = {}
        Players.info[key] = e
    end
    return e, key
end

function Players.Get(name) return Players.info[ns.Lower(ns.CleanName(name))] end

-- Names are shown with class and level: tell the windows whose have become known, a few times a second at most.
local changed

local function learn(name, classFile, level)
    local e, key = entry(name)
    if classFile == "" then classFile = nil end
    if not level or level <= 0 then level = nil end
    if classFile and classFile ~= e.classFile or level and level ~= e.level then
        e.classFile, e.level = classFile or e.classFile, level or e.level
        if not changed then
            changed = {}
            C_Timer.After(0.3, function()
                local keys = changed
                changed = nil
                ns.Fire("PEOPLE", keys)
            end)
        end
        changed[key] = true
    end
    return e
end

local function levelOf(unit)
    local level = unit and UnitLevel(unit)
    if level and not ns.IsSecret(level) then return level end
end

function Players.FromGUID(name, guid)
    if not guid or guid == "" or ns.IsSecret(guid, name) then return end
    local class, classFile, race = GetPlayerInfoByGUID(guid)
    if ns.IsSecret(class, classFile, race) or not classFile or classFile == "" then return end
    -- The game tells the level only of somebody who is in sight.
    local unit = UnitTokenFromGUID(guid)
    local e = learn(name, classFile, not ns.IsSecret(unit) and levelOf(unit) or nil)
    e.class, e.race, e.guid = class, race, guid
    return e
end

function Players.FromUnit(unit)
    -- During a lockdown the client may hide who a unit is; even asking "is it a player" then gives a secret.
    local exists, player = UnitExists(unit), UnitIsPlayer(unit)
    if ns.IsSecret(exists, player) or not exists or not player then return end
    local name, guid = ns.UnitFullName(unit), UnitGUID(unit)
    if not name or ns.IsSecret(guid) then return end
    local e = Players.FromGUID(name, guid)
    if not e then return end
    learn(name, nil, levelOf(unit))
    local guild = (GetGuildInfo(unit))
    if not ns.IsSecret(guild) then e.guild = guild end
    e.seen = time()
end

-- Answers to /who, whoever asked. The game fills its list and fires WHO_LIST_UPDATE for long answers; a short one, and so
-- the one about a single person, only comes as a line of text in the chat.
local function found(name, classFile, level, info)
    local e, key = learn(name, classFile, level), ns.Lower(ns.CleanName(name))
    e.class, e.race, e.zone, e.guild = info.class, info.race, info.zone, info.guild
    e.seen, e.located = time(), time()
    local known = friends[key] or guild[key]
    if known and known.state ~= "offline" then known.zone = info.zone end
end

local function scanWho()
    for i = 1, (C_FriendList.GetNumWhoResults()) or 0 do
        local w = C_FriendList.GetWhoInfo(i)
        if w and not ns.IsSecret(w.fullName, w.level, w.filename, w.classStr, w.raceStr, w.area, w.fullGuildName) then
            local guildName = w.fullGuildName ~= "" and w.fullGuildName or nil
            found(w.fullName, w.filename, w.level, {
                class = w.classStr,
                race = w.raceStr,
                zone = w.area,
                guild = guildName,
            })
        end
    end
    ns.Fire("PRESENCE")
end

-- Turns a format of the game such as "[%s]: Level %d %s" into a function that returns the values of a finished line, in the
-- order of the arguments: some languages number and reorder them.
local function reader(template)
    if not template then
        return function() end
    end
    local order, p, at = {}, "^", 1
    local function literal(s) return (s:gsub("%p", "%%%0")) end
    for from, position, kind, to in template:gmatch("()%%(%d?)%$?[%d%.]*([sd])()") do
        order[#order + 1] = tonumber(position) or #order + 1
        p = p .. literal(template:sub(at, from - 1)) .. (kind == "d" and "(%d+)" or "(.-)")
        at = to
    end
    p = p .. literal(template:sub(at)) .. "$"
    return function(line)
        local values = { line:match(p) }
        if #values == 0 then return end
        local out = {}
        for i, index in ipairs(order) do
            out[index] = values[i]
        end
        return out
    end
end
local readGuildLine, readLine = reader(WHO_LIST_GUILD_FORMAT), reader(WHO_LIST_FORMAT)

local classFiles

local function classFileOf(class)
    if not classFiles then
        classFiles = {}
        for _, list in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
            for file, name in pairs(list) do
                classFiles[name] = file
            end
        end
    end
    return classFiles[class]
end

local function readWho(_, text)
    if ns.IsSecret(text) then return end
    local v, area = readGuildLine(text), 7
    if not v then
        v, area = readLine(text), 6
    end
    if not v then return end
    -- Nothing separates race and class, and both may have two words: "Night Elf Druid".
    local race, class = v[4], v[5]
    while not classFileOf(class) and class:find(" ", 1, true) do
        local word, rest = class:match("^(%S*) (.*)$")
        race, class = race .. " " .. word, rest
    end
    if not classFileOf(class) then
        race, class = v[4], v[5]
    end
    found(v[1]:match("^[^:]*"), classFileOf(class), tonumber(v[3]), {
        class = class,
        race = race,
        zone = v[area] ~= "" and v[area] or nil,
        guild = area == 7 and v[6] or nil,
    })
    ns.Fire("PRESENCE")
end

local function scanGroup()
    if ns.Locked() then return end
    local raid = IsInRaid()
    for i = 1, GetNumGroupMembers() do
        Players.FromUnit((raid and "raid" or "party") .. i)
    end
end

-- Guild and friends ------------------------------------------------------------------------------------------------

local scanGuild = ns.Debounce(1, function()
    if ns.Locked() or not IsInGuild() then return end
    wipe(guild)
    for i = 1, (GetNumGuildMembers()) do
        local name, _, _, level, _, zone, note, _, online, status, classFile = GetGuildRosterInfo(i)
        if name and not ns.IsSecret(name, level, zone, online, status, classFile) then
            name = ns.CleanName(name)
            local state = online and (status == 1 and "away" or status == 2 and "busy" or "online") or "offline"
            guild[ns.Lower(name)] = { name = name, state = state, zone = zone }
            local e = learn(name, classFile, level)
            e.zone, e.note = online and zone or nil, note
            e.guild = (GetGuildInfo("player"))
        end
    end
    ns.Fire("PRESENCE")
end)

local scanFriends = ns.Debounce(0.5, function()
    if ns.Locked() then return end
    wipe(friends)
    for i = 1, C_FriendList.GetNumFriends() or 0 do
        local f = C_FriendList.GetFriendInfoByIndex(i)
        if f and f.name and not ns.IsSecret(f.name) then
            local name = ns.CleanName(f.name)
            local state = f.connected and (f.afk and "away" or f.dnd and "busy" or "online") or "offline"
            friends[ns.Lower(name)] = { name = name, state = state, zone = f.area }
            local e = Players.FromGUID(name, f.guid) or entry(name)
            if not ns.IsSecret(f.level) then learn(name, nil, f.level) end
            e.zone = f.connected and f.area or nil
            e.note = f.notes
        end
    end
    ns.Fire("PRESENCE")
end)

-- Battle.net ---------------------------------------------------------------------------------------------------------

-- The numeric account id changes between sessions, the BattleTag does not.
function Players.BNetByTag(tag)
    if not BNConnected or not BNConnected() then return end
    for i = 1, (BNGetNumFriends()) do
        local info = C_BattleNet.GetFriendAccountInfo(i)
        if info and not ns.IsSecret(info.battleTag) and info.battleTag == tag then return info end
    end
end

function Players.BNetById(id)
    if not id or ns.IsSecret(id) or id == 0 then return end
    return C_BattleNet.GetAccountInfoByID(id)
end

-- Presence of a chat partner: state ("online", "away", "busy", "offline" or nil when unknown) and a line of text. -

local WORDS = { online = L["online"], away = L["away"], busy = L["busy"], offline = L["offline"] }

function Players.Presence(chat)
    if chat.kind == "bn" then
        local info = Players.BNetByTag(chat.target)
        if not info then return nil, "" end
        local game = info.gameAccountInfo
        if not game or not game.isOnline then
            local last = info.lastOnlineTime
            return "offline", last and last > 0 and L["last seen %s"]:format(ns.Ago(last)) or WORDS.offline
        end
        local state = (info.isAFK or game.isGameAFK) and "away"
            or (info.isDND or game.isGameBusy) and "busy"
            or "online"
        local detail = game.characterName and game.characterName ~= "" and game.characterName or game.richPresence
        if game.areaName and game.areaName ~= "" and detail then detail = detail .. ", " .. game.areaName end
        return state, detail and detail ~= "" and (WORDS[state] .. " · " .. detail) or WORDS[state]
    end
    if chat.kind ~= "whisper" then return nil, "" end
    local key = ns.Lower(chat.target)
    local known = friends[key] or guild[key]
    if known then
        local text = WORDS[known.state]
        if known.state ~= "offline" and known.zone and known.zone ~= "" then text = text .. " · " .. known.zone end
        if known.state == "offline" and chat.last > 0 then
            text = L["last seen %s"]:format(ns.Ago(Players.LastSeen(chat)))
        end
        return known.state, text
    end
    local seen = Players.LastSeen(chat)
    if seen > 0 then
        if time() - seen < 180 then
            local e = Players.Get(chat.target)
            local zone = e and e.located and time() - e.located < 180 and e.zone
            return "online", zone and WORDS.online .. " · " .. zone or WORDS.online
        end
        return nil, L["last seen %s"]:format(ns.Ago(seen))
    end
    return nil, ""
end

function Players.LastSeen(chat)
    local e = Players.Get(chat.target)
    local seen = e and e.seen or 0
    for i = #chat.messages, math.max(1, #chat.messages - 30), -1 do
        local m = chat.messages[i]
        if not m.o and m.k ~= "sys" then return math.max(seen, m.t) end
    end
    return seen
end

-- Somebody the player knows: friend, Battle.net friend, guild or group member, or written to before.
function Players.IsKnown(name, chat)
    if chat and chat.kind == "bn" then return true end
    local key = ns.Lower(ns.CleanName(name))
    if friends[key] or guild[key] then return true end
    if UnitInParty(name) or UnitInRaid(name) then return true end
    for _, m in ipairs(chat and chat.messages or {}) do
        if m.o then return true end
    end
    return false
end

-- The character of a Battle.net friend, if it is one of this game: class file and level.
function Players.BNetCharacter(info)
    local game = info and info.gameAccountInfo
    if not game or ns.IsSecret(game.playerGuid, game.classFilename, game.characterLevel, game.wowProjectID) then
        return
    end
    if game.wowProjectID and game.wowProjectID ~= WOW_PROJECT_ID then return end
    local classFile = game.classFilename
    if not classFile and game.playerGuid then classFile = select(2, GetPlayerInfoByGUID(game.playerGuid)) end
    if ns.IsSecret(classFile) or classFile == "" then classFile = nil end
    return classFile, game.characterLevel and game.characterLevel > 0 and game.characterLevel or nil
end

-- Class file and level of a chat partner. Kept with the chat, so they are there in the next session as well.
function Players.Who(chat)
    if chat.kind == "bn" then
        local classFile, level = Players.BNetCharacter(Players.BNetByTag(chat.target))
        chat.class, chat.level = classFile or chat.class, level or chat.level
    elseif chat.kind == "whisper" then
        local e = Players.Get(chat.target)
        if e then
            chat.class, chat.level = e.classFile or chat.class, e.level or chat.level
        end
    else
        return
    end
    return chat.class, chat.level
end

-- Class of anybody who may turn up in a chat, by name.
function Players.ClassOf(name, chat)
    if name == ns.PlayerName() then return (select(2, UnitClass("player"))) end
    if chat and name == chat.name then return (Players.Who(chat)) end
    local e = Players.Get(name)
    return e and e.classFile
end

-- Names for the "new message" search.
function Players.Suggest(query, limit)
    query = ns.Lower(query)
    local out, seen = {}, {}
    local function add(name, key, bn, state)
        if #out >= limit or seen[key] or not ns.Lower(name):find(query, 1, true) then return end
        seen[key] = true
        out[#out + 1] = { name = name, bn = bn, state = state }
    end
    local function addAll(list, online)
        local names = {}
        for key, f in pairs(list) do
            if (f.state ~= "offline") == online then names[#names + 1] = key end
        end
        table.sort(names)
        for _, key in ipairs(names) do
            add(list[key].name, key, nil, list[key].state)
        end
    end
    addAll(friends, true)
    if BNConnected and BNConnected() then
        for i = 1, (BNGetNumFriends()) do
            local info = C_BattleNet.GetFriendAccountInfo(i)
            if info and info.battleTag and not ns.IsSecret(info.battleTag) then
                local online = info.gameAccountInfo and info.gameAccountInfo.isOnline
                add(
                    info.battleTag:match("^[^#]+") or info.battleTag,
                    info.battleTag,
                    info,
                    online and "online" or "offline"
                )
            end
        end
    end
    addAll(guild, true)
    addAll(friends, false)
    addAll(guild, false)
    return out
end

-- Wiring -------------------------------------------------------------------------------------------------------------

ns.On("GUILD_ROSTER_UPDATE", scanGuild)
ns.On("FRIENDLIST_UPDATE", scanFriends)
ns.On("GROUP_ROSTER_UPDATE", ns.Debounce(1, scanGroup))
ns.On("PLAYER_TARGET_CHANGED", function() Players.FromUnit("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() Players.FromUnit("mouseover") end)
ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) Players.FromUnit(unit) end)
ns.On("WHO_LIST_UPDATE", scanWho)
ns.On("CHAT_MSG_SYSTEM", readWho)
for _, event in ipairs({
    "BN_FRIEND_ACCOUNT_ONLINE",
    "BN_FRIEND_ACCOUNT_OFFLINE",
    "BN_FRIEND_INFO_CHANGED",
    "BN_CONNECTED",
}) do
    ns.On(event, ns.Debounce(0.5, function() ns.Fire("PRESENCE") end))
end
ns.On("PLAYER_ENTERING_WORLD", function()
    C_Timer.After(3, function()
        if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
        if C_FriendList.ShowFriends then C_FriendList.ShowFriends() end
        scanFriends()
        scanGroup()
    end)
end)
