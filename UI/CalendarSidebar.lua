local _, TTR = ...
local W, Date, Guild = TTR.W, TTR.Date, TTR.Guild
local Attendees, Theme, EventPanel = TTR.Attendees, TTR.Theme, TTR.EventPanel
local Availability = TTR.CalendarAvailability
local TimeSlots = TTR.TimeSlotCarousel
local Zone = TTR.TimeZone
local Sidebar = {}
TTR.CalendarSidebar = Sidebar
Sidebar.Width = 510
local tabsHeight = 50
local margin = 14

local function createPane(side, width, paneTop, bottom)
    local pane = CreateFrame("Frame", nil, side)
    pane:SetSize(width, side:GetHeight() - paneTop - bottom)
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

local function showForecastSlot(view, index)
    local box = view.forecast
    local data = box.slotData
    local result = data.result
    local slot = result.slots[index] or result
    local best = slot.instant == result.instant
    box.selectedSlot = not best and slot or nil
    box.slotTitle:SetText(best and "Best time slot" or "Selected time slot")
    if not Guild.me then box.time:SetText("Join a guild to see availability.")
    elseif not next(data.roster) then box.time:SetText("No members match these filters.")
    elseif slot.clock then box.time:SetText(Date.StartAndDuration(slot.clock, data.duration))
    else box.time:SetText("No matching time slot.") end

    box.count:SetText(tostring(slot.count))
    box.high:SetText(tostring(slot.high))
    box.low:SetText(tostring(slot.count - slot.high))
    TimeSlots.Update(box.carousel, result.slots, index, result.instant)
    box.people:Update(data.day, data.duration, slot.start, data.profiles, nil, nil, nil, data.roster, data.zone)
end

local function createForecast(box, view, width)
    box.slotTitle = W.Caption(box, "Best time slot", 0, 9, 11, "muted", width - 113)
    box.time = W.Caption(box, "", 0, 26, 20, "text", width - 113, "bold")
    box.time:SetWordWrap(false)
    box.carousel = W.At(TimeSlots.Create(box, function(index) showForecastSlot(view, index) end), box, 0, 55)
    box.count = W.Text(box, "", 29, "accent", nil, "bold")
    box.count:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -9)
    local countLabel = W.Text(box, "available", 11, "muted")
    countLabel:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -43)
    local statWidth = width / 3
    W.Line(box, 0, 88, width, 1, "line")
    box.high = stat(box, "High / certain", 0, 97, statWidth)
    box.low = stat(box, "Low / medium", statWidth, 97, statWidth)
    box.missing = stat(box, "Not submitted", statWidth * 2, 97, statWidth)
    box.overdue = W.Text(box, "", 10, "muted")
    box.overdue:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -65)
    box.availability = Availability.Create(box, view)
    local listTop = 139
    local listHeight = box:GetHeight() - listTop - box.availability:GetHeight() - 8
    box.people = W.At(Attendees.Create(box, width, listHeight,
        "Nobody available for this slot."), box, 0, listTop)
end

local function paintTab(button)
    W.Color(button.label, button.active and "accent" or "muted")
    W.Paint(button)
end

function Sidebar.Create(view, width, height, onStep, onTab, essential)
    local side = W.Panel(view, width, height, "sidebar", "sidebar")
    side:SetPoint("TOPRIGHT", view, "TOPRIGHT")
    local tabsTop = essential and 8 or 46
    local paneTop = tabsTop + tabsHeight + 10
    local inside = width - 2 * margin
    local availability = createPane(side, inside, paneTop, margin)
    view.availabilityPane = availability
    if essential then
        view.weekly = TTR.Availability.Create(availability, true)
        view.emptyEvents = W.Caption(side, "No upcoming events.", margin, paneTop + 8, 14, "muted", inside)
        view.emptyEvents:Hide()
    else
        W.Line(side, 0, 0, 1, height, "line")
        view.dateText = W.Caption(side, "", margin, 14, 17, "heading", inside - 133, "bold")
        view.dateText:SetWordWrap(false)
        view.propose = W.At(W.Button(side, 109, 28, "New event", function()
            local slot = view.forecast.selectedSlot
            TTR.Window.OpenProposal(view.day, slot and slot.clock or view.best, view.duration.value,
                slot and slot.instant or view.bestInstant)
        end, true), side, width - 123, 10)
        view.forecast = availability
        createForecast(availability, view, inside)
        view.sectionTitle = W.Caption(side, "", margin, tabsTop + 16, 14, "heading", inside, "semibold")
        view.sectionTitle:Hide()
        view.noHistoricalEvents = W.Caption(side, "Select a day with a raid to see its details.", margin, tabsTop + 8, 12, "muted", inside)
        view.noHistoricalEvents:Hide()
    end
    local events = createPane(side, inside, paneTop, essential and 2 * margin or margin)
    view.invite = EventPanel.Create(events, view, inside, onStep, essential)
    view.availabilityPane:Hide()
    view.invite:Hide()

    view.sidebarTabs = {}
    local tabWidth = inside / 2
    view.tabLine = W.Line(side, margin, tabsTop + tabsHeight, inside, 1, "line")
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
    view.availabilityPane:SetShown(key == "availability")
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

function Sidebar.Forecast(view, result, canSchedule, profiles, now, roster)
    local box = view.forecast
    Availability.Refresh(box.availability, view.day)
    local duration = view.duration.value
    local bestIndex, selectedIndex = 1, nil
    local previous, selected = box.slotData, box.selectedSlot
    local selectedInstant = selected and previous.day == view.day and previous.duration == duration and
        previous.zone == view.zone and selected.instant
    for index, slot in ipairs(result.slots) do
        if slot.instant == result.instant then bestIndex = index end
        if slot.instant == selectedInstant then selectedIndex = index end
    end
    box.slotData = { result = result, day = view.day, duration = duration, zone = view.zone, profiles = profiles, roster = roster }
    box.missing:SetText(tostring(result.missing))
    box.overdue:SetText(result.overdue > 0 and result.overdue .. " updates due" or "")
    showForecastSlot(view, selectedIndex or bestIndex)
    local today = Zone.Today(view.zone, now)
    view.propose:SetEnabled(canSchedule and view.day >= today and view.day <= today + TTR.FutureDays)
end
