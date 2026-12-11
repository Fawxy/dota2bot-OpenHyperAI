--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local dist, r2, addName, foesOf, sample, closing, foesBy, gaps, breaks, sampledAt
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local FogMemory = require(GetScriptDirectory().."/FunLib/humaniser/fog_memory")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local EnemyReach = require(GetScriptDirectory().."/FunLib/humaniser/enemy_reach")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local LaneHits = require(GetScriptDirectory().."/FunLib/humaniser/lane_hits")
local Leash = require(GetScriptDirectory().."/FunLib/humaniser/leash")
local Lure = require(GetScriptDirectory().."/FunLib/humaniser/lure")
local Offer = require(GetScriptDirectory().."/FunLib/humaniser/offer")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
--- Telemetry on with the leash key: the gate of every read here.
function ____exports.On()
    return Telemetry.IsEnabled() and Telemetry.Get().Leash == true
end
function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
function addName(list, name)
    if name == nil then
        return list
    end
    if list == nil then
        return name
    end
    for n in string.gmatch(list, "[^,]+") do
        if n == name then
            return list
        end
    end
    return (list .. ",") .. name
end
function foesOf(bot)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local known = foesBy[pid]
    if known ~= nil and known.t == now then
        return known
    end
    local foes = {}
    local attack = {}
    local units = {}
    local scap
    local sdis
    local nun = 0
    for ____, e in ipairs(FogMemory.Enemies(bot:GetTeam())) do
        do
            local __continue19
            repeat
                if not e.alive then
                    __continue19 = true
                    break
                end
                if e.seen and e.unit ~= nil then
                    local r = EnemyReach.Of(e.unit, bot, {spells = true, step = true})
                    local speed = e.speed or e.unit:GetCurrentMovementSpeed()
                    units[e.pid] = e.unit
                    foes[#foes + 1] = {
                        pid = e.pid,
                        x = e.at.x,
                        y = e.at.y,
                        tss = 0,
                        speed = speed,
                        reach = r.total,
                        src = r.src,
                        spell = r.spell,
                        step = r.step
                    }
                    attack[#attack + 1] = {
                        pid = e.pid,
                        x = e.at.x,
                        y = e.at.y,
                        tss = 0,
                        speed = speed,
                        reach = r.attack,
                        src = "attack"
                    }
                    for n in string.gmatch(r.scap or "", "[^,]+") do
                        scap = addName(scap, n)
                    end
                    for n in string.gmatch(r.sdis or "", "[^,]+") do
                        sdis = addName(sdis, n)
                    end
                elseif not e.seen and e.tss <= ____exports.SETTINGS.UnseenWithin then
                    foes[#foes + 1] = {
                        pid = e.pid,
                        x = e.at.x,
                        y = e.at.y,
                        tss = math.max(e.tss, 0.01),
                        speed = e.speed or Threat.SETTINGS.MissingSpeed,
                        reach = e.range ~= nil and e.hull ~= nil and EnemyReach.Reach(
                            e.range,
                            e.hull,
                            bot:GetBoundingRadius()
                        ) or ____exports.SETTINGS.UnseenAttack,
                        src = "attack"
                    }
                    nun = nun + 1
                end
                __continue19 = true
            until true
            if not __continue19 then
                break
            end
        end
    end
    local f = {
        t = now,
        foes = foes,
        attack = attack,
        units = units,
        nen = #attack,
        nun = nun,
        scap = scap,
        sdis = sdis
    }
    foesBy[pid] = f
    return f
end
function sample(pid, hero, foes, now)
    for ____, f in ipairs(foes) do
        do
            local __continue50
            repeat
                local key = (tostring(pid) .. "|") .. tostring(f.pid)
                local prev = gaps[key]
                if prev ~= nil and prev.t == now then
                    __continue50 = true
                    break
                end
                local cur = {t = now, x = f.x, y = f.y}
                local d = dist(hero, f)
                if prev ~= nil and now - prev.t > 0 and now - prev.t <= 1 and d > 0 then
                    local along = ((f.x - prev.x) * (hero.x - f.x) + (f.y - prev.y) * (hero.y - f.y)) / d
                    cur.ecl = along / (now - prev.t)
                    if along > 0 then
                        cur.since = now - prev.t <= 2 * ____exports.SETTINGS.SampleEvery and (prev.since or prev.t) or now
                    end
                end
                gaps[key] = cur
                __continue50 = true
            until true
            if not __continue50 then
                break
            end
        end
    end
end
function closing(pid, epid, now)
    local g = gaps[(tostring(pid) .. "|") .. tostring(epid)]
    if g == nil or g.t ~= now or g.ecl == nil then
        return nil
    end
    return {ecl = g.ecl, cdur = g.since ~= nil and now - g.since or 0}
end
--- The cheap per-frame part of `Check`: each seen enemy within `SampleRadius` of the hero gets its place sampled, at most every `SampleEvery` seconds per hero (and at every `Check`), so the
-- closing of `Check` has two samples within a second at the moment a line is written. No reach, spell or lure read happens here.
function ____exports.Sample(bot, force)
    if force == nil then
        force = false
    end
    if not ____exports.On() then
        return
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local last = sampledAt[pid]
    if last == now or not force and last ~= nil and now - last < ____exports.SETTINGS.SampleEvery then
        return
    end
    sampledAt[pid] = now
    local me = bot:GetLocation()
    local hero = {x = me.x, y = me.y}
    sample(
        pid,
        hero,
        FogMemory.SeenPlaces(
            bot:GetTeam(),
            me,
            ____exports.SETTINGS.SampleRadius
        ),
        now
    )
end
--- The step-back condition at the hero's place (`Leash.BreakAt`), the one read the shadow's `sbk`, the harass exit and its re-entry guard share.
-- One answer per hero per frame (`DotaTime()`, rule 18). The full read (reach, spells, lure) runs only here; `Sample` is the per-frame part, and `ecl` needs the hero sampled in
-- at least two frames within a second; telemetry need not be on.
function ____exports.Check(bot)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local known = breaks[pid]
    if known ~= nil and known.t == now then
        return known.v
    end
    local me = bot:GetLocation()
    local hero = {x = me.x, y = me.y}
    ____exports.Sample(bot, true)
    local f = foesOf(bot)
    local v = Leash.BreakAt(
        hero,
        f.foes,
        function(e) return closing(pid, e, now) end,
        function(e) return f.units[e] ~= nil and Lure.Of(bot, f.units[e]) ~= nil end
    )
    breaks[pid] = {t = now, v = v}
    return v
end
--- What the enemy that binds is doing, for the lines that write a step-back (or a refusal): `cdur`, `lure`, `ldue`, `ein`, `epos`, `eat`. Logging only.
function ____exports.Detail(bot, brk)
    local out = {
        {
            "cdur",
            r2(brk.cdur)
        },
        {"ein", brk.ein and 1 or 0}
    }
    local e = brk.bind ~= nil and foesOf(bot).units[brk.bind.pid] or nil
    if e == nil then
        return out
    end
    local ____temp_13
    if brk.cl < 0 then
        ____temp_13 = Lure.Of(bot, e)
    else
        ____temp_13 = nil
    end
    local creep = ____temp_13
    out[#out + 1] = {"lure", brk.cl < 0 and (creep ~= nil and 1 or 0) or nil}
    if creep ~= nil then
        local verbs = Tasks.Verbs()
        if verbs ~= nil then
            for ____, t in ipairs(verbs.laneTargets(bot, {radius = LaneHits.READER_RADIUS, within = ____exports.SETTINGS.StandWithin})) do
                if t.creep == creep then
                    out[#out + 1] = {
                        "ldue",
                        r2(t.due)
                    }
                end
            end
        end
    end
    out[#out + 1] = {
        "epos",
        LaneConfig.PositionOf(e)
    }
    local tg = e:GetAttackTarget()
    out[#out + 1] = {
        "eat",
        (tg == nil or tg == nil or tg:IsNull()) and "none" or (tg == bot and "me" or (tg:IsHero() and "hero" or (tg:IsCreep() and "creep" or "other")))
    }
    return out
end
____exports.SETTINGS = {
    StandEvery = 1,
    MeleeRange = 300,
    UnseenWithin = 8,
    UnseenAttack = 600,
    StepBack = 150,
    GateSlack = 200,
    StandWithin = 12,
    TowerRadius = 2500,
    SampleRadius = 1600,
    SampleEvery = 0.2
}
foesBy = {}
local standAt = {}
function ____exports.ResetCache()
    for k in pairs(foesBy) do
        foesBy[k] = nil
    end
    for k in pairs(standAt) do
        standAt[k] = nil
    end
    for k in pairs(gaps) do
        gaps[k] = nil
    end
    for k in pairs(breaks) do
        breaks[k] = nil
    end
    for k in pairs(sampledAt) do
        sampledAt[k] = nil
    end
    Leash.ResetCache()
end
local function whole(x)
    local ____temp_0
    if x == nil or x == math.huge or x == -math.huge then
        ____temp_0 = nil
    else
        ____temp_0 = math.floor(x + 0.5)
    end
    return ____temp_0
end
--- The candidate check for a place beside an enemy tower: outside every visible enemy tower's reach, then on walkable ground.
function ____exports.TowerOk(bot)
    local hull = bot:GetBoundingRadius()
    local towers = {}
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.TowerRadius, true) or ({})) do
        do
            local __continue27
            repeat
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue27 = true
                    break
                end
                towers[#towers + 1] = {
                    x = at.x,
                    y = at.y,
                    reach = WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) + hull
                }
                __continue27 = true
            until true
            if not __continue27 then
                break
            end
        end
    end
    local z = bot:GetLocation().z
    return function(p)
        for ____, t in ipairs(towers) do
            if dist(p, t) < t.reach then
                return false
            end
        end
        return IsLocationPassable(Vector(p.x, p.y, z))
    end
end
--- Our nearest standing tower, or our ancient: the place a tie between spots is broken towards.
local function homeOf(bot)
    local me = bot:GetLocation()
    local best
    local bd = math.huge
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.TowerRadius, false) or ({})) do
        do
            local __continue35
            repeat
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue35 = true
                    break
                end
                local d = dist(me, at)
                if d < bd then
                    bd = d
                    best = {x = at.x, y = at.y}
                end
                __continue35 = true
            until true
            if not __continue35 then
                break
            end
        end
    end
    if best ~= nil then
        return best
    end
    local a = GetAncient(bot:GetTeam())
    local at = a ~= nil and a ~= nil and not a:IsNull() and a:GetLocation() or nil
    return at ~= nil and at ~= nil and ({x = at.x, y = at.y}) or nil
end
--- The leash's answer for a request: one per hero, target, use and due time per frame (`Leash.Ask`).
local function askOf(r, f)
    local bot = r.bot
    local me = bot:GetLocation()
    local ____temp_1
    if r.use == "creep" then
        ____temp_1 = r.due
    else
        ____temp_1 = nil
    end
    local dueFor = ____temp_1
    return Leash.Ask(
        bot:GetPlayerID(),
        r.tgt,
        r.use,
        dueFor,
        function()
            local ____temp_4 = {x = me.x, y = me.y}
            local ____r_target_5 = r.target
            local ____r_ourReach_6 = r.ourReach
            local ____math_max_result_7 = math.max(
                bot:GetCurrentMovementSpeed(),
                Leash.SETTINGS.MinSpeed
            )
            local ____this_3
            ____this_3 = bot
            local ____opt_2 = ____this_3.GetAttackPoint
            return {
                hero = ____temp_4,
                target = ____r_target_5,
                ourReach = ____r_ourReach_6,
                speed = ____math_max_result_7,
                ap = ____opt_2 and ____opt_2(____this_3) or 0,
                heroTarget = r.heroTarget,
                enemies = f.foes,
                ok = r.ok,
                due = dueFor,
                home = homeOf(bot)
            }
        end
    )
end
local function write(r)
    local bot = r.bot
    local pid = bot:GetPlayerID()
    local me = bot:GetLocation()
    local hero = {x = me.x, y = me.y}
    local speed = math.max(
        bot:GetCurrentMovementSpeed(),
        Leash.SETTINGS.MinSpeed
    )
    local f = foesOf(bot)
    local out = askOf(r, f)
    local spot = r.spot or hero
    local cl0 = Leash.ClearanceAt(spot, f.foes).cl
    local cla = Leash.ClearanceAt(spot, f.attack).cl
    local fields = {
        {"use", r.use},
        {"pid", pid},
        {"aid", r.aid},
        {"tgt", r.tgt},
        {"ph", r.ph},
        {
            "hx",
            whole(hero.x)
        },
        {
            "hy",
            whole(hero.y)
        },
        {
            "sx",
            whole(spot.x)
        },
        {
            "sy",
            whole(spot.y)
        },
        {
            "cl0",
            whole(cl0)
        },
        {
            "wk0",
            r2(dist(hero, spot) / speed)
        },
        {
            "bx",
            whole(out.spot.x)
        },
        {
            "by",
            whole(out.spot.y)
        },
        {
            "cl1",
            whole(out.cl)
        },
        {
            "wk1",
            r2(out.walk)
        },
        {"bind", out.bind},
        {"bsrc", out.bsrc},
        {
            "brch",
            whole(out.brch)
        },
        {
            "bw",
            whole(out.bw)
        },
        {
            "mb",
            whole(out.mb)
        },
        {
            "bws",
            whole(out.bws)
        },
        {
            "cla",
            whole(cla)
        },
        {"nen", f.nen},
        {"nun", f.nun},
        {"scap", f.scap},
        {"sdis", f.sdis}
    }
    if r.use == "swing" then
        local b = bot
        local ____opt_8 = b.GetLastAttackTime
        local la = ____opt_8 and ____opt_8(b)
        local ____temp_12
        if la ~= nil then
            local ____opt_10 = b.GetSecondsPerAttack
            ____temp_12 = la + (____opt_10 and ____opt_10(b) or 1) - GameTime()
        else
            ____temp_12 = nil
        end
        local next = ____temp_12
        local step = ____exports.SETTINGS.StepBack / speed
        local brk = ____exports.Check(bot)
        fields[#fields + 1] = {"ebd", cl0 < 0 and 1 or 0}
        fields[#fields + 1] = {
            "ebs",
            Leash.InSpell(hero, f.foes) and 1 or 0
        }
        fields[#fields + 1] = {
            "ecl",
            whole(brk.ecl)
        }
        fields[#fields + 1] = {"sbk", brk.sbk and 1 or 0}
        for ____, f in ipairs(____exports.Detail(bot, brk)) do
            fields[#fields + 1] = f
        end
        if next ~= nil then
            fields[#fields + 1] = {"sdl", next <= step and 1 or 0}
        end
        fields[#fields + 1] = {
            "sgt",
            dist(hero, r.target) + ____exports.SETTINGS.StepBack > bot:GetAttackRange() + ____exports.SETTINGS.GateSlack and 1 or 0
        }
    end
    if r.std ~= nil then
        fields[#fields + 1] = {"std", r.std and 1 or 0}
    end
    if r.use == "stand" then
        fields[#fields + 1] = {
            "due",
            r.due ~= nil and r2(r.due) or nil
        }
        fields[#fields + 1] = {"cov", out.cl < 0 and 1 or 0}
    end
    Telemetry.Event("leash", fields)
end
gaps = {}
breaks = {}
sampledAt = {}
--- One line; an error is reported and swallowed.
function ____exports.Line(r)
    if not ____exports.On() then
        return
    end
    local ok, err = pcall(write, r)
    if not ok then
        Telemetry.Failed("LeashShadow.Line", err)
    end
end
--- The creep read's line for `creep` at `ph`: the row's spot is the engine's stand spot at our reach.
function ____exports.Creep(bot, creep, cid, ph, aid, due, std)
    if not ____exports.On() then
        return
    end
    local ok, err = pcall(function()
        local at = creep:GetLocation()
        if at == nil or at == nil then
            return
        end
        local me = bot:GetLocation()
        local reach = EnemyReach.Attack(bot, creep)
        local ____write_23 = write
        local ____ph_16 = ph
        local ____bot_17 = bot
        local ____tostring_result_18 = tostring(cid)
        local ____temp_19 = {x = at.x, y = at.y}
        local ____temp_20 = ph == "offer" and Offer.StandSpot({x = me.x, y = me.y}, {x = at.x, y = at.y}, reach) or nil
        local ____aid_21 = aid
        local ____exports_TowerOk_result_22 = ____exports.TowerOk(bot)
        local ____temp_14
        if ph == "offer" then
            ____temp_14 = due
        else
            ____temp_14 = nil
        end
        local ____temp_15
        if ph == "offer" then
            ____temp_15 = std == true
        else
            ____temp_15 = nil
        end
        ____write_23({
            use = "creep",
            ph = ____ph_16,
            bot = ____bot_17,
            tgt = ____tostring_result_18,
            target = ____temp_19,
            ourReach = reach,
            heroTarget = false,
            spot = ____temp_20,
            aid = ____aid_21,
            ok = ____exports_TowerOk_result_22,
            due = ____temp_14,
            std = ____temp_15
        })
    end)
    if not ok then
        Telemetry.Failed("LeashShadow.Creep", err)
    end
end
--- The spot `Ours.CreepStand` gives the engine's last hit on `creep` (`standAt`): the leash's nearest clear spot the hero can walk to before the
-- creep is due (`due`, seconds from now), else the least covered one; the hero's own place when none is reachable in time, which the verb takes
-- as no spot. Works with telemetry off. Asked each frame, the read is cached for the frame (`Leash.Ask`).
function ____exports.StandFor(bot, creep, cid, due)
    local at = creep:GetLocation()
    if at == nil or at == nil or not creep:IsAlive() then
        return nil
    end
    local f = foesOf(bot)
    local out = askOf(
        {
            use = "creep",
            ph = "act",
            bot = bot,
            tgt = tostring(cid),
            target = {x = at.x, y = at.y},
            ourReach = EnemyReach.Attack(bot, creep),
            heroTarget = false,
            ok = ____exports.TowerOk(bot),
            due = math.max(0, due)
        },
        f
    )
    return out.spot
end
--- Once a second for a melee hero in Valve's laning with no task of ours: the leash spot beside the hero's place, for the next creep to die. Both teams.
function ____exports.Stand(bot)
    if not ____exports.On() or not bot:IsBot() or not bot:IsAlive() then
        return
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local n = math.floor((now + pid % 2 * (____exports.SETTINGS.StandEvery / 2)) / ____exports.SETTINGS.StandEvery + 0.000001)
    if standAt[pid] == n then
        return
    end
    standAt[pid] = n
    if bot:GetActiveMode() ~= BotMode.Laning or bot:GetAttackRange() > ____exports.SETTINGS.MeleeRange or Tasks.Running(bot) ~= nil then
        return
    end
    if not LaneConfig.InLaningPhase() or Drill.Held(bot) then
        return
    end
    local verbs = Tasks.Verbs()
    if verbs == nil then
        return
    end
    local ok, err = pcall(function()
        local best
        for ____, t in ipairs(verbs.laneTargets(bot, {radius = LaneHits.READER_RADIUS, within = ____exports.SETTINGS.StandWithin})) do
            do
                local __continue88
                repeat
                    if t.kind ~= "lasthit" then
                        __continue88 = true
                        break
                    end
                    if best == nil or t.due < best.due then
                        best = {creep = t.creep, due = t.due}
                    end
                    __continue88 = true
                until true
                if not __continue88 then
                    break
                end
            end
        end
        if best == nil then
            return
        end
        local at = best.creep:GetLocation()
        if at == nil or at == nil then
            return
        end
        write({
            use = "stand",
            ph = "offer",
            bot = bot,
            tgt = tostring(Telemetry.CreepId(best.creep)),
            target = {x = at.x, y = at.y},
            ourReach = EnemyReach.Attack(bot, best.creep),
            heroTarget = false,
            due = best.due,
            ok = ____exports.TowerOk(bot)
        })
    end)
    if not ok then
        Telemetry.Failed("LeashShadow.Stand", err)
    end
end
return ____exports
