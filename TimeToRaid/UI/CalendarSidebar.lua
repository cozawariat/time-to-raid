local _, TTR = ...
local W, Date, Planner, Guild, Sync = TTR.W, TTR.Date, TTR.Planner, TTR.Guild, TTR.Sync
local Attendees, Theme, Events = TTR.Attendees, TTR.Theme, TTR.Events
local Daily = TTR.DailyAvailability
local Zone = TTR.TimeZone
local Sidebar = {}
TTR.CalendarSidebar = Sidebar
local tabsTop, tabsHeight, paneTop = 46, 50, 106
local margin = 14

local function createPane(side, width)
    local pane = CreateFrame("Frame", nil, side)
    pane:SetSize(width, side:GetHeight() - paneTop - margin)
    return W.At(pane, side, margin, paneTop)
end

local function stat(parent, caption, x, y, width)
    local label = W.Caption(parent, caption, x, y, 11, "muted", width)
    label:SetWordWrap(false)
    label:SetJustifyH("CENTER")
    local value = W.Caption(parent, "", x, y + 18, 13, "text", width, "semibold")
    value:SetJustifyH("CENTER")
    return value
end

local function createForecast(side, view, width)
    local box = createPane(side, width)
    W.Caption(box, "Likelihood for this day", 0, 3, 13, "text", nil, "semibold")
    box.likelihood = W.At(W.LikelihoodChoices(box, function(level)
        Sync.SetDailyLikelihood(view.day, level)
    end), box, 0, 22)
    box.resetLikelihood = W.At(W.Button(box, 97, 27, "Use weekly", function()
        Sync.ResetDailyAvailability(view.day)
    end, false, "quiet"), box, width - 97, 22)
    box.dailyStatus = W.Caption(box, "", 0, 54, 11, "muted", width)
    W.Caption(box, "Start time", 0, 76, 11, "muted")
    W.Caption(box, "Available for", 146, 76, 11, "muted")
    box.dailyStart = W.At(TTR.TimePicker.Field(box, 126, 27, function(start)
        Sync.SetDailyTime(view.day, "start", start)
    end), box, 0, 94)
    box.dailyDuration = W.At(W.AvailabilityDurationChoices(box, function(duration)
        Sync.SetDailyTime(view.day, "duration", duration)
    end), box, 146, 94)
    W.Line(box, 0, 135, width, 1, "line")

    local overviewTop = 145
    local slot = CreateFrame("Frame", nil, box)
    slot:SetSize(width - 113, 48)
    W.At(slot, box, 0, overviewTop + 9)
    slot:EnableMouse(true)
    W.Caption(slot, "Best time slot", 0, 0, 11, "muted", width - 113)
    box.time = W.Caption(slot, "", 0, 17, 20, "text", width - 113, "bold")
    box.time:SetWordWrap(false)
    box.alternatives = {}
    slot:SetScript("OnEnter", function(self)
        if #box.alternatives == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Other available time slots")
        for _, alternative in ipairs(box.alternatives) do
            GameTooltip:AddDoubleLine(alternative.time, alternative.count .. " available", 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    local function hideTooltip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
    slot:SetScript("OnLeave", hideTooltip)
    slot:SetScript("OnHide", hideTooltip)
    box.count = W.Text(box, "", 29, "accent", nil, "bold")
    box.count:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -(overviewTop + 9))
    local countLabel = W.Text(box, "available", 11, "muted")
    countLabel:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -(overviewTop + 43))
    local statWidth = width / 3
    W.Line(box, 0, overviewTop + 72, width, 1, "line")
    box.high = stat(box, "High / certain", 0, overviewTop + 81, statWidth)
    box.low = stat(box, "Low / medium", statWidth, overviewTop + 81, statWidth)
    box.missing = stat(box, "Not submitted", statWidth * 2, overviewTop + 81, statWidth)
    box.overdue = W.Text(box, "", 10, "muted")
    box.overdue:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -(overviewTop + 56))
    local listTop = overviewTop + 123
    box.people = W.At(Attendees.Create(box, width, box:GetHeight() - listTop,
        "Nobody available for this slot."), box, 0, listTop)
    return box
end

local function createEvents(side, view, width, onStep)
    local box = createPane(side, width)
    local body = CreateFrame("Frame", nil, box)
    body:SetAllPoints()
    box.body = body
    local headerHeight, padding = 116, 11
    local outline = 2
    local header = W.At(W.Panel(body, width, headerHeight, "shell", "flat", "proposed"), body, 0, 0)
    header.borderOverride = outline
    box.header = header
    box.headerArt = W.InstanceArt(header, outline, 0.86, 0.41)
    box.manage = W.At(W.Button(header, 72, 23, "Manage", function(self)
        TTR.EventActions.Open(self, view.selectedRaid)
    end, false, "quiet"), header, width - 72 - padding, 8)
    box.previous = W.At(W.IconButton(header, 21, 21, "Left", function() onStep(-1) end, "Previous event"),
        header, width - 162 - padding, 9)
    box.next = W.At(W.IconButton(header, 21, 21, "Right", function() onStep(1) end, "Next event"),
        header, width - 98 - padding, 9)
    box.position = W.Caption(header, "", width - 141 - padding, 12, 10, "text", 43, "semibold")
    box.position:SetJustifyH("CENTER")

    local textWidth = width - 2 * padding
    box.name = W.Caption(header, "", padding, 35, 18, "text", textWidth, "bold")
    box.name:SetWordWrap(false)
    box.dot = W.Dot(header, padding, 18, 6, "proposed")
    box.kind = W.Caption(header, "", padding + 11, 14, 11, "proposed", textWidth - 179, "semibold")
    box.kind:SetWordWrap(false)
    box.time = W.Caption(header, "", padding, 63, 11, "text", textWidth)
    box.time:SetWordWrap(false)
    box.summary = W.Caption(header, "", padding, 87, 11, "text", textWidth - 148)
    box.summary:SetWordWrap(false)
    box.roles = TTR.EventRoster.Create(header, width - padding - 135, 82)
    local footerTop, listTop = box:GetHeight() - 48, headerHeight + 10
    W.Line(body, 0, footerTop - 9, width, 1, "line")
    box.people = W.At(Attendees.Create(body, width, footerTop - 14 - listTop,
        "Nobody has signed up.", Sync.RemoveAttendee), body, 0, listTop)

    box.confirm = W.At(W.Button(body, 95, 29, "Going", function()
        Sync.Reply(view.selectedRaid, "yes")
    end, true), body, 0, footerTop)
    box.decline = W.At(W.Button(body, 100, 29, "Can't attend", function()
        Sync.Reply(view.selectedRaid, "no")
    end), body, 101, footerTop)
    box.add = W.At(W.Button(body, 110, 29, "Add attendee", function()
        TTR.GuildMemberPicker.Open(view.selectedRaid)
    end, false, "quiet"), body, width - 110, footerTop)
    box.response = W.Caption(body, "", 0, footerTop + 33, 10, "muted", width)
    box.response:SetWordWrap(false)
    return box
end

local function paintTab(button)
    W.Color(button.label, button.active and "accent" or "muted")
    W.Paint(button)
end

function Sidebar.Create(view, width, height, onStep, onTab)
    local side = W.Panel(view, width, height, "sidebar", "sidebar")
    side:SetPoint("TOPRIGHT", view, "TOPRIGHT")
    W.Line(side, 0, 0, 1, height, "line")
    local inside = width - 2 * margin
    view.dateText = W.Caption(side, "", 14, 14, 17, "heading", inside - 133, "bold")
    view.dateText:SetWordWrap(false)
    view.propose = W.At(W.Button(side, 109, 28, "New event", function()
        TTR.Window.OpenProposal(view.day, view.best, view.duration.value, view.bestInstant)
    end, true), side, width - 123, 10)
    view.forecast = createForecast(side, view, inside)
    view.invite = createEvents(side, view, inside, onStep)
    view.forecast:Hide()
    view.invite:Hide()

    view.sidebarTabs = {}
    local tabWidth = inside / 2
    view.tabLine = W.Line(side, margin, tabsTop + tabsHeight, inside, 1, "line")
    view.sectionTitle = W.Caption(side, "", margin, tabsTop + 16, 14, "heading", inside, "semibold")
    view.sectionTitle:Hide()
    view.noHistoricalEvents = W.Caption(side, "Select a day with a raid to see its details.", margin, tabsTop + 8, 12, "muted", inside)
    view.noHistoricalEvents:Hide()
    local tabOptions = { { "events", "Events" }, { "availability", "Availability" } }
    for _, option in ipairs(tabOptions) do
        local key, label = option[1], option[2]
        local button = W.Button(side, tabWidth, tabsHeight, label, function() onTab(key) end, false, "flat", 14, "tab")
        button.underline = W.Line(button, 0, tabsHeight - 2, tabWidth, 2, "accent")
        Theme.Bind(button, paintTab)
        view.sidebarTabs[key] = button
    end
    Theme.Bind(view, function()
        local compact = Theme.Palette().compactTabs
        local height = compact and 36 or tabsHeight
        local y = tabsTop + (tabsHeight - height) / 2
        W.At(view.tabLine, side, margin, y + height)
        for index, option in ipairs(tabOptions) do
            local button = view.sidebarTabs[option[1]]
            button:SetHeight(height)
            W.At(button, side, margin + (index - 1) * tabWidth, y)
            W.At(button.underline, button, 0, height - 2)
            W.Paint(button)
        end
    end)
end

function Sidebar.Select(view, key)
    if view.sidebarTab == key then return end
    W.CloseMenu()
    view.sidebarTab = key
    view.invite:SetShown(key == "events")
    view.forecast:SetShown(key == "availability")
    for name, button in pairs(view.sidebarTabs) do
        button.active = name == key
        button.fill = button.active and "panel" or "sidebar"
        paintTab(button)
    end
end

function Sidebar.SetTabs(view, hasEvents, hasAvailability)
    if view.hasSidebarEvents ~= hasEvents or view.hasSidebarAvailability ~= hasAvailability then
        view.hasSidebarEvents, view.hasSidebarAvailability = hasEvents, hasAvailability
        local hasSections = hasEvents or hasAvailability
        local showTabs = hasEvents and hasAvailability
        view.sidebarTabs.events:SetShown(showTabs)
        view.sidebarTabs.availability:SetShown(showTabs)
        view.sectionTitle:SetText(view.sidebarTabs[hasEvents and "events" or "availability"].label:GetText())
        view.sectionTitle:SetShown(hasSections and not showTabs)
        view.tabLine:SetShown(hasSections)
        view.noHistoricalEvents:SetShown(not hasSections)
    end
    local current = view.sidebarTab
    if current == "events" and hasEvents or current == "availability" and hasAvailability then return end
    if hasEvents then Sidebar.Select(view, "events")
    elseif hasAvailability then Sidebar.Select(view, "availability")
    else Sidebar.Select(view, nil)
    end
end

local function refreshDailyAvailability(box, day)
    local profile = TTR.character.profile
    local override = Daily.Override(profile, day)
    local entry = Daily.Entry(profile, day)
    local level = entry and entry.level or 0
    local editable = Daily.CanEdit(profile, day)
    local custom = override ~= nil or Daily.Times(profile, day) ~= nil or profile and profile.excluded[day]
    local timingEnabled = editable and level > 0
    local clock = TTR.TimePicker.clock
    if not timingEnabled and clock and W.openMenu == clock and clock.control == box.dailyStart then W.CloseMenu() end
    box.likelihood:SetEnabled(editable)
    box.likelihood:SetValue(level)
    box.resetLikelihood:SetEnabled(editable and custom and true or false)
    box.dailyStart:SetValue(entry and entry.start or 1200)
    box.dailyStart:SetEnabled(timingEnabled)
    box.dailyStart.icon:SetAlpha(timingEnabled and 1 or 0.48)
    box.dailyDuration:SetEnabled(timingEnabled)
    box.dailyDuration:SetValue(entry and entry.duration or 180)

    if not profile then
        box.dailyStatus:SetText("Save your schedule in Availability & Roles.")
    elseif day < Zone.Today() then
        box.dailyStatus:SetText("This date has passed.")
    elseif not editable then
        box.dailyStatus:SetText("Choose a date within the next year.")
    else
        box.dailyStatus:SetText((custom and "This day · " or "Weekly setting · ") .. TTR.Likelihoods[level])
    end
end

function Sidebar.Forecast(view, result, canSchedule, profiles, now, roster)
    local box = view.forecast
    refreshDailyAvailability(box, view.day)
    local duration = view.duration.value
    if not Guild.me then box.time:SetText("Join a guild to see availability.")
    elseif not next(roster) then box.time:SetText("No members match these filters.")
    elseif result.clock then box.time:SetText(Date.StartAndDuration(result.clock, duration))
    elseif view.day < Zone.Today(view.zone) then box.time:SetText("Date has passed.")
    else box.time:SetText("No matching time slot.") end

    box.count:SetText(tostring(result.count))
    box.high:SetText(tostring(result.high))
    box.low:SetText(tostring(result.count - result.high))
    box.missing:SetText(tostring(result.missing))
    box.overdue:SetText(result.overdue > 0 and result.overdue .. " updates due" or "")
    box.alternatives = {}
    local nextDay = Zone.Absolute(view.zone, view.day + 1, 0)
    for _, offset in ipairs({ -30, 30 }) do
        local start = result.start and result.start + offset
        local instant = result.instant and result.instant + offset
        local match = start and start >= 0 and instant < nextDay and instant * 60 >= now and
            Planner.Day(view.day, duration, roster, profiles, now, start, view.zone)
        if match and match.count > 0 then
            box.alternatives[#box.alternatives + 1] = { time = Date.StartAndDuration(match.clock, duration), count = match.count }
        end
    end

    box.people:Update(view.day, duration, result.start, profiles, nil, nil, nil, roster, view.zone)
    local today = Zone.Today(view.zone)
    view.propose:SetEnabled(canSchedule and view.day >= today and view.day <= today + TTR.FutureDays)
end

function Sidebar.Proposal(view, event, index, total, canSchedule, profiles, rosterCount)
    local box = view.invite
    box.body:SetShown(event ~= nil)
    box.headerArt:SetActivity(event and TTR.Instances.ForRaid(event.raid))
    if not event then return end
    local raid, replies = event.raid, event.replies
    local own = replies[TTR.playerID]
    local replyOpen = Events.IsOpen(raid)
    local canManage = canSchedule and Events.CanManage(raid)
    box.header.edge = raid.status
    W.Paint(box.header)
    box.kind:SetText(raid.status == "proposed" and "Proposed raid" or "Scheduled raid")
    W.Color(box.kind, raid.status)
    box.dot.tint = raid.status
    box.dot:SetVertexColor(Theme.RGB(raid.status))
    box.name:SetText(Events.Label(raid))
    local size = TTR.Instances.PlayerLimit(raid)
    local duration = string.format("%dh", raid.duration / 60)
    box.time:SetText(size and string.format("%s · %d players", duration, size) or duration)
    box.summary:SetText(string.format("%d going · %d declined · %d no reply", event.yes, event.no,
        rosterCount - event.yes - event.no))
    box.confirm:SetEnabled(replyOpen and (not own or own.answer ~= "yes"))
    box.decline:SetEnabled(replyOpen and (not own or own.answer ~= "no"))
    local response = replyOpen and "Choose your response" or "Replies closed"
    if own and own.answer == "yes" then response = own.assignedBy and "Added by an organizer" or "You're going"
    elseif own and own.answer == "no" then response = "You declined"
    elseif own and own.answer == "removed" then response = "Removed by an organizer" end
    local nativeStatus = TTR.CalendarPublisher.messages[raid.id]
    local syncMessage, candidates = nil, TTR.guildData.syncCandidates or {}
    if raid.needsApproval then syncMessage = "The event time changed during scheduling. Schedule it again."
    elseif raid.syncConflict then syncMessage = "Concurrent edits resolved. Review the event time."
    elseif candidates[TTR.SyncVersion.Key("R", raid.id)] then
        syncMessage = "A newer guild copy is awaiting confirmation."
    end
    local actionStatus = TTR.EventActions.messages[raid.id]
    box.response:SetText(actionStatus or syncMessage or nativeStatus or (raid.peerCache and response .. " · Guild cache" or response))
    box.manage:SetShown(canManage and true or false)
    box.add:SetShown(canManage and replyOpen and true or false)
    box.previous:SetShown(total > 1)
    box.next:SetShown(total > 1)
    box.position:SetShown(total > 1)
    box.position:SetText(index .. " / " .. total)
    box.people:Update(raid.day, raid.duration, raid.start, profiles, replies, raid.id, canManage and replyOpen)
    TTR.EventRoster.Update(box.roles, box.people.items, size)
end
