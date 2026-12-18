local R = dofile("tests/runtime.lua")
local unpack = table.unpack or unpack
local leader = R.Member("Player-3-A", "Alma-Forever", "Guild Master", 0)
local officer = R.Member("Player-3-B", "Bryn-Forever", "Raid Officer", 1)
local first = R.Member("Player-3-C", "Ceri-Forever", "Member", 2)
local second = R.Member("Player-3-D", "Dara-Forever", "Member", 2)
local masterClient, officerClient = R.Client(leader), R.Client(officer)
local firstClient, secondClient = R.Client(first), R.Client(second)
local master, organizer = masterClient.namespace, officerClient.namespace
local north, south = firstClient.namespace, secondClient.namespace
local date, day = master.Date, master.Date.Today() + 2
R.Advance(3)
assert(master.Sync.SavePolicy({ ["Raid Officer"] = true }))

local function week()
    local rows = {}
    for index = 1, 7 do rows[index] = { start = 1200, duration = 180, level = 2 } end
    return rows
end

local function receive(client, kind, sender, ...)
    local wire = client.Wire.Encode(kind, ...)
    client.Sync.Receive(client.Prefix, wire, kind == kind:lower() and "WHISPER" or "GUILD", sender.name)
end

local function eventFields(raid)
    local slot, approval = raid.slot, raid.approval
    local activity = raid.activity
    return { raid.id, slot.rev, slot.actor, raid.day, raid.start, raid.duration, raid.name,
        activity and activity.kind or "", activity and activity.key or "",
        slot.baseRev or 0, slot.baseActor or "", approval.rev, approval.actor, approval.status,
        approval.slotRev, approval.slotActor }
end

assert(master.Sync.SaveProfile(week(), {}, 3, "TANK"))
local profile = north.guildData.profiles[leader.id]
local days = "4/1210/180,4/1210/180,4/1210/180,4/1210/180,4/1210/180,4/1210/180,4/1210/180"
north.Sync.cacheSource, north.Sync.cacheUntil = second.id, R.now + 30
receive(north, "p", second, leader.id, profile.rev + 2, R.now, 3, days, "")
local candidateKey = north.SyncVersion.Key("P", leader.id)
assert(north.guildData.profiles[leader.id] == profile)
assert(north.guildData.syncCandidates[candidateKey].rev == profile.rev + 2)
receive(north, "P", leader, leader.id, profile.rev - 1, R.now, 3, days, "")
assert(north.guildData.profiles[leader.id] == profile and north.guildData.syncCandidates[candidateKey])
receive(north, "P", leader, leader.id, profile.rev + 2, R.now, 3, days, "")
assert(north.guildData.profiles[leader.id].days[1].level == 4 and not north.guildData.syncCandidates[candidateKey])

-- A newer packet for a different date must not erase a change or clear-marker.
receive(north, "D", leader, leader.id, day + 1, R.now + 4, "4")
receive(north, "D", leader, leader.id, day, R.now + 2, "2")
receive(north, "D", leader, leader.id, day + 1, R.now + 5, ".")
receive(north, "D", leader, leader.id, day + 1, R.now + 4, "4")
local editedDays = north.guildData.profiles[leader.id]
assert(north.DailyAvailability.Override(editedDays, day) == 2)
assert(north.DailyAvailability.Override(editedDays, day + 1) == nil)
assert(editedDays.daily.marks[day + 1].rev == R.now + 5)

local raid = assert(master.Sync.Propose("Onyxia", day, 1200, 180))
local editClient, scheduleClient = masterClient.env.C_ChatInfo, officerClient.env.C_ChatInfo
local sendEdit, sendSchedule = editClient.SendAddonMessage, scheduleClient.SendAddonMessage
editClient.SendAddonMessage, scheduleClient.SendAddonMessage = function() return 0 end, function() return 0 end
local edited = assert(master.Sync.EditRaid(raid.id, raid.name, day, 1260, 180))
assert(organizer.Sync.Schedule(raid.id))
local scheduled = organizer.guildData.raids[raid.id]
editClient.SendAddonMessage, scheduleClient.SendAddonMessage = sendEdit, sendSchedule

receive(north, "E", leader, unpack(eventFields(edited)))
receive(north, "E", officer, unpack(eventFields(scheduled)))
receive(south, "E", officer, unpack(eventFields(scheduled)))
receive(south, "E", leader, unpack(eventFields(edited)))
for _, client in ipairs({ north, south }) do
    local event = client.guildData.raids[raid.id]
    assert(event.start == 1260 and event.status == "proposed" and event.needsApproval)
    assert(event.approval.slotRev ~= event.slot.rev)
    receive(client, "R", officer, raid.id, scheduled.rev, officer.id, "scheduled", day, 1200, 180, raid.name)
    assert(client.guildData.raids[raid.id] == event, "Legacy projection cannot re-approve the old time")
end
receive(master, "E", officer, unpack(eventFields(scheduled)))
receive(organizer, "E", leader, unpack(eventFields(edited)))
assert(master.Sync.Schedule(raid.id))
assert(north.guildData.raids[raid.id].status == "scheduled")
assert(south.guildData.raids[raid.id].start == 1260)
assert(master.Sync.DeleteRaid(raid.id))
receive(north, "E", officer, unpack(eventFields(scheduled)))
assert(not north.guildData.raids[raid.id] and north.guildData.deletedRaids[raid.id])

-- Regular members cannot relay event changes. A different organizer can restore confirmed records.
second.online = false
local onlyNorth = assert(master.Sync.Propose("Hyjal Summit", day, 1300, 180))
second.online, first.online = true, false
local onlySouth = assert(master.Sync.Propose("The Barrow Deeps", day, 1310, 180))
assert(north.guildData.raids[onlyNorth.id] and not north.guildData.raids[onlySouth.id])
assert(south.guildData.raids[onlySouth.id] and not south.guildData.raids[onlyNorth.id])
local retained = assert(master.Sync.Propose("Onyxia", day + 1, 1200, 180))
leader.online, officer.online, first.online = false, false, true
local late = R.Member("Player-3-E", "Eris-Forever", "Member", 2)
R.Event(firstClient, "GUILD_ROSTER_UPDATE")
R.Event(secondClient, "GUILD_ROSTER_UPDATE")
local cachedRaid = {}
for key, value in pairs(onlyNorth) do cachedRaid[key] = value end
cachedRaid.peerCache = true
local saved = { guilds = { [master.Guild.key] = {
    policy = master.guildData.policy,
    profiles = {}, replies = {},
    raids = { [onlyNorth.id] = cachedRaid, [retained.id] = retained },
    deletedRaids = { [onlySouth.id] = { actor = leader.id, rev = R.now, peerCache = true } },
    syncCandidates = { ["R:" .. retained.id] = { actor = leader.id, rev = R.now, at = R.now } },
} } }
local lateClient = R.Client(late, saved)
R.Advance(3)
R.Advance(2)
local catchup = lateClient.namespace.guildData
assert(not catchup.raids[onlyNorth.id] and not catchup.raids[onlySouth.id])
assert(not catchup.deletedRaids[onlySouth.id] and not catchup.deletedRaids[raid.id])
assert(catchup.raids[retained.id] == retained and not catchup.syncCandidates["R:" .. retained.id])

R.Advance(11)
officer.online = true
R.Event(officerClient, "GUILD_ROSTER_UPDATE")
R.Event(lateClient, "GUILD_ROSTER_UPDATE")
assert(lateClient.namespace.Sync.Request(true))
R.Advance(3)
assert(catchup.raids[onlyNorth.id] and not catchup.raids[onlyNorth.id].peerCache)
assert(catchup.raids[onlySouth.id] and not catchup.raids[onlySouth.id].peerCache)
assert(catchup.deletedRaids[raid.id] and not catchup.raids[raid.id])
