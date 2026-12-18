local _, TTR = ...
local RoleIcons = { Order = { "HEALER", "TANK", "DAMAGER" } }
TTR.RoleIcons = RoleIcons

local atlases = { HEALER = "roleicon-tiny-healer", TANK = "roleicon-tiny-tank", DAMAGER = "roleicon-tiny-dps" }

function RoleIcons.Create(parent, role, size)
    local icon = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    icon:SetAtlas(atlases[role])
    icon:SetSize(size, size)
    return icon
end

function RoleIcons.Label(selection)
    local names = {}
    for _, role in ipairs(RoleIcons.Order) do
        if selection and selection[role] then names[#names + 1] = TTR.RoleNames[role] end
    end
    return #names > 0 and table.concat(names, ", ") or "No roles declared"
end
