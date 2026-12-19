local R = dofile("tests/runtime.lua")
local player = R.Member("Player-9-B", "Bryn-Forever", "Guild Master", 0)
local client = R.Client(player)
local addon = client.namespace
local Date, Window = addon.Date, addon.Window
local week = {}
for index = 1, 7 do week[index] = { start = 1170, duration = 180, level = 4 } end
assert(addon.Sync.SaveProfile(week, {}, 3, { DAMAGER = true }, "UTC"))

local function chooseFormat(dropdown, format)
    dropdown:Click()
    dropdown.menu.children[format == 12 and 1 or 2]:Click()
    assert(addon.db.timeFormat == format and dropdown.value == format and not dropdown.menu:IsShown())
end

Window.Show("settings")
assert(Window.views.settings.timeFormat.value == 24 and Date.Clock(1170) == "19:30")
Window.Show("availability")
local weeklyStart = Window.views.availability.rows[1].start
weeklyStart:SetValue(690)
Window.Show("raids")
local eventStart = Window.views.raids.start
eventStart:SetValue(690)

Window.Show("settings")
chooseFormat(Window.views.settings.timeFormat, 12)
assert(Date.Clock(0) == "12:00 AM" and Date.Clock(720) == "12:00 PM" and Date.Clock(1439) == "11:59 PM")
Window.Show("availability")
assert(weeklyStart.value == 690 and weeklyStart.label:GetText() == "11:30 AM", "Changing format preserves unsaved availability")
Window.Show("raids")
assert(eventStart.value == 690 and eventStart.label:GetText() == "11:30 AM", "Changing format preserves the event draft")
eventStart:Click()
local clock = addon.TimePicker.clock
assert(clock.hours.rows[0].label:GetText() == "11 AM" and clock.hours.rows[1].label:GetText() == "12 PM")
clock.hours.next:Click()
assert(clock.readout:GetText() == "12:30 PM")
clock.apply:Click()
assert(eventStart.value == 750 and eventStart.label:GetText() == "12:30 PM")

Window.Show("calendar")
local calendar = Window.views.calendar
addon.Calendar.Open(calendar, Date.Today() + 1)
assert(calendar.forecast.time:GetText() == "7:30 PM +2h")
assert(calendar.forecast.carousel.buttons[1].label:GetText() == "7:30 PM")

local reloaded = R.Client(player, client.env.TimeToRaidDB).namespace
reloaded.Window.Show("settings")
assert(reloaded.Window.views.settings.timeFormat.value == 12 and reloaded.Date.Clock(1170) == "7:30 PM")
Window.Show("settings")
chooseFormat(Window.views.settings.timeFormat, 24)
Window.Show("raids")
assert(eventStart.value == 750 and eventStart.label:GetText() == "12:30" and Date.Clock(0) == "00:00")

local raid = assert(addon.Sync.Propose("The Barrow Deeps", Date.Today() + 1, 1170, 120))
Window.SetMode("essential", "availability")
local essential = Window.essential
local weekly = essential.weekly
assert(weekly.timeFormat.value == 24 and weekly.timeFormat:IsEnabled())
weekly.rows[1].start:SetValue(1335)
local profile = addon.character.profile
chooseFormat(weekly.timeFormat, 12)
R.Advance()
assert(weekly.rows[1].start.value == 1335 and weekly.rows[1].start.label:GetText() == "10:15 PM")
assert(addon.character.profile == profile and profile.days[1].start == 1170, "Time format does not save a draft")
Window.ShowRaid(raid)
assert(essential.invite.name:GetText() == "7:30 PM · The Barrow Deeps")

reloaded = R.Client(player, client.env.TimeToRaidDB).namespace
reloaded.Window.Show("availability")
assert(reloaded.Window.essential.weekly.timeFormat.value == 12)

Window.SetMode("full", "settings")
assert(Window.views.settings.timeFormat.value == 12)
chooseFormat(Window.views.settings.timeFormat, 24)
Window.SetMode("essential", "availability")
assert(weekly.timeFormat.value == 24 and weekly.rows[1].start.label:GetText() == "22:15")
Window.ShowRaid(raid)
assert(essential.invite.name:GetText() == "19:30 · The Barrow Deeps")
