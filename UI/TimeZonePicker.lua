local _, TTR = ...
local W, Zone = TTR.W, TTR.TimeZone
local Picker = {}
TTR.TimeZonePicker = Picker
local menuWidth, listTop = 365, 38

local function makeMenu(field, parent, alignLeft)
    local menu = W.Panel(parent, menuWidth, listTop + 243, "panel", "card", "cardEdge")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    if alignLeft then menu:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -4)
    else menu:SetPoint("TOPRIGHT", field, "BOTTOMRIGHT", 0, -4) end
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu.rows = {}
    local function step(amount) menu:ShowOptions(menu.offset + amount) end
    local function wheel(_, amount) step(amount > 0 and -1 or 1) end
    menu:SetScript("OnMouseWheel", wheel)
    menu.detect = W.At(W.Button(menu, menuWidth - 10, 27, "Detect from system clock", function(self)
        field:SetValue(self.zone)
        W.CloseMenu()
    end, false, "field"), menu, 5, 6)
    menu.previous = W.At(W.IconButton(menu, 23, 24, "Up", function() step(-8) end, "Previous time zones"),
        menu, menuWidth - 29, listTop)
    menu.next = W.At(W.IconButton(menu, 23, 24, "Down", function() step(8) end, "Next time zones"),
        menu, menuWidth - 29, listTop + 213)
    for index = 1, 8 do
        local row = W.At(W.Button(menu, menuWidth - 40, 27, "", function(self)
            field:SetValue(self.option.id)
            W.CloseMenu()
        end, false, "field"), menu, 5, listTop + (index - 1) * 30)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", 10, 0)
        row.example = W.Text(row, "", 12, "muted")
        row.example:SetPoint("LEFT", row, "LEFT", 128, 0)
        row.example:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.example:SetWordWrap(false)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", wheel)
        menu.rows[index] = row
    end
    function menu:ShowOptions(offset)
        local last = #Zone.Options - #self.rows + 1
        self.offset = math.max(1, math.min(offset, last))
        self.previous:SetEnabled(self.offset > 1)
        self.next:SetEnabled(self.offset < last)
        for index, row in ipairs(self.rows) do
            local option = Zone.Options[self.offset + index - 1]
            row.option = option
            row.label:SetText(option.label)
            row.example:SetText(option.example)
            row.edge = option.id == field.value and "selected" or "fieldEdge"
            W.Paint(row)
        end
    end
    return menu
end

function Picker.Field(parent, alignLeft)
    local field = W.Button(parent, 239, 30, "", function(self)
        local open = self.menu and W.openMenu == self.menu
        W.CloseMenu()
        if open then return end
        self.menu = self.menu or makeMenu(self, parent, alignLeft)
        self.menu.detect.zone = Zone.Detect()
        self.menu.detect:SetEnabled(self.menu.detect.zone ~= nil)
        self.menu:ShowOptions(self.index - 3)
        W.openMenu = self.menu
        self.menu:Show()
    end, false, "field", nil, "input")
    field.fill, field.edge = "field", "fieldEdge"
    local arrow = W.Icon(field, "Chevron", 10, "muted")
    arrow:SetPoint("RIGHT", field, "RIGHT", -12, 0)
    function field:SetValue(value)
        if not Zone.Valid(value) then return end
        local minutes = Zone.Offset(value, math.floor(TTR.Now() / 60))
        for index, option in ipairs(Zone.Options) do
            if option.minutes == minutes then
                self.index, self.value = index, value
                self.label:SetText(option.label)
                return
            end
        end
    end
    field:SetValue(Zone.Current())
    W.Paint(field)
    return field
end
