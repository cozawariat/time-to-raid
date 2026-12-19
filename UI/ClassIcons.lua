local _, TTR = ...
local ClassIcons = {}
TTR.ClassIcons = ClassIcons

function ClassIcons.Create(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    return icon
end

function ClassIcons.SetClass(icon, class)
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    icon:SetShown(coords and true or false)
    if coords then icon:SetTexCoord(unpack(coords)) end
end
