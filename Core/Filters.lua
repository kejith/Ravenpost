-- Rules on incoming messages: "block" drops them, "mute" files them without a notification.
local _, ns = ...

local Filters = {}
ns.Filters = Filters

-- rule = { text, by = "text" | "sender" | "pattern", action = "block" | "mute", off = true | nil }

function Filters.Valid(rule)
    if ns.Trim(rule.text) == "" then return false end
    if rule.by ~= "pattern" then return true end
    return (pcall(string.find, "", rule.text))
end

function Filters.Match(rule, sender, text)
    if rule.off or not Filters.Valid(rule) then return false end
    if rule.by == "sender" then return ns.Lower(sender):find(ns.Lower(rule.text), 1, true) ~= nil end
    local plain = ns.Text.Plain(text)
    if rule.by == "pattern" then
        local ok, hit = pcall(string.find, plain, rule.text)
        return ok and hit ~= nil
    end
    return ns.Lower(plain):find(ns.Lower(rule.text), 1, true) ~= nil
end

function Filters.Check(sender, text)
    local result
    for _, rule in ipairs(ns.db.filters) do
        if Filters.Match(rule, sender or "", text) then
            if rule.action == "block" then return "block" end
            result = "mute"
        end
    end
    return result
end

function Filters.Add(rule)
    table.insert(ns.db.filters, rule)
    ns.Fire("FILTERS")
end

function Filters.Remove(index)
    table.remove(ns.db.filters, index)
    ns.Fire("FILTERS")
end
