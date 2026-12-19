local _, TTR = ...
local Guild, Date, Sync = TTR.Guild, TTR.Date, TTR.Sync
local EventState, Instances = TTR.EventState, TTR.Instances
local Events = {}
TTR.Events = Events

function Events.CanManage(raid)
    return Instances.IsRaid(raid) and not raid.peerCache and Guild.CanSchedule(Guild.me)
end

function Events.IsOpen(raid)
    return Instances.IsRaid(raid) and Date.Absolute(raid.day, raid.start) > TTR.Now()
end

function Events.Chronological(left, right)
    if left.day ~= right.day then return left.day < right.day end
    if left.start ~= right.start then return left.start < right.start end
    return left.id < right.id
end

function Events.Version(raid)
    return { id = raid.id, rev = raid.rev, actor = raid.actor, stamp = EventState.Stamp(raid) }
end

function Events.Matches(raid, expected)
    return raid and expected and (not expected.id or raid.id == expected.id) and raid.rev == expected.rev and raid.actor == expected.actor and
        (expected.stamp == nil or EventState.Stamp(raid) == expected.stamp)
end

function Events.Label(raid)
    local Zone = TTR.TimeZone
    local _, clock = Zone.Local(Zone.Current(), raid.day * 1440 + raid.start)
    return Date.Clock(clock) .. " · " .. raid.name
end

local function timingValid(day, start, duration)
    return TTR.IsDuration(duration) and TTR.Int(day, Date.Today(), Date.Today() + TTR.FutureDays + 1) and
        TTR.Int(start, 0, 1439) and Date.Absolute(day, start) > TTR.Now()
end

local function activityRef(name, activity)
    if not name or not Instances.IsRaid({ name = name, activity = activity }) then return end
    local raid = activity or Instances.ForRaid({ name = name })
    return { key = raid.key, kind = "raid" }
end

function Sync.Propose(name, day, start, duration, activity)
    if not Guild.CanSchedule(Guild.me) then return nil, "Your guild rank cannot create events." end
    name = Sync.CleanEventName(name)
    local reference = activityRef(name, activity)
    if not reference then return nil, "Choose a raid." end
    if not timingValid(day, start, duration) then return nil, "Choose a future date and a valid start time." end

    local data = TTR.guildData
    local stamp, sequence = TTR.Now(), 1
    local prefix = TTR.playerID .. "/" .. stamp .. "-"
    local id = prefix .. sequence
    while data.raids[id] or data.deletedRaids[id] do
        sequence = sequence + 1
        id = prefix .. sequence
    end
    local raid = { id = id, actor = TTR.playerID, status = "proposed", rev = stamp, day = day,
        start = start, duration = duration, name = name, activity = reference }
    data.raids[id] = EventState.New(raid)
    TTR.character.seen[id] = stamp
    Sync.BroadcastEvent(raid)
    return raid
end

function Sync.EditRaid(id, name, day, start, duration, activity, expected)
    local data = TTR.guildData
    local raid = data and data.raids[id]
    if not Events.CanManage(raid) then return nil, "This event is unavailable for editing." end
    if expected and not Events.Matches(raid, expected) then
        return nil, "This event has changed. Reopen it before editing."
    end
    name = Sync.CleanEventName(name)
    local reference = activityRef(name, activity)
    if not reference then return nil, "Choose a raid." end
    if not timingValid(day, start, duration) then return nil, "Choose a future date and a valid start time." end

    local updated = { id = id, actor = TTR.playerID, rev = TTR.NextRevision(raid.rev), status = raid.status, day = day,
        start = start, duration = duration, name = name, activity = reference }
    if EventState.SameTerm(raid, updated) then return raid end
    data.raids[id] = EventState.Edit(raid, updated)
    Sync.BroadcastEvent(updated)
    return updated
end

function Sync.DeleteRaid(id)
    local data = TTR.guildData
    local raid = data and data.raids[id]
    if not Events.CanManage(raid) then return end
    local deletion = { rev = TTR.NextRevision(raid.rev), actor = TTR.playerID }
    data.deletedRaids[id] = deletion
    data.raids[id], data.replies[id] = nil, nil
    Sync.BroadcastDeletion(id, deletion)
    return true
end

local function changeStatus(id, oldStatus, newStatus)
    local raid = TTR.guildData and TTR.guildData.raids[id]
    if not Events.CanManage(raid) or not Events.IsOpen(raid) or raid.status ~= oldStatus then return end
    EventState.ChangeStatus(raid, TTR.NextRevision(raid.rev), TTR.playerID, newStatus)
    Sync.BroadcastEvent(raid)
    return true
end

function Sync.Schedule(id)
    return changeStatus(id, "proposed", "scheduled")
end

function Sync.Unschedule(id)
    return changeStatus(id, "scheduled", "proposed")
end

local function saveReply(id, member, answer, assignedBy)
    local data = TTR.guildData
    local replies = data.replies[id] or {}
    local old = replies[member]
    if old and old.answer == answer and not old.peerCache then return true end
    local reply = { answer = answer, rev = TTR.NextRevision(old and old.rev), assignedBy = assignedBy }
    data.replies[id] = replies
    replies[member] = reply
    if member == TTR.playerID then TTR.character.seen[id] = TTR.Now() end
    Sync.BroadcastReply(id, member, reply)
    return true
end

function Sync.Reply(id, answer)
    local raid = TTR.guildData and TTR.guildData.raids[id]
    if not Guild.raidMembers[TTR.playerID] or not Events.IsOpen(raid) or (answer ~= "yes" and answer ~= "no") then return end
    return saveReply(id, TTR.playerID, answer)
end

function Sync.AddAttendee(id, member)
    local raid = TTR.guildData and TTR.guildData.raids[id]
    if not Guild.raidMembers[member] or not Events.CanManage(raid) or not Events.IsOpen(raid) then return end
    return saveReply(id, member, "yes", TTR.playerID)
end

function Sync.RemoveAttendee(id, member)
    local data = TTR.guildData
    local raid = data and data.raids[id]
    if not Guild.members[member] or not Events.CanManage(raid) or not Events.IsOpen(raid) then return end
    local reply = data.replies[id] and data.replies[id][member]
    if not reply or reply.answer ~= "yes" then return end
    return saveReply(id, member, "removed", TTR.playerID)
end
