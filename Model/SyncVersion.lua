local _, TTR = ...
local Versions = {}
TTR.SyncVersion = Versions

function Versions.Compare(incoming, previous)
    if not previous then return 1 end
    if incoming.rev ~= previous.rev then return incoming.rev > previous.rev and 1 or -1 end
    local author, oldAuthor = incoming.actor or "", previous.actor or ""
    if author ~= oldAuthor then return author > oldAuthor and 1 or -1 end
    return 0
end

function Versions.Newer(previous, incoming)
    return Versions.Compare(incoming, previous) > 0
end

function Versions.Accept(previous, incoming, cached)
    if not previous then return true end
    if cached and not previous.peerCache then return false end
    local order = Versions.Compare(incoming, previous)
    return order > 0 or order == 0 and previous.peerCache and not cached
end

function Versions.Remember(key, incoming, previous)
    if not previous or previous.peerCache or Versions.Compare(incoming, previous) <= 0 then return end
    local candidates = TTR.guildData.syncCandidates
    local saved = candidates[key]
    if Versions.Newer(saved, incoming) then
        candidates[key] = { rev = incoming.rev, actor = incoming.actor, at = TTR.Now() }
    end
end

function Versions.Confirm(key, incoming)
    local candidates = TTR.guildData.syncCandidates
    local saved = candidates[key]
    if saved and Versions.Compare(incoming, saved) >= 0 then candidates[key] = nil end
end

function Versions.Key(kind, id, member)
    return kind .. ":" .. id .. (member and ":" .. member or "")
end
