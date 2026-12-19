return function(runtime, leaderClient, peer)
    local leader = leaderClient.namespace
    local Zone, Date, Planner = leader.TimeZone, leader.Date, leader.Planner
    local warsaw = Zone.LegacyWarsaw
    local winter = Date.Day(2027, 1, 18)
    local summer = Date.Day(2027, 7, 19)
    local springChange = Date.Day(2027, 3, 28)
    local autumnChange = Date.Day(2027, 10, 31)
    assert(Zone.Absolute(warsaw, winter, 1260) == winter * 1440 + 1200)
    assert(Zone.Absolute(warsaw, summer, 1260) == summer * 1440 + 1140)
    assert(Zone.Absolute(warsaw, springChange + 1, 0) - Zone.Absolute(warsaw, springChange, 0) == 23 * 60)
    assert(Zone.Absolute(warsaw, autumnChange + 1, 0) - Zone.Absolute(warsaw, autumnChange, 0) == 25 * 60)
    local _, springClock = Zone.Local(warsaw, Zone.Absolute(warsaw, springChange, 150))
    assert(springClock == 210)
    assert(Zone.Absolute(warsaw, autumnChange, 150) == autumnChange * 1440 + 30)

    local function week()
        local days = {}
        for index = 1, 7 do days[index] = { level = 0, start = 1200, duration = 180 } end
        return days
    end
    local days, utcDays = week(), week()
    days[1] = { level = 4, start = 30, duration = 120 }
    utcDays[7] = { level = 3, start = 1410, duration = 120 }
    local polish = { zone = warsaw, days = days, excluded = {}, updated = runtime.now, interval = 3 }
    local legacy = { days = utcDays, excluded = {}, updated = runtime.now, interval = 3 }
    local profiles = { polish = polish, legacy = legacy }
    local roster = { polish = true, legacy = true }
    local result = Planner.Day(winter, 120, roster, profiles, (winter - 1) * 86400, nil, warsaw)
    assert(result.count == 2 and result.clock == 30 and result.instant == (winter - 1) * 1440 + 1410)
    local match, declaredDay = Planner.ForAttendee(polish, winter - 1, 120, 1410)
    assert(match and match.level == 4 and declaredDay == winter)
    leader.DailyAvailability.Set(polish, winter, 0)
    assert(Planner.Day(winter, 120, roster, profiles, (winter - 1) * 86400, nil, warsaw).count == 1)

    local localDay = Zone.Today(warsaw) + 2
    local weekly = week()
    weekly[Date.Weekday(localDay)] = { level = 4, start = 30, duration = 60 }
    assert(leader.Sync.SaveProfile(weekly, {}, 3, { TANK = true, HEALER = true }, warsaw))
    assert(peer.Sync.SaveProfile(week(), {}, 3, { DAMAGER = true }, "UTC-05:00"))
    local synced = peer.guildData.profiles[leader.playerID]
    assert(synced.zone == warsaw and synced.days[Date.Weekday(localDay)].duration == 60 and synced.roles.HEALER)
    assert(leader.Sync.SetDailyTime(localDay, "start", 45))
    assert(leader.DailyAvailability.Times(peer.guildData.profiles[leader.playerID], localDay).start == 45)
    assert(leader.Sync.SetDailyLikelihood(localDay, 3))
    assert(leader.DailyAvailability.Override(peer.guildData.profiles[leader.playerID], localDay) == 3)

    leader.Window.OpenProposal(localDay, 45, 60)
    local form = leader.Window.views.raids
    form.rows[1]:Click()
    form.publish:Click()
    local view = leader.Window.views.calendar
    local raid = leader.guildData.raids[view.selectedRaid]
    local instant = Zone.Absolute(warsaw, localDay, 45)
    assert(raid and raid.day == math.floor(instant / 1440) and raid.start == instant % 1440)
    assert(view.day == localDay and view.invite.name:GetText():find("^00:45"))
    peer.Window.SetMode("full")
    peer.Window.ShowRaid(peer.guildData.raids[raid.id])
    local remoteView = peer.Window.views.calendar
    local remoteDay, remoteClock = Zone.Local("UTC-05:00", instant)
    assert(remoteView.day == remoteDay and remoteDay < localDay)
    assert(remoteView.invite.name:GetText() == Date.Clock(remoteClock) .. " · " .. raid.name)
    assert(remoteView.invite.time:GetText() == "1h · " .. peer.Instances.PlayerLimit(raid) .. " players")

    leader.Window.OpenProposal(springChange, 150, 60)
    form.rows[1]:Click()
    assert(not form.publish:IsEnabled() and form.status:GetText():find("clocks change", 1, true))

    for _, oldTheme in ipairs({ "Game Frame", "Modern", "Guild Chronicle", "War Table" }) do
        leader.db.theme = oldTheme
        assert(leader.Theme.CurrentName() == "Graphite")
        leader.Initialize()
        assert(leader.db.theme == "Graphite")
    end
    assert(table.concat(leader.Theme.Names, ", ") == "Graphite, WoW Native")
    leader.Theme.Select("Graphite")
    assert(leader.Window.title.texture:find("TitleCinzel%.tga$"))

    leader.Window.Show("availability")
    local field = leader.Window.views.availability.zone
    assert(field.value == warsaw, "The picker keeps the zone of an existing profile")
    field:SetValue("UTC-12:00")
    field:Click()
    local menu, examples = field.menu, {}
    assert(#Zone.Options == 40 and not menu.previous:IsEnabled())
    while true do
        for _, row in ipairs(menu.rows) do
            local example = row.example:GetText()
            assert(example ~= "")
            examples[row.label:GetText()] = example
        end
        if not menu.next:IsEnabled() then break end
        local previousOffset = menu.offset
        menu.next:Click()
        assert(menu.offset > previousOffset)
    end
    for _, option in ipairs(Zone.Options) do
        assert(option.id ~= warsaw and examples[option.label] == option.example)
    end
    assert(examples["UTC+00:00"]:find("Reykjavik", 1, true))
    assert(examples["UTC-02:30"]:find("daylight time", 1, true))
    assert(examples["UTC+05:45"] == "Kathmandu, Nepal")
    assert(examples["UTC+13:45"]:find("Chatham Islands", 1, true))
    menu.rows[#menu.rows]:Click()
    assert(field.value == "UTC+14:00" and Zone.Offset(field.value, 0) == 840 and not menu:IsShown())

    local env = leaderClient.env
    local realDate = env.date
    local systemOffset = 345
    env.date = function(format, timestamp)
        if format == "*t" then return realDate("!*t", timestamp + systemOffset * 60) end
        return realDate(format, timestamp)
    end
    assert(Zone.Detect(winter * 86400 + 21 * 3600) == "UTC+05:45", "Detection handles the next local date")
    field:Click()
    menu.detect:Click()
    assert(field.value == "UTC+05:45" and not menu:IsShown())
    systemOffset = -210
    assert(Zone.Detect(winter * 86400 + 3600) == "UTC-03:30", "Detection handles the previous local date")
    systemOffset = 0
    assert(Zone.Detect() == Zone.UTC)
    env.date = realDate
end
