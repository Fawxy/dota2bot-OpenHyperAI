--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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

local function __TS__ArrayMap(self, callbackfn, thisArg)
    local result = {}
    for i = 1, #self do
        result[i] = callbackfn(thisArg, self[i], i - 1, self)
    end
    return result
end
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local Shop = ____dota.Shop
local Team = ____dota.Team
local Tower = ____dota.Tower
local UnitType = ____dota.UnitType
local EnemyReach = require(GetScriptDirectory().."/FunLib/humaniser/enemy_reach")
local FogMemory = require(GetScriptDirectory().."/FunLib/humaniser/fog_memory")
local SafeGather = require(GetScriptDirectory().."/FunLib/humaniser/safe_gather")
local SpellReady = require(GetScriptDirectory().."/FunLib/humaniser/spell_ready")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
____exports.SETTINGS = {
    Window = 3,
    Every = 1,
    Until = 1200,
    FountainReach = 1200,
    TtkCap = 30,
    Scan = 1600,
    SeenWithin = 5,
    EstimateKept = 6,
    FogSpeed = 350,
    FogRunCap = 1200,
    MinSpeed = 100,
    MinWindow = 0.5
}
local TOWER_IDS = {
    {Tower.Top1, 1},
    {Tower.Top2, 2},
    {Tower.Top3, 3},
    {Tower.Mid1, 1},
    {Tower.Mid2, 2},
    {Tower.Mid3, 3},
    {Tower.Bot1, 1},
    {Tower.Bot2, 2},
    {Tower.Bot3, 3},
    {Tower.Base1, 4},
    {Tower.Base2, 4}
}
local function d2(ax, ay, bx, by)
    return math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by))
end
--- Seconds for a mover at `speed` to cover what is left of `gap`: the distance to the edge of a reach, 0 once inside.
local function secs(gap, speed)
    return math.max(0, gap) / math.max(____exports.SETTINGS.MinSpeed, speed)
end
--- A window rounded up to half a second and no shorter than `MinWindow`.
local function windowOf(eta)
    return math.max(
        ____exports.SETTINGS.MinWindow,
        math.ceil((____exports.SETTINGS.Window - eta) * 2 - 1e-9) / 2
    )
end
--- Seconds until a mover at (`mx`, `my`) is in reach of a unit at (`fx`, `fy`): the gap beyond its reach (hulls included), at its speed.
local function arrival(mx, my, reach, speed, fx, fy)
    return secs(
        d2(mx, my, fx, fy) - reach,
        speed
    )
end
function ____exports.Assess(i)
    local T = ____exports.SETTINGS.Window
    local near = {}
    local etas = {}
    local eta
    local vis = 0
    do
        local k = 0
        while k < #i.foes do
            do
                local __continue7
                repeat
                    local f = i.foes[k + 1]
                    if d2(i.x, i.y, f.x, f.y) > ____exports.SETTINGS.Scan then
                        __continue7 = true
                        break
                    end
                    local e = arrival(
                        f.x,
                        f.y,
                        f.reach,
                        f.speed,
                        i.x,
                        i.y
                    )
                    near[#near + 1] = k
                    if not f.unseen then
                        vis = vis + 1
                    end
                    etas[k + 1] = e
                    if eta == nil or e < eta then
                        eta = e
                    end
                    __continue7 = true
                until true
                if not __continue7 then
                    break
                end
            end
            k = k + 1
        end
    end
    local dmg = 0
    local fdmg = 0
    local fne = 0
    local stn = 0
    local stm = 0
    local slw = 0
    local inReach = {}
    for ____, k in ipairs(near) do
        do
            local __continue11
            repeat
                if etas[k + 1] > T then
                    __continue11 = true
                    break
                end
                local f = i.foes[k + 1]
                local d = f.dmgOnMe(windowOf(etas[k + 1]))
                if f.unseen then
                    fne = fne + 1
                    fdmg = fdmg + d
                else
                    inReach[#inReach + 1] = k
                    dmg = dmg + d
                end
                stn = stn + f.stun
                stm = math.max(stm, f.stun)
                slw = slw + f.slow
                __continue11 = true
            until true
            if not __continue11 then
                break
            end
        end
    end
    local wt
    local otw = 0
    for ____, t in ipairs(i.ours) do
        local d = d2(i.x, i.y, t.x, t.y)
        local gap = d - (t.reach + i.hull)
        local w = secs(gap, i.speed)
        if wt == nil or w < wt then
            wt = w
        end
        if gap <= 0 and (otw == 0 or t.tier < otw) then
            otw = t.tier
        end
    end
    local wf = secs(
        d2(i.x, i.y, i.fountain.x, i.fountain.y) - ____exports.SETTINGS.FountainReach,
        i.speed
    )
    local wc = wt ~= nil and math.min(wt, wf) or wf
    local etw = 0
    for ____, t in ipairs(i.theirs) do
        if d2(i.x, i.y, t.x, t.y) <= t.reach + i.hull then
            etw = 1
        end
    end
    local mg
    if eta ~= nil then
        mg = eta >= wc and eta - wc or eta - wc - stm
    end
    local ottk
    local na = 0
    local helping = {}
    for ____, k in ipairs(inReach) do
        local f = i.foes[k + 1]
        local sum = 0
        do
            local m = 0
            while m < #i.mates do
                do
                    local __continue25
                    repeat
                        local a = i.mates[m + 1]
                        local e = arrival(
                            a.x,
                            a.y,
                            a.reach(k),
                            a.speed,
                            f.x,
                            f.y
                        )
                        if e > T then
                            __continue25 = true
                            break
                        end
                        if not a.self and helping[m] ~= true then
                            helping[m] = true
                            na = na + 1
                        end
                        sum = sum + a.dmgOn(
                            k,
                            windowOf(e)
                        )
                        __continue25 = true
                    until true
                    if not __continue25 then
                        break
                    end
                end
                m = m + 1
            end
        end
        local ttk = sum > 0 and math.min(____exports.SETTINGS.TtkCap, f.hp * T / sum) or ____exports.SETTINGS.TtkCap
        if ottk == nil or ttk < ottk then
            ottk = ttk
        end
    end
    local sus = i.steady * T
    local tot = math.max(dmg + fdmg + i.creepDmg + i.towerDmg, sus)
    local tttk = tot > 0 and math.min(____exports.SETTINGS.TtkCap, i.hp * T / tot) or nil
    local fog = 0
    for ____, p in ipairs(i.fog) do
        local run = math.min(____exports.SETTINGS.FogSpeed * p.seenAgo, ____exports.SETTINGS.FogRunCap)
        if d2(i.x, i.y, p.x, p.y) <= ____exports.SETTINGS.Scan + run then
            fog = fog + 1
        end
    end
    local cls
    if tot >= i.hp then
        cls = "lethal"
    elseif mg ~= nil and mg < 0 then
        cls = "zone"
    elseif #inReach > 0 or fne > 0 or tot > 0 then
        cls = "chip"
    else
        cls = "safe"
    end
    return {
        hp = i.hp,
        hpp = math.floor(i.hp / math.max(1, i.hpMax) * 100 + 0.5),
        dmg = dmg,
        stn = stn,
        stm = stm,
        slw = slw,
        ne = #inReach,
        vis = vis,
        fog = fog,
        fne = fne,
        fdmg = fdmg,
        ncr = i.ncr,
        cdmg = i.creepDmg,
        tdmg = i.towerDmg,
        sus = sus,
        tot = tot,
        eta = eta,
        wt = wt,
        wf = wf,
        wc = wc,
        mg = mg,
        otw = otw,
        etw = etw,
        na = na,
        ottk = ottk,
        tttk = tttk,
        cls = cls
    }
end
local frames = {}
local scans = 0
local lastAt = {}
local kept = {}
--- By our hero's pid and the enemy's: its last damage estimate on that hero and when.
local estimates = {}
--- By our hero's pid and the enemy's: its reach on that hero, as last read in sight.
local reachSeen = {}
--- Clears the frames, cadence and what was kept of enemies in sight. Called by tests; hooked nowhere in the bot, as AssistOffer's and HarassOffer's are not (a frame is keyed by `DotaTime()` and goes stale on its own).
function ____exports.ResetCache()
    frames = {}
    scans = 0
    kept = {}
    estimates = {}
    reachSeen = {}
    for k in pairs(lastAt) do
        lastAt[k] = nil
    end
end
--- How many team frames were scanned since the last ResetCache.
function ____exports.Scans()
    return scans
end
local function sane(u)
    return u ~= nil and u ~= nil and not u:IsNull() and u:IsAlive()
end
--- How the read asks `EnemyReach.Of`: every spell and no-damage disable castable now at any reach (`Scan` bounds who is read), no step (`eta` times the walk).
local REACH = {spells = true, disables = true, spellCap = math.huge}
local function bodyOf(u, at)
    return {
        unit = u,
        pid = u:GetPlayerID(),
        x = at.x,
        y = at.y,
        hull = u:GetBoundingRadius(),
        speed = u:GetCurrentMovementSpeed(),
        hp = u:GetHealth()
    }
end
--- A team's standing towers. An enemy tower may be in the fog, where it answers with a wrong attack range and TowerReach would cache
-- that for the whole game for every reader (Threat, retreat, sustain): so an enemy tower takes the game's reach, read from a tower the
-- team sees (WorldFacts.Reach), and TowerReach is asked of our own towers only.
local function towersOf(team, enemy)
    local out = {}
    local shared = enemy and WorldFacts.Reach(Threat.SETTINGS.TowerReach) or 0
    for ____, ____value in ipairs(TOWER_IDS) do
        local id = ____value[1]
        local tier = ____value[2]
        do
            local __continue43
            repeat
                local t = GetTower(team, id)
                if not sane(t) then
                    __continue43 = true
                    break
                end
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue43 = true
                    break
                end
                out[#out + 1] = {
                    x = at.x,
                    y = at.y,
                    reach = enemy and shared or WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach),
                    tier = tier
                }
                __continue43 = true
            until true
            if not __continue43 then
                break
            end
        end
    end
    return out
end
local function frameOf(team, now)
    local known = frames[team]
    if known ~= nil and known.t == now then
        return known
    end
    scans = scans + 1
    local enemy = team == Team.Radiant and Team.Dire or Team.Radiant
    local foes = {}
    local ghosts = {}
    local fog = {}
    local keep = kept[team] or ({})
    kept[team] = keep
    for ____, e in ipairs(FogMemory.Enemies(team)) do
        do
            local __continue49
            repeat
                if not e.alive then
                    __continue49 = true
                    break
                end
                if e.seen and e.unit ~= nil then
                    local b = bodyOf(e.unit, e.at)
                    local foe = __TS__ObjectAssign(
                        {},
                        b,
                        {
                            stun = e.unit:GetStunDuration(true),
                            slow = e.unit:GetSlowDuration(true)
                        }
                    )
                    foes[#foes + 1] = foe
                    keep[e.pid] = {stun = foe.stun, slow = foe.slow, hp = foe.hp}
                    __continue49 = true
                    break
                end
                if e.tss > ____exports.SETTINGS.SeenWithin then
                    __continue49 = true
                    break
                end
                fog[#fog + 1] = {x = e.at.x, y = e.at.y, seenAgo = e.tss}
                if e.tss > FogMemory.SETTINGS.RunFor then
                    __continue49 = true
                    break
                end
                local k = keep[e.pid]
                ghosts[#ghosts + 1] = {
                    pid = e.pid,
                    x = e.at.x,
                    y = e.at.y,
                    tss = e.tss,
                    range = e.range,
                    hull = e.hull,
                    speed = e.speed or Threat.SETTINGS.MissingSpeed,
                    hp = k and k.hp or 0,
                    stun = k and k.stun or 0,
                    slow = k and k.slow or 0
                }
                __continue49 = true
            until true
            if not __continue49 then
                break
            end
        end
    end
    local creeps = {}
    for ____, kind in ipairs({UnitType.EnemyCreeps, UnitType.NeutralCreeps}) do
        for ____, c in ipairs(GetUnitList(kind) or ({})) do
            do
                local __continue56
                repeat
                    if not sane(c) or c:GetTeam() == team then
                        __continue56 = true
                        break
                    end
                    local tgt = c:GetAttackTarget()
                    if tgt == nil or tgt == nil or not tgt:IsHero() then
                        __continue56 = true
                        break
                    end
                    local ____this_7
                    ____this_7 = c
                    local ____opt_6 = ____this_7.GetSecondsPerAttack
                    local spa = ____opt_6 and ____opt_6(____this_7)
                    creeps[#creeps + 1] = {
                        target = tgt,
                        dmg = c:GetAttackDamage(),
                        spa = spa ~= nil and spa > 0 and spa or 1
                    }
                    __continue56 = true
                until true
                if not __continue56 then
                    break
                end
            end
        end
    end
    local mates = {}
    do
        local i = 1
        while i <= 5 do
            do
                local __continue61
                repeat
                    local m = GetTeamMember(i)
                    if not sane(m) then
                        __continue61 = true
                        break
                    end
                    local at = m:GetLocation()
                    if at == nil or at == nil then
                        __continue61 = true
                        break
                    end
                    mates[#mates + 1] = bodyOf(m, at)
                    __continue61 = true
                until true
                if not __continue61 then
                    break
                end
            end
            i = i + 1
        end
    end
    local home = GetShopLocation(team, Shop.Home)
    local f = {
        t = now,
        team = team,
        foes = foes,
        ghosts = ghosts,
        creeps = creeps,
        mates = mates,
        ours = towersOf(team, false),
        theirs = towersOf(enemy, true),
        fog = fog,
        fountain = {x = home.x, y = home.y},
        reaches = {},
        damage = {},
        scans = 1
    }
    frames[team] = f
    return f
end
local function reachMemo(f, from, to)
    local key = (tostring(from.pid) .. ":") .. tostring(to.pid)
    local known = f.reaches[key]
    if known ~= nil then
        return known
    end
    local r = EnemyReach.Of(from.unit, to.unit, REACH).total
    f.reaches[key] = r
    return r
end
--- An unseen foe's reach on `me`: as last read in sight, else its attack reach from what the fog read kept, grown by its run since.
local function ghostReach(me, g, now)
    local ____opt_8 = reachSeen[me.pid]
    local seen = ____opt_8 and ____opt_8[g.pid]
    local known = seen ~= nil and now - seen.t <= ____exports.SETTINGS.EstimateKept and seen.r or nil
    local base = known or (g.range ~= nil and EnemyReach.Reach(g.range, g.hull or 0, me.hull) or 0)
    return base + FogMemory.Run(g.speed, g.tss)
end
local function damageOf(f, from, to, w)
    local key = (((tostring(from.pid) .. ":") .. tostring(to.pid)) .. ":") .. tostring(w)
    local known = f.damage[key]
    if known ~= nil then
        return known
    end
    local d = SpellReady.DamageOn(from.unit, to.unit, w)
    f.damage[key] = d
    return d
end
--- The last estimate of `foe` on `me` as it was made, when made within `EstimateKept`; else 0. Not scaled to another window: DamageOn includes ready nukes, so it is no rate.
local function keptDamage(me, foe, now)
    local ____opt_10 = estimates[me]
    local e = ____opt_10 and ____opt_10[foe]
    if e == nil or now - e.t > ____exports.SETTINGS.EstimateKept then
        return 0
    end
    return e.d
end
local function inputOf(f, bot, at)
    local me = {
        unit = bot,
        pid = bot:GetPlayerID(),
        x = at.x,
        y = at.y,
        hull = bot:GetBoundingRadius(),
        speed = bot:GetCurrentMovementSpeed(),
        hp = bot:GetHealth()
    }
    local mine = estimates[me.pid] or ({})
    estimates[me.pid] = mine
    local phys
    local ncr = 0
    local creepDmg = 0
    for ____, c in ipairs(f.creeps) do
        do
            local __continue72
            repeat
                if c.target ~= bot then
                    __continue72 = true
                    break
                end
                phys = phys or SafeGather.PhysFactor(bot, f.t)
                ncr = ncr + 1
                creepDmg = creepDmg + c.dmg * phys / math.max(c.spa, 0.1) * ____exports.SETTINGS.Window
                __continue72 = true
            until true
            if not __continue72 then
                break
            end
        end
    end
    local towerDmg = 0
    for ____, r in ipairs(SafeGather.TowersOn(bot, f.t, at, ____exports.SETTINGS.Window)) do
        towerDmg = towerDmg + r.dmg
    end
    local sawReach = reachSeen[me.pid] or ({})
    reachSeen[me.pid] = sawReach
    local seen = __TS__ArrayMap(
        f.foes,
        function(____, e)
            local reach = reachMemo(f, e, me)
            sawReach[e.pid] = {r = reach, t = f.t}
            return {
                x = e.x,
                y = e.y,
                reach = reach,
                speed = e.speed,
                hp = e.hp,
                stun = e.stun,
                slow = e.slow,
                unseen = false,
                dmgOnMe = function(w)
                    local d = damageOf(f, e, me, w)
                    mine[e.pid] = {d = d, t = f.t}
                    return d
                end
            }
        end
    )
    for ____, g in ipairs(f.ghosts) do
        seen[#seen + 1] = {
            x = g.x,
            y = g.y,
            reach = ghostReach(me, g, f.t),
            speed = g.speed,
            hp = g.hp,
            stun = g.stun,
            slow = g.slow,
            unseen = true,
            dmgOnMe = function() return keptDamage(me.pid, g.pid, f.t) end
        }
    end
    return {
        x = at.x,
        y = at.y,
        hp = me.hp,
        hpMax = bot:GetMaxHealth(),
        hull = me.hull,
        speed = me.speed,
        foes = seen,
        mates = __TS__ArrayMap(
            f.mates,
            function(____, a)
                local ____self = a.unit == bot
                local body = ____self and me or a
                return {
                    x = body.x,
                    y = body.y,
                    reach = function(foe) return reachMemo(f, body, f.foes[foe + 1]) end,
                    speed = body.speed,
                    self = ____self,
                    dmgOn = function(foe, w) return damageOf(f, body, f.foes[foe + 1], w) end
                }
            end
        ),
        ours = f.ours,
        theirs = f.theirs,
        fog = f.fog,
        fountain = f.fountain,
        ncr = ncr,
        creepDmg = creepDmg,
        towerDmg = towerDmg,
        steady = SafeGather.Steady(bot, f.t)
    }
end
--- The read for this hero standing at `place` instead of where it is (the fight join's spot beside its target), from the same team
-- frame as the logged line. Runs with telemetry off; nothing is logged.
function ____exports.At(bot, place)
    return ____exports.Assess(inputOf(
        frameOf(
            bot:GetTeam(),
            DotaTime()
        ),
        bot,
        place
    ))
end
local function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
local function whole(x)
    return math.floor(x + 0.5)
end
local function one(x)
    local ____temp_12
    if x == nil then
        ____temp_12 = nil
    else
        ____temp_12 = r1(x)
    end
    return ____temp_12
end
local function line(bot, now)
    local at = bot:GetLocation()
    if at == nil or at == nil then
        return
    end
    local d = ____exports.Assess(inputOf(
        frameOf(
            bot:GetTeam(),
            now
        ),
        bot,
        at
    ))
    Telemetry.Event(
        "danger",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {
                "hp",
                whole(d.hp)
            },
            {"hpp", d.hpp},
            {
                "dmg",
                whole(d.dmg)
            },
            {
                "stn",
                r1(d.stn)
            },
            {
                "stm",
                r1(d.stm)
            },
            {
                "slw",
                r1(d.slw)
            },
            {"ne", d.ne},
            {"vis", d.vis},
            {"fog", d.fog},
            {"fne", d.fne},
            {
                "fdmg",
                whole(d.fdmg)
            },
            {"ncr", d.ncr},
            {
                "cdmg",
                whole(d.cdmg)
            },
            {
                "tdmg",
                whole(d.tdmg)
            },
            {
                "sus",
                whole(d.sus)
            },
            {
                "tot",
                whole(d.tot)
            },
            {
                "eta",
                one(d.eta)
            },
            {
                "wt",
                one(d.wt)
            },
            {
                "wf",
                r1(d.wf)
            },
            {
                "wc",
                r1(d.wc)
            },
            {
                "mg",
                one(d.mg)
            },
            {"otw", d.otw},
            {"etw", d.etw},
            {"na", d.na},
            {
                "ottk",
                one(d.ottk)
            },
            {
                "tttk",
                one(d.tttk)
            },
            {"cls", d.cls}
        }
    )
end
--- The step: one line per living bot hero per `Every` seconds up to `Until`. Reads and logs; nothing is ordered, and a fault is reported and swallowed.
function ____exports.Tick(bot)
    if not Telemetry.IsEnabled() or Telemetry.Get().Danger ~= true then
        return
    end
    local now = DotaTime()
    if now < 0 or now > ____exports.SETTINGS.Until then
        return
    end
    if not bot:IsBot() or not bot:IsHero() or bot:IsIllusion() or not bot:IsAlive() then
        return
    end
    local pid = bot:GetPlayerID()
    local last = lastAt[pid]
    if last ~= nil and now - last < ____exports.SETTINGS.Every - 0.000001 then
        return
    end
    lastAt[pid] = now
    local ok, err = pcall(line, bot, now)
    if not ok then
        Telemetry.Failed("DangerRead.Tick", err)
    end
end
return ____exports
