-- Popup above the input: emoji and quick replies.
local _, ns = ...
local L = ns.L
local W, Theme, Text = ns.W, ns.Theme, ns.Text

local Picker = {}
ns.Emoji = Picker

local COLUMNS, CELL = 8, 27
local frame

local function build()
    frame = CreateFrame("Frame", "RavenpostEmoji", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    W.Panel(frame, "menu", "menu")
    table.insert(UISpecialFrames, "RavenpostEmoji")

    frame.grid = CreateFrame("Frame", nil, frame)
    frame.grid:SetPoint("TOPLEFT", 7, -32)
    for i, entry in ipairs(Text.EMOJI) do
        local b = CreateFrame("Button", nil, frame.grid)
        b:SetSize(CELL, CELL)
        b:SetPoint("TOPLEFT", (i - 1) % COLUMNS * CELL, -math.floor((i - 1) / COLUMNS) * CELL)
        b.hover = W.Fill(b, "hover")
        b.hover:SetAllPoints()
        b.hover:Hide()
        b.tex = W.Image(b, "Emoji\\" .. entry[1])
        b.tex:SetPoint("CENTER")
        b.tex:SetSize(18, 18)
        b:SetScript("OnEnter", function(self)
            self.hover:Show()
            W.ShowTip(self, entry[2])
        end)
        b:SetScript("OnLeave", function(self)
            self.hover:Hide()
            GameTooltip:Hide()
        end)
        b:SetScript("OnClick", function()
            local edit = frame.pane.composer.edit
            local before = edit:GetText():sub(1, edit:GetCursorPosition())
            frame.pane:Insert((before == "" or before:find("%s$")) and entry[2] .. " " or " " .. entry[2] .. " ")
            if not IsShiftKeyDown() then frame:Hide() end
        end)
    end
    frame.gridRows = math.ceil(#Text.EMOJI / COLUMNS)

    frame.list = CreateFrame("Frame", nil, frame)
    frame.list:SetPoint("TOPLEFT", 1, -32)
    frame.list:SetPoint("TOPRIGHT", -1, -32)
    frame.list.rows = {}
    frame.list.edit = W.IconButton(frame, "Edit", 20, L["Edit quick replies"], function()
        frame:Hide()
        ns.UI.OpenSettings("quick")
    end)
    frame.list.edit:SetPoint("TOPRIGHT", -6, -6)

    frame.tab = "emoji"
    frame.tabs = W.Choice(
        frame,
        { { "emoji", L["Emoji"] }, { "quick", L["Quick replies"] } },
        function() return frame.tab end,
        function(tab)
            frame.tab = tab
            Picker.Refresh()
        end
    )
    frame.tabs:SetPoint("TOPLEFT", 6, -6)
    frame:Hide()
end

function Picker.Refresh()
    local quick = frame.tab == "quick"
    local width = COLUMNS * CELL + 14
    frame.grid:SetShown(not quick)
    frame.list:SetShown(quick)
    frame.list.edit:SetShown(quick)
    if not quick then
        frame.grid:SetSize(COLUMNS * CELL, frame.gridRows * CELL)
        frame:SetSize(width, frame.gridRows * CELL + 39)
        return
    end
    for _, row in ipairs(frame.list.rows) do
        row:Hide()
    end
    for i, text in ipairs(ns.db.quick) do
        local row = frame.list.rows[i]
        if not row then
            row = CreateFrame("Button", nil, frame.list)
            row:SetHeight(21)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 21)
            row:SetPoint("TOPRIGHT", 0, -(i - 1) * 21)
            row.hover = W.Fill(row, "hover")
            row.hover:SetAllPoints()
            row.hover:Hide()
            row.label = W.Text(row, "label", "text")
            row.label:SetPoint("LEFT", 8, 0)
            row.label:SetPoint("RIGHT", -8, 0)
            row:SetScript("OnEnter", function(self) self.hover:Show() end)
            row:SetScript("OnLeave", function(self) self.hover:Hide() end)
            row:SetScript("OnClick", function(self)
                frame:Hide()
                frame.pane:Insert(self.text)
            end)
            frame.list.rows[i] = row
        end
        row.text = text
        row.label:SetText(Text.Preview(text))
        row:Show()
    end
    frame.list:SetHeight(#ns.db.quick * 21)
    frame:SetSize(width, math.max(60, #ns.db.quick * 21 + 36))
end

function Picker.Toggle(pane, anchor)
    if not frame then build() end
    if frame:IsShown() and frame.pane == pane then
        frame:Hide()
        return
    end
    frame.pane = pane
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 7)
    frame:SetScale(ns.settings.scale)
    Picker.Refresh()
    frame.tabs:Refresh()
    frame:Show()
    frame:Raise()
    return frame
end

function Picker.Hide()
    if frame then frame:Hide() end
end
