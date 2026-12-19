local R = dofile("tests/runtime.lua")
local master = R.Member("Player-3-A", "Alma-Forever", "Guild Master", 0)
local officer = R.Member("Player-3-B", "Bryn-Forever", "Raid Officer", 1)
local contact = R.Member("Player-3-C", "Ceri-Forever", "Member", 2)
local current = R.Member("Player-3-D", "Dara-Forever", "Member", 2)
local outdated = R.Member("Player-3-E", "Eris-Forever", "Member", 2)
master.class, contact.class = "WARRIOR", nil
current.online, outdated.online = false, false
for index = 1, 15 do
    local member = R.Member("Player-3-Z" .. index, "Guildmate" .. index .. "-Forever", "Member", 2)
    member.online = false
end
local organizer = R.Client(master)
local function metadata(version)
    return { GetAddOnMetadata = function(_, key) if key == "Version" then return version end end }
end
organizer.env.C_AddOns = metadata("0.6.30")
organizer.env.RAID_CLASS_COLORS = { WARRIOR = { r = .78, g = .61, b = .43 }, MAGE = { r = .25, g = .78, b = .92 } }
organizer.env.CLASS_ICON_TCOORDS = { WARRIOR = { 0, .25, 0, .25 }, MAGE = { .25, .5, 0, .25 } }
R.Advance(3)
local guildmate = R.Client(officer)
guildmate.env.C_AddOns = metadata("0.6.29")
local leader, host = organizer.namespace, guildmate.namespace
R.Advance(3)

leader.Window.Show("availability")
host.Window.SetMode("full", "availability")
local view = leader.Window.views.availability
local officerView = host.Window.views.availability
local panel = assert(view.sidebar, "The Guild Master can see the roster before saving a profile")
assert(panel:IsShown() and officerView.sidebar == nil)
assert(panel:GetWidth() == 422)
assert(view.rows[1].start:GetWidth() < officerView.rows[1].start:GetWidth())
assert(view.rows[1].likelihood.anchor[4] < officerView.rows[1].likelihood.anchor[4])
assert(view.tablePanel.anchor[4] + view.tablePanel:GetWidth() < panel.anchor[4], "The roster fits beside the schedule")
assert(view.rows[1].duration.anchor[4] + view.rows[1].duration:GetWidth() < view.tablePanel:GetWidth())

local function rowFor(member)
    for _, row in ipairs(panel.rows) do
        if row.member and row.member.id == member.id then return row end
    end
end

local masterRow, officerRow, contactRow = rowFor(master), rowFor(officer), rowFor(contact)
assert(masterRow.addon:GetText() == "0.6.30" and masterRow.availability:GetText() == "No data")
assert(masterRow.name.tint == organizer.env.RAID_CLASS_COLORS.WARRIOR and masterRow.icon:IsShown())
assert(masterRow.icon.texCoords[1] == 0 and masterRow.icon.anchor[4] < masterRow.name.anchor[4])
assert(officerRow.name.tint == organizer.env.RAID_CLASS_COLORS.MAGE and officerRow.icon.texCoords[1] == .25)
assert(not contactRow.icon:IsShown() and contactRow.name.tint == "text")
assert(officerRow.addon:GetText() == "0.6.29" and officerRow.addon.tint == "success")
assert(host.AddonVersions.ForMember(master.id) == "0.6.30", "A joining client receives the version of an already online peer")
assert(rowFor(contact).addon:GetText() == "Not detected")
local cutoff = 7 * leader.DaySeconds
local function registerProfile(member, age)
    leader.guildData.profiles[member.id] = { updated = R.now - age, interval = 1, days = {}, excluded = {} }
end
registerProfile(current, cutoff - 1)
registerProfile(outdated, cutoff)
leader.Availability.Refresh(view)
assert(rowFor(current).addon:GetText() == "Seen before" and rowFor(current).availability:GetText() == "Current")
assert(rowFor(outdated).availability:GetText() == "Outdated")
leader.guildData.profiles[current.id].updated = R.now - cutoff
leader.Window.RequestRefresh()
R.Advance()
assert(rowFor(current).availability:GetText() == "Outdated")

-- A peer can be detected from ordinary sync traffic before submitting availability.
R.Event(organizer, "CHAT_MSG_ADDON", leader.Prefix, leader.Wire.Encode("H"), "GUILD", contact.name)
R.Advance()
assert(rowFor(contact).addon:GetText() == "Detected" and rowFor(contact).availability:GetText() == "No data")
contact.online = false
R.Event(organizer, "GUILD_ROSTER_UPDATE")
R.Advance()
assert(rowFor(contact).addon:GetText() == "Seen before")

R.Event(organizer, "CHAT_MSG_ADDON", leader.Prefix, leader.Wire.Encode("VER", "0.6.31"), "GUILD", officer.name)
R.Advance()
assert(rowFor(officer).addon:GetText() == "0.6.31", "The roster updates when a known peer reports a different version")
officer.online = false
R.Event(organizer, "GUILD_ROSTER_UPDATE")
R.Advance()
assert(rowFor(officer).addon:GetText() == "0.6.31" and rowFor(officer).addon.tint == "muted")
officer.online = true
R.Event(organizer, "GUILD_ROSTER_UPDATE")

assert(panel.next:IsEnabled())
panel.next:Click()
assert(panel.offset > 1 and panel.previous:IsEnabled())
panel:GetScript("OnMouseWheel")(panel, 1)
assert(panel.previous:IsEnabled())
panel.previous:Click()
assert(panel.offset == 1 and rowFor(master))

assert(leader.Sync.SavePolicy({ ["Raid Officer"] = true }))
R.Advance()
assert(officerView.sidebar:IsShown() and officerView.rows[1].start:GetWidth() == view.rows[1].start:GetWidth())
officerView.rows[1].start:SetValue(1260)
assert(leader.Sync.SavePolicy({}))
R.Advance()
assert(not officerView.sidebar:IsShown() and officerView.rows[1].start:GetWidth() == 170)
assert(officerView.rows[1].start.value == 1260, "A permission change preserves unsaved form values")

local reloaded = R.Client(master, organizer.env.TimeToRaidDB).namespace
assert(reloaded.AddonVersions.ForMember(officer.id) == "0.6.31", "The last reported version survives a reload")
