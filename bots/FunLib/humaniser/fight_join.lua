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
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local UnitType = ____dota.UnitType
local DangerRead = require(GetScriptDirectory().."/FunLib/humaniser/danger_read")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local HeroHit = require(GetScriptDirectory().."/FunLib/humaniser/hero_hit")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local ____human_on = require(GetScriptDirectory().."/FunLib/humaniser/human_on")
local IsHuman = ____human_on.IsHuman
local IsHumanPid = ____human_on.IsHumanPid
____exports.SETTINGS = {
    Reach = 2000,
    Pair = 1600,
    Arrive = 3,
    Span = 1.5,
    Window = 3,
    Recent = 1,
    MinHp = 0.4,
    Desire = 0.85,
    PingEvery = 15,
    Gap = 3,
    ShadowEvery = 0.3
}
local teams = {}
local slots = {}
local holds = {}
local pinged = {}
local shadowAt = {}
function ____exports.ResetCache()
    for k in pairs(teams) do
        __TS__Delete(teams, k)
    end
    for k in pairs(slots) do
        __TS__Delete(slots, k)
    end
    for k in pairs(holds) do
        __TS__Delete(holds, k)
    end
    for k in pairs(pinged) do
        __TS__Delete(pinged, k)
    end
    for k in pairs(shadowAt) do
        __TS__Delete(shadowAt, k)
    end
end
local function sane(u)
    return u ~= nil and u ~= nil and not u:IsNull() and u:IsAlive()
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
--- Whether A and E are trading now, as the signals that hold (undefined for none): `a` A targets E, `e` E targets A, `h` A was
-- damaged by E within `Recent`, `p` E was damaged by A's player. The damage flags count spells, so a human who opens with a spell
-- is seen; `p` reads an enemy handle, and the join line's `jvia` shows it live.
function ____exports.Via(a, e)
    local v = (((a:GetAttackTarget() == e and "a" or "") .. (e:GetAttackTarget() == a and "e" or "")) .. (a:WasRecentlyDamagedByHero(e, ____exports.SETTINGS.Recent) and "h" or "")) .. (e:WasRecentlyDamagedByPlayer(
        a:GetPlayerID(),
        ____exports.SETTINGS.Recent
    ) and "p" or "")
    local ____temp_0
    if v == "" then
        ____temp_0 = nil
    else
        ____temp_0 = v
    end
    return ____temp_0
end
--- The team's exchanges, read once a frame (one VM per team) and kept for `Window` seconds.
local function exchangeOf(team, now)
    local x = teams[team]
    if x == nil then
        x = {obs = {}, at = -1}
        teams[team] = x
    end
    if x.at == now then
        return x
    end
    x.at = now
    for epid, list in pairs(x.obs) do
        local kept = {}
        for ____, o in ipairs(list) do
            if o.t >= now - ____exports.SETTINGS.Window then
                kept[#kept + 1] = o
            end
        end
        x.obs[epid] = #kept > 0 and kept or nil
    end
    local enemies = GetUnitList(UnitType.EnemyHeroes) or ({})
    do
        local i = 1
        while i <= 5 do
            do
                local __continue23
                repeat
                    local a = GetTeamMember(i)
                    if not sane(a) then
                        __continue23 = true
                        break
                    end
                    local at = a:GetLocation()
                    for ____, e in ipairs(enemies) do
                        do
                            local __continue25
                            repeat
                                if not sane(e) or e:IsIllusion() or dist(
                                    at,
                                    e:GetLocation()
                                ) > ____exports.SETTINGS.Pair then
                                    __continue25 = true
                                    break
                                end
                                local via = ____exports.Via(a, e)
                                if via == nil then
                                    __continue25 = true
                                    break
                                end
                                local epid = e:GetPlayerID()
                                local list = x.obs[epid] or ({})
                                x.obs[epid] = list
                                list[#list + 1] = {
                                    t = now,
                                    pid = a:GetPlayerID(),
                                    via = via
                                }
                                __continue25 = true
                            until true
                            if not __continue25 then
                                break
                            end
                        end
                    end
                    __continue23 = true
                until true
                if not __continue23 then
                    break
                end
            end
            i = i + 1
        end
    end
    return x
end
--- How long heroes of ours other than `except` have been seen trading with `epid` within the last `Window`: the first sighting to
-- the last, 0 for one frame, undefined for none.
function ____exports.TradeSpan(x, epid, except)
    local first
    local last
    for ____, o in ipairs(x.obs[epid] or ({})) do
        do
            local __continue30
            repeat
                if o.pid == except then
                    __continue30 = true
                    break
                end
                if first == nil or o.t < first then
                    first = o.t
                end
                if last == nil or o.t > last then
                    last = o.t
                end
                __continue30 = true
            until true
            if not __continue30 then
                break
            end
        end
    end
    local ____temp_1
    if first == nil or last == nil then
        ____temp_1 = nil
    else
        ____temp_1 = last - first
    end
    return ____temp_1
end
local VIA_ORDER = {"a", "e", "h", "p"}
--- The ally of `pid` seen trading with `epid` most recently (a human first), and every signal seen for that pair in the window.
local function allyOf(x, epid, pid)
    local human
    local best
    local list = x.obs[epid] or ({})
    for ____, o in ipairs(list) do
        do
            local __continue36
            repeat
                if o.pid == pid then
                    __continue36 = true
                    break
                end
                if IsHumanPid(o.pid) and (human == nil or o.t > human.t) then
                    human = o
                end
                if best == nil or o.t > best.t then
                    best = o
                end
                __continue36 = true
            until true
            if not __continue36 then
                break
            end
        end
    end
    local ____opt_2 = human or best
    local who = ____opt_2 and ____opt_2.pid
    if who == nil then
        return nil
    end
    local seen = {}
    for ____, o in ipairs(list) do
        if o.pid == who then
            for ____, c in ipairs(VIA_ORDER) do
                if (string.find(o.via, c, 1, true)) ~= nil then
                    seen[c] = true
                end
            end
        end
    end
    local via = ""
    for ____, c in ipairs(VIA_ORDER) do
        if seen[c] then
            via = via .. c
        end
    end
    return {pid = who, via = via}
end
--- Where B would stand to hit E: E's place, stepped back towards B by B's attack range.
local function spotOf(bot, e)
    local b = bot:GetLocation()
    local p = e:GetLocation()
    local d = dist(b, p)
    local r = math.min(
        d,
        bot:GetAttackRange()
    )
    if d < 1 then
        return p
    end
    return Vector(p.x + (b.x - p.x) * r / d, p.y + (b.y - p.y) * r / d, p.z)
end
local function arrival(bot, e)
    local gap = dist(
        bot:GetLocation(),
        e:GetLocation()
    ) - bot:GetAttackRange() - bot:GetBoundingRadius() - e:GetBoundingRadius()
    return math.max(0, gap) / math.max(
        100,
        bot:GetCurrentMovementSpeed()
    )
end
--- The checks on B, in the funnel's order; the same for a start and for keeping a join.
local function checks(bot, e, holding)
    if not holding and bot:GetActiveMode() == BotMode.Attack and bot:GetAttackTarget() == e then
        return "stock"
    end
    if bot:GetHealth() < ____exports.SETTINGS.MinHp * bot:GetMaxHealth() then
        return "hp"
    end
    if bot:GetActiveMode() == BotMode.Retreat then
        return "retreat"
    end
    if bot:IsChanneling() then
        return "busy"
    end
    if not holding and HeroHit.By(bot, 1) > 0 and not bot:WasRecentlyDamagedByHero(e, 1) then
        return "hit"
    end
    if Drill.Held(bot) or Drill.InLaneDenies(bot, "attack") or Drill.RigDesire(bot, "attack") == 0 then
        return "drill"
    end
    if DangerRead.At(
        bot,
        bot:GetLocation()
    ).cls == "lethal" then
        return "lethal"
    end
    local there = DangerRead.At(
        bot,
        spotOf(bot, e)
    )
    if there.etw > 0 then
        return "tower"
    end
    if there.cls == "lethal" then
        return "lethal_there"
    end
    return "go"
end
--- The enemy heroes B could join on now (the situation, before B's own checks), nearest first.
local function situations(bot, now)
    local x = exchangeOf(
        bot:GetTeam(),
        now
    )
    local pid = bot:GetPlayerID()
    local out = {}
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue65
            repeat
                if not sane(e) or e:IsIllusion() or not e:CanBeSeen() then
                    __continue65 = true
                    break
                end
                local d = GetUnitToUnitDistance(bot, e)
                if d > ____exports.SETTINGS.Reach then
                    __continue65 = true
                    break
                end
                local epid = e:GetPlayerID()
                local ex = ____exports.TradeSpan(x, epid, pid)
                if ex == nil or ex < ____exports.SETTINGS.Span then
                    __continue65 = true
                    break
                end
                local arr = arrival(bot, e)
                if arr > ____exports.SETTINGS.Arrive then
                    __continue65 = true
                    break
                end
                local ally = allyOf(x, epid, pid)
                if ally == nil then
                    __continue65 = true
                    break
                end
                out[#out + 1] = {
                    e = e,
                    ally = ally.pid,
                    via = ally.via,
                    ex = ex,
                    d = d,
                    arr = arr
                }
                __continue65 = true
            until true
            if not __continue65 then
                break
            end
        end
    end
    __TS__ArraySort(
        out,
        function(____, a, b) return a.d - b.d end
    )
    return out
end
local function humanOnTeam()
    do
        local i = 1
        while i <= 5 do
            local m = GetTeamMember(i)
            if m ~= nil and m ~= nil and not m:IsNull() and IsHuman(m) then
                return true
            end
            i = i + 1
        end
    end
    return false
end
local function r1(v)
    return math.floor(v * 10 + 0.5) / 10
end
local function line(bot, s, why, on, slot, aid, ping)
    local ____Telemetry_Event_7 = Telemetry.Event
    local ____array_6 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"aid", aid},
        {"kind", "join"},
        {"src", on and "own" or "shadow"},
        {"want", why == "go" and 1 or 0},
        {"go", on and why == "go" and 1 or 0}
    )
    local ____temp_5
    if why == "go" then
        local ____on_4
        if on then
            ____on_4 = nil
        else
            ____on_4 = "off"
        end
        ____temp_5 = ____on_4
    else
        ____temp_5 = why
    end
    __TS__SparseArrayPush(
        ____array_6,
        {"why", ____temp_5},
        {
            "slot",
            r1(slot.t0)
        },
        {
            "lane",
            bot:GetAssignedLane()
        },
        {
            "jt",
            s.e:GetPlayerID()
        },
        {"ja", s.ally},
        {
            "jh",
            IsHumanPid(s.ally) and 1 or 0
        },
        {
            "jd",
            math.floor(s.d)
        },
        {
            "jar",
            r1(s.arr)
        },
        {
            "jex",
            r1(s.ex)
        },
        {"jvia", s.via},
        {
            "hpp",
            math.floor(100 * bot:GetHealth() / bot:GetMaxHealth()) / 100
        },
        {
            "mode",
            HDebug.ModeName(bot:GetActiveMode())
        },
        {"png", ping == true and 1 or nil}
    )
    ____Telemetry_Event_7(
        "choice",
        {__TS__SparseArraySpread(____array_6)}
    )
end
--- Opens or refreshes (B, E)'s slot and writes its line when it opens, or when its answer first turns to go.
local function note(bot, s, why, on, now, aid, ping)
    local pid = bot:GetPlayerID()
    local mine = slots[pid] or ({})
    slots[pid] = mine
    local epid = s.e:GetPlayerID()
    local slot = mine[epid]
    if slot ~= nil and now - slot.last > ____exports.SETTINGS.Gap then
        slot = nil
    end
    if slot == nil then
        slot = {t0 = now, last = now, went = why == "go"}
        mine[epid] = slot
        line(
            bot,
            s,
            why,
            on,
            slot,
            aid,
            ping
        )
        return
    end
    slot.last = now
    if why == "go" and not slot.went then
        slot.went = true
        line(
            bot,
            s,
            why,
            on,
            slot,
            aid,
            ping
        )
    end
end
local function finish(bot, h, why, now)
    holds[bot:GetPlayerID()] = nil
    Telemetry.Event(
        "join",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"aid", h.aid},
            {"tgt", h.epid},
            {
                "secs",
                r1(now - h.t0)
            },
            {"hit", h.hit and 1 or 0},
            {"why", why}
        }
    )
end
--- Whether the join still stands, and why not.
local function keep(bot, h, now)
    local e = h.e
    if not sane(e) or not e:CanBeSeen() then
        return "gone"
    end
    if GetUnitToUnitDistance(bot, e) > ____exports.SETTINGS.Reach then
        return "far"
    end
    local x = exchangeOf(
        bot:GetTeam(),
        now
    )
    if ____exports.TradeSpan(x, h.epid) == nil then
        return "over"
    end
    local why = checks(bot, e, true)
    local ____temp_8
    if why == "go" then
        ____temp_8 = nil
    else
        ____temp_8 = why
    end
    return ____temp_8
end
--- Asked by mode_attack_generic's GetDesire, switch on, at every mode choice (0.2 to 0.4 s). The join's desire while B joins, else
-- undefined: the file then returns Valve's (or the override hero's) answer and hands its Think back at the same call.
function ____exports.Desire(bot)
    if not Ours.On("FightJoin") or not bot:IsBot() or not sane(bot) then
        return nil
    end
    local now = DotaTime()
    local pid = bot:GetPlayerID()
    local h = holds[pid]
    if h ~= nil then
        local ____opt_9 = slots[pid]
        local held = ____opt_9 and ____opt_9[h.epid]
        if held ~= nil then
            held.last = now
        end
        if not h.hit and bot:GetAttackTarget() == h.e and bot:GetLastAttackTime() > h.lat then
            h.hit = true
        end
        if now - h.t0 > 0.5 and bot:GetActiveMode() ~= BotMode.Attack then
            finish(bot, h, "lost", now)
            return nil
        end
        local ____end = keep(bot, h, now)
        if ____end == nil then
            return ____exports.SETTINGS.Desire
        end
        finish(bot, h, ____end, now)
        return nil
    end
    for ____, s in ipairs(situations(bot, now)) do
        do
            local __continue94
            repeat
                local ____opt_11 = slots[pid]
                local open = ____opt_11 and ____opt_11[s.e:GetPlayerID()]
                if open ~= nil and open.went and now - open.last <= ____exports.SETTINGS.Gap then
                    open.last = now
                    __continue94 = true
                    break
                end
                local why = checks(bot, s.e, false)
                if why ~= "go" then
                    note(
                        bot,
                        s,
                        why,
                        true,
                        now
                    )
                    __continue94 = true
                    break
                end
                local aid = Telemetry.NextAid(pid)
                local key = (tostring(bot:GetTeam()) .. ":") .. tostring(s.e:GetPlayerID())
                local last = pinged[key]
                local ping = false
                if humanOnTeam() and (last == nil or now - last >= ____exports.SETTINGS.PingEvery) then
                    local at = s.e:GetLocation()
                    bot:ActionImmediate_Ping(at.x, at.y, true)
                    pinged[key] = now
                    ping = true
                end
                note(
                    bot,
                    s,
                    why,
                    true,
                    now,
                    aid,
                    ping
                )
                holds[pid] = {
                    e = s.e,
                    epid = s.e:GetPlayerID(),
                    aid = aid,
                    t0 = now,
                    hit = false,
                    lat = bot:GetLastAttackTime()
                }
                return ____exports.SETTINGS.Desire
            until true
            if not __continue94 then
                break
            end
        end
    end
    return nil
end
--- Read once at load by mode_attack_generic: off, the file defines nothing of ours and Valve's attack mode is untouched.
function ____exports.Enabled()
    return Ours.On("FightJoin")
end
--- Whether B is joining now (the file's Think is this module's).
function ____exports.Joining(bot)
    return holds[bot:GetPlayerID()] ~= nil
end
--- The join's Think: aim Valve's target at E for OHA's spells (`J.GetProperTarget`) and attack it, never over a cast or a channel.
function ____exports.Think(bot)
    local h = holds[bot:GetPlayerID()]
    if h == nil or not sane(h.e) or not h.e:CanBeSeen() then
        return
    end
    bot:SetTarget(h.e)
    if bot:IsChanneling() or bot:IsCastingAbility() or bot:IsUsingAbility() then
        return
    end
    if bot:GetAttackTarget() == h.e then
        return
    end
    bot:Action_AttackUnit(h.e, false)
end
--- The hand-back: Valve's attack keeps no target of ours (its OnEnd clears it only when the mode changes).
function ____exports.Release(bot)
    bot:SetTarget(nil)
end
--- Switch off: the same situations and checks, logged as `src=shadow`, every bot hero, ordered nothing. Telemetry on only.
function ____exports.Shadow(bot)
    if not Telemetry.IsEnabled() or Ours.On("FightJoin") or not bot:IsBot() or not sane(bot) or bot:IsIllusion() then
        return
    end
    local now = DotaTime()
    if now < 0 then
        return
    end
    local pid = bot:GetPlayerID()
    local last = shadowAt[pid]
    if last ~= nil and now - last < ____exports.SETTINGS.ShadowEvery then
        return
    end
    shadowAt[pid] = now
    for ____, s in ipairs(situations(bot, now)) do
        note(
            bot,
            s,
            checks(bot, s.e, false),
            false,
            now
        )
    end
end
return ____exports
