local _, TTR = ...
local Theme = { bindings = setmetatable({}, { __mode = "k" }) }
TTR.Theme = Theme

local media = "Interface\\AddOns\\TimeToRaid\\Media\\"
local default = "Graphite"
Theme.Media = media
Theme.Names = { default, "WoW Native" }
local palettes = {
    Graphite = {
        shell = "1B1C1D", panel = "232425", header = "2B2A28", sidebar = "252426", field = "121416", fieldEdge = "6F6250",
        line = "58544B", button = "383530", buttonEdge = "8D7B60", tableHead = "36322D", tableBand = "242526",
        text = "F5EEE0", heading = "F2CB82", muted = "C1B6A2", accent = "E7B963", accentText = "FFF0D7", selected = "E9C47B",
        hover = "524238", warning = "FFCD82", badge = "932D39", logo = "493723",
        chipText = "F6C2B5", outside = "1C1D1E", heatEdge = "52504A", heat1 = "343638", heat2 = "3C493F", heat3 = "405D45",
        heat4 = "427350", card = "302C28", cardEdge = "806B4E", low = "EFB195", medium = "F1D594", high = "BBDCC1",
        sure = "8FE6AE", frameEdge = "A79881", primaryEdge = "C3A06A", primary = "762E2A",
        primaryTop = "953E34", primaryBottom = "612426", metalRim = "71685A", withSerifs = true, radiusScale = 0.45,
        metal = true, compactTabs = true,
    },
    ["WoW Native"] = {
        shell = "151414", panel = "1D1B19", header = "25211B", sidebar = "201D1A", field = "171513", fieldEdge = "62533F",
        line = "4A4033", button = "33291F", buttonEdge = "8B6C46", tableHead = "332A1F", tableBand = "22201C",
        text = "F4ECE0", heading = "F8D593", muted = "CBBCA5", accent = "F0C878", accentText = "FFF5DF", selected = "F2CA81",
        hover = "504032", warning = "FFD18A", badge = "822C30", logo = "50391F",
        chipText = "F4C9B6", outside = "181715", heatEdge = "50483D", heat1 = "2D2B26", heat2 = "364339", heat3 = "3D5841",
        heat4 = "42704A", card = "28231C", cardEdge = "7A6346", low = "E9AC93", medium = "ECD290", high = "BEDEC0",
        sure = "91DFAA", frameEdge = "9D8668", primary = "77312B", primaryEdge = "C19B66", radiusScale = 0.42, native = true,
    },
}

for _, palette in pairs(palettes) do
    for name, value in pairs(palette) do
        if type(value) == "string" and #value == 6 then
            palette[name] = { tonumber(value:sub(1, 2), 16) / 255, tonumber(value:sub(3, 4), 16) / 255,
                tonumber(value:sub(5, 6), 16) / 255 }
        end
    end
    palette.radiusScale = palette.radiusScale or 1
    palette.none = { 0.58, 0.61, 0.66 }
    palette.proposed = { 1, 0.64, 0.31 }
    palette.scheduled = { 0.38, 0.67, 1 }
    palette.availabilityOverride = { 0.38, 0.57, 0.75 }
    palette.proposedBadge = { 0.49, 0.24, 0.09 }
    palette.scheduledBadge = { 0.14, 0.31, 0.57 }
    palette.success = { 0.39, 0.83, 0.52 }
    palette.primary = palette.primary or palette.accent
    palette.primaryEdge = palette.primaryEdge or palette.accent
    palette.frameEdge = palette.frameEdge or palette.line
end

function Theme.CurrentName()
    local name = TTR.db and TTR.db.theme
    return palettes[name] and name or default
end

function Theme.Palette()
    return palettes[Theme.CurrentName()]
end

function Theme.RGB(token)
    if type(token) == "table" then return token.r, token.g, token.b end
    local palette = Theme.Palette()
    return unpack(palette[token] or palette.text)
end

Theme.LikelihoodColors = { [0] = "none", "low", "medium", "high", "sure" }

function Theme.Font(style)
    local palette = Theme.Palette()
    if palette.native then
        local font = style == "display" and GameFontNormalLarge or GameFontNormal
        if font then return font:GetFont() end
    end
    if style == "display" and palette.withSerifs then return media .. "Gelasio-Bold.ttf" end
    if style == "display" or style == "bold" then return media .. "Selawik-Bold.ttf" end
    if style == "semibold" then return media .. "Selawik-Semibold.ttf" end
    return media .. "Selawik-Regular.ttf"
end

function Theme.Bind(object, update)
    Theme.bindings[object] = update
    update(object)
end

function Theme.Select(name)
    if not palettes[name] then return end
    TTR.db.theme = name
    for object, update in pairs(Theme.bindings) do update(object) end
    TTR.Changed()
end
