--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
--- A teammate this close to a creep is on it (judgement: a melee core's step-in and swing).
____exports.REACH = 800
function ____exports.IsHumanPid(pid)
    return pid >= 0 and not IsPlayerBot(pid)
end
--- A hero a human controls (its illusions are not).
function ____exports.IsHuman(u)
    return not u:IsIllusion() and ____exports.IsHumanPid(u:GetPlayerID())
end
--- A human teammate is on a creep: it is attacking it, or it is alive within `REACH` of it. A human writes neither our claims nor
-- Valve's laning claim, so this is the only way a bot reads that the creep is the human's. Read by the creep row (`FreeFor`) and the
-- hands-off row.
function ____exports.HumanOn(m, creep)
    if not ____exports.IsHuman(m) or not m:IsAlive() or creep == nil or not creep:IsAlive() then
        return false
    end
    return m:GetAttackTarget() == creep or GetUnitToUnitDistance(m, creep) <= ____exports.REACH
end
return ____exports
