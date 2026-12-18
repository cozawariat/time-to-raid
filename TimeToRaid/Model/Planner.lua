local _, TTR = ...
local Date, Planner = TTR.Date, { MaxSlotOptions = 5 }
TTR.Planner = Planner
local Daily, Zone, Roles = TTR.DailyAvailability, TTR.TimeZone, TTR.PlayerRoles
local Scoring = TTR.HeatmapScoring

local function interval(entry, started, duration, firstMinute, lastMinute, sameDay)
    if not entry or entry.level == 0 then return end
    local first = math.max(firstMinute, started)
    if entry.duration == 0 then
        if sameDay and first <= lastMinute then return first, lastMinute, entry end
        return
    end
    local last = math.min(lastMinute, started + entry.duration - duration)
    if first <= last then return first, last, entry end
end

local function event(events, minute, count, weight, high)
    local delta = events[minute]
    if not delta then
        delta = { 0, 0, 0 }
        events[minute] = delta
    end
    delta[1] = delta[1] + count
    delta[2] = delta[2] + weight
    delta[3] = delta[3] + high
end

local function range(events, first, last, level, weights, roleBonus, sign)
    local weight = (weights[level] + roleBonus) * sign
    local high = level >= 3 and sign or 0
    event(events, first, sign, weight, high)
    event(events, last + 1, -sign, -weight, -high)
end

local function windows(profile, day, duration, firstMinute, lastMinute)
    local zone = profile.zone
    local excluded = profile.excluded
    local override = Daily.Override(profile, day)
    if excluded[day] or override == 0 then return end

    local nextDay = Zone.Absolute(zone, day + 1, 0)
    firstMinute = math.max(firstMinute, Zone.Absolute(zone, day, 0))
    local cutoff = (excluded[day + 1] or Daily.Override(profile, day + 1) == 0) and duration or 1
    lastMinute = math.min(lastMinute, nextDay - cutoff)
    if firstMinute > lastMinute then return end
    local today = Daily.Entry(profile, day)
    local todayFirst, todayLast, todayEntry
    if today then
        todayFirst, todayLast, todayEntry = interval(today, Zone.Absolute(zone, day, today.start),
            duration, firstMinute, lastMinute, true)
    end
    local previousFirst, previousLast, previousEntry
    local previousDay = day - 1
    if not Daily.Times(profile, day) and not excluded[previousDay] and Daily.Override(profile, previousDay) ~= 0 then
        local previous = Daily.Times(profile, previousDay) and Daily.Entry(profile, previousDay) or
            profile.days[Date.Weekday(previousDay)]
        if previous and previous.level > 0 then
            previous = Daily.WithLevel(previous, override)
            previousFirst, previousLast, previousEntry = interval(previous, Zone.Absolute(zone, previousDay, previous.start),
                duration, firstMinute, lastMinute, false)
        end
    end
    return todayFirst, todayLast, todayEntry, previousFirst, previousLast, previousEntry
end

local function addDay(events, profile, day, duration, firstMinute, lastMinute, weights, roleBonus, openingMinutes)
    local todayFirst, todayLast, today, previousFirst, previousLast, previous =
        windows(profile, day, duration, firstMinute, lastMinute)
    if today then
        range(events, todayFirst, todayLast, today.level, weights, roleBonus, 1)
        if openingMinutes then openingMinutes[todayFirst] = true end
    end
    if previous then
        range(events, previousFirst, previousLast, previous.level, weights, roleBonus, 1)
        if openingMinutes then openingMinutes[previousFirst] = true end
    end
    if todayFirst and previousFirst then
        local overlapStart = math.max(todayFirst, previousFirst)
        local overlapEnd = math.min(todayLast, previousLast)
        if overlapStart <= overlapEnd then
            range(events, overlapStart, overlapEnd, math.min(today.level, previous.level), weights, roleBonus, -1)
        end
    end
end

function Planner.ForAttendee(profile, day, duration, start, zone)
    if not profile or not start then return end
    local instant = Zone.Absolute(zone, day, 0) + start
    local ownDay = Zone.Local(profile.zone, instant)
    local _, _, today, _, _, previous = windows(profile, ownDay, duration, instant, instant)
    if previous and (not today or previous.level > today.level) then return previous, ownDay - 1 end
    if today then return today, ownDay end
end

local function planDay(day, duration, roster, profiles, now, fixedMinute, zone, prioritizeRoles, slotWindows)
    local midnight = Zone.Absolute(zone, day, 0)
    local first = fixedMinute and midnight + fixedMinute or math.max(midnight, math.ceil(now / 60))
    local last = fixedMinute and first or Zone.Absolute(zone, day + 1, 0) - 1
    local result = { day = day, count = 0, high = 0, score = 0, missing = 0, overdue = 0, start = fixedMinute }
    local events = {}
    local openingMinutes = slotWindows and {}
    local scoring = Scoring.Current()

    for id in pairs(roster) do
        local profile = profiles[id]
        if not profile then
            result.missing = result.missing + 1
        else
            if now >= profile.updated + profile.interval * TTR.DaySeconds then
                result.overdue = result.overdue + 1
            end
            if first <= last then
                local roles = prioritizeRoles and Roles.Selection(profile)
                local roleBonus = roles and (roles.TANK or roles.HEALER) and scoring.priority or 0
                local from = Zone.Local(profile.zone, first)
                local through = Zone.Local(profile.zone, last)
                for localDay = from, through do
                    addDay(events, profile, localDay, duration, first, last, scoring.weights, roleBonus, openingMinutes)
                end
            end
        end
    end

    local starts = {}
    for minute in pairs(events) do starts[#starts + 1] = minute end
    table.sort(starts)
    local count, score, high = 0, 0, 0
    for index, minute in ipairs(starts) do
        local delta = events[minute]
        count, score, high = count + delta[1], score + delta[2], high + delta[3]
        if score > result.score or (score == result.score and count > result.count) then
            result.start, result.count, result.score, result.high = minute - midnight, count, score, high
        end
        if slotWindows and count > 0 and minute <= last then
            slotWindows[#slotWindows + 1] = {
                first = minute, last = (starts[index + 1] or last + 1) - 1, count = count, score = score, high = high,
                opensAvailability = openingMinutes[minute],
            }
        end
    end
    if result.start then
        result.instant = midnight + result.start
        local _, clock = Zone.Local(zone, result.instant)
        result.clock = clock
    end
    return result
end

function Planner.Day(day, duration, roster, profiles, now, fixedMinute, zone, prioritizeRoles)
    return planDay(day, duration, roster, profiles, now, fixedMinute, zone, prioritizeRoles)
end

function Planner.DaySlots(day, duration, roster, profiles, now, zone, prioritizeRoles)
    local windows = {}
    local best = planDay(day, duration, roster, profiles, now, nil, zone, prioritizeRoles, windows)
    local slots = {}
    best.slots = slots
    if not best.instant then return best end

    table.sort(windows, function(left, right)
        if left.score ~= right.score then return left.score > right.score end
        if left.count ~= right.count then return left.count > right.count end
        return left.first < right.first
    end)

    local midnight = best.instant - best.start
    local seen = {}
    local function add(minute, window)
        local _, clock = Zone.Local(zone, minute)
        if seen[clock] then return end
        seen[clock] = true
        slots[#slots + 1] = {
            instant = minute, start = minute - midnight, clock = clock,
            count = window.count, high = window.high,
        }
    end

    add(best.instant, best)
    -- Keep actual starts. After an availability cutoff, use the next half-hour within the remaining window.
    for _, window in ipairs(windows) do
        local _, clock = Zone.Local(zone, window.first)
        window.halfHour = window.first + (30 - clock % 30) % 30
        local minute = window.opensAvailability and window.first or window.halfHour
        if minute <= window.last then add(minute, window) end
        if #slots == Planner.MaxSlotOptions then break end
    end
    for _, window in ipairs(windows) do
        if #slots == Planner.MaxSlotOptions then break end
        for minute = window.halfHour, window.last, 30 do
            add(minute, window)
            if #slots == Planner.MaxSlotOptions then break end
        end
    end
    table.sort(slots, function(left, right) return left.clock < right.clock end)
    return best
end
