local _, TTR = ...
local W, Guild, Sync = TTR.W, TTR.Guild, TTR.Sync
local ClassIcons, Versions = TTR.ClassIcons, TTR.AddonVersions
local Roster = {}
TTR.AvailabilityRoster = Roster

local height, rowHeight, rowCount = 362, 24, 11
local playerX, addonX, availabilityX = 14, 218, 326
local classSize, nameGap = 18, 7
local updateDays = 7

local function addonStatus(member, profile)
    local seen = Sync.peers[member.id]
    local version = Versions.ForMember(member.id)
    if member.id == TTR.playerID or (member.online and seen) then return version or "Detected", "success" end
    if version or seen or profile then return version or "Seen before", "muted" end
    return "Not detected", "muted"
end

local function rowTooltip(row)
    if not row.member then return end
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    GameTooltip:SetText(row.member.name)
    local version = Versions.ForMember(row.member.id)
    if version then GameTooltip:AddLine("Last reported addon version " .. version) end
    if row.updated then
        local zone = TTR.TimeZone
        local day, minute = zone.Local(zone.Current(), math.floor(row.updated / 60))
        GameTooltip:AddLine("Weekly schedule saved " .. TTR.Date.Key(day) .. " at " .. TTR.Date.Clock(minute))
    end
    GameTooltip:Show()
end

local function hideTooltip(row)
    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function showRows(panel)
    local total = #panel.members
    local last = math.max(1, total - #panel.rows + 1)
    panel.offset = math.max(1, math.min(panel.offset, last))
    panel.previous:SetShown(last > 1)
    panel.next:SetShown(last > 1)
    panel.previous:SetEnabled(panel.offset > 1)
    panel.next:SetEnabled(panel.offset < last)
    panel.range:SetShown(last > 1)
    if last > 1 then
        panel.range:SetText(string.format("%d–%d of %d", panel.offset, math.min(panel.offset + #panel.rows - 1, total), total))
    end
    panel.empty:SetShown(total == 0)

    local now = TTR.Now()
    local profiles = TTR.guildData.profiles
    for index, row in ipairs(panel.rows) do
        local member = panel.members[panel.offset + index - 1]
        row.member = member
        row:SetShown(member ~= nil)
        if member then
            local profile = profiles[member.id]
            local addon, color = addonStatus(member, profile)
            local updated = profile and tonumber(profile.updated)
            local outdated = updated and now - updated >= updateDays * TTR.DaySeconds
            row.updated = updated
            local class = member.class
            ClassIcons.SetClass(row.icon, class)
            row.name:SetText(member.name)
            W.Color(row.name, class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] or "text")
            row.addon:SetText(addon)
            W.Color(row.addon, color)
            row.availability:SetText(updated and (outdated and "Outdated" or "Current") or "No data")
            W.Color(row.availability, updated and (outdated and "warning" or "success") or "muted")
            if GameTooltip:IsOwned(row) then rowTooltip(row) end
        end
    end
end

function Roster.Create(parent, width)
    local panel = W.Panel(parent, width, height, "sidebar", "card", "cardEdge")
    panel.rows, panel.members, panel.offset = {}, {}, 1
    W.Caption(panel, "Guild roster", 14, 12, 17, "heading", nil, "bold")
    W.Line(panel, 1, 38, width - 2, 22, "tableHead", "BACKGROUND")
    W.Caption(panel, "Player", playerX, 43, 11, "muted", nil, "semibold")
    W.Caption(panel, "Addon", addonX, 43, 11, "muted", nil, "semibold")
    W.Caption(panel, "Availability", availabilityX, 43, 11, "muted", nil, "semibold")
    W.Caption(panel, "Outdated after " .. updateDays .. " days", 14, height - 19, 11, "muted")
    panel.range = W.Caption(panel, "", width - 128, height - 19, 11, "muted", 114)
    panel.range:SetJustifyH("RIGHT")
    panel.empty = W.Caption(panel, "No guild members found.", 14, 68, 12, "muted")

    local function step(amount)
        if not Guild.CanSchedule(Guild.me) then return end
        panel.offset = panel.offset + amount
        showRows(panel)
    end
    local function wheel(_, delta) step(-delta) end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", wheel)
    panel.previous = W.At(W.IconButton(panel, 24, 22, "Up", function() step(-rowCount) end, "Previous guild members"),
        panel, width - 65, 8)
    panel.next = W.At(W.IconButton(panel, 24, 22, "Down", function() step(rowCount) end, "Next guild members"),
        panel, width - 36, 8)

    for index = 1, rowCount do
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(width - 2, rowHeight)
        W.At(row, panel, 1, 60 + (index - 1) * rowHeight)
        if index % 2 == 0 then W.Line(row, 0, 0, width - 2, rowHeight, "tableBand", "BACKGROUND") end
        row.icon = ClassIcons.Create(row, classSize)
        row.icon:SetPoint("LEFT", row, "LEFT", playerX - 1, 0)
        local nameX = playerX + classSize + nameGap
        row.name = W.Caption(row, "", nameX - 1, 5, 12, "text", addonX - nameX - 10, "semibold")
        row.name:SetMaxLines(1)
        row.name:SetWordWrap(false)
        row.addon = W.Caption(row, "", addonX - 1, 5, 11, "muted", availabilityX - addonX - 10)
        row.addon:SetWordWrap(false)
        row.availability = W.Caption(row, "", availabilityX - 1, 5, 11, "muted")
        row:EnableMouse(true)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", wheel)
        row:SetScript("OnEnter", rowTooltip)
        row:SetScript("OnLeave", hideTooltip)
        row:SetScript("OnHide", hideTooltip)
        panel.rows[index] = row
    end
    return panel
end

function Roster.Refresh(panel)
    if panel.guildKey ~= Guild.key then panel.guildKey, panel.offset = Guild.key, 1 end
    local members = {}
    for _, member in pairs(Guild.members) do members[#members + 1] = member end
    table.sort(members, function(left, right) return left.name < right.name end)
    panel.members = members
    showRows(panel)
end
