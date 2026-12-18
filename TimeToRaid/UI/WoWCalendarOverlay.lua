local _, TTR = ...
local W, Date, Model = TTR.W, TTR.Date, TTR.GameCalendar
local Zone, Instances = TTR.TimeZone, TTR.Instances
local Overlay = { badges = {} }
TTR.WoWCalendarOverlay = Overlay

local function closeTooltip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function label(entry)
    return Date.Clock(entry.minute) .. " · " .. entry.raid.name
end

local function details(raid)
    local going = 0
    for member, reply in pairs(TTR.guildData.replies[raid.id] or {}) do
        if reply.answer == "yes" and TTR.Guild.raidMembers[member] then going = going + 1 end
    end
    local result = string.format("%dh", raid.duration / 60)
    local size = Instances.PlayerLimit(raid)
    if size then result = result .. " · " .. size .. " players" end
    return result .. " · " .. going .. " going"
end

local function showTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText("Scheduled Time to Raid events")
    if button.localTime then GameTooltip:AddLine("Times use your Time to Raid time zone.", 0.8, 0.8, 0.8) end
    for index = 1, math.min(10, #button.entries) do
        local entry = button.entries[index]
        GameTooltip:AddLine(label(entry), 1, 1, 1)
        GameTooltip:AddLine(details(entry.raid), 0.8, 0.8, 0.8)
    end
    if #button.entries > 10 then GameTooltip:AddLine("+" .. (#button.entries - 10) .. " more", 0.8, 0.8, 0.8) end
    GameTooltip:Show()
end

local function setBadgeName(font, name)
    font:SetText(name)
    if not font.GetUnboundedStringWidth then return end
    while #name > 0 and font:GetUnboundedStringWidth() > font:GetWidth() do
        -- Remove one UTF-8 character without cutting through its bytes.
        name = name:match("^(.*)[%z\1-\127\194-\244][\128-\191]*$") or ""
        font:SetText(name .. "…")
    end
end

local function displayTime(raid, offset, zone)
    if offset then return Model.ServerDay(raid, offset) end
    return Zone.Local(zone, raid.day * 1440 + raid.start)
end

local function openRaid(entry)
    if not entry then return end
    local raid = TTR.guildData and TTR.guildData.raids[entry.raid.id]
    if not Model.IsScheduled(raid) then return end
    Calendar_Hide()
    TTR.Window.ShowRaid(raid)
end

local function createBadge(dayButton)
    local button = W.Button(dayButton, 82, 16, "", function(self)
        closeTooltip(self)
        if #self.entries == 1 or not (MenuUtil and MenuUtil.CreateContextMenu) then
            openRaid(self.entries[1])
        else
            MenuUtil.CreateContextMenu(self, function(_, menu)
                menu:CreateTitle("Time to Raid")
                for _, entry in ipairs(self.entries) do menu:CreateButton(label(entry), openRaid, entry) end
            end)
        end
    end, false, "flat", 10)
    button:SetPoint("BOTTOMLEFT", dayButton, "BOTTOMLEFT", 4, 3)
    button:SetFrameLevel(dayButton:GetFrameLevel() + 8)
    button.fill, button.edge, button.hoverEdge = "shell", "scheduled", "accent"
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", button, "LEFT", 4, 0)
    button.label:SetMaxLines(1)
    button.label:SetWordWrap(false)
    button.extra = W.Text(button, "", 9, "scheduled", 22, "semibold")
    button.extra:SetPoint("RIGHT", button, "RIGHT", -4, 0)
    button.extra:SetJustifyH("RIGHT")
    W.Paint(button)
    button:HookScript("OnEnter", showTooltip)
    button:HookScript("OnLeave", closeTooltip)
    button:HookScript("OnHide", closeTooltip)
    return button
end

local function groupedRaids(offset, visible, canReadNative)
    local byDay = {}
    local data = TTR.guildData
    local nativeDays = {}
    local zone = Zone.Current()
    for _, raid in pairs(data and data.raids or {}) do
        if Model.IsScheduled(raid) then
            local day, minute = displayTime(raid, offset, zone)
            if visible[day] then
                local link = canReadNative and Model.Link(raid.id)
                local duplicate = false
                if link and link.day == day then
                    if not nativeDays[day] then nativeDays[day] = Model.DayEvents(day) or {} end
                    for _, event in ipairs(nativeDays[day]) do
                        if event.id == link.nativeID and event.minute == minute then duplicate = true; break end
                    end
                end
                if not duplicate then
                    local entries = byDay[day] or {}
                    entries[#entries + 1] = { raid = raid, minute = minute }
                    byDay[day] = entries
                end
            end
        end
    end
    for _, entries in pairs(byDay) do
        table.sort(entries, function(a, b)
            if a.minute ~= b.minute then return a.minute < b.minute end
            return a.raid.id < b.raid.id
        end)
    end
    return byDay
end

function Overlay.Refresh()
    if not Overlay.toggle or not CalendarFrame:IsShown() then return end
    local enabled = TTR.db.showTTRCalendarRaids ~= false
    Overlay.toggle.check:SetShown(enabled)
    local offset = enabled and Model.ServerOffset()
    local dates, visible, months = {}, {}, {}
    if enabled then
        for index = 1, 42 do
            local button = _G["CalendarDayButton" .. index]
            if button and Model.Readable(button.monthOffset) and Model.Readable(button.day) and button.monthOffset and button.day then
                local key = button.monthOffset
                if months[key] == nil then
                    local info = C_Calendar.GetMonthInfo(key)
                    months[key] = Model.Readable(info) and info or false
                end
                local info = months[key]
                if info and Model.Readable(info.year) and Model.Readable(info.month) then
                    local day = Date.Day(info.year, info.month, button.day)
                    if day then dates[index], visible[day] = day, true end
                end
            end
        end
    end
    local canReadNative = offset and not Model.WritesDisabled() and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent
    local entriesByDay = enabled and groupedRaids(offset, visible, canReadNative) or {}
    for index = 1, 42 do
        local entries = entriesByDay[dates[index]]
        local badge = Overlay.badges[index]
        if entries then
            badge = badge or createBadge(_G["CalendarDayButton" .. index])
            Overlay.badges[index] = badge
            badge.entries = entries
            badge.localTime = offset == nil
            badge.extra:SetShown(#entries > 1)
            badge.extra:SetText(#entries > 1 and ("+" .. (#entries - 1)) or "")
            badge.label:SetWidth(#entries > 1 and 52 or 74)
            setBadgeName(badge.label, entries[1].raid.name)
            if GameTooltip:IsOwned(badge) then showTooltip(badge) end
        end
        if badge then badge:SetShown(entries ~= nil) end
    end
end

local function attach()
    if Overlay.toggle or not (CalendarFrame and CalendarFrame_Update and C_Calendar and C_Calendar.GetMonthInfo) then return end
    local toggle = W.At(W.Button(CalendarFrame, 133, 24, "Show TTR raids", function()
        TTR.db.showTTRCalendarRaids = TTR.db.showTTRCalendarRaids == false
        Overlay.Refresh()
    end, false, "quiet", 11), CalendarFrame, 16, 16)
    toggle.label:ClearAllPoints()
    toggle.label:SetPoint("LEFT", toggle, "LEFT", 28, 0)
    local square = W.At(W.Panel(toggle, 15, 15, "field", "flat", "buttonEdge"), toggle, 7, 4)
    square:EnableMouse(false)
    toggle.check = W.Icon(square, "Check", 11, "success")
    toggle.check:SetPoint("CENTER")
    W.Tooltip(toggle, "Show scheduled Time to Raid events on the WoW Calendar.")
    Overlay.toggle = toggle
    CalendarFrame:HookScript("OnShow", Overlay.Refresh)
    hooksecurefunc("CalendarFrame_Update", Overlay.Refresh)
    Overlay.Refresh()
end

function Overlay.Start()
    if CalendarFrame then return attach() end
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("ADDON_LOADED")
    listener:SetScript("OnEvent", function(self, _, name)
        if name == "Blizzard_Calendar" then
            self:UnregisterEvent("ADDON_LOADED")
            attach()
        end
    end)
end

function Overlay.Open()
    if ToggleCalendar and (not CalendarFrame or not CalendarFrame:IsShown()) then ToggleCalendar() end
    attach()
    if not Overlay.toggle or not CalendarFrame:IsShown() then
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Time to Raid: WoW Calendar could not open.") end
        return
    end
    Overlay.Refresh()
    if TTR.Window.frame then TTR.Window.frame:Hide() end
end
