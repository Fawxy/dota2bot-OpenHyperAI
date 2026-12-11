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
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
____exports.SETTINGS = {Gap = 2, MinHp = 0.4}
local runs = {}
function ____exports.ResetCache()
    for k in pairs(runs) do
        __TS__Delete(runs, k)
    end
end
local function hpPct(bot)
    return math.floor(100 * bot:GetHealth() / bot:GetMaxHealth())
end
local function close(pid, at, why)
    local r = runs[pid]
    if r == nil then
        return
    end
    runs[pid] = nil
    if r.guarded then
        r.gs = r.gs + (at - r.last)
    end
    Telemetry.Event(
        "clamp",
        {
            {"pid", pid},
            {
                "on",
                Ours.On("RetreatClamp") and 1 or 0
            },
            {
                "secs",
                math.floor((at - r.start) * 10) / 10
            },
            {
                "min",
                math.floor(r.min * 100) / 100
            },
            {"hp", r.hp},
            {"hpl", r.hpl},
            {"ret", r.ret and 1 or 0},
            {"gn", r.gn},
            {
                "gs",
                math.floor(r.gs * 10) / 10
            },
            {"why", why}
        }
    )
end
--- Asked with every answer of OHA's retreat GetDesire (only its formula goes below 0); returns the desire to use.
function ____exports.Apply(bot, desire)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local open = runs[pid]
    if open ~= nil and now - open.last > ____exports.SETTINGS.Gap then
        close(pid, open.last, "gap")
    end
    local r = runs[pid]
    if desire < 0 then
        local hp = hpPct(bot)
        local guarded = bot:GetHealth() < ____exports.SETTINGS.MinHp * bot:GetMaxHealth()
        if r == nil then
            runs[pid] = {
                start = now,
                last = now,
                min = desire,
                hp = hp,
                hpl = hp,
                ret = false,
                gs = 0,
                gn = guarded and 1 or 0,
                guarded = guarded
            }
        else
            if r.guarded then
                r.gs = r.gs + (now - r.last)
            end
            r.last = now
            r.min = math.min(r.min, desire)
            r.hpl = math.min(r.hpl, hp)
            r.ret = r.ret or bot:GetActiveMode() == BotMode.Retreat
            if guarded then
                r.gn = r.gn + 1
            end
            r.guarded = guarded
        end
        return Ours.On("RetreatClamp") and not guarded and 0 or desire
    end
    if r ~= nil then
        close(pid, now, "rose")
    end
    return desire
end
return ____exports
