local _, TTR = ...
local W, Theme = TTR.W, TTR.Theme
local Carousel = {}
TTR.EventCarousel = Carousel

local maxDots, diameter, gap = 9, 7, 7

function Carousel.Create(parent, width, onStep, useCounter)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, 28)
    bar.previous = W.IconButton(bar, 24, 24, "Left", function() onStep(-1) end, "Previous event", "quiet")
    bar.next = W.IconButton(bar, 24, 24, "Right", function() onStep(1) end, "Next event", "quiet")
    bar.position = W.Text(bar, "", 10, "muted")
    bar.useCounter = useCounter
    if useCounter then
        bar.position:SetPoint("CENTER", bar, "CENTER")
    else
        bar.position:SetPoint("LEFT", bar.next, "RIGHT", 12, 0)
    end
    bar.dots = {}
    for index = 1, maxDots do bar.dots[index] = W.Dot(bar, 0, 0, diameter, "muted") end
    bar:Hide()
    return bar
end

function Carousel.Update(bar, index, total)
    bar:SetShown(total > 1)
    if total < 2 then return end

    local overflow = total > maxDots
    local counterOnly = overflow and bar.useCounter
    local visible = counterOnly and 0 or math.min(total, maxDots)
    local first = math.max(1, math.min(index - math.floor(visible / 2), total - visible + 1))
    local width = counterOnly and 68 or visible * diameter + (visible - 1) * gap
    local left = (bar:GetWidth() - width) / 2
    W.At(bar.previous, bar, left - bar.previous:GetWidth() - 12, 2)
    W.At(bar.next, bar, left + width + 12, 2)
    for slot, dot in ipairs(bar.dots) do
        local shown = slot <= visible
        dot:SetShown(shown)
        if shown then
            local active = first + slot - 1 == index
            local size = active and diameter + 2 or diameter
            dot:SetSize(size, size)
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", bar, "LEFT", left + (slot - 1) * (diameter + gap) + diameter / 2, 0)
            dot.tint = active and "accent" or "muted"
            dot:SetVertexColor(Theme.RGB(dot.tint))
        end
    end
    bar.position:SetShown(overflow)
    bar.position:SetText(string.format(counterOnly and "%d of %d" or "%d / %d", index, total))
end
