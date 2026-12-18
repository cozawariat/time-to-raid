local _, TTR = ...
local W, Guild = TTR.W, TTR.Guild
local Settings = {}
TTR.Settings = Settings

local function rankList()
    local names, seen = {}, {}
    local function add(name, order)
        if order > 0 and type(name) == "string" and name ~= "" and not seen[name] then
            names[#names + 1] = { order = order, name = name }
            seen[name] = true
        end
    end
    if GuildControlGetNumRanks and GuildControlGetRankName then
        for index = 2, GuildControlGetNumRanks() or 0 do add(GuildControlGetRankName(index), index - 1) end
    end
    for order, name in pairs(Guild.ranks) do add(name, order) end
    table.sort(names, function(left, right) return left.order < right.order end)
    return names
end

function Settings.Refresh(view)
    local master = Guild.me and Guild.me.order == 0
    local policy = TTR.guildData and TTR.guildData.policy
    if view.guildKey ~= Guild.key or view.draft == nil then
        view.guildKey, view.draft = Guild.key, {}
        if policy then
            for name in pairs(policy.ranks) do view.draft[name] = true end
        end
    end
    view.theme:SetValue(TTR.Theme.CurrentName())

    local ranks = rankList()
    for index, slot in ipairs(view.ranks) do
        local rank = ranks[index]
        slot:SetShown(master and rank ~= nil or false)
        slot.rank = rank and rank.name
        if slot.rank then
            slot.label:SetText((slot.rank:gsub("|", "||")))
            slot.check.fill = view.draft[slot.rank] and "accent" or "field"
            slot.check.edge = view.draft[slot.rank] and "accent" or "fieldEdge"
            slot.check.checked = view.draft[slot.rank] == true
            W.Paint(slot.check)
            slot.tick:SetShown(slot.check.checked and not slot.check.nativePainted)
        end
    end
    view.save:SetShown(master == true)
    view.notice:SetShown(master == true)
    local status
    if not Guild.me then status = "Join a guild to use guild scheduling and sync."
    elseif master then status = "Select the ranks allowed to propose and schedule raids. The Guild Master always has access."
    else status = "Your Guild Master manages which ranks can propose and schedule raids." end
    view.permissions:SetText(status)
    local rows = master and math.ceil(math.min(#ranks, #view.ranks) / 3) or 0
    local footerY = 207 + rows * 39 + (master and 44 or 6)
    W.At(view.save, view, view.right - 146, 206 + rows * 39)
    W.At(view.notice, view, 22, 216 + rows * 39)
    W.At(view.divider, view, 22, footerY)
    view.divider:SetShown(Guild.me ~= nil)
    W.At(view.syncHint, view, 22, footerY + 13)
    view.syncHint:SetShown(Guild.me ~= nil)
    view.syncHint:SetText(TTR.Sync.available and "Guild data syncs automatically." or "Guild addon messages are unavailable.")
end

function Settings.Create(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    view.right = parent:GetWidth() - 22
    local width = view.right - 22
    W.Caption(view, "Settings", 22, 18, 28, "heading", width, "display")
    local themeCard = W.At(W.Panel(view, width, 58, "panel", "card"), view, 22, 71)
    W.Caption(themeCard, "Theme", 13, 19, 14, "text", nil, "semibold")
    local themes = {}
    for _, name in ipairs(TTR.Theme.Names) do themes[#themes + 1] = { name, name } end
    view.theme = W.At(W.Select(themeCard, 160, themes, TTR.Theme.CurrentName(), TTR.Theme.Select, 32), themeCard, width - 174, 13)

    W.Caption(view, "Guild permissions", 22, 148, 17, "text", nil, "semibold")
    view.permissions = W.Status(view, 22, 174, width)
    view.ranks = {}
    local slotWidth = math.floor((width - 22) / 3)
    for index = 1, 10 do
        local column, row = (index - 1) % 3, math.floor((index - 1) / 3)
        local slot = W.At(W.Button(view, slotWidth, 34, "", function(self)
            if not self.rank then return end
            view.draft[self.rank] = not view.draft[self.rank] or nil
            Settings.Refresh(view)
        end, false, "button", nil, false), view, 22 + column * (slotWidth + 11), 201 + row * 39)
        slot.fill, slot.edge = "card", "line"
        slot.label:ClearAllPoints()
        slot.label:SetPoint("LEFT", slot, "LEFT", 34, 0)
        slot.check = W.At(W.Panel(slot, 16, 16, "field", "check", "fieldEdge"), slot, 10, 9)
        slot.check.nativeKind = "checkbox"
        slot.tick = W.Icon(slot.check, "Check", 13, "accentText")
        slot.tick:SetPoint("CENTER")
        view.ranks[index] = slot
    end
    view.save = W.At(W.Button(view, 146, 32, "Save permissions", function()
        local selected = {}
        for _, name in ipairs(rankList()) do
            if view.draft[name.name] then selected[name.name] = true end
        end
        if TTR.Sync.SavePolicy(selected) then view.notice:SetText("Guild permissions saved.") end
    end, true), view, view.right - 146, 335)

    view.divider = W.Line(view, 22, 388, width, 1, "line")
    view.syncHint = W.Status(view, 22, 401, width)
    view.notice = W.Status(view, 22, 345, width - 162)
    return view
end
