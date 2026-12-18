local _, TTR = ...
local W = TTR.W
local Instances = TTR.Instances
local CalendarDay = {}
TTR.CalendarDay = CalendarDay

local function hideTooltip(owner)
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

local function previewPair(events, now, overflow)
    if not overflow then return events[1], events[2] end
    local first, upcomingIndex = Instances.FirstUpcoming(events, now)
    if first then return first, events[upcomingIndex + 1] or events[upcomingIndex - 1] end
    return events[#events], events[#events - 1]
end

local function tilePreviews(events, now, overflow)
    if not events then return end
    if #events < 2 or TTR.db.showScheduledRaidsFirst == false then return previewPair(events, now, overflow) end

    local scheduled, proposals = {}, {}
    for _, raid in ipairs(events) do
        local group = raid.status == "scheduled" and scheduled or proposals
        group[#group + 1] = raid
    end
    local firstScheduled, secondScheduled = previewPair(scheduled, now, overflow)
    if secondScheduled then return firstScheduled, secondScheduled end
    local firstProposal, secondProposal = previewPair(proposals, now, overflow)
    if firstScheduled then return firstScheduled, firstProposal end
    return firstProposal, secondProposal
end

local function showEvents(cell, events, now)
    local overflow = events ~= nil and #events > #cell.indicators
    local first, second = tilePreviews(events, now, overflow)
    for index, badge in ipairs(cell.indicators) do
        local raid = index == 1 and first or second
        badge.event = raid
        badge:SetShown(raid and true or false)
        if raid then
            local summary = cell.replies[raid.id]
            badge.label:SetText(tostring(summary.yes))
            badge.fill, badge.edge = raid.status .. "Badge", raid.status
            W.Paint(badge)
            if GameTooltip:IsOwned(badge) then cell.onEventHover(badge, raid, summary.replies) end
        end
    end
    cell.more:SetShown(overflow)
end

function CalendarDay.Create(parent, width, height, onClick, onHover, onEventClick, onEventHover)
    local cell = W.Button(parent, width, height, "", onClick, false, "day", 19)
    W.At(cell.label, cell, 7, 3)
    cell.badge = W.Panel(cell, 23, 23, "field", "pill", "fieldEdge")
    cell.badge.radiusOverride = 11
    cell.badge:SetPoint("TOPRIGHT", -4, -4)
    W.Paint(cell.badge)
    cell.count = W.Text(cell.badge, "", 10, "text", nil, "semibold")
    cell.count:SetPoint("CENTER")
    cell.indicators = {}
    cell.onEventHover = onEventHover
    local badgeWidth, badgeHeight = 24, 21
    local inset, columnStep = 4, badgeWidth + 4
    for index = 1, 2 do
        local x = inset + (index - 1) * columnStep
        local badge = W.Button(cell, badgeWidth, badgeHeight, "", function(self)
            hideTooltip(self)
            onEventClick(self.event)
        end, false, "pill", 10)
        badge:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", x, inset)
        badge.radiusOverride = 10
        badge:HookScript("OnEnter", function(self)
            if self.event then onEventHover(self, self.event, cell.replies[self.event.id].replies) end
        end)
        badge:HookScript("OnLeave", hideTooltip)
        badge:HookScript("OnHide", hideTooltip)
        cell.indicators[index] = badge
    end
    cell.more = W.Button(cell, badgeWidth, badgeHeight, "+", function(self)
        hideTooltip(self)
        onEventClick(cell.indicators[1].event)
    end, false, "pill", 14)
    cell.more:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", inset + 2 * columnStep, inset)
    cell.more.radiusOverride = 10
    W.Tooltip(cell.more, "View all events for this day")
    cell.more:Hide()

    local hover = cell:CreateTexture(nil, "ARTWORK", nil, 1)
    hover:SetPoint("TOPLEFT", cell, "TOPLEFT", 2, -2)
    hover:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 2)
    hover:SetColorTexture(1, 1, 1, 0.13)
    hover:Hide()
    cell:HookScript("OnEnter", function(self)
        if not self:IsEnabled() then return end
        hover:Show()
        onHover(self)
    end)
    local function clearHover(self)
        hover:Hide()
        hideTooltip(self)
    end
    cell:HookScript("OnLeave", clearHover)
    cell:HookScript("OnHide", clearHover)
    cell:HookScript("OnDisable", clearHover)
    return cell
end

function CalendarDay.Update(cell, day, result, events, replies, band, selected, today, overridden, now)
    cell.day, cell.replies = day, replies
    local isToday = day == today
    local clickable = day >= today or events ~= nil and #events > 0
    if cell:IsEnabled() ~= clickable then cell:SetEnabled(clickable) end
    cell.label:SetText(tostring(TTR.Date.Parts(day).day))
    W.Color(cell.label, isToday and "accent" or result and "text" or "muted")
    cell.count:SetText(result and tostring(result.count) or "")
    cell.badge:SetShown(result ~= nil and day >= today)
    showEvents(cell, events, now)
    cell.fill = clickable and result and band or "outside"
    selected = selected and clickable
    cell.edge = overridden and "availabilityOverride" or selected and "selected" or isToday and "accent" or "heatEdge"
    cell.borderOverride = (selected or isToday) and 2 or nil
    W.Paint(cell)
end
