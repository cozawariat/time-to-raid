local R = dofile("tests/runtime.lua")
local master = R.Member("Player-9-A", "Alma-Forever", "Guild Master", 0)
local guest = R.Member("Player-9-B", "Bryn-Forever", "Member", 2)
local organizer, member = R.Client(master), R.Client(guest)
local gm, peer = organizer.namespace, member.namespace

organizer.env.C_LFGList = {
    GetAvailableActivities = function(category, group)
        assert(category == 114 and (group == 0 or group == 8))
        return group == 0 and { 203, 202, 201, 301, 302 } or { 202, 204, 201 }
    end,
    GetAvailableActivityGroups = function() return { 8 } end,
    GetActivityInfoTable = function(id)
        local sizes = { [201] = 10, [202] = 20, [203] = 40, [204] = 20, [301] = 25, [302] = 40 }
        local name = id < 300 and "Hyjal Summit" or "Ahn'Qiraj Temple"
        return { fullName = name .. " (" .. sizes[id] .. " Player)", shortName = "Normal", maxNumPlayers = sizes[id] }
    end,
}
R.Advance(3)
local days = {}
for day = 1, 7 do days[day] = { start = 1200, duration = 180, level = 3 } end
assert(gm.Sync.SaveProfile(days, {}, 3, { TANK = true }, "UTC"))
assert(peer.Sync.SaveProfile(days, {}, 3, { HEALER = true }, "UTC"))

local day = gm.Date.Today() + 1
gm.Window.OpenProposal(day, 1200, 180)
local picker = gm.Window.views.raids
picker.search:SetText("Hyjal Summit")
assert(#picker.matches == 3, "One raid per distinct size, even if LFG returns duplicates")
for index, size in ipairs({ 10, 20, 40 }) do
    assert(picker.matches[index].size == size)
    assert(picker.rows[index].label:GetText() == "Hyjal Summit" and picker.rows[index].size:GetText() == size .. " players")
end
assert(picker.matches[2].key == "raid-hyjalsummit", "The built-in size keeps its legacy key")
picker.search:SetText("Ahn'Qiraj Temple")
assert(#picker.matches == 2 and picker.matches[1].size == 25 and picker.matches[2].size == 40)
picker.search:SetText("Hyjal Summit · 10")
assert(#picker.matches == 1)
picker.rows[1]:Click()
picker.publish:Click()
local raid = gm.guildData.raids[gm.Window.views.calendar.selectedRaid]
assert(raid.name == "Hyjal Summit" and raid.activity.key == "raid-lfg-201-10")
R.Advance()
local shared = peer.guildData.raids[raid.id]
assert(shared.activity.key == raid.activity.key and peer.Instances.PlayerLimit(shared) == 10,
    "A guildmate without LFG metadata receives the selected size")
peer.Window.ShowRaid(shared)
assert(peer.Window.views.calendar.invite.time:GetText() == "3h · 10 players")
assert(peer.Window.views.calendar.invite.roles.composition:IsShown())

local existing = assert(gm.Sync.Propose("Hyjal Summit", day, 1230, 180, { kind = "raid", key = "raid-lfg-202" }))
gm.Window.EditRaid(existing)
picker.search:SetText("Hyjal Summit · 20")
assert(picker.rows[1].check:IsShown())
picker.rows[1]:Click()
picker.publish:Click()
assert(gm.guildData.raids[existing.id].activity.key == "raid-lfg-202", "Editing keeps a legacy key for the same variant")
gm.Window.EditRaid(existing)
picker.search:SetText("Hyjal Summit · 40")
picker.rows[1]:Click()
picker.publish:Click()
R.Advance()
assert(peer.Instances.PlayerLimit(peer.guildData.raids[existing.id]) == 40, "Editing can switch sizes without changing the raid name")
assert(gm.Instances.PlayerLimit({ name = "Hyjal Summit", activity = { kind = "raid", key = "raid-hyjalsummit" } }) == 20)
