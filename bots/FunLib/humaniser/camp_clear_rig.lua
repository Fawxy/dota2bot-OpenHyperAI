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
local UnitType = ____dota.UnitType
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
____exports.SETTINGS = {
    StandOff = 600,
    QuietRange = 1500,
    HPFloor = 0.15,
    Timeout = 90,
    CampRadius = CampClear.SETTINGS.CampRadius
}
local FOUNTAIN = {[2] = {-6619, -6336, 384}, [3] = {6624, 6368, 392}}
local runs = {}
local function r1(v)
    return math.floor(v * 10 + 0.5) / 10
end
local function r2(v)
    return math.floor(v * 100 + 0.5) / 100
end
local function share(bot)
    return bot:GetHealth() / math.max(
        bot:GetMaxHealth(),
        1
    )
end
local function laneCreeps(bot)
    local n = 0
    for ____, enemy in ipairs({true, false}) do
        for ____, c in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.QuietRange, enemy) or ({})) do
            if c:IsAlive() then
                n = n + 1
            end
        end
    end
    return n
end
local function aliveAt(spawner)
    local centre = Camps.BoxCenter(spawner)
    local out = {}
    for ____, u in ipairs(GetUnitList(UnitType.NeutralCreeps) or ({})) do
        do
            local __continue12
            repeat
                if u == nil or u == nil or u:IsNull() or not u:IsAlive() then
                    __continue12 = true
                    break
                end
                local at = u:GetLocation()
                if at == nil or at == nil then
                    __continue12 = true
                    break
                end
                if math.sqrt((at.x - centre.x) ^ 2 + (at.y - centre.y) ^ 2) <= ____exports.SETTINGS.CampRadius then
                    out[#out + 1] = u
                end
                __continue12 = true
            until true
            if not __continue12 then
                break
            end
        end
    end
    return out
end
--- The neutrals counted at the cast's camp, for the wait and ready lines.
function ____exports.Count(bot)
    local sp = CampRead.SpawnerFor(bot)
    local ____temp_0
    if sp == nil then
        ____temp_0 = nil
    else
        ____temp_0 = CampClear.SeenAt(sp)
    end
    return ____temp_0
end
--- The ready check `camp`: the cast's camp shows `n` neutrals in sight and no lane creep is near the cast.
function ____exports.Ready(bot, n)
    local sp = CampRead.SpawnerFor(bot)
    if sp == nil then
        return "nocamp"
    end
    if CampClear.SeenAt(sp) ~= n then
        return "camp"
    end
    if laneCreeps(bot) > 0 then
        return "lane"
    end
    return nil
end
--- The side of the box the cast stands on, east for Radiant's camp and west for Dire's: the open side by `tools/map/map.js seen` (a tree
-- line hides the camp from the fountain side: the first run saw none from there, cn 0 in every rep).
local OPEN_SIDE = {[2] = 1, [3] = -1}
--- Where the cast stands for the rep: StandOff from the camp's box centre on its open side.
function ____exports.Stand(bot)
    local sp = CampRead.SpawnerFor(bot)
    if sp == nil then
        return nil
    end
    local c = Camps.BoxCenter(sp)
    return Drill.PassableNear(Vector(
        c.x + (OPEN_SIDE[bot:GetTeam()] or 1) * ____exports.SETTINGS.StandOff,
        c.y,
        c.z
    ))
end
local function endOf(r)
    if r.success then
        return r.message or "ok"
    end
    if r.reason == "interrupted" then
        return r.message or "interrupted"
    end
    if r.reason == "timeout" then
        return "timeout"
    end
    return r.message ~= nil and (r.reason .. ":") .. r.message or r.reason
end
local function model(run)
    local l = run.paths.live
    return {
        {
            "mls",
            l ~= nil and r1(l.secs) or nil
        },
        {
            "mlh",
            l ~= nil and r2(l.hp) or nil
        },
        {"mln", run.paths.seen},
        {
            "mts",
            r1(run.paths.table.secs)
        },
        {
            "mth",
            r2(run.paths.table.hp)
        },
        {"stk", run.stacks}
    }
end
local function line(bot, run, ph, extra)
    local ____Telemetry_EventUntyped_2 = Telemetry.EventUntyped
    local ____array_1 = __TS__SparseArrayNew(
        {"ph", ph},
        {
            "pid",
            bot:GetPlayerID()
        },
        {
            "team",
            bot:GetTeam()
        },
        {"hero", (string.gsub(
            bot:GetUnitName(),
            "^npc_dota_hero_",
            ""
        ))},
        {"rep", run.rep},
        {"kind", run.kind},
        {"lvl", run.lvl0},
        {"cidx", run.spawner.idx},
        {"ctype", run.spawner.type},
        {"n0", run.n0},
        unpack(model(run))
    )
    __TS__SparseArrayPush(
        ____array_1,
        {
            "atk",
            r1(run.atk)
        },
        {
            "spa",
            r2(run.spa)
        },
        {
            "arm",
            r1(run.arm)
        },
        {
            "mhp",
            math.floor(run.hpMax + 0.5)
        },
        {
            "regen",
            r2(run.regen)
        },
        unpack(extra)
    )
    ____Telemetry_EventUntyped_2(
        "camp_clear",
        {__TS__SparseArraySpread(____array_1)}
    )
end
local function finish(run, ____end)
    if run["end"] ~= nil then
        return
    end
    run["end"] = ____end
    run.endAt = DotaTime()
end
local function result(bot, run)
    run.logged = true
    local killed = 0
    for ____, u in ipairs(run.units) do
        if u:IsNull() or not u:IsAlive() then
            killed = killed + 1
        end
    end
    local secs = run.firstAt ~= nil and run.endAt - run.firstAt or nil
    line(
        bot,
        run,
        "result",
        {
            {"end", run["end"]},
            {
                "secs",
                secs ~= nil and r1(secs) or nil
            },
            {
                "lead",
                run.firstAt ~= nil and r1(run.firstAt - run.released) or nil
            },
            {
                "hpl",
                run.hp0 ~= nil and r2(math.max(0, run.hp0 - run.hpNow)) or nil
            },
            {
                "hp0",
                run.hp0 ~= nil and r2(run.hp0) or nil
            },
            {
                "hpmin",
                r2(run.hpMin)
            },
            {"killed", killed},
            {"maxn", run.maxN},
            {"lanes", run.lanes},
            {
                "lvl1",
                bot:GetLevel()
            }
        }
    )
end
local body = __TS__Generator(function(bot, spawner)
    local plan = {
        at = Camps.BoxCenter(spawner),
        deadline = DotaTime() + ____exports.SETTINGS.Timeout
    }
    return __TS__DelegatedYield(Tasks.Jobs().clearCamp(bot, plan))
end)
--- Ready passed: the model for this hero and camp, then the clear.
function ____exports.Release(bot, rep, kind, _end)
    local sp = CampRead.SpawnerFor(bot)
    if sp == nil then
        return
    end
    local units = aliveAt(sp)
    local sets = CampRead.SETTINGS.SetSize[sp.type]
    local stacks = math.max(0, #units / sets - 1)
    local a = bot
    local hp = share(bot)
    local ____rep_7 = rep
    local ____kind_8 = kind
    local ____DotaTime_result_9 = DotaTime()
    local ____units_10 = units
    local ____temp_11 = #units
    local ____CampClear_PlanPaths_result_12 = CampClear.PlanPaths(bot, sp, stacks)
    local ____stacks_13 = stacks
    local ____temp_14 = bot:GetLevel()
    local ____temp_15 = bot:GetAttackDamage()
    local ____opt_3 = a.GetSecondsPerAttack
    local ____temp_16 = ____opt_3 and ____opt_3(a) or 0
    local ____opt_5 = a.GetArmor
    local run = {
        rep = ____rep_7,
        kind = ____kind_8,
        released = ____DotaTime_result_9,
        spawner = sp,
        units = ____units_10,
        n0 = ____temp_11,
        paths = ____CampClear_PlanPaths_result_12,
        stacks = ____stacks_13,
        lvl0 = ____temp_14,
        atk = ____temp_15,
        spa = ____temp_16,
        arm = ____opt_5 and ____opt_5(a) or 0,
        hpMax = bot:GetMaxHealth(),
        regen = bot:GetHealthRegen(),
        lastAtk = bot:GetLastAttackTime(),
        hpMin = hp,
        hpNow = hp,
        maxN = #units,
        lanes = laneCreeps(bot),
        logged = false
    }
    runs[bot:GetPlayerID()] = run
    line(
        bot,
        run,
        "start",
        {{
            "hp",
            r2(hp)
        }}
    )
    local ok = Tasks.Start(
        bot,
        {
            name = "campclear",
            host = BotMode.Farm,
            preemptAfter = 5,
            stallAfter = 5,
            guard = function() return share(bot) <= ____exports.SETTINGS.HPFloor and "hp" or nil end,
            onEnd = function(r) return finish(
                run,
                endOf(r)
            ) end
        },
        function() return body(bot, sp) end
    )
    if not ok then
        finish(run, "refused")
    end
end
--- Every frame: the run's tracking, and its end when its rep does (the verb cancelled, the result logged once).
function ____exports.Tick(bot, rep)
    local run = runs[bot:GetPlayerID()]
    if run == nil or run.logged then
        return
    end
    if run["end"] == nil then
        if rep ~= run.rep then
            Tasks.Cancel(bot, "cancelled", "rep_end")
            finish(run, "rep_end")
        elseif not bot:IsAlive() then
            Tasks.Cancel(bot, "cancelled", "dead")
            finish(run, "dead")
        end
    end
    if run["end"] == nil then
        local hp = share(bot)
        run.hpNow = hp
        run.hpMin = math.min(run.hpMin, hp)
        local at = bot:GetLastAttackTime()
        if run.firstAt == nil and at > run.lastAtk then
            run.firstAt = DotaTime()
            run.hp0 = hp
        end
        run.lastAtk = at
        run.maxN = math.max(
            run.maxN,
            #aliveAt(run.spawner)
        )
        run.lanes = math.max(
            run.lanes,
            laneCreeps(bot)
        )
        return
    end
    result(bot, run)
end
--- The host's Think: the verb's step while it runs, then the walk to the fountain (the measurement is over; nothing retreats during it). False for no run this rep.
function ____exports.Step(bot, rep)
    local run = runs[bot:GetPlayerID()]
    if run == nil or run.rep ~= rep then
        return false
    end
    if run["end"] == nil then
        Tasks.Step(bot, BotMode.Farm)
        return true
    end
    local x, y, z = unpack(FOUNTAIN[bot:GetTeam()])
    bot:Action_MoveToLocation(Vector(x, y, z))
    return true
end
return ____exports
