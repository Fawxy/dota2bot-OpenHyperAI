--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArraySort(self, compareFn)
    if compareFn ~= nil then
        table.sort(
            self,
            function(a, b) return compareFn(nil, a, b) < 0 end
        )
    else
        table.sort(self)
    end
    return self
end

local function __TS__ArrayMap(self, callbackfn, thisArg)
    local result = {}
    for i = 1, #self do
        result[i] = callbackfn(thisArg, self[i], i - 1, self)
    end
    return result
end
-- End of Lua Library inline imports
local ____exports = {}
local BadValue, TeamOf, OtherTeamScoped, Customize
--- Customize.Ours.Team (head-to-head scope): "radiant" or "dire" (any case) or 2 or 3 turns every Ours switch off on the other
-- team, whose contexts then run OHA's path. It scopes the Ours switches only: the older humaniser features under
-- Customize.Humaniser still run on both teams, so the other side is OHA as hosted with those on (eval-run, "Stage-close
-- head-to-head"). Unset or false: both teams; any other value raises (BadValue). The two teams run in separate VMs,
-- each knowing its own GetTeam().
function ____exports.ScopedTeam()
    local ____opt_0 = Customize.Ours
    local value = ____opt_0 and ____opt_0.Team
    if value == nil or value == nil or value == false then
        return nil
    end
    local team = TeamOf(value)
    if team == nil then
        BadValue("Team", value)
    end
    return team
end
function BadValue(key, value)
    return error(
        ((("Customize.Ours." .. key) .. ": ") .. tostring(value)) .. " is not true, false, \"radiant\" or \"dire\"",
        0
    )
end
function TeamOf(value)
    if value == 2 or value == 3 then
        return value
    end
    if type(value) ~= "string" then
        return nil
    end
    local name = string.lower(value)
    return name == "radiant" and 2 or (name == "dire" and 3 or nil)
end
function OtherTeamScoped()
    local team = ____exports.ScopedTeam()
    return team ~= nil and GetTeam() ~= team
end
--- A switch's value may name a team (the per-switch head-to-head, `--set Ours.FarmLoop=radiant`): on for that team and off,
-- not its default, for the other, so both teams run every other default and only this switch differs. Ours.Team still wins.
function ____exports.On(feature)
    if Customize.Enable == false then
        return false
    end
    if OtherTeamScoped() then
        return false
    end
    local ____opt_2 = Customize.Ours
    if ____opt_2 ~= nil then
        ____opt_2 = ____opt_2[feature]
    end
    local value = ____opt_2
    if value == nil or value == nil then
        return ____exports.DEFAULTS[feature]
    end
    local team = TeamOf(value)
    if team ~= nil then
        return GetTeam() == team
    end
    if type(value) ~= "boolean" then
        BadValue(feature, value)
    end
    return value
end
Customize = require(GetScriptDirectory().."/FunLib/custom_loader")
____exports.DEFAULTS = {
    JobChooser = false,
    RuneRotation = false,
    RuneSpawn = false,
    SupportPull = false,
    StackSight = false,
    StackLate = false,
    LaneCreeps = true,
    CreepDeny = true,
    TowerCreeps = true,
    SupportCreeps = true,
    CreepSpells = true,
    AimedCasts = true,
    TowerStay = true,
    LaneHarass = true,
    FightFirst = true,
    BusyFirst = true,
    FarmLoop = true,
    HandsOff = true,
    Threat = false,
    Retreat = false,
    MidWater = false,
    BurstReady = false,
    Sustain = false,
    ExitWindow = false,
    IdleBar = false,
    TowerRead = false,
    TripRead = false,
    ChoiceShadow = false,
    RetreatClamp = true,
    RoamGrab = false,
    EscapeTp = false,
    FightJoin = false
}
--- Every switch's value as `Name:1|0` in name order (telemetry: which arm a game ran when no --set shows it).
function ____exports.Describe()
    local names = {}
    for name in pairs(____exports.DEFAULTS) do
        names[#names + 1] = name
    end
    __TS__ArraySort(names)
    return table.concat(
        __TS__ArrayMap(
            names,
            function(____, n) return (n .. ":") .. tostring(____exports.On(n) and 1 or 0) end
        ),
        ","
    )
end
return ____exports
