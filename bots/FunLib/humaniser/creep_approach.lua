--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local Claims = require(GetScriptDirectory().."/FunLib/humaniser/claims")
local CreepOffer = require(GetScriptDirectory().."/FunLib/humaniser/creep_offer")
local CreepRow = require(GetScriptDirectory().."/FunLib/humaniser/creep_row")
local Danger = require(GetScriptDirectory().."/FunLib/humaniser/danger")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local LaneHits = require(GetScriptDirectory().."/FunLib/humaniser/lane_hits")
local LaneRead = require(GetScriptDirectory().."/FunLib/humaniser/lane_read")
local Offer = require(GetScriptDirectory().."/FunLib/humaniser/offer")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
____exports.SETTINGS = {ApproachHorizon = 4, Every = CreepOffer.SETTINGS.Every, Step = 0.1, DangerExp = 0}
--- A walk-in now would not be on time: the creep comes due before the hero can be in the verb's range.
function ____exports.Failing(need, due)
    return not CreepRow.OnTime(need, due)
end
--- The first second (a multiple of `Step`) at which the hero walking at the creep, the creep walking at it at `closing`, satisfies the row's
-- `OnTime` and `Due`; undefined when none comes inside the horizon or before the creep dies.
function ____exports.Hold(c, speed, lead, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local shrink = 1 + c.closing / math.max(speed, 1)
    local steps = math.floor(s.ApproachHorizon / s.Step + 0.000001)
    do
        local i = 0
        while i <= steps do
            local t = i * s.Step
            if t > c.dies then
                return nil
            end
            local need = math.max(0, c.need - t * shrink)
            local due = math.max(0, c.due - t)
            if CreepRow.OnTime(need, due) and CreepRow.Due(need, due, lead) then
                return t
            end
            i = i + 1
        end
    end
    return nil
end
--- The danger the walk is refused for: a tower covers the place, or an enemy hero's range covers the walk.
function ____exports.DangerOf(p, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    if p.tower then
        return true
    end
    for ____, r in ipairs(p.reach) do
        if r.exp > s.DangerExp then
            return true
        end
    end
    return false
end
--- The rule: the soonest creep due within the horizon that fails the on-time check, and why it would or would not be walked to. `dangerous` is asked only of a creep that would go.
function ____exports.Decide(cs, speed, lead, dangerous, s)
    if s == nil then
        s = ____exports.SETTINGS
    end
    local soonest
    local soonestFree
    local n = 0
    for ____, c in ipairs(cs) do
        do
            local __continue13
            repeat
                if c.own or c.due > s.ApproachHorizon or not ____exports.Failing(c.need, c.due) then
                    __continue13 = true
                    break
                end
                n = n + 1
                if soonest == nil or c.due < soonest.due then
                    soonest = c
                end
                if not c.claimed and (soonestFree == nil or c.due < soonestFree.due) then
                    soonestFree = c
                end
                __continue13 = true
            until true
            if not __continue13 then
                break
            end
        end
    end
    if soonest == nil then
        return {
            c = nil,
            go = false,
            why = "none",
            hold = nil,
            n = n
        }
    end
    if soonestFree == nil then
        return {
            c = soonest,
            go = false,
            why = "claimed",
            hold = nil,
            n = n
        }
    end
    local hold = ____exports.Hold(soonestFree, speed, lead, s)
    if hold == nil then
        return {
            c = soonestFree,
            go = false,
            why = "far",
            hold = hold,
            n = n
        }
    end
    if dangerous(soonestFree, hold) then
        return {
            c = soonestFree,
            go = false,
            why = "danger",
            hold = hold,
            n = n
        }
    end
    return {
        c = soonestFree,
        go = true,
        why = "off",
        hold = hold,
        n = n
    }
end
--- A lowest-cell hero's: the cores.
function ____exports.Reads(pos)
    return pos ~= nil and TripTable.Does("creep", pos) and not TripTable.Outranked("creep", pos)
end
--- Made on first use: the perf probe's clock is chosen at the first PerfStep. `CA:` rows.
local parts
local function partsOf()
    if parts ~= nil then
        return parts
    end
    parts = {
        targets = Telemetry.PerfStep(
            "CA:targets",
            function(bot) return Tasks.Verbs().laneTargets(bot, {radius = LaneHits.READER_RADIUS, within = ____exports.SETTINGS.ApproachHorizon}) end
        ),
        danger = Telemetry.PerfStep(
            "CA:danger",
            function(bot, place, secs) return Danger.At(bot, place, secs) end
        )
    }
    return parts
end
--- By pid: the creep and `go|why` of the last line written; by pid: the next read's interval.
local last = {}
local lastCreep = {}
local readAt = {}
function ____exports.ResetCache()
    for ____, t in ipairs({last, lastCreep, readAt}) do
        for k in pairs(t) do
            t[k] = nil
        end
    end
    parts = nil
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
local NONE = "-|0|none"
--- What the hero's attack target is: `creep` (a lane creep), `hero`, `other` (a tower, neutral or the like), `none`.
local function attackKind(bot)
    local t = bot:GetAttackTarget()
    if t == nil or t == nil then
        return "none"
    end
    if t:IsHero() then
        return "hero"
    end
    return t:IsCreep() and "creep" or "other"
end
local function line(bot, v, creep, spot, dangerParts, now)
    local c = v.c
    Telemetry.Event(
        "choice",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"kind", "approach"},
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
            {
                "cid",
                creep ~= nil and Telemetry.CreepId(creep) or nil
            },
            {"ck", spot and spot.ck},
            {
                "mode",
                HDebug.ModeName(bot:GetActiveMode())
            },
            {
                "hpp",
                r2(bot:GetHealth() / math.max(
                    bot:GetMaxHealth(),
                    1
                ))
            },
            {"appn", v.n},
            {
                "appatk",
                attackKind(bot)
            },
            {
                "appx",
                spot ~= nil and math.floor(spot.x + 0.5) or nil
            },
            {
                "appy",
                spot ~= nil and math.floor(spot.y + 0.5) or nil
            },
            {
                "appdue",
                spot ~= nil and r1(now + spot.due) or nil
            },
            {
                "appdies",
                spot ~= nil and (spot.dies == math.huge and -1 or r1(now + spot.dies)) or nil
            },
            {
                "appwalk",
                c ~= nil and r2(c.need) or nil
            },
            {
                "appgo",
                v.hold ~= nil and r1(v.hold) or nil
            },
            {
                "appcl",
                c ~= nil and math.floor(c.closing + 0.5) or nil
            },
            unpack(dangerParts ~= nil and Danger.Fields(dangerParts) or ({}))
        }
    )
end
--- One read for a core: the soonest approach priced, a line when its creep, `go` or `why` changed. Reads and logs; nothing is ordered.
function ____exports.Shadow(bot)
    if not Telemetry.IsEnabled() or not bot:IsBot() or not ____exports.Reads(LaneConfig.PositionOf(bot)) then
        return
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    if not due(pid, now) then
        return
    end
    if not bot:IsAlive() or Drill.Held(bot) or not LaneConfig.InLaningPhase() then
        if last[pid] ~= nil and last[pid] ~= NONE then
            line(
                bot,
                {
                    c = nil,
                    go = false,
                    why = "none",
                    hold = nil,
                    n = 0
                },
                nil,
                nil,
                nil,
                now
            )
        end
        last[pid] = nil
        lastCreep[pid] = nil
        return
    end
    if Tasks.Verbs() == nil then
        return
    end
    local P = partsOf()
    local targets = P.targets(bot)
    local me = bot:GetLocation()
    local speed = math.max(
        100,
        bot:GetCurrentMovementSpeed()
    )
    local cands = {}
    local spots = {}
    local units = {}
    for ____, t in ipairs(targets) do
        do
            local __continue45
            repeat
                if t.kind ~= "lasthit" or t.due > ____exports.SETTINGS.ApproachHorizon then
                    __continue45 = true
                    break
                end
                local creep = t.creep
                local at = creep:GetLocation()
                if at == nil or at == nil then
                    __continue45 = true
                    break
                end
                local cid = #cands
                local real = Telemetry.PeekCreepId(creep)
                local claimed = false
                local own = false
                for ____, k in ipairs(real == nil and ({}) or Claims.ClaimsOn(Claims.CreepTarget(real))) do
                    if k.pid == pid then
                        own = true
                    else
                        claimed = true
                    end
                end
                local ____this_3
                ____this_3 = creep
                local ____opt_2 = ____this_3.GetExtrapolatedLocation
                local ex = ____opt_2 and ____opt_2(____this_3, 1)
                local gx = me.x - at.x
                local gy = me.y - at.y
                local gap = math.max(
                    1,
                    math.sqrt(gx * gx + gy * gy)
                )
                local closing = (ex == nil or ex == nil) and 0 or ((ex.x - at.x) * gx + (ex.y - at.y) * gy) / gap
                local reach = CreepOffer.Reach(bot, creep)
                local spot = Offer.StandSpot(me, at, reach)
                cands[#cands + 1] = {
                    cid = cid,
                    need = CreepRow.Need(bot, creep),
                    due = t.due,
                    dies = t.dies,
                    closing = closing,
                    claimed = claimed,
                    own = own
                }
                units[cid] = creep
                spots[cid] = {
                    x = spot.x,
                    y = spot.y,
                    ck = LaneRead.CreepKind(creep:GetUnitName()),
                    due = t.due,
                    dies = t.dies
                }
                __continue45 = true
            until true
            if not __continue45 then
                break
            end
        end
    end
    local dangerParts
    local v = ____exports.Decide(
        cands,
        speed,
        CreepRow.Lead(bot),
        function(c)
            local s = spots[c.cid]
            dangerParts = P.danger(
                bot,
                Vector(s.x, s.y, me.z),
                math.max(c.need, 0.5)
            )
            return ____exports.DangerOf(dangerParts)
        end
    )
    local ____temp_4
    if v.c == nil then
        ____temp_4 = nil
    else
        ____temp_4 = units[v.c.cid]
    end
    local creep = ____temp_4
    local sig = v.c == nil and NONE or (tostring(v.go and 1 or 0) .. "|") .. v.why
    if sig == (last[pid] or NONE) and creep == lastCreep[pid] then
        return
    end
    last[pid] = sig
    lastCreep[pid] = creep
    local ____line_7 = line
    local ____bot_6 = bot
    local ____temp_5
    if v.c == nil then
        ____temp_5 = nil
    else
        ____temp_5 = spots[v.c.cid]
    end
    ____line_7(
        ____bot_6,
        v,
        creep,
        ____temp_5,
        dangerParts,
        now
    )
end
return ____exports
