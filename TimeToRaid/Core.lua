local _, TTR = ...

TTR.Durations = { 60, 120, 180, 240 }
TTR.Roles = { "DAMAGER", "TANK", "HEALER" }
TTR.RoleNames = { DAMAGER = "DPS", TANK = "Tank", HEALER = "Healer" }
TTR.Likelihoods = { [0] = "None", "Low", "Medium", "High", "Certain" }
TTR.Weights = { [0] = 0, 1, 2, 3, 4 }
TTR.Prefix = "TimeToRaid"
TTR.FutureDays = 366
TTR.HistoryDays = 30
TTR.DaySeconds = 86400

function TTR.Now()
    return GetServerTime and GetServerTime() or time()
end

function TTR.Int(value, minimum, maximum)
    local number = tonumber(value)
    if number and number == math.floor(number) and number >= minimum and number <= maximum then
        return number
    end
end

function TTR.Trim(value)
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

function TTR.IsDuration(value)
    return value == 60 or value == 120 or value == 180 or value == 240
end

function TTR.NextRevision(previous)
    return math.max(TTR.Now(), previous and previous + 1 or 0)
end

function TTR.Initialize()
    TimeToRaidDB = TimeToRaidDB or {}
    TTR.db = TimeToRaidDB
    if TTR.db.theme ~= nil then TTR.db.theme = TTR.Theme.CurrentName() end
    TTR.db.guilds = TTR.db.guilds or {}
    TTR.db.characters = TTR.db.characters or {}
    TTR.playerID = UnitGUID("player")
    if not TTR.playerID then return end
    local entry = TTR.db.characters[TTR.playerID] or {}
    TTR.db.characters[TTR.playerID] = entry
    TTR.character = entry
    entry.interval = TTR.Int(entry.interval, 1, 7) or 3
    entry.seen = entry.seen or {}
    for key, stamp in pairs(entry.seen) do
        if stamp < TTR.Now() - TTR.DaySeconds * TTR.FutureDays then entry.seen[key] = nil end
    end
end

function TTR.Changed()
    if TTR.Window then TTR.Window.RequestRefresh() end
    if TTR.Notifications then TTR.Notifications.Refresh() end
    if TTR.EventActions then TTR.EventActions.Refresh() end
    if TTR.WoWCalendarOverlay then TTR.WoWCalendarOverlay.Refresh() end
end
