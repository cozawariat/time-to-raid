local _, TTR = ...
local W = TTR.W
local Window = {}
TTR.Window = Window
local width, height, headerHeight = 1196, 728, 74
Window.MinimumScalePercent, Window.MaximumScalePercent = 60, 100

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
    local scale = math.min(percent / 100, (UIParent:GetWidth() - 24) / width, (UIParent:GetHeight() - 24) / height)
    if scale > 0 then frame:SetScale(scale) end
    TTR.NativeSkin.LayoutPortrait(frame.nativeChrome)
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
    W.Line(metal, 3, 2, width - 6, 1, "metalRim")
    W.Line(metal, 3, height - 3, width - 6, 1, "metalRim")
    W.Line(metal, 2, 3, 1, height - 6, "metalRim")
    W.Line(metal, width - 3, 3, 1, height - 6, "metalRim")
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
    local close = W.At(W.IconButton(heading, 25, 28, "Close", function() frame:Hide() end, "Close", "flat", "muted"),
        heading, width - 35, (headerHeight - 28) / 2)
    close.fill = "header"
    W.Color(close.label, "muted")
    W.Paint(close)

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 1, -(headerHeight + 1))
    body:SetSize(width - 2, height - headerHeight - 2)
    Window.views = {
        calendar = TTR.Calendar.Create(body), availability = TTR.Availability.Create(body),
        raids = TTR.Raids.Create(body), settings = TTR.Settings.Create(body),
    }
    for _, view in pairs(Window.views) do view:Hide() end
    TTR.Theme.Bind(body, function(object)
        local palette = TTR.Theme.Palette()
        local chrome = palette.native and TTR.NativeSkin.Chrome(frame)
        local native = chrome and true or false
        heading.nativeFrameless = native
        W.Paint(heading)
        Window.logo:SetShown(not native)
        Window.title:SetShown(not native)
        close:SetShown(not native)
        headerRule:SetShown(not native)
        if native then
            local leftInset, rightInset = 15, 5
            if chrome.Inset then
                chrome.Inset:SetPoint("TOPLEFT", chrome, "TOPLEFT", 5, -headerHeight - 2)
                chrome.Inset:SetPoint("BOTTOMRIGHT", chrome, "BOTTOMRIGHT", -rightInset, 6)
            end
            W.At(object, frame, leftInset, headerHeight + 7)
            object:SetScale((width - leftInset - rightInset) / object:GetWidth())
        else
            W.At(object, frame, 1, headerHeight + 1)
            object:SetScale(1)
        end
        local gap = native and 8 or 6
        local right = width - (native and 17 or 43)
        local currentHeight = palette.compactTabs and 36 or tabHeight
        local y = native and headerHeight - currentHeight or (headerHeight - currentHeight) / 2
        for index = #tabs, 1, -1 do
            local key, _, wide, compact = unpack(tabs[index])
            local button = Window.tabs[key]
            local buttonWidth = palette.compactTabs and compact or wide
            button:SetSize(buttonWidth, currentHeight)
            W.At(button, heading, right - buttonWidth, y)
            W.Paint(button)
            right = right - buttonWidth - gap
        end
    end)
    TTR.SyncIndicator.Create(frame)

    frame:SetScript("OnHide", function()
        W.CloseMenu()
        frame:StopMovingOrSizing()
    end)
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:SetScript("OnEvent", function()
        Window.RefreshScale()
        if Window.active == "settings" then Window.RequestRefresh() end
    end)
    Window.RefreshScale()
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "TimeToRaidWindow" end
    frame:Hide()
end

local function updateNavigation()
    local setup = TTR.Availability.NeedsSetup()
    for key, view in pairs(Window.views) do
        local active = key == Window.active
        view:SetShown(active)
        local button = Window.tabs[key]
        button.active = active
        button.fill, button.edge = active and "logo" or "header", active and "accent" or "line"
        button.label.tint = active and "accent" or "muted"
        button:SetEnabled(not setup or key == "availability")
        W.Paint(button)
    end
end

local function switch(name)
    if not Window.frame then build() end
    W.CloseMenu()
    Window.active = Window.views[name] and name or "calendar"
    updateNavigation()
    TTR.SyncIndicator.Refresh()
    Window.frame:Show()
    return Window.views[Window.active]
end

function Window.Show(name)
    if not TTR.character then return end
    if TTR.Availability.NeedsSetup() then name = "availability"
    elseif name == "events" then name = "raids" end
    local view = switch(name or "calendar")
    if Window.active == "calendar" then TTR.Calendar.Open(view)
    elseif Window.active == "availability" then TTR.Availability.Open(view)
    elseif Window.active == "raids" then TTR.Raids.Open(view)
    else TTR.Settings.Refresh(view) end
end

function Window.ShowRaid(raid)
    if not TTR.Instances.IsRaid(raid) then return Window.Show("calendar") end
    if TTR.Availability.NeedsSetup() then return Window.Show("availability") end
    local day = TTR.TimeZone.Local(TTR.TimeZone.Current(), raid.day * 1440 + raid.start)
    TTR.Calendar.Open(switch("calendar"), day, raid.id)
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
        local key = Window.active
        local view = Window.views[key]
        if key == "availability" then
            updateNavigation()
            TTR.Availability.Refresh(view)
        elseif key == "calendar" then TTR.Calendar.Refresh(view)
        elseif key == "raids" then TTR.Raids.Refresh(view)
        elseif key == "settings" then TTR.Settings.Refresh(view) end
    end)
end
