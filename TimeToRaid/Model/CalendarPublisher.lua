local _, TTR = ...
local Date, Model = TTR.Date, TTR.GameCalendar
local Publisher = { messages = {}, missing = {} }
TTR.CalendarPublisher = Publisher

local apiNames = { "OpenCalendar", "IsActionPending", "CloseEvent", "GetMonthInfo", "GetDayEvent",
    "GetNumDayEvents", "GetEventInfo", "CanAddEvent", "CreateGuildSignUpEvent", "EventSetType", "EventSetTitle",
    "EventSetDate", "EventSetTime", "EventSetDescription", "AddEvent" }

function Publisher.Available()
    if not C_Calendar or Model.WritesDisabled() then return false end
    for _, name in ipairs(apiNames) do if not C_Calendar[name] then return false end end
    return true
end

local function status(id, message)
    Publisher.messages[id] = message
    TTR.Changed()
end

local function marker(id)
    return "[TimeToRaid:" .. id .. "]"
end

local function owns(info, id)
    return Model.Readable(info) and info and Model.Readable(info.calendarType) and info.calendarType == "GUILD_EVENT" and
        Model.Readable(info.description) and type(info.description) == "string" and info.description:find(marker(id), 1, true)
end

local function title(name)
    local limit = 32
    local byte = name:byte(limit)
    while byte and byte >= 128 and byte < 192 do
        limit = limit - 1
        byte = name:byte(limit)
    end
    return name:sub(1, limit - 1)
end

local function target(raid)
    local offset, kind = Model.ServerOffset(), Model.NativeType(raid)
    if not offset or kind == nil then return end
    local day, minute = Model.ServerDay(raid, offset)
    return { day = day, minute = minute, name = title(raid.name), kind = kind }
end

local function matches(desired, entry)
    return entry.title == desired.name and entry.minute == desired.minute and entry.type == desired.kind
end

local function candidate(desired)
    local entries = Model.DayEvents(desired.day)
    if not entries then return nil, false end
    local result
    for _, entry in ipairs(entries) do
        if matches(desired, entry) then
            if result then return nil, true, true end
            result = entry
        end
    end
    return result, true
end

local function attempts()
    local data = TTR.guildData
    data.calendarAttempts = data.calendarAttempts or {}
    return data.calendarAttempts
end

local function gameEditorOpen()
    return CalendarCreateEventFrame and CalendarCreateEventFrame:IsVisible()
end

local function setFields(raid, desired, description)
    local parts = Date.Parts(desired.day)
    C_Calendar.EventSetType(desired.kind)
    C_Calendar.EventSetTitle(desired.name)
    C_Calendar.EventSetDate(parts.month, parts.day, parts.year)
    C_Calendar.EventSetTime(math.floor(desired.minute / 60), desired.minute % 60)
    local duration = string.format("Duration: %d h", raid.duration / 60)
    if description then
        description = description:gsub("^Scheduled with Time to Raid%.\nDuration: %d+ h", "Scheduled with Time to Raid.\n" .. duration)
    else
        description = "Scheduled with Time to Raid.\n" .. duration .. "\n" .. marker(raid.id)
    end
    C_Calendar.EventSetDescription(description)
end

local function prepared(raid, desired, description)
    local ok = pcall(setFields, raid, desired, description)
    if not ok then return false end
    local info = C_Calendar.GetEventInfo()
    if not owns(info, raid.id) or not Model.Readable(info.title) or info.title ~= desired.name or
        not Model.Readable(info.eventType) or info.eventType ~= desired.kind then return false end
    local time = info.time
    if not Model.Readable(time) or not time or not (Model.Readable(time.year) and Model.Readable(time.month) and
        Model.Readable(time.monthDay) and Model.Readable(time.hour) and Model.Readable(time.minute)) then return false end
    return Date.Day(time.year, time.month, time.monthDay) == desired.day and time.hour * 60 + time.minute == desired.minute
end

local function finish(job, message)
    if Publisher.pending ~= job then return end
    Publisher.pending = nil
    if TTR.Guild.key == job.guild then status(job.id, message) end
    C_Timer.After(8, function()
        if Publisher.messages[job.id] == message then status(job.id, nil) end
    end)
end

local function reconcile()
    local job = Publisher.pending
    if not job or TTR.Guild.key ~= job.guild or C_Calendar.IsActionPending() then return end
    if job.action == "create" and job.created then
        local entry = candidate(job.target)
        if entry then
            TTR.Sync.SaveCalendarLink(job.id, entry.id, job.target.day)
            attempts()[job.id] = nil
            finish(job, "Published to WoW Calendar.")
        end
    elseif job.action == "update" and job.calendarChanged then
        for _, entry in ipairs(Model.DayEvents(job.target.day) or {}) do
            if entry.id == job.nativeID and matches(job.target, entry) then
                TTR.Sync.SaveCalendarLink(job.id, entry.id, job.target.day)
                finish(job, "WoW Calendar updated.")
                return
            end
        end
    elseif job.action == "remove" and job.calendarChanged then
        local entry, readable = Model.FindLinked(job.link)
        if readable and not entry then
            TTR.Sync.SaveCalendarLink(job.id)
            finish(job, "Removed from WoW Calendar.")
            if job.after then job.after() end
        end
    end
end

local function submit(job, write)
    job.guild = TTR.Guild.key
    Publisher.pending = job
    status(job.id, "Waiting for WoW Calendar…")
    local ok = pcall(write)
    if not ok then
        if job.action == "create" then attempts()[job.id] = nil end
        finish(job, "WoW Calendar could not save the change.")
        return false
    end
    C_Timer.After(0, reconcile)
    C_Timer.After(12, function()
        if Publisher.pending ~= job then return end
        reconcile()
        if Publisher.pending ~= job then return end
        finish(job, "WoW Calendar did not confirm the change. Use Manage to check or retry.")
        C_Calendar.OpenCalendar()
    end)
    return true
end

local function openMatching(entry, id)
    if not (C_Calendar.OpenEvent and C_Calendar.GetEventIndex) then return end
    local function opened()
        local index = C_Calendar.GetEventIndex()
        if not index or index.offsetMonths ~= entry.offset or index.monthDay ~= entry.day or index.eventIndex ~= entry.index then return end
        return C_Calendar.GetEventInfo()
    end
    local info = opened()
    if owns(info, id) then return info end
    if gameEditorOpen() then return end
    C_Calendar.OpenEvent(entry.offset, entry.day, entry.index)
    info = opened()
    if owns(info, id) then return info end
    return nil, info and true or false
end

local function authorized(raid)
    return Publisher.Available() and raid and TTR.Events.CanManage(raid)
end

local function ready(raid)
    if Publisher.pending and Publisher.pending.guild ~= TTR.Guild.key then Publisher.pending = nil end
    if Publisher.pending or C_Calendar.IsActionPending() then
        status(raid.id, "WoW Calendar is busy. Try again when it finishes.")
        return false
    end
    return true
end

local function locate(raid, link)
    local entry = Model.FindLinked(link)
    if not entry then
        status(raid.id, "Linked WoW event could not be found. Check the game calendar.")
        return
    end
    local info, unowned = openMatching(entry, raid.id)
    if not info then
        status(raid.id, unowned and "This WoW event has a different link." or
            "Waiting for WoW to open the event. Close any open calendar editor, then click again.")
        return
    end
    if not C_Calendar.EventCanEdit or not C_Calendar.EventCanEdit() then
        status(raid.id, "Only a character with WoW Calendar permission can change this entry.")
        return nil, nil, "permission"
    end
    return entry, info
end

function Publisher.Publish(raid, updateOnly)
    if not authorized(raid) then return end
    local id = raid.id
    local link = Model.Link(id)
    local previous = not link and attempts()[id] or nil
    if updateOnly and not (link or previous) then return end
    local verifyOnly = updateOnly and previous ~= nil
    if not verifyOnly and not (Model.IsScheduled(raid) and TTR.Events.IsOpen(raid)) then return end
    if not ready(raid) then return end

    local desired = verifyOnly and previous or target(raid)
    if not desired then return status(id, "WoW Calendar time is unavailable.") end
    if link then
        if not C_Calendar.UpdateEvent then return end
        local entry, info = locate(raid, link)
        if not entry then return end
        if not prepared(raid, desired, info.description) then
            return status(id, "WoW Calendar could not prepare the update.")
        end
        return submit({ id = id, action = "update", nativeID = link.nativeID, target = desired }, C_Calendar.UpdateEvent)
    end
    if not verifyOnly and raid.actor ~= TTR.playerID then
        return status(id, "The event organizer can publish it to WoW Calendar.")
    end
    local checked = previous or desired
    local entry, readable, ambiguous = candidate(checked)
    if entry then
        local info, unowned = openMatching(entry, id)
        if info then
            TTR.Sync.SaveCalendarLink(id, entry.id, checked.day)
            attempts()[id] = nil
            return status(id, "Already published to WoW Calendar.")
        end
        return status(id, unowned and "A different WoW event has this title and time." or
            "Checking the matching WoW event. Try again after it opens.")
    end
    if ambiguous or not readable then return status(id, "WoW Calendar could not verify this date. Check the game calendar.") end
    if previous and (TTR.Now() - previous.sentAt < 20 or not Publisher.receivedCalendar) then
        C_Calendar.OpenCalendar()
        return status(id, "Waiting to verify the previous WoW Calendar request. Try again shortly.")
    end
    if verifyOnly then
        attempts()[id] = nil
        return status(id, "The previous WoW Calendar request did not create an event.")
    end
    if previous and (previous.day ~= desired.day or previous.minute ~= desired.minute or previous.name ~= desired.name) then
        return status(id, "Check the previous publication time in WoW Calendar before publishing this change.")
    end
    if gameEditorOpen() then return status(id, "Close the WoW Calendar editor before publishing.") end
    C_Calendar.CloseEvent()
    if not C_Calendar.CanAddEvent() then return status(id, "WoW Calendar cannot add an event on this character right now.") end
    local opened = pcall(C_Calendar.CreateGuildSignUpEvent)
    if not opened or not prepared(raid, desired) then
        return status(id, "WoW Calendar could not prepare a native guild event.")
    end
    Publisher.receivedCalendar = false
    desired.sentAt = TTR.Now()
    attempts()[id] = desired
    return submit({ id = id, action = "create", target = desired }, C_Calendar.AddEvent)
end

function Publisher.Remove(raid, after)
    local link = raid and Model.Link(raid.id)
    if not link then
        if raid and authorized(raid) and attempts()[raid.id] then
            status(raid.id, "Verify the pending WoW publication in Manage before removing the event.")
            return
        end
        return after()
    end
    if not TTR.Events.CanManage(raid) then return end
    local function leaveNativeEvent()
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("Time to Raid: This character cannot remove the linked WoW Calendar event. Remove it in the game calendar.")
        end
        return after()
    end
    if not Publisher.Available() then return leaveNativeEvent() end
    if not ready(raid) then return end
    if not (C_Calendar.ContextMenuEventRemove and C_Calendar.ContextMenuSelectEvent and C_Calendar.ContextMenuEventCanRemove) then
        return leaveNativeEvent()
    end
    local hit, readable = Model.FindLinked(link)
    if not hit and readable then
        if Publisher.missing[raid.id] and Publisher.receivedCalendar then
            Publisher.missing[raid.id] = nil
            TTR.Sync.SaveCalendarLink(raid.id)
            return after()
        end
        Publisher.missing[raid.id] = true
        Publisher.receivedCalendar = false
        C_Calendar.OpenCalendar()
        return status(raid.id, "The linked event is missing from WoW Calendar. Click again after it refreshes.")
    end
    Publisher.missing[raid.id] = nil
    local entry, _, problem = locate(raid, link)
    if problem == "permission" then return leaveNativeEvent() end
    if not entry then return end
    if not C_Calendar.ContextMenuEventCanRemove(entry.offset, entry.day, entry.index) then
        return leaveNativeEvent()
    end
    C_Calendar.ContextMenuSelectEvent(entry.offset, entry.day, entry.index)
    return submit({ id = raid.id, action = "remove", link = link, after = after }, C_Calendar.ContextMenuEventRemove)
end

function Publisher.Start()
    if not Publisher.Available() then return end
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CALENDAR_NEW_EVENT")
    frame:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
    frame:RegisterEvent("CALENDAR_UPDATE_EVENT")
    frame:RegisterEvent("CALENDAR_ACTION_PENDING")
    frame:RegisterEvent("CALENDAR_UPDATE_ERROR")
    frame:RegisterEvent("CALENDAR_UPDATE_ERROR_WITH_COUNT")
    frame:RegisterEvent("CALENDAR_UPDATE_ERROR_WITH_PLAYER_NAME")
    frame:RegisterEvent("ADDON_ACTION_BLOCKED")
    frame:SetScript("OnEvent", function(_, event, argument)
        if event == "CALENDAR_UPDATE_EVENT_LIST" then Publisher.receivedCalendar = true end
        local job = Publisher.pending
        if not job or TTR.Guild.key ~= job.guild then return end
        if event:find("^CALENDAR_UPDATE_ERROR") or event == "ADDON_ACTION_BLOCKED" and argument == "TimeToRaid" then
            if job.action == "create" then attempts()[job.id] = nil end
            local message = Model.Readable(argument) and _G[argument] or nil
            finish(job, type(message) == "string" and message or "WoW Calendar refused the change.")
            return
        end
        if event == "CALENDAR_NEW_EVENT" and not argument then job.created = true end
        if event == "CALENDAR_UPDATE_EVENT_LIST" or event == "CALENDAR_UPDATE_EVENT" then job.calendarChanged = true end
        C_Timer.After(0, reconcile)
    end)
    C_Timer.After(1, function() C_Calendar.OpenCalendar() end)
end
