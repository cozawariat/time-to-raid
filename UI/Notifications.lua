local _, TTR = ...
local W, Theme, Date = TTR.W, TTR.Theme, TTR.Date
local Notice = {}
TTR.Notifications = Notice

local function pending()
    local items = {}
    local character = TTR.character
    if not character then return items end
    local now = TTR.Now()
    local setup = TTR.Availability.NeedsSetup()
    if setup or now >= character.profile.updated + character.interval * TTR.DaySeconds then
        items[#items + 1] = { reminder = true, setup = setup }
    end
    local data = TTR.guildData
    if data then
        for id, raid in pairs(data.raids) do
            local replies = data.replies[id]
            local own = replies and replies[TTR.playerID]
            if TTR.Instances.IsRaid(raid) and raid.status == "proposed" and not character.seen[id] and (not own or own.answer == "removed") and
                Date.Absolute(raid.day, raid.start) > now then
                items[#items + 1] = raid
            end
        end
    end
    table.sort(items, function(left, right)
        if left.reminder then return not right.reminder end
        if right.reminder then return false end
        if left.day ~= right.day then return left.day < right.day end
        if left.start ~= right.start then return left.start < right.start end
        return left.id < right.id
    end)
    return items
end

local function openItem(item)
    Notice.popup:Hide()
    if item.reminder then TTR.Window.Show("availability")
    else
        TTR.Window.ShowRaid(item)
    end
    Notice.Refresh()
end

local function buildPopup()
    local popup = W.Panel(UIParent, 325, 90, "panel", "card", "line")
    popup:SetPoint("TOPRIGHT", Notice.button, "BOTTOMRIGHT", 3, -6)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:Hide()
    Notice.popup = popup
    W.Caption(popup, "Calendar notifications", 11, 10, 13, "text", nil, "bold")
    W.At(W.IconButton(popup, 24, 21, "Close", function() popup:Hide() end, "Close notifications", "quiet"), popup, 291, 7)
    W.Line(popup, 11, 32, 303, 1, "line")
    popup.empty = W.Caption(popup, "No pending notifications.", 11, 42, 12, "muted")

    popup.rows = {}
    for index = 1, 6 do
        local button = W.At(W.Button(popup, 303, 38, "", function(self) openItem(self.item) end, false, "field"),
            popup, 11, 38 + (index - 1) * 43)
        button.fill, button.edge = "field", "line"
        W.Paint(button)
        local symbol = W.At(W.Panel(button, 23, 23, "shell", "field", "line"), button, 5, 7)
        button.symbol = W.Icon(symbol, "Calendar", 16, "accent")
        button.symbol:SetPoint("CENTER")
        W.At(button.label, button, 36, 5)
        W.At(W.Icon(button, "Right", 13, "accent"), button, 284, 11)
        button.caption = W.Caption(button, "", 36, 22, 10, "muted", 239)
        button.caption:SetMaxLines(1)
        button.caption:SetWordWrap(false)
        popup.rows[index] = button
    end
    popup.calendar = W.At(W.Button(popup, 304, 27, "Open calendar", function()
        popup:Hide()
        TTR.Window.Show("calendar")
    end), popup, 11, 38)
end

function Notice.Anchor()
    local minimap = MinimapCluster
    local button = Notice.button
    if not button or button.moving then return end
    button:ClearAllPoints()
    local position = TTR.character.noticePosition
    if position then
        button:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    elseif minimap and minimap.IndicatorFrame then
        local indicators = minimap.IndicatorFrame
        local mail = indicators.MailFrame
        local anchor = mail and mail:IsShown() and mail or indicators
        button:SetPoint("LEFT", anchor, "RIGHT", 4, 0)
        button:SetFrameLevel(indicators:GetFrameLevel() + 4)
    elseif Minimap then
        button:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -1, 1)
    else
        button:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -12, -112)
    end
end

function Notice.Create()
    local button = W.Button(UIParent, 30, 30, "", function(self)
        if self.moving or IsShiftKeyDown() then return end
        if Notice.popup:IsShown() then Notice.popup:Hide()
        else Notice.popup:Show() end
    end, false, "indicator")
    Notice.button = button
    button.fill, button.edge = "field", "accent"
    W.Paint(button)
    button:SetFrameStrata("HIGH")
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        if not IsShiftKeyDown() then return end
        self.moving = true
        Notice.popup:Hide()
        GameTooltip:Hide()
        self:StartMoving()
    end)
    button:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self:StopMovingOrSizing()
        self.moving = false
        local x, y = self:GetCenter()
        local middleX, middleY = UIParent:GetCenter()
        if x and y and middleX and middleY then
            TTR.character.noticePosition = { x = x - middleX, y = y - middleY }
        end
        Notice.Anchor()
    end)
    button.icon = W.Icon(button, "Calendar", 20, "accent")
    button.icon:SetPoint("CENTER")
    local indicators = MinimapCluster and MinimapCluster.IndicatorFrame
    if indicators and indicators.MailFrame then
        indicators.MailFrame:HookScript("OnShow", function() C_Timer.After(0, Notice.Anchor) end)
        indicators.MailFrame:HookScript("OnHide", function() C_Timer.After(0, Notice.Anchor) end)
    end

    local badge = W.Panel(button, 17, 16, "badge", "badge", "warning")
    badge:SetPoint("TOPRIGHT", 4, 4)
    badge:EnableMouse(false)
    badge.label = W.Text(badge, "", 10, "text")
    badge.label:SetPoint("CENTER")
    Notice.badge = badge

    button:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText("Calendar notifications")
        GameTooltip:AddLine((Notice.count or 0) .. " pending", 1, 1, 1)
        GameTooltip:AddLine("Hold Shift and drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
    Notice.Anchor()
    buildPopup()
    Notice.Refresh()
end

function Notice.Refresh()
    if not Notice.button then return end
    local items = pending()
    Notice.count = #items
    Notice.button.edge = #items > 0 and "accent" or "buttonEdge"
    Notice.button.icon:SetAlpha(#items > 0 and 1 or 0.72)
    W.Paint(Notice.button)
    Notice.badge:SetShown(#items > 0)
    Notice.badge.label:SetText(#items > 99 and "99+" or tostring(#items))
    Notice.popup.empty:SetShown(#items == 0)
    for index, row in ipairs(Notice.popup.rows) do
        local item = items[index]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            row.symbol:SetTexture(Theme.Media .. (item.reminder and "Clock.tga" or "Calendar.tga"))
            row.label:SetText(item.setup and "Finish availability setup" or item.reminder and "Update your availability" or
                "New raid proposal")
            row.caption:SetText(item.setup and "Choose at least one role and save your availability." or item.reminder and "Your availability reminder is due." or
                (TTR.Events.Label(item) .. " · " ..
                    Date.Key(TTR.TimeZone.Local(TTR.TimeZone.Current(), item.day * 1440 + item.start))))
        end
    end
    local height = #items == 0 and 65 or 38 + math.min(#items, #Notice.popup.rows) * 43
    local showCalendar = #items == 0 or #items > #Notice.popup.rows
    Notice.popup.calendar:SetShown(showCalendar)
    Notice.popup.calendar:ClearAllPoints()
    Notice.popup.calendar:SetPoint("TOPLEFT", 11, -height)
    Notice.popup:SetHeight(height + (showCalendar and 36 or 6))
end
