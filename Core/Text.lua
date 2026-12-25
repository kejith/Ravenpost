-- Everything that turns chat text into something nice to read, and back into something the server accepts.
local _, ns = ...
local L = ns.L

local Text = {}
ns.Text = Text

Text.MAX_BYTES = 255

-- Emoji. `code` is what is sent, so players without the addon still read something sensible. -------------------

Text.EMOJI = {
    { "smile", ":)", ":-)", "=)" },
    { "grin", ":D", ":-D", "=D" },
    { "laugh", "xD", "XD", ":'D", ":lol:" },
    { "wink", ";)", ";-)" },
    { "tongue", ":P", ":p", ":-P", ":-p" },
    { "cool", "8)", "8-)", "B)" },
    { "love", ":love:" },
    { "kiss", ":*", ":-*" },
    { "wow", ":O", ":o", ":-O", ":-o" },
    { "neutral", ":|", ":-|" },
    { "unsure", ":/", ":-/", ":\\" },
    { "sad", ":(", ":-(", "=(" },
    { "cry", ":'(", ";(", "T_T" },
    { "angry", ">:(", ":@" },
    { "sleepy", ":zzz:", "-_-" },
    { "devil", ">:)", "}:)" },
    { "up", ":+1:", ":up:" },
    { "down", ":-1:", ":down:" },
    { "heart", "<3" },
    { "broken", "</3" },
    { "fire", ":fire:" },
    { "star", ":star:" },
    { "party", ":party:" },
    { "yes", ":yes:" },
    { "no", ":no:" },
    { "skull", ":skull:" },
    { "coin", ":gold:" },
    { "sword", ":sword:" },
    { "shield", ":shield:" },
    { "potion", ":potion:" },
    { "beer", ":beer:" },
    { "gift", ":gift:" },
    { "clover", ":luck:" },
}
Text.REACTIONS = { "up", "heart", "fire", "laugh", "wow", "sad", "yes", "no" }

local byCode, known = {}, {}
for _, entry in ipairs(Text.EMOJI) do
    known[entry[1]] = true
    for i = 2, #entry do
        byCode[entry[i]] = entry[1]
        -- The edit box and the server write a lone pipe as "||".
        byCode[(entry[i]:gsub("|", "||"))] = entry[1]
    end
end

function Text.IsEmoji(name) return known[name] == true end

function Text.EmojiTag(name, size) return ("|T%sEmoji\\%s:%d:%d|t"):format(ns.MEDIA, name, size, size) end

-- Splits into atoms that must stay whole: chat links with their color, textures, protected names, plain runs. --

local function nextEscape(s, from)
    local at = s:find("|", from, true)
    while at do
        local c = s:sub(at + 1, at + 1)
        if c == "c" then
            local e = select(2, s:find("^|c[^|]*|H.-|h.-|h|r", at))
            if e then return at, e, "link" end
        elseif c == "H" then
            local e = select(2, s:find("^|H.-|h.-|h", at))
            if e then return at, e, "link" end
        elseif c == "T" or c == "A" or c == "K" then
            local e = select(2, s:find("^|" .. c .. ".-|" .. ns.Lower(c), at))
            if e then return at, e, "tag" end
        end
        at = s:find("|", at + 2, true)
    end
end

function Text.Atoms(s)
    local out, pos = {}, 1
    while pos <= #s do
        local a, b, kind = nextEscape(s, pos)
        if not a then
            out[#out + 1] = { text = s:sub(pos) }
            break
        end
        if a > pos then out[#out + 1] = { text = s:sub(pos, a - 1) } end
        out[#out + 1] = { text = s:sub(a, b), kind = kind }
        pos = b + 1
    end
    return out
end

-- Text without colors, links and textures: for previews, search, hashes and exports. ---------------------------

function Text.Plain(s)
    s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    s = s:gsub("|H.-|h(.-)|h", "%1")
    s = s:gsub("|cn[^:|]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return s
end

-- Links ----------------------------------------------------------------------------------------------------------

local TLD = {}
for tld in ("com net org gg io de eu tv app dev me fr es it pl nl uk us ru info wiki be ch at"):gmatch("%S+") do
    TLD[tld] = true
end

local function asUrl(token)
    local lead = token:match("^[%(%[<\"']*")
    local body = token:sub(#lead + 1)
    local trail = body:match("[%)%]>\"',%.!%?;:]*$")
    -- A closing bracket that was opened inside the address belongs to it (wiki links).
    if trail:sub(1, 1) == ")" and body:find("(", 1, true) then trail = trail:sub(2) end
    body = body:sub(1, #body - #trail)
    if body:find("|", 1, true) then return end
    local ok = body:match("^[Hh][Tt][Tt][Pp][Ss]?://[%w%-_]+%.[%w%-%._]+") or body:match("^[Ww][Ww][Ww]%.[%w%-]+%.%w+")
    if not ok then
        local host = body:match("^([%w%-%.]+)/%S+$") or body:match("^([%w%-%.]+)$")
        local tld = host and host:match("%w[%w%-]*%.(%a+)$")
        ok = tld and TLD[tld]
    end
    if ok then return lead, body, trail end
end

function Text.Urls(s)
    local out = {}
    for _, atom in ipairs(Text.Atoms(s)) do
        if not atom.kind then
            for token in atom.text:gmatch("%S+") do
                local _, url = asUrl(token)
                if url then out[#out + 1] = url end
            end
        end
    end
    return out
end

function Text.ItemLinks(s)
    local out = {}
    for _, atom in ipairs(Text.Atoms(s)) do
        if atom.kind == "link" then out[#out + 1] = atom.text end
    end
    return out
end

-- Display text of a message. Second return: number of emoji when the message has nothing else. ------------------

function Text.Render(s, opts)
    local size = opts and opts.emojiSize or 16
    local color = opts and opts.linkColor or "ff64b5ef"
    local useEmoji = not (opts and opts.noEmoji)
    local out, emojiCount, other = {}, 0, false

    if useEmoji and s:find("{", 1, true) and C_ChatInfo and C_ChatInfo.ReplaceIconAndGroupExpressions then
        s = C_ChatInfo.ReplaceIconAndGroupExpressions(s) or s
    end
    for _, atom in ipairs(Text.Atoms(s)) do
        if atom.kind then
            other = true
            out[#out + 1] = atom.text
        else
            out[#out + 1] = atom.text:gsub("%S+", function(token)
                local name = useEmoji and byCode[token]
                if not name and useEmoji then
                    -- Smileys that end a sentence: "thanks:)" stays text, "thanks :)!" becomes an emoji.
                    local body, tail = token:match("^(.-)([%.,!%?]+)$")
                    if body and byCode[body] then
                        other = true
                        return Text.EmojiTag(byCode[body], size) .. tail
                    end
                end
                if name then
                    emojiCount = emojiCount + 1
                    return "\1" .. name .. "\1"
                end
                other = true
                local lead, url, trail = asUrl(token)
                if url then return ("%s|c%s|Hrpurl:%s|h%s|h|r%s"):format(lead, color, url, url, trail) end
            end)
        end
    end
    local only = not other and emojiCount > 0 and emojiCount <= 3 and emojiCount or nil
    local final = only and opts and opts.bigSize or size
    local text = table.concat(out):gsub("\1(%a+)\1", function(name) return Text.EmojiTag(name, final) end)
    return text, only
end

function Text.Preview(s, opts)
    local size = opts and opts.emojiSize or 13
    local text = Text.Render(Text.Plain(s):gsub("%s+", " "), { emojiSize = size, linkColor = "ffffffff" })
    return (text:gsub("|c%x%x%x%x%x%x%x%x|Hrpurl:.-|h(.-)|h|r", "%1"))
end

-- Splits a message into parts the server accepts. Links stay whole, words stay whole where possible. ------------

function Text.Split(s, limit)
    limit = limit or Text.MAX_BYTES
    s = ns.Trim(s:gsub("[\r\n]+", " "))
    if #s <= limit then return s == "" and {} or { s } end

    local parts, line = {}, ""
    local function flush()
        local text = ns.Trim(line)
        if text ~= "" then parts[#parts + 1] = text end
        line = ""
    end
    local function add(piece)
        if #line + #piece > limit then flush() end
        if #piece <= limit then
            if line ~= "" or not piece:match("^%s+$") then line = line .. piece end
            return
        end
        -- One word longer than a whole message: cut between characters, never inside one or inside "||".
        local i = 1
        while i <= #piece do
            local size = piece:sub(i, i + 1) == "||" and 2 or ns.CharSize(piece:byte(i))
            if #line + size > limit then flush() end
            line = line .. piece:sub(i, i + size - 1)
            i = i + size
        end
    end
    for _, atom in ipairs(Text.Atoms(s)) do
        if atom.kind then
            add(atom.text)
        else
            for space, word in atom.text:gmatch("(%s*)(%S*)") do
                if space ~= "" then add(space) end
                if word ~= "" then add(word) end
            end
        end
    end
    flush()
    return parts
end

-- Short stable fingerprint of a message, the same on both ends of a conversation. -------------------------------

function Text.Hash(s)
    local h = 5381
    for i = 1, #s do
        h = (h * 33 + s:byte(i)) % 2147483647
    end
    return ("%x"):format(h)
end

-- Export ----------------------------------------------------------------------------------------------------------

function Text.Export(chat, messages, format)
    local out, day = {}, nil
    for _, m in ipairs(messages) do
        local key = ns.DayKey(m.t)
        if key ~= day then
            day = key
            local label = ns.DayLabel(m.t)
            if format == "bbcode" then
                out[#out + 1] = ("[b]%s[/b]"):format(label)
            else
                out[#out + 1] = ("--- %s ---"):format(label)
            end
        end
        local text = Text.Plain(m.x):gsub("||", "|")
        local who = m.k == "sys" and "*" or m.o and (m.s or ns.PlayerName()) or m.s or chat.name
        if format == "bbcode" then
            for _, url in ipairs(Text.Urls(m.x)) do
                local at, to = text:find(url, 1, true)
                if at and url:match("^[Hh][Tt][Tt][Pp]") then
                    text = text:sub(1, at - 1) .. "[url]" .. url .. "[/url]" .. text:sub(to + 1)
                end
            end
            out[#out + 1] = ("[%s] [b]%s[/b]: %s"):format(ns.Clock(m.t), who, text)
        else
            out[#out + 1] = ("[%s] %s: %s"):format(ns.Clock(m.t), who, text)
        end
    end
    if #out == 0 then return L["No messages"] end
    return table.concat(out, "\n")
end
