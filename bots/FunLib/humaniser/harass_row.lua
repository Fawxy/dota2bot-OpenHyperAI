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

local function __TS__StringAccess(self, index)
    if index >= 0 and index < #self then
        return string.sub(self, index + 1, index + 1)
    end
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
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local HarassOffer = require(GetScriptDirectory().."/FunLib/humaniser/harass_offer")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local LeashShadow = require(GetScriptDirectory().."/FunLib/humaniser/leash_shadow")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
____exports.SETTINGS = {
    Free = HarassOffer.SETTINGS.Cooldown - 0.3,
    Reorder = 0.3,
    Flee = 300,
    Back = 100,
    BackFor = 1,
    Tolerance = 50,
    WalkSlack = 0.5,
    Rest = 0.5
}
--- The task's host: the decider's (farm).
local HOST = BotMode.Farm
local running = {}
local endedAt = {}
local pending = {}
function ____exports.ResetCache()
    for ____, t in ipairs({running, endedAt, pending}) do
        for k in pairs(t) do
            t[k] = nil
        end
    end
end
function ____exports.On(bot)
    return HarassOffer.RowOn() and HarassOffer.MayOffer(bot) and not Drill.Held(bot) and LaneConfig.InLaningPhase()
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
local function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
local function jobLine(bot, a, phase, why, extra)
    if extra == nil then
        extra = {}
    end
    local fields = {
        {
            "pid",
            bot:GetPlayerID()
        },
        {"job", "harass"},
        {"aid", a.aid},
        {"phase", phase},
        {"why", why},
        {"host", HOST},
        {
            "tgt",
            "hero:" .. tostring(a.plan.epid)
        }
    }
    for ____, f in ipairs(extra) do
        fields[#fields + 1] = f
    end
    Telemetry.Event("job", fields)
end
--- Their lane creeps naming the hero as their attack target now.
local function onMe(bot)
    local n = 0
    for ____, c in ipairs(bot:GetNearbyLaneCreeps(HarassOffer.SETTINGS.Radius, true) or ({})) do
        if c:IsAlive() and c:GetAttackTarget() == bot then
            n = n + 1
        end
    end
    return n
end
--- Diagnosis at the prime: the nearest fighting and idle creep of theirs to the hero (absent none).
local function nearAt(bot)
    local n = HarassOffer.NearestTo(bot)
    return {
        {
            "xcf",
            n.fight < math.huge and math.floor(n.fight) or nil
        },
        {
            "xci",
            n.idle < math.huge and math.floor(n.idle) or nil
        }
    }
end
--- The exit (Ours.HarassExit): at a swing in the hit phase, true when the leash's step-back condition holds for the binding enemy, so the
-- window ends and the hero is handed back (no order of ours). With the switch off the same moment writes one shadow line per attempt.
local function exitNow(bot, a)
    local on = Ours.On("HarassExit")
    if not on and (a.xshadow or not Telemetry.IsEnabled()) then
        return false
    end
    local brk = LeashShadow.Check(bot)
    if not brk.sbk then
        return false
    end
    if not on then
        a.xshadow = true
    end
    local detail = LeashShadow.Detail(bot, brk)
    if on then
        a.xdetail = detail
    end
    local ____Telemetry_Event_3 = Telemetry.Event
    local ____array_2 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"kind", "harass_exit"},
        {"aid", a.aid},
        {"go", on and 1 or 0},
        {"want", 1},
        {"why", on and "closing" or "off"},
        {"src", on and "own" or "shadow"},
        {"hep", a.plan.epid},
        {
            "hcl",
            math.floor(brk.cl + 0.5)
        },
        {
            "hecl",
            brk.ecl ~= nil and math.floor(brk.ecl + 0.5) or nil
        }
    )
    local ____opt_0 = brk.bind
    __TS__SparseArrayPush(
        ____array_2,
        {"hbd", ____opt_0 and ____opt_0.pid},
        {"hsw", a.attacks},
        unpack(detail)
    )
    ____Telemetry_Event_3(
        "choice",
        {__TS__SparseArraySpread(____array_2)}
    )
    return on
end
--- One step's reads in the hit and back phases: the attacks the hero began since the prime and the draw on it. True when the hit phase should end `closing`.
local function watch(bot, a)
    if HarassOffer.ExitReadOn() then
        LeashShadow.Check(bot)
    end
    local n = onMe(bot)
    if n > a.peak then
        a.peak = n
    end
    if n > 0 and a.drawAt == nil and a.primeAt ~= nil then
        a.drawAt = DotaTime() - a.primeAt
        a.drawPhase = a.phase
        a.drawOrders = a.orders
    end
    local ____this_5
    ____this_5 = bot
    local ____opt_4 = ____this_5.GetLastAttackTime
    local la = ____opt_4 and ____opt_4(____this_5)
    if la ~= nil and a.primeAt ~= nil and la >= a.primeAt and la ~= a.lastAttack then
        a.attacks = a.attacks + 1
        a.lastAttack = la
        HarassOffer.LeashLine(
            bot,
            a.plan.enemy,
            "swing",
            "act",
            a.aid
        )
        return a.phase == "hit" and exitNow(bot, a)
    end
    return false
end
--- The back walk's spot: `Back` outside the enemy's reach on us, on the line from it through the hero.
local function backSpot(bot, a)
    local e = a.plan.enemy
    if not HarassOffer.Seen(e) then
        return nil
    end
    local me = bot:GetLocation()
    local at = e:GetLocation()
    local d = dist(me, at)
    local want = a.plan.theirReach + ____exports.SETTINGS.Back
    if d >= want or d == 0 then
        return nil
    end
    return Vector(at.x + (me.x - at.x) / d * want, at.y + (me.y - at.y) / d * want, me.z)
end
local back = __TS__Generator(function(ctx, bot, a)
    a.phase = "back"
    local ____until = ctx.now() + ____exports.SETTINGS.BackFor
    while ctx.now() < ____until do
        if not bot:IsAlive() then
            return ctx.fail("dead")
        end
        watch(bot, a)
        local p = backSpot(bot, a)
        if p == nil then
            break
        end
        bot:Action_MoveToLocation(p)
        coroutine.yield()
    end
    return a.attacks > 0 and ctx.ok() or ctx.fail("missed", "noreach")
end)
--- The hit phase from the prime: attack orders inside the cooldown only, then the back walk.
local hit = __TS__Generator(function(ctx, bot, a)
    local e = a.plan.enemy
    local primeAt = a.primeAt
    local orderAt = primeAt
    local why
    while ctx.now() < primeAt + ____exports.SETTINGS.Free do
        if not bot:IsAlive() then
            return ctx.fail("dead")
        end
        if not HarassOffer.Seen(e) then
            why = "gone"
            break
        end
        if watch(bot, a) then
            a.ehp1 = e:GetHealth()
            return ctx.fail("cancelled", "closing")
        end
        a.ehp1 = e:GetHealth()
        if GetUnitToUnitDistance(bot, e) > a.plan.reach + ____exports.SETTINGS.Flee then
            why = "fled"
            break
        end
        local now = ctx.now()
        if bot:GetAttackTarget() ~= e and now - orderAt >= ____exports.SETTINGS.Reorder then
            bot:Action_AttackUnit(e, false)
            orderAt = now
            a.orders = a.orders + 1
        end
        coroutine.yield()
    end
    if why ~= nil and a.attacks == 0 then
        return ctx.fail("missed", why)
    end
    return __TS__DelegatedYield(back(ctx, bot, a))
end)
--- A fresh attempt: the soft walk to the spot, the go rule again, the prime (the commit point), the hits, the back walk.
local cycle = __TS__Generator(function(ctx, bot, a)
    local p = a.plan
    local me = bot:GetLocation()
    if dist(me, p.spot) > ____exports.SETTINGS.Tolerance then
        local r = __TS__DelegatedYield(ctx.walkTo(
            Vector(p.spot.x, p.spot.y, me.z),
            {tolerance = ____exports.SETTINGS.Tolerance, timeout = p.walk + ____exports.SETTINGS.WalkSlack}
        ))
        if not r.success then
            return r
        end
    end
    local fail = HarassOffer.Recheck(bot, p)
    if fail ~= nil then
        return ctx.fail("cancelled", fail)
    end
    if bot:NumQueuedActions() > 0 or bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then
        return ctx.fail("cancelled", "acting")
    end
    bot:Action_AttackUnit(p.enemy, false)
    a.primeAt = ctx.now()
    a.phase = "hit"
    a.orders = 1
    a.ehp0 = p.enemy:GetHealth()
    a.ehp1 = a.ehp0
    HarassOffer.LeashLine(
        bot,
        p.enemy,
        "harass",
        "act",
        a.aid
    )
    jobLine(
        bot,
        a,
        "order",
        "go",
        {
            {
                "ot",
                r1(a.primeAt - a.t0)
            },
            {
                "td",
                math.floor(GetUnitToUnitDistance(bot, p.enemy))
            },
            {
                "an",
                onMe(bot)
            },
            unpack(nearAt(bot))
        }
    )
    return __TS__DelegatedYield(hit(ctx, bot, a))
end)
local function finish(bot, res)
    local pid = bot:GetPlayerID()
    local a = running[pid]
    running[pid] = nil
    endedAt[pid] = DotaTime()
    if a == nil then
        return
    end
    local replaced = res.reason == "cancelled" and res.message == "replaced"
    local closed = res.reason == "cancelled" and res.message == "closing"
    local cut = replaced and "replaced" or (res.reason == "preempted" and (Decider.LetGo(bot) and "retreat" or HDebug.ModeName(bot:GetActiveMode())) or nil)
    jobLine(
        bot,
        a,
        "end",
        res.success and "ok" or (closed and "closing" or res.reason),
        {
            {"msg", res.message},
            {"cut", cut},
            {"xph", a.phase},
            {
                "ot",
                a.primeAt ~= nil and r1(a.primeAt - a.t0) or -1
            },
            {"xat", a.primeAt ~= nil and a.attacks or nil},
            {"xor", a.primeAt ~= nil and a.orders or nil},
            {
                "xdh",
                a.ehp0 ~= nil and a.ehp1 ~= nil and math.floor(a.ehp0 - a.ehp1) or nil
            },
            {"xag", a.primeAt ~= nil and a.peak or nil},
            {
                "xagt",
                a.drawAt ~= nil and math.floor(a.drawAt * 100 + 0.5) / 100 or nil
            },
            {"xagp", a.drawPhase},
            {"xago", a.drawOrders},
            {"hp0", a.hp0},
            {
                "hp1",
                math.floor(bot:GetHealth())
            },
            {
                "xsd",
                math.floor(dist(
                    bot:GetLocation(),
                    a.plan.spot
                ))
            },
            {
                "xmd",
                math.floor(dist(
                    bot:GetLocation(),
                    a.plan.from
                ))
            },
            {
                "xact",
                bot:GetCurrentActionType()
            },
            unpack(closed and a.xdetail ~= nil and a.xdetail or ({}))
        }
    )
end
--- The opportunity's line where the row acts: stage 1's facts at the begin (`src=own go=1`), the shadow's fields.
local function choiceLine(bot, a)
    local p = a.plan
    Telemetry.Event(
        "choice",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"kind", "harass"},
            {"aid", a.aid},
            {"go", 1},
            {"want", 1},
            {"src", "own"},
            {"lane", p.lane},
            {
                "slot",
                r1(p.t0)
            },
            {"hep", p.epid},
            {"hst", p.spot.step},
            {
                "walk",
                math.floor(p.walk * 100 + 0.5) / 100
            },
            {
                "hed",
                math.floor(p.spot.d + 0.5)
            },
            {
                "hrc",
                math.floor(p.reach + 0.5)
            },
            {
                "hre",
                math.floor(p.theirReach + 0.5)
            },
            {
                "hcf",
                p.near0.fight < math.huge and math.floor(p.near0.fight + 0.5) or nil
            },
            {
                "hci",
                p.near0.idle < math.huge and math.floor(p.near0.idle + 0.5) or nil
            },
            {"hlu", p.lure and 1 or 0},
            {
                "hdue",
                p.due ~= nil and r1(p.due) or nil
            },
            {"mode", p.mode},
            {
                "hhp",
                math.floor(p.hp * 100 + 0.5) / 100
            },
            {
                "htw",
                p.tw ~= nil and math.floor(p.tw + 0.5) or nil
            },
            {"hdl", p.danger}
        }
    )
end
local function target(p)
    return "hero:" .. tostring(p.epid)
end
--- The row's `wants`: an offer while an attempt runs, or when a fresh read passes the go rule's first bound now.
local function rowWants(bot, _reads)
    local pid = bot:GetPlayerID()
    pending[pid] = nil
    if not ____exports.On(bot) then
        return nil
    end
    Tasks.Tick(bot)
    local a = running[pid]
    if a ~= nil then
        return {tgt = target(a.plan)}
    end
    if Tasks.Jobs() == nil or not bot:IsAlive() then
        return nil
    end
    local ended = endedAt[pid]
    if ended ~= nil and DotaTime() - ended < ____exports.SETTINGS.Rest then
        return nil
    end
    local p = HarassOffer.ReadNow(bot)
    if p == nil then
        return nil
    end
    HarassOffer.OpenWindow(bot, p, "own")
    if HarassOffer.Refuse(bot, p, "own") then
        return nil
    end
    pending[pid] = p
    local loc = bot:GetLocation()
    return {
        tgt = target(p),
        at = Vector(p.spot.x, p.spot.y, loc.z),
        secs = p.walk + ____exports.SETTINGS.Free + ____exports.SETTINGS.BackFor
    }
end
--- The row's `begin`: starts the attempt `rowWants` decided.
local function rowBegin(bot)
    local pid = bot:GetPlayerID()
    local p = pending[pid]
    pending[pid] = nil
    if p == nil then
        return false
    end
    local a = {
        aid = 0,
        t0 = DotaTime(),
        plan = p,
        phase = "walk",
        attacks = 0,
        peak = 0,
        hp0 = math.floor(bot:GetHealth()),
        orders = 0
    }
    local opts = {
        name = "harass",
        host = HOST,
        preemptAfter = 1,
        stallAfter = 4,
        onEnd = function(r) return finish(bot, r) end
    }
    local ok = Tasks.Start(
        bot,
        opts,
        function(ctx) return cycle(ctx, bot, a) end
    )
    if not ok then
        return false
    end
    a.aid = Telemetry.NextAid(pid)
    running[pid] = a
    choiceLine(bot, a)
    HarassOffer.LeashLine(
        bot,
        p.enemy,
        "harass",
        "offer",
        a.aid,
        p.spot
    )
    jobLine(
        bot,
        a,
        "start",
        "go",
        {{
            "gw",
            r1(p.walk)
        }}
    )
    return true
end
--- The row's verb: one frame of the attempt; true once it has ended.
local function rowStep(bot)
    Tasks.Step(bot, HOST)
    return running[bot:GetPlayerID()] == nil
end
--- Soft while walking to the spot and back out; hard from the prime to the end of the hit phase (the commit point).
local function rowSoft(bot)
    local ____opt_6 = running[bot:GetPlayerID()]
    return (____opt_6 and ____opt_6.phase) ~= "hit"
end
--- The decider's row (registered in index.ts, below the creep row, so the decider imports no row).
____exports.ROW = {
    name = "harass",
    wants = rowWants,
    begin = rowBegin,
    step = rowStep,
    soft = rowSoft
}
return ____exports
