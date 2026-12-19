local _, TTR = ...
local W, Date = TTR.W, TTR.Date
local TimePicker = {}
TTR.TimePicker = TimePicker

local function hourAt(value, offset)
    return (value + offset) % 24
end

local function minuteAt(value, offset)
    if offset == 0 then return value end
    local quarter = offset > 0 and math.floor(value / 15) or math.ceil(value / 15)
    return ((quarter + offset) * 15) % 60
end

local function makeReel(parent, x, caption, valueAt, onChange, formatValue)
    local width = 112
    local label = W.Caption(parent, caption, x, 49, 11, "muted", width, "semibold")
    label:SetJustifyH("CENTER")
    local reel = W.At(W.Panel(parent, width, 134, "field", "card", "fieldEdge"), parent, x, 69)
    reel.rows = {}
    function reel:SetValue(value)
        self.value = value
        for offset, row in pairs(self.rows) do
            local rowValue = valueAt(value, offset)
            row.label:SetText(formatValue and formatValue(rowValue) or string.format("%02d", rowValue))
        end
    end

    local function step(offset)
        reel:SetValue(valueAt(reel.value, offset))
        onChange()
    end
    local function wheel(_, delta)
        if delta ~= 0 then step(delta > 0 and -1 or 1) end
    end
    reel:EnableMouseWheel(true)
    reel:SetScript("OnMouseWheel", wheel)
    local up = W.At(W.IconButton(reel, width - 12, 19, "Up", function() step(-1) end,
        "Previous " .. caption:lower(), "flat", "muted"), reel, 6, 4)
    local down = W.At(W.IconButton(reel, width - 12, 19, "Down", function() step(1) end,
        "Next " .. caption:lower(), "flat", "muted"), reel, 6, 111)
    up.fill, down.fill = "field", "field"
    W.Paint(up)
    W.Paint(down)
    for _, button in ipairs({ up, down }) do
        button:EnableMouseWheel(true)
        button:SetScript("OnMouseWheel", wheel)
    end
    for offset = -1, 1 do
        local selected = offset == 0
        local top = offset == -1 and 24 or selected and 48 or 86
        local row = W.At(W.Button(reel, width - 12, selected and 36 or 23, "", function() step(offset) end,
            false, selected and "button" or "flat", selected and 22 or 13), reel, 6, top)
        row.fill = selected and "logo" or "field"
        row.edge = selected and "selected" or "line"
        W.Color(row.label, selected and "heading" or "muted")
        W.Paint(row)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", wheel)
        reel.rows[offset] = row
    end
    reel.previous, reel.next = up, down
    return reel
end

local function makeClock(parent)
    local clock = W.Panel(parent, 334, 259, "panel", "card", "cardEdge")
    clock:SetPoint("CENTER", parent, "CENTER", 0, 0)
    clock:SetFrameStrata("FULLSCREEN_DIALOG")
    clock:EnableMouse(true)
    clock:Hide()
    W.Caption(clock, "Start time", 15, 13, 16, "heading", nil, "bold")
    W.At(W.IconButton(clock, 24, 23, "Close", W.CloseMenu, "Close time picker", "quiet"), clock, 297, 9)
    clock.readout = W.Text(clock, "", 13, "accent", nil, "semibold")
    clock.readout:SetPoint("TOPRIGHT", clock, "TOPRIGHT", -48, -15)

    local function selectedTime()
        return clock.hours.value * 60 + clock.minutes.value
    end
    local function refreshReadout()
        clock.readout:SetText(Date.Clock(selectedTime()))
    end
    clock.hours = makeReel(clock, 42, "Hour", hourAt, refreshReadout, Date.ClockHour)
    clock.minutes = makeReel(clock, 180, "Minute", minuteAt, refreshReadout)
    local colon = W.Text(clock, ":", 20, "accent", nil, "bold")
    colon:SetPoint("CENTER", clock, "TOP", 0, -135)
    clock.apply = W.At(W.Button(clock, 86, 28, "Apply", function()
        local owner = clock.control
        owner:SetValue(selectedTime())
        W.CloseMenu()
        if owner.onChange then owner.onChange(owner.value) end
    end, true), clock, 233, 216)
    W.At(W.Button(clock, 70, 28, "Cancel", W.CloseMenu, false, "quiet"), clock, 155, 216)

    function clock:Open(control)
        self.control = control
        self.hours:SetValue(math.floor(control.value / 60))
        self.minutes:SetValue(control.value % 60)
        refreshReadout()
        W.openMenu = self
        self:Show()
    end
    return clock
end

function TimePicker.Field(parent, width, height, onChange)
    local field = W.Button(parent, width, height, "", function(self)
        local clock = TimePicker.clock
        local alreadyOpen = clock and W.openMenu == clock and clock.control == self
        W.CloseMenu()
        if alreadyOpen then return end
        if not clock then
            clock = makeClock(TTR.Window.frame)
            TimePicker.clock = clock
        end
        clock:Open(self)
    end, false, "field", nil, "input")
    field.fill, field.edge, field.onChange = "field", "fieldEdge", onChange
    field.label:ClearAllPoints()
    field.label:SetPoint("LEFT", field, "LEFT", 9, 0)
    field.icon = W.Icon(field, "Clock", 16, "muted")
    field.icon:SetPoint("RIGHT", field, "RIGHT", -8, 0)
    function field:SetValue(value)
        self.value = value
        self.label:SetText(Date.Clock(value))
    end
    field:SetValue(1200)
    W.Paint(field)
    return field
end
