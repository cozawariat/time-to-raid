local _, TTR = ...
local W, Guild = TTR.W, TTR.Guild
local Settings = {}
TTR.Settings = Settings
local permissionsTop = 360

local function rankList()
    local names, seen = {}, {}
    local function add(name, order)
        if order > 0 and type(name) == "string" and name ~= "" and not seen[name] then
            names[#names + 1] = { order = order, name = name }
            seen[name] = true
        end
    end
    if GuildControlGetNumRanks and GuildControlGetRankName then
        for index = 2, GuildControlGetNumRanks() or 0 do add(GuildControlGetRankName(index), index - 1) end
    end
    for order, name in pairs(Guild.ranks) do add(name, order) end
    table.sort(names, function(left, right) return left.order < right.order end)
    return names
end

local function checkButton(parent, width, label, action)
    local button = W.Button(parent, width, 34, label, action, false, "button", nil, false)
    button.fill, button.edge = "card", "line"
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", button, "LEFT", 34, 0)
    button.check = W.At(W.Panel(button, 16, 16, "field", "check", "fieldEdge"), button, 10, 9)
    button.check.nativeKind = "checkbox"
    button.check:EnableMouse(false)
    button.tick = W.Icon(button.check, "Check", 13, "accentText")
    button.tick:SetPoint("CENTER")
    return button
end

local function setChecked(button, checked)
    local check = button.check
    check.checked = checked
    check.fill = checked and "accent" or "field"
    check.edge = checked and "accent" or "fieldEdge"
    W.Paint(check)
    button.tick:SetShown(checked and not check.nativePainted)
end

local function refreshScaleControls(view)
    local manual, value = TTR.Window.ScalePreference()
    setChecked(view.manualScale, manual)
    view.scaleSlider:SetEnabled(manual)
    view.scaleSlider:SetValue(value)
    view.scaleSlider.thumb:SetAlpha(manual and 1 or 0.45)
    view.scaleValue:SetText(value .. "%")
    W.Color(view.scaleValue, manual and "text" or "muted")
end

local function createScaleControls(view, parent)
    local window = TTR.Window
    local minimum, maximum = window.MinimumScalePercent, window.MaximumScalePercent
    view.manualScale = W.At(checkButton(parent, 235, "Manual window scaling", function()
        TTR.db.manualWindowScale = TTR.db.manualWindowScale ~= true
        refreshScaleControls(view)
        window.RefreshScale()
    end), parent, 13, 96)

    local slider = W.At(CreateFrame("Slider", nil, parent), parent, 274, 96)
    view.scaleSlider = slider
    slider:SetSize(240, 24)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouse(true)
    W.Line(slider, 7, 10, 226, 4, "fieldEdge", "BACKGROUND")
    slider.thumb = W.Dot(slider, 0, 0, 14, "accent")
    slider.thumb:ClearAllPoints()
    slider:SetThumbTexture(slider.thumb)

    W.Caption(slider, minimum .. "%", 0, 24, 10, "muted")
    W.Text(slider, maximum .. "%", 10, "muted"):SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT")
    view.scaleValue = W.Text(parent, "", 13, "text", nil, "semibold")
    view.scaleValue:SetPoint("LEFT", slider, "RIGHT", 16, 0)
    slider:SetScript("OnValueChanged", function(self, value, userInput)
        if not userInput or not self:IsEnabled() then return end
        local percent = math.floor(value + 0.5)
        TTR.db.windowScalePercent = percent
        view.scaleValue:SetText(percent .. "%")
        -- Wait for the drag to finish so the slider stays under the cursor.
        self.scalePending = self:IsDraggingThumb()
        if not self.scalePending then window.RefreshScale() end
    end)
    local function finishScaleChange(self)
        if not self.scalePending then return end
        self.scalePending = nil
        window.RefreshScale()
    end
    slider:SetScript("OnMouseUp", finishScaleChange)
    slider:SetScript("OnHide", finishScaleChange)
    refreshScaleControls(view)
end

function Settings.Refresh(view)
    local master = Guild.me and Guild.me.order == 0
    local policy = TTR.guildData and TTR.guildData.policy
    if view.guildKey ~= Guild.key or view.draft == nil then
        view.guildKey, view.draft = Guild.key, {}
        if policy then
            for name in pairs(policy.ranks) do view.draft[name] = true end
        end
    end
    view.theme:SetValue(TTR.Theme.CurrentName())
    setChecked(view.scheduledFirst, TTR.db.showScheduledRaidsFirst ~= false)
    refreshScaleControls(view)

    local ranks = rankList()
    for index, slot in ipairs(view.ranks) do
        local rank = ranks[index]
        slot:SetShown(master and rank ~= nil or false)
        slot.rank = rank and rank.name
        if slot.rank then
            slot.label:SetText((slot.rank:gsub("|", "||")))
            setChecked(slot, view.draft[slot.rank] == true)
        end
    end
    view.save:SetShown(master == true)
    view.notice:SetShown(master == true)
    local status
    if not Guild.me then status = "Join a guild to use guild scheduling and sync."
    elseif master then status = "Select the ranks allowed to propose and schedule raids. The Guild Master always has access."
    else status = "Your Guild Master manages which ranks can propose and schedule raids." end
    view.permissions:SetText(status)
    local rows = master and math.ceil(math.min(#ranks, #view.ranks) / 3) or 0
    local footerY = permissionsTop + 59 + rows * 39 + (master and 44 or 6)
    W.At(view.save, view, view.right - 146, permissionsTop + 58 + rows * 39)
    W.At(view.notice, view, 22, permissionsTop + 68 + rows * 39)
    W.At(view.divider, view, 22, footerY)
    view.divider:SetShown(Guild.me ~= nil)
    W.At(view.syncHint, view, 22, footerY + 13)
    view.syncHint:SetShown(Guild.me ~= nil)
    view.syncHint:SetText(TTR.Sync.available and "Guild data syncs automatically." or "Guild addon messages are unavailable.")
end

function Settings.Create(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    view.right = parent:GetWidth() - 22
    local width = view.right - 22
    W.Caption(view, "Settings", 22, 18, 28, "heading", width, "display")
    local themeCard = W.At(W.Panel(view, width, 144, "panel", "card"), view, 22, 71)
    W.Caption(themeCard, "Theme", 13, 19, 14, "text", nil, "semibold")
    local themes = {}
    for _, name in ipairs(TTR.Theme.Names) do themes[#themes + 1] = { name, name } end
    view.theme = W.At(W.Select(themeCard, 160, themes, TTR.Theme.CurrentName(), TTR.Theme.Select, 32), themeCard, width - 174, 13)
    view.scheduledFirst = W.At(checkButton(themeCard, width - 26, "Show scheduled raids first on calendar tiles", function()
        TTR.db.showScheduledRaidsFirst = TTR.db.showScheduledRaidsFirst == false
        Settings.Refresh(view)
    end), themeCard, 13, 57)
    createScaleControls(view, themeCard)
    view.heatmap = W.At(TTR.HeatmapSettings.Create(view, width), view, 22, 229)

    W.Caption(view, "Guild permissions", 22, permissionsTop, 17, "text", nil, "semibold")
    view.permissions = W.Status(view, 22, permissionsTop + 26, width)
    view.ranks = {}
    local slotWidth = math.floor((width - 22) / 3)
    for index = 1, 10 do
        local column, row = (index - 1) % 3, math.floor((index - 1) / 3)
        local slot = W.At(checkButton(view, slotWidth, "", function(self)
            if not self.rank then return end
            view.draft[self.rank] = not view.draft[self.rank] or nil
            Settings.Refresh(view)
        end), view, 22 + column * (slotWidth + 11), permissionsTop + 53 + row * 39)
        view.ranks[index] = slot
    end
    view.save = W.At(W.Button(view, 146, 32, "Save permissions", function()
        local selected = {}
        for _, name in ipairs(rankList()) do
            if view.draft[name.name] then selected[name.name] = true end
        end
        if TTR.Sync.SavePolicy(selected) then view.notice:SetText("Guild permissions saved.") end
    end, true), view, view.right - 146, permissionsTop + 187)

    view.divider = W.Line(view, 22, permissionsTop + 240, width, 1, "line")
    view.syncHint = W.Status(view, 22, permissionsTop + 253, width)
    view.notice = W.Status(view, 22, permissionsTop + 197, width - 162)
    return view
end
