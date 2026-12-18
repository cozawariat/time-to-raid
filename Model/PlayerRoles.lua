local _, TTR = ...
local Roles = {}
TTR.PlayerRoles = Roles

function Roles.Copy(selection)
    local roles = {}
    if type(selection) == "table" then
        for _, role in ipairs(TTR.Roles) do
            if selection[role] == true then roles[role] = true end
        end
    elseif TTR.RoleNames[selection] then
        roles[selection] = true
    end
    return roles
end

function Roles.Selection(profile)
    if profile then return profile.roles or Roles.Copy(profile.role) end
end

function Roles.HasSelection(profile)
    local roles = Roles.Selection(profile)
    return roles ~= nil and next(roles) ~= nil
end

function Roles.Matches(profile, filter)
    local roles = Roles.Selection(profile)
    if not roles then return false end
    for role in pairs(filter) do
        if roles[role] then return true end
    end
    return false
end
