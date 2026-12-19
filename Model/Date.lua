local _, TTR = ...
local Date = {}
TTR.Date = Date

Date.Months = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
Date.Weekdays = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }

local monthDays = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

function Date.MonthDays(year, month)
    local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
    return month == 2 and leap and 29 or monthDays[month]
end

local function daysBeforeYear(year)
    local prior = year - 1
    return 365 * prior + math.floor(prior / 4) - math.floor(prior / 100) + math.floor(prior / 400)
end

function Date.Day(year, month, day)
    if not TTR.Int(year, 1970, 2199) or not TTR.Int(month, 1, 12) then return end
    if not TTR.Int(day, 1, Date.MonthDays(year, month)) then return end
    local ordinal = daysBeforeYear(year) - daysBeforeYear(1970) + day - 1
    for index = 1, month - 1 do ordinal = ordinal + Date.MonthDays(year, index) end
    return ordinal
end

function Date.Parts(day)
    return date("!*t", day * TTR.DaySeconds)
end

function Date.Today()
    return math.floor(TTR.Now() / TTR.DaySeconds)
end

function Date.Weekday(day)
    return (day + 3) % 7 + 1
end

function Date.OffsetMonth(year, month, offset)
    local step = year * 12 + month - 1 + offset
    return math.floor(step / 12), step % 12 + 1
end

function Date.MonthGrid(year, month)
    local first = Date.Day(year, month, 1)
    local leading = Date.Weekday(first) - 1
    local days = Date.MonthDays(year, month)
    return first - leading, math.ceil((leading + days) / 7), first, first + days - 1
end

function Date.Key(day)
    local p = Date.Parts(day)
    return string.format("%04d-%02d-%02d", p.year, p.month, p.day)
end

function Date.Label(day, withYear)
    local p = Date.Parts(day)
    local label = string.format("%s, %d %s", Date.Weekdays[Date.Weekday(day)], p.day, Date.Months[p.month])
    return withYear and label .. " " .. p.year or label
end

function Date.ClockFormat()
    return TTR.db and TTR.db.timeFormat == 12 and 12 or 24
end

local function twelveHour(hour)
    return (hour - 1) % 12 + 1, hour < 12 and "AM" or "PM"
end

function Date.ClockHour(hour)
    if Date.ClockFormat() == 12 then return string.format("%d %s", twelveHour(hour)) end
    return string.format("%02d", hour)
end

function Date.Clock(minute)
    minute = minute % 1440
    local hour = math.floor(minute / 60)
    if Date.ClockFormat() == 12 then
        local displayHour, period = twelveHour(hour)
        return string.format("%d:%02d %s", displayHour, minute % 60, period)
    end
    return string.format("%02d:%02d", hour, minute % 60)
end

function Date.StartAndDuration(start, duration)
    local length = duration == 0 and "∞" or string.format("%dh", duration / 60)
    return Date.Clock(start) .. " +" .. length
end

function Date.Absolute(day, minute)
    return day * TTR.DaySeconds + minute * 60
end
