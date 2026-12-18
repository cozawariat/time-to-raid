local _, TTR = ...
local Guild, Wire = TTR.Guild, TTR.Wire
local Queue = {}
TTR.SyncQueue = Queue

local urgent, bulk = {}, {}
local available, blocked
local burstSize = 12

function Queue.Reset()
    urgent, bulk = {}, {}
    blocked = false
end

function Queue.Enqueue(message, target, background)
    if not available or not Guild.me then return end
    local queue = background and bulk or urgent
    local tail = queue.tail or 0
    if tail - (queue.head or 1) >= 6000 then return end
    local packets = Wire.Packets(message)
    if #packets == 0 then return end
    queue.head, queue.tail = queue.head or 1, tail + 1
    queue[queue.tail] = { message = message, packets = packets, index = 1, target = target, guild = Guild.key }
end

local function deliver(queue)
    local head = queue.head
    local entry = head and queue[head]
    if not entry then return end

    if Guild.me and entry.guild == Guild.key then
        local now = TTR.Now()
        -- Restart a fragmented message before its receiver can expire it.
        if entry.started and now - entry.started >= 50 then
            entry.packets, entry.index, entry.started = Wire.Packets(entry.message), 1, nil
        end
        local result = C_ChatInfo.SendAddonMessage(TTR.Prefix, entry.packets[entry.index],
            entry.target and "WHISPER" or "GUILD", entry.target)
        local codes = Enum and Enum.SendAddonMessageResult
        if codes and result ~= nil and (result == codes.AddonMessageThrottle or result == codes.ChannelThrottle) then
            return false
        end
        entry.index = entry.index + 1
        if entry.index <= #entry.packets then
            entry.started = entry.started or now
            return true
        end
    end

    queue[head] = nil
    if head == queue.tail then queue.head, queue.tail = nil, nil
    else queue.head = head + 1 end
    return true
end

function Queue.Flush()
    if blocked then return end
    for _ = 1, burstSize do
        local delivered = deliver(urgent)
        if not delivered then
            blocked = delivered == false
            return
        end
    end
end

function Queue.Start()
    if not C_ChatInfo or not C_ChatInfo.RegisterAddonMessagePrefix or not C_ChatInfo.SendAddonMessage then return end
    local result = C_ChatInfo.RegisterAddonMessagePrefix(TTR.Prefix)
    local codes = Enum and Enum.RegisterAddonMessagePrefixResult
    available = result == true or (type(result) == "number" and
        (result == 0 or codes and (result == codes.Success or result == codes.DuplicatePrefix)))
    if not available and C_ChatInfo.IsAddonMessagePrefixRegistered then
        available = C_ChatInfo.IsAddonMessagePrefixRegistered(TTR.Prefix)
    end
    if available then
        C_Timer.NewTicker(0.20, function()
            blocked = false
            if urgent.head then Queue.Flush() else deliver(bulk) end
        end)
    end
    return available
end
