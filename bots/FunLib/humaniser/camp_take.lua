--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local Claims = require(GetScriptDirectory().."/FunLib/humaniser/claims")
local ____creep_gold = require(GetScriptDirectory().."/FunLib/humaniser/creep_gold")
local CreepGold = ____creep_gold.CreepGold
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local LanePush = require(GetScriptDirectory().."/FunLib/humaniser/lane_push")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local ____neutral_gold = require(GetScriptDirectory().."/FunLib/humaniser/neutral_gold")
local NeutralGold = ____neutral_gold.NeutralGold
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
____exports.SETTINGS = {
    MaxDist = 2400,
    GoDist = 1800,
    MinN = 1,
    QuietRange = 1200,
    StartHP = 0.4,
    Share = 0.6,
    HPGold = 0.25,
    MinNet = 30,
    WalkFactor = 1.5,
    Horizon = 60,
    WaveMin = 2,
    WaveShare = 0.6,
    WaveSecs = 0.6,
    WaveHP = 0.5,
    Every = 1
}
--- One lane wave is 3 melee and a ranged creep (lane_push WaveAt): the gold of a creep the forecast has dying, whose kind it does not give.
local WAVE_GOLD = (3 * CreepGold.m + CreepGold.r) / 4
--- Seconds away: the walk there and back and the clear.
function ____exports.Away(dist, moveSpeed, planSecs, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    return 2 * dist * s.WalkFactor / math.max(moveSpeed, 1) + planSecs
end
--- The rule. `missedIn(away)` is the forecast's creeps dying in the hero's lane within `away` seconds.
function ____exports.Rule(i, missedIn, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local walk = i.dist / math.max(i.moveSpeed, 1) * s.WalkFactor
    local away = ____exports.Away(i.dist, i.moveSpeed, i.planSecs, s)
    local missed = missedIn(away)
    local pay = i.n * i.gold
    local hpGold = s.HPGold * i.planHP * i.maxHP
    local net = pay - s.Share * missed.gold - hpGold
    local rest = "ok"
    if i.dist > s.GoDist then
        rest = "far"
    elseif i.creeps > 0 then
        rest = "quiet"
    elseif i.hpShare - i.planHP < s.StartHP then
        rest = "hp"
    elseif net < s.MinNet then
        rest = "price"
    end
    local why1 = i.n < s.MinN and "stack" or rest
    local why = i.n < s.MinN and "stack" or (i.n < i.strongAt and "weak" or (rest == "ok" and "off" or rest))
    local planHPw = i.planHP * s.WaveHP
    local awayw = ____exports.Away(i.dist, i.moveSpeed, i.planSecs * s.WaveSecs, s)
    local missedw = (i.wv or 0) >= s.WaveMin and missedIn(awayw) or missed
    local payw = s.WaveShare * i.n * i.gold
    local hpgw = s.HPGold * planHPw * i.maxHP
    local netw = payw - s.Share * missedw.gold - hpgw
    local whyw = "ok"
    if (i.wv or 0) < s.WaveMin then
        whyw = "nowave"
    elseif i.n < s.MinN then
        whyw = "stack"
    elseif i.dist > s.GoDist then
        whyw = "far"
    elseif i.creeps > 0 then
        whyw = "quiet"
    elseif i.hpShare - planHPw < s.StartHP then
        whyw = "hp"
    elseif netw < s.MinNet then
        whyw = "price"
    end
    return {
        go = why == "off",
        why = why,
        go1 = why1 == "ok",
        why1 = why1,
        walk = walk,
        away = away,
        missed = missed,
        pay = pay,
        hpGold = hpGold,
        net = net,
        gow = whyw == "ok",
        whyw = whyw,
        awayw = awayw,
        mgw = missedw.gold,
        payw = payw,
        hpgw = hpgw,
        netw = netw
    }
end
--- By pid then camp idx: the last `go|why` written; by pid: the next read's second.
local last = {}
local readAt = {}
function ____exports.ResetCache()
    for ____, t in ipairs({last, readAt}) do
        for k in pairs(t) do
            t[k] = nil
        end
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
--- The row of ours that holds a claim on the camp (`pull`, `stack`), or undefined. The decider writes the row's name on the claim it takes at a begin (and
-- releases it when the task ends), so this reads no row's file. The pull's phase is not on the claim: it is on the pull's own `ev=job phase=` lines.
local function rowOn(idx)
    for ____, c in ipairs(Claims.ClaimsOn("camp:" .. tostring(idx))) do
        if c.row == "pull" or c.row == "stack" then
            return c.row
        end
    end
    return nil
end
local function line(bot, c, known, plan, i, v, wave, now)
    Telemetry.Event(
        "choice",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"kind", "camptake"},
            {"go", v.go and 1 or 0},
            {"want", v.go and 1 or 0},
            {"why", v.why},
            {"src", "shadow"},
            {
                "lane",
                bot:GetAssignedLane()
            },
            {
                "slot",
                r1(now)
            },
            {"ctidx", c.spawner.idx},
            {"cttype", c.spawner.type},
            {"ctteam", c.spawner.team},
            {
                "ctdist",
                math.floor(c.dist + 0.5)
            },
            {"ctn", known.n},
            {"ctsrc", known.src},
            {"ctage", known.age},
            {"ctstrong", known.n >= i.strongAt and 1 or 0},
            {"ctnear", c.dist <= ____exports.SETTINGS.GoDist and 1 or 0},
            {
                "ctsecs",
                r1(plan.secs)
            },
            {
                "ctphp",
                r2(plan.hp)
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
            {"ctgo1", v.go1 and 1 or 0},
            {"ctpath", plan.path},
            {"ctpn", plan.count},
            {"ctwhy1", v.why1},
            {"ctwv", wave.own},
            {"ctwe", wave.foe},
            {
                "ctpull",
                rowOn(c.spawner.idx)
            },
            {"ctgow", v.gow and 1 or 0},
            {"ctwhyw", v.whyw},
            {
                "ctnetw",
                math.floor(v.netw + 0.5)
            },
            {
                "ctpayw",
                math.floor(v.payw + 0.5)
            },
            {
                "cthpgw",
                math.floor(v.hpgw + 0.5)
            },
            {
                "ctawayw",
                r1(v.awayw)
            },
            {
                "ctmgw",
                math.floor(v.mgw + 0.5)
            }
        }
    )
end
--- Forgets what a hero last logged, so the next read in reach writes a line again.
local function forget(pid)
    last[pid] = nil
end
--- One read for a core: every camp within `MaxDist` priced, a line for each whose answer or `why` changed. Reads and logs; nothing is ordered.
function ____exports.Shadow(bot)
    if not Telemetry.IsEnabled() or not bot:IsBot() or not TripTable.Does(
        "camp_take",
        LaneConfig.PositionOf(bot)
    ) then
        return
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    if not due(pid, now) then
        return
    end
    if not bot:IsAlive() or Drill.Held(bot) or not LaneConfig.InLaningPhase() then
        return forget(pid)
    end
    local at = bot:GetLocation()
    local maxHP = bot:GetMaxHealth()
    local creeps = 0
    for ____, c in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.QuietRange, true) or ({})) do
        if c:IsAlive() then
            creeps = creeps + 1
        end
    end
    local sets = CampRead.SETTINGS.SetSize
    local speed = bot:GetCurrentMovementSpeed()
    local priced = {}
    local widest = 0
    for ____, c in ipairs(CampRead.InReach(at, ____exports.SETTINGS.MaxDist)) do
        local known = CampRead.Peek(c.spawner)
        local plan = CampClear.PlanRead(
            bot,
            c.spawner,
            known.n,
            math.max(0, known.n / sets[c.spawner.type] - 1)
        )
        local wave = CampRead.WaveAt(c.spawner)
        local i = {
            n = known.n,
            strongAt = CampRead.SETTINGS.StrongAt,
            dist = c.dist,
            creeps = creeps,
            hpShare = bot:GetHealth() / math.max(maxHP, 1),
            maxHP = maxHP,
            moveSpeed = speed,
            planSecs = plan.secs,
            planHP = plan.hp,
            gold = NeutralGold[c.spawner.type],
            wv = wave.own
        }
        widest = math.max(
            widest,
            ____exports.Away(c.dist, speed, plan.secs)
        )
        priced[#priced + 1] = {
            c = c,
            known = known,
            plan = plan,
            i = i,
            wave = wave
        }
    end
    local mine = last[pid] or ({})
    last[pid] = mine
    local inReach = {}
    for ____, p in ipairs(priced) do
        inReach[p.c.spawner.idx] = true
    end
    for idx in pairs(mine) do
        if not inReach[idx] then
            mine[idx] = nil
        end
    end
    if #priced == 0 then
        return
    end
    local team = bot:GetTeam()
    local samples = LanePush.Forecast(
        team,
        bot:GetAssignedLane(),
        math.min(widest, ____exports.SETTINGS.Horizon)
    )
    for ____, ____value in ipairs(priced) do
        local c = ____value.c
        local known = ____value.known
        local plan = ____value.plan
        local i = ____value.i
        local wave = ____value.wave
        do
            local __continue47
            repeat
                local v = ____exports.Rule(
                    i,
                    function(away) return missedIn(samples, team, away) end
                )
                local sig = (((((((((tostring(v.go and 1 or 0) .. "|") .. v.why) .. "|") .. tostring(v.go1 and 1 or 0)) .. "|") .. v.why1) .. "|") .. tostring(v.gow and 1 or 0)) .. "|") .. v.whyw
                if mine[c.spawner.idx] == sig then
                    __continue47 = true
                    break
                end
                mine[c.spawner.idx] = sig
                line(
                    bot,
                    c,
                    known,
                    plan,
                    i,
                    v,
                    wave,
                    now
                )
                __continue47 = true
            until true
            if not __continue47 then
                break
            end
        end
    end
end
return ____exports
