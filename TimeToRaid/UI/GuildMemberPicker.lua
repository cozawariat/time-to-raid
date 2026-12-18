local _, TTR = ...
local W, Guild, Sync, Events = TTR.W, TTR.Guild, TTR.Sync, TTR.Events
local PlayerTooltip = TTR.PlayerTooltip
local GuildMemberPicker = {}
TTR.GuildMemberPicker = GuildMemberPicker

local function showRows(picker)
    local data = TTR.guildData
    local raid = data and data.raids[picker.raidID]
    local replies = raid and data.replies[raid.id] or {}
    local canAdd = Events.CanManage(raid) and Events.IsOpen(raid)
    local last = math.max(1, #picker.matches - #picker.rows + 1)
    picker.offset = math.max(1, math.min(picker.offset, last))
    picker.previous:SetEnabled(picker.offset > 1)
    picker.next:SetEnabled(picker.offset < last)
    picker.empty:SetShown(#picker.matches == 0)
    for index, row in ipairs(picker.rows) do
        local member = picker.matches[picker.offset + index - 1]
        row.member = member
        row:SetShown(member ~= nil)
        if member then
            local registered = replies[member.id] and replies[member.id].answer == "yes"
            local colors = RAID_CLASS_COLORS
            local color = member.class and colors and colors[member.class]
            row.label:SetText(member.name)
            W.Color(row.label, color or "text")
            row.action:SetText(registered and "Registered" or "Add")
            row:SetEnabled(canAdd and not registered)
        end
        PlayerTooltip.Refresh(row)
    end
end

local function filter(picker)
    local query = TTR.Trim(picker.search:GetText()):lower()
    picker.roster, picker.matches = Guild.raidMembers, {}
    for _, member in pairs(picker.roster) do
        if member.name:lower():find(query, 1, true) then picker.matches[#picker.matches + 1] = member end
    end
    table.sort(picker.matches, function(left, right) return left.name < right.name end)
    showRows(picker)
end

local function createPicker()
    local picker = W.Panel(TTR.Window.frame, 418, 330, "panel", "card", "cardEdge")
    picker:SetPoint("CENTER")
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:EnableMouse(true)
    picker:EnableMouseWheel(true)
    picker:Hide()
    W.Caption(picker, "Add guild members", 14, 11, 17, "heading", nil, "bold")
    W.At(W.IconButton(picker, 24, 23, "Close", W.CloseMenu, "Close", "quiet"), picker, 380, 9)
    picker.search = W.At(W.Edit(picker, 390, 28, 80), picker, 14, 43)
    picker.search:SetTextInsets(26, 8, 0, 0)
    local icon = W.Icon(picker.search, "Search", 16, "muted")
    icon:SetPoint("LEFT", picker.search, "LEFT", 7, 0)
    local placeholder = W.Caption(picker.search, "Search level 60 guild members", 27, 6, 12, "muted")
    picker.search:SetScript("OnTextChanged", function(self)
        placeholder:SetShown(self:GetText() == "")
        picker.offset = 1
        filter(picker)
    end)
    picker.rows, picker.matches, picker.offset = {}, {}, 1
    local function step(amount)
        picker.offset = picker.offset + amount
        showRows(picker)
    end
    picker.previous = W.At(W.IconButton(picker, 24, 26, "Up", function() step(-1) end, "Previous members"), picker, 380, 82)
    picker.next = W.At(W.IconButton(picker, 24, 26, "Down", function() step(1) end, "Next members"), picker, 380, 268)
    picker.empty = W.Caption(picker, "No matching guild members.", 20, 91, 12, "muted")
    picker.status = W.Status(picker, 14, 305, 390)
    picker:SetScript("OnMouseWheel", function(_, delta) step(-delta) end)

    for index = 1, 7 do
        local row = W.At(W.Button(picker, 356, 28, "", function(self)
            local member = self.member
            if member and Sync.AddAttendee(picker.raidID, member.id) then
                picker.status:SetText(member.name .. " added.")
            else
                picker.status:SetText("This event is closed or unavailable.")
            end
            showRows(picker)
        end, false, "field"), picker, 14, 81 + (index - 1) * 31)
        row.transparentRow = true
        if row.SetMotionScriptsWhileDisabled then row:SetMotionScriptsWhileDisabled(true) end
        PlayerTooltip.Attach(row, function(self) return self.member end, "ANCHOR_RIGHT")
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.label:SetWidth(253)
        row.label:SetWordWrap(false)
        row.action = W.Text(row, "", 11, "accent", nil, "semibold")
        row.action:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", picker:GetScript("OnMouseWheel"))
        picker.rows[index] = row
    end
    picker:SetScript("OnHide", function(self) self.search:ClearFocus() end)
    return picker
end

function GuildMemberPicker.Open(raidID)
    local raid = TTR.guildData and TTR.guildData.raids[raidID]
    if not Events.CanManage(raid) or not Events.IsOpen(raid) then return end
    W.CloseMenu()
    local picker = GuildMemberPicker.picker
    if not picker then
        picker = createPicker()
        GuildMemberPicker.picker = picker
    end
    picker.raidID = raidID
    picker.status:SetText("")
    picker.search:SetText("")
    filter(picker)
    W.openMenu = picker
    picker:Show()
    picker.search:SetFocus()
end

function GuildMemberPicker.Refresh()
    local picker = GuildMemberPicker.picker
    if not picker or W.openMenu ~= picker then return end
    if picker.roster ~= Guild.raidMembers then filter(picker)
    else showRows(picker) end
end
