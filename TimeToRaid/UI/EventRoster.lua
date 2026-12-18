local _, TTR = ...
local EventRoster = {}
TTR.EventRoster = EventRoster
local W, RoleIcons, Composition = TTR.W, TTR.RoleIcons, TTR.RaidComposition

function EventRoster.Create(parent, x, y)
    local strip = W.At(CreateFrame("Frame", nil, parent), parent, x, y)
    strip:SetSize(135, 23)
    strip:EnableMouse(true)
    strip.counts = {}
    for index, role in ipairs(RoleIcons.Order) do
        local column = (index - 1) * 34
        W.At(RoleIcons.Create(strip, role, 14), strip, column, 4)
        strip.counts[role] = W.Caption(strip, "0", column + 16, 5, 11, "text", 18, "semibold")
    end
    strip.composition = W.At(W.Panel(strip, 30, 20, "field", "flat", "line"), strip, 105, 1)
    strip.composition:EnableMouse(false)
    strip.size = W.Caption(strip.composition, "10", 3, 3, 10, "muted", 17, "semibold")
    strip.check = W.At(W.Icon(strip.composition, "Check", 10, "success"), strip.composition, 17, 5)
    strip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Roles among confirmed players")
        for _, role in ipairs(RoleIcons.Order) do
            GameTooltip:AddDoubleLine(TTR.RoleNames[role], self.counts[role]:GetText(), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine("Players can declare several roles.", 0.8, 0.8, 0.8)
        if self.ready ~= nil then
            GameTooltip:AddLine(self.ready and "10-player roster ready" or "10-player roster incomplete", 1, 1, 1)
            GameTooltip:AddLine("2 tanks, 2 healers and 6 DPS. One role per player.", 0.8, 0.8, 0.8)
        end
        GameTooltip:Show()
    end)
    local function hideTooltip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
    strip:SetScript("OnLeave", hideTooltip)
    strip:SetScript("OnHide", hideTooltip)
    return strip
end

function EventRoster.Update(strip, players, playerLimit)
    local counts, ready = Composition.Summarize(players, playerLimit)
    strip.ready = ready
    for role, label in pairs(strip.counts) do label:SetText(tostring(counts[role])) end
    strip.composition:SetShown(ready ~= nil)
    strip.check:SetShown(ready == true)
    strip.composition.edge = ready and "success" or "line"
    W.Paint(strip.composition)
    W.Color(strip.size, ready and "success" or "muted")
end
