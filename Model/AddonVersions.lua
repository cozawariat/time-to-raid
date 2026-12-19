local addonName, TTR = ...
local Wire, Queue = TTR.Wire, TTR.SyncQueue
local Versions = {}
TTR.AddonVersions = Versions

local repliedAt = {}

local function valid(version)
    return type(version) == "string" and #version <= 24 and version:match("^v?%d+%.%d+%.%d+[%w%.%+%-]*$") ~= nil
end

function Versions.Current()
    return C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
end

function Versions.ForMember(id)
    local versions = TTR.guildData and TTR.guildData.addonVersions
    local version = id == TTR.playerID and Versions.Current() or versions and versions[id]
    if valid(version) then return version end
end

function Versions.Announce(requestReplies)
    local version = Versions.Current()
    if not valid(version) then return end
    local message = requestReplies and Wire.Encode("VER", version, "?") or Wire.Encode("VER", version)
    Queue.Enqueue(message, nil, true)
end

function Versions.Receive(fields, channel, sender)
    local version = fields[3]
    local request = channel == "GUILD" and #fields == 4 and fields[4] == "?"
    if not valid(version) or not request and #fields ~= 3 then return end

    local data = TTR.guildData
    data.addonVersions = data.addonVersions or {}
    local changed = data.addonVersions[sender.id] ~= version
    data.addonVersions[sender.id] = version

    if request then
        local now, previous = TTR.Now(), repliedAt[sender.id]
        if not previous or now - previous >= 10 then
            local ownVersion = Versions.Current()
            if valid(ownVersion) then
                repliedAt[sender.id] = now
                Queue.Enqueue(Wire.Encode("VER", ownVersion), sender.name, true)
            end
        end
    end
    return changed
end

function Versions.Reset()
    repliedAt = {}
end
