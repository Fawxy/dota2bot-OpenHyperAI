--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local Team = ____dota.Team
local UnitType = ____dota.UnitType
--- Player ids asked (threat.ts walks the same range).
local MAX_PLAYER_ID = 23
--- 0 when no enemy hero damaged `unit` within `window` seconds; 1 when an enemy player's units did (`WasRecentlyDamagedByPlayer`: needs no
-- handle, so a hero out of sight counts); 2 when only a listed enemy hero did (`WasRecentlyDamagedByHero`, the visible ones).
function ____exports.By(unit, window)
    if not unit:WasRecentlyDamagedByAnyHero(window) then
        return 0
    end
    local team = unit:GetTeam()
    do
        local pid = 0
        while pid <= MAX_PLAYER_ID do
            do
                local __continue4
                repeat
                    local t = GetTeamForPlayer(pid)
                    if t == team or t ~= Team.Radiant and t ~= Team.Dire then
                        __continue4 = true
                        break
                    end
                    if unit:WasRecentlyDamagedByPlayer(pid, window) then
                        return 1
                    end
                    __continue4 = true
                until true
                if not __continue4 then
                    break
                end
            end
            pid = pid + 1
        end
    end
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        if unit:WasRecentlyDamagedByHero(e, window) then
            return 2
        end
    end
    return 0
end
function ____exports.Recent(unit, window)
    return ____exports.By(unit, window) > 0
end
return ____exports
