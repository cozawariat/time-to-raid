local _, TTR = ...
local W, Sync, Daily = TTR.W, TTR.Sync, TTR.DailyAvailability
local Availability = {}
TTR.CalendarAvailability = Availability

function Availability.Create(parent, view)
    local width, gap = parent:GetWidth(), 12
    local labelTop, fieldsTop = 47, 64
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(width, 104)
    panel:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT")
    W.Line(panel, 0, 0, width, 1, "line")

    panel.override = W.At(CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate"), panel, 0, 4)
    panel.override:SetSize(28, 28)
    panel.overrideLabel = W.Text(panel, "Change availability for this day specifically", 12, "text", nil, "semibold")
    panel.overrideLabel:SetPoint("LEFT", panel.override, "RIGHT", 6, 0)
    panel.override:HookScript("OnClick", function(checkbox)
        local day, profile = view.day, TTR.character.profile
        if Daily.CanEdit(profile, day) then
            if checkbox:GetChecked() then
                panel.editingDay = day
            else
                panel.editingDay = nil
                Sync.ResetDailyAvailability(day)
            end
        end
        Availability.Refresh(panel, day)
    end)
    panel:SetScript("OnHide", function()
        if not panel.editingDay then return end
        panel.editingDay = nil
        Availability.Refresh(panel, view.day)
    end)
    panel.status = W.Status(panel, 0, 34, width)

    panel.likelihood = W.At(W.LikelihoodChoices(panel, function(level)
        Sync.SetDailyLikelihood(view.day, level)
    end), panel, 0, fieldsTop)
    panel.duration = W.AvailabilityDurationChoices(panel, function(duration)
        Sync.SetDailyTime(view.day, "duration", duration)
    end)
    local durationX = panel.likelihood:GetWidth() + gap
    local startX = durationX + panel.duration:GetWidth() + gap
    local startWidth = width - startX
    panel.start = W.At(TTR.TimePicker.Field(panel, startWidth, 30, function(start)
        Sync.SetDailyTime(view.day, "start", start)
    end), panel, startX, fieldsTop)
    W.At(panel.duration, panel, durationX, fieldsTop)
    W.Caption(panel, "Availability", 0, labelTop, 11, "muted", nil, "semibold")
    W.Caption(panel, "Available for", durationX, labelTop, 11, "muted", nil, "semibold")
    W.Caption(panel, "Start time", startX, labelTop, 11, "muted", nil, "semibold")
    return panel
end

function Availability.Refresh(panel, day)
    local profile = TTR.character.profile
    local entry = Daily.Entry(profile, day)
    local level = entry and entry.level or 0
    local editable = Daily.CanEdit(profile, day)
    local custom = Daily.HasOverride(profile, day)
    local dayChanged = panel.day ~= day
    panel.day = day
    if dayChanged or custom or not editable then panel.editingDay = nil end
    local checked = custom or panel.editingDay == day
    local editing = editable and checked
    local timingEnabled = editing and level > 0
    local clock = TTR.TimePicker.clock
    if (dayChanged or not timingEnabled) and clock and W.openMenu == clock and clock.control == panel.start then W.CloseMenu() end
    panel.override:SetEnabled(editable)
    panel.override:SetChecked(checked)
    W.Color(panel.overrideLabel, editable and "text" or "muted")
    panel.likelihood:SetEnabled(editing)
    panel.likelihood:SetValue(checked and level or nil)
    panel.start:SetValue(entry and entry.start or 1200)
    panel.start:SetEnabled(timingEnabled)
    panel.start.icon:SetAlpha(timingEnabled and 1 or 0.48)
    panel.duration:SetEnabled(timingEnabled)
    panel.duration:SetValue(entry and entry.duration or 180)

    local status = ""
    if not profile then
        status = "Save your schedule in Availability & Roles."
    elseif day < TTR.TimeZone.Today() then
        status = "This date has passed."
    elseif not editable then
        status = "Choose a date within the next year."
    end
    panel.status:SetText(status)
end
