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
local r1, r2, dist, walkFields, valueFields, spellFields, rowOf, heightAt, towersOf, ownTowersOf, creepsOf, enemiesOf, race, snapshot, spellAnswers, velocityOf, movingOf, moversOf, othersOf, spellsOf, answersOf, partsOf, candidate, parts, rowLead, LANES
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local Lane = ____dota.Lane
local UnitType = ____dota.UnitType
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local LaneHits = require(GetScriptDirectory().."/FunLib/humaniser/lane_hits")
local LaneOffers = require(GetScriptDirectory().."/FunLib/humaniser/lane_offers")
local LaneRead = require(GetScriptDirectory().."/FunLib/humaniser/lane_read")
local Offer = require(GetScriptDirectory().."/FunLib/humaniser/offer")
local SpellReady = require(GetScriptDirectory().."/FunLib/humaniser/spell_ready")
local SpellSecure = require(GetScriptDirectory().."/FunLib/humaniser/spell_secure")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
--- Where the hero's attack on the creep starts without a move: the engine's `attackReach` (attack range and both hulls), the one
-- fact the engine's walk and last-hit verb, this read and the row all use (ARCHITECTURE.md rule 1).
function ____exports.Reach(bot, creep)
    return Tasks.Verbs().attackReach(bot, creep)
end
--- The unit's attack cycle (s, `GetSecondsPerAttack`); 1 where the handle has none.
function ____exports.AttackCycle(u)
    local ____this_1
    ____this_1 = u
    local ____opt_0 = ____this_1.GetSecondsPerAttack
    return ____opt_0 and ____opt_0(____this_1) or 1
end
--- laneTargets' `within` for the hero: the engine's default 1 s, or one own attack cycle when longer, so a creep is offered by
-- the time the creep row may go on it (it goes once due within the walk plus one cycle, creep_row.ts `Due`). For a hero the row acts
-- on, also the row's own lead when that is longer (`SetRow`'s `lead`, creep_row.ts `EarlyLead`); a hero it is off for asks as before.
function ____exports.Within(bot)
    return math.max(
        1,
        ____exports.AttackCycle(bot),
        rowLead == nil and 0 or rowLead(bot)
    )
end
function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
function walkFields(o)
    local w = o.w
    if w == nil then
        return {}
    end
    local ____array_12 = __TS__SparseArrayNew(
        {"wk", w.go and 1 or 0},
        {
            "wf",
            o.wFrom ~= nil and r1(o.wFrom - o.first) or nil
        }
    )
    local ____w_go_9
    if w.go then
        ____w_go_9 = nil
    else
        ____w_go_9 = w.why
    end
    __TS__SparseArrayPush(
        ____array_12,
        {"ww", ____w_go_9},
        {
            "wg",
            w.secs ~= nil and r2(w.secs) or nil
        },
        {"wz", w.also}
    )
    local ____temp_10
    if w.both == nil then
        ____temp_10 = nil
    else
        ____temp_10 = w.both and 1 or 0
    end
    __TS__SparseArrayPush(____array_12, {"wb", ____temp_10}, {"wn", w.spell}, {"wc", w.cover})
    local ____temp_11
    if w.over == nil then
        ____temp_11 = nil
    else
        ____temp_11 = w.over and 1 or 0
    end
    __TS__SparseArrayPush(____array_12, {"wp", ____temp_11})
    return {__TS__SparseArraySpread(____array_12)}
end
function valueFields(o)
    local v = o.v
    if v == nil then
        return {}
    end
    local ____temp_14 = {"vk", v.go and 1 or 0}
    local ____temp_15 = {
        "va",
        o.vFrom ~= nil and r1(o.vFrom - o.first) or nil
    }
    local ____v_go_13
    if v.go then
        ____v_go_13 = nil
    else
        ____v_go_13 = v.why
    end
    return {
        ____temp_14,
        ____temp_15,
        {"vw", ____v_go_13},
        {"vc", v.cell},
        {"vad", v.added and 1 or 0},
        {
            "vgd",
            math.floor(v.gold + 0.5)
        },
        {"vgs", v.gs},
        {
            "vp",
            r2(v.p)
        },
        {
            "vv",
            v.gain ~= nil and r1(v.gain) or nil
        },
        {
            "vb",
            v.bar ~= nil and r1(v.bar) or nil
        },
        {
            "vm",
            v.left ~= nil and r2(v.left) or nil
        },
        {"vt", v.tower and 1 or 0},
        {"vs", v.spell},
        {
            "vsm",
            v.mana ~= nil and math.floor(v.mana + 0.5) or nil
        }
    }
end
function spellFields(o)
    local p = o.sp
    if p == nil then
        return {}
    end
    local kill = o.spFrom ~= nil
    return {
        {"sp", p.name},
        {"sx", p.shape},
        {"sy", p.key and "k" or "d"},
        {"sk", kill and 1 or 0},
        {
            "sa",
            kill and r1(o.spFrom - o.first) or nil
        },
        {
            "sw",
            kill and o.spTo ~= nil and r1(o.spTo - o.spFrom) or nil
        },
        {
            "sg",
            math.floor(p.gap + 0.5)
        },
        {
            "sl",
            r2(p.land)
        },
        {
            "sd",
            math.floor(p.taken + 0.5)
        },
        {
            "sf",
            math.floor(p.hp + 0.5)
        },
        {
            "sm",
            math.floor(p.mana + 0.5)
        },
        {
            "sr",
            math.floor(p.over + 0.5)
        },
        {
            "sc",
            r1(p.cd)
        },
        {"sz", p.also},
        {"sn", p.n},
        {"sq", p.geom},
        {
            "sv",
            p.off ~= nil and math.floor(p.off + 0.5) or nil
        },
        {"so", p.others},
        {"su", p.centre}
    }
end
function rowOf(bot, creep)
    local team = bot:GetTeam()
    local own = bot:GetAssignedLane()
    local first = LaneHits.Of(team, own, creep)
    if first ~= nil then
        return first
    end
    for ____, lane in ipairs(LANES) do
        do
            local __continue34
            repeat
                if lane == own then
                    __continue34 = true
                    break
                end
                local r = LaneHits.Of(team, lane, creep)
                if r ~= nil then
                    return r
                end
                __continue34 = true
            until true
            if not __continue34 then
                break
            end
        end
    end
    return nil
end
function heightAt(x, y)
    local ok, h = pcall(
        GetHeightLevel,
        Vector(x, y, 0)
    )
    return ok and type(h) == "number" and h or nil
end
function towersOf(bot, f)
    if f.towers ~= nil then
        return f.towers
    end
    local out = {}
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.TowerRadius, true)) do
        do
            local __continue41
            repeat
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue41 = true
                    break
                end
                out[#out + 1] = {
                    x = at.x,
                    y = at.y,
                    reach = t:GetAttackRange() + t:GetBoundingRadius() + f.hull
                }
                __continue41 = true
            until true
            if not __continue41 then
                break
            end
        end
    end
    f.towers = out
    return out
end
function ownTowersOf(bot, f)
    if f.ownTowers ~= nil then
        return f.ownTowers
    end
    local out = {}
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.TowerRadius, false)) do
        do
            local __continue46
            repeat
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue46 = true
                    break
                end
                out[#out + 1] = {
                    x = at.x,
                    y = at.y,
                    reach = t:GetAttackRange() + t:GetBoundingRadius()
                }
                __continue46 = true
            until true
            if not __continue46 then
                break
            end
        end
    end
    f.ownTowers = out
    return out
end
function creepsOf(f)
    if f.creeps ~= nil then
        return f.creeps
    end
    local out = {}
    for ____, c in ipairs(f.enemyCreeps) do
        do
            local __continue51
            repeat
                local at = c:GetLocation()
                if at == nil or at == nil then
                    __continue51 = true
                    break
                end
                local ____this_17
                ____this_17 = c
                local ____opt_16 = ____this_17.GetSecondsPerAttack
                local spa = ____opt_16 and ____opt_16(____this_17) or 1
                out[#out + 1] = {
                    x = at.x,
                    y = at.y,
                    reach = c:GetAcquisitionRange() + c:GetBoundingRadius() + f.hull,
                    dps = c:GetAttackDamage() / math.max(spa, 0.1)
                }
                __continue51 = true
            until true
            if not __continue51 then
                break
            end
        end
    end
    f.creeps = out
    return out
end
function enemiesOf(f)
    if f.enemies ~= nil then
        return f.enemies
    end
    local out = {}
    local hs = {}
    local units = {}
    f.enemyUnits = units
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue56
            repeat
                if not e:IsAlive() or e:IsIllusion() or not e:CanBeSeen() then
                    __continue56 = true
                    break
                end
                local at = e:GetLocation()
                if at == nil or at == nil then
                    __continue56 = true
                    break
                end
                units[#units + 1] = e
                local ____at_x_20 = at.x
                local ____at_y_21 = at.y
                local ____temp_22 = e:GetPlayerID()
                local ____temp_23 = e:GetAttackRange()
                local ____temp_24 = e:GetBoundingRadius()
                local ____temp_25 = e:GetAttackDamage()
                local ____this_19
                ____this_19 = e
                local ____opt_18 = ____this_19.GetSecondsPerAttack
                out[#out + 1] = {
                    x = ____at_x_20,
                    y = ____at_y_21,
                    pid = ____temp_22,
                    range = ____temp_23,
                    hull = ____temp_24,
                    dmg = ____temp_25,
                    spa = ____opt_18 and ____opt_18(____this_19) or 1,
                    speed = e:GetCurrentMovementSpeed()
                }
                hs[#hs + 1] = (tostring(e:GetPlayerID()) .. ":") .. tostring(heightAt(at.x, at.y) or "-")
                __continue56 = true
            until true
            if not __continue56 then
                break
            end
        end
    end
    f.enemies = out
    f.enemyHeights = hs
    return out
end
function race(bot, creep)
    local row = rowOf(bot, creep)
    if row == nil then
        return {"none", nil}
    end
    local k = LaneHits.KillingHit(row)
    if k == nil then
        return {"none", nil}
    end
    if k.by == "tower" then
        return {"tower", k.t}
    end
    if k.by == "creep" then
        return {"creep", k.t}
    end
    local a = k.attacker
    if a == bot then
        return {"me", k.t}
    end
    return {
        a:GetTeam() == bot:GetTeam() and "mate" or "foe",
        k.t
    }
end
function snapshot(bot, f, t, slack, others)
    local creep = t.creep
    local at = creep:GetLocation()
    local spot = Offer.StandSpot(
        f.hero,
        at,
        ____exports.Reach(bot, creep)
    )
    local path = Offer.PathCost({
        from = f.hero,
        spot = spot,
        speed = f.speed,
        hull = f.hull,
        creeps = creepsOf(f),
        towers = towersOf(bot, f),
        enemies = enemiesOf(f)
    })
    local ed = 0
    local ein = 0
    local erc = 0
    local ert
    local md = bot:GetAttackDamage()
    local hull = creep:GetBoundingRadius()
    for ____, e in ipairs(enemiesOf(f)) do
        do
            local __continue67
            repeat
                local gap = dist(e, at) - (e.range + e.hull + hull)
                local reach = math.max(0, gap) / math.max(100, e.speed or 300)
                if e.dmg >= md and reach <= t.due then
                    erc = erc + 1
                    if ert == nil or reach < ert then
                        ert = reach
                    end
                end
                if gap > 0 then
                    __continue67 = true
                    break
                end
                ein = ein + 1
                if e.dmg > ed then
                    ed = e.dmg
                end
                __continue67 = true
            until true
            if not __continue67 then
                break
            end
        end
    end
    local kb, kt = unpack(parts.race(bot, creep))
    local otw = false
    for ____, tw in ipairs(ownTowersOf(bot, f)) do
        if dist(tw, at) <= tw.reach + hull then
            otw = true
            break
        end
    end
    local hs = f.enemyHeights or ({})
    return {
        walk = t.walk,
        due = t.due,
        dies = t.dies,
        slk = slack,
        hpp = bot:GetHealth() / math.max(
            bot:GetMaxHealth(),
            1
        ),
        mode = HDebug.ModeName(bot:GetActiveMode()),
        crhp = creep:GetHealth(),
        given = Offer.GivenUp(others, 2 * t.walk + LaneOffers.ARRIVE_SLACK),
        path = path,
        kb = kb,
        kt = kt,
        md = md,
        ed = ed,
        ein = ein,
        erc = erc,
        ert = ert,
        otw = otw,
        hh = heightAt(f.hero.x, f.hero.y),
        sh = heightAt(spot.x, spot.y),
        ch = heightAt(at.x, at.y),
        ra = bot:GetAttackRange(),
        enh = #hs > 0 and table.concat(hs, ";") or nil
    }
end
function spellAnswers(bot, f, creep)
    local cs = f.spells
    local answers = {}
    if #cs.spells == 0 then
        return answers
    end
    local verbs = Tasks.Verbs()
    local at = creep:GetLocation()
    local d = dist(f.hero, at)
    local turn = verbs.turnTime(bot, creep)
    local hpNow = creep:GetHealth()
    local mana = bot:GetMana()
    if f.foes == nil then
        local foes = {}
        for ____, e in ipairs(enemiesOf(f)) do
            foes[#foes + 1] = {x = e.x, y = e.y, hull = e.hull}
        end
        f.foes = foes
    end
    local timings = {}
    local takens = {}
    local aims = {}
    local boths = {}
    local band = false
    local horizon = 0
    local moving
    do
        local i = 0
        while i < #cs.spells do
            local s = cs.spells[i + 1]
            local timing
            if s.shape == "u" then
                timing = SpellSecure.TimingOf(s, d, f.speed, turn)
            else
                if moving == nil then
                    moving = movingOf(creep, at)
                end
                local r = SpellSecure.Aimed(
                    s,
                    f.hero,
                    f.speed,
                    turn,
                    moving,
                    moversOf(f),
                    othersOf(f, creep)
                )
                timing = r.timing
                aims[i] = r
            end
            local taken = creep:GetActualIncomingDamage(s.dmg, s.dtype)
            timings[#timings + 1] = timing
            takens[#takens + 1] = taken
            if hpNow <= taken * ____exports.SETTINGS.SpellBand then
                band = true
                horizon = math.max(horizon, timing.land)
                local also = s.shape == "u" and SpellSecure.AlsoHit(s, f.hero, at, f.foes) or aims[i].aim.also
                if also <= 0 and #f.foes > 0 then
                    if moving == nil then
                        moving = movingOf(creep, at)
                    end
                    local b = SpellSecure.Both(
                        s,
                        f.hero,
                        f.speed,
                        turn,
                        moving,
                        moversOf(f),
                        othersOf(f, creep),
                        timing.land
                    )
                    if b ~= nil and b.timing.gap > 0 then
                        boths[i] = b
                        horizon = math.max(horizon, b.timing.land)
                    end
                end
            end
            i = i + 1
        end
    end
    local forecast = band and verbs.hpForecast(bot, creep, horizon) or nil
    do
        local i = 0
        while i < #cs.spells do
            do
                local __continue87
                repeat
                    local s = cs.spells[i + 1]
                    local timing = timings[i + 1]
                    local taken = takens[i + 1]
                    local hp = forecast ~= nil and hpNow <= taken * ____exports.SETTINGS.SpellBand and verbs.forecastHp(forecast, timing.land) or hpNow
                    local kill = SpellSecure.Kills(hp, taken)
                    local over = SpellSecure.OverReserve(mana, s, cs.keys)
                    local aimed = aims[i]
                    local walks = timing.gap > 0
                    if aimed == nil then
                        local stand = walks and SpellSecure.StandTowards(f.hero, at, timing.gap) or nil
                        answers[#answers + 1] = {
                            spell = s,
                            timing = timing,
                            taken = taken,
                            hp = hp,
                            kill = kill,
                            over = over,
                            also = SpellSecure.AlsoHit(s, stand or f.hero, at, f.foes),
                            stand = stand
                        }
                    else
                        answers[#answers + 1] = {
                            spell = s,
                            timing = timing,
                            taken = taken,
                            hp = hp,
                            kill = kill,
                            over = over,
                            also = aimed.aim.also,
                            aim = aimed.aim,
                            centre = aimed.centre,
                            stand = walks and aimed.aim.from or nil
                        }
                    end
                    local b = boths[i]
                    if b == nil then
                        __continue87 = true
                        break
                    end
                    local bhp = forecast ~= nil and verbs.forecastHp(forecast, b.timing.land) or hpNow
                    answers[#answers + 1] = {
                        spell = s,
                        timing = b.timing,
                        taken = taken,
                        hp = bhp,
                        kill = SpellSecure.Kills(bhp, taken),
                        over = over,
                        also = b.also,
                        aim = b.aim,
                        stand = b.stand,
                        both = true
                    }
                    __continue87 = true
                until true
                if not __continue87 then
                    break
                end
            end
            i = i + 1
        end
    end
    return answers
end
function velocityOf(u, at)
    local ____this_27
    ____this_27 = u
    local ____opt_26 = ____this_27.GetExtrapolatedLocation
    local ex = ____opt_26 and ____opt_26(____this_27, 1)
    if ex == nil or ex == nil then
        return {0, 0}
    end
    return {ex.x - at.x, ex.y - at.y}
end
function movingOf(u, at)
    local vx, vy = unpack(velocityOf(u, at))
    return {
        x = at.x,
        y = at.y,
        hull = u:GetBoundingRadius(),
        vx = vx,
        vy = vy
    }
end
function moversOf(f)
    if f.movers ~= nil then
        return f.movers
    end
    enemiesOf(f)
    local out = {}
    for ____, e in ipairs(f.enemyUnits) do
        local at = e:GetLocation()
        if at ~= nil and at ~= nil then
            out[#out + 1] = movingOf(e, at)
        end
    end
    f.movers = out
    return out
end
function othersOf(f, creep)
    if f.others == nil then
        local all = {}
        for ____, c in ipairs(f.enemyCreeps) do
            local at = c:GetLocation()
            if at ~= nil and at ~= nil then
                all[c] = {
                    x = at.x,
                    y = at.y,
                    hull = c:GetBoundingRadius()
                }
            end
        end
        f.others = all
    end
    local out = {}
    for c, b in pairs(f.others) do
        if c ~= creep then
            out[#out + 1] = b
        end
    end
    return out
end
function spellsOf(bot, f)
    if f.spells == nil then
        f.spells = SpellReady.CreepSpellsOf(bot)
    end
    return f.spells
end
function answersOf(bot, f, creep)
    if f.answers == nil then
        f.answers = {}
    end
    local as = f.answers[creep]
    if as == nil then
        spellsOf(bot, f)
        as = partsOf().spell(bot, f, creep)
        f.answers[creep] = as
    end
    return as
end
function partsOf()
    if parts ~= nil then
        return parts
    end
    parts = {
        targets = Telemetry.PerfStep(
            "CO:targets",
            function(bot) return Tasks.Verbs().laneTargets(
                bot,
                {
                    radius = LaneHits.READER_RADIUS,
                    within = ____exports.Within(bot)
                }
            ) end
        ),
        lists = Telemetry.PerfStep(
            "CO:lists",
            function(bot)
                local listed = {}
                local mine = bot:GetNearbyLaneCreeps(LaneHits.READER_RADIUS, false)
                local theirs = bot:GetNearbyLaneCreeps(LaneHits.READER_RADIUS, true)
                for ____, c in ipairs(mine) do
                    listed[c] = true
                end
                for ____, c in ipairs(theirs) do
                    listed[c] = true
                end
                return {listed = listed, theirs = theirs}
            end
        ),
        snapshot = Telemetry.PerfStep("CO:snapshot", snapshot),
        race = Telemetry.PerfStep("CO:race", race),
        spell = Telemetry.PerfStep("CO:spell", spellAnswers)
    }
    return parts
end
function candidate(bot, f, targets, t, creep, cid, o, a, now)
    local fresh
    return {
        t = t,
        creep = creep,
        cid = cid,
        ck = o.ck,
        arrive = a,
        facts = function()
            if fresh == nil then
                local others = {}
                for ____, x in ipairs(targets) do
                    if x ~= t and x.walk <= 0 then
                        others[#others + 1] = {due = x.due, ranged = x.ranged}
                    end
                end
                fresh = partsOf().snapshot(
                    bot,
                    f,
                    t,
                    a.slack,
                    others
                )
            end
            return fresh
        end,
        spells = function() return t.kind == "lasthit" and answersOf(bot, f, creep) or ({}) end,
        noteCast = function(go, why, aid)
            if o.cgo == true then
                return
            end
            if go then
                o.cgo = true
                o.caid = aid
                o.cwhy = nil
            else
                o.cwhy = why
            end
        end,
        noteValue = function(v)
            if o.vFrom ~= nil then
                return
            end
            o.v = v
            if v.go then
                o.vFrom = now
            end
        end,
        valued = function() return o.vFrom ~= nil end,
        standFacts = function(stand, walk)
            local others = {}
            for ____, x in ipairs(targets) do
                if x ~= t and x.walk <= 0 then
                    others[#others + 1] = {due = x.due, ranged = x.ranged}
                end
            end
            return {
                path = Offer.PathCost({
                    from = f.hero,
                    spot = stand,
                    speed = f.speed,
                    hull = f.hull,
                    creeps = creepsOf(f),
                    towers = towersOf(bot, f),
                    enemies = enemiesOf(f)
                }),
                given = Offer.GivenUp(others, 2 * walk + LaneOffers.ARRIVE_SLACK)
            }
        end,
        noteWalk = function(w)
            if o.wFrom ~= nil then
                return
            end
            o.w = w
            if w.go then
                o.wFrom = now
            end
        end,
        note = function(go, why, aid)
            if o.go == true then
                return
            end
            if go then
                o.go = true
                o.aid = aid
                o.gat = now - o.first
                o.gw = t.walk
                o.why = nil
            else
                if o.why == nil or o.why == "early" then
                    o.why = why
                end
                o.last = why
            end
        end
    }
end
____exports.SETTINGS = {
    Every = 0.2,
    SlackStep = 0.1,
    SlackCap = 99,
    TowerRadius = 2500,
    SpellBand = 2
}
local rowHook
--- Whether the row wants the read for this hero with telemetry off (the read itself writes lines only with telemetry on).
local rowWants
--- index.ts: the row's decision, asked at every read with the hero's candidates, and how far ahead it wants creeps offered.
function ____exports.SetRow(hook, wants, lead)
    rowHook = hook
    rowWants = wants
    rowLead = lead
end
--- pid -> the read interval the hero last read in.
local readAt = {}
--- pid -> creep id -> its opportunity.
local opps = {}
function ____exports.ResetCache()
    for k in pairs(opps) do
        opps[k] = nil
    end
    for k in pairs(readAt) do
        readAt[k] = nil
    end
    parts = nil
end
--- Whether this hero's read is due: once per interval, the heroes' intervals offset by player id.
local function due(pid, now)
    local n = math.floor((now + pid % 2 * (____exports.SETTINGS.Every / 2)) / ____exports.SETTINGS.Every + 0.000001)
    if readAt[pid] == n then
        return false
    end
    readAt[pid] = n
    return true
end
--- A bot the read covers: any of the five positions. Whether the row lets the hero act is the trip table's and the row's own (`CreepRow.On`), not this.
function ____exports.MayOffer(bot)
    if not bot:IsBot() then
        return false
    end
    local pos = LaneConfig.PositionOf(bot)
    return pos ~= nil and pos >= 1 and pos <= 5
end
local function enemyFormat(es)
    local out = {}
    for ____, e in ipairs(es) do
        out[#out + 1] = (((((((((tostring(e.pid) .. ":") .. tostring(math.floor(e.dist))) .. ":") .. tostring(math.floor(e.range))) .. ":") .. tostring(math.floor(e.dmg))) .. ":") .. tostring(r2(e.spa))) .. ":") .. tostring(r2(e.exp))
    end
    return table.concat(out, ";")
end
local function line(bot, o)
    local s = o.snap
    local want = o.okFrom ~= nil
    local ____Telemetry_Event_8 = Telemetry.Event
    local ____array_7 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"kind", "creep"}
    )
    local ____temp_3
    if o.go == true then
        ____temp_3 = o.aid
    else
        local ____temp_2
        if o.cgo == true then
            ____temp_2 = o.caid
        else
            ____temp_2 = nil
        end
        ____temp_3 = ____temp_2
    end
    __TS__SparseArrayPush(____array_7, {"aid", ____temp_3}, {"go", o.go == true and 1 or 0}, {"want", want and 1 or 0})
    local ____temp_4
    if o.go == true then
        ____temp_4 = nil
    else
        ____temp_4 = o.why or "off"
    end
    __TS__SparseArrayPush(____array_7, {"why", ____temp_4})
    local ____temp_5
    if o.go == true then
        ____temp_5 = nil
    else
        ____temp_5 = o.last
    end
    __TS__SparseArrayPush(
        ____array_7,
        {"lw", ____temp_5},
        {"src", (o.go == true or o.why ~= nil) and "own" or "shadow"},
        {"lane", o.lane},
        {"slot", o.first},
        {
            "cid",
            Telemetry.CreepId(o.creep)
        },
        {"ck", o.ck},
        {"who", o.who},
        {
            "wo",
            o.okFrom ~= nil and r1(o.okFrom - o.first) or nil
        },
        {
            "wl",
            o.okFrom ~= nil and o.okTo ~= nil and r1(o.okTo - o.okFrom) or nil
        },
        {
            "walk",
            r2(s.walk)
        },
        {
            "due",
            r2(s.due)
        },
        {
            "dies",
            s.dies == math.huge and -1 or r2(s.dies)
        },
        {
            "slk",
            r2(math.min(s.slk, ____exports.SETTINGS.SlackCap))
        },
        {
            "hpp",
            r2(s.hpp)
        },
        {"mode", s.mode},
        {
            "crhp",
            math.floor(s.crhp)
        },
        {"g2", s.given.due},
        {"g2r", s.given.ranged},
        {"pc", s.path.creeps},
        {
            "pd",
            math.floor(s.path.cdps + 0.5)
        },
        {"ptw", s.path.tower and 1 or 0},
        {"eh", s.path.covering},
        {
            "exs",
            r2(s.path.exposure)
        },
        {
            "en",
            enemyFormat(s.path.enemies)
        },
        {"kb", s.kb},
        {
            "kt",
            s.kt ~= nil and r2(s.kt) or nil
        },
        {
            "md",
            math.floor(s.md)
        },
        {
            "ed",
            math.floor(s.ed)
        },
        {"ein", s.ein},
        {"atk", o.atk and 1 or 0},
        {"erc", s.erc},
        {
            "ert",
            s.ert ~= nil and r2(s.ert) or nil
        },
        {"otw", s.otw and 1 or 0},
        {
            "gat",
            o.gat ~= nil and r1(o.gat) or nil
        },
        {
            "gw",
            o.gw ~= nil and r2(o.gw) or nil
        },
        {"hh", s.hh},
        {"sh", s.sh},
        {"ch", s.ch},
        {
            "ra",
            math.floor(s.ra)
        },
        {"enh", s.enh},
        unpack(spellFields(o))
    )
    __TS__SparseArrayPush(____array_7, {"cg", o.cgo == true and 1 or (o.cwhy ~= nil and 0 or nil)})
    local ____temp_6
    if o.cgo == true then
        ____temp_6 = nil
    else
        ____temp_6 = o.cwhy
    end
    __TS__SparseArrayPush(
        ____array_7,
        {"cw", ____temp_6},
        unpack(valueFields(o))
    )
    __TS__SparseArrayPush(
        ____array_7,
        unpack(walkFields(o))
    )
    ____Telemetry_Event_8(
        "choice",
        {__TS__SparseArraySpread(____array_7)}
    )
end
local function hasOpen(pid)
    local m = opps[pid]
    if m == nil then
        return false
    end
    for ____ in pairs(m) do
        return true
    end
    return false
end
local function closeAll(bot, pid)
    local m = opps[pid]
    if m == nil then
        return
    end
    for cid, o in pairs(m) do
        line(bot, o)
        m[cid] = nil
    end
end
LANES = {Lane.Top, Lane.Mid, Lane.Bot}
--- The spell read on one creep from where the hero stands now, outside the offer's own call (the creep row's walk to a cast asks it
-- every step, slice oha-cast-walk). The same answers as the read's, on a frame of its own, and `pathTo`: the path cost of the walk from
-- here to a stand, as `Candidate.standFacts` reads it (nothing given up is counted: the hero is already on its way).
function ____exports.SpellAnswersNow(bot, creep)
    local loc = bot:GetLocation()
    local f = {
        hero = {x = loc.x, y = loc.y},
        speed = math.max(
            100,
            bot:GetCurrentMovementSpeed()
        ),
        hull = bot:GetBoundingRadius(),
        enemyCreeps = bot:GetNearbyLaneCreeps(LaneHits.READER_RADIUS, true)
    }
    return {
        answers = answersOf(bot, f, creep),
        speed = f.speed,
        pathTo = function(stand) return {
            path = Offer.PathCost({
                from = f.hero,
                spot = stand,
                speed = f.speed,
                hull = f.hull,
                creeps = creepsOf(f),
                towers = towersOf(bot, f),
                enemies = enemiesOf(f)
            }),
            given = {due = 0, ranged = 0}
        } end
    }
end
--- The best of the read's answers kept on the opportunity as `Opp.sp` says.
local function spellRecord(o, answers, n, now)
    local best = SpellSecure.Best(answers)
    if best == nil then
        return
    end
    if o.spFrom ~= nil then
        if best.kill then
            o.spTo = now
        end
        return
    end
    local closer = o.sp == nil or best.hp > 0 and (o.sp.hp <= 0 or best.hp - best.taken < o.sp.hp - o.sp.taken)
    if not best.kill and not closer then
        return
    end
    local ____o_46 = o
    local ____best_spell_name_32 = best.spell.name
    local ____best_spell_shape_33 = best.spell.shape
    local ____best_spell_key_34 = best.spell.key
    local ____best_timing_gap_35 = best.timing.gap
    local ____best_timing_land_36 = best.timing.land
    local ____best_taken_37 = best.taken
    local ____best_hp_38 = best.hp
    local ____best_over_39 = best.over
    local ____best_also_40 = best.also
    local ____best_spell_mana_41 = best.spell.mana
    local ____best_spell_cd_42 = best.spell.cd
    local ____n_43 = n
    local ____temp_44 = best.aim ~= nil and SpellSecure.GeomOf(best.spell).k or nil
    local ____opt_28 = best.aim
    local ____temp_45 = ____opt_28 and ____opt_28.off
    local ____opt_30 = best.aim
    ____o_46.sp = {
        name = ____best_spell_name_32,
        shape = ____best_spell_shape_33,
        key = ____best_spell_key_34,
        gap = ____best_timing_gap_35,
        land = ____best_timing_land_36,
        taken = ____best_taken_37,
        hp = ____best_hp_38,
        over = ____best_over_39,
        also = ____best_also_40,
        mana = ____best_spell_mana_41,
        cd = ____best_spell_cd_42,
        n = ____n_43,
        geom = ____temp_44,
        off = ____temp_45,
        others = ____opt_30 and ____opt_30.others,
        centre = best.centre
    }
    if best.kill then
        o.spFrom = now
        o.spTo = now
    end
end
--- One call per hero (the tick's ten a second): opens, updates and closes the hero's opportunities. Reads and logs; nothing is
-- ordered.
function ____exports.Shadow(bot)
    if not Telemetry.IsEnabled() and (rowWants == nil or not rowWants(bot)) then
        return
    end
    local pid = bot:GetPlayerID()
    if not due(
        pid,
        DotaTime()
    ) or not ____exports.MayOffer(bot) then
        return
    end
    if not bot:IsAlive() or Drill.Held(bot) or not LaneConfig.InLaningPhase() then
        closeAll(bot, pid)
        if rowHook ~= nil then
            rowHook(bot, {})
        end
        return
    end
    if Tasks.Verbs() == nil then
        return
    end
    local P = partsOf()
    local now = DotaTime()
    local targets = P.targets(bot)
    if #targets == 0 and not hasOpen(pid) then
        return
    end
    local ____P_lists_result_47 = P.lists(bot)
    local listed = ____P_lists_result_47.listed
    local theirs = ____P_lists_result_47.theirs
    local m = opps[pid]
    if m ~= nil then
        for cid, o in pairs(m) do
            do
                local __continue133
                repeat
                    if listed[o.creep] == true then
                        __continue133 = true
                        break
                    end
                    line(bot, o)
                    m[cid] = nil
                    __continue133 = true
                until true
                if not __continue133 then
                    break
                end
            end
        end
    end
    if #targets == 0 then
        if rowHook ~= nil then
            rowHook(bot, {})
        end
        return
    end
    if m == nil then
        m = {}
        opps[pid] = m
    end
    local loc = bot:GetLocation()
    local f = {
        hero = {x = loc.x, y = loc.y},
        speed = math.max(
            100,
            bot:GetCurrentMovementSpeed()
        ),
        hull = bot:GetBoundingRadius(),
        enemyCreeps = theirs
    }
    local atkTarget = bot:GetAttackTarget()
    local slot = math.floor(now * 10) / 10
    local cands = {}
    local spellTargets = {}
    for ____, t in ipairs(targets) do
        do
            local __continue138
            repeat
                local creep = t.creep
                local here = creep:GetLocation()
                if here == nil or here == nil then
                    __continue138 = true
                    break
                end
                local cid = Telemetry.CreepId(creep)
                local a = Offer.Arrive(t.walk, LaneOffers.ARRIVE_SLACK, t.dies)
                local o = m[cid]
                local others = {}
                if o == nil or o.okFrom == nil and (a.ok or a.slack > o.snap.slk + ____exports.SETTINGS.SlackStep) then
                    for ____, x in ipairs(targets) do
                        if x ~= t and x.walk <= 0 then
                            others[#others + 1] = {due = x.due, ranged = x.ranged}
                        end
                    end
                end
                if o == nil then
                    o = {
                        creep = creep,
                        lane = bot:GetAssignedLane(),
                        first = slot,
                        ck = LaneRead.CreepKind(creep:GetUnitName()),
                        who = t.kind == "deny" and "o" or "t",
                        snap = P.snapshot(
                            bot,
                            f,
                            t,
                            a.slack,
                            others
                        ),
                        atk = false
                    }
                    m[cid] = o
                elseif o.okFrom == nil and (a.ok or a.slack > o.snap.slk + ____exports.SETTINGS.SlackStep) then
                    o.snap = P.snapshot(
                        bot,
                        f,
                        t,
                        a.slack,
                        others
                    )
                end
                if a.ok then
                    if o.okFrom == nil then
                        o.okFrom = now
                    end
                    o.okTo = now
                end
                if atkTarget ~= nil and atkTarget ~= nil and atkTarget == creep then
                    o.atk = true
                end
                if t.kind == "lasthit" then
                    spellTargets[#spellTargets + 1] = {creep, o}
                end
                if rowHook ~= nil then
                    cands[#cands + 1] = candidate(
                        bot,
                        f,
                        targets,
                        t,
                        creep,
                        cid,
                        o,
                        a,
                        now
                    )
                end
                __continue138 = true
            until true
            if not __continue138 then
                break
            end
        end
    end
    if rowHook ~= nil then
        rowHook(bot, cands)
    end
    if #spellTargets == 0 then
        return
    end
    local cs = spellsOf(bot, f)
    if #cs.spells == 0 then
        return
    end
    for ____, ____value in ipairs(spellTargets) do
        local creep = ____value[1]
        local o = ____value[2]
        spellRecord(
            o,
            answersOf(bot, f, creep),
            #cs.spells,
            now
        )
    end
end
return ____exports
