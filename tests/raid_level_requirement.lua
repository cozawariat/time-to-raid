local R = dofile("tests/runtime.lua")
local organizer = R.Member("Player-8-A", "Alma-Forever", "Guild Master", 0)
local recruit = R.Member("Player-8-B", "Bryn-Forever", "Recruit", 1)
local guest = R.Member("Player-8-C", "Ceri-Forever", "Member", 2)
recruit.level = 59
local host, learner, raider = R.Client(organizer), R.Client(recruit), R.Client(guest)
local addon, learnerAddon, raiderAddon = host.namespace, learner.namespace, raider.namespace
local day = addon.Date.Today() + 1
local days = {}
for weekday = 1, 7 do days[weekday] = { start = 1260, duration = 120, level = 4 } end
for _, client in ipairs(R.clients) do
    assert(client.namespace.Sync.SaveProfile(days, {}, 3, { DAMAGER = true }, "UTC"))
end
local raid = assert(addon.Sync.Propose("The Barrow Deeps", day, 1260, 120))
R.Advance(3)
assert(learnerAddon.guildData.raids[raid.id], "The raid is visible to an under-level guild member")
assert(not learnerAddon.Sync.Reply(raid.id, "yes") and not addon.Sync.AddAttendee(raid.id, recruit.id))

addon.Sync.Receive(addon.Prefix, addon.Wire.Encode("A", raid.id, recruit.id, R.now, "yes"), "GUILD", recruit.name)
raiderAddon.Sync.Receive(addon.Prefix, addon.Wire.Encode("G", raid.id, recruit.id, R.now, organizer.id), "GUILD", organizer.name)
assert(not addon.guildData.replies[raid.id] and not raiderAddon.guildData.replies[raid.id],
    "A level 59 character cannot register via a peer's reply or assignment")

assert(raiderAddon.Sync.Reply(raid.id, "yes"))
R.Advance(3)
local replies = addon.guildData.replies[raid.id]
assert(replies[guest.id].answer == "yes")
replies[recruit.id] = { answer = "yes", rev = R.now }
replies["Player-8-Z"] = { answer = "yes", rev = R.now }
addon.Window.ShowRaid(raid)
local view = addon.Window.views.calendar
assert(view.invite.summary:GetText() == "1 going · 0 declined · 1 no reply")
assert(#view.invite.people.items == 1 and view.invite.people.items[1].member.id == guest.id)
addon.Attendees.ShowEventTooltip(view.invite, raid, replies, addon.guildData.profiles)
assert(#host.env.GameTooltip.doubleLines == 1 and host.env.GameTooltip.doubleLines[1][1] == "Ceri")
assert(view.forecast.count:GetText() == "2" and not view.filteredRoster[recruit.id])
view.filters.members:Click()
assert(#view.filters.picker.entries == 2)
view.filters.ranks:Click()
assert(#view.filters.picker.entries == 2)
view.invite.add:Click()
local picker = addon.GuildMemberPicker.picker
picker.search:SetText("Bryn")
assert(#picker.matches == 0)

learnerAddon.Window.ShowRaid(raid)
local sidebar = learnerAddon.Window.views.calendar.invite
assert(not sidebar.confirm:IsEnabled() and not sidebar.decline:IsEnabled())
assert(sidebar.response:GetText() == "Only level 60 guild members can sign up.")

recruit.level = 60
R.Event(host, "GUILD_ROSTER_UPDATE")
R.Event(learner, "GUILD_ROSTER_UPDATE")
R.Advance()
assert(#picker.matches == 1 and picker.matches[1].id == recruit.id, "The open picker updates after a level-up")
assert(view.filteredRoster[recruit.id] and sidebar.confirm:IsEnabled())
assert(learnerAddon.Sync.Reply(raid.id, "yes"))
