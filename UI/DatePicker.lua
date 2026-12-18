local _, TTR = ...
local W, Date = TTR.W, TTR.Date
local DatePicker = {}
TTR.DatePicker = DatePicker

local function update(picker)
    local first, weeks, monthStart, monthEnd = Date.MonthGrid(picker.year, picker.month)
    picker.title:SetText(Date.Months[picker.month] .. " " .. picker.year)
    picker.previous:SetEnabled(monthStart > picker.minimum)
    picker.next:SetEnabled(monthEnd < picker.maximum)
    for index, button in ipairs(picker.days) do
        local day = first + index - 1
        local chosen = picker.value == day
        local inMonth = day >= monthStart and day <= monthEnd
        button.day = day
        button.label:SetText(tostring(Date.Parts(day).day))
        button.fill = chosen and "logo" or inMonth and "button" or "outside"
        button.edge = chosen and "selected" or day == picker.minimum and "accent" or "buttonEdge"
        button.borderOverride = chosen and 2 or nil
        W.Color(button.label, inMonth and "text" or "muted")
        button:SetEnabled(day >= picker.minimum and day <= picker.maximum)
        button:SetShown(index <= weeks * 7)
        W.Paint(button)
    end
end

local function createPicker()
    local picker = W.Panel(TTR.Window.frame, 318, 296, "panel", "card", "cardEdge")
    picker:SetPoint("CENTER")
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:EnableMouse(true)
    picker:Hide()
    local function step(offset)
        picker.year, picker.month = Date.OffsetMonth(picker.year, picker.month, offset)
        update(picker)
    end

    picker.title = W.Text(picker, "", 14, "heading", nil, "bold")
    picker.title:SetPoint("TOP", picker, "TOP", 0, -16)
    picker.previous = W.At(W.IconButton(picker, 25, 24, "Left", function() step(-1) end, "Previous month"), picker, 13, 10)
    picker.next = W.At(W.IconButton(picker, 25, 24, "Right", function() step(1) end, "Next month"), picker, 45, 10)
    W.At(W.IconButton(picker, 25, 24, "Close", W.CloseMenu, "Close date picker", "quiet"), picker, 280, 10)
    for index, weekday in ipairs(Date.Weekdays) do
        local label = W.Caption(picker, weekday:sub(1, 3), 13 + (index - 1) * 42, 48, 11, "muted", 40)
        label:SetJustifyH("CENTER")
    end

    picker.days = {}
    for index = 1, 42 do
        local x, y = (index - 1) % 7, math.floor((index - 1) / 7)
        picker.days[index] = W.At(W.Button(picker, 40, 31, "", function(self)
            W.CloseMenu()
            picker.onSelect(self.day)
        end), picker, 13 + x * 42, 65 + y * 35)
    end
    return picker
end

function DatePicker.Open(owner, value, onSelect)
    local picker = DatePicker.picker
    local alreadyOpen = picker and W.openMenu == picker and picker.owner == owner
    W.CloseMenu()
    if alreadyOpen then return end
    if not picker then
        picker = createPicker()
        DatePicker.picker = picker
    end
    picker.minimum = TTR.TimeZone.Today()
    picker.maximum = picker.minimum + TTR.FutureDays
    picker.value, picker.owner, picker.onSelect = value, owner, onSelect
    local date = Date.Parts(math.max(picker.minimum, math.min(value or picker.minimum, picker.maximum)))
    picker.year, picker.month = date.year, date.month
    update(picker)
    W.openMenu = picker
    picker:Show()
end

function DatePicker.Field(parent, width, height, onChange)
    local field = W.Button(parent, width, height, "", function(self)
        DatePicker.Open(self, self.value, function(day)
            self:SetValue(day)
            if onChange then onChange(day) end
        end)
    end, false, "field", nil, "input")
    field.fill, field.edge = "field", "fieldEdge"
    field.label:ClearAllPoints()
    field.label:SetPoint("LEFT", field, "LEFT", 9, 0)
    local icon = W.Icon(field, "Calendar", 17, "muted")
    icon:SetPoint("RIGHT", field, "RIGHT", -8, 0)
    function field:SetValue(value)
        self.value = value
        self.label:SetText(Date.Label(value, true))
    end
    W.Paint(field)
    return field
end
