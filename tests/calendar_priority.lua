local R = dofile("tests/runtime.lua")
local leader = R.Member("Player-5-A", "Alma-Forever", "Guild Master", 0)
local support = R.Member("Player-5-B", "Bryn-Forever", "Member", 1)
local client, peer = R.Client(leader), R.Client(support)
local addon, env = client.namespace, client.env
local Date, Planner = addon.Date, addon.Planner
local day = Date.Today() + 1
local weekday = Date.Weekday(day)

local function week()
    local days = {}
    for index = 1, 7 do days[index] = { start = 1020, duration = 120, level = 0 } end
    return days
end

local damageDays, supportDays = week(), week()
damageDays[weekday] = { start = 1020, duration = 120, level = 4 }
damageDays[Date.Weekday(day + 1)] = { start = 1020, duration = 120, level = 4 }
supportDays[weekday] = { start = 1260, duration = 120, level = 3 }
assert(addon.Sync.SaveProfile(damageDays, {}, 3, { DAMAGER = true }, "UTC"))
assert(peer.namespace.Sync.SaveProfile(supportDays, {}, 3, { TANK = true, HEALER = true }, "UTC"))
R.Advance(3)

local function checkTooltip(control, expected)
    control:GetScript("OnEnter")(control)
    assert(env.GameTooltip:IsOwned(control) and env.GameTooltip:GetText():find(expected, 1, true))
    control:GetScript("OnLeave")(control)
    assert(not env.GameTooltip:IsShown())
end

local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent)
    if template == "WowStyle1DropdownTemplate" then
        frame.SetupMenu = function() end
        frame.OverrideText = frame.SetText
    elseif template == "UICheckButtonTemplate" then
        frame.SetChecked = function(self, checked) self.checked = checked end
    end
    return frame
end

addon.Window.Show("calendar")
local view = addon.Window.views.calendar
addon.Calendar.Open(view, day)
local filters = view.filters
local function cellFor(target)
    for _, cell in ipairs(view.cells) do if cell.day == target then return cell end end
end
local dayCell, nextCell = cellFor(day), cellFor(day + 1)
assert(view.best == 1020 and dayCell.fill == "heat4" and nextCell.fill == "heat4")
assert(not filters.clear:IsEnabled() and filters.clear.edge == "buttonEdge")
checkTooltip(filters.priority, "2 points")
checkTooltip(view.duration, "full slot")

filters.priority:Click()
assert(filters.priority.tick:IsShown() and filters.clear:IsEnabled() and filters.clear.edge == "accent")
assert(view.best == 1260 and dayCell.fill == "heat4" and nextCell.fill == "heat3")
assert(dayCell.count:GetText() == "1" and view.forecast.count:GetText() == "1")
dayCell:GetScript("OnEnter")(dayCell)
assert(env.GameTooltip.lines[1]:find("21:00 +2h", 1, true))
dayCell:GetScript("OnLeave")(dayCell)

addon.Theme.Select("WoW Native")
R.Advance()
checkTooltip(filters.priority, "2 points")
checkTooltip(view.duration.nativeVisual, "full slot")
assert(filters.priority.check.nativeVisual.checked and filters.clear.edge == "accent")
addon.Theme.Select("Graphite")
R.Advance()

filters.roleButtons.DAMAGER:Click()
assert(view.best == 1020)
filters.clear:Click()
assert(not filters.state.priority and not filters.priority.tick:IsShown() and not filters.clear:IsEnabled())
assert(view.best == 1020 and nextCell.fill == "heat4")

view.duration:Click()
for _, option in ipairs(view.duration.menu.children) do
    if option.label and option.label:GetText() == "3 h" then option:Click() end
end
assert(view.duration.value == 180 and filters.clear:IsEnabled() and filters.clear.edge == "accent")
filters.clear:Click()
assert(view.duration.value == 120 and not filters.clear:IsEnabled() and filters.clear.edge == "buttonEdge")

local overlapDays = week()
overlapDays[Date.Weekday(day - 1)] = { start = 1380, duration = 240, level = 2 }
overlapDays[weekday] = { start = 0, duration = 240, level = 3 }
local profile = { days = overlapDays, excluded = {}, updated = R.now, interval = 3, roles = { TANK = true, HEALER = true } }
local roster, profiles = { support = true }, { support = profile }
local result = Planner.Day(day, 120, roster, profiles, R.now, 60, "UTC", true)
assert(result.count == 1 and result.high == 1 and result.score == 5, "Overlapping windows apply the role bonus once")
profile.roles, profile.role = nil, "HEALER"
assert(Planner.Day(day, 120, roster, profiles, R.now, 60, "UTC", true).score == 5, "Legacy roles earn the same bonus")
assert(Planner.Day(day, 120, roster, profiles, R.now, 180, "UTC", true).score == 0, "A partial slot earns no bonus")

addon.Window.Show("settings")
local settings = addon.Window.views.settings
local heatmap = settings.heatmap
assert(heatmap.weights[3]:GetText() == "3" and heatmap.priority:GetText() == "2")
heatmap.weights[3]:SetText("8")
heatmap.priority:SetText("5")
settings.scheduledFirst:Click()
assert(heatmap.weights[3]:GetText() == "8", "Changing a display preference preserves the point edits")
heatmap.save:Click()
assert(addon.db.heatmapScoring.weights[3] == 8 and addon.db.heatmapScoring.priority == 5)
heatmap.weights[3]:SetText("-1")
heatmap.save:Click()
assert(addon.db.heatmapScoring.weights[3] == 8 and heatmap.notice:GetText():find("0 and 999", 1, true))
addon.Window.Show("calendar")
assert(view.best == 1260 and nextCell.fill == "heat1" and view.forecast.count:GetText() == "1")
checkTooltip(filters.priority, "5 points")
assert(Planner.Day(day, 120, roster, profiles, R.now, 60, "UTC", true).score == 13)

local restarted = R.Client(leader, { heatmapScoring = addon.db.heatmapScoring, showScheduledRaidsFirst = false }).namespace
assert(restarted.HeatmapScoring.Current().priority == 5 and restarted.db.showScheduledRaidsFirst == false)
addon.Window.Show("settings")
heatmap.restore:Click()
assert(heatmap.weights[3]:GetText() == "3" and heatmap.priority:GetText() == "2")
addon.Window.Show("calendar")
assert(view.best == 1020 and nextCell.fill == "heat4")
