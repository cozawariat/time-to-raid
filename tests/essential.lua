local R = dofile("tests/runtime.lua")
local master = R.Member("Player-10-A", "Alma-Forever", "Guild Master", 0)
local guildmate = R.Member("Player-10-B", "Bryn-Forever", "Member", 1)
local host, client = R.Client(master), R.Client(guildmate)
local organizer, addon = host.namespace, client.namespace
local Date, Window = addon.Date, addon.Window
local day = Date.Today() + 1
R.now = Date.Absolute(day, 600)

client.env.SlashCmdList.TIMETORAID("")
local view = Window.essential
local card, carousel = view.invite, view.invite.carousel
assert(Window.mode == "essential" and addon.character.windowMode == nil)
assert(Window.frame:GetWidth() == addon.CalendarSidebar.Width + 2 and not Window.tabs.calendar:IsShown())
assert(view.sidebarTab == "events" and view.emptyEvents:GetText() == "No upcoming events.")
assert(view.emptyEvents:IsShown() and not card.body:IsShown())
assert(view.sidebarTabs.availability:IsShown() and Window.modeButton.anchor[2].icon.texture:find("Close%.tga$"))
assert(Window.modeButton.normalTexture:find("BiggerButton%-Up$"))
assert(Window.modeButton.pushedTexture:find("BiggerButton%-Down$"))

local past = assert(organizer.Sync.Propose("The Barrow Deeps", day, 660, 120))
local nextRaid = assert(organizer.Sync.Propose("The Barrow Deeps", day, 840, 120))
local later = assert(organizer.Sync.Propose("Hyjal Summit", day + 1, 120, 120))
assert(organizer.Sync.Schedule(later.id))
assert(organizer.Sync.AddAttendee(nextRaid.id, master.id))
R.Advance(61 * 60)
assert(addon.guildData.raids[past.id])
Window.Show("calendar")
assert(#view.currentList == 2 and view.selectedRaid == nextRaid.id)
assert(not view.emptyEvents:IsShown() and carousel.dots[1]:IsShown() and not carousel.position:IsShown())
assert(card.time:GetText():find(Date.Label(day, true), 1, true))
assert(#card.people.items == 1 and card.people.items[1].member.id == master.id)
assert(not card.confirm:IsEnabled() and card.response:GetText():find("Select a role", 1, true))

view.sidebarTabs.availability:Click()
local weekly = view.weekly
assert(weekly:IsShown() and view.availabilityPane:IsShown() and not card:IsShown())
assert(#weekly.rows == 7 and not weekly.sidebar and not weekly.save:IsEnabled())
weekly.roleButtons.HEALER:Click()
weekly.rows[1].likelihood.buttons[4]:Click()
weekly.rows[1].start:SetValue(1335)
weekly.rows[1].duration.buttons[5]:Click()
weekly.zone:Click()
assert(weekly.zone.menu.anchor[1] == "TOPLEFT")
weekly.zone:SetValue("UTC-05:00")
weekly.interval:SetValue(5)
weekly.save:Click()
local profile = organizer.guildData.profiles[guildmate.id]
assert(organizer.PlayerRoles.Selection(profile).HEALER and profile.days[1].level == 3 and profile.days[1].start == 1335)
assert(profile.days[1].duration == 0 and profile.zone == "UTC-05:00" and profile.interval == 5)

view.sidebarTabs.events:Click()
assert(card.confirm:IsEnabled() and not card.manage:IsShown() and not card.add:IsShown())
card.confirm:Click()
R.Advance()
assert(organizer.guildData.replies[nextRaid.id][guildmate.id].answer == "yes" and #card.people.items == 2)
card.decline:Click()
R.Advance()
assert(organizer.guildData.replies[nextRaid.id][guildmate.id].answer == "no" and #card.people.items == 1)
carousel.next:Click()
assert(view.selectedRaid == later.id and card.header.edge == "scheduled")
assert(card.time:GetText():find(Date.Label(day, true), 1, true), "The displayed date uses the viewer's time zone")

for index = 3, 25 do
    assert(organizer.Sync.Propose("The Barrow Deeps", day + index, 1200, 120))
end
R.Advance()
assert(view.selectedRaid == later.id and carousel.position:GetText() == "2 of 25")
for _, dot in ipairs(carousel.dots) do assert(not dot:IsShown()) end
carousel.previous:Click()
assert(view.selectedRaid == nextRaid.id and carousel.position:GetText() == "1 of 25")
carousel.previous:Click()
assert(carousel.position:GetText() == "25 of 25")
Window.ShowRaid(later)
assert(view.selectedRaid == later.id and carousel.position:GetText() == "2 of 25")

assert(organizer.Sync.SaveProfile(profile.days, {}, 3, { TANK = true }, "UTC"))
host.env.C_Texture = { GetAtlasInfo = function() return {} end }
organizer.Window.ShowRaid(nextRaid)
assert(organizer.Window.mode == "full" and organizer.character.windowMode == nil)
assert(organizer.Window.modeButton.normalAtlas == "RedButton-Condense")
organizer.Window.modeButton:Click()
local organizerCard = organizer.Window.essential.invite
assert(organizer.Window.mode == "essential" and not organizerCard.manage:IsShown() and not organizerCard.add:IsShown())
assert(organizer.Window.modeButton.normalAtlas == "RedButton-Expand")
assert(organizer.Window.modeButton.pushedAtlas == "RedButton-Expand-Pressed")
assert(not organizerCard.people.rows[1].remove:IsShown())

assert(organizer.Sync.SavePolicy({ Member = true }))
R.Advance()
assert(Window.mode == "full" and Window.views.calendar.selectedRaid == later.id)
assert(organizer.Window.mode == "essential", "The manual choice survives permission updates")
Window.modeButton:Click()
assert(Window.mode == "essential" and view.selectedRaid == later.id)
view.sidebarTabs.availability:Click()
Window.modeButton:Click()
assert(Window.mode == "full" and Window.active == "availability")
local full = Window.views.availability
assert(full.rows[1].start.value == 1335 and full.zone.value == "UTC-05:00")
assert(addon.Sync.SetDailyLikelihood(day + 1, 2))
full.rows[1].start:SetValue(1250)
full.save:Click()
Window.modeButton:Click()
assert(weekly.rows[1].start.value == 1250 and view.sidebarTab == "availability")
weekly.save:Click()
assert(addon.DailyAvailability.Override(addon.character.profile, day + 1) == 2)

local createFrame = client.env.CreateFrame
client.env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent)
    if template == "ButtonFrameTemplate" then
        frame.SetTitle = frame.SetText
        frame.Inset = createFrame("Frame", nil, frame)
        local setPoint = frame.Inset.SetPoint
        function frame.Inset:SetPoint(point, ...)
            setPoint(self, point, ...)
            if point == "TOPLEFT" then self.topAnchor = self.anchor end
        end
        frame.CloseButton = createFrame("Button", nil, frame)
        frame.CloseButton:SetFrameLevel(30)
    end
    return frame
end
local graphiteHeight = Window.frame:GetHeight()
addon.Theme.Select("WoW Native")
local body = Window.essentialBody
local left, inset, _, x, y = client.env.unpack(body.anchor)
assert(left == "BOTTOMLEFT" and inset == Window.frame.nativeChrome.Inset and x == 1 and y == 1)
assert(math.abs(body:GetWidth() * body.scale - (Window.frame:GetWidth() - 12)) < 0.00001)
local compactHeight = Window.frame:GetHeight()
local bodyTop = compactHeight - body:GetHeight() * body.scale - inset.anchor[5] - y
assert(compactHeight < graphiteHeight and math.abs(bodyTop + inset.topAnchor[5] - 1) < 0.00001,
    "The compact header leaves a one-unit border between the inset and the body")
local sync = addon.SyncIndicator.frame
assert(sync.anchor[2] == card and sync.anchor[4] == 0, "The sync indicator lines up with the raid panel")
local nativeClose = Window.frame.nativeChrome.CloseButton
assert(Window.modeButton.anchor[2] == nativeClose and Window.modeButton:GetFrameLevel() > nativeClose:GetFrameLevel())
assert(Window.modeButton:IsShown() and Window.modeButton.normalTexture:find("BiggerButton%-Up$"))
Window.modeButton:Click()
assert(Window.mode == "full" and Window.modeButton.normalTexture:find("SmallerButton%-Up$"))
assert(Window.frame:GetHeight() == graphiteHeight and inset.topAnchor[5] == -76)
assert(Window.fullBody.anchor[4] == 15 and sync.anchor[4] == 33)
Window.modeButton:Click()
assert(Window.mode == "essential" and Window.modeButton.normalTexture:find("BiggerButton%-Up$"))
assert(Window.frame:GetHeight() == compactHeight and body.anchor[2] == inset and sync.anchor[2] == card)
client.env.UIParent:SetScale(1.25)
R.Event(client, "UI_SCALE_CHANGED")
assert(Window.frame:GetHeight() > compactHeight and inset.topAnchor[5] == -73, "High-density chrome leaves room for the larger portrait")
client.env.UIParent:SetScale(1)
R.Event(client, "UI_SCALE_CHANGED")
assert(Window.frame:GetHeight() == compactHeight)
Window.frame.nativeChrome.CloseButton:Click()
assert(not Window.frame:IsShown())

local reloaded = R.Client(guildmate, client.env.TimeToRaidDB).namespace
reloaded.Window.Show()
assert(reloaded.Window.mode == "essential" and reloaded.character.windowMode == "essential")

Window.Show("calendar")
R.now = Date.Absolute(day + 26, 0)
Window.RequestRefresh()
R.Advance()
assert(view.emptyEvents:IsShown() and not card.body:IsShown() and not carousel:IsShown())
assert(view.sidebarTabs.availability:IsShown())
