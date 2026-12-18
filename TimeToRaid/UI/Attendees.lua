local _, TTR = ...
local Attendees = {}
TTR.Attendees = Attendees
local W, Date, Theme, Planner = TTR.W, TTR.Date, TTR.Theme, TTR.Planner
local Zone = TTR.TimeZone
local Roles, RoleIcons = TTR.PlayerRoles, TTR.RoleIcons
local PlayerTooltip = TTR.PlayerTooltip
local headerHeight, rowHeight = 26, 26
local fontSize, classSize, roleSize, roleGap = 13, 22, 18, 3
local scrollInset, removeInset = 36, 32
local tooltipLimit = 10
local displayTime = PlayerTooltip.TimeText

local function collect(roster, profiles, day, duration, start, replies, zone)
    local items = {}
    local instant = start and Zone.Absolute(zone, day, 0) + start
    local viewerZone = Zone.Current()
    local viewerDay = instant and Zone.Local(viewerZone, instant)
    for id, member in pairs(roster) do
        if not replies or replies[id] and replies[id].answer == "yes" then
            local profile = profiles[id]
            local match, sourceDay = Planner.ForAttendee(profile, day, duration, start, zone)
            if replies or match then
                sourceDay = sourceDay or (profile and instant and Zone.Local(profile.zone, instant))
                local entry = match or (sourceDay and TTR.DailyAvailability.Entry(profile, sourceDay))
                local level = entry and entry.level
                local time
                if entry and level > 0 then
                    local date, clock = Zone.Local(viewerZone, Zone.Absolute(profile.zone, sourceDay, entry.start))
                    time = Date.StartAndDuration(clock, entry.duration)
                    if date < viewerDay then time = time .. " (prev.)" end
                    if date > viewerDay then time = time .. " (next)" end
                end
                items[#items + 1] = {
                    member = member,
                    name = member.name:match("^[^-]+") or member.name,
                    roles = Roles.Selection(profile),
                    level = level,
                    time = time,
                    description = not replies and (TTR.Likelihoods[level] or "No availability submitted") or nil,
                }
            end
        end
    end
    table.sort(items, function(a, b)
        if not replies and a.level ~= b.level then return a.level > b.level end
        return a.member.name < b.member.name
    end)
    return items
end

local function showTooltip(owner, title, caption, items, empty)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(caption, 1, 1, 1)
    if #items == 0 then GameTooltip:AddLine(empty, 0.75, 0.75, 0.75) end
    for index = 1, math.min(tooltipLimit, #items) do
        local item = items[index]
        local class = item.member.class
        local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        local r, g, b = Theme.RGB(color or "text")
        local details = item.time and displayTime(item.time) or ""
        if item.description then details = details ~= "" and item.description .. "  ·  " .. details or item.description end
        local dr, dg, db = Theme.RGB(item.description and Theme.LikelihoodColors[item.level] or "muted")
        GameTooltip:AddDoubleLine(item.name, details, r, g, b, dr, dg, db)
    end
    if #items > tooltipLimit then
        GameTooltip:AddLine("+" .. (#items - tooltipLimit) .. " more", 0.75, 0.75, 0.75)
    end
    GameTooltip:Show()
end

function Attendees.ShowDayTooltip(owner, day, duration, result, profiles, roster, zone)
    local items = collect(roster or TTR.Guild.raidMembers, profiles, day, duration, result.start, nil, zone)
    local caption = "Potential attendees"
    if result.clock then caption = caption .. " · " .. Date.StartAndDuration(result.clock, duration) end
    showTooltip(owner, Date.Label(day), caption, items, "Nobody available for this slot.")
end

function Attendees.ShowEventTooltip(owner, raid, replies, profiles)
    local items = collect(TTR.Guild.raidMembers, profiles, raid.day, raid.duration, raid.start, replies)
    local status = raid.status == "scheduled" and "Scheduled" or "Proposed"
    local caption = string.format("%s · %dh · %d going", status, raid.duration / 60, #items)
    showTooltip(owner, TTR.Events.Label(raid), caption, items, "Nobody has signed up.")
end

local function showRows(list)
    local items = list.items
    local maxOffset = math.max(1, #items - #list.rows + 1)
    local scrollable = maxOffset > 1
    local rightInset = scrollable and scrollInset or list.canRemove and removeInset or 0
    local timeWidth = list:GetWidth() - list.timeX - rightInset
    list.timeHeader:SetWidth(timeWidth)
    list.offset = math.max(1, math.min(list.offset, maxOffset))
    list.previous:SetShown(scrollable)
    list.next:SetShown(scrollable)
    list.previous:SetEnabled(list.offset > 1)
    list.next:SetEnabled(list.offset < maxOffset)
    list.empty:SetShown(#items == 0)
    for index, row in ipairs(list.rows) do
        local item = items[list.offset + index - 1]
        row.item = item
        row:SetShown(item and true or false)
        if item then
            local class = item.member.class
            local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
            row.icon:SetShown(coords ~= nil)
            if coords then row.icon:SetTexCoord(unpack(coords)) end
            row.name:SetText(item.name)
            W.Color(row.name, class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] or "text")
            local roleX = list.roleX
            for _, role in ipairs(RoleIcons.Order) do
                local icon = row.roles[role]
                local shown = item.roles ~= nil and item.roles[role] == true
                icon:SetShown(shown)
                if shown then
                    icon:ClearAllPoints()
                    icon:SetPoint("LEFT", row, "LEFT", roleX, 0)
                    roleX = roleX + roleSize + roleGap
                end
            end
            row.noRoles:SetShown(roleX == list.roleX)
            if row.level then
                row.level:SetText(item.description)
                W.Color(row.level, Theme.LikelihoodColors[item.level] or "muted")
            end
            if row.remove then row.remove:SetShown(list.canRemove or false) end
            row.time:SetWidth(timeWidth)
            row.time:SetText(item.time and displayTime(item.time) or "—")
            W.Color(row.time, item.time and "text" or "muted")
        end
        PlayerTooltip.Refresh(row)
    end
end

function Attendees.Create(parent, width, height, emptyCaption, removeAttendee)
    local list = CreateFrame("Frame", nil, parent)
    local capacity = math.max(1, math.floor((height - headerHeight) / rowHeight))
    list:SetSize(width, headerHeight + capacity * rowHeight)
    local nameX, gap = 32, 6
    local roleWidth = #RoleIcons.Order * (roleSize + roleGap) - roleGap
    local levelWidth, timeWidth = 70, 116
    local timeX = width - scrollInset - timeWidth
    local roleX = timeX - gap - roleWidth
    local levelX = roleX - 2 * gap - levelWidth
    local nameWidth = (removeAttendee and roleX or levelX) - gap - nameX
    list.roleX, list.timeX = roleX, timeX
    list.rows, list.offset = {}, 1
    list:EnableMouseWheel(true)
    local function step(amount)
        list.offset = list.offset + amount
        showRows(list)
    end
    W.Line(list, 0, 0, width, 1, "line")
    W.Caption(list, "Player", nameX, 6, fontSize, "text", nameWidth, "semibold")
    W.Caption(list, "Roles", roleX, 6, fontSize, "muted", roleWidth, "semibold")
    if not removeAttendee then
        local likelihoodHeader = W.Caption(list, "Likelihood", levelX, 6, fontSize, "muted", levelWidth + gap, "semibold")
        likelihoodHeader:SetWordWrap(false)
    end
    list.timeHeader = W.Caption(list, "Timeslot", timeX, 6, fontSize, "muted", timeWidth, "semibold")
    list.timeHeader:SetJustifyH("RIGHT")
    list.empty = W.Caption(list, emptyCaption, nameX, headerHeight + 5, fontSize, "muted")
    list.previous = W.At(W.IconButton(list, 15, 20, "Up", function() step(-1) end, "Previous attendee"), list, width - 32, 3)
    list.next = W.At(W.IconButton(list, 15, 20, "Down", function() step(1) end, "Next attendee"), list, width - 15, 3)
    list.previous.icon:SetSize(12, 12)
    list.next.icon:SetSize(12, 12)
    list:SetScript("OnMouseWheel", function(_, delta) step(-delta) end)

    for index = 1, capacity do
        local row = CreateFrame("Frame", nil, list)
        row:SetSize(width, rowHeight - 1)
        W.At(row, list, 0, headerHeight + (index - 1) * rowHeight)
        row:EnableMouse(true)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", list:GetScript("OnMouseWheel"))
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(classSize, classSize)
        row.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.name = W.Text(row, "", fontSize, "text", nameWidth, "semibold")
        row.name:SetPoint("LEFT", row, "LEFT", nameX, 0)
        row.roles = {}
        for _, role in ipairs(RoleIcons.Order) do row.roles[role] = RoleIcons.Create(row, role, roleSize) end
        row.noRoles = W.Text(row, "—", fontSize, "muted", roleWidth)
        row.noRoles:SetPoint("LEFT", row, "LEFT", roleX, 0)
        if removeAttendee then
            row.remove = W.IconButton(row, 22, 22, "Close", function()
                if list.canRemove and row.item then removeAttendee(list.raidID, row.item.member.id) end
            end, "Remove attendee", "quiet", "chipText")
            row.remove.icon:SetSize(15, 15)
            row.remove:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.remove:EnableMouseWheel(true)
            row.remove:SetScript("OnMouseWheel", list:GetScript("OnMouseWheel"))
            row.remove:Hide()
        else
            row.level = W.Text(row, "", fontSize, "muted", levelWidth)
            row.level:SetPoint("LEFT", row, "LEFT", levelX, 0)
            row.level:SetMaxLines(1)
            row.level:SetWordWrap(false)
        end
        row.time = W.Text(row, "", fontSize, "text", timeWidth)
        row.time:SetPoint("LEFT", row, "LEFT", timeX, 0)
        row.time:SetJustifyH("RIGHT")
        row.name:SetMaxLines(1)
        row.time:SetMaxLines(1)
        row.name:SetWordWrap(false)
        row.time:SetWordWrap(false)
        PlayerTooltip.Attach(row, function(self) return self.item and self.item.member, self.item end, "ANCHOR_LEFT")
        list.rows[index] = row
    end
    function list:Update(day, duration, start, profiles, replies, raidID, canRemove, roster, zone)
        self.raidID, self.canRemove = raidID, canRemove
        self.items = collect(roster or TTR.Guild.raidMembers, profiles, day, duration, start, replies, zone)
        local key = raidID or table.concat({ day, start or "", duration }, "/")
        if self.key ~= key then self.key, self.offset = key, 1 end
        showRows(self)
    end
    return list
end
