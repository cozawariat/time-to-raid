local _, TTR = ...
local Sidebar, Panel, Events = TTR.CalendarSidebar, TTR.EventPanel, TTR.Events
local Availability = TTR.Availability
local Essential = {}
TTR.Essential = Essential

local function upcoming(data, now)
    local list = {}
    if data then
        for _, raid in pairs(data.raids) do
            if TTR.Instances.IsRaid(raid) and TTR.Date.Absolute(raid.day, raid.start) > now then
                list[#list + 1] = raid
            end
        end
        table.sort(list, Events.Chronological)
    end
    return list
end

function Essential.Refresh(view)
    if view.sidebarTab == "availability" then
        view.emptyEvents:Hide()
        Availability.Open(view.weekly)
        return
    end
    local now, data = TTR.Now(), TTR.guildData
    local list = upcoming(data, now)
    local index = 1
    for position, raid in ipairs(list) do
        if raid.id == view.selectedRaid then
            index = position
            break
        end
    end
    local raid = list[index]
    view.currentList, view.currentIndex = list, index
    view.selectedRaid = raid and raid.id
    view.emptyEvents:SetShown(not raid)
    Panel.MarkSeen(raid, now)
    local event = raid and Panel.Summary(raid, data.replies[raid.id])
    Panel.Refresh(view.invite, event, index, #list, data and data.profiles or {})
end

function Essential.Open(view, tab, raidID)
    view.selectedRaid = raidID or view.selectedRaid
    Sidebar.Select(view, tab)
    Essential.Refresh(view)
end

function Essential.Create(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    Sidebar.Create(view, Sidebar.Width, parent:GetHeight(), function(offset)
        local list = view.currentList
        if not list or #list < 2 then return end
        local index = (view.currentIndex - 1 + offset) % #list + 1
        Essential.Open(view, "events", list[index].id)
    end, function(tab)
        Essential.Open(view, tab)
    end, true)
    return view
end
