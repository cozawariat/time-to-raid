local R = dofile("tests/runtime.lua")
local client = R.Client(R.Member("Player-3-A", "Alma-Forever", "Guild Master", 0))
local addon, env = client.namespace, client.env
local Date, overlay = addon.Date, addon.WoWCalendarOverlay
local utcDay = Date.Day(2027, 1, 31)
local serverDay = utcDay + 1
local writes = 0
R.now = Date.Absolute(utcDay, 1200) + 35
env.C_DateAndTime = { GetServerTimeLocal = function() return math.floor(R.now / 60) * 60 + 7200 end }
env.Enum.GameRule = { IngameCalendarDisabled = 1 }
env.Enum.CalendarEventType = { Raid = 0 }
env.C_GameRules = { IsGameRuleActive = function() return true end }

local year, month = 2027, 1
local linkedEvent = false
env.C_Calendar = {
    GetMonthInfo = function(offset)
        local y, m = Date.OffsetMonth(year, month, offset)
        return { year = y, month = m }
    end,
    SetAbsMonth = function(m, y) month, year = m, y end,
    GetNumDayEvents = function() return linkedEvent and 1 or 0 end,
    GetDayEvent = function() return { calendarType = "GUILD_EVENT", eventType = 0, eventID = 25,
        title = "Hyjal Summit", startTime = { hour = 1, minute = 30 } } end,
    AddEvent = function() writes = writes + 1 end,
}
env.hooksecurefunc = function(name, hook)
    local original = env[name]
    env[name] = function(...) original(...); hook(...) end
end
env.CalendarFrame = env.CreateFrame("Frame", "CalendarFrame")
env.CalendarFrame:Hide()
for index = 1, 42 do env.CreateFrame("Button", "CalendarDayButton" .. index, env.CalendarFrame) end
env.CalendarFrame_Update = function()
    for index = 1, 42 do
        local button = env["CalendarDayButton" .. index]
        local parts = Date.Parts(Date.Day(year, month, 1) + index - 1)
        button.day, button.monthOffset = parts.day, parts.month == month and 0 or 1
    end
end
env.CalendarFrame:HookScript("OnShow", env.CalendarFrame_Update)
env.ToggleCalendar = function() env.CalendarFrame:Show() end
env.Calendar_Hide = function() env.CalendarFrame:Hide() end
R.Event(client, "ADDON_LOADED", "Blizzard_Calendar")
assert(overlay.toggle and overlay.toggle.label:GetText() == "Show TTR raids")

local raids = addon.guildData.raids
local function event(id, status, start, activity)
    raids[id] = { id = id, name = "Hyjal Summit", status = status, day = utcDay, start = start, duration = 180, activity = activity }
    return raids[id]
end
local scheduled = event("first", "scheduled", 1410)
addon.guildData.replies[scheduled.id] = { [addon.playerID] = { answer = "yes" } }
event("second", "scheduled", 1425)
event("proposal", "proposed", 1425)
event("old-dungeon", "scheduled", 1425, { kind = "dungeon", key = "dungeon-deadmines" })
env.SlashCmdList.TIMETORAID("wowcalendar")
assert(env.CalendarFrame:IsShown(), "The slash command opens the WoW Calendar")
env.C_Calendar.SetAbsMonth(2, 2027)
env.CalendarFrame_Update()
assert(month == 2 and year == 2027 and serverDay == Date.Day(year, month, 1))
local badge = overlay.badges[1]
assert(badge:IsShown() and #badge.entries == 2 and badge.entries[1].minute == 90)
assert(badge.label:GetText() == "Hyjal Summit" and badge.extra:GetText() == "+1")
badge:GetScript("OnEnter")(badge)
assert(#env.GameTooltip.lines == 4 and env.GameTooltip.lines[1] == "01:30 · Hyjal Summit")
assert(env.GameTooltip.lines[2] == "3h · 20 players · 1 going")
assert(env.GameTooltip.lines[3] == "01:45 · Hyjal Summit" and env.GameTooltip.lines[4] == "3h · 20 players · 0 going")
local menuRows, selected = {}, nil
env.MenuUtil = { CreateContextMenu = function(owner, generate)
    generate(owner, { CreateTitle = function() end, CreateButton = function(_, text, click, entry)
        menuRows[#menuRows + 1] = { text = text, click = click, entry = entry }
    end })
end }
addon.Window.ShowRaid = function(raid) selected = raid.id end
badge:Click()
assert(#menuRows == 2 and menuRows[2].text == "01:45 · Hyjal Summit")
menuRows[2].click(menuRows[2].entry)
assert(selected == "second" and not env.CalendarFrame:IsShown())
env.SlashCmdList.TIMETORAID("wowcalendar")
overlay.toggle:Click()
assert(not badge:IsShown() and addon.db.showTTRCalendarRaids == false)
overlay.toggle:Click()
assert(badge:IsShown() and addon.db.showTTRCalendarRaids == true)
assert(writes == 0, "The overlay never publishes to the game calendar")

addon.guildData.calendarLinks[scheduled.id] = { nativeID = 25, day = serverDay }
env.C_GameRules.IsGameRuleActive = function() return false end
linkedEvent = true
env.CalendarFrame_Update()
assert(#badge.entries == 1 and badge.entries[1].raid.id == "second", "A visible native event is not duplicated")
scheduled.status = "proposed"
raids.second = nil
addon.Changed()
assert(not badge:IsShown(), "Changing a raid back to proposed or deleting it updates the overlay")
scheduled.status = "scheduled"
linkedEvent = false
addon.Changed()
assert(badge:IsShown())
env.C_Calendar.SetAbsMonth(3, 2027)
env.CalendarFrame_Update()
assert(not badge:IsShown(), "Changing month clears stale badges")
