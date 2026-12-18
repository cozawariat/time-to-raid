local _, TTR = ...
local Guild, Queue, Wire, Diff = TTR.Guild, TTR.SyncQueue, TTR.Wire, TTR.SyncDiff
local Receipts = {}
TTR.SyncReceipts = Receipts

local outstanding, supported, online = {}, {}, {}
local generation, cursor, serial, checks = 0, 0, 0, 0
local scheduled
local retry, lifetime, batchSize, bodyLimit = 10, 60, 8, 1750

local function state(create)
    if not Guild.me or not TTR.guildData then return end
    local data = TTR.guildData
    if create and not data.receipts then data.receipts = {} end
    local states = data.receipts
    if not states then return end
    if create and not states[TTR.playerID] then states[TTR.playerID] = { pending = {} } end
    return states[TTR.playerID]
end

local function identity(entry)
    return table.concat({ entry.kind, entry.rev, entry.actor or "", entry.stamp or "" }, "/")
end

local function refresh()
    if TTR.SyncIndicator then TTR.SyncIndicator.Refresh() end
end

local function peer()
    local peers, now = {}, TTR.Now()
    for id, member in pairs(Guild.members) do
        if id ~= TTR.playerID and member.online then
            local seen = TTR.Sync.peers[id]
            local rank = supported[id] and now - supported[id] < 1800 and 2 or seen and now - seen < 1800 and 1 or 0
            peers[#peers + 1] = { member = member, rank = rank }
        end
    end
    table.sort(peers, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.member.id < b.member.id
    end)
    if #peers == 0 then return end
    cursor = cursor % #peers + 1
    return peers[cursor].member
end

local function request(delivery, recipient)
    local now = TTR.Now()
    for token, sent in pairs(outstanding) do
        if sent.untilTime < now then outstanding[token] = nil end
    end
    local keys = {}
    for key in pairs(delivery.pending) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local left, right = delivery.pending[a], delivery.pending[b]
        if left.attempts ~= right.attempts then return left.attempts < right.attempts end
        return a < b
    end)
    local inventory, updates, acknowledgements = Diff.Inventory(), {}, {}
    local size, replayed = 0, false
    for _, key in ipairs(keys) do
        local entry, pending = inventory[key], delivery.pending[key]
        if not entry or identity(entry) ~= pending.identity then
            delivery.pending[key] = nil
            delivery.superseded = true
        elseif #updates < batchSize and size + #key + #pending.identity + 2 <= bodyLimit then
            if pending.replay or pending.attempts > 0 then
                Diff.Send(entry, recipient.name)
                replayed = true
            end
            pending.attempts, pending.replay = pending.attempts + 1, nil
            updates[#updates + 1] = key .. "," .. pending.identity
            size = size + #key + #pending.identity + 2
            acknowledgements[key] = pending.identity
        end
    end
    if #updates == 0 then refresh(); return end
    serial = serial % 9999 + 1
    local token = now .. "-" .. serial
    outstanding[token] = { peer = recipient.id, untilTime = now + lifetime, keys = acknowledgements }
    Queue.Enqueue(Wire.Encode("W", token, table.concat(updates, ";")), recipient.name, replayed)
    if not replayed then Queue.Flush() end
end

local function wake(delay)
    local delivery = state()
    if scheduled or not delivery or not next(delivery.pending) or not Guild.hasOnlinePeer or not TTR.Sync.available then return end
    local scope, job = generation, {}
    scheduled = job
    C_Timer.After(delay, function()
        if generation ~= scope or scheduled ~= job then return end
        scheduled = nil
        local current, recipient = state(), peer()
        if current and recipient and next(current.pending) then
            checks = checks + 1
            request(current, recipient)
        end
        wake(math.min(60, retry * 2 ^ math.min(3, math.max(0, checks - 1))))
    end)
end

local function track(delivery, key, entry)
    if entry then delivery.pending[key] = { identity = identity(entry), attempts = 0, replay = not Guild.hasOnlinePeer } end
end

function Receipts.Track(...)
    local delivery = state(true)
    if not delivery then return end
    local inventory = Diff.Inventory()
    for index = 1, select("#", ...) do
        local key = select(index, ...)
        if key then track(delivery, key, inventory[key]) end
    end
    delivery.superseded = nil
    checks, scheduled = 0, nil
    refresh()
    wake(1)
end

function Receipts.TrackAvailability(...)
    if not Guild.me then TTR.character.unsentAvailability = true end
    Receipts.Track(...)
end

function Receipts.GuildReady(changed)
    if changed then
        generation, cursor, checks = generation + 1, 0, 0
        outstanding, supported, online, scheduled = {}, {}, {}, nil
        local delivery = state()
        if delivery then
            for key in pairs(delivery.pending) do
                local id = key:match("^[RAN]:([^:]+)")
                local event = id and TTR.guildData.raids[id]
                if event and event.activity and not TTR.Instances.IsRaid(event) then delivery.pending[key] = nil end
            end
        end
    end
    local present, appeared = {}, false
    for id, member in pairs(Guild.members) do
        if member.online and id ~= TTR.playerID then
            present[id] = true
            if not online[id] then appeared = true end
        end
    end
    online = present
    if appeared then checks, cursor, scheduled = 0, 0, nil end
    if Guild.me and TTR.character.unsentAvailability then
        local delivery = state(true)
        local id = TTR.playerID
        for key, entry in pairs(Diff.Inventory()) do
            if entry.id == id and (entry.kind == "P" or entry.kind == "D" or entry.kind == "S") then track(delivery, key, entry) end
        end
        TTR.character.unsentAvailability = nil
    end
    refresh()
    wake(1)
end

local function eachConfirmation(body, callback)
    if #body > bodyLimit then return end
    local entries = Wire.Split(body, ";")
    if #entries > batchSize then return end
    for _, entry in ipairs(entries) do
        local key, stamp = entry:match("^([%w:/%-]+),([%w:/%-]+)$")
        if key and #key <= 128 and #stamp <= 250 then callback(key, stamp, entry) end
    end
end

function Receipts.Receive(kind, fields, channel, sender)
    if (kind ~= "W" and kind ~= "w") or channel ~= "WHISPER" or #fields ~= 4 then return end
    local token = fields[3]
    if #token > 22 or not token:match("^%d+%-%d+$") then return true end
    local now = TTR.Now()
    if kind == "W" then
        local inventory, found = Diff.Inventory(), {}
        eachConfirmation(fields[4], function(key, stamp, encoded)
            local entry = inventory[key]
            if entry and identity(entry) == stamp then found[#found + 1] = encoded end
        end)
        if #found > 0 then
            Queue.Enqueue(Wire.Encode("w", token, table.concat(found, ";")), sender.name)
            Queue.Flush()
        end
    else
        local probe, delivery = outstanding[token], state()
        if not probe or probe.peer ~= sender.id or probe.untilTime < now or not delivery then return true end
        outstanding[token] = nil
        local inventory, confirmed = Diff.Inventory(), false
        eachConfirmation(fields[4], function(key, stamp)
            local pending = delivery.pending[key]
            if probe.keys[key] == stamp and pending and pending.identity == stamp then
                delivery.pending[key] = nil
                local entry = inventory[key]
                if entry and identity(entry) == stamp then confirmed = true
                else delivery.superseded = true end
            end
        end)
        if confirmed then
            supported[sender.id], cursor, checks = now, 0, 0
            delivery.last = { name = sender.name, at = now }
        end
        refresh()
    end
    return true
end

function Receipts.Status()
    local delivery = state()
    local count = 0
    if delivery then for _ in pairs(delivery.pending) do count = count + 1 end end
    if not Guild.me then return "Local only", "muted", "Join a guild to share your saved availability." end
    if count > 0 then
        local detail = string.format("%d update%s awaiting confirmation from a guild member using Time to Raid 0.6.7 or later.",
            count, count == 1 and "" or "s")
        if not TTR.Sync.available then return "Guild sync unavailable", "warning", detail end
        if not Guild.hasOnlinePeer then return "Saved locally · Nobody else online", "warning", detail end
        return "Guild sync pending", "warning", detail
    end
    if delivery and delivery.superseded then
        return "Guild version changed", "warning", "A different guild update replaced a local change before it was confirmed."
    end
    if delivery and delivery.last then
        local name = delivery.last.name:gsub("|", "||")
        return "Guild sync confirmed", "scheduled", string.format("Each saved change was confirmed by at least one addon user. Latest receipt from %s.", name)
    end
    if not TTR.Sync.available then return "Guild sync unavailable", "muted", "Guild addon messages are unavailable." end
    if not Guild.hasOnlinePeer then return "Nobody else online", "muted", "New changes will wait for another guild member to come online." end
    return "No changes pending", "muted", "Saved changes are checked for receipt by at least one other guild member."
end
