return function(runtime, client, peer)
    local addon, env = client.namespace, client.env
    local publisher, model, date = addon.CalendarPublisher, addon.GameCalendar, addon.Date
    local day = date.Today() + 1
    local base = date.Parts(day)
    local stock, changes = {}, {}
    local draft, hardware, deferOpen, opened, pending = nil, false, false, nil, false
    local editorVisible = false
    local function click(button)
        hardware = true
        button:Click()
        hardware = false
        runtime.Advance()
    end
    local function month(offset)
        local year, current = date.OffsetMonth(base.year, base.month, offset)
        return { year = year, month = current }
    end
    local function events(offset, monthDay)
        local parts = month(offset)
        local candidates = {}
        for _, event in ipairs(stock) do
            local stamp = event.startTime
            if stamp.year == parts.year and stamp.month == parts.month and stamp.monthDay == monthDay then
                candidates[#candidates + 1] = event
            end
        end
        return candidates
    end
    local function find(id)
        for _, record in ipairs(stock) do
            if record.eventID == id then
                local start = record.startTime
                local offset = (start.year - base.year) * 12 + start.month - base.month
                for index, event in ipairs(events(offset, start.monthDay)) do
                    if event == record then return { offsetMonths = offset, monthDay = start.monthDay, eventIndex = index } end
                end
            end
        end
    end
    local function load(index)
        local event = events(index.offsetMonths, index.monthDay)[index.eventIndex]
        local time = event.startTime
        opened = index
        draft = { id = event.eventID, title = event.title, description = event.description, calendarType = event.calendarType,
            kind = event.eventType, date = { year = time.year, month = time.month, monthDay = time.monthDay,
                hour = time.hour, minute = time.minute } }
    end
    local function write(action)
        assert(hardware, "A native calendar write must run within the user click")
        changes[#changes + 1] = action
    end
    env.C_DateAndTime = { GetServerTimeLocal = function() return runtime.now + 3600 end }
    env.Enum.CalendarEventType = { Raid = 0, Dungeon = 1 }
    env.CalendarCreateEventFrame = { IsVisible = function() return editorVisible end }
    env.C_Calendar = {
        GetMonthInfo = month,
        GetNumDayEvents = function(offset, monthDay) return #events(offset, monthDay) end,
        GetDayEvent = function(offset, monthDay, index) return events(offset, monthDay)[index] end,
        OpenCalendar = function() runtime.Event(client, "CALENDAR_UPDATE_EVENT_LIST") end,
        IsActionPending = function() return pending end,
        IsEventOpen = function() return draft ~= nil end,
        CloseEvent = function() draft, opened = nil, nil end,
        GetEventInfo = function()
            if not draft then return end
            return { title = draft.title, description = draft.description, calendarType = draft.calendarType,
                time = draft.date, eventType = draft.kind }
        end,
        GetEventIndex = function() return opened end,
        GetEventIndexInfo = find,
        CanAddEvent = function() return not pending end,
        CreateGuildSignUpEvent = function() draft = { calendarType = "GUILD_EVENT", date = {} } end,
        EventSetType = function(kind) draft.kind = kind end,
        EventSetTitle = function(name) draft.title = name end,
        EventSetDate = function(month, day, year) draft.date.month, draft.date.monthDay, draft.date.year = month, day, year end,
        EventSetTime = function(hour, minute) draft.date.hour, draft.date.minute = hour, minute end,
        EventSetDescription = function(text) draft.description = text end,
        AddEvent = function()
            write("add")
            stock[#stock + 1] = { eventID = 1949, calendarType = draft.calendarType, eventType = draft.kind,
                title = draft.title, description = draft.description, startTime = draft.date }
            draft = nil
            runtime.Event(client, "CALENDAR_NEW_EVENT", false)
            runtime.Event(client, "CALENDAR_UPDATE_EVENT_LIST")
        end,
        OpenEvent = function(offset, monthDay, index)
            local location = { offsetMonths = offset, monthDay = monthDay, eventIndex = index }
            if deferOpen then env.C_Timer.After(0, function() load(location) end) else load(location) end
            return true
        end,
        EventCanEdit = function() return opened ~= nil end,
        UpdateEvent = function()
            write("update")
            assert(draft.id == stock[1].eventID)
            stock[1].title, stock[1].startTime, stock[1].description = draft.title, draft.date, draft.description
            runtime.Event(client, "CALENDAR_UPDATE_EVENT_LIST")
        end,
        ContextMenuEventCanRemove = function() return opened ~= nil end,
        ContextMenuSelectEvent = function(offset, monthDay, index)
            assert(opened.offsetMonths == offset and opened.monthDay == monthDay and opened.eventIndex == index)
        end,
        ContextMenuEventRemove = function()
            write("remove")
            table.remove(stock, 1)
            draft, opened = nil, nil
            runtime.Event(client, "CALENDAR_UPDATE_EVENT_LIST")
        end,
    }
    publisher.Start()
    local raid = assert(addon.Sync.Propose("Hyjal Summit", day - 1, 23 * 60 + 15, 180, addon.Instances.List("raid")[1]))
    assert(#stock == 0 and not model.IsScheduled(raid))
    addon.Window.ShowRaid(raid)
    local manage = addon.Window.views.calendar.invite.manage
    manage:Click()
    assert(not manage.menu.syncCalendar:IsShown())
    click(manage.menu.statusChange)
    assert(raid.status == "scheduled" and stock[1].title == "Hyjal Summit" and changes[1] == "add")
    assert(stock[1].eventType == 0 and stock[1].startTime.monthDay == date.Parts(day).day)
    assert(stock[1].startTime.hour == 0 and stock[1].startTime.minute == 15)
    assert(stock[1].description:find(raid.id, 1, true))
    assert(model.Link(raid.id).nativeID == 1949 and peer.GameCalendar.Link(raid.id).nativeID == 1949)

    manage:Click()
    manage.menu.edit:Click()
    local form = addon.Window.views.raids
    form.date:SetValue(day + 1)
    form.start:SetValue(1080)
    deferOpen = true
    click(form.publish)
    assert(#changes == 1, "Loading an entry in the background cannot write the update")
    manage:Click()
    click(manage.menu.syncCalendar)
    assert(#stock == 1 and changes[2] == "update" and stock[1].startTime.hour == 19)
    assert(model.Link(raid.id).day == day + 1)

    local marker = stock[1].description
    draft, opened = nil, nil
    stock[1].description = "Unrelated event"
    deferOpen = false
    manage:Click()
    click(manage.menu.statusChange)
    assert(#stock == 1 and #changes == 2, "A native entry without this event's marker must stay untouched")
    stock[1].description, draft, opened = marker, nil, nil
    manage:Click()
    click(manage.menu.statusChange)
    assert(changes[3] == "remove" and #stock == 0 and not model.Link(raid.id) and not peer.GameCalendar.Link(raid.id))
    assert(addon.guildData.raids[raid.id].status == "proposed")

    local normalAdd = env.C_Calendar.AddEvent
    env.CALENDAR_ERROR_NO_PERMISSION = "No permission."
    env.C_Calendar.AddEvent = function()
        write("refused")
        runtime.Event(client, "CALENDAR_UPDATE_ERROR", "CALENDAR_ERROR_NO_PERMISSION")
    end
    local otherRaid = assert(addon.Sync.Propose("Onyxia's Lair", day, 720, 120))
    addon.Window.ShowRaid(otherRaid)
    manage:Click()
    click(manage.menu.statusChange)
    assert(otherRaid.status == "scheduled" and not model.Link(otherRaid.id) and #stock == 0)
    assert(changes[4] == "refused" and publisher.messages[otherRaid.id] == "No permission.")
    env.C_Calendar.AddEvent = normalAdd
    manage:Click()
    assert(not manage.menu.syncCalendar:IsShown())
    click(manage.menu.statusChange)
    assert(otherRaid.status == "proposed")
    manage:Click()
    click(manage.menu.statusChange)
    assert(changes[5] == "add" and #stock == 1 and stock[1].eventType == env.Enum.CalendarEventType.Raid)
    stock[2] = { eventID = 1950, calendarType = "GUILD_EVENT", eventType = env.Enum.CalendarEventType.Dungeon,
        title = "Old dungeon", startTime = stock[1].startTime }
    assert(#model.DayEvents(day) == 1)
    assert(not model.FindLinked({ nativeID = 1950, day = day }) and #stock == 2)

    env.C_Calendar.AddEvent = function() write("unconfirmed") end
    local instant = math.floor(runtime.now / 60) + 1
    local missed = assert(addon.Sync.Propose("The Barrow Deeps", math.floor(instant / 1440), instant % 1440, 60))
    addon.Window.ShowRaid(missed)
    manage:Click()
    click(manage.menu.statusChange)
    local attempts = addon.guildData.calendarAttempts
    assert(attempts[missed.id] and not model.Link(missed.id))
    runtime.Advance(65)
    assert(not addon.Events.IsOpen(missed) and not publisher.pending)

    manage:Click()
    assert(manage.menu.syncCalendar:IsShown(), "A past raid can verify a pending publication")
    local writes = #changes
    local calendarClock = env.C_DateAndTime
    env.C_DateAndTime = nil
    click(manage.menu.syncCalendar)
    env.C_DateAndTime = calendarClock
    assert(not attempts[missed.id] and #changes == writes, "Verification uses the saved date and leaves the native calendar intact")
    manage:Click()
    manage.menu.delete:Click()
    click(addon.EventActions.confirmation.confirm)
    assert(not addon.guildData.raids[missed.id])

    local expiredDay = date.Today() - addon.HistoryDays - 1
    addon.guildData.raids.expired = { day = expiredDay }
    attempts.expired = { day = expiredDay }
    attempts.orphan = { day = expiredDay }
    addon.Guild.Prune()
    assert(not addon.guildData.raids.expired and not attempts.expired and not attempts.orphan)
end
