local _, TTR = ...
local Theme, Skin = TTR.Theme, TTR.Skin
local W = {}
TTR.W = W

function W.At(frame, parent, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    return frame
end

local function labelColor(text)
    local button = text.control
    if button and not button:IsEnabled() then return "muted" end
    return text.tint
end

function W.Paint(frame)
    local fill = frame.fill or "panel"
    local edge = frame.edge or "line"
    local hover = frame.hover and frame.IsEnabled and frame:IsEnabled()
    if hover and not frame.beveled and frame.skinStyle ~= "day" then fill = "hover" end
    if hover and frame.hoverEdge then edge = frame.hoverEdge end
    Skin.Paint(frame, fill, edge)
    if frame.label then frame.label:SetTextColor(Theme.RGB(labelColor(frame.label))) end
    if frame.underline then frame.underline:SetShown(frame.active and not frame.nativePainted or false) end
end

function W.Surface(frame, fill, style, edge)
    frame.fill, frame.edge = fill, edge
    Skin.Create(frame, style)
    Theme.Bind(frame, W.Paint)
    return frame
end

function W.Panel(parent, width, height, fill, style, edge)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, height)
    if style == "card" or style == "table" then frame.nativeKind = "panel" end
    return W.Surface(frame, fill, style, edge)
end

local function applyFont(object)
    local size = object.fontSize
    local ok, loaded = pcall(object.SetFont, object, Theme.Font(object.weight), size, "")
    if ok and loaded ~= false then return end

    local fallback, _, flags = GameFontNormal:GetFont()
    if fallback then object:SetFont(fallback, size, flags or "") end
end

function W.Text(parent, caption, size, color, width, weight)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text.tint, text.fontSize, text.weight = color or "text", size or 13, weight
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    if width then text:SetWidth(width) end
    Theme.Bind(text, function(object)
        applyFont(object)
        object:SetTextColor(Theme.RGB(labelColor(object)))
    end)
    text:SetText(caption or "")
    return text
end

function W.Caption(parent, text, x, y, size, color, width, weight)
    return W.At(W.Text(parent, text, size, color, width, weight), parent, x, y)
end

function W.Color(text, color)
    text.tint = color
    text:SetTextColor(Theme.RGB(labelColor(text)))
end

function W.Line(parent, x, y, width, height, color, layer)
    local line = parent:CreateTexture(nil, layer or "ARTWORK")
    line:SetSize(width, height)
    W.At(line, parent, x, y)
    Theme.Bind(line, function(object) object:SetColorTexture(Theme.RGB(color or "line")) end)
    return line
end

function W.Dot(parent, x, y, diameter, color)
    local dot = parent:CreateTexture(nil, "ARTWORK")
    dot:SetSize(diameter, diameter)
    dot:SetTexture(Theme.Media .. "Round.tga")
    W.At(dot, parent, x, y)
    Theme.Bind(dot, function(object) object:SetVertexColor(Theme.RGB(object.tint or color)) end)
    return dot
end

function W.Button(parent, width, height, label, action, primary, style, labelSize, nativeKind)
    local frame = CreateFrame("Button", nil, parent)
    frame:SetSize(width, height)
    style = style or "button"
    if nativeKind ~= nil then frame.nativeKind = nativeKind
    elseif (style == "button" or style == "quiet") and width >= 45 then frame.nativeKind = "button" end
    frame.beveled = style ~= "flat" and style ~= "day"
    local fill = primary and "primary" or style == "quiet" and "shell" or "button"
    W.Surface(frame, fill, style, primary and "primaryEdge" or "buttonEdge")
    frame.label = W.Text(frame, label, labelSize or 12, primary and "accentText" or "text", nil, "semibold")
    frame.label.control = frame
    frame.label:SetPoint("CENTER")
    frame:SetScript("OnClick", action)
    frame:SetScript("OnEnter", function(self) self.hover = true; W.Paint(self) end)
    frame:SetScript("OnLeave", function(self) self.hover, self.pressed = false, false; W.Paint(self) end)
    frame:SetScript("OnMouseDown", function(self) self.pressed = true; W.Paint(self) end)
    frame:SetScript("OnMouseUp", function(self) self.pressed = false; W.Paint(self) end)
    frame:SetScript("OnEnable", W.Paint)
    frame:SetScript("OnDisable", W.Paint)
    W.Paint(frame)
    return frame
end

function W.Icon(parent, name, size, tint)
    local icon = parent:CreateTexture(nil, "OVERLAY")
    icon:SetSize(size, size)
    icon:SetTexture(Theme.Media .. name .. ".tga")
    Theme.Bind(icon, function(object) object:SetVertexColor(Theme.RGB(tint or "text")) end)
    return icon
end

function W.Tooltip(frame, title)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(type(title) == "function" and title() or title)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
    frame:HookScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
end

function W.IconButton(parent, width, height, icon, action, tooltip, style, tint)
    local button = W.Button(parent, width, height, "", action, false, style)
    button.icon = W.Icon(button, icon, 13, tint)
    button.icon:SetPoint("CENTER")
    if tooltip then W.Tooltip(button, tooltip) end
    return button
end

function W.CheckButton(parent, width, label, action, height)
    height = height or 34
    local button = W.Button(parent, width, height, label, action, false, "button", nil, false)
    button.fill, button.edge = "card", "line"
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", button, "LEFT", 34, 0)
    button.check = W.At(W.Panel(button, 16, 16, "field", "check", "fieldEdge"), button, 10, (height - 16) / 2)
    button.check.nativeKind = "checkbox"
    button.check:EnableMouse(false)
    button.tick = W.Icon(button.check, "Check", 13, "accentText")
    button.tick:SetPoint("CENTER")

    function button:SetChecked(checked)
        local check = self.check
        check.checked = checked
        check.fill = checked and "accent" or "field"
        check.edge = checked and "accent" or "fieldEdge"
        W.Paint(check)
        self.tick:SetShown(checked and not check.nativePainted)
    end

    W.Paint(button)
    button:SetChecked(false)
    return button
end

function W.Choices(parent, options, width, height, gap, onChange)
    local group = CreateFrame("Frame", nil, parent)
    group:SetSize(#options * (width + gap) - gap, height)
    group.buttons = {}
    group.enabled = true
    function group:SetValue(value)
        self.value = value
        for index, button in ipairs(self.buttons) do
            local option = options[index]
            local selected = value == option[1]
            button.fill = self.enabled and (option.tint or (selected and "logo" or "button")) or "field"
            button.edge = selected and self.enabled and "selected" or "buttonEdge"
            button.borderOverride = selected and self.enabled and 2 or 1
            if button.icon then button.icon:SetAlpha(self.enabled and 1 or 0.48) end
            if button.mark then button.mark:SetShown(selected and self.enabled) end
            W.Paint(button)
        end
    end
    function group:SetEnabled(enabled)
        self.enabled = enabled
        for _, button in ipairs(self.buttons) do button:SetEnabled(enabled) end
        self:SetValue(self.value)
    end
    for index, option in ipairs(options) do
        local value = option[1]
        local button = W.Button(group, width, height, option[2] or "", function()
            group:SetValue(value)
            if onChange then onChange(value) end
        end, false, "pill")
        button.radiusOverride = math.floor(math.min(width, height) / 2)
        W.At(button, group, (index - 1) * (width + gap), 0)
        if option.icon then
            button.icon = W.Icon(button, option.icon, 16)
            button.icon:SetPoint("CENTER")
        end
        if option.tint then
            button.mark = W.Icon(button, "Check", 12, "field")
            button.mark:SetPoint("CENTER")
        end
        if option.tooltip then W.Tooltip(button, option.tooltip) end
        group.buttons[index] = button
    end
    return group
end

local availabilityChoiceSize, availabilityChoiceGap = 30, 7
local likelihoodOptions = {}
for level = 0, 4 do
    likelihoodOptions[#likelihoodOptions + 1] = {
        level, tint = Theme.LikelihoodColors[level], tooltip = TTR.Likelihoods[level],
    }
end

function W.LikelihoodChoices(parent, onChange, size, gap)
    size = size or availabilityChoiceSize
    return W.Choices(parent, likelihoodOptions, size, size, gap or availabilityChoiceGap, onChange)
end

local availabilityDurations = { { 60, "1", tooltip = "1 hour" }, { 120, "2", tooltip = "2 hours" }, { 180, "3", tooltip = "3 hours" },
    { 240, "4", tooltip = "4 hours" }, { 0, icon = "Infinity", tooltip = "No time limit" } }

function W.AvailabilityDurationChoices(parent, onChange, size, gap)
    size = size or availabilityChoiceSize
    return W.Choices(parent, availabilityDurations, size, size, gap or availabilityChoiceGap, onChange)
end

function W.InstanceArt(parent, inset, leftShade, rightShade)
    local texture = parent:CreateTexture(nil, "BORDER")
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
    texture:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
    texture:SetVertexColor(0.94, 0.93, 0.91)
    local overlay = parent:CreateTexture(nil, "ARTWORK", nil, -1)
    overlay:SetAllPoints(texture)
    overlay:SetColorTexture(0.03, 0.04, 0.05, 0.52)
    if CreateColor then
        overlay:SetColorTexture(1, 1, 1)
        overlay:SetGradient("HORIZONTAL", CreateColor(0.022, 0.028, 0.038, leftShade or 0.72),
            CreateColor(0.022, 0.028, 0.038, rightShade or 0.29))
    end
    local art = { texture = texture, shade = overlay }
    function art:SetActivity(activity)
        self.activity = activity
        local image = activity and activity.art
        if image then
            local left, right, top, bottom, aspect = 0, 1, 0, 1, 2
            if activity.artBounds then left, right, top, bottom, aspect = unpack(activity.artBounds) end
            local target = (parent:GetWidth() - 2 * inset) / (parent:GetHeight() - 2 * inset)
            local source = aspect * (right - left) / (bottom - top)
            if source > target then
                local crop = (right - left) * (1 - target / source) / 2
                left, right = left + crop, right - crop
            else
                local crop = (bottom - top) * (1 - source / target) / 2
                top, bottom = top + crop, bottom - crop
            end
            self.texture:SetTexCoord(left, right, top, bottom)
            self.texture:SetTexture(image)
        end
        self.texture:SetShown(image ~= nil)
        self.shade:SetShown(image ~= nil)
    end
    art:SetActivity(nil)
    return art
end

function W.Edit(parent, width, height, maxLength)
    local edit = CreateFrame("EditBox", nil, parent)
    edit:SetSize(width, height)
    edit.nativeKind = "input"
    W.Surface(edit, "field", "field", "fieldEdge")
    edit.fontSize = 12
    edit:SetTextInsets(8, 8, 0, 0)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maxLength or 80)
    Theme.Bind(edit, function(object)
        W.Paint(object)
        applyFont(object)
        object:SetTextColor(Theme.RGB(object.tint or "text"))
    end)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnEnterPressed", edit.ClearFocus)
    return edit
end

function W.CloseMenu()
    if W.openMenu then W.openMenu:Hide(); W.openMenu = nil end
end

function W.Select(parent, width, options, value, onChange, height, decorated, tooltip)
    local button = W.Button(parent, width, height or 27, "", nil, false, "field")
    button.fill, button.edge = "field", "fieldEdge"
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", button, "LEFT", decorated and 20 or 8, 0)
    local y = math.floor((height or 27) / 2)
    if decorated then button.dot = W.Dot(button, 8, y - 3, 6, "muted") end
    local arrow = W.Icon(button, "Chevron", 8, "muted")
    button.arrow = arrow
    W.At(arrow, button, width - 16, y - 4)
    button.options, button.value, button.onChange = options, value, onChange
    if tooltip then
        button.tooltipText = tooltip
        W.Tooltip(button, tooltip)
    end
    if not decorated then button.nativeKind = "dropdown" end
    function button:SetValue(nextValue)
        self.value = nextValue
        for _, option in ipairs(self.options) do
            if option[1] == nextValue then
                self.label:SetText(option[2])
                local color = option[3] or "text"
                W.Color(self.label, color)
                if self.dot then
                    self.dot.tint = color
                    self.dot:SetVertexColor(Theme.RGB(color))
                end
                W.Paint(self)
                return
            end
        end
        self.label:SetText("Select")
    end

    button:SetScript("OnClick", function(self)
        local wasOpen = W.openMenu == self.menu and self.menu ~= nil
        W.CloseMenu()
        if wasOpen then return end

        if not self.menu then
            local menu = W.Panel(parent, width, #options * 25 + 6, "field", "field", "fieldEdge")
            menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -3)
            menu:SetFrameStrata("FULLSCREEN_DIALOG")
            menu:EnableMouse(true)
            self.menu = menu
            for index, option in ipairs(options) do
                local optionValue, caption = option[1], option[2]
                local row = W.At(W.Button(menu, width - 6, 24, caption, function()
                    W.CloseMenu()
                    self:SetValue(optionValue)
                    if self.onChange then self.onChange(optionValue) end
                end), menu, 3, 3 + (index - 1) * 25)
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
                if option[3] then W.Color(row.label, option[3]) end
            end
        end
        W.openMenu = self.menu
        self.menu:Show()
    end)
    button:SetValue(value)
    return button
end

local timeFormats = { { 12, "12-hour (AM/PM)" }, { 24, "24-hour" } }

function W.TimeFormatSelect(parent, width)
    return W.Select(parent, width, timeFormats, TTR.Date.ClockFormat(), function(format)
        TTR.db.timeFormat = format
        TTR.Changed()
    end, 32)
end

W.DurationOptions = {}
for _, duration in ipairs(TTR.Durations) do
    W.DurationOptions[#W.DurationOptions + 1] = { duration, string.format("%d h", duration / 60) }
end

function W.Status(parent, x, y, width)
    return W.Caption(parent, "", x, y, 12, "muted", width)
end
