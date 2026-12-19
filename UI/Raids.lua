local _, TTR = ...
local W, Date, Guild, Sync, Instances = TTR.W, TTR.Date, TTR.Guild, TTR.Sync, TTR.Instances
local Zone = TTR.TimeZone
local Raids = {}
TTR.Raids = Raids

local lengths = W.DurationOptions

local function selectedInstant(view)
    local day, start = view.date.value, view.start.value
    if not day then return end
    if view.originalInstant and day == view.originalDay and start == view.originalStart then return view.originalInstant end
    return Zone.Absolute(view.zone, day, start)
end

local function showRows(view)
    local last = math.max(1, #view.matches - #view.rows + 1)
    view.offset = math.max(1, math.min(view.offset, last))
    for index, row in ipairs(view.rows) do
        local activity = view.matches[view.offset + index - 1]
        local selected = Instances.SameVariant(activity, view.activity)
        row.activity = activity
        row:SetShown(activity ~= nil)
        if activity then
            row.label:SetText(activity.name)
            row.size:SetText(activity.size and (activity.size .. " players") or "")
            W.Color(row.size, selected and "accent" or "muted")
            row.fill, row.edge = selected and "logo" or "field", selected and "selected" or "fieldEdge"
            row.check:SetShown(selected and true or false)
            W.Paint(row)
        end
    end
    view.empty:SetShown(#view.matches == 0)
    view.previous:SetEnabled(view.offset > 1)
    view.next:SetEnabled(view.offset < last)
    view.position:SetText(#view.matches == 0 and "" or string.format("%d–%d / %d", view.offset,
        math.min(#view.matches, view.offset + #view.rows - 1), #view.matches))
end

local function filter(view)
    local term = TTR.Trim(view.search:GetText()):lower()
    view.matches, view.offset = {}, 1
    view.catalogCount = #view.instances
    for _, activity in ipairs(view.instances) do
        if Instances.Label(activity):lower():find(term, 1, true) then
            view.matches[#view.matches + 1] = activity
        end
    end
    showRows(view)
end

local function loadRaids(view)
    view.instances = Instances.List()
    if view.search:GetText() ~= "" then view.search:SetText("") end
    filter(view)
    if view.activity then
        for index, activity in ipairs(view.matches) do
            if Instances.SameVariant(activity, view.activity) then view.offset = index; break end
        end
        showRows(view)
    end
    Raids.Refresh(view)
end

function Raids.Create(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    view.rows, view.instances, view.matches, view.offset = {}, {}, {}, 1
    local right = parent:GetWidth() - 22
    local listWidth, listHeight = 596, 244
    local rowWidth, sizeWidth = listWidth - 44, 82
    local artLeft = 22 + listWidth + 18
    local artWidth = right - artLeft

    view.title = W.Caption(view, "Create raid", 22, 16, 28, "heading", nil, "display")
    view.search = W.At(W.Edit(view, listWidth, 28, 80), view, 22, 77)
    view.search:SetTextInsets(28, 8, 0, 0)
    local searchIcon = W.Icon(view.search, "Search", 16, "muted")
    searchIcon:SetPoint("LEFT", view.search, "LEFT", 7, 0)
    local placeholder = W.Caption(view.search, "Search raids", 28, 7, 12, "muted")
    view.search:SetScript("OnTextChanged", function(self)
        placeholder:SetShown(self:GetText() == "")
        filter(view)
    end)
    local list = W.At(W.Panel(view, listWidth, listHeight, "field", "card", "fieldEdge"), view, 22, 113)
    list:EnableMouseWheel(true)
    local function step(amount)
        view.offset = view.offset + amount
        showRows(view)
    end
    list:SetScript("OnMouseWheel", function(_, delta) step(-delta) end)
    for index = 1, 7 do
        local row = W.At(W.Button(list, rowWidth, 30, "", function(self)
            if not Instances.SameVariant(self.activity, view.activity) then view.activity = self.activity end
            showRows(view)
            Raids.Refresh(view)
        end, false, "field"), list, 5, 5 + (index - 1) * 34)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", list:GetScript("OnMouseWheel"))
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", 9, 0)
        row.label:SetWidth(rowWidth - sizeWidth - 49)
        row.label:SetMaxLines(1)
        row.label:SetWordWrap(false)
        row.size = W.Text(row, "", 11, "muted", sizeWidth, "semibold")
        row.size:SetPoint("RIGHT", row, "RIGHT", -30, 0)
        row.size:SetJustifyH("RIGHT")
        row.check = W.Icon(row, "Check", 14, "accent")
        row.check:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        view.rows[index] = row
    end
    view.previous = W.At(W.IconButton(list, 25, 28, "Up", function() step(-#view.rows) end, "Previous raids"),
        list, listWidth - 32, 6)
    view.next = W.At(W.IconButton(list, 25, 28, "Down", function() step(#view.rows) end, "Next raids"),
        list, listWidth - 32, listHeight - 34)
    view.empty = W.Caption(list, "No matching raids.", 13, 14, 12, "muted")
    view.selection = W.Caption(view, "", 22, 366, 12, "accent", 450, "semibold")
    view.selection:SetMaxLines(1)
    view.position = W.Text(view, "", 11, "muted")
    view.position:SetPoint("TOPRIGHT", view, "TOPLEFT", 22 + listWidth, -367)

    W.Caption(view, "Date", 22, 408, 11, "muted")
    view.date = W.At(TTR.DatePicker.Field(view, 246, 32, function() Raids.Refresh(view) end), view, 22, 426)
    W.Caption(view, "Start time", 280, 408, 11, "muted")
    view.start = W.At(TTR.TimePicker.Field(view, 125, 32, function() Raids.Refresh(view) end), view, 280, 426)
    W.Caption(view, "Duration", 417, 408, 11, "muted")
    view.duration = W.At(W.Choices(view, lengths, 48, 31, 6, function() Raids.Refresh(view) end), view, 417, 426)
    view.duration:SetValue(180)

    local box = W.At(W.Panel(view, artWidth, 381, "card", "card", "cardEdge"), view, artLeft, 77)
    view.art = W.InstanceArt(box, 1)
    W.Caption(box, "Availability forecast", 18, 19, 20, "text", nil, "bold")
    view.time = W.Caption(box, "", 18, 63, 15, "text", artWidth - 36)
    view.count = W.Caption(box, "", 18, 104, 44, "accent", nil, "bold")
    W.Caption(box, "potential attendees", 116, 122, 13, "text")
    W.Line(box, 18, 175, artWidth - 36, 1, "line")
    W.Caption(box, "High / certain", 18, 195, 13, "text")
    W.Caption(box, "Low / medium", 18, 234, 13, "text")
    W.Caption(box, "No availability submitted", 18, 273, 13, "text")
    view.high = W.Text(box, "", 12, "text", nil, "semibold")
    view.high:SetPoint("TOPRIGHT", box, "TOPRIGHT", -18, -195)
    view.low = W.Text(box, "", 12, "text", nil, "semibold")
    view.low:SetPoint("TOPRIGHT", box, "TOPRIGHT", -18, -234)
    view.missing = W.Text(box, "", 12, "text", nil, "semibold")
    view.missing:SetPoint("TOPRIGHT", box, "TOPRIGHT", -18, -273)
    view.status = W.Status(view, 22, 548, 620)

    W.Line(view, 22, 515, right - 22, 1, "line")
    W.At(W.Button(view, 124, 32, "Back to calendar", function() TTR.Window.Show("calendar") end, false, "quiet"),
        view, right - 266, 534)
    view.publish = W.At(W.Button(view, 134, 32, "Publish proposal", function()
        local activity = view.activity
        if not activity then return end
        local instant = selectedInstant(view)
        if not instant then return end
        local day, start = math.floor(instant / 1440), instant % 1440
        local raid, problem
        if view.editing then
            raid, problem = Sync.EditRaid(view.editing.id, activity.name, day, start,
                view.duration.value, activity, view.editing)
        else
            raid, problem = Sync.Propose(activity.name, day, start, view.duration.value, activity)
        end
        if not raid then view.status:SetText(problem); return end
        if view.editing then TTR.CalendarPublisher.Publish(raid, true) end
        view.search:ClearFocus()
        view.editing = nil
        TTR.Window.ShowRaid(raid)
    end, true), view, right - 134, 534)
    return view
end

function Raids.Open(view, day, start, duration, instant)
    local wasEditing = view.editing ~= nil
    local zone = Zone.Current()
    local zoneChanged = view.zone ~= zone
    view.zone = zone
    view.editing = nil
    if day or not view.loaded or wasEditing or zoneChanged then
        day = day or Zone.Today(zone) + 1
        view.originalDay, view.originalStart, view.originalInstant = day, start, instant
        view.date:SetValue(day)
        view.start:SetValue(start or 1200)
        view.duration:SetValue(duration or 180)
    end
    if not view.loaded or wasEditing then
        view.loaded = true
        if wasEditing then view.activity = nil end
        loadRaids(view)
    else
        view.instances = Instances.List()
        if view.catalogCount ~= #view.instances then filter(view) end
        Raids.Refresh(view)
    end
end

function Raids.OpenEdit(view, raid)
    view.editing = TTR.Events.Version(raid)
    view.loaded = true
    view.zone = Zone.Current()
    view.activity = Instances.ForRaid(raid)
    view.originalInstant = raid.day * 1440 + raid.start
    view.originalDay, view.originalStart = Zone.Local(view.zone, view.originalInstant)
    view.date:SetValue(view.originalDay)
    view.start:SetValue(view.originalStart)
    view.duration:SetValue(raid.duration)
    loadRaids(view)
end

function Raids.Refresh(view)
    view.start:SetValue(view.start.value)
    local data = TTR.guildData
    local allowed = Guild.CanSchedule(Guild.me)
    local editing = view.editing
    local event = editing and data and data.raids[editing.id]
    local instant = selectedInstant(view)
    local _, shown = Zone.Local(view.zone, instant or 0)
    local skippedHour = instant and shown ~= view.start.value
    local activity = view.activity
    view.title:SetText(editing and "Edit raid" or "Create raid")
    view.publish.label:SetText(editing and "Save changes" or "Publish proposal")
    view.art:SetActivity(activity)
    view.selection:SetText(activity and Instances.Label(activity) or "Select a raid from the list.")
    local problem
    if not allowed then
        problem = Guild.me and "Your guild rank cannot manage events." or "Join a guild to create events."
    elseif editing and not TTR.Events.CanManage(event) then
        problem = "This event is unavailable for editing."
    elseif editing and not TTR.Events.Matches(event, editing) then
        problem = "This event has changed. Reopen it before editing."
    elseif skippedHour then
        problem = "This time is skipped when clocks change. Choose another start time."
    end
    view.publish:SetEnabled(not problem and activity ~= nil)
    view.status:SetText(problem or "")

    local result = instant and not skippedHour and data and TTR.Planner.Day(math.floor(instant / 1440), view.duration.value,
        Guild.raidMembers, data.profiles, TTR.Now(), instant % 1440)
    view.time:SetText(skippedHour and "Choose another start time." or
        instant and Date.StartAndDuration(shown, view.duration.value) or "Choose a date.")
    view.count:SetText(result and tostring(result.count) or "—")
    view.high:SetText(result and tostring(result.high) or "—")
    view.low:SetText(result and tostring(result.count - result.high) or "—")
    view.missing:SetText(result and tostring(result.missing) or "—")
end
