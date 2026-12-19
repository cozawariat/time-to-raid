local _, TTR = ...
local W, Guild, FilterModel = TTR.W, TTR.Guild, TTR.RosterFilters
local PlayerTooltip = TTR.PlayerTooltip
local Filters = {}
TTR.CalendarFilters = Filters
local defaultDuration = 120

local function count(values)
    local total = 0
    for _ in pairs(values) do total = total + 1 end
    return total
end

local function mark(button, selected)
    button.fill = selected and "logo" or "field"
    button.edge = selected and "selected" or "fieldEdge"
    W.Paint(button)
end

local function toggle(values, key)
    values[key] = not values[key] or nil
end

local function showRows(picker, selected)
    local last = math.max(1, #picker.entries - #picker.rows + 1)
    picker.offset = math.max(1, math.min(picker.offset, last))
    picker.previous:SetEnabled(picker.offset > 1)
    picker.next:SetEnabled(picker.offset < last)
    picker.empty:SetShown(#picker.entries == 0)
    picker.clear:SetEnabled(next(selected) ~= nil)
    for index, row in ipairs(picker.rows) do
        row.entry = picker.entries[picker.offset + index - 1]
        row:SetShown(row.entry ~= nil)
        row.transparentRow = picker.kind == "members"
        if row.entry then
            local checked = selected[row.entry.key] == true
            row.label:SetText((row.entry.name:gsub("|", "||")))
            row.check:SetShown(checked)
            mark(row, checked)
        end
        PlayerTooltip.Refresh(row)
    end
end

local function refreshPicker(group)
    local picker = group.picker
    local query = TTR.Trim(picker.search:GetText()):lower()
    picker.entries = FilterModel.Options(picker.kind, Guild.raidMembers, query)
    showRows(picker, group.state[picker.kind])
end

local function createPicker(group)
    local picker = W.Panel(group, 323, 302, "panel", "card", "cardEdge")
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:EnableMouse(true)
    picker:EnableMouseWheel(true)
    picker:Hide()
    picker.rows, picker.entries, picker.offset = {}, {}, 1
    picker.title = W.Caption(picker, "", 12, 12, 14, "heading", nil, "bold")
    W.At(W.IconButton(picker, 24, 23, "Close", W.CloseMenu, "Close filters", "quiet"), picker, 287, 8)
    picker.search = W.At(W.Edit(picker, 299, 26, 80), picker, 12, 36)
    picker.search:SetTextInsets(24, 8, 0, 0)
    local searchIcon = W.Icon(picker.search, "Search", 14, "muted")
    searchIcon:SetPoint("LEFT", picker.search, "LEFT", 6, 0)
    local placeholder = W.Caption(picker.search, "Search", 25, 6, 11, "muted")
    picker.search:SetScript("OnTextChanged", function(self)
        placeholder:SetShown(self:GetText() == "")
        picker.offset = 1
        if picker.kind then refreshPicker(group) end
    end)
    picker.empty = W.Caption(picker, "No matches in the guild roster.", 13, 76, 11, "muted")

    local function step(amount)
        picker.offset = picker.offset + amount
        showRows(picker, group.state[picker.kind])
    end
    picker:SetScript("OnMouseWheel", function(_, amount) step(-amount) end)
    picker.previous = W.At(W.IconButton(picker, 22, 23, "Up", function() step(-1) end, "Previous results"), picker, 289, 68)
    picker.next = W.At(W.IconButton(picker, 22, 23, "Down", function() step(1) end, "Next results"), picker, 289, 233)
    for index = 1, 7 do
        local row = W.At(W.Button(picker, 270, 24, "", function(self)
            if not self.entry then return end
            toggle(group.state[picker.kind], self.entry.key)
            group.onChange()
        end, false, "field"), picker, 12, 68 + (index - 1) * 27)
        PlayerTooltip.Attach(row, function(self)
            if picker.kind == "members" and self.entry then return Guild.raidMembers[self.entry.key] end
        end, "ANCHOR_RIGHT")
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", 9, 0)
        row.label:SetWidth(236)
        row.label:SetWordWrap(false)
        row.check = W.Icon(row, "Check", 13, "accent")
        row.check:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", picker:GetScript("OnMouseWheel"))
        picker.rows[index] = row
    end
    picker.clear = W.At(W.Button(picker, 109, 24, "Clear selection", function()
        group.state[picker.kind] = {}
        group.onChange()
    end, false, "quiet"), picker, 12, 267)
    picker:SetScript("OnHide", function(self) self.search:ClearFocus() end)
    return picker
end

local function openPicker(group, owner, kind, title)
    local picker = group.picker
    local open = picker and W.openMenu == picker and picker.kind == kind
    W.CloseMenu()
    if open then return end
    if not picker then
        picker = createPicker(group)
        group.picker = picker
    end
    picker.kind, picker.offset = kind, 1
    picker.title:SetText(title)
    picker:ClearAllPoints()
    picker:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -5)
    picker.search:SetText("")
    refreshPicker(group)
    W.openMenu = picker
    picker:Show()
end

local function createPriority(group)
    local button = CreateFrame("Button", nil, group)
    button:SetSize(68, 23)
    button.check = W.Panel(button, 22, 22, "field", "check", "fieldEdge")
    button.check:SetPoint("LEFT", button, "LEFT")
    button.check.nativeKind = "checkbox"
    button.check:EnableMouse(false)
    button.tick = W.Icon(button.check, "Check", 15, "accent")
    button.tick:SetPoint("CENTER")
    button.label = W.Text(button, "Prio", 14, "text", nil, "semibold")
    button.label:SetPoint("LEFT", button.check, "RIGHT", 7, 0)
    button:SetScript("OnClick", function()
        group.state.priority = not group.state.priority
        group.onChange()
    end)
    W.Tooltip(button, function()
        return string.format("Adds %d points for each available Tank or Healer.\nEach character receives one bonus.",
            TTR.HeatmapScoring.Current().priority)
    end)
    return button
end

function Filters.Create(parent, x, y, width, onChange)
    local group = CreateFrame("Frame", nil, parent)
    group:SetSize(width, 24)
    W.At(group, parent, x, y)
    group.state, group.onChange, group.roleButtons = FilterModel.New(), onChange, {}
    group.ranks = W.At(W.Button(group, 84, 23, "Ranks", function(owner)
        openPicker(group, owner, "ranks", "Guild ranks")
    end, false, "field"), group, 0, 0)
    group.members = W.At(W.Button(group, 88, 23, "Players", function(owner)
        openPicker(group, owner, "members", "Guild players")
    end, false, "field"), group, 91, 0)
    for index, role in ipairs(TTR.Roles) do
        local label = TTR.RoleNames[role]
        local button = W.At(W.Button(group, 54, 23, label, function()
            toggle(group.state.roles, role)
            group.onChange()
        end, false, "pill", 11), group, 198 + (index - 1) * 60, 0)
        group.roleButtons[role] = button
    end
    local lastRole = group.roleButtons[TTR.Roles[#TTR.Roles]]
    group.duration = W.Select(group, 64, W.DurationOptions, defaultDuration, onChange, 23, nil,
        "Time slot length.\nOnly players available for the full slot count.")
    group.duration:SetPoint("TOPLEFT", lastRole, "TOPRIGHT", 11, 0)
    group.priority = createPriority(group)
    group.priority:SetPoint("TOPLEFT", group.duration, "TOPRIGHT", 12, 0)
    group.clear = W.Button(group, 59, 23, "Reset", function()
        W.CloseMenu()
        group.state = FilterModel.New()
        group.duration:SetValue(defaultDuration)
        group.onChange()
    end, false, "quiet", 11, false)
    group.clear:SetPoint("TOPRIGHT", group, "TOPRIGHT")
    group:SetScript("OnHide", function()
        if W.openMenu and (W.openMenu == group.picker or W.openMenu == group.duration.menu) then W.CloseMenu() end
    end)
    return group
end

function Filters.Refresh(group)
    if group.guild ~= Guild.key then
        if group.picker and W.openMenu == group.picker then W.CloseMenu() end
        group.state, group.guild = FilterModel.New(), Guild.key
    end
    local rankCount, memberCount = count(group.state.ranks), count(group.state.members)
    group.ranks.label:SetText(rankCount > 0 and ("Ranks (" .. rankCount .. ")") or "Ranks")
    group.members.label:SetText(memberCount > 0 and ("Players (" .. memberCount .. ")") or "Players")
    mark(group.ranks, rankCount > 0)
    mark(group.members, memberCount > 0)
    for role, button in pairs(group.roleButtons) do
        mark(button, group.state.roles[role])
        button:SetEnabled(Guild.me ~= nil)
    end
    group.ranks:SetEnabled(Guild.me ~= nil)
    group.members:SetEnabled(Guild.me ~= nil)
    local priority = group.state.priority
    local hasGuild = Guild.me ~= nil
    group.priority:SetEnabled(hasGuild)
    group.priority.check.checked = priority
    group.priority.check.edge = priority and "accent" or "fieldEdge"
    W.Paint(group.priority.check)
    group.priority.tick:SetShown(priority and not group.priority.check.nativePainted)
    W.Color(group.priority.label, not hasGuild and "muted" or priority and "accent" or "text")

    local active = rankCount > 0 or memberCount > 0 or next(group.state.roles) ~= nil or priority or group.duration.value ~= defaultDuration
    group.clear.fill = active and "logo" or "shell"
    group.clear.edge = active and "accent" or "buttonEdge"
    W.Color(group.clear.label, active and "accent" or "muted")
    group.clear:SetEnabled(active)
    W.Paint(group.clear)
    if group.picker and W.openMenu == group.picker then refreshPicker(group) end
end
