local R = dofile("tests/runtime.lua")
local master = R.Member("Player-7-A", "Alma-Forever", "Guild Master", 0)
local guest = R.Member("Player-7-B", "Bryn-Forever", "Member", 1)
local lateGuest = R.Member("Player-7-C", "Ceri-Forever", "Member", 1)
local addon = R.Client(master).namespace
local member = R.Client(guest).namespace
local late = R.Client(lateGuest).namespace
local Date = addon.Date
local day = Date.Today() + 1

local function schedule(start, level, duration)
    local week = {}
    for index = 1, 7 do week[index] = { start = start, level = 0, duration = 120 } end
    week[Date.Weekday(day)] = { start = start, level = level, duration = duration or 120 }
    return week
end

assert(addon.Sync.SaveProfile(schedule(1080, 4), {}, 3, { DAMAGER = true }, "UTC"))
assert(member.Sync.SaveProfile(schedule(1260, 1), {}, 3, { DAMAGER = true }, "UTC"))
assert(late.Sync.SaveProfile(schedule(1260, 3), {}, 3, { HEALER = true }, "UTC"))
R.Advance(3)

addon.Window.Show("calendar")
local view = addon.Window.views.calendar
addon.Calendar.Open(view, day)
local box, carousel = view.forecast, view.forecast.carousel
assert(box.slotTitle:GetText() == "Best time slot" and box.time:GetText() == "21:00 +2h")
assert(box.count:GetText() == "2" and box.high:GetText() == "1" and box.low:GetText() == "1")
assert(#box.people.items == 2 and carousel:IsShown())
assert(carousel.buttons[1].label:GetText() == "18:00" and carousel.buttons[1].edge == "fieldEdge")
assert(carousel.buttons[2].label:GetText() == "21:00" and carousel.buttons[2].edge == "selected")
assert(carousel.buttons[2].label.tint == "sure" and not carousel.buttons[3]:IsShown())

carousel.buttons[1]:Click()
assert(box.slotTitle:GetText() == "Selected time slot" and box.time:GetText() == "18:00 +2h")
assert(box.count:GetText() == "1" and box.high:GetText() == "1" and box.low:GetText() == "0")
assert(#box.people.items == 1 and box.people.items[1].member.id == master.id)
assert(carousel.buttons[1].edge == "selected" and carousel.buttons[2].edge == "sure")
assert(view.best == 1260, "Picking an alternative leaves the heatmap's best slot intact")
addon.Calendar.Refresh(view)
assert(carousel.index == 1 and box.people.items[1].member.id == master.id)

view.propose:Click()
local form = addon.Window.views.raids
assert(form.start.value == 1080 and form.originalInstant == day * 1440 + 1080, "New event uses the selected time")
addon.Window.Show("calendar")
carousel.next:Click()
assert(carousel.index == 2 and box.time:GetText() == "21:00 +2h" and #box.people.items == 2)
carousel.previous:Click()
assert(carousel.index == 1 and box.time:GetText() == "18:00 +2h")

view.filters.roleButtons.DAMAGER:Click()
assert(carousel:IsShown() and box.time:GetText() == "18:00 +2h" and #box.people.items == 1)
assert(carousel.buttons[1].label.tint == "sure" and carousel.buttons[2].edge == "fieldEdge")
addon.Calendar.Open(view, day + 1)
assert(not carousel:IsShown() and box.time:GetText() == "No matching time slot." and #box.people.items == 0)

local profile = { days = schedule(1080, 4, 180), excluded = {}, zone = "UTC", updated = R.now, interval = 3 }
local result = addon.Planner.DaySlots(day, 120, { member = true }, { member = profile }, R.now, "UTC")
assert(#result.slots == 3 and result.slots[2].clock == 1110 and result.slots[3].clock == 1140)
for _, slot in ipairs(result.slots) do assert(slot.count == 1 and slot.high == 1) end
result = addon.Planner.DaySlots(day, 120, { member = true }, { member = profile }, Date.Absolute(day, 1081), "UTC")
assert(result.slots[1].clock == 1081 and result.slots[2].clock == 1110,
    "An already selectable half-hour option stays stable as the current minute advances")

local staggered = {
    early = { days = schedule(1200, 4, 180), excluded = {}, zone = "UTC", updated = R.now, interval = 3 },
    late = { days = schedule(1260, 3, 180), excluded = {}, zone = "UTC", updated = R.now, interval = 3 },
}
local twoPlayers = { early = true, late = true }
local function slotsByClock(result)
    local byClock = {}
    for _, slot in ipairs(result.slots) do byClock[slot.clock] = slot end
    return byClock
end
result = addon.Planner.DaySlots(day, 120, twoPlayers, staggered, R.now, "UTC")
local suggestions = slotsByClock(result)
assert(result.clock == 1260 and suggestions[1260].count == 2)
for index = 2, #result.slots do assert(result.slots[index - 1].clock < result.slots[index].clock) end
assert(not suggestions[1261], "The minute after one player's final valid start is not a suggested slot")
assert(suggestions[1290].count == 1, "The next half-hour still shows the remaining player")

staggered.late.days[Date.Weekday(day)].start = 1261
result = addon.Planner.DaySlots(day, 120, twoPlayers, staggered, R.now, "UTC")
assert(slotsByClock(result)[1261], "An actual declared start remains eligible when it coincides with another player's cutoff")
