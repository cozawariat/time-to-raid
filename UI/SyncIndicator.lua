local _, TTR = ...
local W, Theme, Receipts = TTR.W, TTR.Theme, TTR.SyncReceipts
local Indicator = {}
TTR.SyncIndicator = Indicator

local function showTooltip(frame)
    if not GameTooltip:IsOwned(frame) then GameTooltip:SetOwner(frame, "ANCHOR_TOPRIGHT") end
    GameTooltip:SetText(frame.label:GetText())
    GameTooltip:AddLine(frame.detail, 1, 1, 1, true)
    GameTooltip:Show()
end

function Indicator.Refresh()
    local frame = Indicator.frame
    if not frame then return end
    local caption, color, detail = Receipts.Status()
    frame.detail = detail
    frame.label:SetText(caption)
    W.Color(frame.label, color)
    frame.dot.tint = color
    frame.dot:SetVertexColor(Theme.RGB(color))
    if GameTooltip:IsOwned(frame) then showTooltip(frame) end
end

function Indicator.Layout(window, native, eventPane)
    local frame = Indicator.frame
    frame:ClearAllPoints()
    if eventPane then
        frame:SetPoint("TOPLEFT", eventPane, "BOTTOMLEFT", 0, -6)
    else
        frame:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", native and 33 or 27, native and 19 or 10)
    end
end

function Indicator.Create(window)
    local frame = CreateFrame("Frame", nil, window)
    frame:SetSize(295, 15)
    frame:SetFrameLevel(window:GetFrameLevel() + 10)
    frame:EnableMouse(true)
    frame.dot = W.Dot(frame, 0, 5, 6, "muted")
    frame.label = W.Caption(frame, "", 12, 1, 11, "muted")
    frame:SetScript("OnEnter", showTooltip)
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    frame:SetScript("OnLeave", hideTooltip)
    frame:SetScript("OnHide", hideTooltip)
    Indicator.frame = frame
    Indicator.Refresh()
end
