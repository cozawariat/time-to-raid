local _, TTR = ...
local W, Date, Guild, Sync = TTR.W, TTR.Date, TTR.Guild, TTR.Sync
local Attendees, Theme, Events = TTR.Attendees, TTR.Theme, TTR.Events
local Carousel = TTR.EventCarousel
local Panel = {}
TTR.EventPanel = Panel
local eventListGap = 10

function Panel.Summary(raid, replies)
    replies = replies or {}
    local yes, no = 0, 0
    for member, reply in pairs(replies) do
        if Guild.raidMembers[member] then
            if reply.answer == "yes" then yes = yes + 1
            elseif reply.answer == "no" then no = no + 1 end
        end
    end
    return { raid = raid, yes = yes, no = no, replies = replies }
end

local function rosterCount()
    local count = 0
    for _ in pairs(Guild.raidMembers) do count = count + 1 end
    return count
end

function Panel.MarkSeen(raid, now)
    if raid and raid.status == "proposed" and not TTR.character.seen[raid.id] then
        TTR.character.seen[raid.id] = now
        TTR.Notifications.Refresh()
    end
end

function Panel.Create(box, view, width, onStep, essential)
    box.essential = essential
    local body = CreateFrame("Frame", nil, box)
    body:SetAllPoints()
    box.body = body
    local headerHeight, padding = 116, 11
    local outline = 2
    local header = W.At(W.Panel(body, width, headerHeight, "shell", "flat", "proposed"), body, 0, 0)
    header.borderOverride = outline
    box.header = header
    box.headerArt = W.InstanceArt(header, outline, 0.86, 0.41)
    box.manage = W.At(W.Button(header, 72, 23, "Manage", function(self)
        TTR.EventActions.Open(self, view.selectedRaid)
    end, false, "quiet", nil, "panelButton"), header, width - 72 - padding, 8)
    local carouselTop = headerHeight + 4
    box.carousel = W.At(Carousel.Create(body, width, onStep, essential), body, 0, carouselTop)

    local textWidth = width - 2 * padding
    box.name = W.Caption(header, "", padding, 35, 18, "text", textWidth, "bold")
    box.name:SetWordWrap(false)
    box.dot = W.Dot(header, padding, 18, 6, "proposed")
    box.kind = W.Caption(header, "", padding + 11, 14, 11, "proposed", textWidth - 94, "semibold")
    box.kind:SetWordWrap(false)
    box.time = W.Caption(header, "", padding, 63, 11, "text", textWidth)
    box.time:SetWordWrap(false)
    box.summary = W.Caption(header, "", padding, 87, 11, "text", textWidth - 148)
    box.summary:SetWordWrap(false)
    box.roles = TTR.EventRoster.Create(header, width - padding - 135, 82)
    local footerTop = box:GetHeight() - 48
    local listTop = carouselTop + box.carousel:GetHeight() + eventListGap
    W.Line(body, 0, footerTop - 9, width, 1, "line")
    box.people = W.At(Attendees.Create(body, width, footerTop - 14 - listTop,
        "Nobody has signed up.", Sync.RemoveAttendee), body, 0, listTop)

    box.confirm = W.At(W.Button(body, 95, 29, "Going", function()
        Sync.Reply(view.selectedRaid, "yes")
    end, true), body, 0, footerTop)
    box.decline = W.At(W.Button(body, 100, 29, "Can't attend", function()
        Sync.Reply(view.selectedRaid, "no")
    end), body, 101, footerTop)
    box.add = W.At(W.Button(body, 110, 29, "Add attendee", function()
        TTR.GuildMemberPicker.Open(view.selectedRaid)
    end, false, "quiet"), body, width - 110, footerTop)
    box.response = W.Caption(body, "", 0, footerTop + 33, 10, "muted", width)
    box.response:SetWordWrap(false)
    return box
end

function Panel.Refresh(box, event, index, total, profiles)
    box.body:SetShown(event ~= nil)
    box.headerArt:SetActivity(event and TTR.Instances.ForRaid(event.raid))
    if not event then
        Carousel.Update(box.carousel, 1, 0)
        return
    end
    local raid, replies = event.raid, event.replies
    local eligible = Guild.raidMembers[TTR.playerID] ~= nil
    local own = eligible and replies[TTR.playerID]
    local replyOpen = Events.IsOpen(raid)
    local needsSetup = box.essential and TTR.Availability.NeedsSetup()
    local canReply = eligible and replyOpen and not needsSetup
    local canManage = not box.essential and Events.CanManage(raid)
    box.header.edge = raid.status
    W.Paint(box.header)
    box.kind:SetText(raid.status == "proposed" and "Proposed raid" or "Scheduled raid")
    W.Color(box.kind, raid.status)
    box.dot.tint = raid.status
    box.dot:SetVertexColor(Theme.RGB(raid.status))
    box.name:SetText(Events.Label(raid))
    local size = TTR.Instances.PlayerLimit(raid)
    local duration = string.format("%dh", raid.duration / 60)
    local details = size and string.format("%s · %d players", duration, size) or duration
    if box.essential then
        local day = TTR.TimeZone.Local(TTR.TimeZone.Current(), raid.day * 1440 + raid.start)
        details = Date.Label(day, true) .. " · " .. details
    end
    box.time:SetText(details)
    box.summary:SetText(string.format("%d going · %d declined · %d no reply", event.yes, event.no,
        rosterCount() - event.yes - event.no))
    box.confirm:SetEnabled(canReply and (not own or own.answer ~= "yes"))
    box.decline:SetEnabled(canReply and (not own or own.answer ~= "no"))
    local response = replyOpen and "Choose your response" or "Replies closed"
    if replyOpen and not eligible then response = "Only level 60 guild members can sign up."
    elseif replyOpen and needsSetup then response = "Select a role in Availability to sign up."
    elseif own and own.answer == "yes" then response = own.assignedBy and "Added by an organizer" or "You're going"
    elseif own and own.answer == "no" then response = "You declined"
    elseif own and own.answer == "removed" then response = "Removed by an organizer" end
    local nativeStatus = TTR.CalendarPublisher.messages[raid.id]
    local syncMessage
    if raid.needsApproval then syncMessage = "The event time changed during scheduling. Schedule it again."
    elseif raid.syncConflict then syncMessage = "Concurrent edits resolved. Review the event time."
    end
    local actionStatus = TTR.EventActions.messages[raid.id]
    box.response:SetText(not box.essential and (actionStatus or syncMessage or nativeStatus) or response)
    box.manage:SetShown(canManage and true or false)
    box.add:SetShown(canManage and replyOpen and true or false)
    Carousel.Update(box.carousel, index, total)
    box.people:ClearAllPoints()
    box.people:SetPoint("TOPLEFT", total > 1 and box.carousel or box.header, "BOTTOMLEFT", 0, -eventListGap)
    box.people:Update(raid.day, raid.duration, raid.start, profiles, replies, raid.id, canManage and replyOpen)
    TTR.EventRoster.Update(box.roles, box.people.items, size)
end
