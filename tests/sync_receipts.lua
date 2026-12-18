local R = dofile("tests/runtime.lua")
local author = R.Member("Player-9-A", "Alma-Forever", "Guild Master", 0)
local guildmate = R.Member("Player-9-B", "Bryn-Forever", "Member", 2)
guildmate.online = false
local authorClient = R.Client(author)
local ns = authorClient.namespace
R.Advance(3)

local function week(start)
    local days = {}
    for index = 1, 7 do days[index] = { start = start, duration = 180, level = 3 } end
    return days
end

local function pending()
    return ns.guildData.receipts[author.id].pending
end

local today = ns.Date.Today()
local profile = ns.SyncVersion.Key("P", author.id)
local time = ns.SyncVersion.Key("S", author.id, today)
assert(ns.Sync.SaveProfile(week(1260), {}, 3, "TANK"))
assert(ns.Sync.SetDailyTime(today, "start", 1280))
assert(pending()[profile] and pending()[time])
ns.Window.Show("calendar")
assert(ns.SyncIndicator.frame.label:GetText() == "Saved locally · Nobody else online")

-- Reload the single online character with the same SavedVariables.
local saved = authorClient.env.TimeToRaidDB
R.clients, R.tasks, R.ticks = {}, {}, {}
authorClient = R.Client(author, saved)
ns = authorClient.namespace
assert(pending()[profile] and pending()[time])
assert(ns.SyncReceipts.Status() == "Saved locally · Nobody else online")

-- A character coming online without the addon cannot confirm a delivery.
guildmate.online = true
R.Event(authorClient, "GUILD_ROSTER_UPDATE")
R.Advance(2)
assert(ns.SyncReceipts.Status() == "Guild sync pending")
assert(next(pending()))

-- An upgraded peer eventually sees both records and confirms them.
local peerClient = R.Client(guildmate)
R.Advance(12)
R.Advance(2)
local peer = peerClient.namespace
assert(not next(pending()) and ns.SyncReceipts.Status() == "Guild sync confirmed")
local peerProfile = peer.guildData.profiles[author.id]
assert(peerProfile.days[1].start == 1260 and peer.DailyAvailability.Times(peerProfile, today).start == 1280)

-- A delayed receipt for the first edit must not clear a later edit to the same record.
local outgoing = peerClient.env.C_ChatInfo.SendAddonMessage
local caught = {}
peerClient.env.C_ChatInfo.SendAddonMessage = function(prefix, packet, channel, target)
    if packet:sub(1, 4) == "1|w|" then
        caught[#caught + 1] = packet
        return 0
    end
    return outgoing(prefix, packet, channel, target)
end
assert(ns.Sync.SaveProfile(week(1290), {}, 3, "TANK"))
R.Advance(12)
assert(#caught > 0 and pending()[profile])
local old = pending()[profile].identity
assert(ns.Sync.SaveProfile(week(1320), {}, 3, "TANK"))
assert(pending()[profile].identity ~= old)
for _, packet in ipairs(caught) do ns.Sync.Receive(ns.Prefix, packet, "WHISPER", guildmate.name) end
assert(pending()[profile] and ns.SyncReceipts.Status() == "Guild sync pending")
peerClient.env.C_ChatInfo.SendAddonMessage = outgoing
R.Advance(12)
assert(not next(pending()) and ns.SyncReceipts.Status() == "Guild sync confirmed")
assert(peer.guildData.profiles[author.id].days[1].start == 1320)
