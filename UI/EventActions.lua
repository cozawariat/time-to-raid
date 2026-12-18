local _, TTR = ...
local W, Sync, Events, Publisher = TTR.W, TTR.Sync, TTR.Events, TTR.CalendarPublisher
local EventActions = { messages = {} }
TTR.EventActions = EventActions

local function getRaid(id)
    return TTR.guildData and TTR.guildData.raids[id]
end

local function createConfirmation()
    local box = W.Panel(TTR.Window.frame, 384, 164, "panel", "card", "cardEdge")
    box:SetPoint("CENTER")
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:EnableMouse(true)
    box:Hide()
    W.Caption(box, "Delete event?", 15, 13, 17, "heading", nil, "bold")
    box.name = W.Caption(box, "", 15, 42, 13, "text", 354, "semibold")
    box.name:SetWordWrap(false)
    W.Caption(box, "The event and its sign-ups will be removed for the guild.", 15, 66, 12, "muted", 352)
    box.status = W.Status(box, 15, 88, 352)
    W.At(W.Button(box, 82, 29, "Cancel", W.CloseMenu, false, "quiet"), box, 164, 122)
    box.confirm = W.At(W.Button(box, 113, 29, "Delete event", function()
        local id = box.raidID
        local raid = getRaid(id)
        local expected = box.expected
        if not Events.CanManage(raid) or not Events.Matches(raid, expected) then
            box.status:SetText("The event has changed. Reopen this confirmation before deleting it.")
            return
        end
        Publisher.Remove(raid, function()
            local current = getRaid(id)
            if Events.Matches(current, expected) and Sync.DeleteRaid(id) and box.raidID == id and W.openMenu == box then
                W.CloseMenu()
            end
        end)
    end), box, 256, 122)
    box.confirm.fill, box.confirm.edge = "badge", "warning"
    W.Paint(box.confirm)
    return box
end

function EventActions.Refresh()
    local box = EventActions.confirmation
    if box and box:IsShown() then
        local current = getRaid(box.raidID)
        local valid = Events.CanManage(current) and Events.Matches(current, box.expected)
        box.confirm:SetEnabled(valid == true)
        box.status:SetText(valid and (Publisher.messages[box.raidID] or "") or
            "The event has changed. Reopen this confirmation before deleting it.")
    end
end

function EventActions.ConfirmDelete(id)
    local raid = getRaid(id)
    if not Events.CanManage(raid) then return end
    W.CloseMenu()
    local box = EventActions.confirmation
    if not box then
        box = createConfirmation()
        EventActions.confirmation = box
    end
    box.raidID = id
    box.expected = Events.Version(raid)
    box.name:SetText(raid.name)
    W.openMenu = box
    box:Show()
    EventActions.Refresh()
end

local function changeStatus(id, expected)
    local raid = getRaid(id)
    if not Events.CanManage(raid) or not Events.Matches(raid, expected) then
        EventActions.messages[id] = "The event has changed. Reopen Manage to review it."
        TTR.Changed()
        return
    end
    EventActions.messages[id] = nil
    if raid.status == "scheduled" then
        Publisher.Remove(raid, function()
            local current = getRaid(id)
            if Events.Matches(current, expected) then Sync.Unschedule(id) end
        end)
    elseif Sync.Schedule(id) then
        Publisher.Publish(getRaid(id))
    end
end

function EventActions.Open(owner, id)
    local raid = getRaid(id)
    if not Events.CanManage(raid) then return end
    local alreadyOpen = owner.menu and W.openMenu == owner.menu
    W.CloseMenu()
    if alreadyOpen then return end
    if not owner.menu then
        local menu = W.Panel(owner, 173, 95, "panel", "card", "cardEdge")
        menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:EnableMouse(true)
        menu.statusChange = W.At(W.Button(menu, 161, 26, "", function()
            W.CloseMenu()
            changeStatus(menu.raidID, menu.expected)
        end), menu, 6, 6)
        menu.syncCalendar = W.At(W.Button(menu, 161, 26, "Sync WoW Calendar", function()
            W.CloseMenu()
            Publisher.Publish(getRaid(menu.raidID), true)
        end), menu, 6, 34)
        menu.edit = W.At(W.Button(menu, 161, 26, "Edit event", function()
            W.CloseMenu()
            TTR.Window.EditRaid(getRaid(menu.raidID))
        end), menu, 6, 34)
        menu.delete = W.At(W.Button(menu, 161, 26, "Delete event", function()
            EventActions.ConfirmDelete(menu.raidID)
        end), menu, 6, 62)
        W.Color(menu.delete.label, "chipText")
        owner.menu = menu
    end
    local menu = owner.menu
    menu.raidID = id
    menu.expected = Events.Version(raid)
    EventActions.messages[id] = nil
    local statusOpen = Events.IsOpen(raid)
    local isScheduled = raid.status == "scheduled"
    local link = TTR.GameCalendar.Link(id)
    local attempts = TTR.guildData.calendarAttempts
    local verifyPending = not link and attempts ~= nil and attempts[id] ~= nil
    local canSync = Publisher.Available() and (verifyPending or statusOpen and isScheduled and link ~= nil)
    menu.statusChange.label:SetText(isScheduled and "Return to proposal" or "Schedule event")
    menu.statusChange:SetShown(statusOpen)
    menu.syncCalendar:SetShown(canSync)
    local editTop = 6 + (statusOpen and 28 or 0) + (canSync and 28 or 0)
    W.At(menu.edit, menu, 6, editTop)
    W.At(menu.delete, menu, 6, editTop + 28)
    menu:SetHeight(editTop + 61)
    W.openMenu = menu
    menu:Show()
end
