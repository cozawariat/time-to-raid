local _, TTR = ...
local Theme = TTR.Theme
local Skin = {}
TTR.Skin = Skin

local mask = Theme.Media .. "Round.tga"
local white = "Interface\\Buttons\\WHITE8X8"
local corners = {
    { key = "TOPLEFT",     x =  1, y = -1, u = 0,   v = 0 },
    { key = "TOPRIGHT",    x = -1, y = -1, u = 0.5, v = 0 },
    { key = "BOTTOMLEFT",  x =  1, y =  1, u = 0,   v = 0.5 },
    { key = "BOTTOMRIGHT", x = -1, y =  1, u = 0.5, v = 0.5 },
}
local sizes = {
    window = { 16, 1 }, header = { 15, 0, "top" }, sidebar = { 15, 0, "right" }, badge = { 8, 1 },
    button = { 7, 1 }, quiet = { 7, 1 }, field = { 5, 1 }, day = { 6, 1 }, logo = { 6, 0 },
    card = { 10, 1 }, table = { 10, 1 }, tableHead = { 9, 0, "top" }, flat = { 0, 0 },
    indicator = { 6, 1 }, check = { 4, 1 }, swatch = { 2, 1 },
    pill = { 12, 1 },
}

local function makeLayer(frame, order)
    local layer = {}
    for index = 1, 7 do
        local texture = frame:CreateTexture(nil, "BACKGROUND", nil, order)
        texture:SetTexture(white)
        layer[index] = texture
    end
    return layer
end

local function rect(texture, frame, left, top, right, bottom)
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
    texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -right, bottom)
end

local function layout(layer, frame, size, inset, group)
    if size < 1 then
        rect(layer[1], frame, inset, inset, inset, inset)
        layer[1]:SetTexture(white)
        layer[1]:SetTexCoord(0, 1, 0, 1)
        layer[1]:Show()
        for index = 2, 7 do layer[index]:Hide() end
        return
    end
    for index, corner in ipairs(corners) do
        local texture = layer[index]
        local rounded = not group or group == "top" and index <= 2 or group == "right" and index == 4
        texture:SetTexture(rounded and mask or white)
        if rounded then texture:SetTexCoord(corner.u, corner.u + 0.5, corner.v, corner.v + 0.5)
        else texture:SetTexCoord(0, 1, 0, 1) end
        texture:ClearAllPoints()
        texture:SetPoint(corner.key, frame, corner.key, corner.x * inset, corner.y * inset)
        texture:SetSize(size, size)
        texture:Show()
    end
    rect(layer[5], frame, inset + size, inset, inset + size, inset)
    rect(layer[6], frame, inset, inset + size, inset + size, inset + size)
    rect(layer[7], frame, inset + size, inset + size, inset, inset + size)
    for index = 5, 7 do layer[index]:Show() end
end

local function tint(layer, token)
    local r, g, b = Theme.RGB(token)
    for _, texture in ipairs(layer) do texture:SetVertexColor(r, g, b) end
end

local function tintGradient(frame, radius, top, bottom)
    local function color(at)
        return CreateColor(top[1] + (bottom[1] - top[1]) * at, top[2] + (bottom[2] - top[2]) * at,
            top[3] + (bottom[3] - top[3]) * at, 1)
    end
    local edge = radius / math.max(1, frame:GetHeight())
    local segments = radius > 0 and { { 0, edge }, { 0, edge }, { 1 - edge, 1 },
        { 1 - edge, 1 }, { 0, 1 }, { edge, 1 - edge }, { edge, 1 - edge } } or { { 0, 1 } }
    for index, segment in ipairs(segments) do
        local texture = frame.surface[index]
        texture:SetVertexColor(1, 1, 1)
        texture:SetGradient("VERTICAL", color(segment[2]), color(segment[1]))
    end
end

local function mix(color, target, amount)
    return { color[1] + (target - color[1]) * amount,
        color[2] + (target - color[2]) * amount, color[3] + (target - color[3]) * amount }
end

function Skin.Paint(frame, fill, edge)
    if TTR.NativeSkin.Paint(frame) then
        if not frame.nativePainted then
            for _, texture in ipairs(frame.stroke) do texture:Hide() end
            for _, texture in ipairs(frame.surface) do texture:Hide() end
            frame.appliedRadius, frame.appliedBorder = nil, nil
        end
        frame.nativePainted = true
        return
    end
    frame.nativePainted = nil
    local palette = Theme.Palette()
    local style = frame.skinStyle or "card"
    local geometry = sizes[style] or sizes.card
    local radius = frame.radiusOverride or math.floor(geometry[1] * palette.radiusScale + 0.5)
    local border = frame.borderOverride or geometry[2]
    if frame.appliedRadius ~= radius or frame.appliedBorder ~= border then
        if border > 0 then layout(frame.stroke, frame, radius, 0, geometry[3])
        else for _, texture in ipairs(frame.stroke) do texture:Hide() end end
        layout(frame.surface, frame, math.max(0, radius - border), border, geometry[3])
        frame.appliedRadius, frame.appliedBorder = radius, border
    end
    if border > 0 then tint(frame.stroke, edge) end
    local enabled = not frame.IsEnabled or frame:IsEnabled()
    local hover = enabled and frame.hover
    local usesGradient = (frame.beveled or fill == "primary") and CreateColor ~= nil
    if usesGradient then
        local color = palette[fill] or palette.text
        local gradient = fill == "primary" and palette.primaryTop
        local top = gradient or mix(color, 1, enabled and 0.14 or 0.05)
        local bottom = gradient and palette.primaryBottom or mix(color, 0, 0.25)
        if enabled and frame.pressed then top, bottom = mix(bottom, 0, 0.18), top
        elseif hover then top, bottom = mix(top, 1, 0.17), mix(bottom, 1, 0.09) end
        tintGradient(frame, math.max(0, radius - border), top, bottom)
    elseif frame.usesGradient then
        local color = palette[fill] or palette.text
        tintGradient(frame, math.max(0, radius - border), color, color)
    else
        tint(frame.surface, fill)
    end
    frame.usesGradient = usesGradient
    if frame.transparentRow ~= nil then
        local alpha = frame.transparentRow and not hover and 0 or 1
        for _, texture in ipairs(frame.stroke) do texture:SetAlpha(alpha) end
        for _, texture in ipairs(frame.surface) do texture:SetAlpha(alpha) end
    end
end

function Skin.Create(frame, style)
    frame.skinStyle = style
    frame.stroke = makeLayer(frame, -7)
    frame.surface = makeLayer(frame, -6)
end
