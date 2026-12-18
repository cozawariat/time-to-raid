local _, TTR = ...
local W = TTR.W
local CalendarDay = {}
TTR.CalendarDay = CalendarDay

local function hideTooltip(owner)
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

local function showEvents(cell)
    local events = cell.events
    local total = events and #events or 0
    local capacity = #cell.indicators
    local overflow = total > capacity
    if overflow then capacity = capacity - 1 end
    cell.pages = math.max(1, math.ceil(total / capacity))
    cell.page = math.max(1, math.min(cell.page, cell.pages))
    local first = (cell.page - 1) * capacity + 1
    for index, badge in ipairs(cell.indicators) do
        local raid = index <= capacity and events and events[first + index - 1]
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
    cell.indicators, cell.page, cell.pages = {}, 1, 1
    cell.onEventHover = onEventHover
    local size, gap = 24, 4
    local firstX = (width - 3 * size - 2 * gap) / 2

    local function step(delta)
        cell.page = (cell.page - 1 + delta) % cell.pages + 1
        showEvents(cell)
    end
    local function wheel(_, delta) if cell.pages > 1 then step(-delta) end end
    for index = 1, 6 do
        local x = firstX + (index - 1) % 3 * (size + gap)
        local y = 27 + math.floor((index - 1) / 3) * 23
        local badge = W.At(W.Button(cell, size, 21, "", function(self)
            hideTooltip(self)
            onEventClick(self.event)
        end, false, "pill", 10), cell, x, y)
        badge.radiusOverride = 10
        badge:EnableMouseWheel(true)
        badge:SetScript("OnMouseWheel", wheel)
        badge:HookScript("OnEnter", function(self)
            if self.event then onEventHover(self, self.event, cell.replies[self.event.id].replies) end
        end)
        badge:HookScript("OnLeave", hideTooltip)
        badge:HookScript("OnHide", hideTooltip)
        cell.indicators[index] = badge
    end
    cell.more = W.At(W.IconButton(cell, size, 20, "Right", function() step(1) end, "More events", "pill"),
        cell, firstX + 2 * (size + gap), 50)
    cell.more:EnableMouseWheel(true)
    cell.more:SetScript("OnMouseWheel", wheel)

    local hover = cell:CreateTexture(nil, "ARTWORK", nil, 1)
    hover:SetPoint("TOPLEFT", cell, "TOPLEFT", 2, -2)
    hover:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 2)
    hover:SetColorTexture(1, 1, 1, 0.13)
    hover:Hide()
    cell:EnableMouseWheel(true)
    cell:SetScript("OnMouseWheel", wheel)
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

function CalendarDay.Update(cell, day, result, events, replies, band, selected, today)
    if cell.day ~= day then cell.page = 1 end
    cell.day, cell.events, cell.replies = day, events, replies
    local isToday = day == today
    local clickable = day >= today or events ~= nil and #events > 0
    if cell:IsEnabled() ~= clickable then cell:SetEnabled(clickable) end
    cell.label:SetText(tostring(TTR.Date.Parts(day).day))
    W.Color(cell.label, isToday and "accent" or result and "text" or "muted")
    cell.count:SetText(result and tostring(result.count) or "")
    cell.badge:SetShown(result ~= nil and day >= today)
    showEvents(cell)
    cell.fill = clickable and result and band or "outside"
    selected = selected and clickable
    cell.edge = selected and "selected" or isToday and "accent" or "heatEdge"
    cell.borderOverride = (selected or isToday) and 2 or nil
    W.Paint(cell)
end
