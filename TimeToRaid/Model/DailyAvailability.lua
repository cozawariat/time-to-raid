local _, TTR = ...
local Date = TTR.Date
local Daily = {}
TTR.DailyAvailability = Daily

function Daily.Override(profile, day)
    return profile and profile.daily and profile.daily.levels[day]
end

function Daily.Times(profile, day)
    return profile and profile.dailyTimes and profile.dailyTimes.entries[day]
end

function Daily.HasOverride(profile, day)
    if not profile then return false end
    return Daily.Override(profile, day) ~= nil or Daily.Times(profile, day) ~= nil or profile.excluded[day] == true
end

function Daily.WithLevel(entry, level)
    if entry and level ~= nil and level ~= entry.level then
        return { level = level, start = entry.start, duration = entry.duration }
    end
    return entry
end

function Daily.Entry(profile, day)
    if not profile or profile.excluded[day] then return end
    local entry = Daily.WithLevel(profile.days[Date.Weekday(day)], Daily.Override(profile, day))
    local times = Daily.Times(profile, day)
    if not entry or not times then return entry end
    return { level = entry.level, start = times.start or entry.start, duration = times.duration or entry.duration }
end

function Daily.CanEdit(profile, day)
    local today = TTR.TimeZone.Today(profile and profile.zone or TTR.TimeZone.UTC)
    return profile ~= nil and type(day) == "number" and day % 1 == 0 and
        day >= today and day <= today + TTR.FutureDays
end

local function copyRecent(values)
    local copy = {}
    local oldest = Date.Today() - TTR.HistoryDays
    for day, value in pairs(values or {}) do
        if day >= oldest then copy[day] = value end
    end
    return copy
end

function Daily.Marks(snapshot, field)
    if not snapshot then return {} end
    if snapshot.marks then return snapshot.marks end
    local marks = {}
    for day in pairs(snapshot[field] or {}) do marks[day] = { rev = snapshot.rev, peerCache = snapshot.peerCache } end
    return marks
end

function Daily.Prune(snapshot, field, oldest)
    if not snapshot or not snapshot.marks then return end
    for day in pairs(snapshot.marks) do
        if day < oldest then
            snapshot.marks[day], snapshot[field][day] = nil, nil
        end
    end
end

local function edit(snapshot, field, day, value)
    local values = copyRecent(snapshot and snapshot[field])
    local marks = copyRecent(Daily.Marks(snapshot, field))
    local rev = TTR.NextRevision(snapshot and snapshot.rev)
    values[day], marks[day] = value, { rev = rev }
    return { rev = rev, [field] = values, marks = marks }
end

function Daily.Set(profile, day, level)
    profile.daily = edit(profile.daily, "levels", day, level)
    return profile.daily
end

function Daily.SetTime(profile, day, start, duration)
    local value = (start ~= nil or duration ~= nil) and { start = start, duration = duration } or nil
    profile.dailyTimes = edit(profile.dailyTimes, "entries", day, value)
    return profile.dailyTimes
end

local function pack(values, empty, encode)
    local today = Date.Today()
    local oldest, latest = today - TTR.HistoryDays - 1, today + TTR.FutureDays + 1
    local first, last = latest + 1, oldest - 1
    for day in pairs(values) do
        if day >= oldest and day <= latest then
            first, last = math.min(first, day), math.max(last, day)
        end
    end
    if first > last then return today, "" end
    local codes = {}
    for day = first, last do codes[#codes + 1] = values[day] ~= nil and encode(values[day]) or empty end
    return first, table.concat(codes)
end

local function unpackBounds(first, count)
    local today = Date.Today()
    local oldest, latest = today - TTR.HistoryDays - 1, today + TTR.FutureDays + 1
    first = TTR.Int(first, 1, latest + 1)
    if not first or count > TTR.HistoryDays + TTR.FutureDays + 3 or first + count - 1 > latest then return end
    return first, oldest, latest
end

-- A dot means the weekly setting applies.
function Daily.Pack(levels)
    return pack(levels, ".", tostring)
end

function Daily.Unpack(first, codes)
    if type(codes) ~= "string" or codes:find("[^0-4.]") then return end
    local day, oldest, latest = unpackBounds(first, #codes)
    if not day then return end
    local levels = {}
    for index = 1, #codes do
        if day >= oldest and day <= latest then levels[day] = tonumber(codes:sub(index, index)) end
        day = day + 1
    end
    return levels
end

local durationCodes = { [0] = "0", [120] = "1", [180] = "2", [240] = "3", [60] = "4" }
local durations = { ["0"] = 0, ["1"] = 120, ["2"] = 180, ["3"] = 240, ["4"] = 60 }

-- Each date uses three hexadecimal digits for start minutes and one duration code.
function Daily.PackTimes(entries)
    return pack(entries, "....", function(entry)
        local start = entry.start and string.format("%03x", entry.start) or "..."
        return start .. (durationCodes[entry.duration] or ".")
    end)
end

function Daily.UnpackTimes(first, codes)
    if type(codes) ~= "string" or #codes % 4 ~= 0 then return end
    local day, oldest, latest = unpackBounds(first, #codes / 4)
    if not day then return end
    local entries = {}
    for index = 1, #codes, 4 do
        local startCode, durationCode = codes:sub(index, index + 2), codes:sub(index + 3, index + 3)
        local start
        if startCode:match("^%x%x%x$") then start = TTR.Int(tonumber(startCode, 16), 0, 1439) end
        local duration = durations[durationCode]
        if (startCode ~= "..." and not start) or (durationCode ~= "." and duration == nil) then return end
        if day >= oldest and day <= latest and (start or duration) then entries[day] = { start = start, duration = duration } end
        day = day + 1
    end
    return entries
end
