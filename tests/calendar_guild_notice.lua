local R = dofile("tests/runtime.lua")
local player = R.Member("Player-9-A", "Alma-Forever", "Member", 1)
player.online = false
local client = R.Client(player)
local addon = client.namespace
local inGuild = false
player.online = true
client.env.IsInGuild = function() return inGuild end

client.env.SlashCmdList.TIMETORAID("")

local window = addon.Window
assert(window.mode == "full" and window.active == "calendar" and addon.character.windowMode == nil)
assert(addon.Availability.NeedsSetup() and window.tabs.calendar:IsEnabled(), "A new character can open the demo")
local calendar = window.views.calendar
local filters, notice = calendar.filters, calendar.guildNotice
assert(not filters:IsShown() and notice:IsShown(), "The demo notice replaces the filters without a guild")
assert(notice:GetText():find("AvailableQuestIcon", 1, true) and notice:GetText():find("Demo mode", 1, true))

window.Show("availability")
local setup = window.views.availability
setup.roleButtons.DAMAGER:Click()
setup.save:Click()
window.Show()

local rosterSize = client.env.GetNumGuildMembers
client.env.GetNumGuildMembers = function() return 0 end
inGuild = true
R.Event(client, "PLAYER_GUILD_UPDATE")
R.Advance()
assert(not addon.Guild.me and window.mode == "essential", "The demo ends as soon as the character joins a guild")

inGuild = false
R.Event(client, "PLAYER_GUILD_UPDATE")
R.Advance()
assert(window.mode == "full" and window.active == "calendar" and notice:IsShown())

inGuild = true
R.Event(client, "PLAYER_GUILD_UPDATE")
R.Advance()
window.modeButton:Click()
assert(not addon.Guild.me and filters:IsShown() and not notice:IsShown(), "A guild member can still be waiting for the roster")

client.env.GetNumGuildMembers = rosterSize
R.Event(client, "GUILD_ROSTER_UPDATE")
R.Advance()
assert(addon.Guild.me and filters.ranks:IsEnabled())
filters.duration:Click()
assert(addon.W.openMenu == filters.duration.menu)

inGuild = false
R.Event(client, "PLAYER_GUILD_UPDATE")
R.Advance()
assert(not filters:IsShown() and notice:IsShown(), "Leaving a guild restores the demo notice")
assert(not addon.W.openMenu and not filters.duration.menu:IsShown(), "Leaving closes any open filter menu")

window.modeButton:Click()
window.Toggle()
window.Toggle()
assert(window.mode == "essential", "A manual mode preference applies outside a guild")
