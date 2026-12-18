local _, TTR = ...
local Wire, Queue, Versions = TTR.Wire, TTR.SyncQueue, TTR.SyncVersion
local Guild, Zone, EventState = TTR.Guild, TTR.TimeZone, TTR.EventState
local Instances = TTR.Instances
local Diff = {}
TTR.SyncDiff = Diff

local buckets, serial = 12, 0
local round, responders
local expiry, throttle = 1200, 10
local modulus = 2147483647

function Diff.Reset()
    round, responders = nil, {}
end
Diff.Reset()

local function hash(value)
    local result = 0
    for index = 1, #value do result = (result * 131 + value:byte(index)) % modulus end
    return result
end

local function bucket(key)
    return hash(key) % buckets + 1
end

local function isRaidChange(kind)
    return kind == "R" or kind == "X"
end

local function row(key, entry)
    return table.concat({ key, entry.rev, entry.actor or "", entry.kind, entry.verified and "1" or "0", entry.stamp or "" }, ",")
end

local function inventory()
    local entries, hashes = Diff.Inventory(), {}
    for index = 1, buckets do hashes[index] = 0 end
    for key, entry in pairs(entries) do
        local index = bucket(key)
        local stamp = table.concat({ key, entry.rev, entry.actor or "", entry.kind,
            entry.cached and "0" or "1", entry.stamp or "" }, ",")
        hashes[index] = (hashes[index] + hash(stamp)) % modulus
    end
    return entries, hashes
end

local function sendPages(kind, token, items, target)
    local page, size = {}, 0
    local function flush()
        if #page == 0 then return end
        Queue.Enqueue(Wire.Encode(kind, token, table.concat(page, ";")), target, true)
        page, size = {}, 0
    end
    for _, item in ipairs(items) do
        if size + #item + 1 > 1200 then flush() end
        page[#page + 1], size = item, size + #item + 1
    end
    flush()
end

function Diff.Request()
    serial = serial % 9999 + 1
    local now = TTR.Now()
    local entries, hashes = inventory()
    round = { token = now .. "-" .. serial, untilTime = now + expiry, offers = {}, granted = {}, requested = {}, entries = entries }
    Queue.Enqueue(Wire.Encode("J", round.token, table.concat(hashes, ",")))
end

local function offer(fields, sender)
    local token = fields[3]
    if not token:match("^%d+%-%d+$") or #token > 22 then return end
    local peerHashes = Wire.Split(fields[4], ",")
    if #peerHashes ~= buckets then return end
    for _, value in ipairs(peerHashes) do
        if not TTR.Int(value, 0, modulus - 1) then return end
    end
    local now = TTR.Now()
    local previous = responders[sender.id]
    if previous and now - previous.at < throttle then return end
    responders[sender.id] = { token = token, at = now, sent = {}, count = 0 }
    local entries, hashes = inventory()
    local changed, rows = {}, {}
    for index, digest in ipairs(hashes) do changed[index] = digest ~= tonumber(peerHashes[index]) end
    for key, entry in pairs(entries) do
        if changed[bucket(key)] and (not isRaidChange(entry.kind) or entry.verified) then rows[#rows + 1] = row(key, entry) end
    end
    table.sort(rows)
    sendPages("K", token, rows, sender.name)
end

function Diff.Modern(sender)
    return responders[sender.id] and TTR.Now() - responders[sender.id].at <= expiry
end

local function prefer(incoming, previous)
    if not previous then return true end
    if incoming.verified ~= previous.verified then return incoming.verified end
    local order = Versions.Compare(incoming, previous)
    if order ~= 0 then return order > 0 end
    if incoming.kind ~= previous.kind then return incoming.kind == "X" end
    if incoming.kind == "P" and incoming.stamp ~= previous.stamp then return incoming.stamp > previous.stamp end
    return incoming.sender.id < previous.sender.id
end

local function flushRequests(current)
    if round ~= current then return end
    current.timer = nil
    local bySender = {}
    local entries = Diff.Inventory()
    current.entries = entries
    for key, entry in pairs(current.offers) do
        local requested = current.requested[key]
        local differentEventVersion = requested and entry.kind == "R" and entry.verified and entry.stamp ~= requested.stamp
        if Diff.Need(key, entry, entries[key]) and (prefer(entry, requested) or differentEventVersion) then
            current.requested[key] = entry
            local id = entry.sender.id
            current.granted[id] = current.granted[id] or {}
            current.granted[id][key] = true
            local requests = bySender[id] or { name = entry.sender.name, keys = {} }
            requests.keys[#requests.keys + 1] = key
            bySender[id] = requests
        end
    end
    current.offers = {}
    for _, request in pairs(bySender) do
        table.sort(request.keys)
        sendPages("Y", current.token, request.keys, request.name)
    end
end

local function receiveOffers(fields, sender)
    local current = round
    if not current or fields[3] ~= current.token or TTR.Now() > current.untilTime then return end
    local organizer = Guild.CanSchedule(sender)
    for _, item in ipairs(Wire.Split(fields[4], ";")) do
        local key, number, actor, kind, trust, stamp =
            item:match("^([%w:/%-]+),(%d+),([%w%-]*),([PLTRXANCDS]),([01]),([%w/%-]*)$")
        local rev = TTR.Int(number, 1, TTR.Now() + 300)
        if rev and #key <= 128 and #actor <= 48 and #stamp <= 130 and
            key:sub(1, 2) == (kind == "X" and "R:" or kind .. ":") and
            (not isRaidChange(kind) or organizer and trust == "1") then
            local incoming = { rev = rev, actor = actor ~= "" and actor or nil,
                kind = kind, verified = trust == "1", sender = sender, stamp = stamp }
            if Diff.Need(key, incoming, current.entries[key]) and prefer(incoming, current.offers[key]) then
                current.offers[key] = incoming
            end
        end
    end
    if not current.timer then
        current.timer = true
        C_Timer.After(0, function() flushRequests(current) end)
    end
end

local function sendChanges(fields, sender)
    local response = responders[sender.id]
    if not response or fields[3] ~= response.token or TTR.Now() - response.at > expiry then return end
    local entries = Diff.Inventory()
    for _, key in ipairs(Wire.Split(fields[4], ";")) do
        if response.count >= 2000 then break end
        local entry = entries[key]
        if entry and not response.sent[key] and (not isRaidChange(entry.kind) or entry.verified) then
            response.sent[key] = true
            response.count = response.count + 1
            Diff.Send(entry, sender.name)
        end
    end
end

function Diff.Accepts(sender, key)
    local granted = round and round.granted[sender.id]
    return granted and granted[key] and TTR.Now() <= round.untilTime
end

function Diff.Receive(kind, fields, channel, sender)
    if #fields ~= 4 then return end
    if kind == "J" and channel == "GUILD" then offer(fields, sender)
    elseif kind == "K" and channel == "WHISPER" then receiveOffers(fields, sender)
    elseif kind == "Y" and channel == "WHISPER" then sendChanges(fields, sender)
    else return end
    return true
end

function Diff.Inventory()
    local data, id = TTR.guildData, TTR.playerID
    local inventory, organizer = {}, Guild.CanSchedule(Guild.me)
    local function add(kind, key, record, author, recordID, member, zoned, stamp)
        if not record then return end
        inventory[key] = { kind = kind, rev = record.rev, actor = author, cached = record.peerCache,
            verified = not record.peerCache and (organizer or id == author and not isRaidChange(kind)),
            record = record, id = recordID, member = member, zoned = zoned, stamp = stamp }
    end
    for member, profile in pairs(data.profiles) do
        if Guild.members[member] then
            local zoned = profile.zone and profile.zone ~= Zone.UTC
            local roles = TTR.PlayerRoles.Selection(profile) or {}
            local mask, special = 0, {}
            for index, role in ipairs(TTR.Roles) do
                if roles[role] then mask = mask + 2 ^ (index - 1) end
            end
            for index, availability in ipairs(profile.days) do
                if availability.duration == 0 or availability.duration == 60 then special[#special + 1] = index end
            end
            local stamp = string.format("%d/%s", mask, table.concat(special))
            add("P", Versions.Key("P", member), profile, member, member, nil, nil, stamp)
            local function dates(snapshot, kind, legacy, field)
                if snapshot and snapshot.marks then
                    for day, mark in pairs(snapshot.marks) do
                        local key = Versions.Key(kind, member, day)
                        add(kind, key, mark, member, member, day)
                        inventory[key].value = snapshot[field][day]
                    end
                else
                    add(legacy, Versions.Key(legacy, member), snapshot, member, member, nil, zoned)
                end
            end
            dates(profile.daily, "D", "L", "levels")
            dates(profile.dailyTimes, "S", "T", "entries")
        end
    end
    for raidID, raid in pairs(data.raids) do
        if Instances.IsRaid(raid) then
            add("R", Versions.Key("R", raidID), raid, raid.actor, raidID, nil, nil, EventState.Stamp(raid))
            for member, reply in pairs(data.replies[raidID] or {}) do
                if Guild.members[member] then
                    add("A", Versions.Key("A", raidID, member), reply, reply.assignedBy or member, raidID, member, nil, reply.answer)
                end
            end
        end
    end
    for raidID, deletion in pairs(data.deletedRaids) do
        add("X", Versions.Key("R", raidID), deletion, deletion.actor, raidID)
    end
    local policy = data.policy
    if policy and Guild.me.order == 0 and policy.author == id then
        add("C", "C:policy", policy, id)
    elseif policy then
        add("C", "C:policy", policy, policy.author)
        inventory["C:policy"].verified = false
    end
    for raidID, link in pairs(data.calendarLinks or {}) do
        if Instances.IsRaid(data.raids[raidID]) then add("N", Versions.Key("N", raidID), link, link.author, raidID) end
    end
    return inventory
end

function Diff.Need(key, incoming, current)
    local kind = incoming.kind
    if kind == "R" or kind == "A" or kind == "N" then
        local id = key:match("^[RAN]:([^:]+)")
        local previous = id and TTR.guildData.raids[id]
        if previous and previous.activity and not Instances.IsRaid(previous) then
            if kind ~= "R" then return false end
            if incoming.rev <= previous.rev and not EventState.HasNewerPart(incoming.stamp, previous) then return false end
        end
    end
    if kind == "P" or kind == "L" or kind == "T" or kind == "D" or kind == "S" then
        local member = key:match("^[A-Z]:([^:]+)")
        if member == TTR.playerID then return false end
    end
    if (kind == "C" or kind == "N") and not incoming.verified then return false end
    if not current then return true end
    if current.kind == "X" and kind == "R" and not current.cached then return false end
    if kind == "R" and current.kind == "R" then
        if incoming.verified and EventState.HasNewerPart(incoming.stamp, current.record) then return true end
        if incoming.stamp == "" and current.record.slot then return false end
    end
    if (kind == "C" or kind == "N") and incoming.rev <= current.rev then return false end
    local order = Versions.Compare(incoming, current)
    if kind == "X" and current.kind == "R" and (incoming.verified or current.cached and incoming.rev >= current.rev) then return true end
    if kind == "A" and incoming.verified and incoming.rev == current.rev and incoming.stamp == "removed" and
        current.stamp ~= "removed" then return true end
    if order > 0 then
        local candidate = TTR.guildData.syncCandidates[key]
        return incoming.verified or not candidate or incoming.rev > candidate.rev or
            incoming.rev == candidate.rev and candidate.actor and Versions.Compare(incoming, candidate) > 0
    end
    if order == 0 and incoming.verified and kind == "P" and incoming.stamp > (current.stamp or "") then return true end
    if order == 0 and incoming.verified and kind == "A" and incoming.stamp ~= current.stamp then
        return incoming.stamp == "removed" or incoming.stamp == "no" and current.stamp == "yes"
    end
    return order == 0 and current.cached and incoming.verified
end
