--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local ____creep_gold = require(GetScriptDirectory().."/FunLib/humaniser/creep_gold")
local CreepGold = ____creep_gold.CreepGold
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local LanePush = require(GetScriptDirectory().."/FunLib/humaniser/lane_push")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local ____laning_held = require(GetScriptDirectory().."/FunLib/humaniser/laning_held")
local LaningHeld = ____laning_held.LaningHeld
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
    Every = 1
}
--- One lane wave is 3 melee and a ranged creep (lane_push WaveAt): the gold of a creep the forecast has dying, whose kind it does not give.
local WAVE_GOLD = (3 * CreepGold.m + CreepGold.r) / 4
--- The rule. `missedIn(away)` is the forecast's creeps dying in the hero's lane within `away` seconds.
function ____exports.Rule(i, missedIn, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local walk = i.dist / math.max(i.moveSpeed, 1) * s.WalkFactor
    local away = 2 * walk + i.planSecs
    local missed = missedIn(away)
    local pay = i.n * i.gold
    local hpGold = s.HPGold * i.planHP * i.maxHP
    local net = pay - s.Share * missed.gold - hpGold
    local why = "off"
    if i.n < s.MinN then
        why = "stack"
    elseif i.n < i.strongAt then
        why = "weak"
    elseif i.dist > s.GoDist then
        why = "far"
    elseif i.creeps > 0 then
        why = "quiet"
    elseif i.hpShare - i.planHP < s.StartHP then
        why = "hp"
    elseif net < s.MinNet then
        why = "price"
    end
    return {
        go = why == "off",
        why = why,
        walk = walk,
        away = away,
        missed = missed,
        pay = pay,
        hpGold = hpGold,
        net = net
    }
end
--- By pid * 100 + camp idx: the last `go|why` written; by pid: the next read's second.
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
local function missedBy(bot)
    return function(away)
        local hz = math.min(away, ____exports.SETTINGS.Horizon)
        local team = bot:GetTeam()
        local samples = LanePush.Forecast(
            team,
            bot:GetAssignedLane(),
            hz
        )
        if samples == nil or #samples == 0 then
            return {n = 0, gold = 0, fc = false, hz = hz}
        end
        local n = samples[#samples].dead[team == 2 and 3 or 2] or 0
        return {n = n, gold = n * WAVE_GOLD, fc = true, hz = hz}
    end
end
local function line(bot, c, known, plan, i, v, now)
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
            {"ctq", i.creeps}
        }
    )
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
    if not due(pid, now) or not bot:IsAlive() or Drill.Held(bot) or not LaningHeld(bot) then
        return
    end
    local at = bot:GetLocation()
    local maxHP = bot:GetMaxHealth()
    local creeps = 0
    for ____, c in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.QuietRange, true) or ({})) do
        if c:IsAlive() then
            creeps = creeps + 1
        end
    end
    local missed = missedBy(bot)
    local sets = CampRead.SETTINGS.SetSize
    for ____, c in ipairs(CampRead.InReach(at, ____exports.SETTINGS.MaxDist)) do
        do
            local __continue27
            repeat
                local known = CampRead.Known(c.spawner)
                local plan = CampClear.Plan(
                    bot,
                    c.spawner,
                    math.max(0, known.n / sets[c.spawner.type] - 1)
                )
                local i = {
                    n = known.n,
                    strongAt = CampRead.SETTINGS.StrongAt,
                    dist = c.dist,
                    creeps = creeps,
                    hpShare = bot:GetHealth() / math.max(maxHP, 1),
                    maxHP = maxHP,
                    moveSpeed = bot:GetCurrentMovementSpeed(),
                    planSecs = plan.secs,
                    planHP = plan.hp,
                    gold = NeutralGold[c.spawner.type]
                }
                local v = ____exports.Rule(i, missed)
                local key = pid * 100 + c.spawner.idx
                local sig = (tostring(v.go and 1 or 0) .. "|") .. v.why
                if last[key] == sig then
                    __continue27 = true
                    break
                end
                last[key] = sig
                line(
                    bot,
                    c,
                    known,
                    plan,
                    i,
                    v,
                    now
                )
                __continue27 = true
            until true
            if not __continue27 then
                break
            end
        end
    end
end
return ____exports
