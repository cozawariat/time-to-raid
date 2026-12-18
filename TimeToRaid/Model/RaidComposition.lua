local _, TTR = ...
local Composition = {}
TTR.RaidComposition = Composition

local slots = { "TANK", "TANK", "HEALER", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER", "DAMAGER", "DAMAGER", "DAMAGER" }

local function assign(player, assignments, visited)
    for index, role in ipairs(slots) do
        if player.roles[role] and not visited[index] then
            visited[index] = true
            local current = assignments[index]
            if not current or assign(current, assignments, visited) then
                assignments[index] = player
                return true
            end
        end
    end
    return false
end

function Composition.Summarize(players, playerLimit)
    local counts = { HEALER = 0, TANK = 0, DAMAGER = 0 }
    for _, player in ipairs(players) do
        for role in pairs(counts) do
            if player.roles and player.roles[role] then counts[role] = counts[role] + 1 end
        end
    end
    if playerLimit ~= #slots then return counts end
    if #players < #slots or counts.TANK < 2 or counts.HEALER < 2 or counts.DAMAGER < 6 then return counts, false end

    local assignments, filled = {}, 0
    for _, player in ipairs(players) do
        if player.roles and assign(player, assignments, {}) then
            filled = filled + 1
            if filled == #slots then return counts, true end
        end
    end
    return counts, false
end
