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
-- End of Lua Library inline imports
local ____exports = {}
local DangerRead = require(GetScriptDirectory().."/FunLib/humaniser/danger_read")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
____exports.SETTINGS = {Gap = 1, Fresh = 0.25, Hold = 1}
local runs = {}
local reads = {}
--- By pid: when the gate last read the hero lethal.
local lethalAt = {}
function ____exports.ResetCache()
    for k in pairs(runs) do
        __TS__Delete(runs, k)
    end
    for k in pairs(reads) do
        __TS__Delete(reads, k)
    end
    for k in pairs(lethalAt) do
        __TS__Delete(lethalAt, k)
    end
end
local function readOf(bot, now)
    local pid = bot:GetPlayerID()
    local r = reads[pid]
    if r ~= nil and now - r.t >= 0 and now - r.t < ____exports.SETTINGS.Fresh then
        return r.d
    end
    local d = DangerRead.At(
        bot,
        bot:GetLocation()
    )
    reads[pid] = {t = now, d = d}
    if d.cls == "lethal" then
        lethalAt[pid] = now
    end
    return d
end
local function r1(v)
    return math.floor(v * 10 + 0.5) / 10
end
local function line(bot, br, bid, target, d, want, on, now)
    local tgt = target ~= nil and not target:IsNull() and target:IsHero() and target:GetPlayerID() or nil
    local ____Telemetry_Event_4 = Telemetry.Event
    local ____array_3 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"kind", "help_gate"},
        {"src", on and "own" or "shadow"},
        {"want", want and 1 or 0},
        {"go", on and want and 1 or 0}
    )
    local ____want_1
    if want then
        local ____on_0
        if on then
            ____on_0 = nil
        else
            ____on_0 = "off"
        end
        ____want_1 = ____on_0
    else
        ____want_1 = d.cls
    end
    __TS__SparseArrayPush(
        ____array_3,
        {"why", ____want_1},
        {"dcls", d.cls},
        {
            "slot",
            r1(now)
        },
        {
            "lane",
            bot:GetAssignedLane()
        },
        {
            "mode",
            HDebug.ModeName(bot:GetActiveMode())
        },
        {
            "hpp",
            math.floor(100 * bot:GetHealth() / bot:GetMaxHealth()) / 100
        },
        {"hbr", br},
        {
            "hbid",
            math.floor(bid * 100 + 0.5) / 100
        },
        {"htgt", tgt},
        {
            "dtot",
            math.floor(d.tot + 0.5)
        }
    )
    local ____temp_2
    if d.tttk == nil then
        ____temp_2 = nil
    else
        ____temp_2 = r1(d.tttk)
    end
    __TS__SparseArrayPush(____array_3, {"dttk", ____temp_2})
    ____Telemetry_Event_4(
        "choice",
        {__TS__SparseArraySpread(____array_3)}
    )
end
--- Asked by team roam's GetDesireHelper when branch `br` would bid `bid` on `target`; true lets the bid stand (always with the
-- switch off), false makes it stand down (the branch answers as if it had not fired).
function ____exports.Allow(bot, br, bid, target)
    local now = DotaTime()
    local d = readOf(bot, now)
    local last = lethalAt[bot:GetPlayerID()]
    local want = d.cls == "lethal" or last ~= nil and now - last >= 0 and now - last <= ____exports.SETTINGS.Hold
    local on = Ours.On("HelpGate")
    local key = (tostring(bot:GetPlayerID()) .. ":") .. br
    local run = runs[key]
    if run == nil or now - run.last > ____exports.SETTINGS.Gap or run.want ~= want then
        runs[key] = {last = now, want = want}
        line(
            bot,
            br,
            bid,
            target,
            d,
            want,
            on,
            now
        )
    else
        run.last = now
    end
    return not (on and want)
end
return ____exports
