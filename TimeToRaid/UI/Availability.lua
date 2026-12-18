local _, TTR = ...
local W, Date, Sync = TTR.W, TTR.Date, TTR.Sync
local Roles = TTR.PlayerRoles
local Availability = {}
TTR.Availability = Availability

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

function Availability.Create(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    view.rows = {}
    local right = parent:GetWidth() - 22
    local width = right - 22
    local likelihoodX, startX, durationX = 330, 615, 860
    local rowHeight = 40

    W.Caption(view, "Availability & Roles", 22, 18, 28, "heading", nil, "display")
    W.Caption(view, "Set when you can usually raid.", 22, 54, 13, "muted")
    W.Caption(view, "Time zone", right - 334, 94, 13, "text", nil, "semibold")
    view.zone = W.At(TTR.TimeZonePicker.Field(view), view, right - 239, 85)
    W.Caption(view, "Reminder", right - 170, 29, 12, "muted")
    view.interval = W.At(W.Select(view, 112, intervals, 3, nil, 32), view, right - 112, 19)
    W.Caption(view, "Roles", 22, 93, 13, "text", nil, "semibold")
    view.roleButtons = {}
    for index, role in ipairs(TTR.Roles) do
        local button = W.At(W.Button(view, 91, 29, TTR.RoleNames[role], function()
            view.roles[role] = not view.roles[role] or nil
            refreshRoles(view)
        end, false, "pill"), view, 82 + (index - 1) * 99, 85)
        button.radiusOverride = 14
        button.mark = W.Icon(button, "Check", 11, "accent")
        button.mark:SetPoint("RIGHT", button, "RIGHT", -8, 0)
        button.mark:Hide()
        view.roleButtons[role] = button
    end
    view.roleHint = W.Caption(view, "", 390, 94, 12, "muted")

    local tablePanel = W.At(W.Panel(view, width, 29 + rowHeight * 7, "shell", "table"), view, 22, 133)
    local tableHead = W.At(W.Panel(tablePanel, width - 2, 27, "tableHead", "tableHead"), tablePanel, 1, 1)
    for _, column in ipairs({ { "Day", 11 }, { "Likelihood", likelihoodX },
        { "Start time", startX }, { "Available for", durationX } }) do
        W.Caption(tableHead, column[1], column[2] - 1, 6, 11, "muted", nil, "semibold")
    end

    for index, weekday in ipairs(Date.Weekdays) do
        local y = 28 + (index - 1) * rowHeight
        if index % 2 == 1 and index ~= 7 then
            W.Line(tablePanel, 1, y + 1, width - 2, rowHeight - 1, "tableBand", "BACKGROUND")
        end
        W.Line(tablePanel, 1, y, width - 2, 1, "line")
        W.Caption(tablePanel, weekday, 11, y + 11, 13, "text", nil, "semibold")
        local row = {}
        row.start = W.At(TTR.TimePicker.Field(tablePanel, 170, 27), tablePanel, startX, y + 6)
        row.duration = W.At(W.AvailabilityDurationChoices(tablePanel), tablePanel, durationX, y + 6)
        row.likelihood = W.At(W.LikelihoodChoices(tablePanel,
            function(level) updateTimeFields(row, level > 0) end), tablePanel, likelihoodX, y + 6)
        row.likelihood:SetValue(0)
        row.duration:SetValue(180)
        view.rows[index] = row
    end

    view.status = W.Status(view, 22, 475, 630)
    view.save = W.At(W.Button(view, 153, 32, "Save availability", function()
        local days = {}
        for index, row in ipairs(view.rows) do
            days[index] = { level = row.likelihood.value, start = row.start.value, duration = row.duration.value }
        end
        local profile = TTR.character.profile
        if Sync.SaveProfile(days, profile and profile.excluded or {}, view.interval.value, view.roles, view.zone.value) then
            view.status:SetText(TTR.Guild.me and "Availability and roles saved." or "Availability and roles saved on this character.")
        end
    end, true), view, right - 153, 463)
    return view
end

function Availability.Open(view)
    if view.loaded then return end
    view.loaded = true
    local profile = TTR.character.profile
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
