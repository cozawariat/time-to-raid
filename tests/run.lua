local R = dofile("tests/runtime.lua")
local master = R.Member("Player-1-A", "Alma-Forever", "Guild Master", 0)
local officer = R.Member("Player-1-B", "Bryn-Forever", "Raid Officer", 1)
local member = R.Member("Player-1-C", "Ceri-Forever", "Member", 2)
local late = R.Member("Player-1-D", "Dara-Forever", "Member", 2)
late.online = false

local leader = R.Client(master).namespace
local host = R.Client(officer, { theme = "Modern" }).namespace
local player = R.Client(member).namespace
R.Advance(3)
assert(player.Theme.CurrentName() == "Graphite" and player.Theme.Palette().metal)
assert(host.db.theme == "Graphite" and host.Theme.Palette().compactTabs)
local date = leader.Date
local day = date.Today() + 1
local weekday = date.Weekday(day)
local previous = date.Weekday(day - 1)

local function weekly()
    local rows = {}
    for index = 1, 7 do rows[index] = { level = 0, start = 1200, duration = 180 } end
    return rows
end

assert(leader.Sync.SaveProfile(weekly(), {}, 3, { TANK = true, HEALER = true }))
assert(host.Sync.SaveProfile(weekly(), {}, 3, "HEALER"))

assert(date.Key(date.Day(2028, 2, 29)) == "2028-02-29")
assert(date.Day(2027, 2, 29) == nil)
assert(date.Weekday(date.Day(2027, 1, 18)) == 1)
assert(date.StartAndDuration(1260, 180) == "21:00 +3h")
assert(date.StartAndDuration(1260, 0) == "21:00 +∞")

local slot1, slot2, slot3 = weekly(), weekly(), weekly()
slot1[weekday] = { level = 4, start = 1185, duration = 240 }
slot2[weekday] = { level = 2, start = 1210, duration = 180 }
slot3[previous] = { level = 4, start = 1340, duration = 240 }
slot3[weekday] = { level = 2, start = 5, duration = 180 }
local testProfiles = {
    a = { days = slot1, excluded = {}, updated = R.now, interval = 3 },
    b = { days = slot2, excluded = {}, updated = R.now - 4 * 86400, interval = 3 },
    c = { days = slot3, excluded = {}, updated = R.now, interval = 3 },
}
local roster = { a = true, b = true, c = true, d = true }
local result = leader.Planner.Day(day, 180, roster, testProfiles, R.now)
assert(result.start == 1210 and result.count == 2 and result.score == 6 and result.missing == 1 and result.overdue == 1)
result = leader.Planner.Day(day, 120, roster, testProfiles, R.now, 5)
assert(result.count == 1 and result.score == 4, "Overlapping windows must count a character only once")
testProfiles.c.excluded[day - 1] = true
assert(leader.Planner.Day(day, 120, roster, testProfiles, R.now, 5).score == 2)
testProfiles.a.excluded[day] = true
assert(leader.Planner.Day(day, 180, roster, testProfiles, R.now).count == 1)
testProfiles.a.excluded[day] = nil
slot1[weekday] = { level = 4, start = 1320, duration = 240 }
testProfiles.a.excluded[day + 1] = true
assert(leader.Planner.Day(day, 180, { a = true }, testProfiles, R.now).count == 0)
assert(leader.Planner.Day(day, 120, { a = true }, testProfiles, R.now).count == 1)
slot1[weekday].duration = 0
testProfiles.a.excluded[day + 1] = nil
assert(leader.Planner.Day(day, 240, { a = true }, testProfiles, R.now, 1439).count == 1)
assert(leader.Planner.Day(day + 1, 120, { a = true }, testProfiles, R.now, 0).count == 0)
testProfiles.a.excluded[day + 1] = true
assert(leader.Planner.Day(day, 240, { a = true }, testProfiles, R.now, 1439).count == 0)

local daily = leader.DailyAvailability
local exception = { days = slot3, excluded = {}, updated = R.now, interval = 3 }
local exceptionProfiles, exceptionRoster = { e = exception }, { e = true }
daily.Set(exception, day, 1)
assert(leader.Planner.Day(day, 120, exceptionRoster, exceptionProfiles, R.now, 5).score == 1)
assert(leader.Planner.ForAttendee(exception, day, 120, 5).level == 1)
assert(leader.Planner.Day(day + 7, 120, exceptionRoster, exceptionProfiles, R.now, 5).score == 4)
daily.Set(exception, day, 0)
assert(leader.Planner.Day(day, 120, exceptionRoster, exceptionProfiles, R.now, 5).count == 0)
daily.Set(exception, day, nil)
assert(leader.Planner.Day(day, 120, exceptionRoster, exceptionProfiles, R.now, 5).score == 4)
daily.Set(exception, day, 4)
exception.excluded[day] = true
assert(daily.CanEdit(exception, day) and daily.Entry(exception, day) == nil)
assert(leader.Planner.Day(day, 120, exceptionRoster, exceptionProfiles, R.now, 5).count == 0)
local lastPossible = date.Today() + leader.FutureDays
local firstCode, codes = daily.Pack({ [day] = 0, [lastPossible] = 4 })
local roundtrip = assert(daily.Unpack(firstCode, codes))
assert(roundtrip[day] == 0 and roundtrip[lastPossible] == 4)
local firstTime, timeCodes = daily.PackTimes({ [day] = { start = 0, duration = 0 }, [lastPossible] = { duration = 240 } })
local timeRoundtrip = assert(daily.UnpackTimes(firstTime, timeCodes))
assert(timeRoundtrip[day].start == 0 and timeRoundtrip[day].duration == 0)
assert(timeRoundtrip[lastPossible].start == nil and timeRoundtrip[lastPossible].duration == 240)
local overnight = { days = weekly(), excluded = {}, updated = R.now, interval = 3 }
overnight.days[weekday] = { start = 1200, duration = 180, level = 4 }
daily.SetTime(overnight, day, 1380, 240)
assert(leader.Planner.Day(day + 1, 120, { a = true }, { a = overnight }, R.now, 0).count == 1)
daily.Set(overnight, day + 1, 0)
assert(leader.Planner.Day(day, 120, { a = true }, { a = overnight }, R.now, 1380).count == 0)

local large = leader.Wire.Encode("P", "A|B%", string.rep("x", 700))
local packets = leader.Wire.Packets(large)
assert(#packets > 1)
local decoded
for index = #packets, 1, -1 do decoded = leader.Wire.Assemble(packets[index], master.id, R.now) end
assert(decoded == large and leader.Wire.Decode(decoded)[3] == "A|B%")

assert(leader.Notifications.button.anchor[2] == R.clients[1].env.MinimapCluster.IndicatorFrame)
assert(player.Notifications.count == 1, "First login should prompt for availability")
local notification = player.Notifications.button
notification.scripts.OnDragStart(notification)
assert(not notification.moving)
R.clients[3].env.shiftHeld = true
notification.scripts.OnDragStart(notification)
assert(notification.moving)
notification.x, notification.y = 710, 425
notification.scripts.OnDragStop(notification)
R.clients[3].env.shiftHeld = false
assert(player.character.noticePosition.x == 100 and player.character.noticePosition.y == -25)
assert(notification.anchor[2] == R.clients[3].env.UIParent)
slot2[weekday].duration = 0
local shortWeekday = date.Weekday(day + 3)
slot2[shortWeekday].duration = 60
assert(not player.Sync.SaveProfile(slot2, {}, 1))
player.Window.SetMode("full", "calendar")
local setup = player.Window.views.availability
assert(player.Window.active == "availability" and not setup.save:IsEnabled())
assert(not player.Window.tabs.calendar:IsEnabled())
assert(setup.zone.value == (player.TimeZone.Detect() or player.TimeZone.UTC))
setup.zone:SetValue("UTC")
setup.roleButtons.DAMAGER:Click()
setup.roleButtons.HEALER:Click()
assert(setup.roles.DAMAGER and setup.roles.HEALER and setup.save:IsEnabled())
assert(setup.roleButtons.DAMAGER.mark:IsShown() and setup.roleButtons.HEALER.mark:IsShown())
setup.roleButtons.DAMAGER:Click()
setup.roleButtons.HEALER:Click()
assert(not setup.save:IsEnabled() and not setup.roleButtons.HEALER.mark:IsShown())
setup.roleButtons.DAMAGER:Click()
for index, entry in ipairs(slot2) do
    local row = setup.rows[index]
    row.likelihood:SetValue(entry.level)
    row.start:SetValue(entry.start)
    row.duration:SetValue(entry.duration)
end
setup.interval:SetValue(1)
setup.save:Click()
assert(host.guildData.profiles[member.id].days[weekday].duration == 0)
assert(host.guildData.profiles[member.id].days[shortWeekday].duration == 60)
assert(host.guildData.profiles[member.id].role == "DAMAGER")
assert(leader.guildData.profiles[member.id].days[weekday].start == 1210)
R.Advance()
assert(player.Window.tabs.calendar:IsEnabled())
assert(player.Notifications.count == 0)
assert(notification:IsShown() and not player.Notifications.badge:IsShown())
assert(host.guildData.profiles[member.id].days[weekday].start == 1210)
assert(host.guildData.profiles[member.id].days[weekday].duration == 0)
local nextRevision = R.now + 1
host.Sync.Receive(host.Prefix, host.Wire.Encode("U", member.id, nextRevision, 2), "GUILD", member.name)
local profile = host.Wire.Encode("P", member.id, nextRevision, R.now, 1,
    "0/1200/180,4/1200/240,0/1200/180,0/1200/180,0/1200/180,0/1200/180,0/1200/180", "")
host.Sync.Receive(host.Prefix, profile, "GUILD", member.name)
assert(host.guildData.profiles[member.id].days[2].duration == 0)
assert(host.guildData.profiles[member.id].role == nil, "Older profiles remain readable without a role")
R.Advance(2)
player.Sync.SaveProfile(slot2, {}, 1)
R.Advance()

assert(not player.Sync.SetDailyLikelihood(date.Today() - 1, 4))
player.Window.Show("calendar")
local dailyCalendar = player.Window.views.calendar
player.Calendar.Open(dailyCalendar, day)
local dayForecast = dailyCalendar.forecast
local dayControls = dayForecast.availability
assert(not dailyCalendar.sidebarTabs.events:IsShown() and dayForecast:IsShown())
assert(dailyCalendar.filters.clear.anchor[1] == "TOPRIGHT" and dailyCalendar.filters.clear.anchor[2] == dailyCalendar.filters)
assert(dailyCalendar.duration.anchor[2] == dailyCalendar.filters.roleButtons.HEALER and dailyCalendar.duration.anchor[5] == 0)
assert(dailyCalendar.duration:GetHeight() == dailyCalendar.filters.clear:GetHeight())
assert(dailyCalendar.duration.value == 120)
assert(player.Window.tabs.availability.label:GetText() == "Availability & Roles")
assert(dayControls.anchor[1] == "BOTTOMLEFT" and dayControls.anchor[2] == dayForecast)
assert(dayControls.likelihood.anchor[5] == dayControls.duration.anchor[5])
assert(dayControls.start.anchor[4] + dayControls.start:GetWidth() <= dayControls:GetWidth())
assert(dayControls.override.anchor[5] > dayControls.likelihood.anchor[5])
assert(dayControls.override.kind == "CheckButton" and dayControls.override:GetWidth() == 28 and dayControls.override:GetHeight() == 28)
assert(dayControls.overrideLabel.parent == dayControls and dayControls.overrideLabel.anchor[2] == dayControls.override)
assert(dayControls.override:IsEnabled() and not dayControls.override:GetChecked())
assert(dayControls.likelihood.value == nil and dayControls.start.value == 1210)
assert(not dayControls.likelihood.enabled and not dayControls.duration.enabled and not dayControls.start:IsEnabled())
dayControls.likelihood.buttons[5]:Click()
assert(not daily.HasOverride(player.character.profile, day), "Daily controls require the override checkbox")
dayControls.override:Click()
assert(dayControls.override:GetChecked() and dayControls.likelihood.enabled and dayControls.start:IsEnabled())
assert(not daily.HasOverride(player.character.profile, day), "Enabling the controls leaves the weekly schedule in effect until an edit")
player.Calendar.Open(dailyCalendar, day + 1)
assert(not dayControls.override:GetChecked() and not dayControls.likelihood.enabled)
player.Calendar.Open(dailyCalendar, day)
assert(not dayControls.override:GetChecked(), "An unedited date resets when changing the selected day")
dayControls.override:Click()
dayControls.likelihood.buttons[5]:Click()
assert(daily.Override(host.guildData.profiles[member.id], day) == 4)
R.Advance()
assert(dayControls.likelihood.buttons[5].mark:IsShown() and dayControls.status:GetText() == "")
assert(daily.Override(host.guildData.profiles[member.id], day) == 4)
assert(player.character.profile.days[weekday].level == 2 and player.character.profile.days[weekday].start == 1210)
assert(dayForecast.people.rows[1].level:GetText() == "Certain")
dayControls.start:Click()
local dayClock = player.TimePicker.clock
dayClock.hours.next:Click()
dayClock.minutes.next:Click()
dayClock.apply:Click()
dayControls.duration.buttons[1]:Click()
assert(daily.Times(host.guildData.profiles[member.id], day).duration == 60)
R.Advance()
local peerProfile = host.guildData.profiles[member.id]
assert(daily.Times(peerProfile, day).start == 1275 and daily.Times(peerProfile, day).duration == 60)
assert(peerProfile.days[weekday].start == 1210 and peerProfile.days[weekday].duration == 0)
assert(host.Planner.Day(day, 60, { [member.id] = true }, host.guildData.profiles, R.now).start == 1275)
assert(host.Planner.Day(day, 60, { [member.id] = true }, host.guildData.profiles, R.now, 1210).count == 0)
assert(host.Planner.Day(day, 120, { [member.id] = true }, host.guildData.profiles, R.now).count == 0)
R.Advance(2)
player.Sync.SaveProfile(slot2, {}, 1)
R.Advance()
assert(daily.Override(player.character.profile, day) == 4, "A weekly save preserves date overrides")
assert(daily.Times(player.character.profile, day).start == 1275)
dayControls.likelihood.buttons[1]:Click()
R.Advance()
assert(daily.Override(host.guildData.profiles[member.id], day) == 0 and #dayForecast.people.items == 0)
local staleDaily = host.Wire.Encode("L", member.id, host.guildData.profiles[member.id].daily.rev, day, "0")
dayControls.likelihood.buttons[1]:Click()
assert(dayControls.override:GetChecked() and daily.HasOverride(player.character.profile, day),
    "Clicking the same likelihood leaves the override enabled")
dayControls.override:Click()
assert(dayControls.likelihood.value == nil and not dayControls.likelihood.buttons[1].mark:IsShown())
assert(daily.Override(host.guildData.profiles[member.id], day) == nil)
assert(daily.Times(host.guildData.profiles[member.id], day) == nil)
R.Advance()
assert(dayControls.likelihood.value == nil and daily.Override(host.guildData.profiles[member.id], day) == nil)
assert(daily.Times(host.guildData.profiles[member.id], day) == nil and dayControls.start.value == 1210)
assert(not dayControls.override:GetChecked() and not dayControls.likelihood.enabled and not dayControls.start:IsEnabled())
host.Sync.Receive(host.Prefix, staleDaily, "GUILD", member.name)
assert(daily.Override(host.guildData.profiles[member.id], day) == nil, "An old packet cannot override the restored weekly schedule")
player.Sync.SaveProfile(slot2, { [day] = true }, 1)
player.Calendar.Refresh(dailyCalendar)
assert(dayControls.override:GetChecked() and dayControls.likelihood.value == 0 and dayControls.likelihood.buttons[1].mark:IsShown())
dayControls.override:Click()
R.Advance()
assert(not host.guildData.profiles[member.id].excluded[day] and dayControls.likelihood.value == nil)

dayControls.override:Click()
dayControls.duration.buttons[1]:Click()
R.Advance()
assert(dayControls.override:GetChecked() and dayControls.likelihood.buttons[3].mark:IsShown(),
    "A timing-only override appears as checked")
dayControls.start:Click()
assert(dayClock:IsShown())
dayControls.override:Click()
assert(not dayClock:IsShown(), "Clearing an override closes the date's time picker")
R.Advance()
assert(not daily.Times(host.guildData.profiles[member.id], day) and dayControls.likelihood.value == nil)

local filters = dailyCalendar.filters
assert(filters and dayForecast.count:GetText() == "1")
filters.roleButtons.TANK:Click()
assert(dailyCalendar.filteredRoster[master.id] and not dailyCalendar.filteredRoster[member.id])
assert(#dayForecast.people.items == 0)
filters.roleButtons.DAMAGER:Click()
assert(#dayForecast.people.items == 1)
filters.ranks:Click()
filters.picker.search:SetText("member")
assert(filters.picker.rows[1].entry.key == 2)
filters.picker.rows[1]:Click()
assert(dailyCalendar.filteredRoster[member.id] and not dailyCalendar.filteredRoster[master.id])
filters.members:Click()
filters.picker.search:SetText("Dara")
assert(filters.picker.rows[1].entry.key == late.id)
filters.picker.rows[1]:Click()
assert(not next(dailyCalendar.filteredRoster) and #dayForecast.people.items == 0)
filters.clear:Click()
assert(not filters.picker:IsShown() and dailyCalendar.filteredRoster == player.Guild.raidMembers and #dayForecast.people.items == 1)
assert(player.Sync.SaveProfile(slot2, {}, 1, { TANK = true, HEALER = true }))
local sharedRoles = host.PlayerRoles.Selection(host.guildData.profiles[member.id])
assert(sharedRoles.TANK and sharedRoles.HEALER and not sharedRoles.DAMAGER)
filters.roleButtons.HEALER:Click()
assert(dayForecast.people.items[1].member.id == member.id)
filters.roleButtons.HEALER:Click()
filters.roleButtons.TANK:Click()
assert(dayForecast.people.items[1].member.id == member.id)
assert(not player.Sync.SaveProfile(slot2, {}, 1, {}))
assert(player.Sync.SaveProfile(slot2, {}, 1, "DAMAGER"))
assert(leader.guildData.profiles[member.id].role == "DAMAGER")
assert(not leader.PlayerRoles.Selection(leader.guildData.profiles[member.id]).TANK)
R.Advance()
assert(#dayForecast.people.items == 0)
filters.clear:Click()
dailyCalendar.duration:Click()
for _, option in ipairs(dailyCalendar.duration.menu.children) do
    if option.label and option.label:GetText() == "1 h" then option:Click() end
end
assert(dailyCalendar.duration.value == 60 and dayForecast.time:GetText() == "20:10 +1h")
dailyCalendar.duration:SetValue(180)
player.Calendar.Refresh(dailyCalendar)

local earlyDaily = host.Wire.Encode("L", late.id, R.now, day, "3")
host.Sync.Receive(host.Prefix, earlyDaily, "GUILD", late.name)
local earlyTimes = host.Wire.Encode("T", late.id, R.now, day, "4ec2")
host.Sync.Receive(host.Prefix, earlyTimes, "GUILD", late.name)
local earlyDetails = host.Wire.Encode("M", late.id, R.now, "HEALER", "3......")
local earlyRoles = host.Wire.Encode("B", late.id, R.now, "HEALER,DAMAGER", "3......")
host.Sync.Receive(host.Prefix, earlyRoles, "GUILD", late.name)
host.Sync.Receive(host.Prefix, earlyDetails, "GUILD", late.name)
assert(host.guildData.profiles[late.id] == nil)
local lateProfile = host.Wire.Encode("P", late.id, R.now, R.now, 3,
    "0/1200/180,0/1200/180,0/1200/180,0/1200/180,0/1200/180,0/1200/180,0/1200/180", "")
host.Sync.Receive(host.Prefix, lateProfile, "GUILD", late.name)
assert(daily.Override(host.guildData.profiles[late.id], day) == 3, "A daily snapshot may arrive before the weekly profile")
assert(daily.Times(host.guildData.profiles[late.id], day).start == 1260)
assert(host.guildData.profiles[late.id].role == "HEALER")
assert(host.PlayerRoles.Selection(host.guildData.profiles[late.id]).DAMAGER, "An older-format packet keeps the full role set")
assert(host.guildData.profiles[late.id].days[1].duration == 60 and host.guildData.profiles[late.id].days[1].level == 3)

assert(host.Sync.Propose("Hyjal Summit", day, 1210, 180) == nil)
host.Sync.Receive(host.Prefix, host.Wire.Encode("C", R.now, "Raid Officer"), "WHISPER", member.name)
assert(not host.Guild.CanSchedule(host.Guild.me))
host.Sync.Receive(host.Prefix, host.Wire.Encode("C", R.now, "Raid Officer"), "WHISPER", "Alma-NotTheGuild")
assert(not host.Guild.CanSchedule(host.Guild.me))
assert(leader.Sync.SavePolicy({ ["Raid Officer"] = true }))
assert(host.Guild.CanSchedule(host.Guild.me))
assert(player.guildData.policy.ranks["Raid Officer"])
assert(not player.Sync.Propose("Not allowed", day, 1210, 180))

local raids = host.Instances.List()
assert(#raids == 3 and #host.Instances.List("dungeon") == 0)
local instance = raids[1]
local raid = assert(host.Sync.Propose(instance.name, day, 1210, 180, instance))
local shared = player.guildData.raids[raid.id]
assert(shared.name == instance.name and shared.activity.key == instance.key and shared.activity.kind == "raid")
assert(player.Instances.ForRaid(shared).art ~= nil)
assert(player.Instances.FirstUpcoming({ { day = day, start = 10 }, shared }, date.Absolute(day, 10)) == shared)
assert(player.Notifications.count == 1)
player.Notifications.button:Click()
assert(player.Notifications.popup:IsShown())
player.Notifications.popup.rows[1]:Click()
local calendar = player.Window.views.calendar
assert(player.Window.active == "calendar" and calendar.invite:IsShown() and not calendar.forecast:IsShown())
assert(calendar.sidebarTabs.events:IsShown())
assert(calendar.sidebarTabs.events.active, "A proposal notification opens Events")
assert(player.Window.title.texture:find("TitleCinzel%.tga$"))
assert(player.Window.title.height == 32 and player.Window.title.anchor[5] == player.Window.logo.anchor[5])
local navigation = player.Window.tabs.availability
navigation.scripts.OnEnter(navigation)
assert(navigation.hover and navigation.appliedRadius == 9 and navigation.hoverEdge == "accent")
navigation.scripts.OnLeave(navigation)
assert(not navigation.hover)
assert(calendar.forecast.surface == nil and calendar.invite.surface == nil)
assert(#calendar.forecast.people.rows > 7 and #calendar.invite.people.rows > 7)
calendar.sidebarTabs.availability:Click()
assert(calendar.forecast:IsShown() and not calendar.invite:IsShown())
player.Calendar.Refresh(calendar)
assert(calendar.forecast:IsShown() and calendar.sidebarTab == "availability")
local sidebar = calendar.invite
local raidCell
assert(sidebar.kind:GetText() == "Proposed raid")
assert(sidebar.header.edge == "proposed" and sidebar.header.borderOverride == 2)
assert(sidebar.name:GetText() == "20:10 · " .. instance.name)
assert(sidebar.time:GetText() == "3h · " .. instance.size .. " players")
assert(sidebar.headerArt.activity.key == instance.key and sidebar.headerArt.texture:IsShown())
player.Calendar.Open(calendar, day + 1)
assert(not sidebar.body:IsShown() and sidebar.headerArt.activity == nil)
assert(not sidebar.headerArt.texture:IsShown())
player.Calendar.Open(calendar, day, raid.id)
assert(sidebar.headerArt.activity.key == instance.key and sidebar.headerArt.texture:IsShown())
local markedToday = 0
for _, cell in ipairs(player.Window.views.calendar.cells) do
    if cell.edge == "accent" then
        assert(cell.day == date.Today() and cell.label.tint == "accent" and cell.today == nil)
        markedToday = markedToday + 1
    end
    if cell.day == day then
        assert(cell.badge:IsShown())
        assert(cell.badge.anchor[1] == "TOPRIGHT" and cell.label.fontSize == 19)
        local firstAnchor, secondAnchor = cell.indicators[1].anchor, cell.indicators[2].anchor
        assert(firstAnchor[1] == "BOTTOMLEFT" and firstAnchor[3] == "BOTTOMLEFT" and firstAnchor[4] == 4 and firstAnchor[5] == 4)
        assert(secondAnchor[4] >= firstAnchor[4] + cell.indicators[1]:GetWidth() and secondAnchor[5] == firstAnchor[5])
        assert(cell.indicators[1].event.name == instance.name and cell.indicators[1].edge == "proposed")
        assert(cell.indicators[1].label:GetText() == "0")
        raidCell = cell
    end
end
assert(markedToday == 1, "Today stays marked while viewing a different day")
raidCell.indicators[1]:Click()
assert(calendar.invite:IsShown() and not calendar.forecast:IsShown() and calendar.selectedRaid == raid.id)
assert(sidebar.confirm:IsEnabled() and not sidebar.manage:IsShown() and not sidebar.add:IsShown())
sidebar.confirm:Click()
assert(host.guildData.replies[raid.id][member.id].answer == "yes")
assert(leader.guildData.replies[raid.id][member.id].answer == "yes")
R.Advance()
assert(host.guildData.replies[raid.id][member.id].answer == "yes" and sidebar.summary:GetText():find("^1 going"))
local indicator = raidCell.indicators[1]
assert(indicator.label:GetText() == "1")
assert(sidebar.people.items[1].member.class == "MAGE" and sidebar.people.items[1].name == "Ceri")
assert(sidebar.people.items[1].description == nil and sidebar.people.items[1].time == "20:10 +∞")
local attendeeRow = sidebar.people.rows[1]
assert(attendeeRow.name:GetText() == "Ceri" and attendeeRow.level == nil and not attendeeRow.remove:IsShown())
assert(attendeeRow.time:GetText():find("^20:10 %+") and attendeeRow.time:GetText():find("Infinity.tga", 1, true))
assert(calendar.forecast.people.rows[1].level:GetText() == "Medium")
local tooltip = R.clients[3].env.GameTooltip
indicator.scripts.OnEnter(indicator)
assert(tooltip:GetText() == "20:10 · " .. instance.name and tooltip.lines[1]:find("1 going", 1, true))
assert(#tooltip.doubleLines == 1 and tooltip.doubleLines[1][1] == "Ceri")
assert(tooltip.doubleLines[1][2]:find("^20:10 %+") and not tooltip.doubleLines[1][2]:find("Medium", 1, true))
local roster, profiles, replies = player.Guild.raidMembers, player.guildData.profiles, player.guildData.replies[raid.id]
for index = 1, 11 do
    local id = "Fixture-" .. index
    roster[id] = { name = id, class = "MAGE" }
    profiles[id], replies[id] = profiles[member.id], { answer = "yes" }
end
indicator.scripts.OnEnter(indicator)
assert(#tooltip.doubleLines == 10 and tooltip.lines[2] == "+2 more")
for index = 1, 11 do
    local id = "Fixture-" .. index
    roster[id], profiles[id], replies[id] = nil, nil, nil
end
indicator.scripts.OnLeave(indicator)
assert(not tooltip:IsShown())
sidebar.decline:Click()
R.Advance()
assert(host.guildData.replies[raid.id][member.id].answer == "no" and sidebar.summary:GetText():find("1 declined", 1, true))
assert(#sidebar.people.items == 0)
raidCell.scripts.OnEnter(raidCell)
assert(tooltip.lines[1]:find("Potential attendees", 1, true))
raidCell.scripts.OnLeave(raidCell)
assert(not player.Sync.Schedule(raid.id))
assert(not player.Sync.AddAttendee(raid.id, late.id) and not player.Sync.DeleteRaid(raid.id))
assert(not player.Sync.RemoveAttendee(raid.id, late.id))
assert(not player.Sync.EditRaid(raid.id, "Hyjal Summit", day, 1200, 180))

host.Window.ShowRaid(raid)
local hostSidebar = host.Window.views.calendar.invite
hostSidebar.add:Click()
local picker = host.GuildMemberPicker.picker
picker.search:SetText("Dara")
assert(picker.rows[1].member.id == late.id and not picker.rows[1].member.online)
picker.rows[1]:Click()
assert(host.guildData.replies[raid.id][late.id].assignedBy == officer.id)
assert(host.Sync.AddAttendee(raid.id, member.id))
R.Advance()
assert(player.guildData.replies[raid.id][member.id].answer == "yes")
assert(sidebar.response:GetText() == "Added by an organizer")
local oldAssignment = host.guildData.replies[raid.id][member.id]
local removeRow
for _, row in ipairs(hostSidebar.people.rows) do
    if row.item and row.item.member.id == member.id then removeRow = row; break end
end
assert(removeRow and removeRow.remove:IsShown())
removeRow.remove:Click()
assert(player.guildData.replies[raid.id][member.id].answer == "removed")
R.Advance()
assert(player.guildData.replies[raid.id][member.id].answer == "removed")
assert(#sidebar.people.items == 1 and indicator.label:GetText() == "1")
assert(sidebar.summary:GetText():find("0 declined", 1, true))
assert(sidebar.response:GetText() == "Removed by an organizer" and sidebar.confirm:IsEnabled())
local staleSignup = host.Wire.Encode("G", raid.id, member.id, oldAssignment.rev, officer.id)
player.Sync.Receive(player.Prefix, staleSignup, "GUILD", officer.name)
assert(player.guildData.replies[raid.id][member.id].answer == "removed")
local forgedRemoval = player.Wire.Encode("G", raid.id, late.id, R.now + 100, member.id, "removed")
host.Sync.Receive(host.Prefix, forgedRemoval, "GUILD", member.name)
assert(host.guildData.replies[raid.id][late.id].answer == "yes")
sidebar.confirm:Click()
R.Advance()
assert(host.guildData.replies[raid.id][member.id].answer == "yes" and sidebar.response:GetText() == "You're going")
sidebar.decline:Click()
R.Advance()
assert(host.guildData.replies[raid.id][member.id].answer == "no")
hostSidebar.manage:Click()
local menu = hostSidebar.manage.menu
assert(menu.statusChange.label:GetText() == "Schedule event")
menu.statusChange:Click()
assert(player.guildData.raids[raid.id].status == "scheduled")
assert(leader.guildData.raids[raid.id].status == "scheduled")
R.Advance()
assert(player.guildData.raids[raid.id].status == "scheduled")
assert(indicator.edge == "scheduled" and indicator.label:GetText() == "1")
assert(sidebar.header.edge == "scheduled")
assert(not player.Sync.Unschedule(raid.id))
local scheduled = host.Wire.Encode("R", raid.id, raid.rev, raid.actor, raid.status, raid.day, raid.start, raid.duration, raid.name)
hostSidebar.manage:Click()
assert(menu.statusChange.label:GetText() == "Return to proposal")
menu.statusChange:Click()
R.Advance()
assert(player.guildData.raids[raid.id].status == "proposed")
assert(indicator.edge == "proposed" and indicator.label:GetText() == "1")
assert(player.guildData.replies[raid.id][late.id].assignedBy == officer.id)
player.Sync.Receive(player.Prefix, scheduled, "GUILD", officer.name)
assert(player.guildData.raids[raid.id].status == "proposed", "An old scheduled record cannot undo a newer return to proposal")
assert(host.Sync.Schedule(raid.id))
R.Advance()
assert(player.guildData.raids[raid.id].status == "scheduled")
assert(player.Notifications.count == 0)
R.Advance(86401)
player.Notifications.Refresh()
assert(player.Notifications.count == 1, "A 1-day reminder should recur")
for _, theme in ipairs(player.Theme.Names) do
    player.Theme.Select(theme)
    R.Advance()
    assert(player.db.theme == theme)
    local expectedHeight = theme == "Graphite" and 36 or 50
    assert(player.Window.tabs.calendar:GetHeight() == expectedHeight)
    assert(calendar.sidebarTabs.events:GetHeight() == expectedHeight)
    local events, availability = calendar.sidebarTabs.events, calendar.sidebarTabs.availability
    assert(events:GetWidth() == availability:GetWidth() and events:GetWidth() * 2 == calendar.tabLine:GetWidth())
    assert(availability.anchor[4] - events.anchor[4] == events:GetWidth())
end
player.Window.Show("availability")
local availability = player.Window.views.availability
local startField = player.Window.views.raids.search
assert(startField.font == player.Theme.Font() and startField.fontFlags == "")
startField.rejectAddonFont = true
player.Theme.Select("Graphite")
assert(startField.font == "Fonts/FRIZQT__.TTF" and startField.fontFlags == "OUTLINE")
assert(availability.addDate == nil)
local row = availability.rows[1]
row.likelihood.buttons[5]:Click()
row.likelihood.buttons[5]:Click()
assert(row.likelihood.value == 4 and row.start:IsEnabled())
row.start:SetValue(23 * 60 + 45)
row.start:Click()
local clock = player.TimePicker.clock
assert(clock.hours.value == 23 and clock.minutes.value == 45 and clock.period == nil)
clock.hours.next:Click()
assert(clock.hours.value == 0 and clock.hours.rows[0].label:GetText() == "00")
clock.hours.scripts.OnMouseWheel(clock.hours, 1)
assert(clock.hours.value == 23)
clock.minutes.next:Click()
assert(clock.minutes.value == 0)
clock.minutes.scripts.OnMouseWheel(clock.minutes, 1)
assert(clock.minutes.value == 45)
for _ = 1, 2 do clock.hours.previous:Click() end
assert(clock.readout:GetText() == "21:45")
clock.apply:Click()
assert(row.start.value == 1305 and not clock:IsShown())
assert(row.start.label:GetText() == "21:45")
row.start:Click()
assert(clock.hours.value == 21 and clock.minutes.value == 45)
for _ = 1, 3 do clock.hours.next:Click() end
clock.minutes.next:Click()
clock.apply:Click()
assert(row.start.value == 0 and row.start.label:GetText() == "00:00")
row.start:SetValue(1177)
row.start:Click()
clock.apply:Click()
assert(row.start.value == 1177 and row.start.label:GetText() == "19:37")
row.duration.buttons[1]:Click()
assert(row.duration.value == 60)
row.duration.buttons[5]:Click()
assert(row.duration.value == 0)
player.Window.Show("raids")
local proposal = player.Window.views.raids
proposal.date:Click()
local calendarPicker = player.DatePicker.picker
calendarPicker.next:Click()
local pickedDay
for _, button in ipairs(calendarPicker.days) do
    if button:IsShown() and button:IsEnabled() then
        pickedDay = button.day
        button:Click()
        break
    end
end
assert(proposal.date.value == pickedDay and proposal.date.label:GetText() == date.Label(pickedDay, true))
assert(type(proposal.kind) ~= "table")
proposal.search:SetText("Deadmines")
assert(proposal.empty:IsShown())
proposal.search:SetText(instance.name)
proposal.rows[1]:Click()
assert(proposal.activity.name == instance.name and proposal.art.activity.art ~= nil)
player.Window.Show("settings")
host.Window.Show("settings")
leader.Window.Show("settings")
local memberSettings = player.Window.views.settings
local officerSettings = host.Window.views.settings
local masterSettings = leader.Window.views.settings
assert(memberSettings.sync == nil and memberSettings.syncHint:IsShown())
assert(not memberSettings.ranks[1]:IsShown() and not memberSettings.save:IsShown())
assert(not officerSettings.ranks[1]:IsShown() and not officerSettings.save:IsShown())
assert(masterSettings.ranks[1]:IsShown() and masterSettings.save:IsShown())
assert(memberSettings.permissions:GetText():find("Your Guild Master", 1, true))

member.online = false
late.online = true
for _, client in ipairs(R.clients) do
    if client.member.online then R.Event(client, "GUILD_ROSTER_UPDATE") end
end
local newcomer = R.Client(late).namespace
R.Advance(3)
assert(newcomer.guildData.policy.ranks["Raid Officer"])
assert(newcomer.guildData.raids[raid.id].status == "scheduled")
assert(newcomer.guildData.raids[raid.id].activity.key == instance.key)
assert(newcomer.guildData.profiles[member.id], "The organizer should relay offline availability")
assert(newcomer.guildData.profiles[member.id].role == "DAMAGER")
assert(newcomer.guildData.profiles[member.id].days[shortWeekday].duration == 60)
assert(newcomer.guildData.replies[raid.id][member.id].answer == "no", "The organizer should restore cached replies")
assert(newcomer.guildData.replies[raid.id][late.id].assignedBy == officer.id, "An offline sign-up should reach the member on login")

local leaderRaid = assert(leader.Sync.Propose("Onyxia's Lair", date.Today() + 2, 1200, 180, raids[2]))
leader.Sync.SaveProfile(slot1, {}, 3)
local cacheDay = date.Today() + 2
assert(leader.Sync.SetDailyLikelihood(cacheDay, 1))
assert(leader.Sync.SetDailyTime(cacheDay, "start", 1260))
assert(newcomer.guildData.raids[leaderRaid.id] and not newcomer.guildData.raids[leaderRaid.id].peerCache)
assert(daily.Times(newcomer.guildData.profiles[master.id], cacheDay).start == 1260)
master.online, officer.online = false, false
local cacheMember = R.Member("Player-1-E", "Eris-Forever", "Member", 2)
for _, client in ipairs(R.clients) do
    if client.member.online then R.Event(client, "GUILD_ROSTER_UPDATE") end
end
local cachedClient = R.Client(cacheMember).namespace
R.Advance(2)
R.Advance(4)
assert(not cachedClient.guildData.raids[leaderRaid.id], "A regular online member cannot relay a proposal")
assert(cachedClient.guildData.profiles[master.id].peerCache, "Catch up on an offline member's profile via the cache")
assert(cachedClient.guildData.profiles[master.id].role == "TANK")
assert(cachedClient.PlayerRoles.Selection(cachedClient.guildData.profiles[master.id]).HEALER,
    "Offline data includes secondary roles")
assert(not cachedClient.guildData.policy, "A peer cache cannot grant guild permissions")
assert(cachedClient.guildData.profiles[master.id].days[weekday].duration == 0)
assert(daily.Override(cachedClient.guildData.profiles[master.id], cacheDay) == 1)
assert(daily.Times(cachedClient.guildData.profiles[master.id], cacheDay).start == 1260)
master.online = true
assert(leader.Sync.Schedule(leaderRaid.id))
R.Advance()
assert(cachedClient.guildData.raids[leaderRaid.id].status == "scheduled")
assert(not cachedClient.guildData.raids[leaderRaid.id].peerCache, "The organizer provides the confirmed event")

assert(leader.Sync.AddAttendee(leaderRaid.id, late.id))
R.Advance()
local originalDay, originalName = leaderRaid.day, leaderRaid.name
leader.Window.ShowRaid(leaderRaid)
local leaderSidebar = leader.Window.views.calendar.invite
leaderSidebar.manage:Click()
leaderSidebar.manage.menu.edit:Click()
local editor = leader.Window.views.raids
assert(editor.editing.id == leaderRaid.id and editor.date.value == originalDay and editor.activity.name == originalName)
editor.date:SetValue(originalDay + 1)
editor.start:SetValue(1260)
editor.publish:Click()
local edited = cachedClient.guildData.raids[leaderRaid.id]
assert(edited.day == originalDay + 1 and edited.start == 1260 and edited.status == "scheduled")
assert(cachedClient.guildData.replies[leaderRaid.id][late.id].assignedBy == master.id)

leaderSidebar.manage:Click()
leaderSidebar.manage.menu.delete:Click()
local deletion = leader.EventActions.confirmation
assert(deletion:IsShown() and leader.guildData.raids[leaderRaid.id])
deletion.confirm:Click()
assert(not cachedClient.guildData.raids[leaderRaid.id] and not cachedClient.guildData.replies[leaderRaid.id])
local tombstone = cachedClient.guildData.deletedRaids[leaderRaid.id]
assert(tombstone and not tombstone.peerCache)
local old = leader.Wire.Encode("R", edited.id, edited.rev, edited.actor, edited.status, edited.day, edited.start, edited.duration, edited.name)
cachedClient.Sync.Receive(cachedClient.Prefix, old, "GUILD", master.name)
assert(not cachedClient.guildData.raids[leaderRaid.id], "A late event packet must not resurrect a deletion")

local returning = R.Member("Player-1-F", "Fia-Forever", "Member", 2)
for _, client in ipairs(R.clients) do
    if client.member.online then R.Event(client, "GUILD_ROSTER_UPDATE") end
end
local removalRaid = assert(leader.Sync.Propose("Onyxia's Lair", date.Today() + 2, 1200, 180, raids[2]))
assert(leader.Sync.AddAttendee(removalRaid.id, member.id))
local oldReply = leader.guildData.replies[removalRaid.id][member.id]
assert(leader.Sync.RemoveAttendee(removalRaid.id, member.id), "Organizers can remove a member who is offline")
R.Advance()
local saved = { guilds = { ["club:7821"] = {
    raids = { [edited.id] = edited, [removalRaid.id] = removalRaid },
    replies = { [removalRaid.id] = { [member.id] = oldReply } },
    profiles = {},
} } }
local returningClient = R.Client(returning, saved).namespace
R.Advance(3)
assert(returningClient.guildData.deletedRaids[edited.id] and not returningClient.guildData.raids[edited.id])
assert(returningClient.guildData.replies[removalRaid.id][member.id].answer == "removed",
    "A returning client should replace an old sign-up with the organizer's removal")

local leaderClient = R.clients[1]
local chat = leaderClient.env.C_ChatInfo
local send = chat.SendAddonMessage
local throttle = leaderClient.env.Enum.SendAddonMessageResult.AddonMessageThrottle
local fragmentsSent, blockedAttempts, resumed = 0, 0, false
chat.SendAddonMessage = function(prefix, packet, channel, target)
    if channel == "GUILD" and packet:sub(1, 1) == "~" then
        if fragmentsSent > 0 and not resumed then
            blockedAttempts = blockedAttempts + 1
            return throttle
        end
        fragmentsSent = fragmentsSent + 1
    end
    return send(prefix, packet, channel, target)
end
local manyDates = {}
local firstExcluded = date.Today() + 1
local lastExcluded = firstExcluded + 49
for day = firstExcluded, lastExcluded do manyDates[day] = true end
leader.Sync.SaveProfile(slot1, manyDates, 3)
assert(fragmentsSent == 1 and blockedAttempts == 1, "A live save sends immediately until the game limits it")
assert(not cachedClient.guildData.profiles[master.id].excluded[lastExcluded])
R.Advance(61)
assert(blockedAttempts > 5, "A temporarily throttled update stays in the queue")
resumed = true
R.Advance()
assert(cachedClient.guildData.profiles[master.id].excluded[lastExcluded], "A throttled multipart update reaches online peers")
assert(newcomer.guildData.profiles[master.id].excluded[lastExcluded])
chat.SendAddonMessage = send

for _, client in ipairs(R.clients) do client.member.online = client == leaderClient end
R.Event(leaderClient, "GUILD_ROSTER_UPDATE")
R.Advance(10)
local soloHello = leader.Sync.lastHello
late.online = true
R.Event(leaderClient, "GUILD_ROSTER_UPDATE")
assert(leader.Sync.lastHello > soloHello, "The first online guildmate triggers automatic catch-up")
local firstPeerHello = leader.Sync.lastHello
R.Advance(10)
R.Event(leaderClient, "GUILD_ROSTER_UPDATE")
assert(leader.Sync.lastHello == firstPeerHello, "An unchanged roster does not retrigger catch-up")

dofile("tests/game_calendar.lua")(R, leaderClient, newcomer)
dofile("tests/time_zones.lua")(R, leaderClient, newcomer)
dofile("tests/sync_reconciliation.lua")
dofile("tests/sync_receipts.lua")
dofile("tests/raid_only.lua")
dofile("tests/raid_variants.lua")
dofile("tests/calendar_history_and_roles.lua")
dofile("tests/wow_calendar_overlay.lua")
dofile("tests/availability_roster.lua")
dofile("tests/native_tabs.lua")
dofile("tests/calendar_priority.lua")
dofile("tests/calendar_event_carousel.lua")
dofile("tests/essential.lua")
dofile("tests/calendar_slots.lua")
dofile("tests/calendar_guild_notice.lua")
dofile("tests/raid_level_requirement.lua")
dofile("tests/window_scale.lua")
dofile("tests/time_format.lua")

print("PASS: calendar publishing and raid overlay, raids and roles, guild sync and roster, native tabs, priority forecasts, overrides, carousels, Essential mode, and time formats.")
