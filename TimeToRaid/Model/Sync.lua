local _, TTR = ...
local Guild, Date, Wire, Daily = TTR.Guild, TTR.Date, TTR.Wire, TTR.DailyAvailability
local Roles, Zone = TTR.PlayerRoles, TTR.TimeZone
local Versions, Diff = TTR.SyncVersion, TTR.SyncDiff
local Receipts = TTR.SyncReceipts
local EventState = TTR.EventState
local Instances = TTR.Instances
local Queue = TTR.SyncQueue
local enqueue = Queue.Enqueue
local Sync = { lastHello = 0, repliesTo = {}, cacheReplies = {}, peers = {},
    unlimited = {}, activities = {}, pendingDaily = {}, pendingDetails = {} }
TTR.Sync = Sync

local function isID(value, limit)
    return type(value) == "string" and #value <= limit and value:match("^[%w%-/]+$") ~= nil
end

local function revision(value)
    return TTR.Int(value, 1, TTR.Now() + 300)
end

function Sync.Start()
    Sync.available = Queue.Start()
end

local function publishDaily(id, daily, target, bulk, cached, zoned)
    if not daily or daily.peerCache and not cached then return end
    local first, codes = Daily.Pack(daily.levels)
    local kind = zoned and (cached and "v" or "V") or (cached and "l" or "L")
    enqueue(Wire.Encode(kind, id, daily.rev, first, codes), target, bulk)
end

local function publishDayTimes(id, times, target, bulk, cached, zoned)
    if not times or times.peerCache and not cached then return end
    local first, codes = Daily.PackTimes(times.entries)
    local kind = zoned and (cached and "f" or "F") or (cached and "t" or "T")
    enqueue(Wire.Encode(kind, id, times.rev, first, codes), target, bulk)
end

local function publishDate(id, day, mark, value, timing, target, bulk, cached)
    if timing then
        enqueue(Wire.Encode(cached and "s" or "S", id, day, mark.rev, value and value.start or ".",
            value and value.duration or "."), target, bulk)
    else
        enqueue(Wire.Encode(cached and "d" or "D", id, day, mark.rev, value == nil and "." or value), target, bulk)
    end
end

local function publishProfile(id, profile, target, bulk, cached, weeklyOnly)
    local days, dates, shortDays, mask = {}, {}, {}, 0
    local hasShortDay = false
    local zoned = profile.zone and profile.zone ~= Zone.UTC
    for index, entry in ipairs(profile.days) do
        local unlimited = entry.duration == 0
        if unlimited and not zoned then mask = mask + 2 ^ (index - 1) end
        -- Earlier clients cannot represent an hour of availability.
        if zoned then
            days[index] = string.format("%d/%d/%d", entry.level, entry.start, entry.duration)
            shortDays[index] = "."
        elseif entry.duration == 60 then
            days[index] = string.format("0/%d/120", entry.start)
            shortDays[index], hasShortDay = tostring(entry.level), true
        else
            days[index] = string.format("%d/%d/%d", entry.level, entry.start, unlimited and not cached and 240 or entry.duration)
            shortDays[index] = "."
        end
    end
    for day in pairs(profile.excluded) do dates[#dates + 1] = day end
    table.sort(dates)
    local weekly, excluded = table.concat(days, ","), table.concat(dates, ",")
    if zoned then
        enqueue(Wire.Encode(cached and "z" or "Z", id, profile.rev, profile.updated, profile.interval, weekly, excluded, profile.zone),
            target, bulk)
    else
        enqueue(Wire.Encode(cached and "p" or "P", id, profile.rev, profile.updated, profile.interval, weekly, excluded), target, bulk)
    end
    if not cached and mask > 0 then enqueue(Wire.Encode("U", id, profile.rev, mask), target, bulk) end
    if cached or not (profile.details and profile.details.peerCache) then
        local selection, roles = Roles.Selection(profile) or {}, {}
        for _, role in ipairs(TTR.Roles) do
            if selection[role] then roles[#roles + 1] = role end
        end
        local short = table.concat(shortDays)
        if roles[1] or hasShortDay then
            -- 0.6.3 clients can still read one role and the one-hour days.
            enqueue(Wire.Encode(cached and "m" or "M", id, profile.rev, roles[1] or "", short), target, bulk)
        end
        if #roles > 1 then
            enqueue(Wire.Encode(cached and "b" or "B", id, profile.rev, table.concat(roles, ","), short), target, bulk)
        end
    end
    if not weeklyOnly then
        publishDaily(id, profile.daily, target, bulk, cached, zoned)
        publishDayTimes(id, profile.dailyTimes, target, bulk, cached, zoned)
    end
end

local function publishRaid(raid, target, bulk, cached)
    if not Instances.IsRaid(raid) then return end
    if raid.slot then
        local term, approval, activity = raid.slot, raid.approval, raid.activity
        enqueue(Wire.Encode(cached and "e" or "E", raid.id, term.rev, term.actor, raid.day, raid.start, raid.duration, raid.name,
            activity and activity.kind or "", activity and activity.key or "", term.baseRev or 0, term.baseActor or "",
            approval.rev, approval.actor, approval.status, approval.slotRev, approval.slotActor), target, bulk)
    end
    if cached then
        local activity = raid.activity
        enqueue(Wire.Encode("r", raid.id, raid.rev, raid.actor, raid.status, raid.day, raid.start, raid.duration, raid.name,
            activity and activity.kind or "", activity and activity.key or ""), target, bulk)
        return
    end
    enqueue(Wire.Encode("R", raid.id, raid.rev, raid.actor, raid.status, raid.day, raid.start, raid.duration, raid.name), target, bulk)
    if raid.activity then
        enqueue(Wire.Encode("I", raid.id, raid.rev, raid.actor, raid.activity.kind, raid.activity.key), target, bulk)
    end
end

local function replyMessage(raidID, id, reply, cached)
    if reply.assignedBy then
        local kind = cached and "g" or "G"
        if reply.answer == "removed" then
            return Wire.Encode(kind, raidID, id, reply.rev, reply.assignedBy, reply.answer)
        end
        return Wire.Encode(kind, raidID, id, reply.rev, reply.assignedBy)
    end
    return Wire.Encode(cached and "a" or "A", raidID, id, reply.rev, reply.answer)
end

local function deletionMessage(id, deletion, cached)
    return Wire.Encode(cached and "x" or "X", id, deletion.rev, deletion.actor)
end

local function calendarLinkMessage(id, link)
    return Wire.Encode("N", id, link.rev, link.nativeID or "", link.day or "")
end

local function publishCalendarLinks(target, includeGuild)
    for id, link in pairs(TTR.guildData.calendarLinks or {}) do
        if Instances.IsRaid(TTR.guildData.raids[id]) and (includeGuild or link.author == TTR.playerID) then
            enqueue(calendarLinkMessage(id, link), target, true)
        end
    end
end

local function policyMessage(policy)
    local ranks = {}
    for name in pairs(policy.ranks) do ranks[#ranks + 1] = name end
    table.sort(ranks)
    return Wire.Encode("C", policy.rev, unpack(ranks))
end

function Diff.Send(entry, target)
    local kind, id, record = entry.kind, entry.id, entry.record
    local cached = not entry.verified
    if kind == "P" then publishProfile(id, record, target, true, cached, true)
    elseif kind == "L" then publishDaily(id, record, target, true, cached, entry.zoned)
    elseif kind == "T" then publishDayTimes(id, record, target, true, cached, entry.zoned)
    elseif kind == "D" or kind == "S" then publishDate(id, entry.member, record, entry.value, kind == "S", target, true, cached)
    elseif kind == "R" then publishRaid(record, target, true, cached)
    elseif kind == "X" then enqueue(deletionMessage(id, record, cached), target, true)
    elseif kind == "A" then enqueue(replyMessage(id, entry.member, record, cached), target, true)
    elseif kind == "C" and not cached then enqueue(policyMessage(record), target, true)
    elseif kind == "N" and not cached then enqueue(calendarLinkMessage(id, record), target, true) end
end

local function publishOwn()
    local data = TTR.guildData
    local id = TTR.playerID
    local policy = data.policy
    if Guild.me.order == 0 and policy and policy.author == id then enqueue(policyMessage(policy), nil, true) end
    if TTR.character.profile then publishProfile(id, TTR.character.profile, nil, true) end
    for raidID, raid in pairs(data.raids) do
        if Instances.IsRaid(raid) then
            if raid.actor == id and not raid.peerCache and Guild.CanSchedule(Guild.me) then publishRaid(raid, nil, true) end
            for member, reply in pairs(data.replies[raidID] or {}) do
                if not reply.peerCache and (not reply.assignedBy and member == id or
                    reply.assignedBy == id and Guild.CanSchedule(Guild.me)) then
                    enqueue(replyMessage(raidID, member, reply), nil, true)
                end
            end
        end
    end
    if Guild.CanSchedule(Guild.me) then
        publishCalendarLinks()
        for raidID, deletion in pairs(data.deletedRaids) do
            if deletion.actor == id and not deletion.peerCache then enqueue(deletionMessage(raidID, deletion), nil, true) end
        end
    end
end

function Sync.Request(force)
    if not Guild.me or not Sync.available then return end
    local now = TTR.Now()
    if now - Sync.lastHello < (force and 10 or 90) then return end
    Sync.lastHello = now
    Diff.Request()
    enqueue(Wire.Encode("H"))
    local offers = {}
    Sync.offers = offers
    C_Timer.After(3, function()
        if Sync.offers ~= offers then return end
        Sync.offers = nil
        local bestID, best
        for id, offer in pairs(offers) do
            if not best or offer.score > best.score or offer.score == best.score and id < bestID then
                bestID, best = id, offer
            end
        end
        if best then
            Sync.cacheSource, Sync.cacheUntil = bestID, TTR.Now() + 1200
            enqueue(Wire.Encode("Q"), best.name)
        end
    end)
    return true
end

function Sync.GuildReady(changed)
    if changed then
        Sync.lastHello = 0
        Sync.repliesTo = {}
        Sync.cacheReplies = {}
        Sync.offers, Sync.cacheSource, Sync.cacheUntil = nil, nil, nil
        Sync.peers = {}
        Diff.Reset()
        Queue.Reset()
        Sync.unlimited, Sync.activities, Sync.pendingDaily, Sync.pendingDetails = {}, {}, {}, {}
        Wire.incoming = {}
    end
    Receipts.GuildReady(changed)
    if not Guild.me or not (changed or Sync.lastHello == 0) then return end
    Guild.Prune()
    local key = Guild.key
    C_Timer.After(1, function()
        if Guild.key == key and Guild.me then
            publishOwn()
            Sync.Request()
        end
    end)
end

local newest, newerRecord, newerDaily = Versions.Newer, Versions.Accept, Versions.Accept

local function acceptVersion(key, previous, incoming, cached)
    if cached then Versions.Remember(key, incoming, previous) end
    if not newerRecord(previous, incoming, cached) then return end
    if not cached then Versions.Confirm(key, incoming) end
    return true
end

local function trustedOwner(sender, id)
    return Guild.members[id] and (sender.id == id or Guild.CanSchedule(sender))
end

local function applyUnlimited(profile, mask)
    for index, entry in ipairs(profile.days) do
        if math.floor(mask / 2 ^ (index - 1)) % 2 == 1 then entry.duration = 0 end
    end
end

local function acceptUnlimited(fields, sender)
    local id, rev, mask = fields[3], revision(fields[4]), TTR.Int(fields[5], 1, 127)
    if #fields ~= 5 or not rev or not mask or id == TTR.playerID or not trustedOwner(sender, id) then return end
    local profile = TTR.guildData.profiles[id]
    if profile and profile.rev == rev and not profile.peerCache then
        applyUnlimited(profile, mask)
        return true
    end
    local pending = Sync.unlimited[id]
    if (not profile or profile.peerCache or profile.rev < rev) and (not pending or pending.rev < rev) then
        Sync.unlimited[id] = { rev = rev, mask = mask }
    end
end

local function applyProfileDetails(profile, details)
    profile.details, profile.role, profile.roles = details, details.role, details.roles
    for index, entry in ipairs(profile.days) do
        local level = tonumber(details.shortDays:sub(index, index))
        if level then entry.level, entry.duration = level, 60 end
    end
end

local function newerDetails(previous, incoming)
    if previous and previous.rev == incoming.rev and (previous.roles ~= nil) ~= (incoming.roles ~= nil) then
        if incoming.roles then
            return not incoming.peerCache or previous.peerCache or
                previous.role == incoming.role and previous.shortDays == incoming.shortDays
        end
        return previous.peerCache and not incoming.peerCache and
            (previous.role ~= incoming.role or previous.shortDays ~= incoming.shortDays)
    end
    return newerDaily(previous, incoming, incoming.peerCache)
end

local function acceptProfileDetails(fields, sender, cached, multiple)
    local id, rev, roleText, shortDays = fields[3], revision(fields[4]), fields[5], fields[6]
    if #fields ~= 6 or not rev or id == TTR.playerID or not Guild.members[id] or
        not (cached or trustedOwner(sender, id)) or
        #shortDays ~= 7 or shortDays:find("[^0-4.]") then return end

    local role, roles
    if multiple then
        local entries = Wire.Split(roleText, ",")
        if #entries < 2 or #entries > #TTR.Roles then return end
        roles = {}
        for _, entry in ipairs(entries) do
            if not TTR.RoleNames[entry] or roles[entry] then return end
            roles[entry] = true
        end
        role = entries[1]
    elseif roleText ~= "" then
        if not TTR.RoleNames[roleText] then return end
        role = roleText
    end

    local profile = TTR.guildData.profiles[id]
    if profile and profile.rev > rev then return end
    local details = { rev = rev, role = role, roles = roles, shortDays = shortDays, peerCache = cached }
    if profile and profile.rev == rev then
        if not newerDetails(profile.details, details) then return end
        applyProfileDetails(profile, details)
        return true
    end
    if newerDetails(Sync.pendingDetails[id], details) then Sync.pendingDetails[id] = details end
end

local function acceptProfile(fields, sender, cached, zoned)
    local id = fields[3]
    local rev = revision(fields[4])
    local updated = revision(fields[5])
    local interval = TTR.Int(fields[6], 1, 7)
    local zone = zoned and fields[9] or Zone.UTC
    if #fields ~= (zoned and 9 or 8) or not Zone.Valid(zone) or not rev or not updated or not interval or id == TTR.playerID or
        not Guild.members[id] or not (cached or trustedOwner(sender, id)) then return end

    local data = TTR.guildData
    local previous = data.profiles[id]
    local days = Wire.Split(fields[7], ",")
    local dates = fields[8] == "" and {} or Wire.Split(fields[8], ",")
    if #days ~= 7 or #dates > TTR.FutureDays + 1 then return end
    local profile = { rev = rev, updated = updated, interval = interval, days = {}, excluded = {}, peerCache = cached, zone = zone,
        daily = previous and previous.daily, dailyTimes = previous and previous.dailyTimes }
    for index, entry in ipairs(days) do
        local likelihood, start, duration = entry:match("^(%d)/(%d+)/(%d+)$")
        likelihood, start, duration = TTR.Int(likelihood, 0, 4), TTR.Int(start, 0, 1439), tonumber(duration)
        if not likelihood or not start or not (TTR.IsDuration(duration) or (cached or zoned) and duration == 0) then return end
        profile.days[index] = { level = likelihood, start = start, duration = duration }
    end
    for _, value in ipairs(dates) do
        local day = TTR.Int(value, 1, Date.Today() + TTR.FutureDays + 2)
        if not day then return end
        if day >= Date.Today() - 1 then profile.excluded[day] = true end
    end
    if not acceptVersion(Versions.Key("P", id), previous, profile, cached) then return end
    local pending = Sync.unlimited[id]
    if not cached and pending and pending.rev <= rev then
        if pending.rev == rev then applyUnlimited(profile, pending.mask) end
        Sync.unlimited[id] = nil
    end
    local details = previous and previous.rev == rev and previous.details
    local pendingDetails = Sync.pendingDetails[id]
    if pendingDetails and pendingDetails.rev <= rev then
        if pendingDetails.rev == rev and newerDetails(details or nil, pendingDetails) then
            details = pendingDetails
        end
        Sync.pendingDetails[id] = nil
    end
    if details then applyProfileDetails(profile, details) end
    local pendingDaily = Sync.pendingDaily[id]
    if pendingDaily then
        for field, update in pairs(pendingDaily) do
            if newerDaily(profile[field], update, update.peerCache) then profile[field] = update end
        end
        Sync.pendingDaily[id] = nil
    end
    data.profiles[id] = profile
    return true
end

local function acceptDaily(fields, sender, cached)
    local id, rev = fields[3], revision(fields[4])
    if #fields ~= 6 or not rev or id == TTR.playerID or not Guild.members[id] or
        not (cached or trustedOwner(sender, id)) then return end
    local profile = TTR.guildData.profiles[id]
    local kind = fields[2]:upper()
    local timing = kind == "T" or kind == "F"
    local field = timing and "dailyTimes" or "daily"
    local pending = Sync.pendingDaily[id]
    local previous = profile and profile[field] or pending and pending[field]
    if previous and previous.marks then return end
    local unpackValues = timing and Daily.UnpackTimes or Daily.Unpack
    local values = unpackValues(fields[5], fields[6])
    if not values then return end
    local daily = { rev = rev, peerCache = cached }
    daily[timing and "entries" or "levels"] = values
    if not acceptVersion(Versions.Key(timing and "T" or "L", id), previous, daily, cached) then return end
    if profile then
        profile[field] = daily
        return true
    end
    pending = pending or {}
    pending[field] = daily
    Sync.pendingDaily[id] = pending
end

local function acceptDate(fields, sender, cached)
    local timing = fields[2]:upper() == "S"
    local id = fields[3]
    local day = TTR.Int(fields[4], Date.Today() - TTR.HistoryDays - 1, Date.Today() + TTR.FutureDays + 1)
    local rev = revision(fields[5])
    if #fields ~= (timing and 7 or 6) or not day or not rev or id == TTR.playerID or not Guild.members[id] or
        not (cached or trustedOwner(sender, id)) then return end
    local field, entryField = timing and "dailyTimes" or "daily", timing and "entries" or "levels"
    local payload, value = fields[6]
    if timing then
        local start, duration = TTR.Int(payload, 0, 1439), tonumber(fields[7])
        if (payload ~= "." and not start) or (fields[7] ~= "." and duration ~= 0 and not TTR.IsDuration(duration)) then return end
        if start or duration then value = { start = start, duration = duration } end
    elseif payload ~= "." then
        value = TTR.Int(payload, 0, 4)
        if not value then return end
    end
    local profile = TTR.guildData.profiles[id]
    local pending = Sync.pendingDaily[id] or {}
    local previous = profile and profile[field] or pending[field]
    local marks = Daily.Marks(previous, entryField)
    local incoming = { rev = rev, peerCache = cached, value = value }
    local baseline = previous and (previous.baseline or not previous.marks and { rev = previous.rev, peerCache = previous.peerCache })
    if not acceptVersion(Versions.Key(timing and "S" or "D", id, day), marks[day] or baseline, incoming, cached) then return end
    local snapshot = previous or { rev = 0, [entryField] = {} }
    snapshot.rev, snapshot.marks, snapshot.baseline = math.max(snapshot.rev, rev), marks, baseline or nil
    marks[day], snapshot[entryField][day] = incoming, value
    if profile then
        profile[field] = snapshot
        return true
    end
    pending[field], Sync.pendingDaily[id] = snapshot, pending
end

local function cleanName(value)
    if type(value) ~= "string" or value:find("[%c|]") then return end
    local name = TTR.Trim(value)
    if #name > 0 and #name <= 80 then return name end
end
Sync.CleanEventName = cleanName

local function readActivity(kind, key)
    -- Keep the type on old snapshots so a dungeon cannot appear as a raid.
    if (kind == "raid" or kind == "dungeon") and isID(key, 100) and key:sub(1, #kind + 1) == kind .. "-" then
        return { kind = kind, key = key }
    end
end

local function acceptActivity(fields, sender)
    local id, rev, actor, kind, key = fields[3], revision(fields[4]), fields[5], fields[6], fields[7]
    local activity = readActivity(kind, key)
    if #fields ~= 7 or not rev or not isID(id, 72) or not isID(actor, 48) or
        not Guild.CanSchedule(sender) or not activity then return end
    local data = TTR.guildData
    if data.deletedRaids[id] and not data.deletedRaids[id].peerCache then return end
    local raid = data.raids[id]
    if raid and raid.slot then return end
    local incoming = { rev = rev, actor = actor, activity = activity }
    if raid and not raid.peerCache and raid.rev == rev and raid.actor == actor then
        if raid.activity and raid.activity.key == key then return end
        raid.activity = incoming.activity
        return true
    end
    if newerRecord(raid, incoming) and newest(Sync.activities[id], incoming) then
        Sync.activities[id] = incoming
    end
end

local function acceptRaid(fields, sender, cached)
    local id, actor, status = fields[3], fields[5], fields[6]
    local rev = revision(fields[4])
    local day = TTR.Int(fields[7], Date.Today() - TTR.HistoryDays, Date.Today() + TTR.FutureDays + 1)
    local start = TTR.Int(fields[8], 0, 1439)
    local length = tonumber(fields[9])
    local name = cleanName(fields[10])
    if #fields ~= (cached and 12 or 10) or not isID(id, 72) or not isID(actor, 48) or
        not rev or not day or not start or not TTR.IsDuration(length) or not name then return end
    if (cached and not Guild.CanSchedule(Guild.members[actor])) or
        (not cached and not Guild.CanSchedule(sender)) then return end
    if status ~= "proposed" and status ~= "scheduled" then return end

    local data = TTR.guildData
    local deletion = data.deletedRaids[id]
    if deletion and (not deletion.peerCache or cached or rev <= deletion.rev) then return end
    local raids = data.raids
    local old = raids[id]
    if old and old.slot then return end
    local raid = { id = id, actor = actor, status = status, rev = rev, day = day,
        start = start, duration = length, name = name, peerCache = cached }
    if cached then raid.activity = readActivity(fields[11], fields[12])
    elseif old and not old.peerCache and old.name == name then raid.activity = old.activity end
    if acceptVersion(Versions.Key("R", id), old, raid, cached) then
        local pending = Sync.activities[id]
        if not cached and pending and not newest(raid, pending) then
            if pending.rev == rev and pending.actor == actor then raid.activity = pending.activity end
            Sync.activities[id] = nil
        end
        raids[id] = raid
        data.deletedRaids[id] = nil
        return true
    end
end

local function acceptEvent(fields, sender, cached)
    if #fields ~= 18 then return end
    local id = fields[3]
    local term = { rev = revision(fields[4]), actor = fields[5],
        baseRev = revision(fields[12]), baseActor = fields[13] ~= "" and fields[13] or nil }
    local chosen = { rev = revision(fields[14]), actor = fields[15], status = fields[16],
        slotRev = revision(fields[17]), slotActor = fields[18] }
    if not isID(id, 72) or not term.rev or not isID(term.actor, 48) or not chosen.rev or not chosen.slotRev or
        not isID(chosen.actor, 48) or not isID(chosen.slotActor, 48) or chosen.slotRev > chosen.rev or
        chosen.slotRev > term.rev or (chosen.status ~= "scheduled" and chosen.status ~= "proposed") then return end
    if term.baseRev then
        if term.baseRev >= term.rev or not isID(term.baseActor, 48) then return end
    elseif fields[12] ~= "0" or term.baseActor then return end
    if cached then
        if not Guild.CanSchedule(Guild.members[term.actor]) or not Guild.CanSchedule(Guild.members[chosen.actor]) then return end
    elseif not Guild.CanSchedule(sender) then return end

    local day = TTR.Int(fields[6], Date.Today() - TTR.HistoryDays, Date.Today() + TTR.FutureDays + 1)
    local start, duration, name = TTR.Int(fields[7], 0, 1439), tonumber(fields[8]), cleanName(fields[9])
    local activity = readActivity(fields[10], fields[11])
    if not day or not start or not TTR.IsDuration(duration) or not name or (fields[10] ~= "" and not activity) then return end
    local raid = EventState.Received({ id = id, day = day, start = start, duration = duration, name = name,
        activity = activity, peerCache = cached }, term, chosen)
    local data = TTR.guildData
    local key = Versions.Key("R", id)
    local deletion, old = data.deletedRaids[id], data.raids[id]
    if deletion and (not deletion.peerCache or cached or raid.rev <= deletion.rev) then return end
    if cached and old and not old.peerCache then
        Versions.Remember(key, raid, old)
        return
    end
    if old and not old.slot and raid.rev < old.rev then return end
    local merged = EventState.Merge(old, raid)
    if not merged then return end
    if not merged.peerCache then Versions.Confirm(key, merged) end
    data.raids[id], data.deletedRaids[id], Sync.activities[id] = merged, nil, nil
    return true
end

local function acceptDeletion(fields, sender, cached)
    local id, rev, actor = fields[3], revision(fields[4]), fields[5]
    local cutoff = TTR.Now() - (TTR.FutureDays + TTR.HistoryDays + 2) * TTR.DaySeconds
    if #fields ~= 5 or not isID(id, 72) or not isID(actor, 48) or not rev or rev < cutoff then return end
    if not Guild.CanSchedule(cached and Guild.members[actor] or not cached and sender) then return end
    local data = TTR.guildData
    local raid = data.raids[id]
    local deletion = { rev = rev, actor = actor, peerCache = cached }
    if cached and raid and (not raid.peerCache or raid.rev > rev) then
        Versions.Remember(Versions.Key("R", id), deletion, raid)
        return
    end
    if not acceptVersion(Versions.Key("R", id), data.deletedRaids[id], deletion, cached) then return end
    data.deletedRaids[id] = deletion
    data.raids[id], data.replies[id], Sync.activities[id] = nil, nil, nil
    return true
end

local function storeReply(raidID, id, reply, cached)
    if reply.answer ~= "removed" and not Guild.raidMembers[id] then return end
    local data = TTR.guildData
    local event = data.raids[raidID]
    if event and event.activity and not Instances.IsRaid(event) then return end
    if data.deletedRaids[raidID] or not event and
        reply.rev < TTR.Now() - TTR.HistoryDays * TTR.DaySeconds then return end
    local replies = data.replies[raidID] or {}
    local previous = replies[id]
    if previous and reply.rev < previous.rev then return end
    local tied = previous and previous.rev == reply.rev and previous.peerCache == reply.peerCache
    local preferred = tied and previous.assignedBy and
        (not reply.assignedBy or reply.assignedBy > previous.assignedBy)
    if tied and (previous.answer == "removed") ~= (reply.answer == "removed") then
        preferred = reply.answer == "removed"
    elseif tied and not previous.assignedBy and not reply.assignedBy then
        preferred = reply.answer == "no" and previous.answer == "yes"
    end
    if preferred or acceptVersion(Versions.Key("A", raidID, id), previous, reply, cached) then
        data.replies[raidID] = replies
        replies[id] = reply
        return true
    end
end

local function acceptReply(fields, sender, cached)
    local raidID, id, choice = fields[3], fields[4], fields[6]
    local rev = revision(fields[5])
    if #fields ~= 6 or not rev or not isID(raidID, 72) or id == TTR.playerID or not Guild.members[id] or
        not (cached or trustedOwner(sender, id)) then return end
    if choice ~= "yes" and choice ~= "no" then return end
    return storeReply(raidID, id, { rev = rev, answer = choice, peerCache = cached }, cached)
end

local function acceptAssignment(fields, sender, cached)
    local raidID, id, rev, actor = fields[3], fields[4], revision(fields[5]), fields[6]
    local answer = #fields == 6 and "yes" or #fields == 7 and fields[7] == "removed" and "removed"
    if not answer or not rev or not isID(raidID, 72) or not isID(actor, 48) or not Guild.members[id] then return end
    if not Guild.CanSchedule(cached and Guild.members[actor] or not cached and sender) then return end
    return storeReply(raidID, id, { rev = rev, answer = answer, assignedBy = actor, peerCache = cached }, cached)
end

local function acceptPolicy(fields, sender)
    local rev = revision(fields[3])
    if sender.order ~= 0 or not rev or #fields > 14 then return end
    local old = TTR.guildData.policy
    if old and old.author == sender.id and old.rev >= rev then return end
    local ranks = {}
    for index = 4, #fields do
        local name = fields[index]
        if #name == 0 or #name > 64 or name:find("%c") then return end
        ranks[name] = true
    end
    TTR.guildData.policy = { rev = rev, author = sender.id, ranks = ranks }
    local key = Guild.key
    C_Timer.After(32, function()
        if Guild.key == key then Sync.Request(true) end
    end)
    return true
end

local function acceptCalendarLink(fields, sender)
    local id, rev = fields[3], revision(fields[4])
    if #fields ~= 6 or not rev or not isID(id, 72) or not Guild.CanSchedule(sender) then return end
    local event = TTR.guildData.raids[id]
    if event and event.activity and not Instances.IsRaid(event) then return end
    local links = TTR.guildData.calendarLinks or {}
    if links[id] and links[id].rev >= rev then return end
    local nativeID, day
    if fields[5] ~= "" or fields[6] ~= "" then
        nativeID, day = TTR.Int(fields[5], 1, 9007199254740991), TTR.Int(fields[6], 1, 90000)
        if not nativeID or not day then return end
    end
    TTR.guildData.calendarLinks = links
    links[id] = { rev = rev, author = sender.id, nativeID = nativeID, day = day }
    return true
end

local function cacheProvider(requester)
    if not Guild.CanSchedule(Guild.me) then return false end
    local data = TTR.guildData
    if next(data.raids) == nil and next(data.profiles) == nil and not next(data.deletedRaids) then return false end

    -- The leader can authenticate the rank policy for a newly installed client.
    if Guild.me.order == 0 then return true end
    for id, member in pairs(Guild.members) do
        local active = Sync.peers[id] and TTR.Now() - Sync.peers[id] < 1200
        if id ~= requester.id and member.online and active and (member.order == 0 or
            (id < TTR.playerID and Guild.CanSchedule(member))) then
            return false
        end
    end
    return true
end

local function snapshot(sender)
    local now = TTR.Now()
    local previous = Sync.repliesTo[sender.id]
    if previous and now - previous < 30 then return end
    Sync.repliesTo[sender.id] = now
    local target = sender.name
    local data = TTR.guildData
    local policy = data.policy
    if policy and Guild.me.order == 0 and policy.author == TTR.playerID then
        enqueue(policyMessage(policy), target, true)
    end

    -- The regular snapshot keeps the existing authenticated guild and organizer messages.
    local provider = cacheProvider(sender)
    if Guild.CanSchedule(Guild.me) then publishCalendarLinks(target, provider) end
    local score = 0
    for id, profile in pairs(data.profiles) do
        local member = Guild.members[id]
        if not profile.peerCache and (id == TTR.playerID or (provider and member and not member.online)) then
            publishProfile(id, profile, target, true)
            if profile.daily and profile.daily.peerCache or profile.dailyTimes and profile.dailyTimes.peerCache or
                profile.details and profile.details.peerCache then
                score = score + 1
            end
        elseif member and id ~= sender.id then
            score = score + 1
        end
    end
    for _, raid in pairs(data.raids) do
        if Instances.IsRaid(raid) then
            if not raid.peerCache and (provider or Guild.CanSchedule(Guild.me) and raid.actor == TTR.playerID) then
                publishRaid(raid, target, true)
            else
                score = score + 1
            end
        end
    end
    for id, deletion in pairs(data.deletedRaids) do
        if not deletion.peerCache and (provider or Guild.CanSchedule(Guild.me) and deletion.actor == TTR.playerID) then
            enqueue(deletionMessage(id, deletion), target, true)
        else
            score = score + 1
        end
    end
    for raidID, replies in pairs(data.replies) do
        if Instances.IsRaid(data.raids[raidID]) then
            for id, reply in pairs(replies) do
                local member = Guild.members[id]
                local maySend = reply.assignedBy and (provider or
                    reply.assignedBy == TTR.playerID and Guild.CanSchedule(Guild.me)) or
                    not reply.assignedBy and (id == TTR.playerID or provider and member and not member.online)
                if not reply.peerCache and maySend then
                    enqueue(replyMessage(raidID, id, reply), target, true)
                elseif member and (id ~= sender.id or reply.assignedBy) then
                    score = score + 1
                end
            end
        end
    end
    if score > 0 then enqueue(Wire.Encode("O", math.min(score, 100000)), target) end
end

local function sendPeerCache(sender)
    local now = TTR.Now()
    local recentHello = Sync.repliesTo[sender.id]
    local lastCache = Sync.cacheReplies[sender.id]
    if not recentHello or now - recentHello > 30 or lastCache and now - lastCache < 90 then return end
    Sync.cacheReplies[sender.id] = now
    local data, target = TTR.guildData, sender.name
    for id, profile in pairs(data.profiles) do
        if id ~= sender.id and id ~= TTR.playerID and Guild.members[id] then publishProfile(id, profile, target, true, true) end
    end
    for id, deletion in pairs(data.deletedRaids) do
        enqueue(deletionMessage(id, deletion, true), target, true)
    end
    for raidID, raid in pairs(data.raids) do
        if Instances.IsRaid(raid) then
            if raid.actor ~= TTR.playerID or raid.peerCache then publishRaid(raid, target, true, true) end
            for id, reply in pairs(data.replies[raidID] or {}) do
                if Guild.members[id] and (reply.assignedBy or id ~= sender.id and id ~= TTR.playerID) then
                    enqueue(replyMessage(raidID, id, reply, true), target, true)
                end
            end
        end
    end
end

local cacheKinds = { p = "P", z = "P", m = "P", b = "P", l = "L", v = "L", t = "T", f = "T",
    r = "R", e = "R", x = "R", a = "A", g = "A", d = "D", s = "S" }

local function cachedSender(kind, fields, sender)
    if Sync.cacheSource == sender.id and TTR.Now() <= Sync.cacheUntil then return true end
    local key = cacheKinds[kind]
    local composite = key == "A" or key == "D" or key == "S"
    return key and fields[3] and Diff.Accepts(sender, Versions.Key(key, fields[3], composite and fields[4] or nil))
end

function Sync.Receive(prefix, packet, channel, senderName)
    if prefix ~= TTR.Prefix or not Guild.me or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    local sender = Guild.Sender(senderName, channel == "GUILD")
    if not sender or sender.id == TTR.playerID then return end
    local message = Wire.Assemble(packet, sender.id, TTR.Now())
    local fields = message and Wire.Decode(message)
    if not fields then return end
    local firstContact = Sync.peers[sender.id] == nil
    Sync.peers[sender.id] = TTR.Now()

    local kind = fields[2]
    local changed
    if Receipts.Receive(kind, fields, channel, sender) then return firstContact end
    if Diff.Receive(kind, fields, channel, sender) then return firstContact end
    if kind == "H" and #fields == 2 and channel == "GUILD" then
        if not Diff.Modern(sender) then snapshot(sender) end
    elseif channel == "WHISPER" and kind == "O" and #fields == 3 and Sync.offers then
        local score = TTR.Int(fields[3], 1, 100000)
        if score then Sync.offers[sender.id] = { score = score, name = sender.name } end
    elseif channel == "WHISPER" and kind == "Q" and #fields == 2 then sendPeerCache(sender)
    elseif kind == "P" then changed = acceptProfile(fields, sender)
    elseif kind == "Z" then changed = acceptProfile(fields, sender, false, true)
    elseif kind == "M" then changed = acceptProfileDetails(fields, sender)
    elseif kind == "B" then changed = acceptProfileDetails(fields, sender, false, true)
    elseif kind == "U" then changed = acceptUnlimited(fields, sender)
    elseif kind == "L" or kind == "T" or kind == "V" or kind == "F" then changed = acceptDaily(fields, sender)
    elseif kind == "D" or kind == "S" then changed = acceptDate(fields, sender)
    elseif kind == "E" then changed = acceptEvent(fields, sender)
    elseif kind == "R" then changed = acceptRaid(fields, sender)
    elseif kind == "I" then changed = acceptActivity(fields, sender)
    elseif kind == "A" then changed = acceptReply(fields, sender)
    elseif kind == "G" then changed = acceptAssignment(fields, sender)
    elseif kind == "X" then changed = acceptDeletion(fields, sender)
    elseif kind == "C" then changed = acceptPolicy(fields, sender)
    elseif kind == "N" then changed = acceptCalendarLink(fields, sender)
    elseif channel == "WHISPER" and cachedSender(kind, fields, sender) then
        -- Peer caches fill gaps and deliver missed revisions. A live copy can verify or replace them.
        if kind == "p" then changed = acceptProfile(fields, sender, true)
        elseif kind == "z" then changed = acceptProfile(fields, sender, true, true)
        elseif kind == "m" then changed = acceptProfileDetails(fields, sender, true)
        elseif kind == "b" then changed = acceptProfileDetails(fields, sender, true, true)
        elseif kind == "l" or kind == "t" or kind == "v" or kind == "f" then changed = acceptDaily(fields, sender, true)
        elseif kind == "d" or kind == "s" then changed = acceptDate(fields, sender, true)
        elseif kind == "r" then changed = acceptRaid(fields, sender, true)
        elseif kind == "e" then changed = acceptEvent(fields, sender, true)
        elseif kind == "a" then changed = acceptReply(fields, sender, true)
        elseif kind == "g" then changed = acceptAssignment(fields, sender, true)
        elseif kind == "x" then changed = acceptDeletion(fields, sender, true) end
    end
    if changed then TTR.Changed() end
    return firstContact
end

local function publishChange(...)
    if select("#", ...) > 0 then Receipts.Track(...) end
    Queue.Flush()
    TTR.Changed()
end

function Sync.SaveProfile(days, excluded, interval, selection, zone)
    local current = TTR.character.profile
    local roles = Roles.Copy(selection or Roles.Selection(current))
    zone = zone or (current and current.zone) or Zone.UTC
    if not next(roles) or not Zone.Valid(zone) then return end
    local profile = { days = days, excluded = excluded, interval = interval, roles = roles, updated = TTR.Now(), zone = zone,
        rev = TTR.NextRevision(current and current.rev), daily = current and current.daily, dailyTimes = current and current.dailyTimes }
    TTR.character.profile = profile
    TTR.character.interval = interval
    if TTR.guildData then TTR.guildData.profiles[TTR.playerID] = profile end
    publishProfile(TTR.playerID, profile)
    Receipts.TrackAvailability(Versions.Key("P", TTR.playerID))
    publishChange()
    return true
end

local function publishDailyEdit(profile, day, levelChanged, timeChanged, exclusionCleared)
    if TTR.guildData then TTR.guildData.profiles[TTR.playerID] = profile end
    if levelChanged then publishDate(TTR.playerID, day, profile.daily.marks[day], profile.daily.levels[day]) end
    if timeChanged then publishDate(TTR.playerID, day, profile.dailyTimes.marks[day], profile.dailyTimes.entries[day], true) end
    if exclusionCleared then
        profile.rev = TTR.NextRevision(profile.rev)
        publishProfile(TTR.playerID, profile)
    else
        local zoned = profile.zone and profile.zone ~= Zone.UTC
        if levelChanged then
            publishDaily(TTR.playerID, profile.daily, nil, nil, nil, zoned)
        end
        if timeChanged then
            publishDayTimes(TTR.playerID, profile.dailyTimes, nil, nil, nil, zoned)
        end
    end
    Receipts.TrackAvailability(exclusionCleared and Versions.Key("P", TTR.playerID),
        levelChanged and Versions.Key("D", TTR.playerID, day), timeChanged and Versions.Key("S", TTR.playerID, day))
    publishChange()
end

function Sync.SetDailyLikelihood(day, level)
    local profile = TTR.character and TTR.character.profile
    if not Daily.CanEdit(profile, day) then return end
    level = TTR.Int(level, 0, 4)
    if level == nil then return end
    local exclusionCleared = level > 0 and profile.excluded[day]
    if Daily.Override(profile, day) == level and not exclusionCleared then return true end
    if exclusionCleared then profile.excluded[day] = nil end
    Daily.Set(profile, day, level)
    publishDailyEdit(profile, day, true, false, exclusionCleared)
    return true
end

function Sync.SetDailyTime(day, part, value)
    local profile = TTR.character and TTR.character.profile
    if not Daily.CanEdit(profile, day) then return end
    local entry = Daily.Entry(profile, day)
    if not entry or entry.level == 0 then return end
    local previous = Daily.Times(profile, day) or {}
    local start, duration = previous.start, previous.duration
    if part == "start" then
        start = TTR.Int(value, 0, 1439)
        if not start then return end
    elseif part == "duration" and (value == 0 or TTR.IsDuration(value)) then
        duration = value
    else
        return
    end
    if start == previous.start and duration == previous.duration then return true end
    Daily.SetTime(profile, day, start, duration)
    publishDailyEdit(profile, day, false, true)
    return true
end

function Sync.ResetDailyAvailability(day)
    local profile = TTR.character and TTR.character.profile
    if not Daily.CanEdit(profile, day) then return end
    local levelChanged, timeChanged = Daily.Override(profile, day) ~= nil, Daily.Times(profile, day) ~= nil
    local exclusionCleared = profile.excluded[day]
    if not levelChanged and not timeChanged and not exclusionCleared then return true end
    if levelChanged then Daily.Set(profile, day, nil) end
    if timeChanged then Daily.SetTime(profile, day, nil, nil) end
    profile.excluded[day] = nil
    publishDailyEdit(profile, day, levelChanged, timeChanged, exclusionCleared)
    return true
end

function Sync.SavePolicy(ranks)
    if not Guild.me or Guild.me.order ~= 0 then return end
    local data = TTR.guildData
    local policy = { author = TTR.playerID, ranks = ranks, rev = TTR.NextRevision(data.policy and data.policy.rev) }
    data.policy = policy
    enqueue(policyMessage(policy))
    publishChange("C:policy")
    return true
end

function Sync.SaveCalendarLink(id, nativeID, day)
    if not Guild.CanSchedule(Guild.me) or not Instances.IsRaid(TTR.guildData.raids[id]) then return end
    local links = TTR.guildData.calendarLinks or {}
    local previous = links[id]
    if previous and previous.nativeID == nativeID and previous.day == day then return end
    local link = { rev = TTR.NextRevision(previous and previous.rev), author = TTR.playerID, nativeID = nativeID, day = day }
    links[id], TTR.guildData.calendarLinks = link, links
    enqueue(calendarLinkMessage(id, link))
    publishChange(Versions.Key("N", id))
end

function Sync.BroadcastEvent(raid)
    publishRaid(raid)
    publishChange(Versions.Key("R", raid.id))
end

function Sync.BroadcastDeletion(id, deletion)
    Sync.activities[id] = nil
    enqueue(deletionMessage(id, deletion))
    publishChange(Versions.Key("R", id))
end

function Sync.BroadcastReply(id, member, reply)
    enqueue(replyMessage(id, member, reply))
    publishChange(Versions.Key("A", id, member))
end
