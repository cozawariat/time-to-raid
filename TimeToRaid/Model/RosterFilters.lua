local _, TTR = ...
local Roles = TTR.PlayerRoles
local Filters = {}
TTR.RosterFilters = Filters

function Filters.New()
    return { ranks = {}, members = {}, roles = {}, priority = false }
end

function Filters.Apply(state, members, profiles)
    local byRank = next(state.ranks) ~= nil
    local byMember = next(state.members) ~= nil
    local byRole = next(state.roles) ~= nil
    if not (byRank or byMember or byRole) then return members end

    local result = {}
    for id, member in pairs(members) do
        local profile = profiles[id]
        if (not byRank or state.ranks[member.order]) and (not byMember or state.members[id]) and
            (not byRole or Roles.Matches(profile, state.roles)) then
            result[id] = member
        end
    end
    return result
end

function Filters.Options(kind, members, query)
    local entries, seen = {}, {}
    for id, member in pairs(members) do
        local key, name = id, member.name
        if kind == "ranks" then key, name = member.order, member.rank end
        if key ~= nil and name and not seen[key] and name:lower():find(query, 1, true) then
            seen[key] = true
            entries[#entries + 1] = { key = key, name = name }
        end
    end
    table.sort(entries, function(left, right)
        if kind == "ranks" then return left.key < right.key end
        return left.name < right.name
    end)
    return entries
end
