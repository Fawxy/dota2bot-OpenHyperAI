--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local UnitType = ____dota.UnitType
local AbilityClasses = require(GetScriptDirectory().."/FunLib/humaniser/ability_classes")
local EnemyReach = require(GetScriptDirectory().."/FunLib/humaniser/enemy_reach")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local HeroHit = require(GetScriptDirectory().."/FunLib/humaniser/hero_hit")
____exports.SETTINGS = {
    Gap = 1,
    CastWindow = 1,
    AllyRange = 1500,
    AllyHit = 3,
    HitWindow = 2,
    ThreatScan = 3000,
    Walk = 2,
    SlarkLevel = 6
}
--- AbilityClasses' key spells that do not stop a channel: silences and spell immunity. Its escapes are left out too; every
-- other key spell stuns, roots, hexes, sleeps, fears, taunts, cyclones, banishes or knocks back, and each cancels a teleport.
local NOT_INTERRUPT = {
    death_prophet_silence = true,
    juggernaut_blade_fury = true,
    life_stealer_rage = true,
    night_stalker_crippling_fear = true,
    riki_smoke_screen = true,
    silencer_global_silence = true,
    silencer_last_word = true,
    skywrath_mage_ancient_seal = true
}
--- Items whose active cancels a teleport cast on the hero: hex, cyclone, the bash, the roots.
local INTERRUPT_ITEMS = {
    item_sheepstick = true,
    item_cyclone = true,
    item_wind_waker = true,
    item_abyssal_blade = true,
    item_rod_of_atos = true,
    item_gungir = true
}
function ____exports.Interrupts(name)
    return AbilityClasses.Classify(name, false) == "key" and not AbilityClasses.IsEscape(name) and NOT_INTERRUPT[name] ~= true
end
--- The first visible enemy hero whose ready interrupt reaches `bot` (`threat`), and the ready interrupt items seen (`items`).
local function interruptRead(bot)
    local items = {}
    local threat
    local seen = 0
    local ____this_1
    ____this_1 = bot
    local ____opt_0 = ____this_1.GetBoundingRadius
    local hull = ____opt_0 and ____opt_0(____this_1) or 0
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue4
            repeat
                if e:IsNull() or not e:IsAlive() or e:IsIllusion() then
                    __continue4 = true
                    break
                end
                local d = GetUnitToUnitDistance(bot, e)
                if d > ____exports.SETTINGS.ThreatScan then
                    __continue4 = true
                    break
                end
                seen = seen + 1
                local pid = e:GetPlayerID()
                local ____this_3
                ____this_3 = e
                local ____opt_2 = ____this_3.GetBoundingRadius
                local pad = hull + (____opt_2 and ____opt_2(____this_3) or 0) + math.max(
                    0,
                    e:GetCurrentMovementSpeed()
                ) * ____exports.SETTINGS.Walk
                local ready = EnemyReach.Ready(e)
                local ____array_4 = __TS__SparseArrayNew(unpack(ready.spells))
                __TS__SparseArrayPush(
                    ____array_4,
                    unpack(ready.disables)
                )
                for ____, s in ipairs({__TS__SparseArraySpread(____array_4)}) do
                    do
                        local __continue7
                        repeat
                            if threat ~= nil or not ____exports.Interrupts(s.name) then
                                __continue7 = true
                                break
                            end
                            local reach = EnemyReach.SpellReach(s) + pad
                            if d <= reach then
                                threat = {pid = pid, name = s.name, d = d, reach = reach}
                            end
                            __continue7 = true
                        until true
                        if not __continue7 then
                            break
                        end
                    end
                end
                do
                    local slot = 0
                    while slot <= 5 do
                        do
                            local __continue11
                            repeat
                                local it = e:GetItemInSlot(slot)
                                if it == nil or it == nil or INTERRUPT_ITEMS[it:GetName()] ~= true or not it:IsFullyCastable() then
                                    __continue11 = true
                                    break
                                end
                                items[#items + 1] = (it:GetName() .. "@") .. tostring(pid)
                                local r = it:GetSpecialValueInt("radius")
                                local reach = it:GetCastRange() + (type(r) == "number" and r > 0 and r or 0) + pad
                                if threat == nil and d <= reach then
                                    threat = {
                                        pid = pid,
                                        name = it:GetName(),
                                        d = d,
                                        reach = reach
                                    }
                                end
                                __continue11 = true
                            until true
                            if not __continue11 then
                                break
                            end
                        end
                        slot = slot + 1
                    end
                end
                __continue4 = true
            until true
            if not __continue4 then
                break
            end
        end
    end
    return {threat = threat, items = items, seen = seen}
end
local grabs = {}
local runs = {}
local refusedCreep = {}
function ____exports.ResetCache()
    for k in pairs(grabs) do
        __TS__Delete(grabs, k)
    end
    for k in pairs(runs) do
        __TS__Delete(runs, k)
    end
    for k in pairs(refusedCreep) do
        __TS__Delete(refusedCreep, k)
    end
end
local function hpPct(bot)
    return math.floor(100 * bot:GetHealth() / bot:GetMaxHealth())
end
--- True at a run's first ask.
local function startsRun(pid, kind)
    local key = (tostring(pid) .. ":") .. kind
    local now = DotaTime()
    local last = runs[key]
    runs[key] = now
    return last == nil or now - last > ____exports.SETTINGS.Gap
end
local function line(bot, kind, on, why, th, ne, ap)
    Telemetry.Event(
        "sanity",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"kind", kind},
            {"on", on and 1 or 0},
            {"why", why},
            {
                "hp",
                hpPct(bot)
            },
            {"th", th},
            {"ne", ne},
            {"ap", ap}
        }
    )
end
--- Team roam's GetDesireHelper, at each answer: whether it was the last-hit grab.
function ____exports.NoteGrab(bot, grab)
    local pid = bot:GetPlayerID()
    local g = grabs[pid]
    if g == nil then
        grabs[pid] = {on = grab, asked = -90}
    else
        g.on = grab
    end
end
--- `J.IsGoingOnSomeone` for a hero in team roam: false during the grab with the switch on.
function ____exports.Engaged(bot)
    local g = grabs[bot:GetPlayerID()]
    if g == nil or not g.on then
        return true
    end
    g.asked = DotaTime()
    local on = Ours.On("RoamGrab")
    if startsRun(
        bot:GetPlayerID(),
        "grab_cast"
    ) then
        local t = bot:GetTarget()
        line(
            bot,
            "grab_cast",
            on,
            "grab",
            t ~= nil and t ~= nil and not t:IsNull() and t:IsHero() and 1 or 0
        )
    end
    return not on
end
--- 1 when a cast at `at` followed an `IsGoingOnSomeone` answered under the grab (ev=cast `trg`).
function ____exports.GrabCast(pid, at)
    local g = grabs[pid]
    if g == nil then
        return nil
    end
    return at - g.asked >= 0 and at - g.asked <= ____exports.SETTINGS.CastWindow and 1 or nil
end
--- Team roam's Think, before it attacks `creep`: false for a creep the latest desire call did not pick, switch on.
function ____exports.GrabCreep(bot, creep)
    local pid = bot:GetPlayerID()
    local ____opt_5 = grabs[pid]
    if (____opt_5 and ____opt_5.on) == true then
        return true
    end
    local on = Ours.On("RoamGrab")
    if refusedCreep[pid] ~= creep then
        refusedCreep[pid] = creep
        line(bot, "grab_creep", on, "stale")
    end
    return not on
end
--- The pid of a human ally hero fighting nearby, if any. A human is a player `IsPlayerBot` says is not a bot, as
-- `LaneConfig.IsAllyOfHuman` reads it: in a bots-only smoke game (sanity2_smoke2, 11:08) a unit near Sniper answered
-- `IsBot()` false.
local function humanFighting(bot)
    for ____, a in ipairs(bot:GetNearbyHeroes(____exports.SETTINGS.AllyRange, false, BotMode.None) or ({})) do
        do
            local __continue37
            repeat
                if a:IsNull() or not a:IsAlive() or a:IsIllusion() then
                    __continue37 = true
                    break
                end
                local pid = a:GetPlayerID()
                if pid == bot:GetPlayerID() or pid < 0 or IsPlayerBot(pid) then
                    __continue37 = true
                    break
                end
                local t = a:GetAttackTarget()
                if t ~= nil and t ~= nil and not t:IsNull() and t:IsHero() and t:GetTeam() ~= bot:GetTeam() or HeroHit.Recent(a, ____exports.SETTINGS.AllyHit) then
                    return pid
                end
                __continue37 = true
            until true
            if not __continue37 then
                break
            end
        end
    end
    return nil
end
--- Asked last in case 2 of the escape teleport (every other condition passed): true holds it, switch on.
function ____exports.HoldsCase2(bot)
    local name = bot:GetUnitName()
    local exempt = name == "npc_dota_hero_huskar" or name == "npc_dota_hero_slark" and bot:GetLevel() >= ____exports.SETTINGS.SlarkLevel
    local ____exempt_7
    if exempt then
        ____exempt_7 = nil
    else
        ____exempt_7 = humanFighting(bot)
    end
    local human = ____exempt_7
    if not exempt and human == nil then
        return false
    end
    local kind = exempt and "tp_exempt" or "tp_ally"
    local on = Ours.On("EscapeTp")
    if startsRun(
        bot:GetPlayerID(),
        kind
    ) then
        line(
            bot,
            kind,
            on,
            exempt and name or "human",
            nil,
            nil,
            human
        )
    end
    return on
end
--- OHA's teleport motive, as a log word (its own strings are Chinese).
local function motiveWord(m)
    if m == nil then
        return "none"
    end
    if __TS__StringIncludes(m, "撤退") then
        return "escape" .. string.sub(m, -1)
    end
    if __TS__StringIncludes(m, "守塔") then
        return "defend"
    end
    if __TS__StringIncludes(m, "遗迹") then
        return "ancient"
    end
    if __TS__StringIncludes(m, "支援") then
        return "help"
    end
    if __TS__StringIncludes(m, "回复状态") then
        return "heal"
    end
    return "other"
end
local function tpLine(bot, kind, on, motive, hit, r)
    local t = r.threat
    Telemetry.Event(
        "sanity",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"kind", kind},
            {"on", on and 1 or 0},
            {
                "why",
                motiveWord(motive)
            },
            {
                "hp",
                hpPct(bot)
            },
            {"th", hit},
            {"ne", r.seen},
            {"thr", t and t.name},
            {"tpid", t and t.pid},
            {
                "td",
                t ~= nil and math.floor(t.d) or nil
            },
            {
                "tr",
                t ~= nil and math.floor(t.reach) or nil
            },
            {
                "its",
                #r.items > 0 and table.concat(r.items, ",") or nil
            }
        }
    )
end
--- After OHA chose to teleport: true refuses it while the hero has just been hit by a hero and an enemy hero can reach it with
-- a ready interrupt, switch on. A teleport let through writes `kind=tp_go` once per run, so an `ev=tp` with no `tp_go`
-- before it was cast by Valve's C++, not OHA's Lua; one let through after a hit with no interrupt in reach also `kind=tp_free`.
function ____exports.HoldsChannel(bot, motive)
    local pid = bot:GetPlayerID()
    local on = Ours.On("EscapeTp")
    local hit = HeroHit.By(bot, ____exports.SETTINGS.HitWindow)
    if hit == 0 then
        if startsRun(pid, "tp_go") then
            line(
                bot,
                "tp_go",
                on,
                motiveWord(motive),
                hit
            )
        end
        return false
    end
    local r = interruptRead(bot)
    if r.threat == nil then
        if startsRun(pid, "tp_free") then
            tpLine(
                bot,
                "tp_free",
                on,
                motive,
                hit,
                r
            )
        end
        if startsRun(pid, "tp_go") then
            line(
                bot,
                "tp_go",
                on,
                motiveWord(motive),
                hit,
                r.seen
            )
        end
        return false
    end
    if startsRun(pid, "tp_hit") then
        tpLine(
            bot,
            "tp_hit",
            on,
            motive,
            hit,
            r
        )
    end
    return on
end
return ____exports
