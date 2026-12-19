local R = dofile("tests/runtime.lua")
local leader = R.Member("Player-8-A", "Alma-Forever", "Guild Master", 0)
local guildmate = R.Member("Player-8-B", "Bryn-Forever", "Member", 2)
local gmClient, memberClient = R.Client(leader), R.Client(guildmate)
local gm, member = gmClient.namespace, memberClient.namespace
R.Advance(3)

local function week()
    local days = {}
    for index = 1, 7 do days[index] = { start = 1200, duration = 180, level = 3 } end
    return days
end
assert(gm.Sync.SaveProfile(week(), {}, 3, "TANK"))
assert(member.Sync.SaveProfile(week(), {}, 3, "HEALER"))
local day = gm.Date.Today() + 1
local dungeon = { kind = "dungeon", key = "dungeon-deadmines" }
assert(not gm.Sync.Propose("Deadmines", day, 1230, 120, dungeon))
assert(not gm.Sync.Propose("Deadmines", day, 1230, 120))

local function receive(kind, ...)
    member.Sync.Receive(member.Prefix, member.Wire.Encode(kind, ...), "GUILD", leader.name)
end

local id, rev = "Player-8-A/old-dungeon", R.now
receive("E", id, rev, leader.id, day, 1230, 120, "Deadmines", dungeon.kind, dungeon.key,
    0, "", rev, leader.id, "proposed", rev, leader.id)
assert(member.Notifications.count == 0)
member.Window.SetMode("full", "calendar")
local calendar = member.Window.views.calendar
member.Calendar.Open(calendar, day)
assert(not calendar.sidebarTabs.events:IsShown())
local calendarCell
for _, cell in ipairs(calendar.cells) do if cell.day == day then calendarCell = cell end end
assert(calendarCell and not calendarCell.indicators[1]:IsShown())
assert(not member.Sync.Reply(id, "yes"))
assert(not member.GameCalendar.NativeType(member.guildData.raids[id]))
assert(member.SyncDiff.Inventory()[member.SyncVersion.Key("R", id)] == nil)

-- A title-only legacy event stays hidden until its instance is known to be a raid.
local legacy = "Player-8-A/legacy-raid"
receive("R", legacy, rev, leader.id, "proposed", day, 1200, 120, "Guild finder raid")
assert(member.Notifications.count == 0)
receive("I", legacy, rev, leader.id, "raid", "raid-lfg-123")
assert(member.Notifications.count == 1)
member.Calendar.Open(calendar, day)
assert(calendar.sidebarTabs.events:IsShown() and calendarCell.indicators[1].event.id == legacy)

-- A legacy client can still send an edit turning an old raid into a dungeon.
-- The old raid disappears and the updated dungeon is never advertised.
receive("E", legacy, rev + 1, leader.id, day, 1230, 120, "Deadmines", dungeon.kind, dungeon.key,
    rev, leader.id, rev + 1, leader.id, "scheduled", rev + 1, leader.id)
assert(member.Notifications.count == 0)
member.Calendar.Open(calendar, day)
assert(not calendar.sidebarTabs.events:IsShown())
assert(member.SyncDiff.Inventory()[member.SyncVersion.Key("R", legacy)] == nil)
