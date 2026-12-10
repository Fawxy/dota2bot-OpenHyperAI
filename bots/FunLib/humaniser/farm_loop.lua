--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArrayFilter(self, callbackfn, thisArg)
    local result = {}
    local len = 0
    for i = 1, #self do
        if callbackfn(thisArg, self[i], i - 1, self) then
            len = len + 1
            result[len] = self[i]
        end
    end
    return result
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

local function __TS__ArrayPush(self, ...)
    local items = {...}
    local len = #self
    for i = 1, #items do
        len = len + 1
        self[len] = items[i]
    end
    return len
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
-- End of Lua Library inline imports
local ____exports = {}
local waveReturn, CONTACT, HOST
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Lane = ____dota.Lane
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
local CampPrice = require(GetScriptDirectory().."/FunLib/humaniser/camp_price")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local HeroHit = require(GetScriptDirectory().."/FunLib/humaniser/hero_hit")
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local GameRules = require(GetScriptDirectory().."/FunLib/humaniser/game_rules")
local LanePush = require(GetScriptDirectory().."/FunLib/humaniser/lane_push")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local ____neutral_gold = require(GetScriptDirectory().."/FunLib/humaniser/neutral_gold")
local NeutralGold = ____neutral_gold.NeutralGold
local Overrides = require(GetScriptDirectory().."/FunLib/humaniser/overrides")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Walk = require(GetScriptDirectory().."/FunLib/humaniser/walk")
local FR = require(GetScriptDirectory().."/FunLib/humaniser/fight_readings")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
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
            local __continue24
            repeat
                local a = smp.front[2]
                local b = smp.front[3]
                local on = a ~= nil and b ~= nil and math.abs(a - b) <= CONTACT
                local rel = smp.t - t0
                if not on then
                    start = nil
                    __continue24 = true
                    break
                end
                if start == nil then
                    start = rel
                end
                if rel >= after then
                    return start - after
                end
                __continue24 = true
            until true
            if not __continue24 then
                break
            end
        end
    end
    return nil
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
    local back = Walk.Eta(bot, front)
    local samples = LanePush.Forecast(
        bot:GetTeam(),
        lane,
        back + GameRules.WAVE_EVERY + 5
    )
    local ____temp_4
    if samples ~= nil then
        ____temp_4 = ____exports.WaveMeet(samples, back)
    else
        ____temp_4 = nil
    end
    return back, ____temp_4
end
local NAME = "farm_loop"
____exports.SETTINGS = {
    From = 600,
    MaxDist = 2000,
    QuietRange = 1600,
    AllyRange = 3500,
    AllyHit = 2,
    YieldAt = 0.75,
    LaneNear = 1600,
    ContestRange = 1600,
    RideCut = 8,
    MinN = 1,
    StartHP = 0.4,
    MaxLoss = 0.3,
    MarkMargin = 3,
    LeaveHP = 0.35,
    HPGold = 0.25,
    FreeRegen = 60,
    MinNet = 15,
    MinRate = 2,
    Slot = GameRules.WAVE_EVERY,
    Every = 1,
    Stale = 2.5,
    EmptyFor = 0.6,
    Near = 600,
    Moved = 800,
    LateMul = 2,
    LateMin = 12
}
--- The defend-tower modes' names to `Chooser.Gate` (`defend` end and gate), and Roshan's and assemble's (`team`).
local DEFEND_MODES = {"defend_tower_top", "defend_tower_mid", "defend_tower_bot"}
local TEAM_MODES = {"roshan", "assemble"}
local LANES = {Lane.Top, Lane.Mid, Lane.Bot}
--- Seconds away: the walk there, the clear, the walk to the lane's front (`back` 0 for an `off` origin).
function ____exports.Away(dist, back, moveSpeed, planSecs)
    return Walk.Secs(dist + back, moveSpeed) + planSecs
end
function ____exports.HPGoldOf(planHP, maxHP, regen, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    return s.HPGold * math.max(0, planHP * maxHP - regen * s.FreeRegen)
end
--- The first of the hero's own gates that fails, the same for every camp; undefined when the hero may be offered one.
function ____exports.HeroWhy(h, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    if h.creeps > 0 then
        return "creeps"
    end
    if h.target then
        return "target"
    end
    if h.ally > 0 then
        return "ally"
    end
    if h.defend >= s.YieldAt then
        return "defend"
    end
    if h.team >= s.YieldAt then
        return "team"
    end
    return nil
end
--- The rule for one camp: the hero's gates, then the camp's. A `lane` origin goes only when no enemy hero holds its front and the trip ends before the lane's waves meet.
function ____exports.Rule(i, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local walk = Walk.Secs(i.dist, i.moveSpeed)
    local away = ____exports.Away(i.dist, i.back, i.moveSpeed, i.planSecs)
    local pay = i.n * i.gold
    local hpGold = ____exports.HPGoldOf(i.planHP, i.maxHP, i.regen, s)
    local net = pay - hpGold
    local rate = pay / math.max(away, 1)
    local overMark = walk < i.toMark and walk + i.planSecs + s.MarkMargin > i.toMark
    local hero = ____exports.HeroWhy(i, s)
    local why = "ok"
    if hero ~= nil then
        why = hero
    elseif not i.mine then
        why = "side"
    elseif i.claimed then
        why = "claim"
    elseif i.n < s.MinN then
        why = "empty"
    elseif i.left then
        why = "left"
    elseif i.planHP > s.MaxLoss or i.hpShare - i.planHP < s.StartHP then
        why = "hp"
    elseif net < s.MinNet or rate < s.MinRate then
        why = "cheap"
    elseif i.orig == "lane" and i.foes > 0 then
        why = "contest"
    elseif i.orig == "lane" and (i.meet == nil or i.meet <= away) then
        why = "own"
    elseif overMark then
        why = "mark"
    end
    return {
        why = why,
        want = why == "ok" or why == "mark",
        go = why == "ok",
        walk = walk,
        away = away,
        pay = pay,
        hpGold = hpGold,
        net = net,
        rate = rate
    }
end
--- How near a verdict came to a go: a slot keeps its highest, and among camps the highest is the one logged.
local REACHED = {
    creeps = 1,
    target = 2,
    ally = 3,
    defend = 4,
    team = 5,
    none = 6,
    side = 7,
    claim = 8,
    empty = 9,
    left = 9.5,
    hp = 10,
    cheap = 11,
    contest = 12,
    own = 13,
    mark = 14,
    ok = 15
}
local ORDER = {
    "creeps",
    "target",
    "ally",
    "defend",
    "team",
    "none",
    "side",
    "claim",
    "empty",
    "left",
    "hp",
    "cheap",
    "contest",
    "own",
    "mark",
    "ok"
}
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
CONTACT = 250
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
local function memoOf(pid)
    local m = memos[pid]
    if m == nil then
        m = {readAt = -math.huge, tally = {}, left = {}, gone = {}}
        memos[pid] = m
    end
    return m
end
--- The trip's phases and the hold of each (ARCHITECTURE rule 8): the walk and the clear, both soft.
____exports.PHASES = {go = "soft", farm = "soft"}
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
local function dist2(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
--- Allied heroes within `AllyRange` of the hero that are fighting a hero: their attack target is an enemy hero, or a hero damaged them
-- within `AllyHit` s. CANDIDATE(ally-fighting): one consumer (this row), as assist_offer's `attackers` is another's.
local function alliesFighting(bot)
    local team = bot:GetTeam()
    local me = bot:GetLocation()
    local n = 0
    do
        local k = 1
        while k <= 5 do
            do
                local __continue42
                repeat
                    local a = GetTeamMember(k)
                    if a == nil or a == nil or a:IsNull() or not a:IsAlive() or a:GetPlayerID() == bot:GetPlayerID() then
                        __continue42 = true
                        break
                    end
                    if dist2(
                        me,
                        a:GetLocation()
                    ) > ____exports.SETTINGS.AllyRange then
                        __continue42 = true
                        break
                    end
                    local tg = a:GetAttackTarget()
                    local onHero = tg ~= nil and tg ~= nil and not tg:IsNull() and tg:IsHero() and tg:GetTeam() ~= team
                    if onHero or HeroHit.Recent(a, ____exports.SETTINGS.AllyHit) then
                        n = n + 1
                    end
                    __continue42 = true
                until true
                if not __continue42 then
                    break
                end
            end
            k = k + 1
        end
    end
    return n
end
--- The highest raw desire the gated mode files of `modes` last returned for the hero (0 when none is fresh).
local function rawOf(bot, modes)
    local top = 0
    for ____, mode in ipairs(modes) do
        top = math.max(
            top,
            Decider.Raw(bot, mode) or 0
        )
    end
    return top
end
--- Visible enemy heroes within `ContestRange` of `front` (the shared read: fight_readings `EnemiesNear`).
local function foesAt(front)
    return #__TS__ArrayFilter(
        FR.EnemiesNear(front, ____exports.SETTINGS.ContestRange),
        function(____, e) return e:CanBeSeen() end
    )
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
--- `SETTINGS.From`, or the drill's `Overrides.FarmFrom` (drill farm-loop reps run before 10:00; logged as `fr` on its ready line).
local function fromOf()
    local f = Overrides.Get("FarmFrom")
    return type(f) == "number" and f or ____exports.SETTINGS.From
end
--- One read for a hero: its own gates, and every camp within `MaxDist` priced, the best answer kept. Undefined before `From` (not an opportunity, in either arm), when the hero is in no
-- state to be asked (dead, held by a drill), or when no camp is in reach and the hero's gates fail anyway (no opportunity, so no
-- line). An idle hero with no camp in reach is `none`. The record is peeked, never written here (`noteNear` and `sight`
-- write it); an untouched camp in sight is kept as its make-up for the later prices in fog (CampClear.NoteMakeUp), which is all `read` writes.
local function read(bot, reads, now, m)
    if not bot:IsAlive() or Drill.Held(bot) or now < fromOf() then
        return nil
    end
    local at = bot:GetLocation()
    local camps = reads.camp.InReach(at, ____exports.SETTINGS.MaxDist)
    local pid = bot:GetPlayerID()
    local team = bot:GetTeam()
    local fl = Lane.None
    local front = at
    local fd = math.huge
    for ____, lane in ipairs(LANES) do
        local f = GetLaneFrontLocation(team, lane, 0)
        local d = dist2(at, f)
        if d < fd then
            fd = d
            fl = lane
            front = f
        end
    end
    local lane = fd <= ____exports.SETTINGS.LaneNear
    local creeps = 0
    for ____, c in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.QuietRange, true) or ({})) do
        if c:IsAlive() then
            creeps = creeps + 1
        end
    end
    local tg = bot:GetAttackTarget()
    local h = {
        now = now,
        creeps = creeps,
        target = tg ~= nil and tg ~= nil and not tg:IsNull(),
        ally = alliesFighting(bot),
        defend = rawOf(bot, DEFEND_MODES),
        team = rawOf(bot, TEAM_MODES),
        orig = lane and "lane" or "off",
        foes = lane and foesAt(front) or 0
    }
    local hero = ____exports.HeroWhy(h)
    local hp = hpShare(bot)
    local mode = bot:GetActiveMode()
    local base = {
        at = now,
        key = tostring(slotOf(now)),
        slot = slotOf(now),
        h = h,
        camps = #camps,
        mode = mode,
        lvl = bot:GetLevel(),
        hp = hp,
        mp = bot:GetMana(),
        fl = fl,
        fd = fd,
        fc = false,
        x = at.x,
        y = at.y
    }
    if #camps == 0 then
        if hero ~= nil then
            return nil
        end
        return __TS__ObjectAssign({}, base, {v = {
            why = "none",
            want = false,
            go = false,
            walk = 0,
            away = 0,
            pay = 0,
            hpGold = 0,
            net = 0,
            rate = 0
        }})
    end
    local maxHP = bot:GetMaxHealth()
    local speed = bot:GetCurrentMovementSpeed()
    local raw = {}
    local widest = 0
    for ____, c in ipairs(camps) do
        local leftAt = m.left[c.spawner.idx]
        if leftAt ~= nil and hp >= leftAt then
            m.left[c.spawner.idx] = nil
        end
        local claimed = false
        for ____, cl in ipairs(reads.claims.ClaimsOn("camp:" .. tostring(c.spawner.idx))) do
            if cl.pid ~= pid then
                claimed = true
            end
        end
        local known = reads.camp.Peek(c.spawner)
        local look = reads.camp.CampStateOf(c.spawner)
        CampClear.NoteMakeUp(team, c.spawner)
        local goneAt = m.gone[c.spawner.idx]
        if goneAt ~= nil and now >= goneAt then
            m.gone[c.spawner.idx] = nil
        end
        local n = (look.vis and look.n == 0 or goneAt ~= nil and now < goneAt) and 0 or math.max(known.n, look.n)
        local plan = planFor(bot, c.spawner, n)
        local back = lane and dist2(
            Camps.BoxCenter(c.spawner),
            front
        ) or 0
        widest = math.max(
            widest,
            ____exports.Away(c.dist, back, speed, plan.secs)
        )
        raw[#raw + 1] = {
            c = c,
            known = known,
            n = n,
            plan = plan,
            claimed = claimed,
            back = back
        }
    end
    local fc = false
    if lane and hero == nil then
        local samples = LanePush.Forecast(team, fl, widest + GameRules.WAVE_EVERY + 5)
        if samples ~= nil then
            fc = true
            h.meet = ____exports.WaveMeet(samples, 0)
        end
    end
    local best
    for ____, p in ipairs(raw) do
        local i = __TS__ObjectAssign(
            {},
            h,
            {
                mine = p.c.spawner.team == team,
                claimed = p.claimed,
                n = p.n,
                dist = p.c.dist,
                back = p.back,
                toMark = GameRules.NEUTRAL_EVERY - now % GameRules.NEUTRAL_EVERY,
                hpShare = hp,
                maxHP = maxHP,
                regen = bot:GetHealthRegen(),
                moveSpeed = speed,
                planSecs = p.plan.secs,
                planHP = p.plan.hp,
                gold = NeutralGold[p.c.spawner.type],
                left = m.left[p.c.spawner.idx] ~= nil
            }
        )
        local v = ____exports.Rule(i)
        if best == nil or ____exports.Better(v, best.v) then
            best = {
                c = p.c,
                known = p.known,
                n = p.n,
                plan = p.plan,
                i = i,
                v = v
            }
        end
    end
    return __TS__ObjectAssign({}, base, {fc = fc, best = best, v = best.v})
end
--- A tally's counts as `why:n` pairs, the answers in the rule's order.
local function countsOf(t)
    local parts = {}
    for ____, why in ipairs(ORDER) do
        if t[why] ~= nil then
            parts[#parts + 1] = (why .. ":") .. tostring(t[why])
        end
    end
    return table.concat(parts, ",")
end
--- The slot's decision line for the decider to write (`Decider.Line`), with the slot's tally so far. `close`, `late`, `hold`: as the decider reads them.
local function lineOf(r, t, close, late, hold)
    local h = r.h
    local fields = {
        {"ctwhy", r.v.why},
        {
            "ctreads",
            t ~= nil and countsOf(t) or nil
        },
        {"ctcamps", r.camps},
        {
            "ctat",
            r1(r.at)
        },
        {
            "ctmode",
            HDebug.ModeName(r.mode)
        },
        {"ctlvl", r.lvl},
        {
            "cthp",
            r2(r.hp)
        },
        {"ctq", h.creeps},
        {"cttgt", h.target and 1 or 0},
        {"ctally", h.ally},
        {
            "ctdef",
            r2(h.defend)
        },
        {
            "cttmd",
            r2(h.team)
        },
        {"ctorig", h.orig},
        {"ctfl", r.fl},
        {
            "ctfd",
            math.floor(r.fd + 0.5)
        },
        {"ctfoe", h.foes},
        {"ctfc", r.fc and 1 or 0},
        {
            "ctwm",
            h.meet ~= nil and r1(h.meet) or nil
        },
        {
            "ctmp",
            math.floor(r.mp + 0.5)
        },
        {
            "ctx",
            math.floor(r.x + 0.5)
        },
        {
            "cty",
            math.floor(r.y + 0.5)
        }
    }
    local b = r.best
    if b ~= nil then
        local c = b.c
        local i = b.i
        local v = b.v
        local plan = b.plan
        local known = b.known
        local f = plan.f
        __TS__ArrayPush(
            fields,
            {"ctidx", c.spawner.idx},
            {"cttype", c.spawner.type},
            {"ctteam", c.spawner.team},
            {"ctside", i.mine and 1 or 0},
            {
                "ctdist",
                math.floor(c.dist + 0.5)
            },
            {
                "ctback",
                math.floor(i.back + 0.5)
            },
            {"ctn", b.n},
            {"ctsrc", known.src},
            {"ctage", known.age},
            {
                "cttom",
                r1(i.toMark)
            },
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
                "ctspend",
                f.spend ~= nil and math.floor(f.spend + 0.5) or nil
            },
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
            {
                "cthpg",
                math.floor(v.hpGold + 0.5)
            },
            {
                "ctnet",
                math.floor(v.net + 0.5)
            },
            {
                "ctrate",
                r2(v.rate)
            }
        )
    end
    return {
        kind = NAME,
        key = r.key,
        slot = r.slot,
        want = r.v.want,
        close = close,
        late = late,
        hold = hold,
        fields = fields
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
                phase == "start" and "camp:" .. tostring(t.p.c.spawner.idx) or nil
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
--- Writes the phase line when the trip enters a phase (`ev=job job=farm_loop phase=<name> hold=<hard|soft>`).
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
--- The cancels the row itself raises while a trip runs, named by their message.
local CANCELS = {
    empty = true,
    moved = true,
    hp = true,
    late = true,
    ally = true,
    defend = true,
    team = true
}
--- The trip's end from a closed set: `cleared`, `empty`, `moved`, `hp`, `guard`, `late`, `cut`, `dead`, `ally`, `defend`, `team`, `danger:<why>`; anything else as the engine names it.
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
    if r.reason == "cancelled" and r.message ~= nil and (CANCELS[r.message] == true or string.sub(r.message, 1, 7) == "danger:") then
        return r.message
    end
    if r.reason == "preempted" then
        return "cut"
    end
    if r.reason == "dead" then
        return "dead"
    end
    return r.reason .. (r.message ~= nil and ":" .. r.message or "")
end
--- The camp as the hero standing at it sees it becomes its record. `final`: the look at the end of a trip that fought the camp to its end, which is a full
-- look at the camp whatever the hero's distance from a large box's centre: an empty box then replaces the record (otherwise the rules' set stays on it and the
-- camp is offered again the same minute). A trip that ended `empty` on a partial look leaves the shared record alone (`Memo.gone` closes the camp for this hero).
local function sight(bot, t, final)
    local sp = t.p.c.spawner
    local look = CampRead.CampStateOf(sp)
    t.maxN = math.max(t.maxN, look.n)
    CampRead.NoteSighting(
        sp,
        look,
        bot:IsAlive() and (final == true or GetUnitToLocationDistance(
            bot,
            Camps.BoxCenter(sp)
        ) <= ____exports.SETTINGS.Near)
    )
    return look
end
--- The ends a clear is measured on: the hero fought the camp to the end or left it on its own HP read.
local LEARNS = {cleared = true, hp = true, guard = true, late = true}
local function finish(bot, t, ____end)
    local pid = bot:GetPlayerID()
    running[pid] = nil
    local kills = bot:GetLastHits() - t.lh0
    local cast = ____exports.EndOf(____end) == "empty" and t.maxN >= 1 and kills >= t.maxN
    local why = cast and "cleared" or ____exports.EndOf(____end)
    local now = DotaTime()
    jobLine(
        bot,
        t,
        "end",
        why,
        cutBy(bot, ____end)
    )
    pcall(sight, bot, t, why == "cleared")
    if why == "empty" then
        memoOf(pid).gone[t.p.c.spawner.idx] = (math.floor(now / GameRules.NEUTRAL_EVERY) + 1) * GameRules.NEUTRAL_EVERY
    end
    if why == "guard" or why == "hp" then
        memoOf(pid).left[t.p.c.spawner.idx] = t.hp0
    end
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
        local left = CampClear.PoolOf(eng.units)
        share = (eng.model.pool - left) / eng.model.pool
        gross = math.max(0, t.hpE - hpNow) + bot:GetHealthRegen() * clear / maxHP
        spend = t.mpSpent + math.max(
            0,
            t.mpLast - bot:GetMana()
        )
        local whole = math.max(t.maxN, kills) <= eng.model.n
        if LEARNS[why] == true and whole then
            learned = CampPrice.Learn(pid, {
                type = t.p.c.spawner.type,
                msecs = eng.model.secs,
                mgross = eng.model.gross,
                secs = clear,
                gross = gross,
                share = share,
                spend = spend
            })
        end
    end
    local ____t_1 = t
    local p = ____t_1.p
    local f = p.plan.f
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
            {"orig", t.r.h.orig},
            {"camp", p.c.spawner.idx},
            {"type", p.c.spawner.type},
            {"res", (____end.success or cast) and "ok" or "fail"},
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
            {"cuts", t.cuts},
            {
                "cutsec",
                r1(t.cutsec)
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
                r1(p.plan.secs)
            },
            {
                "pphp",
                r2(p.plan.hp)
            },
            {"ppath", p.plan.path},
            {
                "paway",
                r1(p.v.away)
            },
            {
                "pnet",
                math.floor(p.v.net + 0.5)
            },
            {
                "pmsecs",
                r1(p.plan.msecs)
            },
            {
                "pmhp",
                r2(p.plan.mhp)
            },
            {"pbase", p.plan.base},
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
            {
                "x0",
                math.floor(t.r.x + 0.5)
            },
            {
                "y0",
                math.floor(t.r.y + 0.5)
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
end
local body = __TS__Generator(function(bot, t, ctx)
    local sp = t.p.c.spawner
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
--- Counts a mode cut the task has ridden out once the host has the hero again; the cut that ends the trip is not counted (`Tick` ends it first).
local function noteCut(bot, t, now)
    local cur = Tasks.Running(bot)
    if cur == nil or cur.steps == 0 then
        return false
    end
    if bot:GetActiveMode() ~= HOST then
        if t.cutAt == nil then
            t.cutAt = now
        end
        return false
    end
    if t.cutAt == nil then
        return false
    end
    t.cuts = t.cuts + 1
    t.cutsec = t.cutsec + (now - t.cutAt)
    t.cutAt = nil
    return true
end
--- The go rule's bounds asked again when a ridden cut ends and the trip would resume, with the trip's facts now: `hp` when the hero's HP share less the rest
-- of the clear (the plan's HP for the share of the camp's pool still alive) is under `StartHP` or the rest alone over `MaxLoss`; `late` when the rest of the
-- walk and clear would hold the camp's box inside `MarkMargin` of the next minute mark, or, for a `lane` origin, would not be back before the waves meet
-- (the forecast's contact from the start's read, aged by the time since). Undefined: the trip resumes.
local function resumeWhy(bot, t, now)
    local i = t.p.i
    local rem = t.eng ~= nil and t.eng.model.pool > 0 and CampClear.PoolOf(t.eng.units) / t.eng.model.pool or 1
    local planHP = i.planHP * rem
    if planHP > ____exports.SETTINGS.MaxLoss or hpShare(bot) - planHP < ____exports.SETTINGS.StartHP then
        return "hp"
    end
    local speed = bot:GetCurrentMovementSpeed()
    local walk = t.engagedAt ~= nil and 0 or Walk.Secs(
        GetUnitToLocationDistance(
            bot,
            Camps.BoxCenter(t.p.c.spawner)
        ),
        speed
    )
    local secs = i.planSecs * rem
    local toMark = GameRules.NEUTRAL_EVERY - now % GameRules.NEUTRAL_EVERY
    if walk < toMark and walk + secs + ____exports.SETTINGS.MarkMargin > toMark then
        return "late"
    end
    if t.r.h.orig == "lane" then
        local ____temp_5
        if t.r.h.meet == nil then
            ____temp_5 = nil
        else
            ____temp_5 = t.r.h.meet - (now - t.r.at)
        end
        local meet = ____temp_5
        if meet == nil or meet <= walk + secs + Walk.Secs(i.back, speed) then
            return "late"
        end
    end
    return nil
end
--- The situation's ends, by the same reads as the start: an ally fighting, a call to defend, Roshan or assemble.
local function endWhy(bot)
    if alliesFighting(bot) > 0 then
        return "ally"
    end
    if rawOf(bot, DEFEND_MODES) >= ____exports.SETTINGS.YieldAt then
        return "defend"
    end
    if rawOf(bot, TEAM_MODES) >= ____exports.SETTINGS.YieldAt then
        return "team"
    end
    return nil
end
--- The running trip's upkeep: its lowest HP, the mana it spends, the cuts it rides, the situation's ends, the guard, its look at the camp, and on the walk in the end of a trip to a camp seen empty.
local function track(bot, t)
    local now = DotaTime()
    t.hpMin = math.min(
        t.hpMin,
        hpShare(bot)
    )
    if t.mpLast ~= nil then
        local mp = bot:GetMana()
        t.mpSpent = t.mpSpent + math.max(0, t.mpLast - mp)
        t.mpLast = mp
    end
    if noteCut(bot, t, now) then
        local again = resumeWhy(bot, t, now)
        if again ~= nil then
            return Tasks.Cancel(bot, "cancelled", again)
        end
    end
    local ____end = endWhy(bot)
    if ____end ~= nil then
        return Tasks.Cancel(bot, "cancelled", ____end)
    end
    guardAtDeath(bot, t)
    if t.engagedAt == nil and t.cutAt == nil and GetUnitToLocationDistance(
        bot,
        Camps.BoxCenter(t.p.c.spawner)
    ) > t.p.c.dist + ____exports.SETTINGS.Moved then
        return Tasks.Cancel(bot, "cancelled", "moved")
    end
    local look = sight(bot, t)
    if t.engagedAt ~= nil or not look.vis or look.n > 0 then
        t.emptySince = nil
        return
    end
    if t.emptySince == nil then
        t.emptySince = now
    end
    if now - t.emptySince >= ____exports.SETTINGS.EmptyFor then
        Tasks.Cancel(bot, "cancelled", "empty")
    end
end
local function rowWho(bot)
    return bot:IsBot() and TripTable.Does(
        "farm_loop",
        LaneConfig.PositionOf(bot)
    )
end
--- With the switch on and no trip running, the look of each camp the hero stands within `Near` of becomes its record, so a camp it killed under stock's
-- farm mode is not offered again until its next spawn. Never with the switch off (the off arm stays stock; the pull and stack rows read this record).
local function noteNear(bot, reads)
    if not bot:IsAlive() then
        return
    end
    for ____, c in ipairs(reads.camp.InReach(
        bot:GetLocation(),
        ____exports.SETTINGS.Near
    )) do
        reads.camp.NoteSighting(
            c.spawner,
            reads.camp.CampStateOf(c.spawner),
            true
        )
    end
end
--- The row's upkeep each decider round, before `wants`: the runner's tick and the running trip's track; else, every `Every` s, the read
-- (`read`) into the hero's memo, which `wants` answers from. Switched off, the read alone, and only with telemetry on (the shadow's line).
local function rowTick(bot, reads, on)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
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
        m.tally = {}
    end
    if m.prev ~= nil and Decider.Closed(bot, NAME, m.prev.key) then
        m.prev = nil
    end
    if on then
        noteNear(bot, reads)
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
    m.tally[r.v.why] = (m.tally[r.v.why] or 0) + 1
end
--- The row's `wants`, with no side effects (it answers from the memo `rowTick` keeps): the target while a trip runs; the line of a slot
-- that ended unstarted (`close`, with the reason its best answer stopped at; `late`, so a refusal by acceptance is logged in its place);
-- else the open slot's answer: a start when the rule says go, a `hold` while it only waits for the minute mark, nothing otherwise. As a
-- shadow: the ended slot's line, or the open slot's at the moment the row would leave.
local function rowWants(bot, _reads, shadow)
    local pid = bot:GetPlayerID()
    local cur = running[pid]
    if cur ~= nil then
        return {tgt = "camp:" .. tostring(cur.p.c.spawner.idx)}
    end
    local m = memos[pid]
    if m == nil then
        return nil
    end
    if m.prev ~= nil and not Decider.Closed(bot, NAME, m.prev.key) then
        return {line = lineOf(m.prev, m.prevTally, m.prev.v.go and "refused" or m.prev.v.why, true)}
    end
    local r = m.cur
    if r == nil or r.key ~= m.key or r.key == m.blockKey or DotaTime() - r.at > ____exports.SETTINGS.Stale or Decider.Closed(bot, NAME, r.key) then
        return nil
    end
    if dist2(
        bot:GetLocation(),
        r
    ) > ____exports.SETTINGS.Moved then
        return nil
    end
    if not r.v.go then
        return shadow ~= true and r.v.why == "mark" and ({line = lineOf(
            r,
            m.tally,
            nil,
            nil,
            r.v.why
        )}) or nil
    end
    if shadow == true then
        return {line = lineOf(r, m.tally)}
    end
    if Tasks.Jobs() == nil or r.best == nil then
        return nil
    end
    return {
        tgt = "camp:" .. tostring(r.best.c.spawner.idx),
        at = Camps.BoxCenter(r.best.c.spawner),
        secs = r.v.away,
        guard = true,
        watch = 1,
        line = lineOf(r, m.tally),
        data = r
    }
end
--- The mode the decider hosts its rows in: the engine steps the trip's task under it.
HOST = BotMode.Farm
--- The row's `begin`: starts the trip its offer carries; the decider writes the slot's line, with the attempt id set here.
local function rowBegin(bot, offer)
    local pid = bot:GetPlayerID()
    local r = offer.data
    if r == nil or r.best == nil then
        return false
    end
    local p = r.best
    local now = DotaTime()
    local hp = hpShare(bot)
    local t = {
        r = r,
        p = p,
        left = now,
        host = HOST,
        deadline = now + p.v.walk + math.max(p.plan.secs * ____exports.SETTINGS.LateMul, p.plan.secs + ____exports.SETTINGS.LateMin),
        hp0 = hp,
        mp0 = manaShare(bot),
        lh0 = bot:GetLastHits(),
        hpMin = hp,
        maxN = 0,
        mpSpent = 0,
        cuts = 0,
        cutsec = 0
    }
    local ok = Tasks.Start(
        bot,
        {
            name = NAME,
            host = HOST,
            preemptAfter = ____exports.SETTINGS.RideCut,
            stallAfter = ____exports.SETTINGS.RideCut + 2,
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
    local m = memoOf(pid)
    m.best = nil
    m.prev = nil
    m.cur = nil
    m.blockKey = r.key
    running[pid] = t
    jobLine(bot, t, "start", "trigger")
    return true
end
--- The row's verb: one frame of the trip; true once it has ended.
local function rowStep(bot)
    Tasks.Step(bot, HOST)
    return running[bot:GetPlayerID()] == nil
end
--- The hold of the phase the running trip is in (`PHASES`), asked each decider round; the walk's until the verb has labelled one, hard with none running.
local function rowSoft(bot)
    local t = running[bot:GetPlayerID()]
    return t ~= nil and holdOf(t.phase or "go") == "soft"
end
--- The decider's row (registered in index.ts below the creep row, as the trip table orders it).
____exports.ROW = {
    name = NAME,
    switch = "FarmLoop",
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
