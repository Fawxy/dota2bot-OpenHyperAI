--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArrayPush(self, ...)
    local items = {...}
    local len = #self
    for i = 1, #items do
        len = len + 1
        self[len] = items[i]
    end
    return len
end
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local BotScriptEnums = ____dota.BotScriptEnums
local UnitType = ____dota.UnitType
local HarassOffer = require(GetScriptDirectory().."/FunLib/humaniser/harass_offer")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local LaneHits = require(GetScriptDirectory().."/FunLib/humaniser/lane_hits")
local Offer = require(GetScriptDirectory().."/FunLib/humaniser/offer")
local ____ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local OursOn = ____ours.On
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Utils = require(GetScriptDirectory().."/FunLib/utils")
____exports.SETTINGS = {
    Lead = 2.5,
    MinGap = 100,
    MaxWalk = 2.5,
    Rest = 1,
    MinHp = 0.4,
    EnemyMargin = 100,
    Until = 600,
    CapExtra = 1,
    Sample = 0.2,
    Window = 8,
    TowerRadius = 2500
}
--- Why no opportunity opens, or undefined when one does.
function ____exports.Why(f)
    if not f.alive then
        return "dead"
    end
    if not f.laning then
        return "mode"
    end
    if f.hp < ____exports.SETTINGS.MinHp then
        return "hp"
    end
    if f.busy then
        return "busy"
    end
    if f.due > ____exports.SETTINGS.Lead then
        return "early"
    end
    if f.gap <= ____exports.SETTINGS.MinGap then
        return "near"
    end
    if f.walk > ____exports.SETTINGS.MaxWalk then
        return "far"
    end
    if f.enemyMargin <= 0 then
        return "enemy"
    end
    if not f.towerClear then
        return "tower"
    end
    return nil
end
--- The reason an opportunity's release is logged, or undefined while it stands; a `none` draw has no `attack` or `mode` release.
function ____exports.Release(f)
    if not f.gone and f.gap <= 0 then
        return "reach"
    end
    if f.push and f.attacking then
        return "attack"
    end
    if f.push and not f.laning then
        return "mode"
    end
    if f.gone then
        return "gone"
    end
    if f.elapsed >= f.walk + ____exports.SETTINGS.CapExtra then
        return "cap"
    end
    return nil
end
local heroes = {}
local function r0(x)
    return math.floor(x + 0.5)
end
local function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
local function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
local function line(fields)
    local parts = {"[WALKPROBE]"}
    for ____, ____value in ipairs(fields) do
        local k = ____value[1]
        local v = ____value[2]
        parts[#parts + 1] = (k .. "=") .. tostring(v)
    end
    local rawPrint = Utils.RawPrint;
    (rawPrint or print)(table.concat(parts, " "))
end
local function nearestEnemy(me)
    local best = 9999
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue26
            repeat
                if not e:IsAlive() or not HarassOffer.Seen(e) then
                    __continue26 = true
                    break
                end
                local d = dist(
                    me,
                    e:GetLocation()
                )
                if d < best then
                    best = d
                end
                __continue26 = true
            until true
            if not __continue26 then
                break
            end
        end
    end
    return best
end
local function enemyMargin(spot)
    local best = 9999
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue31
            repeat
                if not e:IsAlive() or not HarassOffer.Seen(e) then
                    __continue31 = true
                    break
                end
                local m = dist(
                    spot,
                    e:GetLocation()
                ) - (e:GetAttackRange() + ____exports.SETTINGS.EnemyMargin)
                if m < best then
                    best = m
                end
                __continue31 = true
            until true
            if not __continue31 then
                break
            end
        end
    end
    return best
end
local function towerClear(bot, spot)
    local hull = bot:GetBoundingRadius()
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.TowerRadius, true)) do
        do
            local __continue36
            repeat
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue36 = true
                    break
                end
                if dist(spot, at) <= t:GetAttackRange() + t:GetBoundingRadius() + hull then
                    return false
                end
                __continue36 = true
            until true
            if not __continue36 then
                break
            end
        end
    end
    return true
end
local function front(bot, h)
    return GetLaneFrontLocation(
        bot:GetTeam(),
        h.lane,
        0
    )
end
local function heroOf(bot)
    local pid = bot:GetPlayerID()
    local h = heroes[pid]
    if h == nil then
        h = {
            lane = bot:GetAssignedLane(),
            n = 0,
            closedAt = -999
        }
        heroes[pid] = h
        line({
            {"ph", "hero"},
            {"pid", pid},
            {
                "hero",
                bot:GetUnitName()
            },
            {
                "team",
                bot:GetTeam()
            },
            {
                "pos",
                LaneConfig.PositionOf(bot) or -1
            },
            {"lane", h.lane},
            {
                "range",
                bot:GetAttackRange()
            }
        })
    end
    return h
end
local function alive(u)
    return not u:IsNull() and u:IsAlive()
end
--- The hero's gap to swing range from the creep (0 inside it), and the creep's place.
local function gapTo(bot, creep, reach)
    return math.max(
        0,
        dist(
            bot:GetLocation(),
            creep:GetLocation()
        ) - reach
    )
end
local function reachOf(bot, creep)
    return Tasks.Verbs().attackReach(bot, creep)
end
--- The best opportunity on offer now: the soonest due creep that passes `Why`, with its facts.
local function find(bot, h, now)
    local verbs = Tasks.Verbs()
    if verbs == nil then
        return nil
    end
    local busy = h.cur ~= nil or now - h.closedAt < ____exports.SETTINGS.Rest
    local assign = LaneConfig.Settings().Radii.LaneAssign
    local hp = bot:GetHealth() / bot:GetMaxHealth()
    local best
    for ____, t in ipairs(verbs.laneTargets(bot, {radius = LaneHits.READER_RADIUS, within = ____exports.SETTINGS.Lead, deny = false})) do
        do
            local __continue48
            repeat
                if t.kind ~= "lasthit" then
                    __continue48 = true
                    break
                end
                local creep = t.creep
                local at = creep:GetLocation()
                if at == nil or at == nil or GetAmountAlongLane(h.lane, at).distance > assign then
                    __continue48 = true
                    break
                end
                local reach = reachOf(bot, creep)
                local spot = Offer.StandSpot(
                    bot:GetLocation(),
                    at,
                    reach
                )
                local why = ____exports.Why({
                    alive = true,
                    laning = true,
                    hp = hp,
                    busy = busy,
                    due = t.due,
                    gap = gapTo(bot, creep, reach),
                    walk = t.walk,
                    enemyMargin = enemyMargin(spot),
                    towerClear = towerClear(bot, spot)
                })
                if why ~= nil then
                    __continue48 = true
                    break
                end
                if best == nil or t.due < best.t.due then
                    best = {
                        t = t,
                        creep = creep,
                        gap = gapTo(bot, creep, reach)
                    }
                end
                __continue48 = true
            until true
            if not __continue48 then
                break
            end
        end
    end
    return best
end
local function begin(bot, h, now, found)
    h.n = h.n + 1
    local pid = bot:GetPlayerID()
    local push = RandomInt(0, 1) == 1
    local p = bot
    local o = {
        oid = pid * 1000 + h.n,
        push = push,
        creep = found.creep,
        cid = Telemetry.CreepId(found.creep),
        t0 = now,
        walk = found.t.walk,
        hp0 = bot:GetHealth(),
        lh0 = bot:GetLastHits(),
        dn0 = p:GetDenies(),
        hpMin = bot:GetHealth(),
        swung = false,
        released = false,
        ordered = 0,
        stock = 0,
        lastOrdered = false,
        nextSample = now
    }
    h.cur = o
    local f = front(bot, h)
    line({
        {"ph", "opp"},
        {
            "t",
            r2(now)
        },
        {"pid", pid},
        {"oid", o.oid},
        {"kind", push and "push" or "none"},
        {"cid", o.cid},
        {
            "ck",
            found.creep:GetUnitName()
        },
        {
            "chp",
            r0(found.creep:GetHealth())
        },
        {
            "due",
            r2(found.t.due)
        },
        {
            "gap",
            r0(found.gap)
        },
        {
            "walk",
            r2(found.t.walk)
        },
        {
            "hp",
            r0(bot:GetHealth() / bot:GetMaxHealth() * 100)
        },
        {
            "e_d",
            r0(nearestEnemy(bot:GetLocation()))
        },
        {
            "front_d",
            r0(dist(
                bot:GetLocation(),
                f
            ))
        },
        {
            "mode",
            bot:GetActiveMode()
        }
    })
end
local function isAttack(act)
    return act == BOT_ACTION_TYPE_ATTACK or act == BOT_ACTION_TYPE_ATTACKMOVE
end
--- Orders the push (one move order a frame) and ends it on a release; a `none` draw only watches for its release.
local function drive(bot, o, now)
    if o.released then
        return
    end
    local p = bot
    local act = p:GetCurrentActionType()
    local live = alive(o.creep)
    local gap = live and gapTo(
        bot,
        o.creep,
        reachOf(bot, o.creep)
    ) or -1
    local mode = bot:GetActiveMode()
    if o.push and o.lastOrdered and act ~= BOT_ACTION_TYPE_MOVE_TO then
        o.stock = o.stock + 1
    end
    o.lastOrdered = false
    local why = ____exports.Release({
        push = o.push,
        gone = not live,
        gap = gap,
        attacking = isAttack(act),
        laning = mode == BotMode.Laning,
        elapsed = now - o.t0,
        walk = o.walk
    })
    if why ~= nil then
        o.released = true
        local f = {
            {"ph", "rel"},
            {
                "t",
                r2(now)
            },
            {
                "pid",
                bot:GetPlayerID()
            },
            {"oid", o.oid},
            {"kind", o.push and "push" or "none"},
            {"why", why},
            {
                "dt",
                r2(now - o.t0)
            }
        }
        if why == "mode" then
            f[#f + 1] = {"mode", mode}
        end
        if o.push then
            __TS__ArrayPush(f, {"ordered", o.ordered}, {"stock", o.stock})
        end
        line(f)
        return
    end
    if not o.push or mode ~= BotMode.Laning then
        return
    end
    local reach = reachOf(bot, o.creep)
    local spot = Offer.StandSpot(
        bot:GetLocation(),
        o.creep:GetLocation(),
        reach
    )
    bot:Action_MoveToLocation(Vector(spot.x, spot.y, 0))
    o.ordered = o.ordered + 1
    o.lastOrdered = true
end
local function sample(bot, h, o, now)
    local p = bot
    local live = alive(o.creep)
    local tg = bot:GetAttackTarget()
    local onCreep = live and tg ~= nil and tg ~= nil and tg == o.creep
    if onCreep then
        o.swung = true
    end
    if bot:GetHealth() < o.hpMin then
        o.hpMin = bot:GetHealth()
    end
    local me = bot:GetLocation()
    line({
        {"ph", "s"},
        {
            "t",
            r2(now)
        },
        {
            "pid",
            bot:GetPlayerID()
        },
        {"oid", o.oid},
        {"kind", o.push and "push" or "none"},
        {
            "dt",
            r1(now - o.t0)
        },
        {
            "gap",
            live and r0(gapTo(
                bot,
                o.creep,
                reachOf(bot, o.creep)
            )) or -1
        },
        {
            "front_d",
            r0(dist(
                me,
                front(bot, h)
            ))
        },
        {
            "mode",
            bot:GetActiveMode()
        },
        {
            "act",
            p:GetCurrentActionType()
        },
        {"tgt", onCreep and 1 or 0},
        {
            "hp",
            r0(bot:GetHealth())
        },
        {
            "e_d",
            r0(nearestEnemy(me))
        },
        {
            "x",
            r0(me.x)
        },
        {
            "y",
            r0(me.y)
        }
    })
end
local function close(bot, h, o, now, isAlive)
    local p = bot
    line({
        {"ph", "end"},
        {
            "t",
            r2(now)
        },
        {
            "pid",
            bot:GetPlayerID()
        },
        {"oid", o.oid},
        {"kind", o.push and "push" or "none"},
        {"swung", o.swung and 1 or 0},
        {
            "lh",
            bot:GetLastHits() - o.lh0
        },
        {
            "dn",
            p:GetDenies() - o.dn0
        },
        {
            "hp0",
            r0(o.hp0)
        },
        {
            "hpmin",
            r0(o.hpMin)
        },
        {"alive", isAlive and 1 or 0}
    })
    h.cur = nil
    h.closedAt = now
end
--- Every frame, per hero of ours, from index.ts `tick`.
function ____exports.Tick(bot)
    if not OursOn("WalkProbe") or not bot:IsBot() then
        return
    end
    local now = DotaTime()
    if now >= ____exports.SETTINGS.Until then
        return
    end
    local h = heroOf(bot)
    local o = h.cur
    if o ~= nil then
        if not bot:IsAlive() then
            close(
                bot,
                h,
                o,
                now,
                false
            )
            return
        end
        drive(bot, o, now)
        if now >= o.nextSample then
            sample(bot, h, o, now)
            o.nextSample = o.nextSample + ____exports.SETTINGS.Sample
            if o.nextSample < now then
                o.nextSample = now + ____exports.SETTINGS.Sample
            end
        end
        if now - o.t0 >= ____exports.SETTINGS.Window then
            close(
                bot,
                h,
                o,
                now,
                true
            )
        end
        return
    end
    if not bot:IsAlive() or bot:GetActiveMode() ~= BotMode.Laning or now - h.closedAt < ____exports.SETTINGS.Rest then
        return
    end
    local found = find(bot, h, now)
    if found ~= nil then
        begin(bot, h, now, found)
    end
end
return ____exports
