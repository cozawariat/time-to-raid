local _, TTR = ...
local W, Sync, Daily = TTR.W, TTR.Sync, TTR.DailyAvailability
local Availability = {}
TTR.CalendarAvailability = Availability

function Availability.Create(parent, view)
    local width, gap = parent:GetWidth(), 12
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(width, 76)
    panel:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT")
    W.Line(panel, 0, 0, width, 1, "line")

    panel.likelihood = W.At(W.LikelihoodChoices(panel, function(level)
        if level == nil then Sync.ResetDailyAvailability(view.day)
        else Sync.SetDailyLikelihood(view.day, level) end
    end, true), panel, 0, 27)
    for _, button in ipairs(panel.likelihood.buttons) do
        button:HookScript("OnEnter", function(self)
            if self.mark:IsShown() and GameTooltip:IsOwned(self) then
                GameTooltip:AddLine("Click again to use your weekly schedule.")
                GameTooltip:Show()
            end
        end)
    end
    panel.duration = W.AvailabilityDurationChoices(panel, function(duration)
        Sync.SetDailyTime(view.day, "duration", duration)
    end)
    local durationX = panel.likelihood:GetWidth() + gap
    local startX = durationX + panel.duration:GetWidth() + gap
    local startWidth = width - startX
    panel.start = W.At(TTR.TimePicker.Field(panel, startWidth, 30, function(start)
        Sync.SetDailyTime(view.day, "start", start)
    end), panel, startX, 27)
    W.At(panel.duration, panel, durationX, 27)
    W.Caption(panel, "Availability", 0, 10, 11, "muted", nil, "semibold")
    W.Caption(panel, "Available for", durationX, 10, 11, "muted", nil, "semibold")
    W.Caption(panel, "Start time", startX, 10, 11, "muted", nil, "semibold")
    panel.status = W.Status(panel, 0, 61, width)
    return panel
end

function Availability.Refresh(panel, day)
    local profile = TTR.character.profile
    local entry = Daily.Entry(profile, day)
    local level = entry and entry.level or 0
    local editable = Daily.CanEdit(profile, day)
    local custom = Daily.HasOverride(profile, day)
    local timingEnabled = editable and level > 0
    local clock = TTR.TimePicker.clock
    if not timingEnabled and clock and W.openMenu == clock and clock.control == panel.start then W.CloseMenu() end
    panel.likelihood:SetEnabled(editable)
    panel.likelihood:SetValue(custom and level or nil)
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
