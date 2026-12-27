-- Namespace, event plumbing and small helpers shared by every module.
local ADDON, ns = ...
local L = ns.L

ns.ADDON = ADDON
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

-- Internal messages -------------------------------------------------------------------------------------------

local listeners = {}

function ns.Listen(name, fn)
    listeners[name] = listeners[name] or {}
    table.insert(listeners[name], fn)
end

function ns.Fire(name, ...)
    for _, fn in ipairs(listeners[name] or {}) do
        fn(...)
    end
end

-- Game events -------------------------------------------------------------------------------------------------

local handlers = {}
local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame

function ns.On(event, fn)
    if not handlers[event] then
        -- An event this client does not know must not stop the addon from loading.
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event]) do
        fn(event, ...)
    end
end)

-- Secret values: during a chat lockdown the client hands out values an addon must not look at. -----------------

function ns.IsSecret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

function ns.Locked()
    local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    return fn ~= nil and fn() == true
end

function ns.Print(text)
    local frame = DEFAULT_CHAT_FRAME
    if frame then frame:AddMessage("|cff9d86e9Ravenpost|r " .. text) end
end

-- Text ----------------------------------------------------------------------------------------------------------

function ns.Trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- Length in bytes of the UTF-8 character that starts with this byte.
local function charSize(byte)
    if byte >= 240 then return 4 end
    if byte >= 224 then return 3 end
    if byte >= 192 then return 2 end
    return 1
end
ns.CharSize = charSize

function ns.FirstChar(s)
    if not s or s == "" then return "?" end
    return s:sub(1, charSize(s:byte(1)))
end

-- The client lowercases ASCII only; that is enough to compare names it sends itself.
function ns.Lower(s) return (strlower or string.lower)(s) end

function ns.Upper(s) return (strupper or string.upper)(s) end

-- Lower case for searching and matching: also the accented Latin capitals (U+00C0 to U+00DE, without the multiplication
-- sign) and the Cyrillic ones (U+0400 to U+042F). The byte length stays. Never use it for keys in the saved variables:
-- chats are stored under ns.Lower.
function ns.Fold(s)
    s = ns.Lower(s):gsub("\195([\128-\158])", function(byte)
        if byte ~= "\151" then return "\195" .. string.char(byte:byte() + 32) end
    end)
    return (
        s:gsub("\208([\128-\175])", function(byte)
            local b = byte:byte()
            if b < 144 then return "\209" .. string.char(b + 16) end
            if b < 160 then return "\208" .. string.char(b + 32) end
            return "\209" .. string.char(b - 32)
        end)
    )
end

-- Names. Forever has names that are unique in the region: first name and surname, no realm. The client writes them
-- "First Last" and, inside links, "First-Last". Elsewhere "Name-Realm" of the own realm is the same person as "Name". --

function ns.HasSurnames() return RegionalUniqueNamesEnabled ~= nil and RegionalUniqueNamesEnabled() == true end

function ns.MyRealm()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then realm = (GetRealmName() or ""):gsub("[%s%-]", "") end
    return realm
end

function ns.CleanName(name)
    name = ns.Trim(name)
    local suffix = "-" .. ns.MyRealm()
    if #suffix > 1 and #name > #suffix and ns.Lower(name:sub(-#suffix)) == ns.Lower(suffix) then
        name = name:sub(1, -#suffix - 1)
    end
    if ns.HasSurnames() and not name:find(" ", 1, true) then name = name:gsub("%-", " ", 1) end
    return name
end

-- UnitName returns the surname where other clients return the realm.
function ns.UnitFullName(unit)
    local first, second = UnitName(unit)
    if ns.IsSecret(first, second) or not first then return end
    if not second or second == "" then return first end
    return first .. (ns.HasSurnames() and " " or "-") .. second
end

function ns.PlayerName() return ns.CleanName(ns.UnitFullName("player") or "?") end

function ns.CharKey()
    if ns.HasSurnames() then return ns.PlayerName() end
    return ((UnitName("player")) or "?") .. "-" .. ns.MyRealm()
end

-- Splits "First Last text" or "Name text" as typed after a slash command.
function ns.SplitTarget(input)
    if ns.HasSurnames() then
        local name, rest = input:match("^(%S+%s+%S+)%s*(.-)$")
        if not name or input:match("^%S+%-%S") then
            name, rest = input:match("^(%S*)%s*(.-)$")
        end
        return (name:gsub("%s+", " ")), rest
    end
    return input:match("^(%S*)%s*(.-)$")
end

-- Time ----------------------------------------------------------------------------------------------------------

local MONTHS = {
    L["January"],
    L["February"],
    L["March"],
    L["April"],
    L["May"],
    L["June"],
    L["July"],
    L["August"],
    L["September"],
    L["October"],
    L["November"],
    L["December"],
}
local WEEKDAYS = { L["Sun"], L["Mon"], L["Tue"], L["Wed"], L["Thu"], L["Fri"], L["Sat"] }

function ns.Clock(t)
    if ns.settings and ns.settings.clock12 then return (date("%I:%M %p", t):gsub("^0", "")) end
    return date("%H:%M", t)
end

-- Sortable number of the calendar day, e.g. 20261223.
function ns.DayKey(t) return tonumber(date("%Y%m%d", t)) end

function ns.DayLabel(t)
    local now = time()
    if ns.DayKey(t) == ns.DayKey(now) then return L["Today"] end
    if ns.DayKey(t) == ns.DayKey(now - 86400) then return L["Yesterday"] end
    local d = date("*t", t)
    if d.year == date("*t", now).year then return L["%2$s %1$d"]:format(d.day, MONTHS[d.month]) end
    return L["%2$s %1$d, %3$d"]:format(d.day, MONTHS[d.month], d.year)
end

function ns.ListTime(t)
    local now = time()
    if ns.DayKey(t) == ns.DayKey(now) then return ns.Clock(t) end
    if now - t < 6 * 86400 then return WEEKDAYS[date("*t", t).wday] end
    return date(L["%m/%d/%y"], t)
end

function ns.Ago(t)
    local s = math.max(0, time() - t)
    if s < 60 then return L["just now"] end
    if s < 3600 then return L["%d min ago"]:format(math.floor(s / 60)) end
    if ns.DayKey(t) == ns.DayKey(time()) then return L["at %s"]:format(ns.Clock(t)) end
    if ns.DayKey(t) == ns.DayKey(time() - 86400) then return L["yesterday at %s"]:format(ns.Clock(t)) end
    return ns.DayLabel(t)
end

-- Runs fn once shortly after the last of a burst of calls.
function ns.Debounce(delay, fn)
    local token = 0
    return function()
        token = token + 1
        local mine = token
        C_Timer.After(delay, function()
            if mine == token then fn() end
        end)
    end
end
