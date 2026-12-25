-- The art of the game's own windows, for the theme that wants to look like one of them. Nothing here is shipped with the
-- addon: the pieces are named, and the client draws what it has for them.
local _, ns = ...
local Theme = ns.Theme

local Skin = {}
ns.Skin = Skin

function Skin.On() return Theme.Get("native") == true end

local bound = {}

-- Runs now and after every change of the theme, once all colors are painted.
function Skin.Bind(fn)
    bound[#bound + 1] = fn
    fn(Skin.On())
end

function Skin.Refresh()
    local on = Skin.On()
    for _, fn in ipairs(bound) do
        fn(on)
    end
end

-- Frames around a surface -------------------------------------------------------------------------------------------------

-- How far the art reaches out of the frame it belongs to (left, right, top, bottom), so that its inner edge meets the content.
local BORDERS = {
    window = { layout = "ButtonFrameTemplateNoPortrait", 10, 6, 0, 5 },
    dialog = { layout = "Dialog", 20, 20, 20, 20 },
    toast = { layout = "TooltipDefaultLayout", 2, 2, 2, 2 },
    menu = { atlas = "common-dropdown-bg", 8, 8, 5, 12 },
}

function Skin.Border(parent, kind)
    local def = BORDERS[kind]
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", -def[1], def[3])
    f:SetPoint("BOTTOMRIGHT", def[2], -def[4])
    f:SetFrameLevel(parent:GetFrameLevel())
    if def.atlas then
        -- Twice, because the art is translucent and the text of a conversation below it would shine through.
        for sub = 0, 1 do
            local tex = f:CreateTexture(nil, "BACKGROUND", nil, sub)
            tex:SetAllPoints()
            tex:SetAtlas(def.atlas)
        end
    else
        NineSliceUtil.ApplyLayoutByName(f, def.layout)
        -- The surface keeps the color of the theme.
        if f.Center then f.Center:Hide() end
    end
    return f
end

-- Buttons and fields ------------------------------------------------------------------------------------------------------

-- Left end, stretched middle and right end across a frame.
local function threeSlice(parent, cap, layer)
    local left, middle, right =
        parent:CreateTexture(nil, layer), parent:CreateTexture(nil, layer), parent:CreateTexture(nil, layer)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(cap)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(cap)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    local art = { left, middle, right }
    function art:SetShown(on)
        for _, tex in ipairs(self) do
            tex:SetShown(on)
        end
    end
    return art
end

local RED = "Interface\\Buttons\\UI-Panel-Button-"
local RED_COORDS = { { 0, 0.09375 }, { 0.09375, 0.53125 }, { 0.53125, 0.625 } }

-- The red button of the game's windows.
function Skin.RedButton(button, cap)
    local art = threeSlice(button, cap or 12, "BACKGROUND")
    for i, tex in ipairs(art) do
        tex:SetTexture(RED .. "Up")
        tex:SetTexCoord(RED_COORDS[i][1], RED_COORDS[i][2], 0, 0.6875)
    end
    local light = button:CreateTexture(nil, "HIGHLIGHT")
    light:SetAllPoints()
    light:SetTexture(RED .. "Highlight")
    light:SetTexCoord(0, 0.625, 0, 0.6875)
    light:SetBlendMode("ADD")
    art[4] = light
    local function state(name)
        for i = 1, 3 do
            art[i]:SetTexture(RED .. name)
        end
    end
    button:HookScript("OnMouseDown", function() state("Down") end)
    button:HookScript("OnMouseUp", function() state("Up") end)
    button:HookScript("OnHide", function() state("Up") end)
    return art
end

function Skin.Field(frame)
    local art = threeSlice(frame, 8, "BACKGROUND")
    for i, part in ipairs({ "left", "middle", "right" }) do
        art[i]:SetAtlas("common-search-border-" .. part)
    end
    return art
end

-- One picture in the middle of a frame.
function Skin.Picture(parent, atlas, width, height, layer)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetPoint("CENTER")
    tex:SetSize(width, height)
    tex:SetAtlas(atlas)
    return tex
end

-- Square buttons of a title bar, such as "RedButton-Exit".
function Skin.TitleButton(button, atlas)
    local tex = Skin.Picture(button, atlas, 28, 28, "ARTWORK")
    local light = Skin.Picture(button, "RedButton-Highlight", 28, 28, "HIGHLIGHT")
    light:SetBlendMode("ADD")
    button:HookScript("OnMouseDown", function() tex:SetAtlas(atlas .. "-Pressed") end)
    button:HookScript("OnMouseUp", function() tex:SetAtlas(atlas) end)
    button:HookScript("OnHide", function() tex:SetAtlas(atlas) end)
    return {
        SetShown = function(_, on)
            tex:SetShown(on)
            light:SetShown(on)
        end,
    }
end

-- Gray square with a bronze edge. The picture has a wide shadow around the button.
function Skin.Square(button, size)
    local tex = Skin.Picture(button, "common-dropdown-c-button", size * 1.6, size * 1.6)
    function tex:Light(on) self:SetAtlas(on and "common-dropdown-c-button-hover-1" or "common-dropdown-c-button") end
    return tex
end

-- Settings controls -------------------------------------------------------------------------------------------------------

function Skin.Check(button)
    local box = Skin.Picture(button, "checkbox-minimal", 22, 21)
    local mark = Skin.Picture(button, "checkmark-minimal", 22, 21, "ARTWORK")
    return box, mark
end

function Skin.SliderTrack(slider)
    local left, right = slider:CreateTexture(nil, "BACKGROUND"), slider:CreateTexture(nil, "BACKGROUND")
    local middle = slider:CreateTexture(nil, "BACKGROUND")
    left:SetPoint("LEFT")
    left:SetAtlas("Minimal_SliderBar_Left", true)
    right:SetPoint("RIGHT")
    right:SetAtlas("Minimal_SliderBar_Right", true)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    middle:SetAtlas("_Minimal_SliderBar_Middle")
    return {
        SetShown = function(_, on)
            for _, tex in ipairs({ left, middle, right }) do
                tex:SetShown(on)
            end
        end,
    }
end

function Skin.ScrollThumb(bar)
    local top, middle, bottom =
        bar:CreateTexture(nil, "OVERLAY"), bar:CreateTexture(nil, "OVERLAY"), bar:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOP")
    top:SetAtlas("minimal-scrollbar-small-thumb-top", true)
    bottom:SetPoint("BOTTOM")
    bottom:SetAtlas("minimal-scrollbar-small-thumb-bottom", true)
    middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
    middle:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
    middle:SetAtlas("minimal-scrollbar-small-thumb-middle")
    return {
        SetShown = function(_, on)
            for _, tex in ipairs({ top, middle, bottom }) do
                tex:SetShown(on)
            end
        end,
    }
end
