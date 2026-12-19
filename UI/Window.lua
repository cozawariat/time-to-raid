local _, TTR = ...
local W = TTR.W
local Window = {}
TTR.Window = Window
local width, height, headerHeight = 1196, 728, 74
local essentialWidth = TTR.CalendarSidebar.Width + 2
local essentialNativeHeaderHeight = 58
local nativeInsetX, nativeInsetBottom = 5, 6
Window.MinimumScalePercent, Window.MaximumScalePercent = 60, 100

local function preferredMode()
    local mode = TTR.character.windowMode
    if mode == "essential" or mode == "full" then return mode end
    if not IsInGuild() then return "full" end
    return TTR.Guild.CanSchedule(TTR.Guild.me) and "full" or "essential"
end

local function setupBlocks(name)
    return name ~= "availability" and TTR.Availability.NeedsSetup() and (name ~= "calendar" or IsInGuild())
end

function Window.ScalePreference()
    if TTR.db.manualWindowScale == true then
        local percent = TTR.Int(TTR.db.windowScalePercent, Window.MinimumScalePercent, Window.MaximumScalePercent) or 70
        return true, percent
    end
    if GetPhysicalScreenSize then
        local _, screenHeight = GetPhysicalScreenSize()
        if screenHeight == 1080 then return false, 70 end
    end
    return false, Window.MaximumScalePercent
end

function Window.RefreshScale()
    local frame = Window.frame
    if not frame then return end
    local _, percent = Window.ScalePreference()
    local scale = math.min(percent / 100, (UIParent:GetWidth() - 24) / frame:GetWidth(), (UIParent:GetHeight() - 24) / frame:GetHeight())
    if scale > 0 then frame:SetScale(scale) end
    TTR.NativeSkin.LayoutPortrait(frame.nativeChrome)
end

local function layoutBody(frame, body, chrome, essential, currentHeaderHeight)
    if not body then return height end
    if chrome and essential then
        local inset = chrome.Inset
        local side = nativeInsetX + 1
        local scale = (frame:GetWidth() - 2 * side) / body:GetWidth()
        body:SetScale(scale)
        body:ClearAllPoints()
        body:SetPoint("BOTTOMLEFT", inset or frame, "BOTTOMLEFT", inset and 1 or side, inset and 1 or nativeInsetBottom + 1)
        return currentHeaderHeight + body:GetHeight() * scale + nativeInsetBottom + 1
    elseif chrome then
        local left = 15
        body:SetScale((frame:GetWidth() - left - nativeInsetX) / body:GetWidth())
        W.At(body, frame, left, headerHeight + 7)
    else
        body:SetScale(1)
        W.At(body, frame, 1, headerHeight + 1)
    end
    return height
end

local function build()
    local frame = CreateFrame("Frame", "TimeToRaidWindow", UIParent)
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame.nativeKind = "window"
    W.Surface(frame, "shell", "window", "frameEdge")
    Window.frame = frame

    local metal = CreateFrame("Frame", nil, frame)
    metal:SetAllPoints()
    metal:SetFrameLevel(frame:GetFrameLevel() + 20)
    TTR.Theme.Bind(metal, function(object)
        local palette = TTR.Theme.Palette()
        object:SetShown(palette.metal == true)
    end)
    local rimTop = W.Line(metal, 3, 2, width - 6, 1, "metalRim")
    local rimBottom = W.Line(metal, 3, height - 3, width - 6, 1, "metalRim")
    local rimLeft = W.Line(metal, 2, 3, 1, height - 6, "metalRim")
    local rimRight = W.Line(metal, width - 3, 3, 1, height - 6, "metalRim")
    local corners = { { "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 },
        { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 } }
    for _, corner in ipairs(corners) do
        local texture = metal:CreateTexture(nil, "OVERLAY")
        texture:SetSize(15, 15)
        texture:SetTexture(TTR.Theme.Media .. "MetalCorner.tga")
        texture:SetPoint(corner[1], frame, corner[1])
        texture:SetTexCoord(corner[2], corner[3], corner[4], corner[5])
    end

    local heading = W.At(W.Panel(frame, width - 2, headerHeight, "header", "header"), frame, 1, 1)
    heading.nativeKind = "header"
    local headerRule = W.Line(heading, 0, headerHeight - 1, width - 2, 1, "line")
    Window.logo = heading:CreateTexture(nil, "ARTWORK")
    Window.logo:SetSize(38, 38)
    Window.logo:SetPoint("LEFT", heading, "LEFT", 16, 0)
    Window.logo:SetTexture(TTR.Theme.Media .. "BrandMark.tga")
    -- The title texture centers the glyphs independently of the client's font metrics.
    Window.title = heading:CreateTexture(nil, "ARTWORK")
    Window.title:SetSize(256, 32)
    Window.title:SetPoint("LEFT", heading, "LEFT", 64, 0)
    Window.title:SetTexture(TTR.Theme.Media .. "TitleCinzel.tga")
    TTR.Theme.Bind(Window.title, function(object) object:SetVertexColor(TTR.Theme.RGB("heading")) end)
    heading:EnableMouse(true)
    heading:RegisterForDrag("LeftButton")
    heading:SetScript("OnDragStart", function() frame:StartMoving() end)
    heading:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

    local tabs = { { "calendar", "Calendar", 106, 87 }, { "availability", "Availability & Roles", 184, 151 },
        { "raids", "Events", 96, 74 }, { "settings", "Settings", 106, 85 } }
    local tabHeight = 50
    Window.tabs = {}
    for _, tab in ipairs(tabs) do
        local key, caption, tabWidth = unpack(tab)
        local button = W.Button(heading, tabWidth, tabHeight, caption, function() Window.Show(key) end, false, "button", 14, "tab")
        button.radiusOverride, button.hoverEdge = 9, "accent"
        Window.tabs[key] = button
    end
    local close = W.IconButton(heading, 25, 28, "Close", function() frame:Hide() end, "Close", "flat", "muted")
    close.fill = "header"
    W.Color(close.label, "muted")
    W.Paint(close)

    local modeButton = TTR.NativeSkin.ResizeButton(frame, function()
        Window.SetMode(Window.mode == "essential" and "full" or "essential")
    end)
    Window.modeButton = modeButton
    W.Tooltip(modeButton, function()
        return Window.mode == "essential" and "Switch to Full view" or "Switch to Essential mode"
    end)
    Window.layout = function()
        local essential = Window.mode == "essential"
        local currentWidth = essential and essentialWidth or width
        frame:SetWidth(currentWidth)
        heading:SetWidth(currentWidth - 2)
        headerRule:SetWidth(currentWidth - 2)
        rimTop:SetWidth(currentWidth - 6)
        rimBottom:SetWidth(currentWidth - 6)
        W.At(rimRight, metal, currentWidth - 3, 3)
        local palette = TTR.Theme.Palette()
        local chrome = palette.native and TTR.NativeSkin.Chrome(frame)
        local native = chrome and true or false
        local currentHeaderHeight = headerHeight
        if native and essential then
            currentHeaderHeight = math.max(essentialNativeHeaderHeight, TTR.NativeSkin.PortraitSize())
        end
        heading:SetHeight(currentHeaderHeight)
        heading.nativeFrameless = native
        W.Paint(heading)
        Window.logo:SetShown(not native)
        Window.title:SetShown(not native)
        close:SetShown(not native)
        headerRule:SetShown(not native)
        W.At(close, heading, currentWidth - 35, (headerHeight - 28) / 2)
        local closeButton = native and chrome.CloseButton or close
        modeButton:SetFrameLevel(math.max(metal:GetFrameLevel(), closeButton:GetFrameLevel()) + 1)
        modeButton:ClearAllPoints()
        modeButton:SetPoint("RIGHT", closeButton, "LEFT", -2, 0)
        modeButton:SetCompact(essential)
        if native and chrome.Inset then
            local insetTop = essential and currentHeaderHeight - 1 or headerHeight + 2
            chrome.Inset:SetPoint("TOPLEFT", chrome, "TOPLEFT", nativeInsetX, -insetTop)
            chrome.Inset:SetPoint("BOTTOMRIGHT", chrome, "BOTTOMRIGHT", -nativeInsetX, nativeInsetBottom)
        end
        local body = essential and Window.essentialBody or Window.fullBody
        local windowHeight = layoutBody(frame, body, chrome, essential, currentHeaderHeight)
        frame:SetHeight(windowHeight)
        W.At(rimBottom, metal, 3, windowHeight - 3)
        rimLeft:SetHeight(windowHeight - 6)
        rimRight:SetHeight(windowHeight - 6)
        TTR.SyncIndicator.Layout(frame, native, essential and Window.essential.invite)
        local gap = native and 8 or 6
        local right = width - (native and 17 or 43 + modeButton:GetWidth() + 2)
        local currentHeight = palette.compactTabs and 36 or tabHeight
        local y = native and headerHeight - currentHeight or (headerHeight - currentHeight) / 2
        for index = #tabs, 1, -1 do
            local key, _, wide, compact = unpack(tabs[index])
            local button = Window.tabs[key]
            button:SetShown(not essential)
            local buttonWidth = palette.compactTabs and compact or wide
            button:SetSize(buttonWidth, currentHeight)
            W.At(button, heading, right - buttonWidth, y)
            W.Paint(button)
            right = right - buttonWidth - gap
        end
        Window.RefreshScale()
    end
    TTR.SyncIndicator.Create(frame)
    TTR.Theme.Bind(heading, Window.layout)

    frame:SetScript("OnHide", function()
        W.CloseMenu()
        frame:StopMovingOrSizing()
    end)
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:SetScript("OnEvent", function()
        if Window.mode == "essential" then Window.layout()
        else Window.RefreshScale() end
        if Window.active == "settings" then Window.RequestRefresh() end
    end)
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "TimeToRaidWindow" end
    frame:Hide()
end

local function createBody(mode)
    local essential = mode == "essential"
    local body = CreateFrame("Frame", nil, Window.frame)
    body:SetSize((essential and essentialWidth or width) - 2, height - headerHeight - 2)
    if essential then
        Window.essentialBody = body
        Window.essential = TTR.Essential.Create(body)
    else
        Window.fullBody = body
        Window.views = {
            calendar = TTR.Calendar.Create(body), availability = TTR.Availability.Create(body),
            raids = TTR.Raids.Create(body), settings = TTR.Settings.Create(body),
        }
        for _, view in pairs(Window.views) do view:Hide() end
    end
end

local function updateNavigation()
    for key, view in pairs(Window.views) do
        local active = key == Window.active
        view:SetShown(active)
        local button = Window.tabs[key]
        button.active = active
        button.fill, button.edge = active and "logo" or "header", active and "accent" or "line"
        button.label.tint = active and "accent" or "muted"
        button:SetEnabled(not setupBlocks(key))
        W.Paint(button)
    end
end

local function switch(name, mode)
    if not Window.frame then build() end
    W.CloseMenu()
    mode = mode or "full"
    local essential = mode == "essential"
    if Window.mode ~= mode then
        if not (essential and Window.essentialBody or not essential and Window.fullBody) then createBody(mode) end
        Window.mode = mode
        if Window.essentialBody then Window.essentialBody:SetShown(essential) end
        if Window.fullBody then Window.fullBody:SetShown(not essential) end
        Window.layout()
    end
    if essential then Window.active = "essential"
    else
        Window.active = Window.views[name] and name or "calendar"
        updateNavigation()
    end
    TTR.SyncIndicator.Refresh()
    Window.frame:Show()
    return essential and Window.essential or Window.views[Window.active]
end

function Window.Show(name)
    if not TTR.character then return end
    if preferredMode() == "essential" then
        local tab = name == "availability" and "availability" or "events"
        return TTR.Essential.Open(switch(nil, "essential"), tab)
    end
    name = name or "calendar"
    if setupBlocks(name) then name = "availability"
    elseif name == "events" then name = "raids" end
    local view = switch(name)
    if Window.active == "calendar" then TTR.Calendar.Open(view)
    elseif Window.active == "availability" then TTR.Availability.Open(view)
    elseif Window.active == "raids" then TTR.Raids.Open(view)
    else TTR.Settings.Refresh(view) end
end

function Window.ShowRaid(raid)
    if not TTR.character then return end
    if not TTR.Instances.IsRaid(raid) then return Window.Show("calendar") end
    if preferredMode() == "essential" then
        return TTR.Essential.Open(switch(nil, "essential"), "events", raid.id)
    end
    if TTR.Availability.NeedsSetup() then return Window.Show("availability") end
    local day = TTR.TimeZone.Local(TTR.TimeZone.Current(), raid.day * 1440 + raid.start)
    TTR.Calendar.Open(switch("calendar"), day, raid.id)
end

local function showInPreferredMode()
    local essential = Window.mode == "essential" and Window.essential
    if Window.active == "availability" or essential and essential.sidebarTab == "availability" then
        return Window.Show("availability")
    end
    local calendar = Window.active == "calendar" and Window.views.calendar
    local view = essential or calendar
    local raid = view and TTR.guildData and TTR.guildData.raids[view.selectedRaid]
    Window.ShowRaid(raid)
end

function Window.SetMode(mode, name)
    if not TTR.character then return end
    TTR.character.windowMode = mode
    if name then Window.Show(name)
    else showInPreferredMode() end
end

function Window.OpenProposal(day, start, duration, instant)
    if TTR.Availability.NeedsSetup() then return Window.Show("availability") end
    TTR.Raids.Open(switch("raids"), day, start, duration, instant)
end

function Window.EditRaid(raid)
    if not TTR.Events.CanManage(raid) then return end
    if TTR.Availability.NeedsSetup() then return Window.Show("availability") end
    TTR.Raids.OpenEdit(switch("raids"), raid)
end

function Window.Toggle()
    if Window.frame and Window.frame:IsShown() then Window.frame:Hide()
    else Window.Show("calendar") end
end

function Window.RequestRefresh()
    if not Window.frame or not Window.frame:IsShown() or Window.pending then return end
    Window.pending = true
    C_Timer.After(0, function()
        Window.pending = nil
        if not Window.frame:IsShown() then return end
        if preferredMode() ~= Window.mode then return showInPreferredMode() end
        local key = Window.active
        if key == "essential" then return TTR.Essential.Refresh(Window.essential) end
        if setupBlocks(key) then return Window.Show("availability") end
        local view = Window.views[key]
        if key == "availability" then
            updateNavigation()
            TTR.Availability.Refresh(view)
        elseif key == "calendar" then TTR.Calendar.Refresh(view)
        elseif key == "raids" then TTR.Raids.Refresh(view)
        elseif key == "settings" then TTR.Settings.Refresh(view) end
    end)
end
