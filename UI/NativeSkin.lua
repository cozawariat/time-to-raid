local _, TTR = ...
local NativeSkin = {}
TTR.NativeSkin = NativeSkin
local Theme = TTR.Theme
local tabTopInset = 4
local selectedLabelInset, unselectedLabelInset = 7, 9

local function template(owner, kind, name, levelOffset)
    local ok, frame = pcall(CreateFrame, kind, nil, owner, name)
    if not ok then return end
    frame:SetAllPoints(owner)
    -- Input and button backgrounds stay above the control's parent artwork at offset zero.
    frame:SetFrameLevel(math.max(0, owner:GetFrameLevel() + (levelOffset or -1)))
    return frame
end

function NativeSkin.PortraitSize()
    return UIParent:GetEffectiveScale() > 1 and 74 or 56
end

function NativeSkin.LayoutPortrait(chrome)
    if not chrome or not chrome.SetPortraitTextureSizeAndOffset then return end
    -- Match the portrait opening in the standard and high-density frame art.
    local size = NativeSkin.PortraitSize()
    chrome:SetPortraitTextureSizeAndOffset(size, -3, size == 74 and 4 or 7)
end

function NativeSkin.ResizeButton(parent, onClick)
    local button = CreateFrame("Button", nil, parent)
    local getAtlas = C_Texture and C_Texture.GetAtlasInfo
    local useAtlas = getAtlas and button.SetNormalAtlas and button.SetPushedAtlas and button.SetHighlightAtlas and
        getAtlas("RedButton-Expand") and getAtlas("RedButton-Expand-Pressed") and
        getAtlas("RedButton-Condense") and getAtlas("RedButton-Condense-Pressed") and getAtlas("RedButton-Highlight")
    local size = useAtlas and 24 or 32
    button:SetSize(size, size)
    button:SetScript("OnClick", onClick)
    local textureBase = "Interface\\Buttons\\UI-Panel-"
    if useAtlas then
        button:SetHighlightAtlas("RedButton-Highlight", "ADD")
    else
        button:SetHighlightTexture(textureBase .. "MinimizeButton-Highlight", "ADD")
    end

    function button:SetCompact(compact)
        if useAtlas then
            local atlas = compact and "RedButton-Expand" or "RedButton-Condense"
            self:SetNormalAtlas(atlas)
            self:SetPushedAtlas(atlas .. "-Pressed")
        else
            local texture = textureBase .. (compact and "BiggerButton" or "SmallerButton")
            self:SetNormalTexture(texture .. "-Up")
            self:SetPushedTexture(texture .. "-Down")
        end
    end

    return button
end

function NativeSkin.Chrome(owner)
    if owner.nativeChrome ~= nil then return owner.nativeChrome or nil end
    local chrome = template(owner, "Frame", "ButtonFrameTemplate")
    if not (chrome and chrome.SetTitle and chrome.CloseButton) then
        if chrome then chrome:Hide() end
        owner.nativeChrome = false
        return
    end

    chrome:EnableMouse(false)
    chrome:SetFrameLevel(owner:GetFrameLevel())
    chrome:SetTitle("Time to Raid")
    local titleContainer = chrome.TitleContainer
    local title = titleContainer and titleContainer.TitleText or chrome.TitleText
    if title then
        local font, _, flags = title:GetFont()
        if font then title:SetFont(font, 18, flags or "") end
        if titleContainer then
            title:ClearAllPoints()
            title:SetSize(280, 24)
            title:SetPoint("CENTER", titleContainer, "CENTER")
            title:SetJustifyH("CENTER")
            title:SetJustifyV("MIDDLE")
        end
    end
    if chrome.Bg then chrome.Bg:SetVertexColor(0.68, 0.62, 0.55) end
    if chrome.SetPortraitToAsset then
        local container = chrome.PortraitContainer
        if container and container.CircleMask then
            local portrait = container.portrait
            portrait:SetColorTexture(0, 0, 0, 1)
            local logo = container:CreateTexture(nil, "OVERLAY", nil, 1)
            logo:SetPoint("TOPLEFT", portrait, "TOPLEFT", 9, -9)
            logo:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", -9, 9)
            logo:SetTexture(Theme.Media .. "BrandMark.tga")
            logo:AddMaskTexture(container.CircleMask)
        else
            chrome:SetPortraitToAsset(Theme.Media .. "BrandMark.tga")
        end
        NativeSkin.LayoutPortrait(chrome)
    end
    if chrome.Inset and chrome.Inset.Bg then chrome.Inset.Bg:SetVertexColor(0.62, 0.55, 0.48) end
    chrome.CloseButton:SetScript("OnClick", function() owner:Hide() end)
    owner.nativeChrome = chrome
    return chrome
end

local function panel(owner)
    local result = template(owner, "Frame", "InsetFrameTemplate")
    if result then
        result:EnableMouse(false)
        if result.Bg then result.Bg:SetVertexColor(0.66, 0.60, 0.51) end
    end
    return result
end

local function input(owner)
    local result = template(owner, "EditBox", "InputBoxTemplate", 0)
    if result then
        result:SetAutoFocus(false)
        result:EnableMouse(false)
        if owner.beveled then
            local glow = owner:CreateTexture(nil, "HIGHLIGHT")
            glow:SetAllPoints(owner)
            glow:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
            glow:SetAlpha(0.4)
            result.inputHighlight = glow
        end
    end
    return result
end

local function button(owner)
    local quiet = owner.skinStyle == "quiet" and owner.nativeKind ~= "panelButton"
    local name = quiet and "UIMenuButtonStretchTemplate" or "UIPanelButtonTemplate"
    local result = template(owner, "Button", name, 0)
    if result then result:EnableMouse(false) end
    return result
end

local function tab(owner)
    if not (PanelTemplates_SelectTab and PanelTemplates_DeselectTab and PanelTemplates_SetDisabledTabState) then return end
    local result = template(owner, "Button", "PanelTopTabButtonTemplate")
    if result then
        result:ClearAllPoints()
        result:SetPoint("TOPLEFT", owner, "TOPLEFT", 3, 0)
        result:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -7, 0)
        result:EnableMouse(false)
        for _, piece in ipairs({ result.Middle, result.MiddleActive, result.MiddleHighlight }) do
            piece:SetHorizTile(false)
        end
    end
    return result
end

local function dropdown(owner)
    local result = template(owner, "DropdownButton", "WowStyle1DropdownTemplate")
    if not (result and result.SetupMenu and result.OverrideText) then
        if result then result:Hide() end
        return
    end
    result:SetFrameLevel(owner:GetFrameLevel() + 1)
    result:SetupMenu(function(_, menu)
        for _, option in ipairs(owner.options) do
            menu:CreateRadio(option[2], function(value) return owner.value == value end, function(value)
                owner:SetValue(value)
                if owner.onChange then owner.onChange(value) end
            end, option[1])
        end
    end)
    if owner.tooltipText then TTR.W.Tooltip(result, owner.tooltipText) end
    return result
end

local function checkbox(owner)
    local result = template(owner, "CheckButton", "UICheckButtonTemplate")
    if result and result.SetChecked then
        result:EnableMouse(false)
        return result
    end
    if result then result:Hide() end
end

local builders = { window = NativeSkin.Chrome, panel = panel, input = input, button = button, panelButton = button,
    tab = tab, dropdown = dropdown, checkbox = checkbox }

local function highlight(visual, owner)
    if owner:IsEnabled() and owner.hover then visual:LockHighlight()
    else visual:UnlockHighlight() end
end

local function buttonState(visual, owner)
    local enabled = owner:IsEnabled()
    visual:SetEnabled(enabled)
    local pressed = enabled and owner.pressed == true
    local script = visual:GetScript(pressed and "OnMouseDown" or "OnMouseUp")
    if script then script(visual, "LeftButton") end
    highlight(visual, owner)
end

function NativeSkin.Paint(owner)
    local kind = owner.nativeKind
    if not Theme.Palette().native then
        if owner.nativeVisual then
            owner.nativeVisual:Hide()
            if kind == "tab" and owner.nativePainted then
                owner.label:ClearAllPoints()
                owner.label:SetPoint("CENTER", owner)
            elseif kind == "dropdown" then
                owner.label:Show()
                owner.arrow:Show()
            elseif owner.nativeVisual.inputHighlight then
                owner.nativeVisual.inputHighlight:Hide()
            end
        end
        return false
    end
    if kind == "header" then return owner.nativeFrameless == true end
    if not kind then return false end
    if kind == "tab" and not owner.label then return false end
    if owner.nativeVisual == nil then owner.nativeVisual = builders[kind](owner) or false end
    local visual = owner.nativeVisual
    if not visual then return false end
    visual:Show()
    if kind == "button" or kind == "panelButton" then
        buttonState(visual, owner)
    elseif kind == "tab" then
        local height = owner:GetHeight() - tabTopInset
        if not owner.nativePainted or visual.MiddleActive:GetHeight() ~= height then
            -- Fit both Blizzard tab states when switching between layouts.
            for _, piece in ipairs(visual.TabTextures) do piece:SetHeight(height) end
        end
        if owner.active then PanelTemplates_SelectTab(visual)
        elseif owner:IsEnabled() then PanelTemplates_DeselectTab(visual)
        else PanelTemplates_SetDisabledTabState(visual) end
        -- The selected atlas has a taller visible face.
        local labelInset = owner.active and selectedLabelInset or unselectedLabelInset
        owner.label:ClearAllPoints()
        owner.label:SetPoint("CENTER", visual, "BOTTOM", 2, height / 2 - labelInset)
        highlight(visual, owner)
    elseif kind == "dropdown" then
        owner.label:Hide()
        owner.arrow:Hide()
        visual:SetEnabled(owner:IsEnabled())
        visual:OverrideText(owner.label:GetText())
    elseif kind == "checkbox" then
        visual:SetChecked(owner.checked == true)
    elseif visual.inputHighlight then
        visual.inputHighlight:SetShown(owner:IsEnabled())
    end
    return true
end
