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
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local LaneOffers = require(GetScriptDirectory().."/FunLib/humaniser/lane_offers")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
____exports.SETTINGS = {Within = 1, WaitSlack = 1.5, ScanEvery = 0.1, Sooner = 0.3}
local NAME = "lane_creep"
local HOST = BotMode.Laning
--- Which offered creep to go for: a last hit before a deny, within a kind the soonest eta, their ranged creep on a tie; only
-- creeps the hero reaches in time (LaneOffers.Reachable). With `current` (the creep an attempt waits on, still offered): keep
-- it unless a last hit comes due `Sooner` before it, or it is a deny and a last hit is on offer.
function ____exports.Pick(targets, current)
    local best
    for ____, t in ipairs(targets) do
        do
            local __continue3
            repeat
                if t.kind == "prehit" or t ~= current and not LaneOffers.Reachable(t) then
                    __continue3 = true
                    break
                end
                if best == nil then
                    best = t
                elseif t.kind ~= best.kind then
                    if t.kind == "lasthit" then
                        best = t
                    end
                elseif t.eta < best.eta or t.eta == best.eta and t.ranged and not best.ranged then
                    best = t
                end
                __continue3 = true
            until true
            if not __continue3 then
                break
            end
        end
    end
    if current == nil or best == nil or best == current then
        return best
    end
    if best.kind == "lasthit" and (current.kind == "deny" or best.eta + ____exports.SETTINGS.Sooner < current.eta) then
        return best
    end
    return current
end
local attempts = {}
function ____exports.Reset()
    for k in pairs(attempts) do
        attempts[k] = nil
    end
end
local function offers(bot)
    return Tasks.Verbs().laneTargets(bot, {within = ____exports.SETTINGS.Within})
end
--- The attempt's interrupt, asked every frame it waits: true when its creep should be left. Never once the swing is ordered.
local function leave(bot, a)
    if a.swinging then
        return false
    end
    local now = DotaTime()
    if now - a.scanAt < ____exports.SETTINGS.ScanEvery then
        return false
    end
    a.scanAt = now
    local offered = offers(bot)
    local still
    for ____, o in ipairs(offered) do
        if o.creep == a.creep and o.kind == a.kind then
            still = o
        end
    end
    local next = ____exports.Pick(offered, still)
    if still ~= nil and next == still then
        return false
    end
    a.cut = still == nil and "lost" or "sooner"
    return true
end
local function finish(bot, r)
    local pid = bot:GetPlayerID()
    local a = attempts[pid]
    attempts[pid] = nil
    if a == nil then
        return
    end
    local ____Telemetry_Event_3 = Telemetry.Event
    local ____array_2 = __TS__SparseArrayNew(
        {"pid", pid},
        {"cid", a.cid},
        {"k", a.kind == "deny" and "dn" or "lh"},
        {
            "eta",
            math.floor(a.eta * 100) / 100
        },
        {
            "walk",
            math.floor(a.walk * 100) / 100
        },
        {
            "dur",
            math.floor((DotaTime() - a.t0) * 100) / 100
        },
        {"sw", a.swung and 1 or 0},
        {"res", r.success and "ok" or r.reason}
    )
    local ____temp_1
    if r.reason == "interrupted" then
        ____temp_1 = a.cut
    else
        local ____temp_0
        if r.reason == "preempted" then
            ____temp_0 = r.message
        else
            ____temp_0 = nil
        end
        ____temp_1 = ____temp_0
    end
    __TS__SparseArrayPush(____array_2, {"cut", ____temp_1})
    ____Telemetry_Event_3(
        "lane_creep",
        {__TS__SparseArraySpread(____array_2)}
    )
end
local function begin(bot, t)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local a = {
        creep = t.creep,
        kind = t.kind == "deny" and "deny" or "lasthit",
        cid = Telemetry.CreepId(t.creep),
        t0 = now,
        eta = t.eta,
        walk = t.walk,
        scanAt = now,
        swinging = false,
        swung = false
    }
    local ok = Tasks.Start(
        bot,
        {
            name = NAME,
            host = HOST,
            preemptAfter = 1,
            stallAfter = 4,
            onEnd = function(r) return finish(bot, r) end
        },
        function(ctx)
            local opts = {
                target = t.creep,
                maxWait = t.eta + ____exports.SETTINGS.WaitSlack,
                interruptIf = function() return leave(bot, a) end,
                onPhase = function(p)
                    a.swinging = p == "swing"
                    if a.swinging then
                        a.swung = true
                    end
                end
            }
            if a.kind == "deny" then
                return ctx.deny(opts)
            end
            return ctx.lastHit(opts)
        end
    )
    if ok then
        attempts[pid] = a
    end
    return ok
end
--- The laning frame's order for the lane's creeps: steps the attempt under way, or begins one on the creep `Pick` chooses and
-- steps it. False when no creep is worth going for now (the frame is the next row's) or another job's task has the hero.
function ____exports.Step(bot)
    local run = Tasks.Running(bot)
    if run ~= nil and run.name ~= NAME then
        return false
    end
    if run == nil then
        if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then
            return false
        end
        local t = ____exports.Pick(offers(bot))
        if t == nil or not begin(bot, t) then
            return false
        end
    end
    Tasks.Step(bot, HOST)
    return true
end
return ____exports
