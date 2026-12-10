--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Claims = require(GetScriptDirectory().."/FunLib/humaniser/claims")
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local ____human_on = require(GetScriptDirectory().."/FunLib/humaniser/human_on")
local HumanOn = ____human_on.HumanOn
local REACH = ____human_on.REACH
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local TripTable = require(GetScriptDirectory().."/FunLib/humaniser/states/trip_table")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
____exports.SETTINGS = {
    Step = 200,
    TowerMargin = 200,
    Backstop = 3,
    Tolerance = 50,
    Look = 1600,
    Along = 0.02
}
local NAME = "handsoff"
--- The task's host: the decider's (farm).
local HOST = BotMode.Farm
local running = {}
--- Per hero: the creeps already held once, and the second each was first seen (the slot).
local done = {}
local seen = {}
function ____exports.ResetCache()
    for ____, t in ipairs({running, done, seen}) do
        for k in pairs(t) do
            t[k] = nil
        end
    end
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
local function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
local function rankOf(u)
    return TripTable.RankOf(
        "creep",
        LaneConfig.PositionOf(u)
    )
end
--- A hero with a teammate who can rank under it on a creep: whom the row is for.
local function rowWho(bot)
    return bot:IsBot() and TripTable.Outranked(
        "creep",
        LaneConfig.PositionOf(bot)
    )
end
--- The enemy lane creep the hero is attacking, if any.
local function creepTarget(bot)
    local t = bot:GetAttackTarget()
    if t == nil or t == nil or not t:IsAlive() or t:GetTeam() == bot:GetTeam() then
        return nil
    end
    return LaneConfig.IsLaneCreepName(t:GetUnitName()) and t or nil
end
--- The teammate of a lower `creep` cell on the creep: our creep row's last-hit claim on it first (a core it holds), else the nearest
-- alive and on it: a human by `HumanOn`, a bot not in stock's retreat and within `REACH`.
local function mateOn(bot, creep, cid, reads)
    local mine = rankOf(bot)
    if mine == nil then
        return nil
    end
    local claimed = {}
    for ____, c in ipairs(reads.claims.ClaimsOn(reads.claims.CreepTarget(cid))) do
        if c.k == "lh" and c.rank ~= nil and c.rank < mine then
            claimed[c.pid] = true
        end
    end
    local pid = bot:GetPlayerID()
    local best
    do
        local i = 1
        while i <= 5 do
            do
                local __continue17
                repeat
                    local m = GetTeamMember(i)
                    if m == nil or m == nil or m:GetPlayerID() == pid or not m:IsAlive() then
                        __continue17 = true
                        break
                    end
                    local rank = rankOf(m)
                    if rank == nil or rank >= mine then
                        __continue17 = true
                        break
                    end
                    local mpid = m:GetPlayerID()
                    local d = GetUnitToUnitDistance(m, creep)
                    if claimed[mpid] == true then
                        return {unit = m, pid = mpid, kind = "row", d = d}
                    end
                    local ____temp_0
                    if not m:IsBot() then
                        ____temp_0 = not HumanOn(m, creep)
                    else
                        ____temp_0 = m:GetActiveMode() == BotMode.Retreat or d > REACH
                    end
                    if ____temp_0 then
                        __continue17 = true
                        break
                    end
                    if best == nil or d < best.d then
                        best = {
                            unit = m,
                            pid = mpid,
                            kind = m:IsBot() and "bot" or "human",
                            d = d
                        }
                    end
                    __continue17 = true
                until true
                if not __continue17 then
                    break
                end
            end
            i = i + 1
        end
    end
    return best
end
--- True when the spot is inside a live enemy tower's reach plus the margin.
local function underTheirTower(bot, p)
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.Look, true) or ({})) do
        if t:IsAlive() and dist(
            t:GetLocation(),
            p
        ) <= WorldFacts.TowerReach(t, 868) + ____exports.SETTINGS.TowerMargin then
            return true
        end
    end
    return false
end
--- The spot: `Step` across the lane's direction at the hero, on the side farther from the nearest enemy hero it sees; a side inside an
-- enemy tower's reach is refused; with both refused, `Step` towards our nearest tower. No lane read: no spot (the hero stands).
local function spotOf(bot)
    local me = bot:GetLocation()
    local lane = bot:GetAssignedLane()
    local at = GetAmountAlongLane(lane, me)
    if at == nil or at.amount == nil then
        return {side = "none"}
    end
    local a = GetLocationAlongLane(
        lane,
        math.max(0, at.amount - ____exports.SETTINGS.Along)
    )
    local b = GetLocationAlongLane(
        lane,
        math.min(1, at.amount + ____exports.SETTINGS.Along)
    )
    local dx = b.x - a.x
    local dy = b.y - a.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then
        return {side = "none"}
    end
    local nx = -dy / len
    local ny = dx / len
    local l = Vector(me.x + nx * ____exports.SETTINGS.Step, me.y + ny * ____exports.SETTINGS.Step, me.z)
    local r = Vector(me.x - nx * ____exports.SETTINGS.Step, me.y - ny * ____exports.SETTINGS.Step, me.z)
    local enemy
    local ed = math.huge
    for ____, e in ipairs(bot:GetNearbyHeroes(____exports.SETTINGS.Look, true, BotMode.None) or ({})) do
        do
            local __continue30
            repeat
                if e == nil or e == nil or not e:IsAlive() then
                    __continue30 = true
                    break
                end
                local d = dist(
                    me,
                    e:GetLocation()
                )
                if d < ed then
                    ed = d
                    enemy = e:GetLocation()
                end
                __continue30 = true
            until true
            if not __continue30 then
                break
            end
        end
    end
    local order = enemy ~= nil and dist(r, enemy) > dist(l, enemy) and ({{r, "r"}, {l, "l"}}) or ({{l, "l"}, {r, "r"}})
    for ____, ____value in ipairs(order) do
        local p = ____value[1]
        local side = ____value[2]
        if not underTheirTower(bot, p) then
            return {spot = p, side = side}
        end
    end
    local own = (bot:GetNearbyTowers(____exports.SETTINGS.Look * 2, false) or ({}))[1]
    if own == nil then
        return {spot = order[1][1], side = order[1][2]}
    end
    local t = own:GetLocation()
    local d = dist(me, t)
    if d < 1 then
        return {side = "none"}
    end
    return {
        spot = Vector(me.x + (t.x - me.x) / d * ____exports.SETTINGS.Step, me.y + (t.y - me.y) / d * ____exports.SETTINGS.Step, me.z),
        side = "back"
    }
end
local function lineOf(p)
    return {
        kind = NAME,
        key = tostring(p.cid),
        slot = p.slot,
        want = true,
        fields = {
            {"lane", p.lane},
            {"hofc", p.cid},
            {
                "hofh",
                r2(p.creep:GetHealth() / math.max(
                    1,
                    p.creep:GetMaxHealth()
                ))
            },
            {"hofp", p.mate.pid},
            {"hofk", p.mate.kind},
            {
                "hofd",
                math.floor(p.mate.d + 0.5)
            },
            {"hofs", p.side}
        }
    }
end
--- Why the hold ends now, if it does: the creep's death, or the teammate no longer on it.
local function endWhy(h)
    local p = h.plan
    if not p.creep:IsAlive() then
        return "died"
    end
    local m = p.mate.unit
    if not m:IsAlive() then
        return "mate"
    end
    if p.mate.kind == "row" then
        for ____, c in ipairs(Claims.ClaimsOn(Claims.CreepTarget(p.cid))) do
            if c.pid == p.mate.pid and c.k == "lh" then
                return nil
            end
        end
    end
    if not m:IsBot() then
        local ____HumanOn_result_1
        if HumanOn(m, p.creep) then
            ____HumanOn_result_1 = nil
        else
            ____HumanOn_result_1 = "mate"
        end
        return ____HumanOn_result_1
    end
    if m:GetActiveMode() == BotMode.Retreat or GetUnitToUnitDistance(m, p.creep) > REACH then
        return "mate"
    end
    return nil
end
local function jobLine(bot, h, phase, why, extra)
    if extra == nil then
        extra = {}
    end
    local fields = {
        {
            "pid",
            bot:GetPlayerID()
        },
        {"job", NAME},
        {"aid", h.aid},
        {"phase", phase},
        {"why", why},
        {"host", HOST},
        {
            "tgt",
            "creep:" .. tostring(h.plan.cid)
        }
    }
    for ____, f in ipairs(extra) do
        fields[#fields + 1] = f
    end
    Telemetry.Event("job", fields)
end
local body = __TS__Generator(function(ctx, h)
    local spot = h.plan.spot
    local r = __TS__DelegatedYield(ctx.holdAt(
        function() return spot end,
        {
            tolerance = ____exports.SETTINGS.Tolerance,
            scatter = 0,
            deadline = h.t0 + ____exports.SETTINGS.Backstop,
            interruptIf = function()
                h["end"] = endWhy(h)
                return h["end"] ~= nil
            end
        }
    ))
    if r.reason == "timeout" then
        h["end"] = "backstop"
    end
    return (h["end"] == "died" or h["end"] == "mate") and ctx.ok() or r
end)
local function finish(bot, res)
    local pid = bot:GetPlayerID()
    local h = running[pid]
    running[pid] = nil
    if h == nil then
        return
    end
    local ____temp_3
    if res.reason == "preempted" then
        ____temp_3 = Decider.LetGo(bot) and "retreat" or nil
    else
        local ____temp_2
        if res.reason == "cancelled" then
            ____temp_2 = res.message
        else
            ____temp_2 = nil
        end
        ____temp_3 = ____temp_2
    end
    local cut = ____temp_3
    jobLine(
        bot,
        h,
        "end",
        res.success and "ok" or res.reason,
        {
            {"cut", cut},
            {"hofw", h["end"]},
            {
                "hofl",
                r2(DotaTime() - h.t0)
            },
            {"hp0", h.hp0},
            {
                "hp1",
                math.floor(bot:GetHealth())
            }
        }
    )
end
--- The slot of a creep: the second this hero first saw the situation on it.
local function slotOf(pid, cid, now)
    local s = seen[pid]
    if s == nil then
        s = {}
        seen[pid] = s
    end
    if s[cid] == nil then
        s[cid] = now
    end
    return s[cid]
end
--- The row's `wants`: the target while a hold runs; else, for a hero in Valve's laning attacking an enemy lane creep a lower-cell
-- teammate is on and not yet held, a start (as a shadow, the line alone). A memo of the slot's first second is its only state.
local function rowWants(bot, reads, shadow)
    local pid = bot:GetPlayerID()
    local h = running[pid]
    if h ~= nil then
        return {tgt = "handsoff:" .. tostring(h.plan.cid)}
    end
    if not bot:IsAlive() or Drill.Held(bot) or bot:GetActiveMode() ~= BotMode.Laning then
        return nil
    end
    local creep = creepTarget(bot)
    if creep == nil then
        return nil
    end
    local cid = Telemetry.CreepId(creep)
    local ____opt_4 = done[pid]
    if (____opt_4 and ____opt_4[cid]) == true or Decider.Closed(
        bot,
        NAME,
        tostring(cid)
    ) then
        return nil
    end
    local mate = mateOn(bot, creep, cid, reads)
    if mate == nil then
        return nil
    end
    local ____spotOf_result_6 = spotOf(bot)
    local spot = ____spotOf_result_6.spot
    local side = ____spotOf_result_6.side
    local p = {
        cid = cid,
        creep = creep,
        mate = mate,
        spot = spot,
        side = side,
        slot = slotOf(
            pid,
            cid,
            DotaTime()
        ),
        lane = bot:GetAssignedLane()
    }
    local line = lineOf(p)
    if shadow == true then
        return {line = line}
    end
    if Tasks.Jobs() == nil then
        return nil
    end
    return {
        tgt = "handsoff:" .. tostring(cid),
        at = spot,
        secs = ____exports.SETTINGS.Backstop,
        line = line,
        data = p
    }
end
--- The row's `begin`: starts the hold its offer carries.
local function rowBegin(bot, offer)
    local pid = bot:GetPlayerID()
    local p = offer.data
    if p == nil then
        return false
    end
    local h = {
        aid = 0,
        plan = p,
        t0 = DotaTime(),
        hp0 = math.floor(bot:GetHealth())
    }
    local ok = Tasks.Start(
        bot,
        {
            name = NAME,
            host = HOST,
            preemptAfter = 0.5,
            stallAfter = ____exports.SETTINGS.Backstop + 2,
            onEnd = function(res) return finish(bot, res) end
        },
        function(ctx) return body(ctx, h) end
    )
    if not ok then
        return false
    end
    h.aid = Telemetry.NextAid(pid)
    offer.aid = h.aid
    local d = done[pid]
    if d == nil then
        d = {}
        done[pid] = d
    end
    d[p.cid] = true
    running[pid] = h
    jobLine(bot, h, "start", "go")
    jobLine(
        bot,
        h,
        "step",
        "go",
        {{"hold", "soft"}}
    )
    return true
end
--- The row's verb: one frame of the hold; true once it has ended.
local function rowStep(bot)
    Tasks.Step(bot, HOST)
    return running[bot:GetPlayerID()] == nil
end
local function rowTick(bot, _reads, on)
    if on then
        Tasks.Tick(bot)
    end
end
--- The decider's row (registered in index.ts below the harass row, so a deny or harass the rows above offer comes first).
____exports.ROW = {
    name = NAME,
    switch = "HandsOff",
    who = rowWho,
    tick = rowTick,
    wants = rowWants,
    begin = rowBegin,
    step = rowStep,
    soft = true
}
return ____exports
