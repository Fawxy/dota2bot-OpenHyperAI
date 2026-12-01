--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArrayMap(self, callbackfn, thisArg)
    local result = {}
    for i = 1, #self do
        result[i] = callbackfn(thisArg, self[i], i - 1, self)
    end
    return result
end

local function __TS__CountVarargs(...)
    return select("#", ...)
end

local function __TS__SparseArrayNew(...)
    local sparseArray = {...}
    sparseArray.sparseLength = __TS__CountVarargs(...)
    return sparseArray
end

local function __TS__SparseArrayPush(sparseArray, ...)
    local args = {...}
    local argsLen = __TS__CountVarargs(...)
    local listLen = sparseArray.sparseLength
    for i = 1, argsLen do
        sparseArray[listLen + i] = args[i]
    end
    sparseArray.sparseLength = listLen + argsLen
end

local function __TS__SparseArraySpread(sparseArray)
    local _unpack = unpack or table.unpack
    return _unpack(sparseArray, 1, sparseArray.sparseLength)
end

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

local function __TS__ArrayFind(self, predicate, thisArg)
    for i = 1, #self do
        local elem = self[i]
        if predicate(thisArg, elem, i - 1, self) then
            return elem
        end
    end
    return nil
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

local function __TS__ArraySplice(self, ...)
    local args = {...}
    local len = #self
    local actualArgumentCount = __TS__CountVarargs(...)
    local start = args[1]
    local deleteCount = args[2]
    if start < 0 then
        start = len + start
        if start < 0 then
            start = 0
        end
    elseif start > len then
        start = len
    end
    local itemCount = actualArgumentCount - 2
    if itemCount < 0 then
        itemCount = 0
    end
    local actualDeleteCount
    if actualArgumentCount == 0 then
        actualDeleteCount = 0
    elseif actualArgumentCount == 1 then
        actualDeleteCount = len - start
    else
        actualDeleteCount = deleteCount or 0
        if actualDeleteCount < 0 then
            actualDeleteCount = 0
        end
        if actualDeleteCount > len - start then
            actualDeleteCount = len - start
        end
    end
    local out = {}
    for k = 1, actualDeleteCount do
        local from = start + k
        if self[from] ~= nil then
            out[k] = self[from]
        end
    end
    if itemCount < actualDeleteCount then
        for k = start + 1, len - actualDeleteCount do
            local from = k + actualDeleteCount
            local to = k + itemCount
            if self[from] then
                self[to] = self[from]
            else
                self[to] = nil
            end
        end
        for k = len - actualDeleteCount + itemCount + 1, len do
            self[k] = nil
        end
    elseif itemCount > actualDeleteCount then
        for k = len - actualDeleteCount, start + 1, -1 do
            local from = k + actualDeleteCount
            local to = k + itemCount
            if self[from] then
                self[to] = self[from]
            else
                self[to] = nil
            end
        end
    end
    local j = start + 1
    for i = 3, actualArgumentCount do
        self[j] = args[i]
        j = j + 1
    end
    for k = #self, len - actualDeleteCount + itemCount + 1, -1 do
        self[k] = nil
    end
    return out
end
-- End of Lua Library inline imports
local ____exports = {}
local setDir, edgeToward, setExit, near, dist, sec, hpPct, phase, follow, trkField, laneNear, freshInBox, isFirst, campTargets, campNeutrals, describe, log, firstRes, recordOutcome, atOpen, report, doubleFields, winField, winOff, targetDist, sample59, rowOn, override, exits, EXIT_DIRS, TRI_SE, SHRINE_LANE, settling, LANE_NEAR, SEEN_SCAN, START_GATES, probe
local GameRules = require(GetScriptDirectory().."/FunLib/humaniser/game_rules")
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Team = ____dota.Team
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Overrides = require(GetScriptDirectory().."/FunLib/humaniser/overrides")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local SafeGather = require(GetScriptDirectory().."/FunLib/humaniser/safe_gather")
local Stacking = require(GetScriptDirectory().."/FunLib/humaniser/stacking")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
function setDir(sp)
    local ____array_2 = __TS__SparseArrayNew(unpack(override("ShrineLane") == true and SHRINE_LANE or ({})))
    __TS__SparseArrayPush(
        ____array_2,
        unpack(override("TriNW") == true and ({}) or TRI_SE)
    )
    local first = {__TS__SparseArraySpread(____array_2)}
    local ____array_3 = __TS__SparseArrayNew(unpack(first))
    __TS__SparseArrayPush(
        ____array_3,
        unpack(EXIT_DIRS)
    )
    for ____, e in ipairs({__TS__SparseArraySpread(____array_3)}) do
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
--- Where the bot waits for the hit: StandOffset past the box edge, on the walk-off side unless a hand-set entry names its own.
function ____exports.Stand(sp, data)
    local e = setDir(sp)
    local side = e ~= nil and e.sx ~= nil and edgeToward(sp, e.sx, e.sy) or ____exports.ExitPath(sp, data)[1]
    return Camps.StandPoint(
        sp,
        side,
        LaneConfig.Settings().Radii.StandOffset
    )
end
function dist(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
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
    if a.first ~= nil and a.first.aggro == nil then
        if l == "wait" then
            a.first.arr = a.first.arr or sec(a)
        end
        if l == "aggro" and a.first.hit0 == nil then
            a.first.hit0 = sec(a)
            a.first.hpa = hpPct(bot)
        end
        return
    end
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
            local __continue169
            repeat
                if n:IsNull() or not n:IsAlive() or not n:CanBeSeen() then
                    __continue169 = true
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
                __continue169 = true
            until true
            if not __continue169 then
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
        local ____temp_18 = c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and Camps.InBox(
            campIdx,
            c:GetLocation(),
            margin
        )
        if ____temp_18 then
            local ____opt_15 = a.seen
            local ____temp_17 = ____opt_15 and ____opt_15:has(c)
            if ____temp_17 == nil then
                ____temp_17 = false
            end
            ____temp_18 = not ____temp_17
        end
        if ____temp_18 then
            n = n + 1
        end
    end
    return n
end
function isFirst(a, n)
    local ____opt_25 = a and a.first
    local ____opt_19 = ____opt_25 and ____opt_25.units
    if ____opt_19 ~= nil then
        local ____opt_20 = a and a.first
        ____opt_19 = __TS__ArrayIncludes(____opt_20 and ____opt_20.units, n)
    end
    local ____opt_19_29 = ____opt_19
    if ____opt_19_29 == nil then
        ____opt_19_29 = false
    end
    return ____opt_19_29
end
function campTargets(bot, a)
    for ____, n in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.NeutralSearch,
        false
    ) or ({})) do
        if n ~= nil and n ~= nil and n:IsAlive() and n:CanBeSeen() and not isFirst(a, n) and n:GetAttackTarget() == bot then
            return true
        end
    end
    return false
end
function campNeutrals(bot, campIdx, target, a)
    local out = {}
    local margin = LaneConfig.Settings().Radii.BoxMargin
    for ____, c in ipairs(bot:GetNearbyNeutralCreeps(
        LaneConfig.Settings().Radii.StackCountScan,
        false
    ) or ({})) do
        if c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and not isFirst(a, c) and (c == target or Camps.InBox(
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
            local __continue199
            repeat
                if n:IsNull() or not n:IsAlive() then
                    parts[#parts + 1] = "dead"
                    __continue199 = true
                    break
                end
                local name = (string.gsub(
                    n:GetUnitName(),
                    "npc_dota_neutral_",
                    ""
                ))
                if sp == nil or not n:CanBeSeen() then
                    parts[#parts + 1] = name .. ":?"
                    __continue199 = true
                    break
                end
                local d = math.floor(GetUnitToLocationDistance(n, sp.location))
                local inBox = Camps.InBox(
                    campIdx,
                    n:GetLocation(),
                    0
                ) and "in" or "out"
                parts[#parts + 1] = (((((name .. ":") .. tostring(d)) .. ":") .. inBox) .. ":") .. (n:GetAttackTarget() == bot and "a" or "-")
                __continue199 = true
            until true
            if not __continue199 then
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
function firstRes(f)
    return f.aggro == nil and "failed" or ((f.fresh or 0) > 0 and "stacked" or (f.chk == nil and "unseen" or "not_stacked"))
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
    if a.row == true and sp ~= nil then
        if landed then
            local ____CampRead_NoteStack_32 = CampRead.NoteStack
            local ____temp_31 = a.campUnits or ({})
            local ____temp_30
            if res == "stacked" then
                ____temp_30 = a.fresh
            else
                ____temp_30 = res == "not_stacked" and 0 or nil
            end
            ____CampRead_NoteStack_32(sp, ____temp_31, ____temp_30)
        else
            CampRead.Hold(sp, 0)
        end
    end
    if a.first ~= nil then
        recordOutcome(
            a.first.campIdx,
            a.minute,
            firstRes(a.first)
        )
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
            },
            unpack(doubleFields(a))
        }
    )
end
function doubleFields(a)
    if a.double == nil then
        return {}
    end
    local f = a.first
    if f == nil then
        return {{"double", a.double}, {"dwhy", a.dwhy or "?"}}
    end
    local landed = f.aggro ~= nil
    return {
        {"double", a.double},
        {
            "fres",
            firstRes(f)
        },
        {
            "fscount",
            Stacking.StackCount(f.campIdx)
        },
        {"fcamp", f.campIdx},
        {"ftype", f.type},
        {
            "faggro",
            landed and math.floor(f.aggro * 10) / 10 or "?"
        },
        {"fbefore", f.before or "?"},
        {"ffresh", f.fresh or "?"},
        {"fbox59", f.box59 or "?"},
        {"fhitd", f.hitd or "?"},
        {"farr", f.arr or "?"},
        {"fseen", f.seen or 0},
        {"fchk", f.chk or "?"},
        {"fhit0", f.hit0 or "?"},
        {"fhpa", f.hpa or "?"},
        {"fauto", f.auto or "?"},
        {"fn2", f.n2 or "?"},
        {"fn59", f.n59 or "?"},
        {
            "ftrk",
            landed and trkField(f.units, f.trk) or "?"
        },
        {"fearly", f.early or 0},
        {"early", a.early or 0},
        {
            "fwin",
            winField(f.campIdx)
        },
        {
            "fwoff",
            landed and winOff(f.campIdx, f.aggro) or "?"
        }
    }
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
    local f = a.first
    if f ~= nil and f.aggro ~= nil then
        if f.n2 == nil and DotaTime() >= a.minute * 60 + f.aggro + 2 then
            f.n2 = describe(bot, f.units, f.campIdx)
        end
        if f.n59 == nil and DotaTime() >= a.minute * 60 + 59.5 then
            f.n59 = describe(bot, f.units, f.campIdx)
            f.box59 = Stacking.NeutralsInBox(bot, f.campIdx)
        end
    end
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
function rowOn(bot, camp)
    return Ours.On("SupportPull") and camp.IsPuller(bot) and not Drill.Held(bot)
end
____exports.SETTINGS = {
    TriggerMinutes = {3, 5, 7},
    LookFrom = 15,
    Lead = 9,
    MinSlack = 3,
    ApproachLead = 6,
    ApproachDist = 250,
    StallAfter = 4,
    PreemptAfter = 1,
    ExitTowardLane = true,
    ReadUntil = 5,
    AwayMax = math.huge,
    DoubleSlack = 0.5,
    DoubleNeedsCarry = true,
    NeutralSpread = 150,
    DoubleLead = 5,
    DoubleReadUntil = 12,
    WaitClear = 850,
    PileEarlier = 0.5,
    PileSize = 4,
    PileEarlierMax = 1.5,
    RowMinHp = 0.5
}
override = Overrides.Get
--- A drill benches this hero or makes it a statue (humaniser/drill.ts).
function ____exports.Benched(bot)
    return Drill.Held(bot)
end
--- A held hero's step (fountain or statue spot). False when the hero is not held.
function ____exports.Bench(bot)
    return Drill.Hold(bot)
end
--- Seconds after :00 the job ends: the verb's walk-off runs to :00 + StackExitUntil.
local function jobEnd()
    return LaneConfig.Settings().Timing.StackExitUntil
end
--- AwayMax, or no limit with Overrides.StackFar (scenario games only).
local function awayMax()
    return override("StackFar") == true and math.huge or ____exports.SETTINGS.AwayMax
end
--- The minutes with an attempt: TriggerMinutes, or the rep minutes of a drill that forces the stack (drill `stack`).
function ____exports.Minutes()
    local ____opt_0 = Drill.Active()
    local fixed = ____opt_0 and ____opt_0.stackMinutes
    if fixed ~= nil then
        return fixed
    end
    local reps = Drill.RepTimes("stack")
    if reps == nil then
        return ____exports.SETTINGS.TriggerMinutes
    end
    return __TS__ArrayMap(
        reps,
        function(____, t) return math.floor(t / 60) end
    )
end
local handled = {}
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
    {x = 1064, y = 2580, dx = 0.71, dy = 0.71}
}
TRI_SE = {{
    x = 3392,
    y = -1408,
    dx = 0.71,
    dy = -0.71,
    sx = 0.55,
    sy = 0.83
}}
SHRINE_LANE = {{x = -8313, y = -553, dx = 1, dy = 0}, {
    x = 7928,
    y = -120,
    dx = -1,
    dy = 0,
    sx = 0,
    sy = 1
}}
local PAIRS = {{
    x = 3978,
    y = -5027,
    fx = 4649,
    fy = -3699,
    fsec = 51.5,
    sec = 55,
    pos = 5,
    face = false
}, {
    x = -3911,
    y = 4829,
    fx = -4824,
    fy = 3915,
    fsec = 54,
    sec = 56,
    pos = 5,
    face = false
}, {
    x = -4013,
    y = 992,
    fx = -5015,
    fy = -96,
    fsec = 52.5,
    sec = 55,
    pos = 4,
    face = true
}, {
    x = 3392,
    y = -1408,
    fx = 4352,
    fy = 48,
    fsec = 52.25,
    sec = 54.25,
    pos = 4,
    face = true
}}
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
--- The pos4's single camps, taken in turn with its pairs: each wisdom shrine's large camp (good_13, evil_7).
local POS4_SINGLES = {{x = -8313, y = -553}, {x = 7928, y = -120}}
local function campAt(team, x, y)
    for ____, s in ipairs(Camps.Spawners()) do
        do
            local __continue27
            repeat
                if s.team ~= team or not near(s.location, x, y) or (Stacking.Window(s.idx)) == nil then
                    __continue27 = true
                    break
                end
                local d = Camps.ByIdx(s.idx, s.team)
                if d ~= nil and d.stack ~= nil then
                    return d
                end
                __continue27 = true
            until true
            if not __continue27 then
                break
            end
        end
    end
    return nil
end
local function resolvePair(p, team)
    local b = campAt(team, p.x, p.y)
    local a = campAt(team, p.fx, p.fy)
    if a == nil or b == nil then
        return nil
    end
    local spa = Camps.SpawnerByIdx(a.campIdx)
    local stand = p.face and Camps.StandPoint(
        spa,
        Camps.SpawnerByIdx(b.campIdx).location,
        LaneConfig.Settings().Radii.StandOffset
    ) or ____exports.Stand(spa, a)
    local late = p.fx == 4352 and p.fy == 48 and type(override("TriLate")) == "number" and override("TriLate") or 0
    return {
        b = b,
        a = a,
        fsec = p.fsec + late,
        sec = p.sec,
        stand = stand
    }
end
--- The clear test (core, spawner idx, stacks) -> the core could clear it; tests replace it.
local carryClear = CampClear.CanClear
function ____exports.SetCarryClear(f)
    carryClear = f
end
--- Whether `team`'s pos1 could clear camp A of `d` with one more stack in it; true when there is no pos1 or no model.
local function carryClears(team, d)
    if not ____exports.SETTINGS.DoubleNeedsCarry then
        return true
    end
    do
        local i = 1
        while i <= 5 do
            do
                local __continue36
                repeat
                    local u = GetTeamMember(i)
                    if u == nil or u == nil or u:GetTeam() ~= team or LaneConfig.PositionOf(u) ~= 1 then
                        __continue36 = true
                        break
                    end
                    return carryClear(
                        u,
                        d.a.campIdx,
                        Stacking.StackCount(d.a.campIdx) + 1
                    )
                until true
                if not __continue36 then
                    break
                end
            end
            i = i + 1
        end
    end
    return true
end
--- The pos5's pair for its nearest camp, which may be either camp of it: the pos5 stood nearer camp A (the large one) in
-- 14 of 20 started attempts (probe ds1), and the pair then never ran.
function ____exports.Partner(data)
    local sp = Camps.SpawnerByIdx(data.campIdx)
    if sp == nil then
        return nil
    end
    for ____, p in ipairs(PAIRS) do
        if p.pos == 5 and (near(sp.location, p.x, p.y) or near(sp.location, p.fx, p.fy)) then
            return resolvePair(p, sp.team)
        end
    end
    return nil
end
--- The pos4's camp in `minute`, and its pair when that camp is a pair's camp B: its team's ancient pair, or its single
-- camps in turn when no pair resolves (a placeholder like the trigger: S.2b). The pairs and singles alternated by minute
-- until 06/11/2026; user mark review: the pos4 took the shrine's hard camp at 3:5x and 7:5x when the ancient double was
-- the stack to make.
function ____exports.Pos4For(team, minute)
    local list = {}
    for ____, p in ipairs(PAIRS) do
        local ____temp_4
        if p.pos == 4 then
            ____temp_4 = resolvePair(p, team)
        else
            ____temp_4 = nil
        end
        local d = ____temp_4
        if d ~= nil then
            list[#list + 1] = {d.b, d}
        end
    end
    for ____, c in ipairs(POS4_SINGLES) do
        local b = campAt(team, c.x, c.y)
        if b ~= nil then
            list[#list + 1] = {b, nil}
        end
    end
    if #list > 0 and list[1][2] ~= nil then
        return list[1]
    end
    return #list > 0 and list[math.floor(minute / 2) % #list + 1] or nil
end
--- The pos4's pair in `minute`, if that minute's camp is a pair's.
function ____exports.PairFor(team, minute)
    local ____opt_5 = ____exports.Pos4For(team, minute)
    return ____opt_5 and ____opt_5[2]
end
--- The walk from where A was hit to hitting B fits between the two hits: B's neutral is hit from attack range of its box,
-- so a ranged hero walks less than a melee one (EC-063's table: most pairs fit a ranged hero only). A is hit from the
-- stand, or from attack range plus NeutralSpread of A's origin when the stand is further out; that walk in counts too.
function ____exports.Fits(bot, d)
    local spa = Camps.SpawnerByIdx(d.a.campIdx)
    local spb = Camps.SpawnerByIdx(d.b.campIdx)
    local da = math.max(
        1,
        dist(d.stand, spa.location)
    )
    local inA = math.max(
        0,
        da - bot:GetAttackRange() - ____exports.SETTINGS.NeutralSpread
    ) / da
    local from = Vector(d.stand.x + (spa.location.x - d.stand.x) * inA, d.stand.y + (spa.location.y - d.stand.y) * inA, d.stand.z)
    local reach = bot:GetAttackRange() + (spb.max.x - spb.min.x) / 2
    local walk = (math.max(
        0,
        dist(from, spb.location) - reach
    ) + inA * da) / math.max(
        1,
        bot:GetCurrentMovementSpeed()
    )
    return walk + ____exports.SETTINGS.DoubleSlack <= d.sec - d.fsec
end
local gateWhy = {}
--- The stack row's minutes decided (by player, then minute) and why its start is held this minute.
local rowMinutes = {}
local rowGate = {}
local running = {}
--- The stack's phases and each one's hold (offers proposal s6 and s9 step 3f, ARCHITECTURE rule 8), read by the row's `soft`
-- each decider round. They are the verb's labels (job_verbs.ts `aggroCamp`, `stack`): `travel` the walk to the stand point,
-- `wait` the stand and, mostly, the step in towards an unseen camp (ApproachLead s before the hit; under `travel` only when
-- the hero arrives already inside it), `aggro` the hit to its confirmation, `exit` the walk-off along the exit path and the
-- stay out until :00 + StackExitUntil. A soft `wait` would cover that step in: name it in the merge that softens it. A double repeats travel, wait and aggro for its second camp. All hard as built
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
local campsLogged = false
--- One `ev=camp` line per spawner, once the spawner list is final: the boxes a replay grader needs (the replay has none).
local function logCamps()
    if campsLogged then
        return
    end
    local list = Camps.Spawners()
    if #list == 0 then
        return
    end
    campsLogged = true
    for ____, sp in ipairs(list) do
        Telemetry.Event(
            "camp",
            {
                {"idx", sp.idx},
                {"team", sp.team},
                {"type", sp.type},
                {
                    "x",
                    math.floor(sp.location.x)
                },
                {
                    "y",
                    math.floor(sp.location.y)
                },
                {
                    "x0",
                    math.floor(sp.min.x)
                },
                {
                    "y0",
                    math.floor(sp.min.y)
                },
                {
                    "x1",
                    math.floor(sp.max.x)
                },
                {
                    "y1",
                    math.floor(sp.max.y)
                }
            }
        )
    end
end
--- Overrides.Sweep: camps a pos5 has started a job on this game.
local swept = {}
--- Overrides.Sweep: the stand point a pos5 walks to and waits at when its next camp was out of reach this minute (the
-- far camps skipped `late` every minute in sweepfara/sweepfarc, 01/11/2026).
local prewalk = {}
--- Overrides.Sweep: the nearest own-side camp with a stack window, ancients too, that `pid` has not tried yet.
local function SweepNext(bot)
    local done = swept[bot:GetPlayerID()] or ({})
    local only = override("SweepCamps")
    local list = type(only) == "string" and ({}) or nil
    if list ~= nil then
        for n in string.gmatch(only, "%d+") do
            list[tonumber(n)] = true
        end
    end
    local best
    local stand
    for ____, s in ipairs(Camps.Spawners()) do
        do
            local __continue65
            repeat
                if s.team ~= bot:GetTeam() or done[s.idx] or list ~= nil and not list[s.idx] or (Stacking.Window(s.idx)) == nil then
                    __continue65 = true
                    break
                end
                local data = Camps.ByIdx(s.idx, s.team)
                if data == nil or data.stack == nil then
                    __continue65 = true
                    break
                end
                local p = ____exports.Stand(s, data)
                if stand == nil or dist(
                    bot:GetLocation(),
                    p
                ) < dist(
                    bot:GetLocation(),
                    stand
                ) then
                    best, stand = data, p
                end
                __continue65 = true
            until true
            if not __continue65 then
                break
            end
        end
    end
    return best, stand
end
function ____exports.ResetCache()
    campsLogged = false
    for k in pairs(probe) do
        __TS__Delete(probe, k)
    end
    for k in pairs(swept) do
        __TS__Delete(swept, k)
    end
    for k in pairs(prewalk) do
        __TS__Delete(prewalk, k)
    end
    for k in pairs(handled) do
        __TS__Delete(handled, k)
    end
    for k in pairs(gateWhy) do
        __TS__Delete(gateWhy, k)
    end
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
--- The switch is on and `bot` is position 5, or position 4 with Ours.DoubleStack (it stacks its listed camps only: `Pos4For`).
function ____exports.Applies(bot)
    if not Ours.On("StackExecute") or rowOn(bot, CampRead) then
        return false
    end
    local pos = LaneConfig.PositionOf(bot)
    return TripTable.Does("stack", pos) and (pos ~= 4 or Ours.On("DoubleStack"))
end
--- Own-side, not ancient, with a Valve stack window: the camps this job may stack.
function ____exports.Candidates(team)
    local out = {}
    for ____, s in ipairs(Camps.Spawners()) do
        do
            local __continue97
            repeat
                if s.team ~= team or s.type == "ancient" or (Stacking.Window(s.idx)) == nil then
                    __continue97 = true
                    break
                end
                local data = Camps.ByIdx(s.idx, team)
                if data ~= nil and data.stack ~= nil then
                    out[#out + 1] = data
                end
                __continue97 = true
            until true
            if not __continue97 then
                break
            end
        end
    end
    return out
end
--- The lane's first pull camp as a stack camp, with its stand point (a drill with `stackMinutes`: the stacked pull's rig).
local function pullCamp(bot)
    local lane = bot:GetAssignedLane()
    local c = Camps.PullCampsFor(
        bot:GetTeam(),
        lane
    )[1]
    local ____temp_7
    if c ~= nil then
        ____temp_7 = __TS__ArrayFind(
            ____exports.Candidates(bot:GetTeam()),
            function(____, d) return d.campIdx == c.campIdx end
        )
    else
        ____temp_7 = nil
    end
    local data = ____temp_7
    return data, data ~= nil and ____exports.Stand(
        Camps.SpawnerByIdx(data.campIdx),
        data
    ) or nil
end
--- The candidate whose stand point is nearest `loc`, with that stand point.
function ____exports.Nearest(team, loc)
    local best
    local stand
    for ____, data in ipairs(____exports.Candidates(team)) do
        local sp = Camps.SpawnerByIdx(data.campIdx)
        local p = ____exports.Stand(sp, data)
        if stand == nil or dist(loc, p) < dist(loc, stand) then
            best = data
            stand = p
        end
    end
    return best, stand
end
--- The verb's camp for `sp`, waiting at `stand`; `others` are neutrals that are not this camp (a double's camp A).
local function campFor(bot, sp, stand, others, pile)
    local r = LaneConfig.Settings().Radii
    local o = sp.location
    local d = math.max(1, ((stand.x - o.x) ^ 2 + (stand.y - o.y) ^ 2) ^ 0.5)
    local close = math.min(d, ____exports.SETTINGS.ApproachDist)
    local approach = Vector(o.x + (stand.x - o.x) * close / d, o.y + (stand.y - o.y) * close / d, o.z)
    local camp = {
        stand = stand,
        box = {min = sp.min, max = sp.max},
        origin = sp.location,
        margin = r.BoxMargin,
        search = r.NeutralSearch,
        confirmed = function() return Stacking.NeutralTargets(bot) end,
        approach = approach
    }
    if pile ~= nil then
        camp.earlier = function()
            local skip = others and others() or ({})
            local n = 0
            for ____, c in ipairs(bot:GetNearbyNeutralCreeps(r.StackCountScan, false) or ({})) do
                if c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and not __TS__ArrayIncludes(skip, c) and Camps.InBox(
                    sp.idx,
                    c:GetLocation(),
                    r.BoxMargin
                ) then
                    n = n + 1
                end
            end
            local e = math.min(
                ____exports.SETTINGS.PileEarlierMax,
                ____exports.SETTINGS.PileEarlier * math.floor(math.max(0, n - 1) / ____exports.SETTINGS.PileSize)
            )
            pile.early = math.max(pile.early or 0, e)
            return pile.early
        end
    end
    if others == nil then
        return camp
    end
    local function other(n)
        return __TS__ArrayIncludes(
            others() or ({}),
            n
        )
    end
    camp.pick = function()
        local best
        for ____, n in ipairs(bot:GetNearbyNeutralCreeps(r.NeutralSearch, false) or ({})) do
            do
                local __continue117
                repeat
                    if n == nil or n == nil or not n:IsAlive() or not n:CanBeSeen() or other(n) or not Camps.InBox(
                        sp.idx,
                        n:GetLocation(),
                        r.BoxMargin
                    ) then
                        __continue117 = true
                        break
                    end
                    if best == nil or GetUnitToUnitDistance(bot, n) < GetUnitToUnitDistance(bot, best) then
                        best = n
                    end
                    __continue117 = true
                until true
                if not __continue117 then
                    break
                end
            end
        end
        return best
    end
    camp.confirmed = function()
        for ____, n in ipairs(bot:GetNearbyNeutralCreeps(r.NeutralSearch, false) or ({})) do
            if n ~= nil and n ~= nil and n:IsAlive() and n:CanBeSeen() and not other(n) and n:GetAttackTarget() == bot then
                return true
            end
        end
        return false
    end
    return camp
end
function ____exports.Plan(bot, data, stand, minute, a)
    local sp = Camps.SpawnerByIdx(data.campIdx)
    local r = LaneConfig.Settings().Radii
    local t = LaneConfig.Settings().Timing
    local start = minute * 60
    local f = a.first
    local ____temp_10
    if f ~= nil then
        ____temp_10 = Camps.ByIdx(f.campIdx)
    else
        ____temp_10 = nil
    end
    local fd = ____temp_10
    local ____temp_11
    if f ~= nil then
        ____temp_11 = Camps.SpawnerByIdx(f.campIdx)
    else
        ____temp_11 = nil
    end
    local fsp = ____temp_11
    local first = f ~= nil and fd ~= nil and fsp ~= nil and ({
        camp = campFor(
            bot,
            fsp,
            f.stand,
            nil,
            f
        ),
        aggroAt = start + f.fsec
    }) or nil
    local function firstDone()
        return f == nil or f.aggro ~= nil
    end
    return {
        camp = campFor(
            bot,
            sp,
            stand,
            f ~= nil and (function() return f.units end) or nil,
            f ~= nil and a or nil
        ),
        first = first,
        approachLead = ____exports.SETTINGS.ApproachLead,
        waitClear = f ~= nil and ____exports.SETTINGS.WaitClear or nil,
        aggroAt = start + (first ~= nil and f.sec or ____exports.SingleSec(data)),
        exitPath = ____exports.ExitPath(sp, data),
        exitUntil = start + 60 + t.StackExitUntil,
        arrive = r.JobArrive,
        onTarget = function(n)
            local u = n
            if not firstDone() or a.aim == u then
                return
            end
            a.aim = u
            a.aimHp = u:GetHealth()
        end,
        onAggro = function(info)
            if f ~= nil and f.aggro == nil then
                f.before = Stacking.NeutralsInBox(bot, f.campIdx)
                f.aggro = info.confirmedAt - start
                f.hitd = math.floor(GetUnitToLocationDistance(bot, fsp.location))
                f.units = campNeutrals(bot, f.campIdx, info.target)
                return
            end
            a.target = info.target
            a.campUnits = campNeutrals(bot, data.campIdx, a.target, a)
            a.before = f == nil and Stacking.NeutralsInBox(bot, data.campIdx) or #a.campUnits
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
-- it, and writes the line once every landed camp shows a spawn, the hero dies, or at :00 + ReadUntil. A double's camp A
-- is read the same way.
local function readOutcome(bot)
    local pid = bot:GetPlayerID()
    local a = settling[pid]
    if a == nil then
        return
    end
    local now = DotaTime()
    local f = a.first ~= nil and a.first.aggro ~= nil and a.first or nil
    if bot:IsAlive() then
        if f ~= nil and f.seen == nil and Stacking.BoxInSight(bot, f.campIdx) then
            f.seen = 1
        end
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
            if f ~= nil and Stacking.BoxInSight(bot, f.campIdx) then
                f.chk = f.chk or sec(a)
                f.fresh = math.max(
                    f.fresh or 0,
                    freshInBox(bot, a, f.campIdx)
                )
            end
        end
    end
    local read = (a.fresh or 0) > 0 and (f == nil or (f.fresh or 0) > 0)
    local ____until = a.minute * 60 + 60 + (f ~= nil and ____exports.SETTINGS.DoubleReadUntil or ____exports.SETTINGS.ReadUntil)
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
        local ____a_casts_12 = a.casts
        ____a_casts_12[#____a_casts_12 + 1] = (name .. "@") .. tostring(sec(a))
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
    local f = a.first
    if f ~= nil and f.hit0 == nil and f.auto == nil then
        local tgt = bot:GetAttackTarget()
        if tgt ~= nil and tgt ~= nil and tgt:GetTeam() == Team.Neutral and Camps.InBox(
            f.campIdx,
            tgt:GetLocation(),
            LaneConfig.Settings().Radii.BoxMargin
        ) then
            f.auto = sec(a)
        end
    end
    if a.hit0 ~= nil then
        local n = a.aim
        if a.dmg == nil and n ~= nil and not n:IsNull() and (not n:IsAlive() or n:GetHealth() < (a.aimHp or 0)) then
            a.dmg = sec(a)
        end
        if a.react == nil and campTargets(bot, a) then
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
        if f ~= nil and f.aggro ~= nil then
            f.trk = follow(
                bot,
                a,
                f.trk,
                f.units,
                f.campIdx
            )
        end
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
local VISION_DIRS = 8
local VISION_WAIT = 1
local VISION_WALK = 10
local VISION_WALK_FIRST = 40
probe = {}
local function probePoints(bot)
    local left = {}
    for ____, s in ipairs(Camps.Spawners()) do
        local data = Camps.ByIdx(s.idx, s.team)
        if s.team == bot:GetTeam() and (Stacking.Window(s.idx)) ~= nil and data ~= nil and data.stack ~= nil then
            left[#left + 1] = s
        end
    end
    local out = {}
    local from = bot:GetLocation()
    while #left > 0 do
        local bi = 0
        do
            local i = 1
            while i < #left do
                if dist(from, left[i + 1].location) < dist(from, left[bi + 1].location) then
                    bi = i
                end
                i = i + 1
            end
        end
        local s = __TS__ArraySplice(left, bi, 1)[1]
        out[#out + 1] = {
            camp = s.idx,
            k = -1,
            at = ____exports.Stand(
                s,
                Camps.ByIdx(s.idx, s.team)
            )
        }
        do
            local k = 0
            while k < VISION_DIRS do
                local a = 2 * math.pi * k / VISION_DIRS
                local toward = Vector(
                    s.location.x + 2000 * math.cos(a),
                    s.location.y + 2000 * math.sin(a),
                    s.location.z
                )
                out[#out + 1] = {
                    camp = s.idx,
                    k = k,
                    at = Camps.StandPoint(
                        s,
                        toward,
                        LaneConfig.Settings().Radii.StandOffset
                    )
                }
                k = k + 1
            end
        end
        from = s.location
    end
    return out
end
local function visionProbe(bot)
    if override("VisionProbe") ~= true or DotaTime() < 60 then
        return false
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local ____probe_33, ____pid_34 = probe, pid
    if ____probe_33[____pid_34] == nil then
        ____probe_33[____pid_34] = {
            points = probePoints(bot),
            i = 0,
            since = now
        }
    end
    local st = probe[pid]
    local p = st.points[st.i + 1]
    if p == nil then
        return false
    end
    local there = dist(
        bot:GetLocation(),
        p.at
    ) <= 100
    if there and st.reachedAt == nil then
        st.reachedAt = now
    end
    local walkedOut = not there and now - st.since >= (p.k == -1 and VISION_WALK_FIRST or VISION_WALK)
    if st.reachedAt ~= nil and now - st.reachedAt >= VISION_WAIT or walkedOut then
        local sp = Camps.SpawnerByIdx(p.camp)
        local seen = 0
        for ____, c in ipairs(bot:GetNearbyNeutralCreeps(1600, false) or ({})) do
            if c ~= nil and c ~= nil and c:IsAlive() and c:CanBeSeen() and Camps.InBox(
                p.camp,
                c:GetLocation()
            ) then
                seen = seen + 1
            end
        end
        local tod = GetTimeOfDay()
        Telemetry.Event(
            "visprobe",
            {
                {"pid", pid},
                {"camp", p.camp},
                {"k", p.k},
                {
                    "x",
                    math.floor(p.at.x)
                },
                {
                    "y",
                    math.floor(p.at.y)
                },
                {"reach", walkedOut and 0 or 1},
                {"seen", seen},
                {
                    "vis",
                    IsLocationVisible(sp.location) and 1 or 0
                },
                {"night", (tod < 0.25 or tod > 0.75) and 1 or 0}
            }
        )
        st.i = st.i + 1
        st.since = now
        st.reachedAt = nil
        return true
    end
    bot:Action_MoveToLocation(p.at)
    return true
end
--- Every frame: true while the job runs or as it starts. `blocked` says why a start must wait; `host` is the mode that
-- will step the job.
function ____exports.Wants(bot, blocked, host)
    if not ____exports.Applies(bot) then
        return false
    end
    logCamps()
    readOutcome(bot)
    if override("VisionProbe") == true then
        return DotaTime() >= 60 and (probe[bot:GetPlayerID()] == nil or probe[bot:GetPlayerID()].points[probe[bot:GetPlayerID()].i + 1] ~= nil)
    end
    local pid = bot:GetPlayerID()
    Tasks.Tick(bot)
    if running[pid] ~= nil then
        track(bot, running[pid])
        return true
    end
    local now = DotaTime()
    handled[pid] = handled[pid] or ({})
    for ____, minute in ipairs(____exports.Minutes()) do
        do
            local __continue249
            repeat
                if handled[pid][minute] or now < minute * GameRules.NEUTRAL_EVERY + ____exports.SETTINGS.LookFrom or now >= (minute + 1) * GameRules.NEUTRAL_EVERY then
                    __continue249 = true
                    break
                end
                local pos4 = LaneConfig.PositionOf(bot) == 4
                local ____pos4_36
                if pos4 then
                    ____pos4_36 = ____exports.Pos4For(
                        bot:GetTeam(),
                        minute
                    )
                else
                    ____pos4_36 = nil
                end
                local job = ____pos4_36
                local pair = job and job[2]
                local data, stand = unpack(override("Sweep") == true and ({SweepNext(bot)}) or ({____exports.Nearest(
                    bot:GetTeam(),
                    bot:GetLocation()
                )}))
                if pos4 then
                    data, stand = unpack(job ~= nil and ({
                        job[1],
                        ____exports.Stand(
                            Camps.SpawnerByIdx(job[1].campIdx),
                            job[1]
                        )
                    }) or ({nil, nil}))
                end
                local ____opt_39 = Drill.Active()
                if (____opt_39 and ____opt_39.stackMinutes) ~= nil then
                    data, stand = pullCamp(bot)
                end
                local function skip(why)
                    handled[pid][minute] = true
                    gateWhy[pid] = nil
                    log(bot, minute, {{"res", "skip"}, {"why", why}})
                    return false
                end
                if data == nil or stand == nil or Tasks.Jobs() == nil then
                    return skip("no-camp")
                end
                local ____pos4_42
                if pos4 then
                    ____pos4_42 = pair
                else
                    local ____Ours_On_result_41
                    if Ours.On("DoubleStack") then
                        ____Ours_On_result_41 = ____exports.Partner(data)
                    else
                        ____Ours_On_result_41 = nil
                    end
                    ____pos4_42 = ____Ours_On_result_41
                end
                local fd = ____pos4_42
                local double = fd ~= nil and ____exports.Fits(bot, fd)
                local dwhy = fd ~= nil and not double and "walk" or nil
                if not pos4 and double and not carryClears(
                    bot:GetTeam(),
                    fd
                ) then
                    double = false
                    dwhy = "carry"
                    data, stand = fd.b, ____exports.Stand(
                        Camps.SpawnerByIdx(fd.b.campIdx),
                        fd.b
                    )
                end
                local aggroAt = minute * 60 + ____exports.SingleSec(data)
                local walk = travel(bot, stand)
                local lead = ____exports.SETTINGS.Lead
                if double then
                    local fAt = minute * 60 + fd.fsec
                    local fWalk = travel(bot, fd.stand)
                    dwhy = minute * 60 + 60 + jobEnd() - (fAt - fWalk - ____exports.SETTINGS.MinSlack) > awayMax() and "far" or (now > fAt - fWalk - ____exports.SETTINGS.MinSlack and "late" or nil)
                    double = dwhy == nil
                    if double then
                        aggroAt, walk, lead, data, stand = fAt, fWalk, ____exports.SETTINGS.DoubleLead, fd.b, ____exports.Stand(
                            Camps.SpawnerByIdx(fd.b.campIdx),
                            fd.b
                        )
                    end
                end
                local sweep = override("Sweep") == true
                if now < aggroAt - walk - lead then
                    return sweep and prewalk[pid] ~= nil
                end
                if now > aggroAt - walk - ____exports.SETTINGS.MinSlack then
                    if not sweep then
                        return skip(gateWhy[pid] or "late")
                    end
                    prewalk[pid] = stand
                    return true
                end
                if minute * 60 + 60 + jobEnd() - now > awayMax() then
                    return skip("far")
                end
                local why = blocked(bot, {neutrals = true, at = stand, who = "stack_trip"})
                if why ~= nil then
                    gateWhy[pid] = why
                    return false
                end
                if settling[pid] ~= nil then
                    report(bot, settling[pid])
                    settling[pid] = nil
                end
                local a = {
                    minute = minute,
                    campIdx = data.campIdx,
                    type = data.type,
                    startedAt = now,
                    host = host
                }
                if fd ~= nil then
                    a.double = double and 1 or 0
                end
                a.dwhy = dwhy
                if double then
                    a.first = {
                        campIdx = fd.a.campIdx,
                        type = fd.a.type,
                        stand = fd.stand,
                        fsec = fd.fsec,
                        sec = fd.sec
                    }
                end
                local plan = ____exports.Plan(
                    bot,
                    data,
                    stand,
                    minute,
                    a
                )
                local ok = Tasks.Start(
                    bot,
                    {
                        name = "stack",
                        host = host,
                        preemptAfter = ____exports.SETTINGS.PreemptAfter,
                        stallAfter = ____exports.SETTINGS.StallAfter,
                        onEnd = function(result) return finish(bot, a, result) end
                    },
                    function(ctx) return body(bot, plan, a, ctx) end,
                    "StackJob.Wants"
                )
                if not ok then
                    return skip("refused")
                end
                handled[pid][minute] = true
                if sweep then
                    local ____swept_43, ____pid_44 = swept, pid
                    if ____swept_43[____pid_44] == nil then
                        ____swept_43[____pid_44] = {}
                    end
                    swept[pid][data.campIdx] = true
                end
                prewalk[pid] = nil
                gateWhy[pid] = nil
                running[pid] = a
                a.aid = Telemetry.NextAid(pid)
                jobLine(bot, a, "start", "trigger")
                return true
            until true
            if not __continue249 then
                break
            end
        end
    end
    return false
end
--- This bot's stack minutes still ahead or running at `now`, for its calendar (slice lane-control 3): claimed from LookFrom,
-- leaving at the single stack's hit second less the walk to its stand point and Lead (Wants' own leave; a double leaves
-- earlier, so this is the latest leave), back at the walk-off's end (:00 + StackExitUntil) plus the same walk. Tentative: the lane may take the minute
-- (`skip why=lane`).
function ____exports.CalendarEntries(bot, now)
    if not ____exports.Applies(bot) then
        return {}
    end
    local pid = bot:GetPlayerID()
    local out = {}
    local a = running[pid]
    for ____, minute in ipairs(____exports.Minutes()) do
        do
            local __continue273
            repeat
                local ____end = minute * 60 + 60 + jobEnd()
                if now >= ____end then
                    __continue273 = true
                    break
                end
                if a ~= nil and a.minute == minute then
                    out[#out + 1] = {
                        kind = "stack",
                        key = minute,
                        claim = minute * 60 + ____exports.SETTINGS.LookFrom,
                        leave = a.startedAt,
                        back = ____end,
                        fixed = false,
                        running = true
                    }
                    __continue273 = true
                    break
                end
                local ____opt_46 = handled[pid]
                if (____opt_46 and ____opt_46[minute]) == true or now >= minute * 60 + 60 then
                    __continue273 = true
                    break
                end
                local data, stand = ____exports.Nearest(
                    bot:GetTeam(),
                    bot:GetLocation()
                )
                local pos4 = LaneConfig.PositionOf(bot) == 4
                local ____pos4_48
                if pos4 then
                    ____pos4_48 = ____exports.Pos4For(
                        bot:GetTeam(),
                        minute
                    )
                else
                    ____pos4_48 = nil
                end
                local job = ____pos4_48
                if pos4 then
                    data, stand = unpack(job ~= nil and ({
                        job[1],
                        ____exports.Stand(
                            Camps.SpawnerByIdx(job[1].campIdx),
                            job[1]
                        )
                    }) or ({nil, nil}))
                end
                local ____opt_49 = Drill.Active()
                if (____opt_49 and ____opt_49.stackMinutes) ~= nil then
                    data, stand = pullCamp(bot)
                end
                if data == nil or stand == nil then
                    __continue273 = true
                    break
                end
                local walk = travel(bot, stand)
                local leave = minute * 60 + ____exports.SingleSec(data) - walk - ____exports.SETTINGS.Lead
                local ____pos4_54
                if pos4 then
                    ____pos4_54 = job and job[2]
                else
                    local ____Ours_On_result_53
                    if Ours.On("DoubleStack") then
                        ____Ours_On_result_53 = ____exports.Partner(data)
                    else
                        ____Ours_On_result_53 = nil
                    end
                    ____pos4_54 = ____Ours_On_result_53
                end
                local fd = ____pos4_54
                if fd ~= nil and ____exports.Fits(bot, fd) and (pos4 or carryClears(
                    bot:GetTeam(),
                    fd
                )) then
                    leave = math.min(
                        leave,
                        minute * 60 + fd.fsec - travel(bot, fd.stand) - ____exports.SETTINGS.DoubleLead
                    )
                end
                out[#out + 1] = {
                    kind = "stack",
                    key = minute,
                    claim = minute * 60 + ____exports.SETTINGS.LookFrom,
                    leave = leave,
                    back = ____end + walk,
                    fixed = false
                }
                __continue273 = true
            until true
            if not __continue273 then
                break
            end
        end
    end
    return out
end
--- True while an attempt runs or a trigger minute is still open for this bot (the job chooser's claim between jobs).
function ____exports.Pending(bot)
    if not ____exports.Applies(bot) then
        return false
    end
    local pid = bot:GetPlayerID()
    if running[pid] ~= nil then
        return true
    end
    local now = DotaTime()
    for ____, minute in ipairs(____exports.Minutes()) do
        local ____opt_55 = handled[pid]
        if (____opt_55 and ____opt_55[minute]) ~= true and now >= minute * GameRules.NEUTRAL_EVERY + ____exports.SETTINGS.LookFrom and now < (minute + 1) * GameRules.NEUTRAL_EVERY then
            return true
        end
    end
    return false
end
--- Steps the job; false when none runs.
function ____exports.Step(bot, host)
    if visionProbe(bot) then
        return true
    end
    local pre = prewalk[bot:GetPlayerID()]
    if running[bot:GetPlayerID()] == nil and pre ~= nil then
        bot:Action_MoveToLocation(pre)
        return true
    end
    local a = running[bot:GetPlayerID()]
    if a == nil then
        return false
    end
    return Tasks.Step(bot, host)
end
function ____exports.Running(bot)
    return running[bot:GetPlayerID()] ~= nil
end
--- Ends a running job; its line reports `cancelled:<why>`.
function ____exports.End(bot, why)
    if running[bot:GetPlayerID()] ~= nil then
        Tasks.Cancel(bot, "cancelled", why)
    end
end
--- Hero damage landed during the job.
function ____exports.NoteHit(bot)
    local a = running[bot:GetPlayerID()]
    if a ~= nil then
        a.hit = true
    end
end
--- Counts an idle relocation the chooser held while the job ran (`idle` on the line).
function ____exports.NoteIdleHeld(bot)
    local a = running[bot:GetPlayerID()]
    if a ~= nil then
        a.idle = (a.idle or 0) + 1
    end
end
local ROW_HOST = BotMode.Farm
--- This minute's stack of the lane's pull camp, once the leave time is reached; undefined before it or once decided.
local function rowSlot(bot, now, camp)
    local minute = math.floor(now / GameRules.NEUTRAL_EVERY)
    if minute * GameRules.NEUTRAL_EVERY < GameRules.NEUTRAL_FIRST then
        return nil
    end
    local ____opt_57 = rowMinutes[bot:GetPlayerID()]
    if (____opt_57 and ____opt_57[minute]) == true or now < minute * GameRules.NEUTRAL_EVERY + ____exports.SETTINGS.LookFrom then
        return nil
    end
    local sp = camp.SpawnerFor(bot)
    local ____temp_59
    if sp ~= nil then
        ____temp_59 = __TS__ArrayFind(
            ____exports.Candidates(bot:GetTeam()),
            function(____, d) return d.campIdx == sp.idx end
        )
    else
        ____temp_59 = nil
    end
    local data = ____temp_59
    if sp == nil or data == nil then
        return nil
    end
    local stand = ____exports.Stand(sp, data)
    local aggroAt = minute * 60 + ____exports.SingleSec(data)
    local walk = travel(bot, stand)
    if now < aggroAt - walk - ____exports.SETTINGS.Lead then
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
    local ____rowMinutes_60, ____temp_61 = rowMinutes, bot:GetPlayerID()
    if ____rowMinutes_60[____temp_61] == nil then
        ____rowMinutes_60[____temp_61] = {}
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
    local by = slot.aggroAt - slot.walk - ____exports.SETTINGS.MinSlack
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
        row = true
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
--- The stack row's stack runs for this hero (the chooser's stack job does not count).
function ____exports.RowRunning(bot)
    local ____opt_63 = running[bot:GetPlayerID()]
    return (____opt_63 and ____opt_63.row) == true
end
local function rowStep(bot)
    Tasks.Step(bot, ROW_HOST)
    return running[bot:GetPlayerID()] == nil
end
--- The hold of the phase the row's running stack is in (`PHASES`), asked each decider round; hard with none running (the
-- chooser's stack job is not the row's).
local function rowSoft(bot)
    local a = running[bot:GetPlayerID()]
    return a ~= nil and a.row == true and holdOf(a.phase) == "soft"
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
