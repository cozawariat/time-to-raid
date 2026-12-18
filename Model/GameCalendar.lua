local _, TTR = ...
local Date, Instances = TTR.Date, TTR.Instances
local GameCalendar = {}
TTR.GameCalendar = GameCalendar

function GameCalendar.Readable(value)
    return not issecretvalue or not issecretvalue(value)
end
local readable = GameCalendar.Readable

local function number(value)
    return readable(value) and type(value) == "number"
end

function GameCalendar.ServerOffset()
    if not C_DateAndTime then return end
    local now = TTR.Now()
    if C_DateAndTime.GetServerTimeLocal then
        local localTime = C_DateAndTime.GetServerTimeLocal()
        if number(localTime) and math.abs(localTime - now) < TTR.DaySeconds then
            return math.floor(localTime / 60) - math.floor(now / 60)
        end
    end
    local current = C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    if not readable(current) or not current or not (number(current.year) and number(current.month) and
        number(current.monthDay) and number(current.hour) and number(current.minute)) then return end
    local day = Date.Day(current.year, current.month, current.monthDay)
    if not day then return end
    local offset = day * 1440 + current.hour * 60 + current.minute - math.floor(now / 60)
    if math.abs(offset) < 1440 then return offset end
end

function GameCalendar.IsScheduled(raid)
    return Instances.IsRaid(raid) and raid.status == "scheduled"
end

function GameCalendar.WritesDisabled()
    local rule = Enum and Enum.GameRule and Enum.GameRule.IngameCalendarDisabled
    return rule ~= nil and C_GameRules and C_GameRules.IsGameRuleActive and C_GameRules.IsGameRuleActive(rule)
end

function GameCalendar.ServerDay(raid, offset)
    local minute = raid.start + offset
    return raid.day + math.floor(minute / 1440), minute % 1440
end

function GameCalendar.NativeType(raid)
    local types = Enum and Enum.CalendarEventType
    if types and Instances.IsRaid(raid) then return types.Raid end
end

function GameCalendar.Link(id)
    local data = TTR.guildData
    local link = data and Instances.IsRaid(data.raids[id]) and data.calendarLinks and data.calendarLinks[id]
    return link and link.nativeID and link or nil
end

function GameCalendar.DayEvents(day)
    local types = Enum and Enum.CalendarEventType
    if not types then return end
    local month = C_Calendar.GetMonthInfo(0)
    if not readable(month) or not month or not (number(month.year) and number(month.month)) then return end
    local stamp = Date.Parts(day)
    local offset = (stamp.year - month.year) * 12 + stamp.month - month.month
    local count = C_Calendar.GetNumDayEvents(offset, stamp.day)
    if not number(count) then return end
    local events = {}
    for index = 1, count do
        local event = C_Calendar.GetDayEvent(offset, stamp.day, index)
        if not readable(event) or not event then return end
        if not readable(event.calendarType) then return end
        if event.calendarType == "GUILD_EVENT" then
            if not number(event.eventType) then return end
            if event.eventType == types.Raid then
                local when = event.startTime
                if not readable(when) or not when or not number(when.hour) or not number(when.minute) or
                    not readable(event.title) or not number(event.eventID) then return end
                events[#events + 1] = { id = event.eventID, title = event.title, type = event.eventType,
                    minute = when.hour * 60 + when.minute, offset = offset, day = stamp.day, index = index }
            end
        end
    end
    return events
end

function GameCalendar.FindLinked(link)
    local events = GameCalendar.DayEvents(link.day)
    for _, entry in ipairs(events or {}) do
        if entry.id == link.nativeID then return entry end
    end
    local types = Enum and Enum.CalendarEventType
    if not types then return end
    local index = C_Calendar.GetEventIndexInfo and C_Calendar.GetEventIndexInfo(link.nativeID)
    if readable(index) and index and number(index.offsetMonths) and number(index.monthDay) and number(index.eventIndex) then
        local event = C_Calendar.GetDayEvent(index.offsetMonths, index.monthDay, index.eventIndex)
        if readable(event) and event and readable(event.calendarType) and event.calendarType == "GUILD_EVENT" and
            number(event.eventType) and event.eventType == types.Raid and number(event.eventID) and event.eventID == link.nativeID then
            return { id = link.nativeID, offset = index.offsetMonths, day = index.monthDay, index = index.eventIndex }
        end
    end
    return nil, events ~= nil
end
