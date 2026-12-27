-- Previews of incoming messages in a screen corner, with an answer field right inside.
local _, ns = ...
local L = ns.L
local W, Theme, Text = ns.W, ns.Theme, ns.Text

local Toast = { active = {}, free = {} }
ns.Toast = Toast

local WIDTH, HEIGHT, MAX = 240, 44, 4

local function layout()
    local corner = ns.settings.toastCorner
    local top = corner:find("TOP") ~= nil
    local left = corner:find("LEFT") ~= nil
    -- Below the minimap on the top right, above the bars at the bottom.
    local y = top and (left and -80 or -230) or 190
    for _, t in ipairs(Toast.active) do
        t:ClearAllPoints()
        t:SetPoint(corner, UIParent, corner, left and 18 or -18, y)
        y = y + (t:GetHeight() + 6) * (top and -1 or 1)
    end
end

local function close(t)
    for i, other in ipairs(Toast.active) do
        if other == t then
            table.remove(Toast.active, i)
            Toast.free[#Toast.free + 1] = t
            break
        end
    end
    t.chat = nil
    t.edit:SetText("")
    t.edit:ClearFocus()
    t:Hide()
    layout()
end
Toast.Close = close

local function answer(t, on)
    t.field:SetShown(on)
    t.reply:SetShown(not on)
    t:SetHeight(on and HEIGHT + 29 or HEIGHT)
    if on then t.edit:SetFocus() end
    layout()
end

-- Somebody is writing an answer here: such a toast is not taken away from them.
local function writing(t) return t.edit:HasFocus() or t.edit:GetText() ~= "" end

local function makeRoom()
    for _, t in ipairs(Toast.active) do
        if not writing(t) then return close(t) end
    end
    close(Toast.active[1])
end

local function create()
    local t = CreateFrame("Button", nil, UIParent)
    t:SetFrameStrata("DIALOG")
    t:SetSize(WIDTH, HEIGHT)
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    W.Panel(t, "menu", "toast")
    t.name = W.Text(t, "strong", "text")
    t.name:SetPoint("TOPLEFT", 9, -7)
    t.name:SetPoint("TOPRIGHT", -28, -7)
    t.text = W.Text(t, "label", "muted")
    t.text:SetPoint("TOPLEFT", 9, -24)
    t.text:SetPoint("TOPRIGHT", -28, -24)
    t.x = W.IconButton(t, "Close", 16, nil, function() close(t) end)
    t.x:SetPoint("TOPRIGHT", -5, -5)
    t.reply = W.IconButton(t, "Reply", 18, L["Reply here"], function() answer(t, true) end)
    t.reply:SetPoint("TOPRIGHT", -4, -22)
    t.field = W.Field(t, L["Message"])
    t.field:SetPoint("BOTTOMLEFT", 8, 7)
    t.field:SetPoint("BOTTOMRIGHT", -8, 7)
    t.edit = t.field.edit
    t.field.OnEnter = function(text)
        if ns.Pane.RefuseCommand(t.edit, text) then return end
        local ok, why = ns.Engine.Send(t.chat, text)
        if ok then
            close(t)
        elseif why then
            ns.Print(why)
        end
    end
    t.field.OnEscape = function() answer(t, false) end
    t:SetScript("OnClick", function(_, button)
        local chat = t.chat
        close(t)
        if button == "LeftButton" then ns.UI.OpenWindow(chat, true) end
    end)
    t:SetScript("OnUpdate", function(_, elapsed)
        if t:IsMouseOver() or writing(t) then
            t.left = math.max(t.left, 2)
            t:SetAlpha(1)
            return
        end
        t.left = t.left - elapsed
        t:SetAlpha(math.max(0, math.min(1, t.left / 0.4)))
        if t.left <= 0 then close(t) end
    end)
    return t
end

function Toast.Show(chat, title, text)
    local t
    for _, other in ipairs(Toast.active) do
        if other.chat == chat then t = other end
    end
    if not t then
        if #Toast.active >= MAX then makeRoom() end
        t = table.remove(Toast.free) or create()
        table.insert(Toast.active, t)
        answer(t, false)
    end
    t.chat, t.left = chat, ns.settings.toastSeconds
    local classFile, level
    if title == chat.name then
        classFile, level = ns.Players.Who(chat)
    end
    t.name:SetText(Theme.WithLevel(title, level))
    Theme.PaintName(t.name, classFile)
    t.text:SetText(text)
    t:SetScale(ns.settings.scale)
    t:SetAlpha(1)
    t:Show()
    layout()
    return t
end

ns.Listen("TOAST", function(chat, m)
    local sender = ns.Store.IsGroup(chat) and Theme.Named(m.s or "?", m.c) .. ": " or ""
    Toast.Show(chat, chat.name, sender .. Text.Preview(m.x))
end)

ns.Listen("TOAST_SUMMARY", function(chat, count, chats)
    if count == 1 then
        Toast.Show(chat, chat.name, Text.Preview(chat.messages[#chat.messages].x))
    elseif chats == 1 then
        Toast.Show(chat, chat.name, L["%d new messages"]:format(count))
    else
        Toast.Show(chat, L["While you were fighting"], L["%d new messages in %d chats"]:format(count, chats))
    end
end)

-- Reading a chat elsewhere takes its toast away.
ns.Listen("READ", function(chat)
    for _, t in ipairs(Toast.active) do
        if t.chat == chat and not writing(t) then return close(t) end
    end
end)
