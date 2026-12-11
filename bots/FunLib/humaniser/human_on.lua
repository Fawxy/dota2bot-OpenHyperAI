--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
--- A teammate this close to a creep is on it (judgement: a melee core's step-in and swing).
____exports.REACH = 800
function ____exports.HumanOn(m, creep)
    if m:IsBot() or not m:IsAlive() or creep == nil or not creep:IsAlive() then
        return false
    end
    return m:GetAttackTarget() == creep or GetUnitToUnitDistance(m, creep) <= ____exports.REACH
end
return ____exports
