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

local function __TS__StringAccess(self, index)
    if index >= 0 and index < #self then
        return string.sub(self, index + 1, index + 1)
    end
end

local __TS__Symbol, Symbol
do
    local symbolMetatable = {__tostring = function(self)
        return ("Symbol(" .. (self.description or "")) .. ")"
    end}
    function __TS__Symbol(description)
        return setmetatable({description = description}, symbolMetatable)
    end
    Symbol = {
        asyncDispose = __TS__Symbol("Symbol.asyncDispose"),
        dispose = __TS__Symbol("Symbol.dispose"),
        iterator = __TS__Symbol("Symbol.iterator"),
        hasInstance = __TS__Symbol("Symbol.hasInstance"),
        species = __TS__Symbol("Symbol.species"),
        toStringTag = __TS__Symbol("Symbol.toStringTag")
    }
end

local function __TS__DelegatedYield(iterable)
    if type(iterable) == "string" then
        for index = 0, #iterable - 1 do
            coroutine.yield(__TS__StringAccess(iterable, index))
        end
    elseif iterable.____coroutine ~= nil then
        local co = iterable.____coroutine
        while true do
            local status, value = coroutine.resume(co)
            if not status then
                error(value, 0)
            end
            if coroutine.status(co) == "dead" then
                return value
            else
                coroutine.yield(value)
            end
        end
    elseif iterable[Symbol.iterator] then
        local iterator = iterable[Symbol.iterator](iterable)
        while true do
            local result = iterator:next()
            if result.done then
                return result.value
            else
                coroutine.yield(result.value)
            end
        end
    else
        for ____, value in ipairs(iterable) do
            coroutine.yield(value)
        end
    end
end

local function __TS__CountVarargs(...)
    return select("#", ...)
end

local __TS__Unpack = table.unpack or unpack

local __TS__Generator
do
    local function generatorIterator(self)
        return self
    end
    local function generatorNext(self, ...)
        local co = self.____coroutine
        if coroutine.status(co) == "dead" then
            return {done = true}
        end
        local status, value = coroutine.resume(co, ...)
        if not status then
            error(value, 0)
        end
        return {
            value = value,
            done = coroutine.status(co) == "dead"
        }
    end
    function __TS__Generator(fn)
        return function(...)
            local args = {...}
            local argsLength = __TS__CountVarargs(...)
            return {
                ____coroutine = coroutine.create(function() return fn(__TS__Unpack(args, 1, argsLength)) end),
                [Symbol.iterator] = generatorIterator,
                next = generatorNext
            }
        end
    end
end

local __TS__Iterator
do
    local function iteratorGeneratorStep(self)
        local co = self.____coroutine
        local status, value = coroutine.resume(co)
        if not status then
            error(value, 0)
        end
        if coroutine.status(co) == "dead" then
            return
        end
        return true, value
    end
    local function iteratorIteratorStep(self)
        local result = self:next()
        if result.done then
            return
        end
        return true, result.value
    end
    local function iteratorStringStep(self, index)
        index = index + 1
        if index > #self then
            return
        end
        return index, string.sub(self, index, index)
    end
    function __TS__Iterator(iterable)
        if type(iterable) == "string" then
            return iteratorStringStep, iterable, 0
        elseif iterable.____coroutine ~= nil then
            return iteratorGeneratorStep, iterable
        elseif iterable[Symbol.iterator] then
            local iterator = iterable[Symbol.iterator](iterable)
            return iteratorIteratorStep, iterator
        else
            return ipairs(iterable)
        end
    end
end

local Set
do
    Set = __TS__Class()
    Set.name = "Set"
    function Set.prototype.____constructor(self, values)
        self[Symbol.toStringTag] = "Set"
        self.size = 0
        self.nextKey = {}
        self.previousKey = {}
        if values == nil then
            return
        end
        local iterable = values
        if iterable[Symbol.iterator] then
            local iterator = iterable[Symbol.iterator](iterable)
            while true do
                local result = iterator:next()
                if result.done then
                    break
                end
                self:add(result.value)
            end
        else
            local array = values
            for ____, value in ipairs(array) do
                self:add(value)
            end
        end
    end
    function Set.prototype.add(self, value)
        local isNewValue = not self:has(value)
        if isNewValue then
            self.size = self.size + 1
        end
        if self.firstKey == nil then
            self.firstKey = value
            self.lastKey = value
        elseif isNewValue then
            self.nextKey[self.lastKey] = value
            self.previousKey[value] = self.lastKey
            self.lastKey = value
        end
        return self
    end
    function Set.prototype.clear(self)
        self.nextKey = {}
        self.previousKey = {}
        self.firstKey = nil
        self.lastKey = nil
        self.size = 0
    end
    function Set.prototype.delete(self, value)
        local contains = self:has(value)
        if contains then
            self.size = self.size - 1
            local next = self.nextKey[value]
            local previous = self.previousKey[value]
            if next ~= nil and previous ~= nil then
                self.nextKey[previous] = next
                self.previousKey[next] = previous
            elseif next ~= nil then
                self.firstKey = next
                self.previousKey[next] = nil
            elseif previous ~= nil then
                self.lastKey = previous
                self.nextKey[previous] = nil
            else
                self.firstKey = nil
                self.lastKey = nil
            end
            self.nextKey[value] = nil
            self.previousKey[value] = nil
        end
        return contains
    end
    function Set.prototype.forEach(self, callback)
        for ____, key in __TS__Iterator(self:keys()) do
            callback(nil, key, key, self)
        end
    end
    function Set.prototype.has(self, value)
        return self.nextKey[value] ~= nil or self.lastKey == value
    end
    Set.prototype[Symbol.iterator] = function(self)
        return self:values()
    end
    function Set.prototype.entries(self)
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = {key, key}}
                key = nextKey[key]
                return result
            end
        }
    end
    function Set.prototype.keys(self)
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = key}
                key = nextKey[key]
                return result
            end
        }
    end
    function Set.prototype.values(self)
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = key}
                key = nextKey[key]
                return result
            end
        }
    end
    function Set.prototype.union(self, other)
        local result = __TS__New(Set, self)
        for ____, item in __TS__Iterator(other) do
            result:add(item)
        end
        return result
    end
    function Set.prototype.intersection(self, other)
        local result = __TS__New(Set)
        for ____, item in __TS__Iterator(self) do
            if other:has(item) then
                result:add(item)
            end
        end
        return result
    end
    function Set.prototype.difference(self, other)
        local result = __TS__New(Set, self)
        for ____, item in __TS__Iterator(other) do
            result:delete(item)
        end
        return result
    end
    function Set.prototype.symmetricDifference(self, other)
        local result = __TS__New(Set, self)
        for ____, item in __TS__Iterator(other) do
            if self:has(item) then
                result:delete(item)
            else
                result:add(item)
            end
        end
        return result
    end
    function Set.prototype.isSubsetOf(self, other)
        for ____, item in __TS__Iterator(self) do
            if not other:has(item) then
                return false
            end
        end
        return true
    end
    function Set.prototype.isSupersetOf(self, other)
        for ____, item in __TS__Iterator(other) do
            if not self:has(item) then
                return false
            end
        end
        return true
    end
    function Set.prototype.isDisjointFrom(self, other)
        for ____, item in __TS__Iterator(self) do
            if other:has(item) then
                return false
            end
        end
        return true
    end
    Set[Symbol.species] = Set
end

local Map
do
    Map = __TS__Class()
    Map.name = "Map"
    function Map.prototype.____constructor(self, entries)
        self[Symbol.toStringTag] = "Map"
        self.items = {}
        self.size = 0
        self.nextKey = {}
        self.previousKey = {}
        if entries == nil then
            return
        end
        local iterable = entries
        if iterable[Symbol.iterator] then
            local iterator = iterable[Symbol.iterator](iterable)
            while true do
                local result = iterator:next()
                if result.done then
                    break
                end
                local value = result.value
                self:set(value[1], value[2])
            end
        else
            local array = entries
            for ____, kvp in ipairs(array) do
                self:set(kvp[1], kvp[2])
            end
        end
    end
    function Map.prototype.clear(self)
        self.items = {}
        self.nextKey = {}
        self.previousKey = {}
        self.firstKey = nil
        self.lastKey = nil
        self.size = 0
    end
    function Map.prototype.delete(self, key)
        local contains = self:has(key)
        if contains then
            self.size = self.size - 1
            local next = self.nextKey[key]
            local previous = self.previousKey[key]
            if next ~= nil and previous ~= nil then
                self.nextKey[previous] = next
                self.previousKey[next] = previous
            elseif next ~= nil then
                self.firstKey = next
                self.previousKey[next] = nil
            elseif previous ~= nil then
                self.lastKey = previous
                self.nextKey[previous] = nil
            else
                self.firstKey = nil
                self.lastKey = nil
            end
            self.nextKey[key] = nil
            self.previousKey[key] = nil
        end
        self.items[key] = nil
        return contains
    end
    function Map.prototype.forEach(self, callback)
        for ____, key in __TS__Iterator(self:keys()) do
            callback(nil, self.items[key], key, self)
        end
    end
    function Map.prototype.get(self, key)
        return self.items[key]
    end
    function Map.prototype.has(self, key)
        return self.nextKey[key] ~= nil or self.lastKey == key
    end
    function Map.prototype.set(self, key, value)
        local isNewValue = not self:has(key)
        if isNewValue then
            self.size = self.size + 1
        end
        self.items[key] = value
        if self.firstKey == nil then
            self.firstKey = key
            self.lastKey = key
        elseif isNewValue then
            self.nextKey[self.lastKey] = key
            self.previousKey[key] = self.lastKey
            self.lastKey = key
        end
        return self
    end
    Map.prototype[Symbol.iterator] = function(self)
        return self:entries()
    end
    function Map.prototype.entries(self)
        local items = self.items
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = {key, items[key]}}
                key = nextKey[key]
                return result
            end
        }
    end
    function Map.prototype.keys(self)
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = key}
                key = nextKey[key]
                return result
            end
        }
    end
    function Map.prototype.values(self)
        local items = self.items
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = items[key]}
                key = nextKey[key]
                return result
            end
        }
    end
    Map[Symbol.species] = Map
end

local function __TS__ArrayIncludes(self, searchElement, fromIndex)
    if fromIndex == nil then
        fromIndex = 0
    end
    local len = #self
    local k = fromIndex
    if fromIndex < 0 then
        k = len + fromIndex
    end
    if k < 0 then
        k = 0
    end
    for i = k + 1, len do
        if self[i] == searchElement then
            return true
        end
    end
    return false
end

local __TS__StringSplit
do
    local sub = string.sub
    local find = string.find
    function __TS__StringSplit(source, separator, limit)
        if limit == nil then
            limit = 4294967295
        end
        if limit == 0 then
            return {}
        end
        local result = {}
        local resultIndex = 1
        if separator == nil or separator == "" then
            for i = 1, #source do
                result[resultIndex] = sub(source, i, i)
                resultIndex = resultIndex + 1
            end
        else
            local currentPos = 1
            while resultIndex <= limit do
                local startPos, endPos = find(source, separator, currentPos, true)
                if not startPos then
                    break
                end
                result[resultIndex] = sub(source, currentPos, startPos - 1)
                resultIndex = resultIndex + 1
                currentPos = endPos + 1
            end
            if resultIndex <= limit then
                result[resultIndex] = sub(source, currentPos)
            end
        end
        return result
    end
end

local function __TS__ArrayFind(self, predicate, thisArg)
    for i = 1, #self do
        local elem = self[i]
        if predicate(thisArg, elem, i - 1, self) then
            return elem
        end
    end
    return nil
end
-- End of Lua Library inline imports
local ____exports = {}
local setDir, edgeToward, setExit, near, sec, hpPct, phase, follow, trkField, laneNear, freshInBox, campTargets, campNeutrals, describe, log, recordOutcome, atOpen, report, winField, winOff, targetDist, sample59, exits, EXIT_DIRS, settling, LANE_NEAR, SEEN_SCAN, START_GATES, ROW_HOST
local GameRules = require(GetScriptDirectory().."/FunLib/humaniser/game_rules")
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local SafeGather = require(GetScriptDirectory().."/FunLib/humaniser/safe_gather")
local Sight = require(GetScriptDirectory().."/FunLib/humaniser/sight")
local Stacking = require(GetScriptDirectory().."/FunLib/humaniser/stacking")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Walk = require(GetScriptDirectory().."/FunLib/humaniser/walk")
function setDir(sp)
    for ____, e in ipairs(EXIT_DIRS) do
        if math.abs(sp.location.x - e.x) <= 200 and math.abs(sp.location.y - e.y) <= 200 then
            return e
        end
    end
    return nil
end
function edgeToward(sp, dx, dy)
    local away = LaneConfig.Settings().Radii.StackExit
    local c = Camps.BoxCenter(sp)
    local target = Vector(c.x + dx * away, c.y + dy * away, c.z)
    return Camps.BoxEdgePoint(sp, target, away) or target
end
function setExit(sp)
    local e = setDir(sp)
    return e ~= nil and ({edgeToward(sp, e.dx, e.dy)}) or nil
end
--- The walk-off after the hit: a hand-set direction (EXIT_DIRS), else the camp data's path, or one derived towards the
-- lane (ExitTowardLane).
function ____exports.ExitPath(sp, data)
    local set = setExit(sp)
    if set ~= nil then
        return set
    end
    if exits[sp.idx] ~= nil then
        return exits[sp.idx]
    end
    if ____exports.SETTINGS.ExitTowardLane then
        exits[sp.idx] = Camps.DeriveStackExit(sp, sp.team, true)
    else
        return data.stack.exitPath
    end
    return exits[sp.idx]
end
function near(v, x, y)
    return math.abs(v.x - x) <= 200 and math.abs(v.y - y) <= 200
end
function sec(a)
    return math.floor((DotaTime() - a.minute * 60) * 10) / 10
end
function hpPct(bot)
    return math.floor(100 * bot:GetHealth() / math.max(
        1,
        bot:GetMaxHealth()
    ))
end
function phase(bot, a, l)
    if l == "wait" and a.arr == nil then
        a.arr = sec(a)
    end
    if l == "aggro" then
        a.hit0 = sec(a)
        a.hpa = hpPct(bot)
    end
    if l == "exit" then
        a.exitAt = sec(a)
        a.hpe = hpPct(bot)
    end
end
function follow(bot, a, trk, units, campIdx)
    local out = trk or __TS__New(Map)
    local sp = Camps.SpawnerByIdx(campIdx)
    if sp == nil then
        return out
    end
    for ____, n in ipairs(units or ({})) do
        do
            local __continue88
            repeat
                if n:IsNull() or not n:IsAlive() or not n:CanBeSeen() then
                    __continue88 = true
                    break
                end
                local t = out:get(n) or ({max = 0, aggro = false})
                t.max = math.max(
                    t.max,
                    math.floor(GetUnitToLocationDistance(n, sp.location))
                )
                if n:GetAttackTarget() == bot then
                    t.aggro = true
                elseif t.aggro and t.drop == nil then
                    t.drop = sec(a)
                end
                out:set(n, t)
                __continue88 = true
            until true
            if not __continue88 then
                break
            end
        end
    end
    return out
end
function trkField(units, trk)
    local parts = {}
    for ____, n in ipairs(units or ({})) do
        local name = n:IsNull() and "gone" or (string.gsub(
            n:GetUnitName(),
            "npc_dota_neutral_",
            ""
        ))
        local t = trk and trk:get(n)
        parts[#parts + 1] = t == nil and name .. ":?" or (((name .. ":") .. tostring(t.max)) .. ":") .. tostring(not t.aggro and "n" or (t.drop or "-"))
    end
    return #parts > 0 and table.concat(parts, ",") or "?"
end
function laneNear(bot, a)
    local sp = Camps.SpawnerByIdx(a.campIdx)
    if sp == nil then
        return 0
    end
    local n = 0
    for ____, enemy in ipairs({false, true}) do
        for ____, c in ipairs(bot:GetNearbyLaneCreeps(SEEN_SCAN, enemy) or ({})) do
            if c ~= nil and c ~= nil and c:IsAlive() and GetUnitToLocationDistance(c, sp.location) <= LANE_NEAR then
                n = n + 1
            end
        end
    end
    return n
end
function freshInBox(bot, a, campIdx)
    local margin = LaneConfig.Settings().Radii.BoxMargin
    local n = 0
    for ____, c in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.StackCountScan,
        false
    ) or ({})) do
        local ____temp_14 = c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and Camps.InBox(
            campIdx,
            c:GetLocation(),
            margin
        )
        if ____temp_14 then
            local ____opt_11 = a.seen
            local ____temp_13 = ____opt_11 and ____opt_11:has(c)
            if ____temp_13 == nil then
                ____temp_13 = false
            end
            ____temp_14 = not ____temp_13
        end
        if ____temp_14 then
            n = n + 1
        end
    end
    return n
end
function campTargets(bot)
    for ____, n in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.NeutralSearch,
        false
    ) or ({})) do
        if n ~= nil and n ~= nil and n:IsAlive() and n:CanBeSeen() and n:GetAttackTarget() == bot then
            return true
        end
    end
    return false
end
function campNeutrals(bot, campIdx, target)
    local out = {}
    local margin = LaneConfig.Settings().Radii.BoxMargin
    for ____, c in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.StackCountScan,
        false
    ) or ({})) do
        if c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and (c == target or Camps.InBox(
            campIdx,
            c:GetLocation(),
            margin
        )) then
            out[#out + 1] = c
        end
    end
    if target ~= nil and not __TS__ArrayIncludes(out, target) then
        out[#out + 1] = target
    end
    return out
end
function describe(bot, units, campIdx)
    local sp = Camps.SpawnerByIdx(campIdx)
    local parts = {}
    for ____, n in ipairs(units or ({})) do
        do
            local __continue117
            repeat
                if n:IsNull() or not n:IsAlive() then
                    parts[#parts + 1] = "dead"
                    __continue117 = true
                    break
                end
                local name = (string.gsub(
                    n:GetUnitName(),
                    "npc_dota_neutral_",
                    ""
                ))
                if sp == nil or not n:CanBeSeen() then
                    parts[#parts + 1] = name .. ":?"
                    __continue117 = true
                    break
                end
                local d = math.floor(GetUnitToLocationDistance(n, sp.location))
                local inBox = Camps.InBox(
                    campIdx,
                    n:GetLocation(),
                    0
                ) and "in" or "out"
                parts[#parts + 1] = (((((name .. ":") .. tostring(d)) .. ":") .. inBox) .. ":") .. (n:GetAttackTarget() == bot and "a" or "-")
                __continue117 = true
            until true
            if not __continue117 then
                break
            end
        end
    end
    return table.concat(parts, ",")
end
function log(bot, minute, fields)
    Telemetry.Event(
        "stack",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"min", minute},
            unpack(fields)
        }
    )
end
function recordOutcome(campIdx, minute, res)
    if res == "stacked" or res == "unseen" then
        Stacking.NoteStackOutcome(campIdx, minute, true)
    end
end
function atOpen(why)
    if why == nil then
        return nil
    end
    local tail = table.remove(__TS__StringSplit(why, ":"))
    return tail ~= nil and START_GATES[tail] == true and 0 or nil
end
function report(bot, a)
    local sp = Camps.SpawnerByIdx(a.campIdx)
    local landed = a.aggro ~= nil
    local res = not landed and "failed" or ((a.fresh or 0) > 0 and "stacked" or (a.chk == nil and "unseen" or "not_stacked"))
    recordOutcome(a.campIdx, a.minute, res)
    if sp ~= nil then
        if landed then
            local ____CampRead_NoteStack_17 = CampRead.NoteStack
            local ____temp_16 = a.campUnits or ({})
            local ____temp_15
            if res == "stacked" then
                ____temp_15 = a.fresh
            else
                ____temp_15 = res == "not_stacked" and 0 or nil
            end
            ____CampRead_NoteStack_17(sp, ____temp_16, ____temp_15)
        else
            CampRead.Hold(sp, 0)
        end
    end
    log(
        bot,
        a.minute,
        {
            {"aid", a.aid},
            {"res", res},
            {
                "scount",
                Stacking.StackCount(a.campIdx)
            },
            {"why", a.why or "?"},
            {
                "ato",
                atOpen(a.why)
            },
            {"camp", a.campIdx},
            {"type", a.type},
            {
                "start",
                math.floor(a.startedAt * 10) / 10
            },
            {
                "aggro",
                a.aggro ~= nil and math.floor(a.aggro * 10) / 10 or "?"
            },
            {"before", a.before or "?"},
            {"after", a.after or "?"},
            {"fresh", a.fresh or "?"},
            {"chk", a.chk or "?"},
            {"away", a.away or 0},
            {"death", a.death or 0},
            {
                "cx",
                sp ~= nil and math.floor(sp.location.x) or "?"
            },
            {
                "cy",
                sp ~= nil and math.floor(sp.location.y) or "?"
            },
            {"dist", a.dist or "?"},
            {"near", a.near or "?"},
            {"inbox", a.inbox or "?"},
            {"vis", a.vis or "?"},
            {"box59", a.box59 or "?"},
            {"pulled59", a.pulled59 or "?"},
            {"bot59", a.bot59 or "?"},
            {"vis59", a.vis59 or "?"},
            {"exit59", a.exit59 or "?"},
            {"hitd", a.hitd or "?"},
            {"tgt2", (a.tgt2 == nil or a.tgt2 < 0) and "?" or a.tgt2},
            {"tgt59", (a.tgt59 == nil or a.tgt59 < 0) and "?" or a.tgt59},
            {"strict59", a.strict59 or "?"},
            {"arr", a.arr or "?"},
            {"hit0", a.hit0 or "?"},
            {"dmg", a.dmg or "?"},
            {"react", a.react or "?"},
            {"exit", a.exitAt or "?"},
            {"hpa", a.hpa or "?"},
            {"hpe", a.hpe or "?"},
            {"eta", a.eta},
            {"see", a.see},
            {"xt", a.xt},
            {"xcov", a.xcov},
            {"xon", a.xon},
            {"hp59", a.hp59 or "?"},
            {
                "casts",
                a.casts ~= nil and table.concat(a.casts, ",") or "-"
            },
            {"n2", a.n2 or "?"},
            {"n59", a.n59 or "?"},
            {
                "trk",
                a.aggro ~= nil and trkField(a.campUnits, a.trk) or "?"
            },
            {"lane", a.aggro ~= nil and (a.lane or 0) or "?"},
            {"idle", a.idle or 0},
            {
                "win",
                winField(a.campIdx)
            },
            {
                "woff",
                a.aggro ~= nil and winOff(a.campIdx, a.aggro) or "?"
            }
        }
    )
end
function winField(campIdx)
    local w0, w1 = Stacking.Window(campIdx)
    return w0 ~= nil and w1 ~= nil and (tostring(w0) .. "-") .. tostring(w1) or "?"
end
function winOff(campIdx, at)
    local w0, w1 = Stacking.Window(campIdx)
    if w0 == nil or w1 == nil then
        return "?"
    end
    local off = at < w0 and at - w0 or (at > w1 and at - w1 or 0)
    return math.floor(off * 10 + 0.5) / 10
end
function targetDist(a)
    local t = a.target
    local sp = Camps.SpawnerByIdx(a.campIdx)
    if t == nil or sp == nil or t:IsNull() or not t:IsAlive() or not t:CanBeSeen() then
        return nil
    end
    return math.floor(GetUnitToLocationDistance(t, sp.location))
end
function sample59(bot, a)
    if a.tgt2 == nil and a.aggro ~= nil and DotaTime() >= a.minute * 60 + a.aggro + 2 then
        a.tgt2 = targetDist(a) or -1
        a.n2 = describe(bot, a.campUnits, a.campIdx)
    end
    if a.box59 ~= nil or a.aggro == nil or DotaTime() < a.minute * 60 + 59.5 then
        return
    end
    local sp = Camps.SpawnerByIdx(a.campIdx)
    local data = Camps.ByIdx(a.campIdx)
    if sp == nil then
        return
    end
    local margin = LaneConfig.Settings().Radii.BoxMargin
    local pulled = 0
    for ____, c in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.NeutralSearch,
        false
    ) or ({})) do
        if c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and not Camps.InBox(
            a.campIdx,
            c:GetLocation(),
            margin
        ) then
            pulled = pulled + 1
        end
    end
    a.box59 = Stacking.NeutralsInBox(bot, a.campIdx)
    a.tgt59 = targetDist(a) or -1
    local strict = 0
    for ____, c in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.StackCountScan,
        false
    ) or ({})) do
        if c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and Camps.InBox(
            a.campIdx,
            c:GetLocation(),
            0
        ) then
            strict = strict + 1
        end
    end
    a.strict59 = strict
    a.n59 = describe(bot, a.campUnits, a.campIdx)
    a.hp59 = hpPct(bot)
    a.pulled59 = pulled
    a.bot59 = Camps.InBox(
        a.campIdx,
        bot:GetLocation(),
        0
    ) and 1 or 0
    a.vis59 = IsLocationVisible(sp.location) and 1 or 0
    local path = data ~= nil and data.stack ~= nil and ____exports.ExitPath(sp, data) or nil
    a.exit59 = path ~= nil and #path > 0 and math.floor(GetUnitToLocationDistance(bot, path[#path])) or nil
end
____exports.SETTINGS = {
    LookFrom = 15,
    Lead = 9,
    MinSlack = 3,
    ApproachLead = 6,
    ApproachDist = 250,
    StallAfter = 4,
    PreemptAfter = 1,
    ExitTowardLane = true,
    ReadUntil = 5,
    RowMinHp = 0.5,
    LateLead = 3,
    LateSlack = 1,
    SeerReach = 700
}
--- The walk-off's exit turns tried with seers about, in degrees from today's exit: 135 and 180 would cross the box.
local SEER_TURNS = {
    0,
    45,
    -45,
    90,
    -90
}
exits = {}
EXIT_DIRS = {
    {x = 3978, y = -5027, dx = 1, dy = 0},
    {x = -3911, y = 4829, dx = -1, dy = 0},
    {x = -4824, y = 3915, dx = 0, dy = 1},
    {x = 8430, y = 1263, dx = -0.71, dy = -0.71},
    {x = -8313, y = -553, dx = 0.71, dy = 0.71},
    {
        x = 7928,
        y = -120,
        dx = 0,
        dy = 1,
        sx = 0.71,
        sy = 0.71
    },
    {x = -1454, y = -3356, dx = 0, dy = -1},
    {x = -1983, y = -4815, dx = 1, dy = 0},
    {x = 1224, y = 4176, dx = -1, dy = 0},
    {x = 1064, y = 2580, dx = 0.71, dy = 0.71},
    {
        x = 3392,
        y = -1408,
        dx = 0.71,
        dy = -0.71,
        sx = 0.55,
        sy = 0.83
    }
}
--- The walk-off with seers about (Sight.Seers): today's exit, or it turned (SEER_TURNS, walkable from the box edge), whose
-- end is farthest from the nearest seer. Each turn is scored at the same radius (edgeToward, StackExit past the edge), so
-- turn 0 is judged by direction, not by today's end; turn 0 still walks today's path. No seers: today's exit.
function ____exports.PickExit(bot, sp, data)
    local base = ____exports.ExitPath(sp, data)
    local ss = Sight.Seers(bot)
    if #ss == 0 then
        return {path = base, seers = 0, turn = 0, covered = false}
    end
    local c = Camps.BoxCenter(sp)
    local end0 = base[#base]
    local len = math.max(
        1,
        math.sqrt((end0.x - c.x) ^ 2 + (end0.y - c.y) ^ 2)
    )
    local ux = (end0.x - c.x) / len
    local uy = (end0.y - c.y) / len
    local function clear(p)
        local m = math.huge
        for ____, e in ipairs(ss) do
            m = math.min(
                m,
                GetUnitToLocationDistance(e, p)
            )
        end
        return m
    end
    local best
    for ____, turn in ipairs(SEER_TURNS) do
        do
            local __continue18
            repeat
                local r = turn * math.pi / 180
                local ____end = edgeToward(
                    sp,
                    ux * math.cos(r) - uy * math.sin(r),
                    ux * math.sin(r) + uy * math.cos(r)
                )
                if turn ~= 0 and not Camps.Walkable(
                    Camps.BoxEdgePoint(sp, ____end, 0) or c,
                    ____end
                ) then
                    __continue18 = true
                    break
                end
                local path = turn == 0 and base or ({____end})
                local d = clear(____end)
                if best == nil or d > best.d then
                    best = {path = path, turn = turn, d = d}
                end
                __continue18 = true
            until true
            if not __continue18 then
                break
            end
        end
    end
    return {path = best.path, seers = #ss, turn = best.turn, covered = best.d < ____exports.SETTINGS.SeerReach}
end
--- Single-stack hits this much earlier than Valve's window middle (`Stacking.AggroSec`), by spawner origin. good_15
-- (window 56-57) missed 2 of 2 in the sweep (sweep5a, sweep5c, 01/11/2026; replay-graded) with its neutrals first 400 out
-- at :58 or later and its stand point in sight of the camp (visprobe1), then stacked 2 of 2 1 s earlier (sweep6a, sweep6c).
-- evil_4, evil_5 and good_9 had the same 1 s for misses that the vision probe put down to stand points out of sight
-- (EXIT_DIRS): back to the window middle. `judgement`, 1 s.
local SINGLE_EARLIER = {{x = 1922, y = -3975, s = 1}, {x = -8313, y = -553, s = 0.5}}
--- A single stack's hit second in the minute: Valve's window middle, less SINGLE_EARLIER at the camps it names.
function ____exports.SingleSec(data)
    local sp = Camps.SpawnerByIdx(data.campIdx)
    local sec = Stacking.AggroSec(data)
    for ____, e in ipairs(SINGLE_EARLIER) do
        if sp ~= nil and near(sp.location, e.x, e.y) then
            sec = sec - e.s
        end
    end
    return sec
end
--- Where the bot waits for the hit: StandOffset past the box edge, on the walk-off side unless a hand-set entry names its own.
function ____exports.Stand(sp, data)
    local e = setDir(sp)
    local side = e ~= nil and e.sx ~= nil and edgeToward(sp, e.sx, e.sy) or ____exports.ExitPath(sp, data)[1]
    if Ours.On("StackLate") then
        return Camps.StandPoint(
            sp,
            side,
            LaneConfig.Settings().Radii.StandOffset,
            math.huge
        )
    end
    return Camps.StandPoint(
        sp,
        side,
        LaneConfig.Settings().Radii.StandOffset
    )
end
--- The stack row's minutes decided (by player, then minute) and why its start is held this minute.
local rowMinutes = {}
local rowGate = {}
local running = {}
--- The stack's phases and each one's hold (offers proposal s6 and s9 step 3f, ARCHITECTURE rule 8), read by the row's `soft`
-- each decider round. They are the verb's labels (job_verbs.ts `aggroCamp`, `stack`): `travel` the walk to the stand point,
-- `wait` the stand and, mostly, the step in towards an unseen camp (ApproachLead s before the hit; none with Ours.StackLate; under `travel` only when
-- the hero arrives already inside it), `aggro` the hit to its confirmation, `exit` the walk-off along the exit path and the
-- stay out until :00 + StackExitUntil. A soft `wait` would cover that step in: name it in the merge that softens it. All hard as built
-- (slice oha-stack-phases: the same answers); softening a phase is a behaviour merge (rule 10 then names the commit point).
-- A label not listed holds hard.
____exports.PHASES = {travel = "hard", wait = "hard", aggro = "hard", exit = "hard"}
local function holdOf(phase)
    return phase ~= nil and ____exports.PHASES[phase] == "soft" and "soft" or "hard"
end
--- Writes the phase line when the stack enters a phase (`ev=job job=stack phase=<name> hold=<hard|soft>`).
local function notePhase(bot, a, l)
    if l == a.phase then
        return
    end
    a.phase = l
    Telemetry.Event(
        "job",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"job", "stack"},
            {"aid", a.aid},
            {"phase", l},
            {
                "hold",
                holdOf(l)
            }
        }
    )
end
--- A stack the row's `wants` decided to start this round, for its `begin`.
local rowPending = {}
function ____exports.ResetCache()
    for k in pairs(running) do
        __TS__Delete(running, k)
    end
    for k in pairs(settling) do
        __TS__Delete(settling, k)
    end
    for k in pairs(exits) do
        __TS__Delete(exits, k)
    end
    for k in pairs(rowMinutes) do
        __TS__Delete(rowMinutes, k)
    end
    for k in pairs(rowGate) do
        __TS__Delete(rowGate, k)
    end
    for k in pairs(rowPending) do
        __TS__Delete(rowPending, k)
    end
end
--- Own-side, not ancient, with a Valve stack window: the camps this job may stack.
function ____exports.Candidates(team)
    local out = {}
    for ____, s in ipairs(Camps.Spawners()) do
        do
            local __continue46
            repeat
                if s.team ~= team or s.type == "ancient" or (Stacking.Window(s.idx)) == nil then
                    __continue46 = true
                    break
                end
                local data = Camps.ByIdx(s.idx, team)
                if data ~= nil and data.stack ~= nil then
                    out[#out + 1] = data
                end
                __continue46 = true
            until true
            if not __continue46 then
                break
            end
        end
    end
    return out
end
--- The verb's camp for `sp`, waiting at `stand`.
local function campFor(bot, sp, stand)
    local r = LaneConfig.Settings().Radii
    local o = sp.location
    local d = math.max(1, ((stand.x - o.x) ^ 2 + (stand.y - o.y) ^ 2) ^ 0.5)
    local close = math.min(d, ____exports.SETTINGS.ApproachDist)
    local approach = Vector(o.x + (stand.x - o.x) * close / d, o.y + (stand.y - o.y) * close / d, o.z)
    local ____stand_1 = stand
    local ____temp_2 = {min = sp.min, max = sp.max}
    local ____sp_location_3 = sp.location
    local ____r_BoxMargin_4 = r.BoxMargin
    local ____r_NeutralSearch_5 = r.NeutralSearch
    local function ____temp_6()
        return Stacking.NeutralTargets(bot)
    end
    local ____Ours_On_result_0
    if Ours.On("StackLate") then
        ____Ours_On_result_0 = nil
    else
        ____Ours_On_result_0 = approach
    end
    return {
        stand = ____stand_1,
        box = ____temp_2,
        origin = ____sp_location_3,
        margin = ____r_BoxMargin_4,
        search = ____r_NeutralSearch_5,
        confirmed = ____temp_6,
        approach = ____Ours_On_result_0
    }
end
function ____exports.Plan(bot, data, stand, minute, a)
    local sp = Camps.SpawnerByIdx(data.campIdx)
    local r = LaneConfig.Settings().Radii
    local t = LaneConfig.Settings().Timing
    local start = minute * 60
    return {
        camp = campFor(bot, sp, stand),
        approachLead = ____exports.SETTINGS.ApproachLead,
        aggroAt = start + ____exports.SingleSec(data),
        exitPath = ____exports.ExitPath(sp, data),
        exitUntil = start + 60 + t.StackExitUntil,
        exitPick = function()
            local on = Ours.On("StackSight")
            local okRead, pick = pcall(____exports.PickExit, bot, sp, data)
            if not okRead then
                return ____exports.ExitPath(sp, data)
            end
            a.see = pick.seers
            a.xt = pick.turn
            a.xcov = pick.covered and 1 or 0
            a.xon = on and 1 or 0
            if not on then
                return ____exports.ExitPath(sp, data)
            end
            local ____pick_covered_7
            if pick.covered then
                ____pick_covered_7 = nil
            else
                ____pick_covered_7 = pick.path
            end
            return ____pick_covered_7
        end,
        arrive = r.JobArrive,
        onTarget = function(n)
            local u = n
            if a.aim == u then
                return
            end
            a.aim = u
            a.aimHp = u:GetHealth()
        end,
        onAggro = function(info)
            a.target = info.target
            a.campUnits = campNeutrals(bot, data.campIdx, a.target)
            a.before = Stacking.NeutralsInBox(bot, data.campIdx)
            a.aggro = info.confirmedAt - start
            a.hitd = math.floor(GetUnitToLocationDistance(bot, sp.location))
        end
    }
end
--- Seconds to walk from the bot to `p`.
local function travel(bot, p)
    return GetUnitToLocationDistance(bot, p) / math.max(
        1,
        bot:GetCurrentMovementSpeed()
    )
end
local body = __TS__Generator(function(bot, plan, a, ctx)
    local function label(l)
        ctx.label(l)
        phase(bot, a, l)
        pcall(notePhase, bot, a, l)
    end
    return __TS__DelegatedYield(Tasks.Jobs().stack(bot, plan, {label = label, urgent = ctx.urgent}))
end)
--- Attempts whose job has ended and whose outcome is still being read (`readOutcome`), by player.
settling = {}
--- Every frame from Wants, after the job ended: counts each box while it is in sight from where the hero is, never moving
-- it, and writes the line once every landed camp shows a spawn, the hero dies, or at :00 + ReadUntil.
local function readOutcome(bot)
    local pid = bot:GetPlayerID()
    local a = settling[pid]
    if a == nil then
        return
    end
    local now = DotaTime()
    if bot:IsAlive() then
        if now >= a.minute * 60 + 60 + LaneConfig.Settings().Timing.StackOutcomeAt then
            if Stacking.BoxInSight(bot, a.campIdx) then
                a.chk = a.chk or sec(a)
                a.after = math.max(
                    a.after or 0,
                    Stacking.NeutralsInBox(bot, a.campIdx)
                )
                a.fresh = math.max(
                    a.fresh or 0,
                    freshInBox(bot, a, a.campIdx)
                )
            end
        end
    end
    local read = (a.fresh or 0) > 0
    local ____until = a.minute * 60 + 60 + ____exports.SETTINGS.ReadUntil
    if not read and bot:IsAlive() and now < ____until then
        return
    end
    settling[pid] = nil
    report(bot, a)
end
--- Every frame of a running job, from Wants: the host does not step the job while the bot casts.
local function track(bot, a)
    local ab = bot:GetCurrentActiveAbility()
    local name = ab ~= nil and ab ~= nil and ab:GetName() or nil
    if name ~= nil and name ~= a.lastCast then
        a.casts = a.casts or ({})
        local ____a_casts_8 = a.casts
        ____a_casts_8[#____a_casts_8 + 1] = (name .. "@") .. tostring(sec(a))
    end
    a.lastCast = name
    if DotaTime() < a.minute * 60 + 60 then
        a.seen = a.seen or __TS__New(Set)
        for ____, c in ipairs(bot:GetNearbyNeutralCreeps(SEEN_SCAN, false) or ({})) do
            if c ~= nil and c ~= nil and c:IsAlive() then
                a.seen:add(c)
            end
        end
    end
    sample59(bot, a)
    if a.hit0 ~= nil then
        local n = a.aim
        if a.dmg == nil and n ~= nil and not n:IsNull() and (not n:IsAlive() or n:GetHealth() < (a.aimHp or 0)) then
            a.dmg = sec(a)
        end
        if a.react == nil and campTargets(bot) then
            a.react = sec(a)
        end
    end
    if a.aggro ~= nil then
        a.lane = math.max(
            a.lane or 0,
            laneNear(bot, a)
        )
    end
    if DotaTime() < a.minute * 60 + 59.5 then
        if a.aggro ~= nil then
            a.trk = follow(
                bot,
                a,
                a.trk,
                a.campUnits,
                a.campIdx
            )
        end
    end
end
LANE_NEAR = 900
--- Neutral scan radius for the seen set (the API's maximum).
SEEN_SCAN = 1600
--- What the bot sees of the camp as the attempt ends, so a `no_target` reads as an empty camp or a wrong box from the log.
local function look(bot, a)
    local sp = Camps.SpawnerByIdx(a.campIdx)
    if sp == nil or not bot:IsAlive() then
        return
    end
    local near = 0
    for ____, c in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.NeutralSearch,
        false
    ) or ({})) do
        if c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() then
            near = near + 1
        end
    end
    a.near = near
    a.inbox = Stacking.NeutralsInBox(bot, a.campIdx)
    a.dist = math.floor(GetUnitToLocationDistance(bot, sp.location))
    a.vis = IsLocationVisible(sp.location) and 1 or 0
end
--- One `ev=job` line at each end of a started attempt; `why` on the end line is the `ev=stack` line's.
local function jobLine(bot, a, phase, why)
    Telemetry.Event(
        "job",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"job", "stack"},
            {"aid", a.aid},
            {
                "tgt",
                phase == "start" and "camp:" .. tostring(a.campIdx) or nil
            },
            {"phase", phase},
            {"why", why},
            {"host", a.host},
            unpack(phase == "end" and ({{"hit", a.hit == true and 1 or 0}}) or ({}))
        }
    )
end
local function finish(bot, a, result)
    local pid = bot:GetPlayerID()
    running[pid] = nil
    a.why = result.success and "ok" or result.reason .. (result.message ~= nil and ":" .. result.message or "")
    a.away = math.floor((DotaTime() - a.startedAt) * 10) / 10
    a.death = (result.reason == "dead" or not bot:IsAlive()) and 1 or 0
    jobLine(bot, a, "end", a.why)
    look(bot, a)
    if a.aggro ~= nil and a.death == 0 then
        settling[pid] = a
        readOutcome(bot)
    else
        report(bot, a)
    end
end
START_GATES = {
    hit = true,
    threat = true,
    hp = true,
    ["low-hp"] = true,
    ["enemy-near"] = true
}
--- The row's stack runs for this hero.
function ____exports.Running(bot)
    return running[bot:GetPlayerID()] ~= nil
end
--- Steps the row's running stack in farm's Think when the decider does not (`Chooser.FarmThink`); false when none runs.
function ____exports.Step(bot)
    return running[bot:GetPlayerID()] ~= nil and Tasks.Step(bot, ROW_HOST)
end
--- Ends a running job; its line reports `cancelled:<why>`.
function ____exports.End(bot, why)
    if running[bot:GetPlayerID()] ~= nil then
        Tasks.Cancel(bot, "cancelled", why)
    end
end
--- Counts an idle relocation the chooser's idle hook held while the stack ran (`idle` on the line).
function ____exports.NoteIdleHeld(bot)
    local a = running[bot:GetPlayerID()]
    if a ~= nil then
        a.idle = (a.idle or 0) + 1
    end
end
--- The stack row (families proposal s5, lanecamp's stack-then-pull group; switch Ours.SupportPull, the pull's: one group, one switch):
-- the lane's puller stacks its pull camp whenever its record of the camp (CampRead Known) is under the pull's bar, so the
-- pull, which starts only into a strong camp, takes the wave. One `ev=choice kind=stack` line per minute from the first spawn's, at the leave time (want: the camp holds neutrals, under the bar).
local function rowOn(bot, camp)
    return Ours.On("SupportPull") and camp.IsPuller(bot) and not Drill.Held(bot)
end
ROW_HOST = BotMode.Farm
--- This minute's stack of the lane's pull camp, once the leave time is reached; undefined before it or once decided.
local function rowSlot(bot, now, camp)
    local minute = math.floor(now / GameRules.NEUTRAL_EVERY)
    if minute * GameRules.NEUTRAL_EVERY < GameRules.NEUTRAL_FIRST then
        return nil
    end
    local ____opt_18 = rowMinutes[bot:GetPlayerID()]
    if (____opt_18 and ____opt_18[minute]) == true or now < minute * GameRules.NEUTRAL_EVERY + ____exports.SETTINGS.LookFrom then
        return nil
    end
    local sp = camp.SpawnerFor(bot)
    local ____temp_20
    if sp ~= nil then
        ____temp_20 = __TS__ArrayFind(
            ____exports.Candidates(bot:GetTeam()),
            function(____, d) return d.campIdx == sp.idx end
        )
    else
        ____temp_20 = nil
    end
    local data = ____temp_20
    if sp == nil or data == nil then
        return nil
    end
    local stand = ____exports.Stand(sp, data)
    local aggroAt = minute * 60 + ____exports.SingleSec(data)
    local late = Ours.On("StackLate")
    local walk = late and Walk.Eta(bot, stand) or travel(bot, stand)
    if now < aggroAt - walk - (late and ____exports.SETTINGS.LateLead or ____exports.SETTINGS.Lead) then
        return nil
    end
    return {
        minute = minute,
        data = data,
        sp = sp,
        stand = stand,
        aggroAt = aggroAt,
        walk = walk
    }
end
local function rowLine(bot, slot, go, want, why, known, src, aid)
    if src == nil then
        src = "own"
    end
    local ____rowMinutes_21, ____temp_22 = rowMinutes, bot:GetPlayerID()
    if ____rowMinutes_21[____temp_22] == nil then
        ____rowMinutes_21[____temp_22] = {}
    end
    rowMinutes[bot:GetPlayerID()][slot.minute] = true
    rowGate[bot:GetPlayerID()] = nil
    Telemetry.Event(
        "choice",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"kind", "stack"},
            {"aid", aid},
            {"go", go and 1 or 0},
            {"want", want and 1 or 0},
            {"why", why},
            {"src", src},
            {
                "lane",
                bot:GetAssignedLane()
            },
            {
                "slot",
                math.floor(slot.aggroAt * 10) / 10
            },
            {"rn", known.n},
            {"rsrc", known.src},
            {"rage", known.age},
            {"rh", known.held}
        }
    )
end
--- Why the row may not start now: the shared danger read, a hero Valve's attack or a retreat holds, low HP, a cast, channel or queued action.
local function rowBlock(bot)
    if SafeGather.At(
        bot,
        bot:GetLocation(),
        {who = "stack_start"}
    ).level == "deadly" then
        return "enemy-near"
    end
    local own = not Ours.On("BusyFirst")
    local mode = bot:GetActiveMode()
    if (own or not Ours.On("FightFirst")) and mode == BotMode.Attack then
        return "busy"
    end
    if own and mode == BotMode.Retreat then
        return "busy"
    end
    if bot:GetHealth() < bot:GetMaxHealth() * ____exports.SETTINGS.RowMinHp then
        return "low-hp"
    end
    if own and Decider.Acting(bot) then
        return "acting"
    end
    return nil
end
--- A stack is wanted while the camp holds neutrals to pull out and fewer than the pull's bar; an empty camp fills at the mark.
local function rowWants(k, camp)
    return k.n > 0 and k.n < camp.SETTINGS.StrongAt
end
--- Plan s5's denominator where the row is off: the same minute's read at the same leave time, `go=0 why=off src=shadow`.
function ____exports.Shadow(bot)
    if not Telemetry.IsEnabled() or not CampRead.IsPuller(bot) or rowOn(bot, CampRead) or Drill.Held(bot) then
        return
    end
    if not LaneConfig.InLaningPhase() or not bot:IsAlive() then
        return
    end
    local slot = rowSlot(
        bot,
        DotaTime(),
        CampRead
    )
    if slot == nil then
        return
    end
    local known = CampRead.Known(slot.sp)
    rowLine(
        bot,
        slot,
        false,
        rowWants(known, CampRead),
        "off",
        known,
        "shadow"
    )
end
--- The row's `wants`: an offer while a stack runs for the hero, or when this minute's stack should start now.
local function rowOffer(bot, reads)
    local pid = bot:GetPlayerID()
    rowPending[pid] = nil
    local refused = Decider.Refusal(bot, "stack")
    if refused ~= nil then
        rowGate[pid] = refused
    end
    local camp = reads.camp
    if not rowOn(bot, camp) then
        return nil
    end
    readOutcome(bot)
    Tasks.Tick(bot)
    local cur = running[pid]
    if cur ~= nil then
        if bot:WasRecentlyDamagedByAnyHero(3) then
            cur.hit = true
        end
        track(bot, cur)
        return {tgt = "camp:" .. tostring(cur.campIdx)}
    end
    if Tasks.Jobs() == nil or not LaneConfig.InLaningPhase() or not bot:IsAlive() then
        return nil
    end
    local now = DotaTime()
    local slot = rowSlot(bot, now, camp)
    if slot == nil then
        return nil
    end
    local known = camp.Known(slot.sp)
    if not rowWants(known, camp) then
        rowLine(
            bot,
            slot,
            false,
            false,
            known.n > 0 and "strong" or "empty",
            known
        )
        return nil
    end
    local why = rowBlock(bot)
    local by = slot.aggroAt - slot.walk - (Ours.On("StackLate") and ____exports.SETTINGS.LateSlack or ____exports.SETTINGS.MinSlack)
    if now > by then
        rowLine(
            bot,
            slot,
            false,
            true,
            rowGate[pid] or why or "late",
            known
        )
        return nil
    end
    if why ~= nil then
        rowGate[pid] = why
        return nil
    end
    if settling[pid] ~= nil then
        report(bot, settling[pid])
        settling[pid] = nil
    end
    local a = {
        minute = slot.minute,
        campIdx = slot.data.campIdx,
        type = slot.data.type,
        startedAt = now,
        host = ROW_HOST,
        eta = math.floor(Walk.Eta(bot, slot.stand) * 10) / 10
    }
    local plan = ____exports.Plan(
        bot,
        slot.data,
        slot.stand,
        slot.minute,
        a
    )
    rowPending[pid] = {slot = slot, known = known, a = a, plan = plan}
    return {
        tgt = "camp:" .. tostring(slot.data.campIdx),
        by = by,
        at = slot.stand,
        secs = slot.aggroAt - now + slot.walk
    }
end
--- The row's `begin`: starts the stack `rowOffer` decided this round.
local function rowBegin(bot)
    local pid = bot:GetPlayerID()
    local pd = rowPending[pid]
    rowPending[pid] = nil
    if pd == nil then
        return false
    end
    local slot = pd.slot
    local known = pd.known
    local a = pd.a
    local plan = pd.plan
    local ok = Tasks.Start(
        bot,
        {
            name = "stack",
            host = ROW_HOST,
            preemptAfter = ____exports.SETTINGS.PreemptAfter,
            stallAfter = ____exports.SETTINGS.StallAfter,
            onEnd = function(result) return finish(bot, a, result) end
        },
        function(ctx) return body(bot, plan, a, ctx) end
    )
    if not ok then
        rowLine(
            bot,
            slot,
            false,
            true,
            "refused",
            known
        )
        return false
    end
    CampRead.Hold(slot.sp, (slot.minute + 1) * 60 + ____exports.SETTINGS.ReadUntil + 1)
    a.aid = Telemetry.NextAid(pid)
    rowLine(
        bot,
        slot,
        true,
        true,
        nil,
        known,
        "own",
        a.aid
    )
    running[pid] = a
    jobLine(bot, a, "start", "trigger")
    return true
end
local function rowStep(bot)
    Tasks.Step(bot, ROW_HOST)
    return running[bot:GetPlayerID()] == nil
end
--- The hold of the phase the row's running stack is in (`PHASES`), asked each decider round; hard with none running.
local function rowSoft(bot)
    local a = running[bot:GetPlayerID()]
    return a ~= nil and holdOf(a.phase) == "soft"
end
--- The decider's row (registered in index.ts after the pull's).
____exports.ROW = {
    name = "stack",
    wants = rowOffer,
    begin = rowBegin,
    step = rowStep,
    soft = rowSoft
}
return ____exports
