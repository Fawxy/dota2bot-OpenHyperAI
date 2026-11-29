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
-- End of Lua Library inline imports
local ____exports = {}
local dist, reachOn, onHero, seen, theirCreeps, start, windup, towersNear, towerGap, ownDue, readMeetSteps, FROM, MEET_STEPS
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local DamageType = ____dota.DamageType
local UnitType = ____dota.UnitType
local AggroOffer = require(GetScriptDirectory().."/FunLib/humaniser/aggro_offer")
local ____creep_offer = require(GetScriptDirectory().."/FunLib/humaniser/creep_offer")
local AttackCycle = ____creep_offer.AttackCycle
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local LaneHits = require(GetScriptDirectory().."/FunLib/humaniser/lane_hits")
local LaneOffers = require(GetScriptDirectory().."/FunLib/humaniser/lane_offers")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local SafeGather = require(GetScriptDirectory().."/FunLib/humaniser/safe_gather")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
--- The nearest fighting and idle creep of theirs to `p` (math.huge for none).
function ____exports.Nearest(p, creeps)
    local f = math.huge
    local i = math.huge
    for ____, c in ipairs(creeps) do
        local d = dist(p, c)
        if c.fight then
            if d < f then
                f = d
            end
        elseif d < i then
            i = d
        end
    end
    return {fight = f, idle = i}
end
--- Whether an attack order on a hero given at `p` draws none of their creeps, each bar raised by `margin` (default 0).
function ____exports.Clear(p, creeps, margin)
    local n = ____exports.Nearest(p, creeps)
    local m = margin or 0
    return n.fight > AggroOffer.SETTINGS.Drawn + ____exports.SETTINGS.FightMargin + m and n.idle > AggroOffer.SETTINGS.DrawnIdle + m
end
--- Stage 1's spot: the nearest candidate within `Step` that passes every place check, then the one nearest the enemy; undefined for none.
function ____exports.PickSpot(s)
    local best
    do
        local r = 0
        while r <= ____exports.SETTINGS.Step do
            local n = r == 0 and 1 or ____exports.SETTINGS.Angles
            do
                local a = 0
                while a < n do
                    do
                        local __continue12
                        repeat
                            local x = s.hero.x + math.cos(2 * math.pi * a / n) * r
                            local y = s.hero.y + math.sin(2 * math.pi * a / n) * r
                            local p = {x = x, y = y}
                            local d = dist(p, s.enemy)
                            if d > s.reach + ____exports.SETTINGS.WalkIn - ____exports.SETTINGS.Arrive or d < s.theirReach + ____exports.SETTINGS.Safe then
                                __continue12 = true
                                break
                            end
                            if not ____exports.Clear(p, s.creeps, ____exports.SETTINGS.Arrive) then
                                __continue12 = true
                                break
                            end
                            local own = false
                            for ____, c in ipairs(s.own) do
                                if dist(p, c) <= ____exports.SETTINGS.OwnNear then
                                    own = true
                                end
                            end
                            if not own then
                                __continue12 = true
                                break
                            end
                            local tower = false
                            for ____, t in ipairs(s.towers) do
                                if dist(p, t) < t.reach + ____exports.SETTINGS.TowerMargin then
                                    tower = true
                                end
                            end
                            if tower then
                                __continue12 = true
                                break
                            end
                            if s.passable ~= nil and not s.passable(p) then
                                __continue12 = true
                                break
                            end
                            if best == nil or r < best.step or r == best.step and d < best.d then
                                best = {x = x, y = y, step = r, d = d}
                            end
                            __continue12 = true
                        until true
                        if not __continue12 then
                            break
                        end
                    end
                    a = a + 1
                end
            end
            if best ~= nil then
                return best
            end
            r = r + ____exports.SETTINGS.Ring
        end
    end
    return best
end
--- Their hero's last-hit place on our creep: where it stands now when already within its reach of it, else on the line from the creep to it at that reach.
function ____exports.LastHitPlace(creep, enemy, reach)
    local d = dist(creep, enemy)
    if d <= reach or d == 0 then
        return {x = enemy.x, y = enemy.y}
    end
    return {x = creep.x + (enemy.x - creep.x) / d * reach, y = creep.y + (enemy.y - creep.y) / d * reach}
end
--- The meet's times, seconds from now: the prime, so our first swing lands `lead` before their last hit after the walk in from the spot
-- (`walkIn`), and the start, the walk to the spot (`walkSpot`) before it (the late start). A start passed by at most `late` goes now;
-- undefined when it passed longer ago.
function ____exports.MeetTimes(lastHit, lead, walkSpot, walkIn, late)
    local prime = lastHit - lead - walkIn
    local start = prime - walkSpot
    if start < -(late or 0) then
        return nil
    end
    if start < 0 then
        return {prime = walkSpot, start = 0}
    end
    return {prime = prime, start = start}
end
function reachOn(a, b)
    return Tasks.Verbs().attackReach(a, b)
end
function onHero(bot)
    local tg = bot:GetAttackTarget()
    return tg ~= nil and tg ~= nil and tg:IsHero() and tg:GetTeam() ~= bot:GetTeam()
end
function seen(e)
    return not e:IsNull() and e:IsAlive() and e:CanBeSeen()
end
function theirCreeps(bot)
    local team = bot:GetTeam()
    local out = {}
    for ____, c in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.Radius, true) or ({})) do
        do
            local __continue45
            repeat
                if not c:IsAlive() then
                    __continue45 = true
                    break
                end
                local at = c:GetLocation()
                if at == nil or at == nil then
                    __continue45 = true
                    break
                end
                local tg = c:GetAttackTarget()
                out[#out + 1] = {
                    x = at.x,
                    y = at.y,
                    fight = tg ~= nil and tg ~= nil and tg:GetTeam() == team
                }
                __continue45 = true
            until true
            if not __continue45 then
                break
            end
        end
    end
    return out
end
function start(bot, now)
    if not FROM[bot:GetActiveMode()] or Tasks.Running(bot) ~= nil or onHero(bot) then
        return nil
    end
    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then
        return nil
    end
    local loc = bot:GetLocation()
    local hero = {x = loc.x, y = loc.y}
    local enemy
    local ed = math.huge
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue68
            repeat
                if not seen(e) or e:IsIllusion() or e:GetTeam() == bot:GetTeam() then
                    __continue68 = true
                    break
                end
                local d = dist(
                    hero,
                    e:GetLocation()
                )
                if d < ed then
                    ed = d
                    enemy = e
                end
                __continue68 = true
            until true
            if not __continue68 then
                break
            end
        end
    end
    if enemy == nil then
        return nil
    end
    local reach = reachOn(bot, enemy)
    local theirReach = reachOn(enemy, bot)
    if ed > reach + ____exports.SETTINGS.WalkIn + ____exports.SETTINGS.Step then
        return nil
    end
    local eAt = enemy:GetLocation()
    local creeps = theirCreeps(bot)
    local own = {}
    local mine = bot:GetNearbyLaneCreeps(____exports.SETTINGS.Radius, false) or ({})
    local lure = false
    for ____, c in ipairs(mine) do
        do
            local __continue74
            repeat
                if not c:IsAlive() then
                    __continue74 = true
                    break
                end
                local at = c:GetLocation()
                if at == nil or at == nil then
                    __continue74 = true
                    break
                end
                own[#own + 1] = {x = at.x, y = at.y}
                if c:GetHealth() < ____exports.SETTINGS.LureHp * c:GetMaxHealth() and dist(at, eAt) <= reachOn(enemy, c) + ____exports.SETTINGS.Lure then
                    lure = true
                end
                __continue74 = true
            until true
            if not __continue74 then
                break
            end
        end
    end
    local towers = towersNear(bot)
    local function passable(p)
        return IsLocationPassable(Vector(p.x, p.y, loc.z))
    end
    local spot = ____exports.PickSpot({
        hero = hero,
        enemy = {x = eAt.x, y = eAt.y},
        reach = reach,
        theirReach = theirReach,
        creeps = creeps,
        own = own,
        towers = towers,
        passable = passable
    })
    if spot == nil then
        return nil
    end
    local soon = ownDue(bot, ____exports.SETTINGS.Quiet)
    if soon ~= nil and soon < ____exports.SETTINGS.Quiet then
        return nil
    end
    local danger = SafeGather.At(
        bot,
        Vector(spot.x, spot.y, loc.z),
        {remember = false, passive = true}
    ).level
    if danger == "deadly" then
        return nil
    end
    local speed = math.max(
        100,
        bot:GetCurrentMovementSpeed()
    )
    return {
        t0 = now,
        lane = bot:GetAssignedLane(),
        spot = spot,
        enemy = enemy,
        epid = enemy:GetPlayerID(),
        reach = reach,
        theirReach = theirReach,
        walk = spot.step / speed,
        speed = speed,
        cycle = AttackCycle(bot),
        near0 = ____exports.Nearest(spot, creeps),
        lure = lure,
        due = soon,
        mode = HDebug.ModeName(bot:GetActiveMode()),
        hp = bot:GetHealth() / math.max(
            1,
            bot:GetMaxHealth()
        ),
        tw = towerGap(spot, towers),
        danger = danger,
        from = hero,
        inSecs = 0,
        hits = 0,
        nextSwing = 0,
        realHit = false
    }
end
function windup(u)
    local w = u
    if w.GetAttackPoint == nil or w.GetSecondsPerAttack == nil then
        return 0.3
    end
    return w:GetAttackPoint() * w:GetSecondsPerAttack()
end
function towersNear(bot)
    local hull = bot:GetBoundingRadius()
    local towers = {}
    for ____, t in ipairs(bot:GetNearbyTowers(AggroOffer.SETTINGS.TowerRadius, true) or ({})) do
        do
            local __continue86
            repeat
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue86 = true
                    break
                end
                towers[#towers + 1] = {
                    x = at.x,
                    y = at.y,
                    reach = WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) + hull
                }
                __continue86 = true
            until true
            if not __continue86 then
                break
            end
        end
    end
    return towers
end
function towerGap(p, towers)
    local tw
    for ____, t in ipairs(towers) do
        local g = dist(p, t) - t.reach
        if tw == nil or g < tw then
            tw = g
        end
    end
    return tw
end
function ownDue(bot, within)
    local soon
    local denies = Ours.On("CreepDeny")
    local hits = Ours.On("LaneCreeps")
    local offers = Tasks.Verbs().laneTargets(bot, {radius = LaneHits.READER_RADIUS, within = within})
    for ____, t in ipairs(offers) do
        do
            local __continue94
            repeat
                if t.kind == "prehit" or not LaneOffers.Reachable(t) then
                    __continue94 = true
                    break
                end
                if t.kind == "deny" and not denies or t.kind == "lasthit" and not hits then
                    __continue94 = true
                    break
                end
                if soon == nil or t.due < soon then
                    soon = t.due
                end
                __continue94 = true
            until true
            if not __continue94 then
                break
            end
        end
    end
    return soon
end
function readMeetSteps(bot, now)
    local rank = {}
    do
        local i = 0
        while i < #MEET_STEPS do
            rank[MEET_STEPS[i + 1]] = i
            i = i + 1
        end
    end
    local far = "gate"
    local function at(s)
        if rank[s] > rank[far] then
            far = s
        end
    end
    if not FROM[bot:GetActiveMode()] or Tasks.Running(bot) ~= nil or onHero(bot) then
        return {step = far}
    end
    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then
        return {step = far}
    end
    local verbs = Tasks.Verbs()
    if verbs == nil then
        return {step = far}
    end
    local loc = bot:GetLocation()
    local hero = {x = loc.x, y = loc.y}
    local enemies = {}
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        if seen(e) and not e:IsIllusion() and e:GetTeam() ~= bot:GetTeam() and dist(
            hero,
            e:GetLocation()
        ) <= ____exports.SETTINGS.Radius then
            enemies[#enemies + 1] = e
        end
    end
    if #enemies == 0 then
        return {step = far}
    end
    at("enemy")
    local speed = math.max(
        100,
        bot:GetCurrentMovementSpeed()
    )
    local creeps = theirCreeps(bot)
    local towers = towersNear(bot)
    local function passable(p)
        return IsLocationPassable(Vector(p.x, p.y, loc.z))
    end
    local best
    for ____, r in ipairs(LaneHits.Read(
        bot:GetTeam(),
        bot:GetAssignedLane()
    )) do
        do
            local __continue118
            repeat
                if not r.own or not r.creep:IsAlive() then
                    __continue118 = true
                    break
                end
                local cAt = r.creep:GetLocation()
                if dist(hero, cAt) > ____exports.SETTINGS.Radius then
                    __continue118 = true
                    break
                end
                at("rows")
                local enemy
                local ed = math.huge
                for ____, e in ipairs(enemies) do
                    local d = dist(
                        cAt,
                        e:GetLocation()
                    )
                    if d < ed then
                        ed = d
                        enemy = e
                    end
                end
                if enemy == nil then
                    __continue118 = true
                    break
                end
                local eReach = reachOn(enemy, r.creep)
                local hit = r.creep:GetActualIncomingDamage(
                    enemy:GetAttackDamage(),
                    DamageType.Physical
                )
                local lh
                if verbs.forecastHp(r.forecast, 0) <= hit then
                    lh = 0
                else
                    for ____, h in ipairs(r.forecast.hits) do
                        if lh == nil and verbs.forecastHp(r.forecast, h.t) <= hit then
                            lh = h.t
                        end
                    end
                end
                if lh == nil then
                    __continue118 = true
                    break
                end
                at("lh")
                local eSpeed = math.max(
                    100,
                    enemy:GetCurrentMovementSpeed()
                )
                if math.max(0, ed - eReach) / eSpeed > lh + ____exports.SETTINGS.Late then
                    __continue118 = true
                    break
                end
                at("coming")
                local eAt = enemy:GetLocation()
                local place = ____exports.LastHitPlace({x = cAt.x, y = cAt.y}, {x = eAt.x, y = eAt.y}, eReach)
                local reach = reachOn(bot, enemy)
                local theirReach = reachOn(enemy, bot)
                local own = {{x = cAt.x, y = cAt.y}}
                local spot = ____exports.PickSpot({
                    hero = hero,
                    enemy = place,
                    reach = reach,
                    theirReach = theirReach,
                    creeps = creeps,
                    own = own,
                    towers = towers,
                    passable = passable
                })
                if spot == nil then
                    __continue118 = true
                    break
                end
                at("spot")
                local walk = spot.step / speed
                local walkIn = math.max(
                    0,
                    dist(spot, place) - reach
                ) / speed
                local lead = windup(enemy) + ____exports.SETTINGS.Lead + windup(bot)
                local tm = ____exports.MeetTimes(
                    lh,
                    lead,
                    walk,
                    walkIn,
                    ____exports.SETTINGS.Late
                )
                if tm == nil then
                    __continue118 = true
                    break
                end
                at("late")
                if best ~= nil and best.meet.startAt <= now + tm.start then
                    __continue118 = true
                    break
                end
                best = {
                    t0 = now,
                    lane = bot:GetAssignedLane(),
                    spot = spot,
                    enemy = enemy,
                    epid = enemy:GetPlayerID(),
                    reach = reach,
                    theirReach = theirReach,
                    walk = walk,
                    speed = speed,
                    cycle = AttackCycle(bot),
                    near0 = ____exports.Nearest(spot, creeps),
                    lure = true,
                    mode = HDebug.ModeName(bot:GetActiveMode()),
                    hp = bot:GetHealth() / math.max(
                        1,
                        bot:GetMaxHealth()
                    ),
                    tw = towerGap(spot, towers),
                    danger = "",
                    from = hero,
                    inSecs = 0,
                    hits = 0,
                    nextSwing = 0,
                    realHit = false,
                    meet = {
                        creep = r.creep,
                        place = place,
                        lastHitAt = now + lh,
                        primeAt = now + tm.prime,
                        startAt = now + tm.start
                    }
                }
                __continue118 = true
            until true
            if not __continue118 then
                break
            end
        end
    end
    if best == nil then
        return {step = far}
    end
    local window = best.meet.primeAt - now + AggroOffer.SETTINGS.Cooldown
    local soon = ownDue(bot, window)
    if soon ~= nil and soon < window then
        return {step = far}
    end
    at("own")
    best.due = soon
    local danger = SafeGather.At(
        bot,
        Vector(best.spot.x, best.spot.y, loc.z),
        {remember = false, passive = true}
    ).level
    if danger == "deadly" then
        return {step = far}
    end
    at("danger")
    best.danger = danger
    at("ok")
    return {step = far, plan = best}
end
____exports.SETTINGS = {
    Every = 0.2,
    Step = 300,
    Ring = 100,
    Angles = 16,
    WalkIn = 300,
    Safe = 100,
    OwnNear = 800,
    TowerMargin = 100,
    FightMargin = 300,
    Arrive = 50,
    Quiet = 3,
    Lure = 300,
    LureHp = 0.5,
    Radius = 1600,
    Lead = 0.2,
    Book = 1,
    Wait = 0.6,
    Late = 0.3
}
FROM = {[BotMode.None] = true, [BotMode.Laning] = true, [BotMode.Farm] = true}
--- One step of the virtual hero's chase: `move` world units from `h` towards `e`, stopping at `reach` from it.
function ____exports.Chase(h, e, reach, move)
    local d = dist(h, e)
    if d <= reach or d == 0 then
        return h
    end
    local m = math.min(move, d - reach)
    return {x = h.x + (e.x - h.x) / d * m, y = h.y + (e.y - h.y) / d * m}
end
local open = {}
local readAt = {}
function ____exports.ResetCache()
    for k in pairs(open) do
        open[k] = nil
    end
    for k in pairs(readAt) do
        readAt[k] = nil
    end
end
local function due(pid, now)
    local n = math.floor((now + pid % 2 * (____exports.SETTINGS.Every / 2)) / ____exports.SETTINGS.Every + 0.000001)
    if readAt[pid] == n then
        return false
    end
    readAt[pid] = n
    return true
end
local function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
local function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
local function whole(x)
    local ____temp_0
    if x == nil or x == math.huge then
        ____temp_0 = nil
    else
        ____temp_0 = math.floor(x + 0.5)
    end
    return ____temp_0
end
local function line(bot, c, fate)
    local now = DotaTime()
    local me = bot:GetLocation()
    local task = Tasks.Running(bot)
    local ____Telemetry_Event_5 = Telemetry.Event
    local ____array_4 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"kind", "harass"},
        {"go", 0},
        {"want", 1},
        {"why", "off"},
        {"src", "shadow"},
        {"lane", c.lane},
        {
            "slot",
            r1(c.t0)
        },
        {"hep", c.epid},
        {"hft", fate},
        {"hst", c.spot.step},
        {
            "walk",
            r2(c.walk)
        },
        {
            "hed",
            whole(c.spot.d)
        },
        {
            "hrc",
            whole(c.reach)
        },
        {
            "hre",
            whole(c.theirReach)
        },
        {
            "hcf",
            whole(c.near0.fight)
        },
        {
            "hci",
            whole(c.near0.idle)
        },
        {"hlu", c.lure and 1 or 0},
        {
            "hdue",
            c.due ~= nil and r1(c.due) or nil
        },
        {"mode", c.mode},
        {
            "hhp",
            r2(c.hp)
        },
        {
            "htw",
            whole(c.tw)
        },
        {"hdl", c.danger},
        {
            "hpt",
            c.primeAt ~= nil and r1(c.primeAt - c.t0) or nil
        }
    )
    local ____temp_1
    if c.near1 ~= nil then
        ____temp_1 = whole(c.near1.fight)
    else
        ____temp_1 = nil
    end
    __TS__SparseArrayPush(____array_4, {"hpf", ____temp_1})
    local ____temp_2
    if c.near1 ~= nil then
        ____temp_2 = whole(c.near1.idle)
    else
        ____temp_2 = nil
    end
    __TS__SparseArrayPush(
        ____array_4,
        {"hpi", ____temp_2},
        {
            "hpe",
            whole(c.pe)
        },
        {
            "hin",
            c.inAt ~= nil and c.primeAt ~= nil and r1(c.inAt - c.primeAt) or nil
        },
        {
            "hir",
            c.primeAt ~= nil and r1(c.inSecs) or nil
        },
        {"hhit", c.primeAt ~= nil and c.hits or nil},
        {"hrh", c.realHit and 1 or 0},
        {
            "hrm",
            HDebug.ModeName(bot:GetActiveMode())
        },
        {"hrt", task ~= nil and task.name or nil}
    )
    local ____temp_3
    if me ~= nil and me ~= nil then
        ____temp_3 = whole(dist(me, c.from))
    else
        ____temp_3 = nil
    end
    __TS__SparseArrayPush(
        ____array_4,
        {"hmv", ____temp_3},
        {
            "hlen",
            r1(now - c.t0)
        }
    )
    ____Telemetry_Event_5(
        "choice",
        {__TS__SparseArraySpread(____array_4)}
    )
end
local function close(bot, pid, fate)
    local c = open[pid]
    if c == nil then
        return
    end
    open[pid] = nil
    line(bot, c, fate)
end
--- Stage 1, the go rule's first bound (worth starting): the hero's situation, the nearest enemy hero it sees and a spot pass, else
-- undefined. The shadow's cycle and the harass row's offer both start from it.
function ____exports.ReadNow(bot)
    return start(
        bot,
        DotaTime()
    )
end
--- Stage 2, the go rule's second bound (still possible), asked again at the hero's place when it reaches the spot: undefined when
-- the prime may go, else the first failed check: `gone` (the enemy dead or unseen), `filled` (their creeps would be drawn), `left`
-- (the enemy beyond our reach plus the walk-in), `danger` (deadly there). A meet asks the reach on their last-hit place while our
-- creep lives; once it has died (their hit landed) the enemy's own place, as the general read's, to catch the walk back (rig r8).
function ____exports.Recheck(bot, p)
    if not seen(p.enemy) then
        return "gone"
    end
    local loc = bot:GetLocation()
    local here = {x = loc.x, y = loc.y}
    if not ____exports.Clear(
        here,
        theirCreeps(bot)
    ) then
        return "filled"
    end
    local alive = p.meet ~= nil and not p.meet.creep:IsNull() and p.meet.creep:IsAlive()
    if p.meet ~= nil and alive then
        if dist(here, p.meet.place) > p.reach + ____exports.SETTINGS.WalkIn or dist(
            p.enemy:GetLocation(),
            p.meet.place
        ) > ____exports.SETTINGS.Lure then
            return "left"
        end
    elseif dist(
        here,
        p.enemy:GetLocation()
    ) > p.reach + ____exports.SETTINGS.WalkIn then
        return "left"
    end
    if SafeGather.At(bot, loc, {remember = false, passive = true}).level == "deadly" then
        return "danger"
    end
    return nil
end
--- The nearest fighting and idle creep of theirs to the hero's place (math.huge for none).
function ____exports.NearestTo(bot)
    local loc = bot:GetLocation()
    return ____exports.Nearest(
        {x = loc.x, y = loc.y},
        theirCreeps(bot)
    )
end
--- Whether the hero is attacking an enemy hero now.
function ____exports.OnHero(bot)
    return onHero(bot)
end
--- Whether the unit is alive and seen.
function ____exports.Seen(u)
    return seen(u)
end
--- The harass row is on for this hero's team (Ours.Team scopes it).
function ____exports.RowOn()
    return Ours.On("LaneHarass")
end
--- A hero the row may act for: a bot whose position the trip table lets act on a `harass` row.
function ____exports.MayOffer(bot)
    return bot:IsBot() and TripTable.Does(
        "harass",
        LaneConfig.PositionOf(bot)
    )
end
MEET_STEPS = {
    "gate",
    "enemy",
    "rows",
    "lh",
    "coming",
    "spot",
    "late",
    "own",
    "danger",
    "ok"
}
local ProbeEvery = 30
local probe = {}
local function reached(bot, step)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local p = probe[pid]
    if p == nil then
        p = {at = now, n = {}}
        probe[pid] = p
    end
    p.n[step] = (p.n[step] or 0) + 1
    if now - p.at < ProbeEvery then
        return
    end
    local fields = {{"pid", pid}}
    for ____, k in ipairs(MEET_STEPS) do
        fields[#fields + 1] = {k, p.n[k] or 0}
    end
    Telemetry.Event("meet_probe", fields)
    probe[pid] = nil
end
local function readMeet(bot, now)
    local c = readMeetSteps(bot, now)
    if Telemetry.IsEnabled() then
        reached(bot, c.step)
    end
    return c.plan
end
--- The meet's stage 1 now (the punish's first read), else undefined.
function ____exports.ReadMeet(bot)
    return readMeet(
        bot,
        DotaTime()
    )
end
--- Stages 2 and 3 for an open cycle, each frame the shadow runs; closes it with its fate.
local function advance(bot, pid, c, now)
    if onHero(bot) then
        c.realHit = true
    end
    if not bot:IsAlive() then
        return close(bot, pid, "dead")
    end
    if bot:GetActiveMode() == BotMode.Retreat then
        return close(bot, pid, "retreat")
    end
    if not seen(c.enemy) then
        return close(bot, pid, "gone")
    end
    local eAt = c.enemy:GetLocation()
    local e = {x = eAt.x, y = eAt.y}
    if c.primeAt == nil then
        if now < c.t0 + c.walk then
            return
        end
        local creeps = theirCreeps(bot)
        c.near1 = ____exports.Nearest(c.spot, creeps)
        c.pe = dist(c.spot, e)
        if not ____exports.Clear(c.spot, creeps) then
            return close(bot, pid, "filled")
        end
        if c.pe > c.reach + ____exports.SETTINGS.WalkIn then
            return close(bot, pid, "left")
        end
        c.primeAt = now
        c.h = {x = c.spot.x, y = c.spot.y}
        c.last = now
        return
    end
    local dt = now - c.last
    c.last = now
    c.h = ____exports.Chase(c.h, e, c.reach, c.speed * dt)
    if dist(c.h, e) <= c.reach + 1 then
        if c.inAt == nil then
            c.inAt = now
        end
        c.inSecs = c.inSecs + dt
        if now >= c.nextSwing then
            c.hits = c.hits + 1
            c.nextSwing = now + c.cycle
        end
    end
    if now >= c.primeAt + AggroOffer.SETTINGS.Cooldown then
        close(bot, pid, c.hits > 0 and "ok" or "noreach")
    end
end
--- The shadow's step: every frame for an open cycle, every `Every` for a new one. Reads and logs; nothing is ordered.
function ____exports.Shadow(bot)
    if not Telemetry.IsEnabled() or not bot:IsBot() then
        return
    end
    if ____exports.RowOn() and ____exports.MayOffer(bot) then
        return
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local c = open[pid]
    if c ~= nil then
        if Drill.Held(bot) or not LaneConfig.InLaningPhase() or Tasks.Verbs() == nil then
            return close(bot, pid, "ended")
        end
        advance(bot, pid, c, now)
        return
    end
    if not due(pid, now) or not bot:IsAlive() or Drill.Held(bot) or not LaneConfig.InLaningPhase() or Tasks.Verbs() == nil then
        return
    end
    local n = start(bot, now)
    if n ~= nil then
        open[pid] = n
    end
end
return ____exports
