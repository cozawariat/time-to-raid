local _, TTR = ...
local Date, Theme, Zone = TTR.Date, TTR.Theme, TTR.TimeZone
local PlayerTooltip = {}
TTR.PlayerTooltip = PlayerTooltip

local hovered, expanded
local watcher = CreateFrame("Frame")
watcher:Hide()
local infinityIcon = "|T" .. Theme.Media .. "Infinity.tga:13:13:0:0|t"

function PlayerTooltip.TimeText(value)
    return (value:gsub("∞", infinityIcon))
end

local function showWeek(profile)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Weekly availability", Theme.RGB("heading"))
    if not profile or not profile.days then
        GameTooltip:AddLine("No availability submitted.", Theme.RGB("muted"))
        return
    end

    local zone, viewerZone = profile.zone or Zone.UTC, Zone.Current()
    local today = Zone.Today(zone)
    local monday = today - Date.Weekday(today) + 1
    for index, weekday in ipairs(Date.Weekdays) do
        local entry = profile.days[index]
        local level = entry and entry.level or 0
        local details = TTR.Likelihoods[level]
        if level > 0 then
            local day = monday + index - 1
            local localDay, clock = Zone.Local(viewerZone, Zone.Absolute(zone, day, entry.start))
            local time = PlayerTooltip.TimeText(Date.StartAndDuration(clock, entry.duration))
            if localDay < day then time = time .. " (prev.)" end
            if localDay > day then time = time .. " (next)" end
            details = details .. " · " .. time
        end
        local r, g, b = Theme.RGB(Theme.LikelihoodColors[level])
        GameTooltip:AddDoubleLine(weekday, details, 1, 1, 1, r, g, b)
    end
end

local function show(row)
    local member, details = row.tooltipPlayer(row)
    if not member then
        if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        watcher:Hide()
        return
    end

    local profiles = TTR.guildData and TTR.guildData.profiles
    local profile = profiles and profiles[member.id]
    local roles = details and details.roles or TTR.PlayerRoles.Selection(profile)
    expanded = IsShiftKeyDown()
    GameTooltip:SetOwner(row, row.playerTooltipAnchor)
    GameTooltip:SetText(member.name)
    GameTooltip:AddLine(TTR.RoleIcons.Label(roles), 1, 1, 1)
    if details and details.description then GameTooltip:AddLine(details.description, 1, 1, 1) end
    if details and details.time then GameTooltip:AddLine(PlayerTooltip.TimeText(details.time), 1, 1, 1) end
    if expanded then showWeek(profile)
    else GameTooltip:AddLine("Hold Shift for more details", Theme.RGB("muted")) end
    GameTooltip:Show()
    watcher:Show()
end

function PlayerTooltip.Refresh(row)
    if hovered == row and GameTooltip:IsOwned(row) and GameTooltip:IsShown() then show(row) end
end

function PlayerTooltip.Attach(row, lookup, anchor)
    row.tooltipPlayer, row.playerTooltipAnchor = lookup, anchor
    row:HookScript("OnEnter", function(self)
        hovered = self
        show(self)
    end)
    local function leave(self)
        if hovered == self then
            hovered = nil
            watcher:Hide()
        end
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    row:HookScript("OnLeave", leave)
    row:HookScript("OnHide", leave)
end

-- Modifier events can be suppressed while a picker search box has keyboard focus.
watcher:SetScript("OnUpdate", function(self)
    if not hovered or not GameTooltip:IsOwned(hovered) or not GameTooltip:IsShown() then
        self:Hide()
    elseif expanded ~= IsShiftKeyDown() then
        show(hovered)
    end
end)
