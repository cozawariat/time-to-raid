local R = dofile("tests/runtime.lua")
local player = R.Member("Player-9-A", "Alma-Forever", "Guild Master", 0)
local client = R.Client(player)
local addon, env = client.namespace, client.env
local screenWidth, screenHeight = 2560, 1440
env.GetPhysicalScreenSize = function() return screenWidth, screenHeight end
env.UIParent:SetSize(1366, 768)

local week = {}
for index = 1, 7 do week[index] = { start = 1200, duration = 180, level = 4 } end
assert(addon.Sync.SaveProfile(week, {}, 3, { DAMAGER = true }, "UTC"))
addon.Window.Show("settings")

local window, settings = addon.Window.frame, addon.Window.views.settings
local slider = settings.scaleSlider
assert(window.scale == 1 and not settings.manualScale.check.checked and not slider:IsEnabled())
assert(settings.scaleValue:GetText() == "100%" and slider.value == 100)
assert(slider.minimum == 60 and slider.maximum == 100 and slider.valueStep == 1 and slider.obeyStepOnDrag)

screenWidth, screenHeight = 1920, 1080
R.Event(client, "DISPLAY_SIZE_CHANGED")
R.Advance()
assert(window.scale == 0.7 and slider.value == 70 and not slider:IsEnabled(), "Automatic scaling uses 70% at 1080p")
assert(settings.scaleValue:GetText() == "70%")

settings.manualScale:Click()
assert(window.scale == 0.7 and settings.manualScale.check.checked and slider:IsEnabled())
assert(settings.scaleValue:GetText() == "70%" and slider.value == 70)
slider:SetValue(60, true)
assert(window.scale == 0.6)
slider.draggingThumb = true
slider:SetValue(100, true)
assert(window.scale == 0.6 and settings.scaleValue:GetText() == "100%")
slider.draggingThumb = false
slider:GetScript("OnMouseUp")(slider)
assert(window.scale == 1, "A manual 100% setting overrides automatic scaling at 1080p")
slider:SetValue(85, true)
settings.manualScale:Click()
assert(window.scale == 0.7 and slider.value == 70 and addon.db.windowScalePercent == 85)
screenWidth, screenHeight = 2560, 1440
R.Event(client, "DISPLAY_SIZE_CHANGED")
R.Advance()
assert(window.scale == 1 and slider.value == 100 and not slider:IsEnabled())
settings.manualScale:Click()
assert(window.scale == 0.85 and slider.value == 85, "Re-enabling manual scaling restores the last choice")
addon.Window.Show("raids")

local form = addon.Window.views.raids
form.date:Click()
local picker = addon.DatePicker.picker
assert(picker:IsShown() and picker:GetEffectiveScale() == window:GetEffectiveScale())
local day
for _, choice in ipairs(picker.days) do
    if choice:IsShown() and choice:IsEnabled() and choice.day ~= form.date.value then
        day = choice.day
        choice:Click()
        break
    end
end
assert(day and form.date.value == day and not picker:IsShown(), "The compact date picker can select an event date")

form.start:Click()
local clock = addon.TimePicker.clock
assert(clock:IsShown() and clock:GetEffectiveScale() == window:GetEffectiveScale())
env.UIParent:SetSize(1056, 594)
R.Event(client, "UI_SCALE_CHANGED")
assert(math.abs(window.scale - (594 - 24) / window:GetHeight()) < 0.00001)
assert(clock:GetEffectiveScale() == window:GetEffectiveScale())
local start = form.start.value
clock.hours.next:Click()
clock.apply:Click()
assert(form.start.value == (start + 60) % 1440 and not clock:IsShown(), "The time picker works after rescaling")

env.UIParent:SetSize(1366, 768)
R.Event(client, "DISPLAY_SIZE_CHANGED")
assert(window.scale == 0.85, "A larger viewport restores the chosen window scale")

local reloaded = R.Client(player, env.TimeToRaidDB).namespace
reloaded.Window.Show("settings")
assert(reloaded.Window.frame.scale == 0.85 and reloaded.Window.views.settings.scaleSlider.value == 85,
    "Manual scale settings persist across reloads")
