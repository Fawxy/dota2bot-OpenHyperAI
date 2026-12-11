--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local EnemyReach = require(GetScriptDirectory().."/FunLib/humaniser/enemy_reach")
____exports.SETTINGS = {Lure = 300, LureHp = 0.5, Radius = 1600}
--- Whether our lane creep `c` is the lure of `enemy`, standing at `at`.
function ____exports.Near(c, enemy, at)
    local p = c:GetLocation()
    if p == nil or p == nil then
        return false
    end
    local d = math.sqrt((p.x - at.x) * (p.x - at.x) + (p.y - at.y) * (p.y - at.y))
    return c:GetHealth() < ____exports.SETTINGS.LureHp * c:GetMaxHealth() and d <= EnemyReach.Attack(enemy, c) + ____exports.SETTINGS.Lure
end
--- The first of our lane creeps near `bot` that is `enemy`'s lure, or undefined.
function ____exports.Of(bot, enemy)
    local at = enemy:GetLocation()
    if at == nil or at == nil then
        return nil
    end
    for ____, c in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.Radius, false) or ({})) do
        if c:IsAlive() and ____exports.Near(c, enemy, at) then
            return c
        end
    end
    return nil
end
return ____exports
