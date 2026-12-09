--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ObjectAssign(target, ...)
    local sources = {...}
    for i = 1, #sources do
        local source = sources[i]
        for key in pairs(source) do
            target[key] = source[key]
        end
    end
    return target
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
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local Tower = ____dota.Tower
local UnitType = ____dota.UnitType
local ____lane_read = require(GetScriptDirectory().."/FunLib/humaniser/lane_read")
local IsLaneCreepName = ____lane_read.IsLaneCreepName
--- judgement: lane creeps count this far past the tower's attack range from it (hulls: a creep's edge is in range before its centre).
____exports.HullSlack = 150
--- judgement: a `since` memo not refreshed for this long (no hero of the team asked) is not trusted: the next sighting of creeps starts a new run.
local Stale = 2
--- The lane's towers, tier 1 to 3 (base towers are not a lane's).
local LANES = {{Tower.Top1, Tower.Top2, Tower.Top3}, {Tower.Mid1, Tower.Mid2, Tower.Mid3}, {Tower.Bot1, Tower.Bot2, Tower.Bot3}}
--- Stored: per team and tower id, the run of creeps at the tower (`since`).
local seen = {}
local frames = {}
function ____exports.ResetCache()
    for k in pairs(seen) do
        seen[k] = nil
    end
    for k in pairs(frames) do
        frames[k] = nil
    end
end
local function dist2(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
local function live(u)
    return u ~= nil and u ~= nil and not u:IsNull() and u:IsAlive()
end
--- The lane's lowest standing enemy tower, its id and tier (1 to 3).
local function lowestStanding(enemy, lane)
    do
        local i = 0
        while i < #lane do
            local u = GetTower(enemy, lane[i + 1])
            if live(u) then
                return {u, lane[i + 1], i + 1}
            end
            i = i + 1
        end
    end
    return nil
end
local function readOf(team, u, id, tier, mine, now)
    local at = u:GetLocation()
    local range = u:GetAttackRange()
    local creeps = 0
    for ____, c in ipairs(mine) do
        if dist2(
            c:GetLocation(),
            at
        ) <= range + ____exports.HullSlack then
            creeps = creeps + 1
        end
    end
    local key = (tostring(team) .. ":") .. tostring(id)
    local m = seen[key]
    if m == nil then
        m = {at = now, had = false, since = nil}
        seen[key] = m
    end
    local ____temp_0
    if now - m.at <= Stale then
        ____temp_0 = m.had
    else
        ____temp_0 = false
    end
    local prior = ____temp_0
    if creeps > 0 and not prior then
        m.since = now
    end
    if creeps == 0 then
        m.since = nil
    end
    m.had = creeps > 0
    m.at = now
    local tgt = u:GetAttackTarget()
    return {
        id = id,
        tier = tier,
        unit = u,
        at = at,
        range = range,
        open = not u:IsInvulnerable() and not u:HasModifier("modifier_fountain_glyph"),
        creeps = creeps,
        since = m.since,
        on = tgt ~= nil and tgt ~= nil and not tgt:IsNull() and tgt or nil
    }
end
local function scan(team, now)
    local enemy = team == 2 and 3 or 2
    local mine = {}
    for ____, c in ipairs(GetUnitList(UnitType.AlliedCreeps) or ({})) do
        if c:IsAlive() and IsLaneCreepName(c:GetUnitName()) then
            mine[#mine + 1] = c
        end
    end
    local out = {}
    for ____, lane in ipairs(LANES) do
        local low = lowestStanding(enemy, lane)
        if low ~= nil then
            out[#out + 1] = readOf(
                team,
                low[1],
                low[2],
                low[3],
                mine,
                now
            )
        end
    end
    return out
end
--- The lowest standing enemy tower of each enemy lane of `team` (our side's view), one copy for each asker.
function ____exports.Of(team)
    local now = DotaTime()
    local f = frames[team]
    if f == nil or f.t ~= now then
        f = {
            t = now,
            list = scan(team, now)
        }
        frames[team] = f
    end
    return __TS__ArrayMap(
        f.list,
        function(____, t) return __TS__ObjectAssign({}, t) end
    )
end
--- One tower by id as it reads now (the verb's each-frame re-read); undefined when it has fallen.
function ____exports.ById(team, id)
    for ____, t in ipairs(____exports.Of(team)) do
        if t.id == id then
            return t
        end
    end
    return nil
end
return ____exports
