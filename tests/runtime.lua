local Runtime = { now = 1800057600, roster = {}, clients = {}, tasks = {}, ticks = {} }

local methods = {}
local function object(kind, parent)
    return setmetatable({ kind = kind, parent = parent, shown = true, enabled = true, scripts = {}, children = {} }, { __index = methods })
end

for name in string.gmatch([[
    ClearAllPoints SetPoint SetAllPoints SetBackdrop SetBackdropColor SetBackdropBorderColor SetJustifyH SetJustifyV
    SetTextColor SetFontObject SetTextInsets SetAutoFocus SetMaxLetters ClearFocus SetFocus SetMaxLines SetWordWrap
    EnableMouse EnableMouseWheel SetClampedToScreen SetMovable RegisterForDrag StartMoving StopMovingOrSizing SetFrameStrata
    SetAlpha SetColorTexture SetOwner AddLine SetVertexColor SetRotation HighlightText LockHighlight UnlockHighlight
]], "%S+") do methods[name] = function() end end

function methods:SetPoint(...)
    self.anchor = { ... }
end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetWidth(value) self.width = value end
function methods:SetHeight(value) self.height = value end
function methods:SetTexture(value) self.texture = value end
function methods:SetTexCoord(...) self.texCoords = { ... } end
function methods:SetAtlas(value) self.atlas = value end
function methods:SetNormalAtlas(value) self.normalAtlas = value end
function methods:SetPushedAtlas(value) self.pushedAtlas = value end
function methods:SetHighlightAtlas(value) self.highlightAtlas = value end
function methods:SetNormalTexture(value) self.normalTexture = value end
function methods:SetPushedTexture(value) self.pushedTexture = value end
function methods:SetHighlightTexture(value) self.highlightTexture = value end
function methods:GetWidth() return self.width or 0 end
function methods:GetHeight() return self.height end
function methods:SetScale(value) self.scale = value end
function methods:GetEffectiveScale()
    return (self.scale or 1) * (self.parent and self.parent:GetEffectiveScale() or 1)
end
function methods:SetOrientation(value) self.orientation = value end
function methods:SetThumbTexture(texture) self.thumbTexture = texture end
function methods:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
function methods:SetValueStep(value) self.valueStep = value end
function methods:SetObeyStepOnDrag(value) self.obeyStepOnDrag = value end
function methods:IsDraggingThumb() return self.draggingThumb == true end
function methods:SetValue(value, userInput)
    local nextValue = math.max(self.minimum, math.min(value, self.maximum))
    if nextValue == self.value then return end
    self.value = nextValue
    local handler = self.scripts.OnValueChanged
    if handler then handler(self, nextValue, userInput == true) end
end
function methods:GetCenter() return self.x or 610, self.y or 450 end
function methods:SetFrameLevel(value) self.level = value end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFont(file, height, flags)
    assert(type(file) == "string" and type(height) == "number" and type(flags) == "string",
        "SetFont requires a font file, height, and explicit flags")
    if self.rejectAddonFont and file:find("TimeToRaid", 1, true) then error("Invalid font asset") end
    self.font, self.fontFlags = file, flags
    return true
end
function methods:SetText(value)
    self.text = value
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text or "" end
function methods:SetScript(event, handler) self.scripts[event] = handler end
function methods:GetScript(event) return self.scripts[event] end
function methods:SetOwner(owner)
    self.owner, self.lines, self.doubleLines = owner, {}, {}
end
function methods:IsOwned(owner) return self.owner == owner end
function methods:AddLine(line) self.lines[#self.lines + 1] = line end
function methods:AddDoubleLine(left, right) self.doubleLines[#self.doubleLines + 1] = { left, right } end
function methods:HookScript(event, handler)
    local previous = self.scripts[event]
    self.scripts[event] = function(self, ...)
        if previous then previous(self, ...) end
        handler(self, ...)
    end
end
function methods:RegisterEvent(event)
    self.events = self.events or {}
    self.events[event] = true
end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:IsShown() return self.shown end
function methods:SetShown(shown)
    if shown then self:Show() else self:Hide() end
end
function methods:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:IsEnabled() return self.enabled end
function methods:SetEnabled(enabled)
    self.enabled = enabled
    local handler = self.scripts[enabled and "OnEnable" or "OnDisable"]
    if handler then handler(self) end
end
function methods:SetChecked(value) self.checked = value and true or false end
function methods:GetChecked() return self.checked == true end
function methods:Click()
    if not self.enabled then return end
    if self.kind == "CheckButton" then self:SetChecked(not self:GetChecked()) end
    if self.scripts.OnClick then self.scripts.OnClick(self) end
end
function methods:CreateFontString() return object("fontstring", self) end
function methods:CreateTexture() return object("texture", self) end

function Runtime.Member(id, name, rank, index)
    local member = { id = id, name = name, rank = rank, index = index, level = 60, class = "MAGE", online = true }
    Runtime.roster[#Runtime.roster + 1] = member
    return member
end

local function send(client, prefix, message, channel, target)
    assert(#message <= 240 and not message:find("%z"), "Invalid addon message")
    for _, peer in ipairs(Runtime.clients) do
        if client ~= peer and peer.member.online and
            (channel == "GUILD" or channel == "WHISPER" and peer.member.name == target) then
            peer.namespace.Sync.Receive(prefix, message, channel, client.member.name)
        end
    end
    return 0
end

function Runtime.Client(member, saved)
    local env = setmetatable({ TimeToRaidDB = saved }, { __index = _G })
    env._G = env
    local ns = {}
    local client = { member = member, namespace = ns, env = env, frames = {} }
    local function frame(kind, name, parent)
        local result = object(kind, parent)
        if name then env[name] = result end
        if parent then parent.children[#parent.children + 1] = result end
        client.frames[#client.frames + 1] = result
        return result
    end
    env.CreateFrame = frame
    env.UIParent = frame("Frame")
    env.UIParent:SetSize(1220, 900)
    env.MinimapCluster = frame("Frame", nil, env.UIParent)
    env.MinimapCluster.IndicatorFrame = frame("Frame", nil, env.MinimapCluster)
    env.GameTooltip = frame("Frame")
    env.GameFontNormal = { GetFont = function() return "Fonts/FRIZQT__.TTF", 12, "OUTLINE" end }
    env.GameFontHighlightSmall = env.GameFontNormal
    env.SlashCmdList, env.UISpecialFrames = {}, {}
    env.GetServerTime = function() return Runtime.now end
    env.IsShiftKeyDown = function() return env.shiftHeld == true end
    env.date = os.date
    env.unpack = unpack or table.unpack
    env.UnitGUID = function() return member.id end
    env.IsInGuild = function() return member.online end
    env.C_Club = { GetGuildClubId = function() return 7821 end }
    env.C_GuildInfo = { GuildRoster = function() end }
    env.GetNumGuildMembers = function() return #Runtime.roster end
    env.GetGuildRosterInfo = function(index)
        local guildmate = Runtime.roster[index]
        return guildmate.name, guildmate.rank, guildmate.index, guildmate.level, "", "", "", "", guildmate.online,
            0, guildmate.class, 0, 0, false, false, 0, guildmate.id
    end
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return 0 end,
        SendAddonMessage = function(...) return send(client, ...) end,
    }
    env.Enum = { RegisterAddonMessagePrefixResult = { Success = 0 }, SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3 } }
    env.C_Timer = {
        After = function(delay, cb)
            Runtime.tasks[#Runtime.tasks + 1] = { when = Runtime.now + delay, cb = cb, client = client }
        end,
        NewTicker = function(delay, cb)
            if delay < 1 then Runtime.ticks[#Runtime.ticks + 1] = { cb = cb, client = client } end
        end,
    }

    local entries = {}
    if io.open then
        local toc = assert(io.open("TimeToRaid.toc", "r"))
        for entry in toc:lines() do
            if entry:match("%.lua%s*$") then entries[#entries + 1] = entry:match("^%s*(.-)%s*$") end
        end
        toc:close()
    else
        entries = arg
    end
    for _, file in ipairs(entries) do
        local chunk
        if setfenv then
            chunk = assert(loadfile(file))
            setfenv(chunk, env)
        else
            chunk = assert(loadfile(file, "t", env))
        end
        chunk("TimeToRaid", ns)
    end
    Runtime.clients[#Runtime.clients + 1] = client
    Runtime.Event(client, "PLAYER_LOGIN")
    return client
end

function Runtime.Event(client, event, ...)
    for _, frame in ipairs(client.frames) do
        if frame.events and frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

function Runtime.Advance(seconds)
    Runtime.now = Runtime.now + (seconds or 0)
    for _ = 1, 150 do
        local tasks = Runtime.tasks
        Runtime.tasks = {}
        for _, task in ipairs(tasks) do
            if task.when > Runtime.now then Runtime.tasks[#Runtime.tasks + 1] = task
            elseif task.client.member.online then task.cb() end
        end
        for _, tick in ipairs(Runtime.ticks) do
            if tick.client.member.online then tick.cb() end
        end
    end
end

return Runtime
