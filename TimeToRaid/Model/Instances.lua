local _, TTR = ...
local Instances = {}
TTR.Instances = Instances

-- Forever's raid names and loading-screen artwork, independent of character level.
local entries = {
    { "The Barrow Deeps", 7963774, 10, "Barrow Deeps" },
    { "Hyjal Summit", 131847, 20, "The Battle for Mount Hyjal", "Hyjal" },
    { "Onyxia's Lair", 131863, 40, "Onyxia" },
}

local function normalize(value)
    return type(value) == "string" and value:lower():gsub("[%s%p]", "") or ""
end

local raids, keys, names, variants = {}, {}, {}, {}
local classicBounds = { 0.01, 0.99, 0.24, 0.79, 1 }
local foreverBounds = { 0.02, 0.98, 0.16, 0.84, 1.78 }

local function registerRaid(key, name, art, bounds, size)
    local raid = { key = key, kind = "raid", name = name, art = art, artBounds = bounds, size = size }
    local normalized = normalize(name)
    local sizes = variants[normalized] or {}
    sizes[size or 0], variants[normalized] = raid, sizes
    keys[key], names[normalized] = raid, names[normalized] or raid
    raids[#raids + 1] = raid
    return raid
end

for _, row in ipairs(entries) do
    local name, art = row[1], row[2]
    local raid = registerRaid("raid-" .. normalize(name), name, art, art < 200000 and classicBounds or foreverBounds, row[3])
    for index = 4, #row do names[normalize(row[index])] = raid end
end

local function journalArt(map)
    if not C_EncounterJournal or not C_EncounterJournal.GetInstanceForGameMap or not EJ_GetInstanceInfo then return end
    local id = C_EncounterJournal.GetInstanceForGameMap(map)
    if id and id > 0 then
        local _, _, image = EJ_GetInstanceInfo(id)
        if image and image ~= 0 and image ~= "" then return image end
    end
end

local raidCategory = 114

local function public(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function baseName(value)
    local name = public(value)
    if type(name) ~= "string" or #name > 80 or name:find("[%c|]") or not name:match("%S") then return end
    local base, suffix = name:match("^(.-)%s*%(([^()]*)%)$")
    if base and base ~= "" then
        suffix = suffix:lower()
        if suffix:match("^%d+[%s%-]+players?$") or suffix:match("^%d+[%s%-]+man$") then return base end
    end
    return name
end

local function activityInfo(id)
    return C_LFGList and C_LFGList.GetActivityInfoTable and public(C_LFGList.GetActivityInfoTable(id))
end

local function groupSize(info)
    return info and TTR.Int(public(info.maxNumPlayers), 1, 80)
end

local function readActivity(id)
    local legacyKey = "raid-lfg-" .. id
    if keys[legacyKey] then return end
    local info = activityInfo(id)
    local name = info and (baseName(info.fullName) or baseName(info.shortName))
    if not name then return end
    local groupID = TTR.Int(public(info.groupFinderActivityGroupID), 1, 65535)
    if groupID and C_LFGList.GetActivityGroupInfo then
        local groupName = baseName(C_LFGList.GetActivityGroupInfo(groupID))
        if groupName and name:match("^(.-)%s*%([^()]*%)$") == groupName then name = groupName end
    end
    local known = names[normalize(name)]
    name = known and known.name or name
    local size = groupSize(info) or known and known.size
    local sizes = variants[normalize(name)]
    local raid = sizes and sizes[size or 0]
    -- Keep the selected size in the key shared with guildmates who cannot see this LFG listing.
    local key = size and (legacyKey .. "-" .. size) or legacyKey
    if not raid then
        local map = TTR.Int(public(info.mapID), 1, 65535)
        local art = known and known.art or map and journalArt(map)
        raid = registerRaid(key, name, art, known and known.artBounds, size)
    end
    keys[legacyKey], keys[key] = raid, raid
end

local function readGroup(group)
    for _, id in ipairs(C_LFGList.GetAvailableActivities(raidCategory, group) or {}) do
        readActivity(id)
    end
end

local lastScan, sortedCount
function Instances.List(kind)
    if kind and kind ~= "raid" then return {} end
    local now = TTR.Now()
    if C_LFGList and C_LFGList.GetAvailableActivities and C_LFGList.GetActivityInfoTable and
        (not lastScan or now < lastScan or now - lastScan >= 30) then
        lastScan = now
        readGroup(0)
        if C_LFGList.GetAvailableActivityGroups then
            for _, group in ipairs(C_LFGList.GetAvailableActivityGroups(raidCategory) or {}) do readGroup(group) end
        end
    end
    if sortedCount ~= #raids then
        table.sort(raids, function(left, right)
            if left.name ~= right.name then return left.name < right.name end
            return (left.size or math.huge) < (right.size or math.huge)
        end)
        sortedCount = #raids
    end
    return raids
end

local function raidReference(activity)
    return activity and activity.kind == "raid" and type(activity.key) == "string" and
        activity.key:match("^raid%-%w[%w%-]*$") ~= nil
end

function Instances.ForRaid(raid)
    if not raid or raid.activity and not raidReference(raid.activity) then return end
    local key, name = raid.activity and raid.activity.key, normalize(raid.name)
    if not key then
        if not names[name] then Instances.List() end
        return names[name]
    end
    if not keys[key] then Instances.List() end
    local result = keys[key]
    if result and result.key == key then return result end

    local id = tonumber(key:match("^raid%-lfg%-(%d+)$"))
    local size = result and result.size or TTR.Int(key:match("^raid%-lfg%-%d+%-(%d+)$"), 1, 80)
    if id and not size then size = groupSize(activityInfo(id)) end
    local art = result or names[name]
    return { key = key, kind = "raid", name = raid.name, size = size, art = art and art.art, artBounds = art and art.artBounds }
end

function Instances.IsRaid(raid)
    if not raid then return false end
    if raid.activity then return raidReference(raid.activity) end
    return Instances.ForRaid(raid) ~= nil
end

function Instances.PlayerLimit(raid)
    local instance = Instances.ForRaid(raid)
    return instance and instance.size
end

function Instances.SameVariant(first, second)
    if not first or not second then return false end
    return first.key == second.key or keys[first.key] ~= nil and keys[first.key] == keys[second.key] or
        first.size ~= nil and first.size == second.size and normalize(first.name) == normalize(second.name)
end

function Instances.Label(activity)
    return activity.size and string.format("%s · %d players", activity.name, activity.size) or activity.name
end

function Instances.FirstUpcoming(list, now)
    for index, raid in ipairs(list or {}) do
        if TTR.Date.Absolute(raid.day, raid.start) > now then return raid, index end
    end
end
