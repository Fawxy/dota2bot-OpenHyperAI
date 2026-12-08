--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__StringIncludes(self, searchString, position)
    if not position then
        position = 1
    else
        position = position + 1
    end
    local index = string.find(self, searchString, position, true)
    return index ~= nil
end

local function __TS__New(target, ...)
    local instance = setmetatable({}, target.prototype)
    instance:____constructor(...)
    return instance
end

local function __TS__Class(self)
    local c = {prototype = {}}
    c.prototype.__index = c.prototype
    c.prototype.constructor = c
    return c
end

local function __TS__ClassExtends(target, base)
    target.____super = base
    local staticMetatable = setmetatable({__index = base}, base)
    setmetatable(target, staticMetatable)
    local baseMetatable = getmetatable(base)
    if baseMetatable then
        if type(baseMetatable.__index) == "function" then
            staticMetatable.__index = baseMetatable.__index
        end
        if type(baseMetatable.__newindex) == "function" then
            staticMetatable.__newindex = baseMetatable.__newindex
        end
    end
    setmetatable(target.prototype, base.prototype)
    if type(base.prototype.__index) == "function" then
        target.prototype.__index = base.prototype.__index
    end
    if type(base.prototype.__newindex) == "function" then
        target.prototype.__newindex = base.prototype.__newindex
    end
    if type(base.prototype.__tostring) == "function" then
        target.prototype.__tostring = base.prototype.__tostring
    end
end

local Error, RangeError, ReferenceError, SyntaxError, TypeError, URIError
do
    local function getErrorStack(self, constructor)
        if debug == nil then
            return nil
        end
        local level = 1
        while true do
            local info = debug.getinfo(level, "f")
            level = level + 1
            if not info then
                level = 1
                break
            elseif info.func == constructor then
                break
            end
        end
        if __TS__StringIncludes(_VERSION, "Lua 5.0") then
            return debug.traceback(("[Level " .. tostring(level)) .. "]")
        else
            return debug.traceback(nil, level)
        end
    end
    local function wrapErrorToString(self, getDescription)
        return function(self)
            local description = getDescription(self)
            local caller = debug.getinfo(3, "f")
            local isClassicLua = __TS__StringIncludes(_VERSION, "Lua 5.0") or _VERSION == "Lua 5.1"
            if isClassicLua or caller and caller.func ~= error then
                return description
            else
                return (description .. "\n") .. tostring(self.stack)
            end
        end
    end
    local function initErrorClass(self, Type, name)
        Type.name = name
        return setmetatable(
            Type,
            {__call = function(____, _self, message) return __TS__New(Type, message) end}
        )
    end
    local ____initErrorClass_1 = initErrorClass
    local ____class_0 = __TS__Class()
    ____class_0.name = ""
    function ____class_0.prototype.____constructor(self, message)
        if message == nil then
            message = ""
        end
        self.message = message
        self.name = "Error"
        self.stack = getErrorStack(nil, self.constructor.new)
        local metatable = getmetatable(self)
        if metatable and not metatable.__errorToStringPatched then
            metatable.__errorToStringPatched = true
            metatable.__tostring = wrapErrorToString(nil, metatable.__tostring)
        end
    end
    function ____class_0.prototype.__tostring(self)
        return self.message ~= "" and (self.name .. ": ") .. self.message or self.name
    end
    Error = ____initErrorClass_1(nil, ____class_0, "Error")
    local function createErrorClass(self, name)
        local ____initErrorClass_3 = initErrorClass
        local ____class_2 = __TS__Class()
        ____class_2.name = ____class_2.name
        __TS__ClassExtends(____class_2, Error)
        function ____class_2.prototype.____constructor(self, ...)
            ____class_2.____super.prototype.____constructor(self, ...)
            self.name = name
        end
        return ____initErrorClass_3(nil, ____class_2, name)
    end
    RangeError = createErrorClass(nil, "RangeError")
    ReferenceError = createErrorClass(nil, "ReferenceError")
    SyntaxError = createErrorClass(nil, "SyntaxError")
    TypeError = createErrorClass(nil, "TypeError")
    URIError = createErrorClass(nil, "URIError")
end

local function __TS__ObjectGetOwnPropertyDescriptors(object)
    local metatable = getmetatable(object)
    if not metatable then
        return {}
    end
    return rawget(metatable, "_descriptors") or ({})
end

local function __TS__Delete(target, key)
    local descriptors = __TS__ObjectGetOwnPropertyDescriptors(target)
    local descriptor = descriptors[key]
    if descriptor then
        if not descriptor.configurable then
            error(
                __TS__New(
                    TypeError,
                    ((("Cannot delete property " .. tostring(key)) .. " of ") .. tostring(target)) .. "."
                ),
                0
            )
        end
        descriptors[key] = nil
        return true
    end
    target[key] = nil
    return true
end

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

local function __TS__ArrayEvery(self, callbackfn, thisArg)
    for i = 1, #self do
        if not callbackfn(thisArg, self[i], i - 1, self) then
            return false
        end
    end
    return true
end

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
-- End of Lua Library inline imports
local ____exports = {}
local clamp, priorClearHP, tablePlan, madeUp, typeMadeUp
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local DamageType = ____dota.DamageType
local UnitType = ____dota.UnitType
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
function clamp(v, r)
    return math.max(
        r[1],
        math.min(r[2], v)
    )
end
function priorClearHP(____type, level, stacks)
    local s = ____exports.SETTINGS
    local scale = clamp(s.HPLevelStep ^ (level - s.HPRefLevel), s.HPLevelScale)
    return (s.ClearHP[____type] or s.ClearHP.medium) * scale * (1 + s.StackedClearMul * stacks)
end
function tablePlan(bot, spawner, stacks)
    return {
        secs = (____exports.SETTINGS.ClearSecs[spawner.type] or ____exports.SETTINGS.ClearSecs.medium) * (1 + ____exports.SETTINGS.StackedClearMul * stacks),
        hp = priorClearHP(
            spawner.type,
            bot:GetLevel(),
            stacks
        )
    }
end
function ____exports.ResetMakeUps()
    for k in pairs(madeUp) do
        __TS__Delete(madeUp, k)
    end
    for k in pairs(typeMadeUp) do
        __TS__Delete(typeMadeUp, k)
    end
end
____exports.SETTINGS = {
    CampRadius = 700,
    ClearHP = {small = 0.12, medium = 0.2, large = 0.35, ancient = 0.6},
    HPRefLevel = 6,
    HPLevelStep = 0.8,
    HPLevelScale = {0.6, 3.2},
    StackedClearMul = 0.8,
    ClearSecs = {small = 7, medium = 10, large = 14, ancient = 20},
    ArriveHP = 0.4,
    SwitchSec = 0.6,
    DefaultSPA = 1.7
}
--- Each camp's neutrals as last seen untouched, by team then camp.
local lastSeen = {}
function ____exports.ResetCache()
    for k in pairs(lastSeen) do
        __TS__Delete(lastSeen, k)
    end
    ____exports.ResetMakeUps()
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
local function spaOf(u)
    local ____this_1
    ____this_1 = u
    local ____opt_0 = ____this_1.GetSecondsPerAttack
    local spa = ____opt_0 and ____opt_0(____this_1)
    return spa ~= nil and spa > 0 and spa or ____exports.SETTINGS.DefaultSPA
end
--- What `bot` spends clearing `camp`. The neutrals die one at a time in the order that loses the least HP
-- (most damage a second per second of kill time first); each hits until it dies; SwitchSec between kills; the core's regen
-- offsets the loss. Spells and cleave are not in it.
local function clearOf(bot, camp)
    local hit = bot:GetAttackDamage() / spaOf(bot)
    local foes = {}
    local pool = 0
    local dps = 0
    for ____, n in ipairs(camp) do
        local f = {
            kill = n.hp / math.max(hit * n.take, 1) + ____exports.SETTINGS.SwitchSec,
            dps = bot:GetActualIncomingDamage(n.dmg, DamageType.Physical) / math.max(n.spa, 0.1)
        }
        foes[#foes + 1] = f
        pool = pool + n.hp
        dps = dps + f.dps
    end
    __TS__ArraySort(
        foes,
        function(____, a, b) return b.dps / b.kill - a.dps / a.kill end
    )
    local t = 0
    local taken = 0
    for ____, f in ipairs(foes) do
        t = t + f.kill
        taken = taken + f.dps * t
    end
    local maxHP = math.max(
        bot:GetMaxHealth(),
        1
    )
    return {
        secs = t,
        hp = math.max(
            0,
            taken - bot:GetHealthRegen() * t
        ) / maxHP,
        gross = taken / maxHP,
        pool = pool,
        dps = dps,
        n = #camp
    }
end
--- The camp's live neutrals (the API returns none in fog), and whether every one is at full HP. Reads only.
local function scanNeutrals(center)
    local live = {}
    local units = {}
    local untouched = true
    for ____, u in ipairs(GetUnitList(UnitType.NeutralCreeps) or ({})) do
        do
            local __continue15
            repeat
                if u == nil or u == nil or not u:IsAlive() then
                    __continue15 = true
                    break
                end
                local at = u:GetLocation()
                if at == nil or at == nil or dist(at, center) > ____exports.SETTINGS.CampRadius then
                    __continue15 = true
                    break
                end
                local full = u:GetHealth() >= u:GetMaxHealth()
                units[#units + 1] = u
                live[#live + 1] = {
                    hp = u:GetHealth(),
                    take = u:GetActualIncomingDamage(100, DamageType.Physical) / 100,
                    dmg = u:GetAttackDamage(),
                    spa = spaOf(u),
                    full = full
                }
                if not full then
                    untouched = false
                end
                __continue15 = true
            until true
            if not __continue15 then
                break
            end
        end
    end
    return {live = live, untouched = untouched, units = units}
end
--- The camp's live neutrals. Kept as its make-up only when untouched (every one at full HP), and never replaced by fewer: a read of a
-- half-cleared or half-seen camp would price it at what is left.
local function liveNeutrals(team, idx, center)
    local ____scanNeutrals_result_2 = scanNeutrals(center)
    local live = ____scanNeutrals_result_2.live
    local untouched = ____scanNeutrals_result_2.untouched
    local ____opt_3 = lastSeen[team]
    local old = ____opt_3 and ____opt_3[idx]
    if #live > 0 and untouched and (old == nil or #live >= #old) then
        lastSeen[team] = lastSeen[team] or ({})
        lastSeen[team][idx] = live
    end
    return live
end
--- The type's table: seconds and the share of max HP for a camp of `spawner`'s type holding `stacks` stacks, whatever is in sight.
function ____exports.TablePlan(bot, spawner, stacks)
    return tablePlan(bot, spawner, stacks)
end
--- The clear's plan: from the live neutrals, else the last untouched sighting scaled by `stacks`, else the type's table.
-- What a clear costs: seconds from the first hit to the last kill, and the share of max HP lost.
function ____exports.Plan(bot, spawner, stacks)
    local live = liveNeutrals(
        bot:GetTeam(),
        spawner.idx,
        Camps.BoxCenter(spawner)
    )
    local ____opt_5 = lastSeen[bot:GetTeam()]
    local seen = ____opt_5 and ____opt_5[spawner.idx]
    local partial = seen ~= nil and #live < #seen and __TS__ArrayEvery(
        live,
        function(____, n) return n.full end
    )
    if #live > 0 and not partial then
        return clearOf(bot, live)
    end
    local mul = 1 + ____exports.SETTINGS.StackedClearMul * stacks
    if seen ~= nil then
        local p = clearOf(bot, seen)
        return {secs = p.secs * mul, hp = p.hp * mul}
    end
    return tablePlan(bot, spawner, stacks)
end
--- `list` priced as a camp of `n`: its neutrals repeated in order up to `n`, so the model's own count scaling applies.
local function sized(list, n)
    local out = {unpack(list)}
    do
        local i = 0
        while #out < n and #list > 0 do
            out[#out + 1] = list[i % #list + 1]
            i = i + 1
        end
    end
    return out
end
madeUp = {}
typeMadeUp = {}
--- Keeps the camp's neutrals in sight as its make-up and its type's, when every one is at full HP and they are no fewer than the camp's last.
function ____exports.NoteMakeUp(team, spawner)
    local ____scanNeutrals_result_7 = scanNeutrals(Camps.BoxCenter(spawner))
    local live = ____scanNeutrals_result_7.live
    local untouched = ____scanNeutrals_result_7.untouched
    if #live == 0 or not untouched then
        return
    end
    local ____opt_8 = madeUp[team]
    local old = ____opt_8 and ____opt_8[spawner.idx]
    if old ~= nil and #live < #old then
        return
    end
    local ____madeUp_10, ____team_11 = madeUp, team
    if ____madeUp_10[____team_11] == nil then
        ____madeUp_10[____team_11] = {}
    end
    madeUp[team][spawner.idx] = live
    local ____typeMadeUp_13, ____team_14 = typeMadeUp, team
    if ____typeMadeUp_13[____team_14] == nil then
        ____typeMadeUp_13[____team_14] = {}
    end
    typeMadeUp[team][spawner.type] = live
end
--- The plan for a camp holding `n` neutrals on the record, writing nothing. Fewer neutrals in sight than the camp's make-up, all at full HP,
-- are a part of the camp, not a smaller one: they are priced as `n` of that make-up. A stored make-up (the camp's, else its type's) is sized
-- to `n`; the table path takes `stacks` as `Plan` does, and its `gross` is its HP share.
function ____exports.PlanRead(bot, spawner, n, stacks)
    local ____scanNeutrals_result_16 = scanNeutrals(Camps.BoxCenter(spawner))
    local live = ____scanNeutrals_result_16.live
    local team = bot:GetTeam()
    local ____opt_17 = madeUp[team]
    local ____temp_21 = ____opt_17 and ____opt_17[spawner.idx]
    if ____temp_21 == nil then
        local ____opt_19 = lastSeen[team]
        ____temp_21 = ____opt_19 and ____opt_19[spawner.idx]
    end
    local seen = ____temp_21
    local partial = seen ~= nil and #live < #seen and __TS__ArrayEvery(
        live,
        function(____, u) return u.full end
    )
    if #live > 0 and not partial then
        if #live < n and __TS__ArrayEvery(
            live,
            function(____, u) return u.full end
        ) then
            return __TS__ObjectAssign(
                {},
                clearOf(
                    bot,
                    sized(live, n)
                ),
                {path = "live+", count = n}
            )
        end
        return __TS__ObjectAssign(
            {},
            clearOf(bot, live),
            {path = "live", count = #live}
        )
    end
    if seen ~= nil then
        return __TS__ObjectAssign(
            {},
            clearOf(
                bot,
                sized(seen, n)
            ),
            {
                path = "seen",
                count = math.max(n, #seen)
            }
        )
    end
    local ____opt_22 = typeMadeUp[team]
    local kind = ____opt_22 and ____opt_22[spawner.type]
    if kind ~= nil then
        return __TS__ObjectAssign(
            {},
            clearOf(
                bot,
                sized(kind, n)
            ),
            {
                path = "type",
                count = math.max(n, #kind)
            }
        )
    end
    local tp = tablePlan(bot, spawner, stacks)
    return __TS__ObjectAssign({}, tp, {
        gross = tp.hp,
        pool = 0,
        dps = 0,
        n = n,
        path = "table",
        count = n
    })
end
--- The neutrals of the camp in sight now, as units and as the model prices them (the engage's read: what the hero's factors are measured against). Reads only.
function ____exports.EngageRead(bot, spawner)
    local ____scanNeutrals_result_24 = scanNeutrals(Camps.BoxCenter(spawner))
    local live = ____scanNeutrals_result_24.live
    local units = ____scanNeutrals_result_24.units
    return {
        units = units,
        model = clearOf(bot, live)
    }
end
--- The summed HP of `units` still alive.
function ____exports.PoolOf(units)
    local t = 0
    for ____, u in ipairs(units) do
        if not u:IsNull() and u:IsAlive() then
            t = t + u:GetHealth()
        end
    end
    return t
end
--- Whether `core` could clear camp `idx` holding `stacks` stacks and keep ArriveHP of its max HP from full.
function ____exports.CanClear(core, idx, stacks)
    local spawner = Camps.SpawnerByIdx(idx)
    if spawner == nil then
        return false
    end
    return 1 - ____exports.Plan(core, spawner, stacks).hp >= ____exports.SETTINGS.ArriveHP
end
--- The model's two paths for one camp, side by side: the live path over every neutral in sight (none: undefined) and the table path at `stacks`. Writes nothing (the camp-clear rig's model line).
function ____exports.PlanPaths(bot, spawner, stacks)
    local ____scanNeutrals_result_25 = scanNeutrals(Camps.BoxCenter(spawner))
    local live = ____scanNeutrals_result_25.live
    return {
        live = #live > 0 and clearOf(bot, live) or nil,
        seen = #live,
        table = tablePlan(bot, spawner, stacks)
    }
end
--- The camp's live neutrals in sight, as the model counts them (`scanNeutrals`); reads only.
function ____exports.UnitsAt(spawner)
    return scanNeutrals(Camps.BoxCenter(spawner)).units
end
--- How many neutrals of the camp are in sight (the rig's ready check).
function ____exports.SeenAt(spawner)
    return #scanNeutrals(Camps.BoxCenter(spawner)).units
end
return ____exports
