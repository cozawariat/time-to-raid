local addonName, TTR = ...
local W, Date, Planner, Guild = TTR.W, TTR.Date, TTR.Planner, TTR.Guild
local Instances, DayCell, Sidebar = TTR.Instances, TTR.CalendarDay, TTR.CalendarSidebar
local Filters, RosterFilters = TTR.CalendarFilters, TTR.RosterFilters
local Zone, Daily = TTR.TimeZone, TTR.DailyAvailability
local Calendar = {}
TTR.Calendar = Calendar
local sidebarWidth, cellHeight, cellStride = 510, 74, 78
local filtersTop, gridTop = 75, 129

local function setMonth(view, day)
    local p = Date.Parts(day)
    view.year, view.month = p.year, p.month
end

local function stepMonth(view, offset)
    W.CloseMenu()
    view.year, view.month = Date.OffsetMonth(view.year, view.month, offset)
    view.day = Date.Day(view.year, view.month, 1)
    local today = Zone.Today(view.zone)
    local current = Date.Parts(today)
    if current.year == view.year and current.month == view.month then view.day = today end
    view.selectedRaid = nil
    Calendar.Refresh(view)
end

local function selectDay(view, day, eventID)
    W.CloseMenu()
    view.day, view.selectedRaid = day, eventID
    if eventID then Sidebar.Select(view, "events") end
    setMonth(view, day)
    Calendar.Refresh(view)
end

local function markSelectedEventSeen(view, now)
    if view.sidebarTab ~= "events" or not view.currentList then return end
    local raid = view.currentList[view.currentIndex]
    if raid and raid.status == "proposed" and not TTR.character.seen[raid.id] then
        TTR.character.seen[raid.id] = now
        TTR.Notifications.Refresh()
    end
end

local function groupEvents(data, zone)
    local byDay, summaries = {}, {}
    if not data then return byDay, summaries end
    for _, raid in pairs(data.raids) do
        if Instances.IsRaid(raid) then
            local day = Zone.Local(zone, raid.day * 1440 + raid.start)
            local list = byDay[day] or {}
            list[#list + 1] = raid
            byDay[day] = list

            local replies = data.replies[raid.id] or {}
            local yes, no = 0, 0
            for member, reply in pairs(replies) do
                if Guild.raidMembers[member] then
                    if reply.answer == "yes" then yes = yes + 1
                    elseif reply.answer == "no" then no = no + 1 end
                end
            end
            summaries[raid.id] = { raid = raid, yes = yes, no = no, replies = replies }
        end
    end
    for _, list in pairs(byDay) do
        table.sort(list, function(left, right)
            if left.day ~= right.day then return left.day < right.day end
            if left.start ~= right.start then return left.start < right.start end
            return left.id < right.id
        end)
    end
    return byDay, summaries
end

local function showDayTooltip(view, cell)
    local now = TTR.Now()
    local data = TTR.guildData
    local profiles = data and data.profiles or {}
    local duration = view.duration.value
    local roster = view.filteredRoster or Guild.raidMembers
    local result = Planner.Day(cell.day, duration, roster, profiles, now, nil, view.zone, view.filters.state.priority)
    TTR.Attendees.ShowDayTooltip(cell, cell.day, duration, result, profiles, roster, view.zone)
end

local function updateSidebar(view, result, list, summaries, now, profiles, roster)
    local canSchedule = Guild.CanSchedule(Guild.me)
    local isPast = view.day < Zone.Today(view.zone, now)
    Sidebar.SetTabs(view, #list > 0, not isPast)
    view.propose:SetShown(not isPast)
    if not isPast then
        view.best, view.bestInstant = result.clock, result.instant
        Sidebar.Forecast(view, result, canSchedule, profiles, now, roster)
    end
    local _, upcomingIndex = Instances.FirstUpcoming(list, now)
    local index = upcomingIndex or 1
    if view.selectedRaid then
        for position, raid in ipairs(list) do
            if raid.id == view.selectedRaid then
                index = position
                break
            end
        end
    end
    view.currentList, view.currentIndex = list, index
    local raid = list[index]
    view.selectedRaid = raid and raid.id
    markSelectedEventSeen(view, now)
    local rosterCount = 0
    for _ in pairs(Guild.raidMembers) do rosterCount = rosterCount + 1 end
    Sidebar.Proposal(view, raid and summaries[raid.id], index, #list, canSchedule, profiles, rosterCount)
end

function Calendar.Refresh(view)
    local now = TTR.Now()
    local zone = Zone.Current()
    if view.zone ~= zone then
        local raid = TTR.guildData and TTR.guildData.raids[view.selectedRaid]
        if raid then
            view.day = Zone.Local(zone, raid.day * 1440 + raid.start)
            setMonth(view, view.day)
        elseif view.day == Zone.Today(view.zone, now) then
            view.day = Zone.Today(zone, now)
            setMonth(view, view.day)
        end
        view.zone = zone
    end
    local today = Zone.Today(view.zone, now)
    local first, weeks, monthFirst, monthLast = Date.MonthGrid(view.year, view.month)
    view.prev:SetEnabled(monthFirst > today - TTR.HistoryDays)
    view.next:SetEnabled(monthLast < today + TTR.FutureDays)
    view.legend:Layout(gridTop + 6 + weeks * cellStride)
    view.monthText:SetText(Date.Months[view.month] .. " " .. view.year)
    view.dateText:SetText(Date.Label(view.day))

    local profiles = TTR.guildData and TTR.guildData.profiles or {}
    local showDemo = not IsInGuild()
    view.filters:SetShown(not showDemo)
    view.guildNotice:SetShown(showDemo)
    Filters.Refresh(view.filters)
    local roster = RosterFilters.Apply(view.filters.state, Guild.raidMembers, profiles)
    view.filteredRoster = roster
    local byDay, summaries = groupEvents(TTR.guildData, view.zone)
    local duration = view.duration.value
    local prioritizeRoles = view.filters.state.priority
    local ownProfile = TTR.character.profile
    local function forecast(day)
        if day == view.day and day >= today then
            return Planner.DaySlots(day, duration, roster, profiles, now, zone, prioritizeRoles)
        end
        return Planner.Day(day, duration, roster, profiles, now, nil, zone, prioritizeRoles)
    end
    local results, peak = {}, 0
    for day = monthFirst, monthLast do
        local result = forecast(day)
        results[day] = result
        peak = math.max(peak, result.score)
    end
    for index, cell in ipairs(view.cells) do
        local day = first + index - 1
        local result, events = results[day], byDay[day]
        local strength = result and peak > 0 and result.score / peak or 0
        local band = strength >= 0.95 and "heat4" or strength >= 0.76 and "heat3" or
            strength >= 0.60 and "heat2" or "heat1"
        cell:SetShown(index <= weeks * 7)
        DayCell.Update(cell, day, result, events, summaries, band, view.day == day, today,
            Daily.HasOverride(ownProfile, day), now)
    end
    local result = results[view.day]
    if not result and view.day >= today then
        result = forecast(view.day)
    end
    updateSidebar(view, result, byDay[view.day] or {}, summaries, now, profiles, roster)
    TTR.GuildMemberPicker.Refresh()
end

function Calendar.Open(view, day, raidID)
    if day then
        view.day, view.selectedRaid = day, raidID
        if raidID then Sidebar.Select(view, "events") end
        setMonth(view, day)
    end
    Calendar.Refresh(view)
end

local function makeLegend(view, gridLeft, gridRight)
    local legend = CreateFrame("Frame", nil, view)
    legend:SetHeight(20)
    view.legend = legend
    local items = {}
    local function append(region, gap)
        local previous = items[#items]
        region:ClearAllPoints()
        region:SetPoint("LEFT", previous and previous.region or legend, previous and "RIGHT" or "LEFT", gap, 0)
        items[#items + 1] = { region = region, gap = gap }
    end

    append(W.Text(legend, "Lower availability", 11, "muted"), 0)
    for band = 1, 4 do
        append(W.Panel(legend, 10, 10, "heat" .. band, "swatch", "heatEdge"), band == 1 and 9 or 4)
    end
    append(W.Text(legend, "Higher availability", 11, "muted"), 9)
    append(W.Dot(legend, 0, 0, 7, "proposed"), 25)
    append(W.Text(legend, "Proposed", 11, "muted"), 6)
    append(W.Dot(legend, 0, 0, 7, "scheduled"), 17)
    append(W.Text(legend, "Scheduled", 11, "muted"), 6)
    append(W.Panel(legend, 11, 11, "outside", "swatch", "availabilityOverride"), 17)
    append(W.Text(legend, "Overridden availability", 11, "muted"), 6)

    function legend:Layout(y)
        local width = 0
        for _, item in ipairs(items) do
            width = width + item.gap + item.region:GetWidth()
        end
        self:SetWidth(width)
        self:ClearAllPoints()
        self:SetPoint("TOP", view, "TOPLEFT", (gridLeft + gridRight) / 2, -y)
    end
end

function Calendar.Create(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    local gridLeft, cellGap = 18, 5
    local gridRight = parent:GetWidth() - sidebarWidth - gridLeft
    local cellWidth = (gridRight - gridLeft - 6 * cellGap) / 7
    view.zone = Zone.Current()
    view.cells, view.day = {}, Zone.Today(view.zone)
    setMonth(view, view.day)
    view.monthText = W.Caption(view, "", gridLeft, 19, 30, "heading", nil, "display")
    view.filters = Filters.Create(view, gridLeft, filtersTop, gridRight - gridLeft, function() Calendar.Refresh(view) end)
    view.guildNotice = W.Caption(view,
        "|TInterface\\GossipFrame\\AvailableQuestIcon:18:18|t  Demo mode. Join a guild for full access to Time to Raid.",
        gridLeft, filtersTop + 3, 13, "text", gridRight - gridLeft)
    view.duration = view.filters.duration
    view.prev = W.At(W.IconButton(view, 27, 38, "Left", function() stepMonth(view, -1) end, "Previous month"),
        view, gridRight - 61, 17)
    view.next = W.At(W.IconButton(view, 27, 38, "Right", function() stepMonth(view, 1) end, "Next month"),
        view, gridRight - 27, 17)

    local function onClick(cell)
        if cell:IsEnabled() then selectDay(view, cell.day) end
    end
    local function onHover(cell)
        if cell.day >= Zone.Today(view.zone) then showDayTooltip(view, cell) end
    end
    local function onEventClick(raid)
        if raid then selectDay(view, Zone.Local(view.zone, raid.day * 1440 + raid.start), raid.id) end
    end
    local function onEventHover(indicator, raid, replies)
        local profiles = TTR.guildData and TTR.guildData.profiles or {}
        TTR.Attendees.ShowEventTooltip(indicator, raid, replies, profiles)
    end
    for index, weekday in ipairs(Date.Weekdays) do
        local text = W.Caption(view, weekday:sub(1, 3), gridLeft + (index - 1) * (cellWidth + cellGap),
            gridTop - 20, 11, "muted", cellWidth, "semibold")
        text:SetJustifyH("CENTER")
    end
    for index = 1, 42 do
        local column, row = (index - 1) % 7, math.floor((index - 1) / 7)
        view.cells[index] = W.At(DayCell.Create(view, cellWidth, cellHeight, onClick, onHover, onEventClick, onEventHover),
            view, gridLeft + column * (cellWidth + cellGap), gridTop + row * cellStride)
    end
    makeLegend(view, gridLeft, gridRight)
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    if version and version ~= "" then
        local label = W.Text(view, "v" .. version, 10, "muted")
        label:SetPoint("BOTTOMRIGHT", view, "BOTTOMLEFT", gridRight, 10)
    end
    Sidebar.Create(view, sidebarWidth, parent:GetHeight(), function(offset)
        if not view.currentList or #view.currentList < 2 then return end
        W.CloseMenu()
        local index = (view.currentIndex - 1 + offset) % #view.currentList + 1
        view.selectedRaid = view.currentList[index].id
        Calendar.Refresh(view)
    end, function(key)
        Sidebar.Select(view, key)
        markSelectedEventSeen(view, TTR.Now())
    end)
    return view
end
