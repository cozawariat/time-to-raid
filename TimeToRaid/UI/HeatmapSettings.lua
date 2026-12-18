local _, TTR = ...
local W, Scoring = TTR.W, TTR.HeatmapScoring
local Settings = {}
TTR.HeatmapSettings = Settings

local function load(panel)
    local scores = Scoring.Current()
    for level, field in ipairs(panel.weights) do field:SetText(tostring(scores.weights[level])) end
    panel.priority:SetText(tostring(scores.priority))
end

local function pointField(panel, caption, x)
    W.Caption(panel, caption, x, 42, 11, "muted", nil, "semibold")
    return W.At(W.Edit(panel, 72, 27, #tostring(Scoring.MaxPoints)), panel, x, 58)
end

function Settings.Create(parent, width)
    local panel = W.Panel(parent, width, 114, "panel", "card")
    W.Caption(panel, "Heatmap scoring", 13, 12, 15, "text", nil, "semibold")
    panel.weights = {}
    for level = 1, #TTR.Likelihoods do
        panel.weights[level] = pointField(panel, TTR.Likelihoods[level], 13 + (level - 1) * 94)
    end
    panel.priority = pointField(panel, "Prio bonus", 13 + #TTR.Likelihoods * 94)
    W.Tooltip(panel.priority, "Added once per available Tank or Healer when Prio is on.")
    panel.notice = W.Status(panel, 13, 93, width - 26)
    panel.restore = W.At(W.Button(panel, 119, 27, "Restore defaults", function()
        Scoring.Reset()
        load(panel)
        panel.notice:SetText("Default points restored.")
    end, false, "quiet"), panel, width - 248, 58)
    panel.save = W.At(W.Button(panel, 104, 27, "Save points", function()
        local weights = {}
        for level, field in ipairs(panel.weights) do weights[level] = field:GetText() end
        if Scoring.Save(weights, panel.priority:GetText()) then
            load(panel)
            panel.notice:SetText("Heatmap points saved.")
        else
            panel.notice:SetText(string.format("Enter whole numbers between 0 and %d.", Scoring.MaxPoints))
        end
    end, true), panel, width - 117, 58)
    load(panel)
    return panel
end
