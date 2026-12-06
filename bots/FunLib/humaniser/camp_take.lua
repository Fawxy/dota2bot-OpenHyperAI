--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
-- End of Lua Library inline imports
local ____exports = {}
local WAITS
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
local LanePush = require(GetScriptDirectory().."/FunLib/humaniser/lane_push")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local ____neutral_gold = require(GetScriptDirectory().."/FunLib/humaniser/neutral_gold")
local NeutralGold = ____neutral_gold.NeutralGold
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local NAME = "camptake"
____exports.SETTINGS = {
    MaxDist = 2400,
    MinN = 1,
    QuietRange = 1200,
    StartHP = 0.4,
    MaxLoss = 0.3,
    MarkMargin = 3,
    LeaveHP = 0.35,
    Share = 0.6,
    HPGold = 0.25,
    FreeRegen = 60,
    MinNet = 15,
    WalkFactor = 1.1,
    Horizon = 60,
    MaxAway = 45,
    Slot = 30,
    Every = 1,
    Stale = 2.5,
    EmptyFor = 0.6,
    Near = 600,
    LateMul = 2,
    LateMin = 12,
    DrawGo = 0.5
}
--- The modes a trip starts from: the hero is at its lane or farming, and nothing else has it.
local START_MODES = {
    [BotMode.Laning] = true,
    [BotMode.Farm] = true,
    [BotMode.PushTowerTop] = true,
    [BotMode.PushTowerMid] = true,
    [BotMode.PushTowerBot] = true
}
--- One lane wave is 3 melee and a ranged creep (lane_push WaveAt): the gold of a creep the forecast has dying, whose kind it does not give.
local WAVE_GOLD = (3 * CreepGold.m + CreepGold.r) / 4
--- Seconds away: the walk there, the clear, the walk to the lane's front.
function ____exports.Away(dist, back, moveSpeed, planSecs, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    return (dist + back) * s.WalkFactor / math.max(moveSpeed, 1) + planSecs
end
--- The rule for one camp. `missedIn(away)` is the forecast's creeps dying in the hero's lane within `away` seconds.
function ____exports.Rule(i, missedIn, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local walk = i.dist * s.WalkFactor / math.max(i.moveSpeed, 1)
    local away = ____exports.Away(
        i.dist,
        i.back,
        i.moveSpeed,
        i.planSecs,
        s
    )
    local missed = missedIn(away)
    local pay = i.n * i.gold
    local hpGold = s.HPGold * math.max(0, i.planHP * i.maxHP - i.regen * s.FreeRegen)
    local net = pay - s.Share * missed.gold - hpGold
    local overMark = walk < i.toMark and walk + i.planSecs + s.MarkMargin > i.toMark
    local why = "ok"
    if not i.modeOk then
        why = "mode"
    elseif i.n < s.MinN then
        why = "empty"
    elseif away > s.MaxAway then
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
        missed = missed,
        pay = pay,
        hpGold = hpGold,
        net = net,
        rate = net / math.max(away, 1)
    }
end
--- The answers of a trip that is wanted and only waits.
WAITS = {mark = true, quiet = true}
--- How near a verdict came to a go: a slot keeps its highest, and among camps the highest is the one logged.
local REACHED = {
    mode = 0,
    empty = 2,
    far = 3,
    hp = 4,
    price = 5,
    mark = 6,
    quiet = 7,
    ok = 8
}
--- Whether verdict `a` is the better answer than `b`: the one that came nearer a go, then the higher net per second.
function ____exports.Better(a, b)
    local ra = REACHED[a.why]
    local rb = REACHED[b.why]
    local ____temp_0
    if ra ~= rb then
        ____temp_0 = ra > rb
    else
        ____temp_0 = a.rate > b.rate
    end
    return ____temp_0
end
local memos = {}
local running = {}
function ____exports.ResetCache()
    for ____, t in ipairs({memos, running}) do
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
local function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
local function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
local function hpShare(bot)
    return bot:GetHealth() / math.max(
        bot:GetMaxHealth(),
        1
    )
end
local function manaShare(bot)
    return bot:GetMana() / math.max(
        bot:GetMaxMana(),
        1
    )
end
local function slotOf(now)
    return math.floor(now / ____exports.SETTINGS.Slot) * ____exports.SETTINGS.Slot
end
--- The creeps `samples` (one run of the lane's forecast) has dying within `away`, read at the last second it holds that fits.
local function missedIn(samples, team, away)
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
--- The clear's plan for `n` neutrals (CampPrice.PlanFor).
local function planFor(bot, spawner, n)
    return CampPrice.PlanFor(
        bot,
        spawner,
        n,
        math.max(0, n / CampRead.SETTINGS.SetSize[spawner.type] - 1)
    )
end
--- One read for a core: every camp within `MaxDist` priced, the best answer kept. Undefined when the hero is in no state to be asked (dead,
-- held by a drill) or no camp is in reach: no opportunity, so no line. The record is peeked; an untouched camp in sight is kept as its
-- make-up for the take's later prices in fog (CampClear.NoteMakeUp), which is all it writes.
local function read(bot, reads, now)
    if not bot:IsAlive() or Drill.Held(bot) then
        return nil
    end
    local at = bot:GetLocation()
    local camps = reads.camp.InReach(at, ____exports.SETTINGS.MaxDist)
    if #camps == 0 then
        return nil
    end
    local pid = bot:GetPlayerID()
    local team = bot:GetTeam()
    local lane = bot:GetAssignedLane()
    local front = GetLaneFrontLocation(team, lane, 0)
    local maxHP = bot:GetMaxHealth()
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
            local __continue34
            repeat
                local taken = false
                for ____, cl in ipairs(reads.claims.ClaimsOn("camp:" .. tostring(c.spawner.idx))) do
                    if cl.pid ~= pid then
                        taken = true
                    end
                end
                if taken then
                    __continue34 = true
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
                    hpShare = hpShare(bot),
                    maxHP = maxHP,
                    regen = bot:GetHealthRegen(),
                    moveSpeed = speed,
                    planSecs = plan.secs,
                    planHP = plan.hp,
                    gold = NeutralGold[c.spawner.type]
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
                __continue34 = true
            until true
            if not __continue34 then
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
    for ____, p in ipairs(priced) do
        local v = ____exports.Rule(
            p.i,
            function(away) return missedIn(samples, team, away) end
        )
        if best == nil or ____exports.Better(v, best.v) then
            best = {
                at = now,
                key = tostring(slotOf(now)),
                slot = slotOf(now),
                c = p.c,
                known = p.known,
                n = p.n,
                plan = p.plan,
                i = p.i,
                v = v,
                camps = #priced,
                mode = mode,
                lvl = bot:GetLevel(),
                mp = bot:GetMana()
            }
        end
    end
    return best
end
--- A tally's counts as `why:n` pairs, the answers in the rule's order.
local function countsOf(t)
    local parts = {}
    for ____, why in ipairs({
        "mode",
        "empty",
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
--- The slot's decision line for the decider to write (`Decider.Line`), with the slot's tally so far and its draw. `close`, `late`, `hold`: as the decider reads them.
local function lineOf(r, t, draw, close, late, hold)
    local ____r_1 = r
    local c = ____r_1.c
    local i = ____r_1.i
    local v = ____r_1.v
    local plan = ____r_1.plan
    local known = ____r_1.known
    local d = t and t.deadBest
    local f = plan.f
    return {
        kind = NAME,
        key = r.key,
        slot = r.slot,
        want = v.want,
        close = close,
        late = late,
        hold = hold,
        fields = {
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
            }
        }
    }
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
    local ____t_10 = t
    local r = ____t_10.r
    local f = r.plan.f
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
            }
        }
    )
end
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
    if on then
        Tasks.Tick(bot)
        local cur = running[pid]
        if cur ~= nil then
            return track(bot, cur)
        end
    elseif not Telemetry.IsEnabled() then
        return
    end
    local now = DotaTime()
    local ____memos_13, ____pid_14 = memos, pid
    if ____memos_13[____pid_14] == nil then
        ____memos_13[____pid_14] = {readAt = -math.huge, tally = {counts = {}, dead = 0}}
    end
    local m = memos[pid]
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
    local r = read(bot, reads, now)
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
    local ____temp_16
    if m.drawKey == key then
        ____temp_16 = m.draw
    else
        ____temp_16 = nil
    end
    return ____temp_16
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
    if r == nil or r.key ~= m.key or DotaTime() - r.at > ____exports.SETTINGS.Stale or Decider.Closed(bot, NAME, r.key) then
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
        mpSpent = 0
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
    offer.aid = t.aid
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
