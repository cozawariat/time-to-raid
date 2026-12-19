local _, TTR = ...

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")

local function refreshGuild()
    local hadRoster = TTR.Guild.me ~= nil
    local changed, peerAppeared = TTR.Guild.Refresh()
    local joined = changed or (not hadRoster and TTR.Guild.me ~= nil)
    TTR.Sync.GuildReady(joined)
    if peerAppeared and not joined then TTR.Sync.Request(true) end
    TTR.Changed()
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        TTR.Initialize()
        if not TTR.character then return end
        TTR.Sync.Start()
        TTR.Notifications.Create()
        TTR.CalendarPublisher.Start()
        TTR.WoWCalendarOverlay.Start()
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        events:RegisterEvent("GUILD_ROSTER_UPDATE")
        events:RegisterEvent("PLAYER_GUILD_UPDATE")
        events:RegisterEvent("CHAT_MSG_ADDON")
        events:RegisterEvent("DISPLAY_SIZE_CHANGED")
        events:RegisterEvent("UI_SCALE_CHANGED")
        SLASH_TIMETORAID1 = "/ttr"
        SLASH_TIMETORAID2 = "/timetoraid"
        SlashCmdList.TIMETORAID = function(argument)
            local target = TTR.Trim(argument or ""):lower()
            if target == "" then TTR.Window.Toggle()
            elseif target == "wowcalendar" then TTR.WoWCalendarOverlay.Open()
            elseif target == "settings" or target == "raids" then TTR.Window.SetMode("full", target)
            else TTR.Window.Show(target) end
        end
        TTR.Guild.Request()
        refreshGuild()
        C_Timer.NewTicker(60, function()
            TTR.Notifications.Refresh()
            if TTR.Window.frame and TTR.Window.frame:IsShown() then TTR.Window.RequestRefresh() end
        end)
        C_Timer.NewTicker(300, function()
            TTR.Guild.Request()
            TTR.Guild.Prune()
            TTR.Sync.Request()
        end)
    elseif event == "CHAT_MSG_ADDON" then
        if TTR.Sync.Receive(...) and TTR.Window.active == "availability" then TTR.Window.RequestRefresh() end
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        TTR.Notifications.Anchor()
    else
        if event ~= "GUILD_ROSTER_UPDATE" then
            TTR.Guild.Request()
            TTR.Notifications.Anchor()
        end
        refreshGuild()
    end
end)
