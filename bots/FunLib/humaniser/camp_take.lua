--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
-- End of Lua Library inline imports
local ____exports = {}
local memoOf, r1, r2, hpShare, slotOf, missedIn, planFor, read, hpGoldOf, bestPair, countsOf, lineOf, pairSays, waveReturn, chainOn, contTick, contWants, NAME, START_MODES, WAVE_GOLD, WAITS, REACHED, CONTACT, lanes, memos, CONTINUES
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
local CampPrice = require(GetScriptDirectory().."/FunLib/humaniser/camp_price")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local ____creep_gold = require(GetScriptDirectory().."/FunLib/humaniser/creep_gold")
local CreepGold = ____creep_gold.CreepGold
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local GameRules = require(GetScriptDirectory().."/FunLib/humaniser/game_rules")
local LanePush = require(GetScriptDirectory().."/FunLib/humaniser/lane_push")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local ____neutral_gold = require(GetScriptDirectory().."/FunLib/humaniser/neutral_gold")
local NeutralGold = ____neutral_gold.NeutralGold
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
--- Seconds away: the walk there, the clear, the walk to the lane's front.
function ____exports.Away(dist, back, moveSpeed, planSecs, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    return (dist + back) * s.WalkFactor / math.max(moveSpeed, 1) + planSecs
end
--- Lane gold charged for an absence from `from` to `to` seconds after the hero left its lane: `LaneShare` of the lane rate up to `LaneLong`,
-- `LaneShareLong` after it.
function ____exports.LaneCharge(rate, from, to, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local cut = s.LaneLong
    local early = math.max(
        0,
        math.min(to, cut) - math.min(from, cut)
    )
    local late = math.max(
        0,
        to - math.max(from, cut)
    )
    return rate * s.LaneShare * early * WAVE_GOLD, rate * s.LaneShareLong * late * WAVE_GOLD
end
--- The rule for one camp, the same for a first leg and a continuation: the camp's pay less the HP price less the lane gold the hero misses in
-- the seconds the camp keeps it away beyond walking back now. `missedIn(away)` is the forecast's creeps dying in the hero's lane within
-- `away` seconds, logged beside the price.
function ____exports.Rule(i, missedIn, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local speed = math.max(i.moveSpeed, 1)
    local walk = i.dist * s.WalkFactor / speed
    local away = ____exports.Away(
        i.dist,
        i.back,
        i.moveSpeed,
        i.planSecs,
        s
    )
    local backWalk = i.backNow * s.WalkFactor / speed
    local absent = math.max(0, away - backWalk)
    local chA, chB = ____exports.LaneCharge(i.laneRate, i.gone + backWalk, i.gone + backWalk + absent, s)
    local charge = chA + chB
    local missed = missedIn(away)
    local pay = i.n * i.gold
    local hpGold = s.HPGold * math.max(0, i.planHP * i.maxHP - i.regen * s.FreeRegen)
    local net = pay - charge - hpGold
    local overMark = walk < i.toMark and walk + i.planSecs + s.MarkMargin > i.toMark
    local why = "ok"
    if not i.modeOk then
        why = "mode"
    elseif i.n < s.MinN then
        why = "empty"
    elseif i.left then
        why = "left"
    elseif i.gone + away > s.MaxAway then
        why = "far"
    elseif i.planHP > s.MaxLoss or i.hpShare - i.planHP < s.StartHP then
        why = "hp"
    elseif net < s.MinNet then
        why = "price"
    elseif overMark then
        why = "mark"
    elseif i.creeps > 0 then
        why = "quiet"
    end
    return {
        why = why,
        want = WAITS[why] == true or why == "ok",
        go = why == "ok",
        walk = walk,
        away = away,
        absent = absent,
        charge = charge,
        chA = chA,
        chB = chB,
        missed = missed,
        pay = pay,
        hpGold = hpGold,
        net = net
    }
end
--- Whether verdict `a` is the better answer than `b`: the one that came nearer a go, then the higher net.
function ____exports.Better(a, b)
    local ra = REACHED[a.why]
    local rb = REACHED[b.why]
    local ____temp_0
    if ra ~= rb then
        ____temp_0 = ra > rb
    else
        ____temp_0 = a.net > b.net
    end
    return ____temp_0
end
--- The two-camp shadow (logged; no part of the answer): camp `a` then camp `b`, priced as one absence against going back now. `dist` is the
-- hero to `a`, `back` `b` to the lane's front. Undefined when either clear breaks the rule's HP test, the second from
-- the HP the first leaves.
function ____exports.PairNet(a, b, dist, back, i, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    if a.hp > s.MaxLoss or b.hp > s.MaxLoss or i.hpShare - a.hp - b.hp < s.StartHP then
        return nil
    end
    local speed = math.max(i.moveSpeed, 1)
    local ab = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
    local away = (dist + ab + back) * s.WalkFactor / speed + a.secs + b.secs
    local backWalk = i.backNow * s.WalkFactor / speed
    local absent = math.max(0, away - backWalk)
    local chA, chB = ____exports.LaneCharge(i.laneRate, i.gone + backWalk, i.gone + backWalk + absent, s)
    return {a = a.idx, b = b.idx, absent = absent, net = a.value + b.value - chA - chB}
end
--- Seconds from `after` (seconds past the run's first sample) until the two waves are in contact in `samples`: positive when the next
-- contact begins later, negative when they are already in contact then (back to that contact's first sample), undefined when the run
-- holds none from `after`.
function ____exports.WaveMeet(samples, after)
    if #samples == 0 then
        return nil
    end
    local t0 = samples[1].t
    local start
    for ____, smp in ipairs(samples) do
        do
            local __continue18
            repeat
                local a = smp.front[2]
                local b = smp.front[3]
                local on = a ~= nil and b ~= nil and math.abs(a - b) <= CONTACT
                local rel = smp.t - t0
                if not on then
                    start = nil
                    __continue18 = true
                    break
                end
                if start == nil then
                    start = rel
                end
                if rel >= after then
                    return start - after
                end
                __continue18 = true
            until true
            if not __continue18 then
                break
            end
        end
    end
    return nil
end
--- The hero's lane last hits a second over its last `LaneWindow` seconds of lane time, and those seconds; 0 under `LaneMin`.
function ____exports.LaneRate(pid)
    local k = lanes[pid]
    if k == nil then
        return {rate = 0, secs = 0}
    end
    local o = k.ring[1]
    local secs = k.lt - o.lt
    return {rate = secs >= ____exports.SETTINGS.LaneMin and (k.lh - o.lh) / secs or 0, secs = secs}
end
function memoOf(pid)
    local m = memos[pid]
    if m == nil then
        m = {readAt = -math.huge, tally = {counts = {}, dead = 0}, left = {}}
        memos[pid] = m
    end
    return m
end
function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
function hpShare(bot)
    return bot:GetHealth() / math.max(
        bot:GetMaxHealth(),
        1
    )
end
function slotOf(now)
    return math.floor(now / ____exports.SETTINGS.Slot) * ____exports.SETTINGS.Slot
end
function missedIn(samples, team, away)
    local hz = math.min(away, ____exports.SETTINGS.Horizon)
    if samples == nil or #samples == 0 then
        return {n = 0, gold = 0, fc = false, hz = hz}
    end
    local pick = samples[1]
    for ____, smp in ipairs(samples) do
        if smp.t - samples[1].t > hz then
            break
        end
        pick = smp
    end
    local n = pick.dead[team == 2 and 3 or 2] or 0
    return {n = n, gold = n * WAVE_GOLD, fc = true, hz = hz}
end
function planFor(bot, spawner, n)
    return CampPrice.PlanFor(
        bot,
        spawner,
        n,
        math.max(0, n / CampRead.SETTINGS.SetSize[spawner.type] - 1)
    )
end
function read(bot, reads, now, m, cont)
    if not bot:IsAlive() or Drill.Held(bot) then
        return nil
    end
    local at = bot:GetLocation()
    local camps = reads.camp.InReach(at, ____exports.SETTINGS.Reach)
    if #camps == 0 then
        return nil
    end
    local pid = bot:GetPlayerID()
    local team = bot:GetTeam()
    local lane = bot:GetAssignedLane()
    local front = GetLaneFrontLocation(team, lane, 0)
    local backNow = math.sqrt((at.x - front.x) ^ 2 + (at.y - front.y) ^ 2)
    local lr = ____exports.LaneRate(pid)
    local maxHP = bot:GetMaxHealth()
    local hp = hpShare(bot)
    local speed = bot:GetCurrentMovementSpeed()
    local mode = bot:GetActiveMode()
    local creeps = 0
    for ____, c in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.QuietRange, true) or ({})) do
        if c:IsAlive() then
            creeps = creeps + 1
        end
    end
    local priced = {}
    local widest = 0
    for ____, c in ipairs(camps) do
        do
            local __continue55
            repeat
                if c.spawner.team ~= team and c.dist > ____exports.SETTINGS.MaxDist then
                    __continue55 = true
                    break
                end
                if cont ~= nil and __TS__ArrayIncludes(cont.done, c.spawner.idx) then
                    __continue55 = true
                    break
                end
                local leftAt = m.left[c.spawner.idx]
                if leftAt ~= nil and hp >= leftAt then
                    m.left[c.spawner.idx] = nil
                end
                local taken = false
                for ____, cl in ipairs(reads.claims.ClaimsOn("camp:" .. tostring(c.spawner.idx))) do
                    if cl.pid ~= pid then
                        taken = true
                    end
                end
                if taken then
                    __continue55 = true
                    break
                end
                local known = reads.camp.Peek(c.spawner)
                local look = reads.camp.CampStateOf(c.spawner)
                CampClear.NoteMakeUp(team, c.spawner)
                local n = look.vis and look.n == 0 and 0 or math.max(known.n, look.n)
                local plan = planFor(bot, c.spawner, n)
                local centre = Camps.BoxCenter(c.spawner)
                local i = {
                    n = n,
                    dist = c.dist,
                    back = math.sqrt((centre.x - front.x) ^ 2 + (centre.y - front.y) ^ 2),
                    creeps = creeps,
                    modeOk = START_MODES[mode] == true,
                    toMark = 60 - now % 60,
                    hpShare = hp,
                    maxHP = maxHP,
                    regen = bot:GetHealthRegen(),
                    moveSpeed = speed,
                    planSecs = plan.secs,
                    planHP = plan.hp,
                    gold = NeutralGold[c.spawner.type],
                    laneRate = lr.rate,
                    backNow = backNow,
                    left = m.left[c.spawner.idx] ~= nil,
                    gone = cont ~= nil and now - cont.since or 0
                }
                widest = math.max(
                    widest,
                    ____exports.Away(i.dist, i.back, speed, plan.secs)
                )
                priced[#priced + 1] = {
                    c = c,
                    known = known,
                    n = n,
                    plan = plan,
                    i = i
                }
                __continue55 = true
            until true
            if not __continue55 then
                break
            end
        end
    end
    if #priced == 0 then
        return nil
    end
    local samples = LanePush.Forecast(
        team,
        lane,
        math.min(widest, ____exports.SETTINGS.Horizon)
    )
    local best
    local key = cont ~= nil and cont.key or tostring(slotOf(now))
    local slot = cont ~= nil and r1(now) or slotOf(now)
    for ____, p in ipairs(priced) do
        local v = ____exports.Rule(
            p.i,
            function(away) return missedIn(samples, team, away) end
        )
        if best == nil or ____exports.Better(v, best.v) then
            best = {
                at = now,
                key = key,
                slot = slot,
                c = p.c,
                known = p.known,
                n = p.n,
                plan = p.plan,
                i = p.i,
                v = v,
                camps = #priced,
                mode = mode,
                lvl = bot:GetLevel(),
                mp = bot:GetMana(),
                leg = cont ~= nil and cont.leg or 1,
                chain = cont and cont.chain,
                done = cont and cont.done,
                since = cont and cont.since,
                lsec = lr.secs,
                x = at.x,
                y = at.y
            }
        end
    end
    if best ~= nil then
        best.pair = bestPair(
            bot,
            reads,
            priced,
            team,
            front,
            best.i
        )
    end
    return best
end
function hpGoldOf(planHP, i)
    return ____exports.SETTINGS.HPGold * math.max(0, planHP * i.maxHP - i.regen * ____exports.SETTINGS.FreeRegen)
end
function bestPair(bot, reads, priced, team, front, i)
    local pid = bot:GetPlayerID()
    local legs = {}
    local function legOf(sp, n, plan, left)
        if n < ____exports.SETTINGS.MinN or left then
            return false
        end
        local c = Camps.BoxCenter(sp)
        return {
            idx = sp.idx,
            x = c.x,
            y = c.y,
            value = n * NeutralGold[sp.type] - hpGoldOf(plan.hp, i),
            secs = plan.secs,
            hp = plan.hp
        }
    end
    for ____, p in ipairs(priced) do
        legs[p.c.spawner.idx] = legOf(p.c.spawner, p.n, p.plan, p.i.left)
    end
    local best
    for ____, p in ipairs(priced) do
        do
            local __continue76
            repeat
                local a = legs[p.c.spawner.idx]
                if a == false or a == nil then
                    __continue76 = true
                    break
                end
                local centre = Camps.BoxCenter(p.c.spawner)
                for ____, q in ipairs(reads.camp.InReach(centre, ____exports.SETTINGS.Reach)) do
                    do
                        local __continue78
                        repeat
                            local sp = q.spawner
                            if sp.idx == a.idx or sp.team ~= team and q.dist > ____exports.SETTINGS.MaxDist then
                                __continue78 = true
                                break
                            end
                            local b = legs[sp.idx]
                            if b == nil then
                                local taken = false
                                for ____, cl in ipairs(reads.claims.ClaimsOn("camp:" .. tostring(sp.idx))) do
                                    if cl.pid ~= pid then
                                        taken = true
                                    end
                                end
                                local look = reads.camp.CampStateOf(sp)
                                local n = taken and 0 or (look.vis and look.n == 0 and 0 or math.max(
                                    reads.camp.Peek(sp).n,
                                    look.n
                                ))
                                local ____temp_8
                                if n > 0 then
                                    ____temp_8 = legOf(
                                        sp,
                                        n,
                                        planFor(bot, sp, n),
                                        memoOf(pid).left[sp.idx] ~= nil
                                    )
                                else
                                    ____temp_8 = false
                                end
                                b = ____temp_8
                                legs[sp.idx] = b
                            end
                            if b == false then
                                __continue78 = true
                                break
                            end
                            local back = math.sqrt((b.x - front.x) ^ 2 + (b.y - front.y) ^ 2)
                            local pr = ____exports.PairNet(
                                a,
                                b,
                                p.c.dist,
                                back,
                                i
                            )
                            if pr ~= nil and (best == nil or pr.net > best.net) then
                                best = pr
                            end
                            __continue78 = true
                        until true
                        if not __continue78 then
                            break
                        end
                    end
                end
                __continue76 = true
            until true
            if not __continue76 then
                break
            end
        end
    end
    return best
end
function countsOf(t)
    local parts = {}
    for ____, why in ipairs({
        "mode",
        "empty",
        "left",
        "far",
        "hp",
        "price",
        "mark",
        "quiet",
        "ok"
    }) do
        if t.counts[why] ~= nil then
            parts[#parts + 1] = (why .. ":") .. tostring(t.counts[why])
        end
    end
    return table.concat(parts, ",")
end
function lineOf(r, t, draw, close, late, hold)
    local ____r_9 = r
    local c = ____r_9.c
    local i = ____r_9.i
    local v = ____r_9.v
    local plan = ____r_9.plan
    local known = ____r_9.known
    local d = t and t.deadBest
    local f = plan.f
    local ____r_key_23 = r.key
    local ____r_slot_24 = r.slot
    local ____v_want_25 = v.want
    local ____close_26 = close
    local ____late_27 = late
    local ____hold_28 = hold
    local ____array_22 = __TS__SparseArrayNew(
        {"ctwhy", v.why},
        {
            "ctreads",
            t ~= nil and countsOf(t) or nil
        },
        {"ctdead", t and t.dead},
        {"ctdwhy", d and d.v.why},
        {
            "ctdnet",
            d ~= nil and math.floor(d.v.net + 0.5) or nil
        },
        {"ctdmn", d and d.v.missed.n},
        {"ctidx", c.spawner.idx},
        {"cttype", c.spawner.type},
        {"ctteam", c.spawner.team},
        {"ctcamps", r.camps},
        {
            "ctdist",
            math.floor(c.dist + 0.5)
        },
        {
            "ctback",
            math.floor(i.back + 0.5)
        },
        {"ctn", r.n},
        {"ctsrc", known.src},
        {"ctage", known.age},
        {
            "ctsecs",
            r1(plan.secs)
        },
        {
            "ctphp",
            r2(plan.hp)
        },
        {"ctpath", plan.path},
        {"ctpn", plan.count},
        {
            "ctmsecs",
            r1(plan.msecs)
        },
        {
            "ctmhp",
            r2(plan.mhp)
        },
        {"ctbase", plan.base},
        {
            "ctfs",
            r2(f.fs)
        },
        {
            "ctfh",
            f.fh ~= nil and r2(f.fh) or nil
        },
        {"ctfn", f.n},
        {"ctfnh", f.nh},
        {"ctcset", f.set},
        {
            "ctmp",
            math.floor(r.mp + 0.5)
        },
        {
            "ctspend",
            f.spend ~= nil and math.floor(f.spend + 0.5) or nil
        },
        {"ctdraw", draw},
        {
            "ctwalk",
            r1(v.walk)
        },
        {
            "ctaway",
            r1(v.away)
        },
        {"ctgold", i.gold},
        {
            "ctpay",
            math.floor(v.pay + 0.5)
        },
        {"ctmn", v.missed.n},
        {
            "ctmg",
            math.floor(v.missed.gold + 0.5)
        },
        {"ctfc", v.missed.fc and 1 or 0},
        {
            "cthz",
            r1(v.missed.hz)
        },
        {
            "cthpg",
            math.floor(v.hpGold + 0.5)
        },
        {
            "ctnet",
            math.floor(v.net + 0.5)
        },
        {
            "cthp",
            r2(i.hpShare)
        },
        {"ctq", i.creeps},
        {
            "ctmode",
            HDebug.ModeName(r.mode)
        },
        {"ctlvl", r.lvl},
        {
            "ctat",
            r1(r.at)
        },
        {"ctleg", r.leg},
        {"ctchain", r.chain},
        {
            "ctlr",
            r2(i.laneRate * 60)
        },
        {
            "ctlsec",
            math.floor(r.lsec + 0.5)
        },
        {
            "ctbn",
            math.floor(i.backNow + 0.5)
        },
        {
            "ctabs",
            r1(v.absent)
        },
        {
            "ctlc",
            math.floor(v.charge + 0.5)
        },
        {
            "ctlca",
            math.floor(v.chA + 0.5)
        },
        {
            "ctlcb",
            math.floor(v.chB + 0.5)
        },
        {
            "ctgone",
            r1(i.gone)
        },
        {
            "ctx",
            math.floor(r.x + 0.5)
        },
        {
            "cty",
            math.floor(r.y + 0.5)
        },
        {
            "ct2net",
            r.pair ~= nil and math.floor(r.pair.net + 0.5) or nil
        }
    )
    local ____opt_18 = r.pair
    __TS__SparseArrayPush(____array_22, {"ct2a", ____opt_18 and ____opt_18.a})
    local ____opt_20 = r.pair
    __TS__SparseArrayPush(
        ____array_22,
        {"ct2b", ____opt_20 and ____opt_20.b},
        {
            "ct2abs",
            r.pair ~= nil and r1(r.pair.absent) or nil
        },
        {
            "ct2x",
            pairSays(r)
        }
    )
    return {
        kind = NAME,
        key = ____r_key_23,
        slot = ____r_slot_24,
        want = ____v_want_25,
        close = ____close_26,
        late = ____late_27,
        hold = ____hold_28,
        fields = {__TS__SparseArraySpread(____array_22)}
    }
end
function pairSays(r)
    local two = r.pair ~= nil and r.pair.net >= ____exports.SETTINGS.MinNet
    local one = r.v.net >= ____exports.SETTINGS.MinNet
    return two and not one and "pair" or (one and not two and "one" or nil)
end
function waveReturn(bot)
    if not bot:IsAlive() then
        return nil, nil
    end
    local lane = bot:GetAssignedLane()
    local front = GetLaneFrontLocation(
        bot:GetTeam(),
        lane,
        0
    )
    local back = GetUnitToLocationDistance(bot, front) * ____exports.SETTINGS.WalkFactor / math.max(
        bot:GetCurrentMovementSpeed(),
        1
    )
    local samples = LanePush.Forecast(
        bot:GetTeam(),
        lane,
        back + GameRules.WAVE_EVERY + 5
    )
    local ____temp_32
    if samples ~= nil then
        ____temp_32 = ____exports.WaveMeet(samples, back)
    else
        ____temp_32 = nil
    end
    return back, ____temp_32
end
function chainOn(bot, t, why, now)
    local m = memoOf(bot:GetPlayerID())
    m.contRead = nil
    m.contDraw = nil
    if why == "guard" or why == "hp" then
        m.left[t.r.c.spawner.idx] = t.hp0
    end
    if CONTINUES[why] == true and bot:IsAlive() and t.chain ~= nil then
        local ____temp_34 = (("c" .. tostring(t.chain)) .. ".") .. tostring(t.leg + 1)
        local ____t_chain_35 = t.chain
        local ____temp_36 = t.leg + 1
        local ____array_33 = __TS__SparseArrayNew(unpack(t.r.done or ({})))
        __TS__SparseArrayPush(____array_33, t.r.c.spawner.idx)
        m.cont = {
            key = ____temp_34,
            chain = ____t_chain_35,
            leg = ____temp_36,
            done = {__TS__SparseArraySpread(____array_33)},
            since = t.r.since or t.left
        }
        m.readAt = -math.huge
        return
    end
    m.cont = nil
    m.blockKey = tostring(slotOf(now))
end
function contTick(bot, reads, now, m)
    local cont = m.cont
    if m.contRead == nil then
        local r = read(
            bot,
            reads,
            now,
            m,
            cont
        )
        if r == nil then
            m.cont = nil
            m.blockKey = tostring(slotOf(now))
            return
        end
        m.contRead = r
        if r.v.go and Ours.On("CampDraw") then
            m.contDraw = RandomFloat(0, 1) < ____exports.SETTINGS.DrawGo and "go" or "skip"
        end
        return
    end
    if Decider.Closed(bot, NAME, m.contRead.key) then
        m.cont = nil
        m.contRead = nil
        m.contDraw = nil
        m.blockKey = tostring(slotOf(now))
    end
end
function contWants(bot, m)
    local r = m.contRead
    if r == nil or Decider.Closed(bot, NAME, r.key) then
        return nil
    end
    local draw = m.contDraw
    if not r.v.go then
        return {line = lineOf(r, nil, draw, r.v.why)}
    end
    if draw == "skip" then
        return {line = lineOf(r, nil, draw, "skip")}
    end
    if DotaTime() - r.at > ____exports.SETTINGS.Stale then
        return {line = lineOf(
            r,
            nil,
            draw,
            "refused",
            true
        )}
    end
    if Tasks.Jobs() == nil then
        return nil
    end
    return {
        tgt = "camp:" .. tostring(r.c.spawner.idx),
        at = Camps.BoxCenter(r.c.spawner),
        secs = r.v.away,
        guard = true,
        line = lineOf(r, nil, draw),
        data = r
    }
end
NAME = "camptake"
____exports.SETTINGS = {
    MaxDist = 2400,
    Reach = 4500,
    MinN = 1,
    QuietRange = 1200,
    StartHP = 0.4,
    MaxLoss = 0.3,
    MarkMargin = 3,
    LeaveHP = 0.35,
    LaneShare = 0.4,
    LaneLong = 30,
    LaneShareLong = 1,
    LaneWindow = 120,
    LaneMin = 10,
    LaneGap = 10,
    HPGold = 0.25,
    FreeRegen = 60,
    MinNet = 15,
    WalkFactor = 1.1,
    Horizon = 60,
    MaxAway = 120,
    Slot = 30,
    Every = 1,
    Stale = 2.5,
    EmptyFor = 0.6,
    Near = 600,
    LateMul = 2,
    LateMin = 12,
    DrawGo = 0.5
}
START_MODES = {
    [BotMode.Laning] = true,
    [BotMode.Farm] = true,
    [BotMode.PushTowerTop] = true,
    [BotMode.PushTowerMid] = true,
    [BotMode.PushTowerBot] = true
}
WAVE_GOLD = (3 * CreepGold.m + CreepGold.r) / 4
--- The answers of a trip that is wanted and only waits.
WAITS = {mark = true, quiet = true}
REACHED = {
    mode = 0,
    empty = 2,
    left = 2.5,
    far = 3,
    hp = 4,
    price = 5,
    mark = 6,
    quiet = 7,
    ok = 8
}
CONTACT = 250
lanes = {}
--- Each round the row is asked. A higher row holding the hero (the creep row's swing) skips rounds, so a gap's last hits count and its
-- seconds do too, up to `LaneGap`.
local function noteLane(bot, now, onTrip)
    if now < 0 then
        return
    end
    local pid = bot:GetPlayerID()
    local lhRaw = bot:GetLastHits()
    local k = lanes[pid]
    if k == nil then
        lanes[pid] = {
            t = now,
            lhRaw = lhRaw,
            lt = 0,
            lh = 0,
            ring = {{lt = 0, lh = 0}}
        }
        return
    end
    local dt = now - k.t
    local dlh = lhRaw - k.lhRaw
    k.t = now
    k.lhRaw = lhRaw
    if onTrip or not bot:IsAlive() then
        return
    end
    if dt > 0 and dt <= ____exports.SETTINGS.LaneGap then
        k.lt = k.lt + dt
    end
    k.lh = k.lh + math.max(0, dlh)
    if k.lt - k.ring[#k.ring].lt >= 1 then
        local ____k_ring_1 = k.ring
        ____k_ring_1[#____k_ring_1 + 1] = {lt = k.lt, lh = k.lh}
        while #k.ring > 2 and k.lt - k.ring[2].lt >= ____exports.SETTINGS.LaneWindow do
            table.remove(k.ring, 1)
        end
    end
end
memos = {}
local running = {}
function ____exports.ResetCache()
    for ____, t in ipairs({memos, running, lanes}) do
        for k in pairs(t) do
            t[k] = nil
        end
    end
    CampPrice.ResetCache()
end
--- The trip's phases and the hold of each (ARCHITECTURE rule 8): the walk and the clear, both hard, so only stock's retreat takes the hero.
____exports.PHASES = {go = "hard", farm = "hard"}
local function holdOf(phase)
    return phase ~= nil and ____exports.PHASES[phase] or nil or "hard"
end
local function manaShare(bot)
    return bot:GetMana() / math.max(
        bot:GetMaxMana(),
        1
    )
end
local function jobLine(bot, t, phase, why, cut)
    Telemetry.Event(
        "job",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"job", NAME},
            {"aid", t.aid},
            {"phase", phase},
            {
                "tgt",
                phase == "start" and "camp:" .. tostring(t.r.c.spawner.idx) or nil
            },
            {"why", why},
            {"host", t.host},
            {"cut", cut},
            {
                "hp",
                cut == "retreat" and r2(hpShare(bot)) or nil
            }
        }
    )
end
--- Writes the phase line when the trip enters a phase (`ev=job job=camptake phase=<name> hold=<hard|soft>`).
local function notePhase(bot, t)
    if t.label == nil or t.label == t.phase then
        return
    end
    t.phase = t.label
    Telemetry.Event(
        "job",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"job", NAME},
            {"aid", t.aid},
            {"phase", t.label},
            {
                "hold",
                holdOf(t.label)
            }
        }
    )
end
--- What took the hero from a trip the engine ended because the host mode lost it: `retreat` (the decider let go, or the retreat mode holds it), else the mode that does.
local function cutBy(bot, r)
    if r.success or r.reason ~= "preempted" then
        return nil
    end
    if Decider.LetGo(bot) or bot:GetActiveMode() == BotMode.Retreat then
        return "retreat"
    end
    return HDebug.ModeName(bot:GetActiveMode())
end
--- The trip's end from a closed set: `cleared`, `empty`, `hp`, `guard`, `late`, `cut`, `dead`; anything else as the engine names it.
function ____exports.EndOf(r)
    if r.success then
        return r.message or "ok"
    end
    if r.reason == "interrupted" and (r.message == "hp" or r.message == "guard") then
        return r.message
    end
    if r.reason == "timeout" then
        return "late"
    end
    if r.reason == "cancelled" and r.message == "empty" then
        return "empty"
    end
    if r.reason == "preempted" then
        return "cut"
    end
    if r.reason == "dead" then
        return "dead"
    end
    return r.reason .. (r.message ~= nil and ":" .. r.message or "")
end
--- The camp as the hero standing at it sees it becomes its record.
local function sight(bot, t)
    local sp = t.r.c.spawner
    local look = CampRead.CampStateOf(sp)
    t.maxN = math.max(t.maxN, look.n)
    CampRead.NoteSighting(
        sp,
        look,
        bot:IsAlive() and GetUnitToLocationDistance(
            bot,
            Camps.BoxCenter(sp)
        ) <= ____exports.SETTINGS.Near
    )
    return look
end
--- The ends a clear is measured on: the hero fought the camp to the end or left it on its own HP read.
local LEARNS = {cleared = true, hp = true, guard = true, late = true}
local function finish(bot, t, ____end)
    local pid = bot:GetPlayerID()
    running[pid] = nil
    local why = ____exports.EndOf(____end)
    local now = DotaTime()
    jobLine(
        bot,
        t,
        "end",
        why,
        cutBy(bot, ____end)
    )
    pcall(sight, bot, t)
    local kills = bot:GetLastHits() - t.lh0
    local clear = t.engagedAt ~= nil and now - t.engagedAt or nil
    local hpNow = hpShare(bot)
    local maxHP = math.max(
        bot:GetMaxHealth(),
        1
    )
    local eng = t.eng
    local share
    local gross
    local spend
    local learned
    if eng ~= nil and clear ~= nil and t.hpE ~= nil and t.mpLast ~= nil and eng.model.pool > 0 then
        local left = why == "cleared" and 0 or CampClear.PoolOf(eng.units)
        share = (eng.model.pool - left) / eng.model.pool
        gross = math.max(0, t.hpE - hpNow) + bot:GetHealthRegen() * clear / maxHP
        spend = t.mpSpent + math.max(
            0,
            t.mpLast - bot:GetMana()
        )
        local whole = math.max(t.maxN, kills) <= eng.model.n
        if LEARNS[why] == true and whole then
            learned = CampPrice.Learn(pid, {
                type = t.r.c.spawner.type,
                msecs = eng.model.secs,
                mgross = eng.model.gross,
                secs = clear,
                gross = gross,
                share = share,
                spend = spend
            })
        end
    end
    local ____t_29 = t
    local r = ____t_29.r
    local f = r.plan.f
    local bsec, wv = waveReturn(bot)
    Telemetry.Event(
        "camp_trip",
        {
            {"pid", pid},
            {"aid", t.aid},
            {
                "pos",
                LaneConfig.PositionOf(bot)
            },
            {
                "lane",
                bot:GetAssignedLane()
            },
            {"camp", r.c.spawner.idx},
            {"type", r.c.spawner.type},
            {"res", ____end.success and "ok" or "fail"},
            {"why", why},
            {"n0", t.maxN},
            {"kills", kills},
            {
                "left",
                r1(t.left)
            },
            {
                "walk",
                t.engagedAt ~= nil and r1(t.engagedAt - t.left) or nil
            },
            {
                "clear",
                clear ~= nil and r1(clear) or nil
            },
            {
                "away",
                r1(now - t.left)
            },
            {
                "hp0",
                r2(t.hp0)
            },
            {
                "hpe",
                t.hpE ~= nil and r2(t.hpE) or nil
            },
            {
                "hp1",
                r2(hpNow)
            },
            {
                "hpmin",
                r2(t.hpMin)
            },
            {
                "mp0",
                r2(t.mp0)
            },
            {
                "mp1",
                r2(manaShare(bot))
            },
            {
                "lvl",
                bot:GetLevel()
            },
            {
                "psecs",
                r1(r.plan.secs)
            },
            {
                "pphp",
                r2(r.plan.hp)
            },
            {"ppath", r.plan.path},
            {
                "paway",
                r1(r.v.away)
            },
            {
                "pnet",
                math.floor(r.v.net + 0.5)
            },
            {
                "pmsecs",
                r1(r.plan.msecs)
            },
            {
                "pmhp",
                r2(r.plan.mhp)
            },
            {"pbase", r.plan.base},
            {
                "fs",
                r2(f.fs)
            },
            {
                "fh",
                f.fh ~= nil and r2(f.fh) or nil
            },
            {"fn", f.n},
            {"fnh", f.nh},
            {"cset", f.set},
            {"nm", eng and eng.model.n},
            {
                "pool",
                eng ~= nil and math.floor(eng.model.pool + 0.5) or nil
            },
            {
                "ndps",
                eng ~= nil and r1(eng.model.dps) or nil
            },
            {
                "msecs",
                eng ~= nil and r1(eng.model.secs) or nil
            },
            {
                "mhp",
                eng ~= nil and r2(eng.model.hp) or nil
            },
            {
                "mgross",
                eng ~= nil and r2(eng.model.gross) or nil
            },
            {
                "kshare",
                share ~= nil and r2(share) or nil
            },
            {
                "gross",
                gross ~= nil and r2(gross) or nil
            },
            {
                "spend",
                spend ~= nil and math.floor(spend + 0.5) or nil
            },
            {"cast", learned ~= nil and (learned.casts and 1 or 0) or nil},
            {
                "cfs",
                learned ~= nil and r2(learned.fs) or nil
            },
            {
                "cfh",
                learned ~= nil and r2(learned.fh) or nil
            },
            {
                "gproj",
                t.guardOut ~= nil and r2(t.guardOut) or nil
            },
            {"chain", t.chain},
            {"leg", t.leg},
            {
                "lr",
                r2(r.i.laneRate * 60)
            },
            {
                "lsec",
                math.floor(r.lsec + 0.5)
            },
            {
                "lc",
                math.floor(r.v.charge + 0.5)
            },
            {
                "lca",
                math.floor(r.v.chA + 0.5)
            },
            {
                "lcb",
                math.floor(r.v.chB + 0.5)
            },
            {
                "gone",
                r1(r.i.gone)
            },
            {
                "abs",
                r1(r.v.absent)
            },
            {
                "bn",
                math.floor(r.i.backNow + 0.5)
            },
            {
                "x0",
                math.floor(r.x + 0.5)
            },
            {
                "y0",
                math.floor(r.y + 0.5)
            },
            {
                "bsec",
                bsec ~= nil and r1(bsec) or nil
            },
            {
                "wv",
                wv ~= nil and r1(wv) or nil
            }
        }
    )
    chainOn(bot, t, why, now)
end
CONTINUES = {cleared = true, empty = true}
local body = __TS__Generator(function(bot, t, ctx)
    local sp = t.r.c.spawner
    local plan = {
        at = Camps.BoxCenter(sp),
        deadline = t.deadline,
        onEngage = function(now)
            t.engagedAt = now
            t.hpE = hpShare(bot)
            t.mpLast = bot:GetMana()
            CampClear.NoteMakeUp(
                bot:GetTeam(),
                sp
            )
            local eng = CampClear.EngageRead(bot, sp)
            t.eng = eng
            t.aliveN = #eng.units
        end
    }
    local hooks = {
        label = function(l)
            ctx.label(l)
            t.label = l
            pcall(notePhase, bot, t)
        end,
        urgent = ctx.urgent
    }
    return __TS__DelegatedYield(Tasks.Jobs().clearCamp(bot, plan, hooks))
end)
--- The guard, at a death among the engage's neutrals: the rest of the camp is projected to cost what this clear has cost so far per HP of
-- pool killed; a hero that would end under `LeaveHP` leaves, and the task's guard ends the trip `guard`.
local function guardAtDeath(bot, t)
    local eng = t.eng
    if eng == nil or t.hpE == nil or t.guardOut ~= nil then
        return
    end
    local alive = 0
    for ____, u in ipairs(eng.units) do
        if not u:IsNull() and u:IsAlive() then
            alive = alive + 1
        end
    end
    local died = alive < (t.aliveN or alive)
    t.aliveN = alive
    if not died or alive == 0 then
        return
    end
    local left = CampClear.PoolOf(eng.units)
    local hp = hpShare(bot)
    local rest = CampPrice.RestCost(t.hpE - hp, eng.model.pool - left, left)
    if rest ~= nil and hp - rest < ____exports.SETTINGS.LeaveHP then
        t.guardOut = rest
    end
end
--- The running trip's upkeep: its lowest HP, the mana it spends, the guard, its look at the camp, and on the walk in the end of a trip to a camp seen empty.
local function track(bot, t)
    t.hpMin = math.min(
        t.hpMin,
        hpShare(bot)
    )
    if t.mpLast ~= nil then
        local mp = bot:GetMana()
        t.mpSpent = t.mpSpent + math.max(0, t.mpLast - mp)
        t.mpLast = mp
    end
    guardAtDeath(bot, t)
    local look = sight(bot, t)
    if t.engagedAt ~= nil or not look.vis or look.n > 0 then
        t.emptySince = nil
        return
    end
    local now = DotaTime()
    if t.emptySince == nil then
        t.emptySince = now
    end
    if now - t.emptySince >= ____exports.SETTINGS.EmptyFor then
        Tasks.Cancel(bot, "cancelled", "empty")
    end
end
local function rowWho(bot)
    return bot:IsBot() and TripTable.Does(
        "camp_take",
        LaneConfig.PositionOf(bot)
    )
end
--- The row's upkeep each decider round, before `wants`: the runner's tick and the running trip's track; else, every `Every` s, the read
-- (`read`) into the hero's memo, which `wants` answers from. Switched off, the read alone, and only with telemetry on (the shadow's line).
local function rowTick(bot, reads, on)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    noteLane(bot, now, on and running[pid] ~= nil)
    if on then
        Tasks.Tick(bot)
        local cur = running[pid]
        if cur ~= nil then
            return track(bot, cur)
        end
    elseif not Telemetry.IsEnabled() then
        return
    end
    local m = memoOf(pid)
    if m.cont ~= nil then
        return contTick(bot, reads, now, m)
    end
    if now - m.readAt < ____exports.SETTINGS.Every then
        return
    end
    m.readAt = now
    local key = tostring(slotOf(now))
    if m.key ~= key then
        m.prev = m.best ~= nil and not Decider.Closed(bot, NAME, m.best.key) and m.best or nil
        m.prevTally = m.tally
        m.key = key
        m.best = nil
        m.tally = {counts = {}, dead = 0}
    end
    if m.prev ~= nil and Decider.Closed(bot, NAME, m.prev.key) then
        m.prev = nil
    end
    if key == m.blockKey then
        m.cur = nil
        return
    end
    local r = read(bot, reads, now, m)
    m.cur = r
    if r == nil then
        return
    end
    if m.best == nil or not ____exports.Better(m.best.v, r.v) then
        m.best = r
    end
    local t = m.tally
    t.counts[r.v.why] = (t.counts[r.v.why] or 0) + 1
    if r.i.creeps == 0 then
        t.dead = t.dead + 1
        if t.deadBest == nil or not ____exports.Better(t.deadBest.v, r.v) then
            t.deadBest = r
        end
    end
    if on and r.v.go and m.drawKey ~= key and Ours.On("CampDraw") then
        m.drawKey = key
        m.draw = RandomFloat(0, 1) < ____exports.SETTINGS.DrawGo and "go" or "skip"
    end
end
--- The slot's draw, when one was made for `key`.
local function drawOf(m, key)
    local ____temp_37
    if m.drawKey == key then
        ____temp_37 = m.draw
    else
        ____temp_37 = nil
    end
    return ____temp_37
end
--- The row's `wants`, with no side effects (it answers from the memo `rowTick` keeps): the target while a trip runs; the line of a slot
-- that ended unstarted (`close`, with the reason its best answer stopped at; `late`, so a refusal by acceptance is logged in its place);
-- else the open slot's answer: a start when the rule says go (a slot drawn `skip` closes instead), a `hold` while it only waits (the wave, the
-- minute mark), nothing otherwise. As a shadow: the ended slot's line, or the open slot's at the moment the row would leave.
local function rowWants(bot, _reads, shadow)
    local pid = bot:GetPlayerID()
    local cur = running[pid]
    if cur ~= nil then
        return {tgt = "camp:" .. tostring(cur.r.c.spawner.idx)}
    end
    local m = memos[pid]
    if m == nil then
        return nil
    end
    if m.cont ~= nil then
        return contWants(bot, m)
    end
    if m.prev ~= nil and not Decider.Closed(bot, NAME, m.prev.key) then
        return {line = lineOf(
            m.prev,
            m.prevTally,
            drawOf(m, m.prev.key),
            m.prev.v.go and "refused" or m.prev.v.why,
            true
        )}
    end
    local r = m.cur
    if r == nil or r.key ~= m.key or r.key == m.blockKey or DotaTime() - r.at > ____exports.SETTINGS.Stale or Decider.Closed(bot, NAME, r.key) then
        return nil
    end
    local draw = drawOf(m, r.key)
    if not r.v.go then
        return shadow ~= true and WAITS[r.v.why] == true and ({line = lineOf(
            r,
            m.tally,
            draw,
            nil,
            nil,
            r.v.why
        )}) or nil
    end
    if shadow == true then
        return {line = lineOf(r, m.tally, nil)}
    end
    if draw == "skip" then
        return {line = lineOf(r, m.tally, draw, "skip")}
    end
    if Tasks.Jobs() == nil then
        return nil
    end
    return {
        tgt = "camp:" .. tostring(r.c.spawner.idx),
        at = Camps.BoxCenter(r.c.spawner),
        secs = r.v.away,
        guard = true,
        line = lineOf(r, m.tally, draw),
        data = r
    }
end
--- The mode the decider hosts its rows in: the engine steps the trip's task under it.
local HOST = BotMode.Farm
--- The row's `begin`: starts the trip its offer carries; the decider writes the slot's line, with the attempt id set here.
local function rowBegin(bot, offer)
    local pid = bot:GetPlayerID()
    local r = offer.data
    if r == nil then
        return false
    end
    local now = DotaTime()
    local hp = hpShare(bot)
    local t = {
        r = r,
        left = now,
        host = HOST,
        deadline = now + r.v.walk + math.max(r.plan.secs * ____exports.SETTINGS.LateMul, r.plan.secs + ____exports.SETTINGS.LateMin),
        hp0 = hp,
        mp0 = manaShare(bot),
        lh0 = bot:GetLastHits(),
        hpMin = hp,
        maxN = 0,
        mpSpent = 0,
        chain = r.chain,
        leg = r.leg
    }
    local ok = Tasks.Start(
        bot,
        {
            name = NAME,
            host = HOST,
            preemptAfter = 1,
            stallAfter = 4,
            guard = function() return hpShare(bot) < ____exports.SETTINGS.LeaveHP and "hp" or (t.guardOut ~= nil and "guard" or nil) end,
            onEnd = function(res) return finish(bot, t, res) end
        },
        function(ctx) return body(bot, t, ctx) end
    )
    if not ok then
        return false
    end
    t.aid = Telemetry.NextAid(pid)
    if t.chain == nil then
        t.chain = t.aid
    end
    offer.aid = t.aid
    local m = memoOf(pid)
    m.best = nil
    m.prev = nil
    m.cur = nil
    if r.leg == 1 then
        m.blockKey = r.key
    end
    running[pid] = t
    jobLine(bot, t, "start", "trigger")
    return true
end
--- The row's verb: one frame of the trip; true once it has ended.
local function rowStep(bot)
    Tasks.Step(bot, HOST)
    return running[bot:GetPlayerID()] == nil
end
--- The hold of the phase the running trip is in (`PHASES`), asked each decider round; hard with none running.
local function rowSoft(bot)
    local t = running[bot:GetPlayerID()]
    return t ~= nil and holdOf(t.phase) == "soft"
end
--- The decider's row (registered in index.ts below the creep row, as the trip table orders it).
____exports.ROW = {
    name = NAME,
    switch = "CampTake",
    who = rowWho,
    tick = rowTick,
    wants = rowWants,
    begin = rowBegin,
    step = rowStep,
    soft = rowSoft
}
--- A trip runs for this hero: the camp's neutrals hitting it are the row's own doing (Chooser's hooks into stock's retreat, farm run and idle check).
function ____exports.Running(bot)
    return running[bot:GetPlayerID()] ~= nil
end
return ____exports
