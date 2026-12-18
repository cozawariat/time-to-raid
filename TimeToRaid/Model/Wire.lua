local _, TTR = ...
local Wire = { incoming = {}, serial = 0 }
TTR.Wire = Wire

function Wire.Split(text, delimiter)
    local fields = {}
    local first = 1
    while true do
        local separator = text:find(delimiter, first, true)
        if not separator then break end
        fields[#fields + 1] = text:sub(first, separator - 1)
        first = separator + #delimiter
    end
    fields[#fields + 1] = text:sub(first)
    return fields
end

function Wire.Encode(kind, ...)
    local fields = { "1", kind }
    for index = 1, select("#", ...) do
        local value = tostring(select(index, ...))
        value = value:gsub("%%", "%%25"):gsub("|", "%%7C"):gsub("%z", "")
        fields[#fields + 1] = value
    end
    return table.concat(fields, "|")
end

function Wire.Decode(message)
    local fields = Wire.Split(message, "|")
    if fields[1] ~= "1" or #fields > 20 then return end
    for index = 3, #fields do
        fields[index] = fields[index]:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
    end
    return fields
end

function Wire.Packets(message)
    local length = #message
    if length <= 220 then return { message } end
    if length > 2400 then return {} end

    Wire.serial = (Wire.serial % 999999) + 1
    local count = math.ceil(length / 200)
    local packets = {}
    for part = 1, count do
        packets[part] = string.format("~%d,%d,%d:%s", Wire.serial, part, count, message:sub((part - 1) * 200 + 1, part * 200))
    end
    return packets
end

function Wire.Assemble(message, sender, now)
    if type(message) ~= "string" or #message > 240 then return end
    if message:sub(1, 1) ~= "~" then return message end

    local serial, index, total, payload = message:match("^~(%d+),(%d+),(%d+):(.*)$")
    index = TTR.Int(index, 1, 12)
    total = TTR.Int(total, 2, 12)
    if not serial or #serial > 6 or not index or not total or index > total or #payload > 200 then return end

    local key = sender .. ":" .. serial
    local buffer = Wire.incoming[key]
    if not buffer then
        local open = 0
        for other, value in pairs(Wire.incoming) do
            if value.expires < now then Wire.incoming[other] = nil
            else open = open + 1 end
        end
        if open >= 128 then return end
        buffer = { total = total, received = 0, expires = now + 60 }
        Wire.incoming[key] = buffer
    end
    if buffer.total ~= total or buffer.expires < now then return end
    if not buffer[index] then buffer.received = buffer.received + 1 end
    buffer[index] = payload
    if buffer.received == total then
        Wire.incoming[key] = nil
        return table.concat(buffer, "", 1, total)
    end
end
