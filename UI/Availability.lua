local _, TTR = ...
local W, Date, Sync = TTR.W, TTR.Date, TTR.Sync
local Roles = TTR.PlayerRoles
local Guild, Roster = TTR.Guild, TTR.AvailabilityRoster
local Availability = {}
TTR.Availability = Availability
local margin, tableTop, rowHeight = 22, 133, 40
local sidebarWidth, sidebarGap = 422, 16

local intervals = {}
for days = 1, 7 do
    intervals[#intervals + 1] = { days, days == 1 and "Every day" or "Every " .. days .. " days" }
end

function Availability.NeedsSetup()
    return not Roles.HasSelection(TTR.character and TTR.character.profile)
end

local function refreshRoles(view)
    for role, button in pairs(view.roleButtons) do
        local selected = view.roles[role]
        button.fill = selected and "logo" or "button"
        button.edge = selected and "selected" or "buttonEdge"
        button.borderOverride = selected and 2 or 1
        button.mark:SetShown(selected == true)
        W.Paint(button)
    end
    local ready = next(view.roles) ~= nil
    view.roleHint:SetText(ready and "Select all roles you can play." or "Select at least one role to save.")
    view.save:SetEnabled(ready)
end

local function updateTimeFields(row, enabled)
    if not enabled and TTR.TimePicker.clock and TTR.TimePicker.clock.control == row.start then W.CloseMenu() end
    row.start:SetEnabled(enabled)
    row.start.icon:SetAlpha(enabled and 1 or 0.48)
    row.duration:SetEnabled(enabled)
end

local function layoutSchedule(view, compact)
    local right = view.right - (compact and sidebarWidth + sidebarGap or 0)
    local width = right - view.left
    local likelihoodX, startX, durationX, startWidth = 330, 615, 860, 170
    if view.essential then likelihoodX, startX, durationX, startWidth = 58, 224, 320, 89
    elseif compact then likelihoodX, startX, durationX, startWidth = 128, 365, 524, 116 end
    local tablePanel, tableHead = view.tablePanel, view.tableHead
    tablePanel:SetWidth(width)
    tableHead:SetWidth(width - 2)
    for index, x in ipairs({ 11, likelihoodX, startX, durationX }) do
        W.At(view.columnLabels[index], tableHead, x - 1, 6)
    end
    for index, row in ipairs(view.rows) do
        local y = 28 + (index - 1) * rowHeight
        row.rule:SetWidth(width - 2)
        if row.band then row.band:SetWidth(width - 2) end
        row.start:SetWidth(startWidth)
        W.At(row.start, tablePanel, startX, y + 6)
        W.At(row.duration, tablePanel, durationX, y + (rowHeight - row.duration:GetHeight()) / 2)
        W.At(row.likelihood, tablePanel, likelihoodX, y + (rowHeight - row.likelihood:GetHeight()) / 2)
    end
    W.At(view.save, view, right - view.save:GetWidth(), view.essential and 493 or 463)
    view.compact = compact
end

function Availability.Create(parent, essential)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    view.rows = {}
    local left = essential and 0 or margin
    local right = parent:GetWidth() - left
    local width = right - left
    view.left, view.right, view.essential = left, right, essential

    view.zone = TTR.TimeZonePicker.Field(view, essential)
    view.interval = W.Select(view, 112, intervals, 3, nil, 32)
    local rolesY = essential and 44 or 85
    if essential then
        W.Caption(view, "Weekly availability", left, 3, 20, "heading", nil, "display")
        local gap = 14
        local reminderX = right - view.interval:GetWidth()
        view.timeFormat = W.TimeFormatSelect(view, 150)
        local formatX = reminderX - gap - view.timeFormat:GetWidth()
        view.zone:SetWidth(formatX - left - gap)
        W.Caption(view, "Time zone", left, 105, 13, "text", nil, "semibold")
        W.At(view.zone, view, left, 124)
        W.Caption(view, "Time format", formatX, 105, 13, "text", nil, "semibold")
        W.At(view.timeFormat, view, formatX, 123)
        W.Caption(view, "Reminder", reminderX, 105, 12, "muted")
        W.At(view.interval, view, reminderX, 123)
    else
        W.Caption(view, "Availability & Roles", left, 18, 28, "heading", nil, "display")
        W.Caption(view, "Set when you can usually raid.", left, 54, 13, "muted")
        W.Caption(view, "Time zone", right - 334, 94, 13, "text", nil, "semibold")
        W.At(view.zone, view, right - 239, 85)
        W.Caption(view, "Reminder", right - 170, 29, 12, "muted")
        W.At(view.interval, view, right - 112, 19)
    end
    W.Caption(view, "Roles", left, rolesY + 8, 13, "text", nil, "semibold")
    view.roleButtons = {}
    for index, role in ipairs(TTR.Roles) do
        local button = W.At(W.Button(view, 91, 29, TTR.RoleNames[role], function()
            view.roles[role] = not view.roles[role] or nil
            refreshRoles(view)
        end, false, "pill"), view, left + 60 + (index - 1) * 99, rolesY)
        button.radiusOverride = 14
        button.mark = W.Icon(button, "Check", 11, "accent")
        button.mark:SetPoint("RIGHT", button, "RIGHT", -8, 0)
        button.mark:Hide()
        view.roleButtons[role] = button
    end
    view.roleHint = W.Caption(view, "", essential and left or 390, essential and 79 or 94, 12, "muted")

    local tablePanel = W.At(W.Panel(view, width, 29 + rowHeight * 7, "shell", "table"), view, left, essential and 169 or tableTop)
    local tableHead = W.At(W.Panel(tablePanel, width - 2, 27, "tableHead", "tableHead"), tablePanel, 1, 1)
    view.tablePanel, view.tableHead, view.columnLabels = tablePanel, tableHead, {}
    for index, label in ipairs({ "Day", "Likelihood", "Start time", "Available for" }) do
        view.columnLabels[index] = W.Text(tableHead, label, 11, "muted", nil, "semibold")
    end

    local choiceSize, choiceGap
    if essential then choiceSize, choiceGap = 28, 4 end
    for index, weekday in ipairs(Date.Weekdays) do
        local y = 28 + (index - 1) * rowHeight
        local row = {}
        if index % 2 == 1 and index ~= 7 then
            row.band = W.Line(tablePanel, 1, y + 1, width - 2, rowHeight - 1, "tableBand", "BACKGROUND")
        end
        row.rule = W.Line(tablePanel, 1, y, width - 2, 1, "line")
        W.Caption(tablePanel, essential and weekday:sub(1, 3) or weekday, 11, y + 11, 13, "text", nil, "semibold")
        row.start = TTR.TimePicker.Field(tablePanel, 170, 27)
        row.duration = W.AvailabilityDurationChoices(tablePanel, nil, choiceSize, choiceGap)
        row.likelihood = W.LikelihoodChoices(tablePanel, function(level) updateTimeFields(row, level > 0) end, choiceSize, choiceGap)
        row.likelihood:SetValue(0)
        row.duration:SetValue(180)
        view.rows[index] = row
    end

    view.status = W.Status(view, left, essential and 504 or 475, essential and width - 165 or 630)
    view.save = W.Button(view, 153, 32, "Save availability", function()
        local days = {}
        for index, row in ipairs(view.rows) do
            days[index] = { level = row.likelihood.value, start = row.start.value, duration = row.duration.value }
        end
        local profile = TTR.character.profile
        if Sync.SaveProfile(days, profile and profile.excluded or {}, view.interval.value, view.roles, view.zone.value) then
            view.loadedProfile = TTR.character.profile
            view.status:SetText(TTR.Guild.me and "Availability and roles saved." or "Availability and roles saved on this character.")
        end
    end, true)
    layoutSchedule(view, false)
    return view
end

function Availability.Refresh(view)
    if view.essential then return end
    local allowed = Guild.CanSchedule(Guild.me)
    if allowed ~= view.compact then layoutSchedule(view, allowed) end
    if not allowed then
        if view.sidebar then view.sidebar:Hide() end
        return
    end
    if not view.sidebar then
        view.sidebar = W.At(Roster.Create(view, sidebarWidth), view, view.right - sidebarWidth, tableTop)
    end
    Roster.Refresh(view.sidebar)
    view.sidebar:Show()
end

function Availability.Open(view)
    Availability.Refresh(view)
    if view.timeFormat then view.timeFormat:SetValue(Date.ClockFormat()) end
    local profile = TTR.character.profile
    if view.loaded and view.loadedProfile == profile then
        for _, row in ipairs(view.rows) do row.start:SetValue(row.start.value) end
        return
    end
    view.loaded, view.loadedProfile = true, profile
    view.status:SetText("")
    view.roles = Roles.Copy(Roles.Selection(profile))
    view.zone:SetValue(TTR.TimeZone.Current())
    refreshRoles(view)
    view.interval:SetValue(TTR.character.interval)
    for index, row in ipairs(view.rows) do
        local day = profile and profile.days[index]
        row.start:SetValue(day and day.start or 1200)
        row.likelihood:SetValue(day and day.level or 0)
        row.duration:SetValue(day and day.duration or 180)
        updateTimeFields(row, day ~= nil and day.level > 0)
    end
end
