local _, TTR = ...
local Scoring = { MaxPoints = 999 }
TTR.HeatmapScoring = Scoring

local defaults = { weights = { [0] = 0, 1, 2, 3, 4 }, priority = 2 }

function Scoring.Current()
    return TTR.db and TTR.db.heatmapScoring or defaults
end

function Scoring.Save(weights, priority)
    local scores = { [0] = 0 }
    for level = 1, #TTR.Likelihoods do
        scores[level] = TTR.Int(weights[level], 0, Scoring.MaxPoints)
        if scores[level] == nil then return false end
    end
    priority = TTR.Int(priority, 0, Scoring.MaxPoints)
    if priority == nil then return false end
    TTR.db.heatmapScoring = { weights = scores, priority = priority }
    return true
end

function Scoring.Reset()
    TTR.db.heatmapScoring = nil
end
