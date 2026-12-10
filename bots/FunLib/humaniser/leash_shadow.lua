--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Team = ____dota.Team
local UnitType = ____dota.UnitType
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local EnemyReach = require(GetScriptDirectory().."/FunLib/humaniser/enemy_reach")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local LaneHits = require(GetScriptDirectory().."/FunLib/humaniser/lane_hits")
local Leash = require(GetScriptDirectory().."/FunLib/humaniser/leash")
local Offer = require(GetScriptDirectory().."/FunLib/humaniser/offer")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
____exports.SETTINGS = {
    StandEvery = 1,
    MeleeRange = 300,
    UnseenWithin = 8,
    UnseenAttack = 600,
    StepBack = 150,
    GateSlack = 200,
    StandWithin = 12,
    TowerRadius = 2500,
    MaxPlayerId = 23
}
local foesBy = {}
local standAt = {}
function ____exports.ResetCache()
    for k in pairs(foesBy) do
        foesBy[k] = nil
    end
    for k in pairs(standAt) do
        standAt[k] = nil
    end
    Leash.ResetCache()
end
local function on()
    return Telemetry.IsEnabled() and Telemetry.Get().Leash == true
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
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
local function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
local function addName(list, name)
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
--- The enemy heroes as the leash counts them for `bot`: those in sight with their reach on it, spells and step included, and the unseen ones from their last sighting.
local function foesOf(bot)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local known = foesBy[pid]
    if known ~= nil and known.t == now then
        return known
    end
    local team = bot:GetTeam()
    local foes = {}
    local attack = {}
    local seen = {}
    local listed = {}
    local scap
    local sdis
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue16
            repeat
                if e:IsNull() or e:IsIllusion() or e:GetTeam() == team then
                    __continue16 = true
                    break
                end
                listed[e:GetPlayerID()] = e
                if not e:IsAlive() or not e:CanBeSeen() then
                    __continue16 = true
                    break
                end
                local at = e:GetLocation()
                if at == nil or at == nil then
                    __continue16 = true
                    break
                end
                local r = EnemyReach.Of(e, bot, {spells = true, step = true})
                local speed = e:GetCurrentMovementSpeed()
                seen[e:GetPlayerID()] = true
                foes[#foes + 1] = {
                    pid = e:GetPlayerID(),
                    x = at.x,
                    y = at.y,
                    tss = 0,
                    speed = speed,
                    reach = r.total,
                    src = r.src,
                    spell = r.spell,
                    step = r.step
                }
                attack[#attack + 1] = {
                    pid = e:GetPlayerID(),
                    x = at.x,
                    y = at.y,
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
                __continue16 = true
            until true
            if not __continue16 then
                break
            end
        end
    end
    local enemy = team == Team.Radiant and Team.Dire or Team.Radiant
    local nun = 0
    do
        local p = 0
        while p <= ____exports.SETTINGS.MaxPlayerId do
            do
                local __continue23
                repeat
                    if seen[p] == true or GetTeamForPlayer(p) ~= enemy or not IsHeroAlive(p) then
                        __continue23 = true
                        break
                    end
                    local info = GetHeroLastSeenInfo(p)[1]
                    if info == nil or info.time_since_seen > ____exports.SETTINGS.UnseenWithin then
                        __continue23 = true
                        break
                    end
                    local u = listed[p]
                    local reach = u ~= nil and EnemyReach.Attack(u, bot) or ____exports.SETTINGS.UnseenAttack
                    foes[#foes + 1] = {
                        pid = p,
                        x = info.location.x,
                        y = info.location.y,
                        tss = math.max(info.time_since_seen, 0.01),
                        speed = Threat.SETTINGS.MissingSpeed,
                        reach = reach,
                        src = "attack"
                    }
                    nun = nun + 1
                    __continue23 = true
                until true
                if not __continue23 then
                    break
                end
            end
            p = p + 1
        end
    end
    local f = {
        t = now,
        foes = foes,
        attack = attack,
        nen = #attack,
        nun = nun,
        scap = scap,
        sdis = sdis
    }
    foesBy[pid] = f
    return f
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
    local out = Leash.Ask(
        pid,
        r.tgt,
        function()
            local ____hero_3 = hero
            local ____r_target_4 = r.target
            local ____r_ourReach_5 = r.ourReach
            local ____speed_6 = speed
            local ____this_2
            ____this_2 = bot
            local ____opt_1 = ____this_2.GetAttackPoint
            return {
                hero = ____hero_3,
                target = ____r_target_4,
                ourReach = ____r_ourReach_5,
                speed = ____speed_6,
                ap = ____opt_1 and ____opt_1(____this_2) or 0,
                heroTarget = r.heroTarget,
                enemies = f.foes,
                ok = r.ok
            }
        end
    )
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
        local ____opt_7 = b.GetLastAttackTime
        local la = ____opt_7 and ____opt_7(b)
        local ____temp_11
        if la ~= nil then
            local ____opt_9 = b.GetSecondsPerAttack
            ____temp_11 = la + (____opt_9 and ____opt_9(b) or 1) - GameTime()
        else
            ____temp_11 = nil
        end
        local next = ____temp_11
        local step = ____exports.SETTINGS.StepBack / speed
        fields[#fields + 1] = {"ebd", cl0 < 0 and 1 or 0}
        fields[#fields + 1] = {
            "ebs",
            Leash.InSpell(hero, f.foes) and 1 or 0
        }
        fields[#fields + 1] = {"sbk", cl0 < 0 and 1 or 0}
        if next ~= nil then
            fields[#fields + 1] = {"sdl", next <= step and 1 or 0}
        end
        fields[#fields + 1] = {
            "sgt",
            dist(hero, r.target) + ____exports.SETTINGS.StepBack > bot:GetAttackRange() + ____exports.SETTINGS.GateSlack and 1 or 0
        }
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
--- One line; an error is reported and swallowed.
function ____exports.Line(r)
    if not on() then
        return
    end
    local ok, err = pcall(write, r)
    if not ok then
        Telemetry.Failed("LeashShadow.Line", err)
    end
end
--- The creep read's line for `creep` at `ph`: the row's spot is the engine's stand spot at our reach.
function ____exports.Creep(bot, creep, cid, ph, aid)
    if not on() then
        return
    end
    local ok, err = pcall(function()
        local at = creep:GetLocation()
        if at == nil or at == nil then
            return
        end
        local me = bot:GetLocation()
        local reach = EnemyReach.Attack(bot, creep)
        write({
            use = "creep",
            ph = ph,
            bot = bot,
            tgt = tostring(cid),
            target = {x = at.x, y = at.y},
            ourReach = reach,
            heroTarget = false,
            spot = ph == "offer" and Offer.StandSpot({x = me.x, y = me.y}, {x = at.x, y = at.y}, reach) or nil,
            aid = aid,
            ok = ____exports.TowerOk(bot)
        })
    end)
    if not ok then
        Telemetry.Failed("LeashShadow.Creep", err)
    end
end
--- Once a second for a melee hero in Valve's laning with no task of ours: the leash spot beside the hero's place, for the next creep to die. Both teams.
function ____exports.Stand(bot)
    if not on() or not bot:IsBot() or not bot:IsAlive() then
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
                local __continue54
                repeat
                    if t.kind ~= "lasthit" then
                        __continue54 = true
                        break
                    end
                    if best == nil or t.due < best.due then
                        best = {creep = t.creep, due = t.due}
                    end
                    __continue54 = true
                until true
                if not __continue54 then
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
