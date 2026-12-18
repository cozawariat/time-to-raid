local _, TTR = ...
local Versions = TTR.SyncVersion
local EventState = {}
TTR.EventState = EventState

local function slot(raid)
    return raid.slot or { rev = raid.rev, actor = raid.actor }
end

local function approval(raid)
    return raid.approval or { rev = raid.rev, actor = raid.actor, status = raid.status, slotRev = raid.rev, slotActor = raid.actor }
end

local function apply(raid, term, decision)
    raid.slot, raid.approval = term, decision
    local latest = Versions.Newer(term, decision) and decision or term
    raid.rev, raid.actor = latest.rev, latest.actor
    local approved = decision.status == "scheduled" and decision.slotRev == term.rev and decision.slotActor == term.actor
    raid.status = approved and "scheduled" or "proposed"
    raid.needsApproval = decision.status == "scheduled" and not approved
    return raid
end

local function decision(term, rev, actor, status)
    return { rev = rev, actor = actor, status = status, slotRev = term.rev, slotActor = term.actor }
end

function EventState.New(raid)
    local term = slot(raid)
    return apply(raid, term, decision(term, term.rev, term.actor, "proposed"))
end

local function activityKey(raid)
    return raid.activity and raid.activity.key
end

function EventState.SameTerm(first, second)
    return first.day == second.day and first.start == second.start and first.duration == second.duration and
        first.name == second.name and activityKey(first) == activityKey(second)
end

function EventState.Edit(previous, updated)
    local oldTerm = slot(previous)
    local term = { rev = updated.rev, actor = updated.actor, baseRev = oldTerm.rev, baseActor = oldTerm.actor }
    -- Editing a scheduled event deliberately updates its existing booking.
    -- An approval made elsewhere against an older slot does not carry over.
    local chosen = previous.status == "scheduled" and decision(term, term.rev, term.actor, "scheduled") or approval(previous)
    return apply(updated, term, chosen)
end

function EventState.ChangeStatus(raid, rev, actor, status)
    local term = slot(raid)
    raid.syncConflict = nil
    return apply(raid, term, decision(term, rev, actor, status))
end

function EventState.Received(raid, term, chosen)
    return apply(raid, term, chosen)
end

function EventState.Merge(old, incoming)
    if not old or not old.slot then return incoming end
    local oldTerm, term = old.slot, incoming.slot
    local oldApproval, chosen = old.approval, incoming.approval
    local termOrder = Versions.Compare(term, oldTerm)
    local approvalOrder = Versions.Compare(chosen, oldApproval)
    if old.peerCache and not incoming.peerCache and termOrder >= 0 and approvalOrder >= 0 then return incoming end
    local conflict = termOrder ~= 0 and term.baseRev and term.baseRev == oldTerm.baseRev and
        term.baseActor == oldTerm.baseActor and not EventState.SameTerm(old, incoming)
    if termOrder <= 0 and approvalOrder <= 0 then
        if conflict and not old.syncConflict then
            old.syncConflict = true
            return old
        end
        return
    end
    local merged = {}
    for key, value in pairs(termOrder > 0 and incoming or old) do merged[key] = value end
    merged.peerCache = incoming.peerCache or old.peerCache and (termOrder < 0 or approvalOrder < 0)
    merged.syncConflict = conflict or termOrder <= 0 and old.syncConflict or nil
    return apply(merged, termOrder > 0 and term or oldTerm, approvalOrder > 0 and chosen or oldApproval)
end

function EventState.Stamp(raid)
    if not raid.slot then return "" end
    return table.concat({ raid.slot.rev, raid.slot.actor, raid.approval.rev, raid.approval.actor }, "/")
end

function EventState.HasNewerPart(stamp, current)
    if stamp == "" then return false end
    local term, termActor, approvalRev, approvalActor = stamp:match("^(%d+)/([%w%-]+)/(%d+)/([%w%-]+)$")
    if not term then return false end
    if not current.slot then return true end
    return Versions.Newer(current.slot, { rev = tonumber(term), actor = termActor }) or
        Versions.Newer(current.approval, { rev = tonumber(approvalRev), actor = approvalActor })
end
