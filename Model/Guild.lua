local _, TTR = ...
local Guild = { members = {}, raidMembers = {}, names = {}, shortNames = {}, ranks = {} }
TTR.Guild = Guild

local function alias(map, name, entry)
    local key = name:lower()
    if map[key] == nil then
        map[key] = entry
    elseif map[key] ~= entry then
        map[key] = false
    end
end

function Guild.Request()
    if IsInGuild() then
        if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
        elseif GuildRoster then GuildRoster() end
    end
end

local function clearUnverifiedEvents(data)
    for id, raid in pairs(data.raids) do
        if raid.peerCache then data.raids[id] = nil end
    end
    for id, deletion in pairs(data.deletedRaids) do
        if deletion.peerCache then data.deletedRaids[id] = nil end
    end
    for key in pairs(data.syncCandidates) do
        if key:sub(1, 2) == "R:" then data.syncCandidates[key] = nil end
    end
end

function Guild.Refresh()
    local key
    if IsInGuild() then
        local club = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
        if (not issecretvalue or not issecretvalue(club)) and club and club ~= 0 then
            key = "club:" .. tostring(club)
        else
            local name, _, _, realm = GetGuildInfo("player")
            if name then key = "name:" .. name .. "@" .. (realm or GetRealmName() or "") end
        end
    end
    local changed = Guild.key ~= key
    local count = key and GetNumGuildMembers() or 0
    if issecretvalue and issecretvalue(count) then count = 0 end
    if key and not changed and count == 0 and Guild.me then return false end
    local hadOnlinePeer = Guild.hasOnlinePeer
    Guild.hasOnlinePeer = false
    Guild.key = key
    Guild.members, Guild.raidMembers = {}, {}
    Guild.names, Guild.shortNames, Guild.ranks = {}, {}, {}
    Guild.me = nil
    TTR.guildData = nil
    if not key then return changed end

    local data = TTR.db.guilds[key] or { profiles = {}, raids = {}, replies = {} }
    data.deletedRaids = data.deletedRaids or {}
    data.calendarLinks = data.calendarLinks or {}
    data.syncCandidates = data.syncCandidates or {}
    if changed then clearUnverifiedEvents(data) end
    TTR.db.guilds[key] = data
    TTR.guildData = data

    for index = 1, count do
        local name, rank, order, level, _, _, _, _, online, _, class, _, _, _, _, _, id = GetGuildRosterInfo(index)
        local readable = not issecretvalue or
            not (issecretvalue(name) or issecretvalue(rank) or issecretvalue(order) or issecretvalue(id) or issecretvalue(online))
        if readable and name and id and type(order) == "number" then
            if issecretvalue and issecretvalue(class) then class = nil end
            if issecretvalue and issecretvalue(level) then level = nil end
            local entry = { id = id, name = name, rank = rank, order = order, online = online, class = class }
            Guild.members[id] = entry
            if level == 60 then Guild.raidMembers[id] = entry end
            alias(Guild.names, name, entry)
            alias(Guild.shortNames, name:match("^[^-]+") or name, entry)
            if rank then Guild.ranks[order] = rank end
            if id == TTR.playerID then Guild.me = entry
            elseif online then Guild.hasOnlinePeer = true end
        end
    end
    if Guild.me and TTR.character.profile then data.profiles[TTR.playerID] = TTR.character.profile end
    return changed, Guild.hasOnlinePeer and not hadOnlinePeer
end

function Guild.Sender(name, fromGuildChannel)
    if not name or name == "" then return end
    if name:find("-", 1, true) then
        local full = Guild.names[name:lower()]
        if full ~= nil then return full or nil end
        if fromGuildChannel then
            return Guild.names[(name:match("^[^-]+") or name):lower()] or nil
        end
        return
    end
    return Guild.shortNames[name:lower()] or nil
end

function Guild.CanSchedule(member)
    if not member or not TTR.guildData then return false end
    if member.order == 0 then return true end
    local policy = TTR.guildData.policy
    local master = policy and Guild.members[policy.author]
    return master and master.order == 0 and policy.ranks[member.rank] == true or false
end

function Guild.Prune()
    local data = TTR.guildData
    if not data then return end
    local oldest = TTR.Date.Today() - TTR.HistoryDays
    local oldestDeletion = TTR.Now() - (TTR.FutureDays + TTR.HistoryDays + 2) * TTR.DaySeconds
    for id, deletion in pairs(data.deletedRaids) do
        if deletion.rev < oldestDeletion then data.deletedRaids[id] = nil end
    end
    for key, candidate in pairs(data.syncCandidates) do
        if candidate.at < TTR.Now() - TTR.DaySeconds * 7 then data.syncCandidates[key] = nil end
    end
    for _, profile in pairs(data.profiles) do
        TTR.DailyAvailability.Prune(profile.daily, "levels", oldest - 1)
        TTR.DailyAvailability.Prune(profile.dailyTimes, "entries", oldest - 1)
    end
    for id, raid in pairs(data.raids) do
        if raid.day < oldest then
            data.raids[id] = nil
            data.replies[id] = nil
            data.calendarLinks[id] = nil
        end
    end
    for id in pairs(data.calendarAttempts or {}) do
        if not data.raids[id] then data.calendarAttempts[id] = nil end
    end
    for raidID, replies in pairs(data.replies) do
        if not data.raids[raidID] then
            for id, reply in pairs(replies) do
                if reply.rev < TTR.Now() - TTR.HistoryDays * TTR.DaySeconds then replies[id] = nil end
            end
            if next(replies) == nil then data.replies[raidID] = nil end
        end
    end
end
