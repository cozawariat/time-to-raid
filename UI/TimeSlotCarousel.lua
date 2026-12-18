local _, TTR = ...
local W, Date = TTR.W, TTR.Date
local Carousel = {}
TTR.TimeSlotCarousel = Carousel

local buttonWidth, buttonGap, arrowWidth = 50, 6, 24
local startX = arrowWidth + 8
local step = buttonWidth + buttonGap

function Carousel.Create(parent, onSelect)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(startX + TTR.Planner.MaxSlotOptions * step + arrowWidth + 2, 28)
    bar.buttons = {}

    local function move(offset)
        if bar.total > 1 then onSelect((bar.index - 1 + offset) % bar.total + 1) end
    end
    bar.previous = W.At(W.IconButton(bar, arrowWidth, 24, "Left", function() move(-1) end, "Previous time slot", "quiet"), bar, 0, 2)
    bar.next = W.IconButton(bar, arrowWidth, 24, "Right", function() move(1) end, "Next time slot", "quiet")
    for index = 1, TTR.Planner.MaxSlotOptions do
        bar.buttons[index] = W.At(W.Button(bar, buttonWidth, 24, "", function() onSelect(index) end, false, "field"),
            bar, startX + (index - 1) * step, 2)
    end
    bar.index, bar.total = 1, 0
    bar:Hide()
    return bar
end

function Carousel.Update(bar, slots, index, bestInstant)
    bar.index, bar.total = index, #slots
    bar:SetShown(#slots > 1)
    if #slots < 2 then return end
    W.At(bar.next, bar, startX + #slots * step + 2, 2)
    for page, button in ipairs(bar.buttons) do
        local slot = slots[page]
        button:SetShown(slot ~= nil)
        if slot then
            local active = page == index
            local best = slot.instant == bestInstant
            button.label:SetText(Date.Clock(slot.clock))
            button.fill = best and (active and "heat3" or "heat2") or active and "logo" or "field"
            button.edge = active and "selected" or best and "sure" or "fieldEdge"
            W.Color(button.label, best and "sure" or active and "accent" or "text")
            W.Paint(button)
        end
    end
end
