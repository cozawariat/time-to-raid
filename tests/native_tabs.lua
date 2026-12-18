local R = dofile("tests/runtime.lua")
local master = R.Member("Player-4-A", "Alma-Forever", "Guild Master", 0)
local client = R.Client(master)
local addon, env = client.namespace, client.env
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent)
    if parent then frame:SetFrameLevel(parent:GetFrameLevel() + 1) end
    if template == "PanelTopTabButtonTemplate" then
        frame.Middle, frame.MiddleActive, frame.MiddleHighlight = frame:CreateTexture(), frame:CreateTexture(), frame:CreateTexture()
        frame.TabTextures = { frame.Middle, frame.MiddleActive, frame.MiddleHighlight }
        for _, piece in ipairs(frame.TabTextures) do piece.SetHorizTile = function() end end
    end
    return frame
end
env.PanelTemplates_SelectTab = function(tab) tab.selected = true end
env.PanelTemplates_DeselectTab = function(tab) tab.selected = false end
env.PanelTemplates_SetDisabledTabState = env.PanelTemplates_DeselectTab

local week = {}
for index = 1, 7 do week[index] = { start = 1260, duration = 180, level = 4 } end
assert(addon.Sync.SaveProfile(week, {}, 3, { TANK = true }, "UTC"))
local raid = assert(addon.Sync.Propose("The Barrow Deeps", addon.Date.Today() + 1, 1260, 180))
addon.Theme.Select("WoW Native")
addon.Window.ShowRaid(raid)
local tabs = addon.Window.tabs
local sidebarTabs = addon.Window.views.calendar.sidebarTabs
assert(sidebarTabs.events:IsShown())
local daily = addon.Window.views.calendar.forecast.availability
local weekly = addon.Window.views.availability.rows[1]
local raids = addon.Window.views.raids
local controls = { weekly.start, daily.start, raids.date, raids.start, addon.Window.views.calendar.invite.manage }
for _, control in ipairs(controls) do
    local visual = control.nativeVisual
    assert(control.nativePainted and visual:IsShown(), "The native control draws its background")
    assert(visual:GetFrameLevel() == control:GetFrameLevel() and visual:GetFrameLevel() > control.parent:GetFrameLevel(),
        "The native background draws above the row or banner")
end
weekly.start:SetEnabled(false)
assert(weekly.start.nativeVisual:IsShown(), "Disabling the time picker keeps its background")

local function checkRoundChoices()
    for _, group in ipairs({ daily.likelihood, daily.duration, weekly.likelihood, weekly.duration }) do
        local button = group.buttons[1]
        assert(button:GetWidth() == button:GetHeight() and button.radiusOverride * 2 == button:GetWidth())
        assert(not button.nativePainted, "Both themes use the circular choice geometry")
    end
end
checkRoundChoices()

local function checkSelectedPair(selected, unselected)
    assert(selected.nativeVisual.selected and not unselected.nativeVisual.selected)
    local selectedPoint, unselectedPoint = selected.label.anchor, unselected.label.anchor
    assert(selectedPoint[1] == "CENTER" and selectedPoint[2] == selected.nativeVisual and selectedPoint[3] == "BOTTOM")
    assert(unselectedPoint[1] == "CENTER" and unselectedPoint[2] == unselected.nativeVisual and unselectedPoint[3] == "BOTTOM")
    assert(selectedPoint[5] < 20 and unselectedPoint[5] < selectedPoint[5],
        "Both labels move down, with the selected label higher within the taller artwork")
end

checkSelectedPair(tabs.calendar, tabs.availability)
checkSelectedPair(sidebarTabs.events, sidebarTabs.availability)
sidebarTabs.availability:Click()
checkSelectedPair(sidebarTabs.availability, sidebarTabs.events)
tabs.availability:Click()
checkSelectedPair(tabs.availability, tabs.calendar)

addon.Theme.Select("Graphite")
checkRoundChoices()
for _, control in ipairs(controls) do
    assert(not control.nativeVisual:IsShown() and control.surface[1]:IsShown(), "Graphite restores its own background")
end
assert(tabs.availability.label.anchor[2] == tabs.availability and tabs.availability.label.anchor[5] == nil)
assert(sidebarTabs.availability.label.anchor[2] == sidebarTabs.availability and sidebarTabs.availability.label.anchor[5] == nil)
