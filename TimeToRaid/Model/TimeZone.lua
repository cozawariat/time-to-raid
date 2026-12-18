local _, TTR = ...
local Date = TTR.Date
local Zone = { LegacyWarsaw = "Europe/Warsaw", UTC = "UTC", Options = {} }
TTR.TimeZone = Zone

local offsets, idsByOffset, summer, dailyOffsets = {}, {}, {}, {}

local offsetExamples = {
    { -720, "Baker and Howland Islands (USA)" },
    { -660, "Pago Pago, American Samoa" },
    { -600, "Honolulu, USA" },
    { -570, "Marquesas Islands, French Polynesia" },
    { -540, "Anchorage, USA (standard time)" },
    { -480, "Los Angeles, USA (standard time)" },
    { -420, "Phoenix, USA" },
    { -360, "Mexico City, Mexico" },
    { -300, "New York (standard time), Lima" },
    { -240, "New York (daylight time), Caracas" },
    { -210, "St. John's, Canada (standard time)" },
    { -180, "Buenos Aires, Argentina" },
    { -150, "St. John's, Canada (daylight time)" },
    { -120, "Fernando de Noronha, Brazil" },
    { -60, "Praia, Cape Verde" },
    { 0, "Reykjavik, London (standard time)" },
    { 60, "Berlin (standard time), Lagos" },
    { 120, "Warsaw (daylight time), Johannesburg" },
    { 180, "Istanbul, Türkiye" },
    { 210, "Tehran, Iran" },
    { 240, "Dubai, UAE" },
    { 270, "Kabul, Afghanistan" },
    { 300, "Karachi, Pakistan" },
    { 330, "New Delhi, India" },
    { 345, "Kathmandu, Nepal" },
    { 360, "Dhaka, Bangladesh" },
    { 390, "Yangon, Myanmar" },
    { 420, "Bangkok, Thailand" },
    { 480, "Beijing, China" },
    { 525, "Eucla, Australia" },
    { 540, "Tokyo, Japan" },
    { 570, "Darwin, Australia" },
    { 600, "Brisbane, Australia" },
    { 630, "Lord Howe Island (standard time)" },
    { 660, "Nouméa, New Caledonia" },
    { 720, "Suva, Fiji" },
    { 765, "Chatham Islands (standard time)" },
    { 780, "Apia, Samoa" },
    { 825, "Chatham Islands (daylight time)" },
    { 840, "Kiritimati, Kiribati" },
}

for _, entry in ipairs(offsetExamples) do
    local minute, example = entry[1], entry[2]
    local absolute = math.abs(minute)
    local label = string.format("UTC%s%02d:%02d", minute < 0 and "-" or "+", math.floor(absolute / 60), absolute % 60)
    local id = minute == 0 and Zone.UTC or label
    offsets[id] = minute
    idsByOffset[minute] = id
    Zone.Options[#Zone.Options + 1] = { id = id, minutes = minute, label = label, example = example }
end

function Zone.Valid(zone)
    return zone == Zone.LegacyWarsaw or offsets[zone] ~= nil
end

function Zone.Detect(now)
    now = now or TTR.Now()
    local clock = date("*t", now)
    local day = clock and Date.Day(clock.year, clock.month, clock.day)
    if not day then return end

    local localMinute = day * 1440 + clock.hour * 60 + clock.min
    return idsByOffset[localMinute - math.floor(now / 60)]
end

function Zone.Current()
    local profile = TTR.character and TTR.character.profile
    if not profile then return Zone.Detect() or Zone.UTC end
    return Zone.Valid(profile.zone) and profile.zone or Zone.UTC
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
    if zone ~= Zone.LegacyWarsaw then return offsets[zone] or 0 end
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
    if zone ~= Zone.LegacyWarsaw then return wall - (offsets[zone] or 0) end

    -- Prefer the first occurrence of a repeated hour. Move a skipped time
    -- forward by the DST gap, preserving the selected minutes.
    local first = wall - 120
    if Zone.Offset(zone, first) == 120 then return first end
    return wall - 60
end

function Zone.Today(zone, now)
    return (Zone.Local(zone or Zone.Current(), math.floor((now or TTR.Now()) / 60)))
end
