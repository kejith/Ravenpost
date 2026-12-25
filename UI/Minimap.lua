-- Minimap button with the number of unread messages.
local _, ns = ...
local L = ns.L
local W = ns.W

local button

local function place()
    local angle = math.rad(ns.settings.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 8
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function drag()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = Minimap:GetCenter()
    local dx, dy = x / scale - cx, y / scale - cy
    if dx == 0 and dy == 0 then return end
    local angle = math.deg(math.acos(dx / math.sqrt(dx * dx + dy * dy)))
    ns.settings.minimapAngle = math.floor((dy < 0 and 360 - angle or angle) + 0.5)
    place()
end

local function refresh()
    if not button then return end
    button:SetShown(not ns.settings.minimapHide)
    local loud = ns.Store.Unread("all")
    button.badge:Set(loud)
    button.icon:SetAlpha(ns.settings.dnd and 0.45 or 1)
end

function ns.TooltipLines(tip)
    tip:AddLine("Ravenpost", 1, 1, 1)
    local shown = 0
    for _, chat in ipairs(ns.Store.List("unread")) do
        if shown < 6 then
            shown = shown + 1
            tip:AddDoubleLine(chat.name, tostring(chat.unread), 0.85, 0.85, 0.9, 0.62, 0.53, 0.91)
        end
    end
    if shown == 0 then tip:AddLine(L["All caught up"], 0.6, 0.62, 0.7) end
    tip:AddLine(L["Click: open. Right click: do not disturb."], 0.6, 0.62, 0.7)
end

function ns.CreateMinimapButton()
    if button or not Minimap then return end
    button = CreateFrame("Button", "RavenpostMinimapButton", Minimap)
    ns.minimapButton = button
    button:SetSize(30, 30)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local ring = W.Image(button, "Circle", "line", "BACKGROUND")
    ring:SetAllPoints()
    local disc = W.Image(button, "Circle", "button", "BORDER")
    disc:SetPoint("TOPLEFT", 2, -2)
    disc:SetPoint("BOTTOMRIGHT", -2, 2)
    button.icon = W.Icon(button, "Mark", 19, "onAccent")
    button.icon:SetPoint("CENTER", 0, -1)
    button.badge = W.Badge(button)
    button.badge:SetScale(0.8)
    button.badge:SetPoint("CENTER", button, "TOPRIGHT", -2, -4)
    ns.Theme.Paint(button.badge.bg, "danger")
    button:SetScript("OnClick", function(_, which)
        if which == "RightButton" then
            ns.Store.Set("dnd", not ns.settings.dnd)
        else
            ns.UI.Toggle()
        end
    end)
    button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", drag) end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        ns.TooltipLines(GameTooltip)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
    refresh()
end

ns.Listen("CHATS", refresh)
ns.Listen("SETTING", refresh)
