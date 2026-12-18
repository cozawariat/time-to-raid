local _, TTR = ...
local W, Zone = TTR.W, TTR.TimeZone
local Picker = {}
TTR.TimeZonePicker = Picker

local function makeMenu(field, parent)
    local menu = W.Panel(parent, 239, 249, "panel", "card", "cardEdge")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -4)
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu.rows = {}
    local function step(amount) menu:ShowOptions(menu.offset + amount) end
    local function wheel(_, amount) step(amount > 0 and -1 or 1) end
    menu:SetScript("OnMouseWheel", wheel)
    menu.previous = W.At(W.IconButton(menu, 23, 24, "Up", function() step(-8) end, "Previous time zones"),
        menu, 210, 6)
    menu.next = W.At(W.IconButton(menu, 23, 24, "Down", function() step(8) end, "Next time zones"),
        menu, 210, 219)
    for index = 1, 8 do
        local row = W.At(W.Button(menu, 199, 27, "", function(self)
            field:SetValue(self.option[1])
            W.CloseMenu()
        end, false, "field"), menu, 5, 6 + (index - 1) * 30)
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
            row.option = Zone.Options[self.offset + index - 1]
            row.label:SetText(row.option[2])
            row.edge = row.option[1] == field.value and "selected" or "fieldEdge"
            W.Paint(row)
        end
    end
    return menu
end

function Picker.Field(parent)
    local field = W.Button(parent, 239, 30, "", function(self)
        local open = self.menu and W.openMenu == self.menu
        W.CloseMenu()
        if open then return end
        self.menu = self.menu or makeMenu(self, parent)
        self.menu:ShowOptions(self.index - 3)
        W.openMenu = self.menu
        self.menu:Show()
    end, false, "field", nil, "input")
    field.fill, field.edge = "field", "fieldEdge"
    local arrow = W.Icon(field, "Chevron", 10, "muted")
    arrow:SetPoint("RIGHT", field, "RIGHT", -12, 0)
    function field:SetValue(value)
        for index, option in ipairs(Zone.Options) do
            if option[1] == value then
                self.index, self.value = index, value
                self.label:SetText(option[2])
                return
            end
        end
    end
    field:SetValue(Zone.Default)
    W.Paint(field)
    return field
end
