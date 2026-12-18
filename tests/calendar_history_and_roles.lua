local R = dofile("tests/runtime.lua")
local organizer = R.Member("Player-2-A", "Alma-Forever", "Guild Master", 0)
local guest = R.Member("Player-2-B", "Bryn-Forever", "Member", 1)
local client = R.Client(organizer)
local addon = client.namespace
local Date, Calendar = addon.Date, addon.Calendar
local today = Date.Day(2027, 1, 21)
R.now = Date.Absolute(today, 720)

local flexible, tank, healer, dps = { TANK = true, HEALER = true }, { TANK = true }, { HEALER = true }, { DAMAGER = true }
local players = { { roles = flexible }, { roles = flexible } }
for _ = 1, 8 do players[#players + 1] = { roles = dps } end
local counts, ready = addon.RaidComposition.Summarize(players, 10)
assert(counts.TANK == 2 and counts.HEALER == 2 and counts.DAMAGER == 8 and ready == false,
    "Two flexible players cannot fill four slots")
players[3].roles, players[4].roles = tank, tank
counts, ready = addon.RaidComposition.Summarize(players, 10)
assert(ready and counts.DAMAGER == 6, "The two flexible players must move from tank to healer")
local _, nonTenReady = addon.RaidComposition.Summarize(players, 20)
assert(nonTenReady == nil, "Show the 10-player marker only for a 10-player raid")

local days = {}
for weekday = 1, 7 do days[weekday] = { level = 4, start = 1260, duration = 180 } end
assert(addon.Sync.SaveProfile(days, {}, 3, flexible, "UTC"))
local data = addon.guildData
data.profiles[guest.id] = { roles = dps, days = days, excluded = {}, zone = "UTC", updated = R.now, interval = 3 }
local barrow = addon.Instances.ForRaid({ name = "The Barrow Deeps" })
local hyjal = addon.Instances.ForRaid({ name = "Hyjal Summit" })
assert(addon.Instances.PlayerLimit({ name = barrow.name, activity = barrow }) == 10)
assert(addon.Instances.PlayerLimit({ name = hyjal.name, activity = hyjal }) == 20)
local function event(id, day, status)
    local raid = { id = id, name = barrow.name, day = day, start = 1260, duration = 180, status = status,
        activity = barrow, actor = organizer.id, updated = R.now }
    data.raids[id] = raid
    data.replies[id] = { [organizer.id] = { answer = "yes" }, [guest.id] = { answer = "no" } }
    return raid
end
event("future", today + 1, "scheduled")
event("old-proposal", today - 3, "proposed")
event("old-scheduled", today - 2, "scheduled")
addon.Window.ShowRaid(data.raids.future)
local view = addon.Window.views.calendar
assert(view.sidebarTabs.events:IsShown() and view.sidebarTabs.availability:IsShown() and not view.sectionTitle:IsShown())
assert(view.invite.people.rows[1].roles.HEALER:IsShown() and view.invite.people.rows[1].roles.TANK:IsShown())
assert(view.invite.roles.counts.DAMAGER:GetText() == "0", "Declined attendees do not count")
view.sidebarTabs.availability:Click()
assert(view.forecast.people.rows[1].roles.HEALER:IsShown() and view.forecast.people.rows[2].roles.DAMAGER:IsShown())
local row = view.forecast.people.rows[1]
local tooltip = client.env.GameTooltip
row:GetScript("OnEnter")(row)
assert(tooltip.lines[#tooltip.lines] == "Hold Shift for more details")
local function shift(held)
    client.env.shiftHeld = held
    for _, frame in ipairs(client.frames) do
        local update = frame:GetScript("OnUpdate")
        if frame:IsShown() and update then update(frame, 0) end
    end
end
shift(true)
assert(#tooltip.doubleLines == 7 and tooltip.doubleLines[1][1] == "Monday" and tooltip.doubleLines[7][1] == "Sunday")
assert(tooltip.doubleLines[1][2] == "Certain · 21:00 +3h")
shift(false)
assert(#tooltip.doubleLines == 0 and tooltip.lines[#tooltip.lines] == "Hold Shift for more details")
row:GetScript("OnLeave")(row)
assert(not tooltip:IsShown())

local function cell(day)
    for _, button in ipairs(view.cells) do if button.day == day then return button end end
end
local selected = view.day
assert(not cell(today - 1):IsEnabled())
cell(today - 1):Click()
assert(view.day == selected)
for _, day in ipairs({ today - 3, today - 2 }) do
    assert(cell(day):IsEnabled())
    cell(day):Click()
    assert(view.day == day and view.invite:IsShown() and not view.forecast:IsShown())
    assert(not view.sidebarTabs.events:IsShown() and not view.sidebarTabs.availability:IsShown() and not view.propose:IsShown())
    assert(view.sectionTitle:IsShown() and view.sectionTitle:GetText() == "Events")
end
data.raids["old-scheduled"] = nil
Calendar.Refresh(view)
assert(not cell(today - 2):IsEnabled() and not view.invite:IsShown() and not view.forecast:IsShown())
assert(view.noHistoricalEvents:IsShown() and not view.sectionTitle:IsShown(), "Deleting the last historical event clears its sidebar")
cell(today):Click()
assert(view.forecast:IsShown() and not view.sidebarTabs.availability:IsShown())
assert(view.sectionTitle:IsShown() and view.sectionTitle:GetText() == "Availability")

local nextYear, nextMonth = Date.OffsetMonth(view.year, view.month, 1)
view.day = Date.Day(nextYear, nextMonth, 1)
Calendar.Refresh(view)
assert(view.forecast.time:GetText() == "21:00 +2h", "The selected-day forecast uses the current duration outside the month grid")
