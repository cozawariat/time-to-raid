local _, TTR = ...
local Date = TTR.Date
local Zone = { Default = "Europe/Warsaw", UTC = "UTC" }
TTR.TimeZone = Zone

local offsets, summer, dailyOffsets = { UTC = 0 }, {}, {}
Zone.Options = { { Zone.Default, "Europe/Warsaw (Poland)" }, { Zone.UTC, "UTC" } }
local function addOffset(minute)
    if minute == 0 then return end
    local absolute = math.abs(minute)
    local key = string.format("UTC%s%02d:%02d", minute < 0 and "-" or "+", math.floor(absolute / 60), absolute % 60)
    offsets[key] = minute
end
for hour = -12, 14 do addOffset(hour * 60) end
for _, minute in ipairs({ -570, -210, -150, 210, 270, 330, 345, 390, 525, 570, 630, 765, 825 }) do addOffset(minute) end
local ordered = {}
for key, value in pairs(offsets) do
    if key ~= Zone.UTC then ordered[#ordered + 1] = { key, key, value } end
end
table.sort(ordered, function(a, b) return a[3] < b[3] end)
for _, entry in ipairs(ordered) do Zone.Options[#Zone.Options + 1] = entry end

function Zone.Valid(zone)
    return zone == Zone.Default or offsets[zone] ~= nil
end

function Zone.Current()
    local profile = TTR.character and TTR.character.profile
    return profile and (profile.zone or Zone.UTC) or Zone.Default
end

local function transitions(year)
    if not summer[year] then
        local function lastSunday(month)
            local day = Date.Day(year, month, 31)
            return (day - Date.Weekday(day) % 7) * 1440 + 60
        end
        summer[year] = { lastSunday(3), lastSunday(10) }
    end
    return summer[year]
end

function Zone.Offset(zone, utc)
    if zone ~= Zone.Default then return offsets[zone] or 0 end
    local day = math.floor(utc / 1440)
    local offset = dailyOffsets[day]
    if offset then return offset end
    local bounds = transitions(Date.Parts(day).year)
    offset = utc >= bounds[1] and utc < bounds[2] and 120 or 60
    if day ~= math.floor(bounds[1] / 1440) and day ~= math.floor(bounds[2] / 1440) then dailyOffsets[day] = offset end
    return offset
end

function Zone.Local(zone, utc)
    local minute = utc + Zone.Offset(zone, utc)
    return math.floor(minute / 1440), minute % 1440
end

function Zone.Absolute(zone, day, minute)
    local wall = day * 1440 + minute
    if zone ~= Zone.Default then return wall - (offsets[zone] or 0) end

    -- Prefer the first occurrence of a repeated hour. Move a skipped time
    -- forward by the DST gap, preserving the selected minutes.
    local first = wall - 120
    if Zone.Offset(zone, first) == 120 then return first end
    return wall - 60
end

function Zone.Today(zone, now)
    return (Zone.Local(zone or Zone.Current(), math.floor((now or TTR.Now()) / 60)))
end
