local R = dofile("tests/runtime.lua")
local organizer = R.Member("Player-6-A", "Alma-Forever", "Guild Master", 0)
local client = R.Client(organizer)
local addon, env = client.namespace, client.env
local Date, Sync = addon.Date, addon.Sync
local day = Date.Today() + 1
local week = {}
for index = 1, 7 do week[index] = { start = 1260, duration = 180, level = 4 } end
assert(Sync.SaveProfile(week, { [day + 2] = true }, 3, { TANK = true }, "UTC"))

local past = assert(Sync.Propose("The Barrow Deeps", day, 600, 120))
local first = assert(Sync.Propose("Hyjal Summit", day, 900, 120))
local second = assert(Sync.Propose("Onyxia's Lair", day, 960, 120))
local last = assert(Sync.Propose("The Barrow Deeps", day, 1080, 120))
assert(Sync.Schedule(second.id))
R.now = Date.Absolute(day, 720)

local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent)
    frame.template = template
    return frame
end
local legendCaption
local makeText = addon.W.Text
addon.W.Text = function(parent, caption, ...)
    local region = makeText(parent, caption, ...)
    if caption == "Overridden availability" then legendCaption = region end
    return region
end
addon.Theme.Select("WoW Native")
addon.Window.Show("calendar")
local view = addon.Window.views.calendar
local invite = view.invite
local carousel = invite.carousel
assert(legendCaption.parent == view.legend)
assert(invite.manage.nativeVisual.template == "UIPanelButtonTemplate")
assert(invite.manage.nativeVisual.template == view.propose.nativeVisual.template, "Manage uses the same native button as New event")

local function cellFor(target)
    for _, cell in ipairs(view.cells) do if cell.day == target then return cell end end
end
local cell = cellFor(day)
assert(#cell.indicators == 2 and cell.more:IsShown() and cell.more.label:GetText() == "+")
assert(addon.db.showScheduledRaidsFirst == nil and cell.indicators[1].event == second and cell.indicators[2].event == first,
    "Scheduled raids are shown first by default, even with an earlier proposal")
addon.Window.Show("settings")
local toggle = addon.Window.views.settings.scheduledFirst
assert(toggle.check.checked)
toggle:Click()
assert(addon.db.showScheduledRaidsFirst == false and not toggle.check.checked)
addon.Window.Show("calendar")
assert(cell.indicators[1].event == first and cell.indicators[1].edge == "proposed")
assert(cell.indicators[2].event == second and cell.indicators[2].edge == "scheduled")
assert(cell.more.anchor[1] == "BOTTOMLEFT" and cell.more.anchor[5] == cell.indicators[1].anchor[5])

view.sidebarTabs.availability:Click()
cell.more:Click()
assert(view.sidebarTab == "events" and view.selectedRaid == first.id and #view.currentList == 4)
assert(carousel:IsShown() and carousel.dots[2].tint == "accent" and not carousel.dots[5]:IsShown())
assert(-carousel.anchor[5] >= invite.header:GetHeight() and invite.people.anchor[2] == carousel)
carousel.next:Click()
assert(view.selectedRaid == second.id and carousel.dots[3].tint == "accent" and carousel.dots[2].tint == "muted")
assert(invite.header.edge == "scheduled")
carousel.next:Click()
assert(view.selectedRaid == last.id)
carousel.next:Click()
assert(view.selectedRaid == past.id and carousel.dots[1].tint == "accent")
carousel.previous:Click()
assert(view.selectedRaid == last.id)

assert(Sync.SetDailyLikelihood(day, 2))
assert(Sync.SetDailyTime(day + 1, "duration", 60))
R.Advance()
assert(cell.edge == "availabilityOverride" and cell.borderOverride == 2)
assert(cellFor(day + 1).edge == "availabilityOverride")
assert(cellFor(day + 2).edge == "availabilityOverride", "Dates excluded under the old format still count as overrides")
assert(cellFor(day + 3).edge == "heatEdge")
assert(Sync.ResetDailyAvailability(day))
R.Advance()
assert(cell.edge == "selected", "Reset restores the ordinary selected-day border")

R.now = Date.Absolute(day, 1200)
addon.Calendar.Refresh(view)
assert(cell.indicators[1].event == last and cell.indicators[2].event == second)
addon.guildData.raids[past.id], addon.guildData.raids[first.id] = nil, nil
addon.Calendar.Refresh(view)
assert(not cell.more:IsShown() and carousel:IsShown())
assert(cell.indicators[1].event == second and cell.indicators[2].event == last)
addon.guildData.raids[second.id] = nil
addon.Calendar.Refresh(view)
assert(not carousel:IsShown() and invite.people.anchor[2] == invite.header)

addon.guildData.raids[first.id], addon.guildData.raids[second.id] = first, second
addon.guildData.raids[last.id] = nil
addon.Calendar.Refresh(view)
assert(cell.indicators[1].event == first and cell.indicators[2].event == second)
addon.Window.Show("settings")
toggle:Click()
addon.Window.Show("calendar")
assert(addon.db.showScheduledRaidsFirst == true and toggle.check.checked)
assert(cell.indicators[1].event == second and cell.indicators[2].event == first and not cell.more:IsShown())
