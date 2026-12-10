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
local finish
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local CampClear = require(GetScriptDirectory().."/FunLib/humaniser/camp_clear")
local CampPrice = require(GetScriptDirectory().."/FunLib/humaniser/camp_price")
local ____farm_loop = require(GetScriptDirectory().."/FunLib/humaniser/farm_loop")
local TAKE = ____farm_loop.SETTINGS
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Overrides = require(GetScriptDirectory().."/FunLib/humaniser/overrides")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
function finish(run, ____end)
    if run["end"] ~= nil then
        return
    end
    run["end"] = ____end
    run.endAt = DotaTime()
end
____exports.SETTINGS = {
    StandOff = 600,
    QuietRange = 1500,
    HPFloor = 0.15,
    Timeout = 90,
    CampRadius = CampClear.SETTINGS.CampRadius,
    StepKind = "n3k",
    WaveKind = "n3w",
    WaveRange = 700,
    Slots = 6,
    PriceDrill = "camp-price"
}
local runs = {}
local function r1(v)
    return math.floor(v * 10 + 0.5) / 10
end
local function r2(v)
    return math.floor(v * 100 + 0.5) / 100
end
local function abilityAt(bot, slot)
    local a = bot:GetAbilityInSlot(slot)
    local ____temp_0
    if a == nil or a == nil or a:IsNull() then
        ____temp_0 = nil
    else
        ____temp_0 = a
    end
    return ____temp_0
end
--- The ability slots the hero has and shows (`slot:level` pairs: whether a passive is skilled is read here).
local function levels(bot, names)
    local out = {}
    do
        local i = 0
        while i < ____exports.SETTINGS.Slots do
            local a = abilityAt(bot, i)
            if a ~= nil and not a:IsHidden() then
                out[#out + 1] = (tostring(i) .. ":") .. tostring(names and a:GetName() or a:GetLevel())
            end
            i = i + 1
        end
    end
    return table.concat(out, ",")
end
local function sumHp(units, max)
    local t = 0
    for ____, u in ipairs(units) do
        if not u:IsNull() and (max or u:IsAlive()) then
            t = t + (max and u:GetMaxHealth() or u:GetHealth())
        end
    end
    return t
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
local function strayCreeps(bot, run)
    local c = Camps.BoxCenter(run.spawner)
    local n = 0
    for ____, enemy in ipairs({true, false}) do
        for ____, u in ipairs(bot:GetNearbyLaneCreeps(____exports.SETTINGS.QuietRange, enemy) or ({})) do
            do
                local __continue21
                repeat
                    if not u:IsAlive() then
                        __continue21 = true
                        break
                    end
                    if not enemy and run.kind == ____exports.SETTINGS.WaveKind and GetUnitToLocationDistance(u, c) <= ____exports.SETTINGS.WaveRange then
                        __continue21 = true
                        break
                    end
                    n = n + 1
                    __continue21 = true
                until true
                if not __continue21 then
                    break
                end
            end
        end
    end
    return n
end
--- The hero's own lane creeps alive within WaveRange of the camp's box centre.
local function waveAlive(bot, sp)
    local c = Camps.BoxCenter(sp)
    local n = 0
    for ____, u in ipairs(bot:GetNearbyLaneCreeps(1600, false) or ({})) do
        if u:IsAlive() and GetUnitToLocationDistance(u, c) <= ____exports.SETTINGS.WaveRange then
            n = n + 1
        end
    end
    return n
end
--- The neutrals counted at the cast's camp, for the wait and ready lines.
function ____exports.Count(bot)
    local sp = CampRead.SpawnerFor(bot)
    local ____temp_1
    if sp == nil then
        ____temp_1 = nil
    else
        ____temp_1 = CampClear.SeenAt(sp)
    end
    return ____temp_1
end
--- The ready check `camp`: the cast's camp shows `n` or `n + 1` neutrals in sight (Radiant's small camp can spawn four) and no lane creep is near the cast.
function ____exports.Ready(bot, n)
    local sp = CampRead.SpawnerFor(bot)
    if sp == nil then
        return "nocamp"
    end
    local seen = CampClear.SeenAt(sp)
    if seen < n or seen > n + 1 then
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
--- `dist` from the camp's box centre on its open side.
local function standOf(sp, team, dist)
    local c = Camps.BoxCenter(sp)
    return Drill.PassableNear(Vector(c.x + (OPEN_SIDE[team] or 1) * dist, c.y, c.z))
end
--- Where the cast stands for the rep: `dist` (default StandOff) from the camp's box centre on its open side.
function ____exports.Stand(bot, dist)
    if dist == nil then
        dist = ____exports.SETTINGS.StandOff
    end
    local sp = CampRead.SpawnerFor(bot)
    local ____temp_2
    if sp == nil then
        ____temp_2 = nil
    else
        ____temp_2 = standOf(
            sp,
            bot:GetTeam(),
            dist
        )
    end
    return ____temp_2
end
--- The row's own question, asked of the hero's reach: the nearest camp of its side within `MaxDist` that holds one or more on the stored record or in sight.
local function rowCamp(bot)
    for ____, c in ipairs(CampRead.InReach(
        bot:GetLocation(),
        TAKE.MaxDist
    )) do
        do
            local __continue38
            repeat
                if c.spawner.team ~= bot:GetTeam() then
                    __continue38 = true
                    break
                end
                local seen = CampClear.SeenAt(c.spawner)
                local n = math.max(
                    seen,
                    CampRead.Peek(c.spawner).n
                )
                if n >= 1 then
                    return {
                        idx = c.spawner.idx,
                        n = n,
                        vis = seen > 0 or CampRead.CampStateOf(c.spawner).vis
                    }
                end
                __continue38 = true
            until true
            if not __continue38 then
                break
            end
        end
    end
    return nil
end
--- Drill farm-loop's ready checks for the cast: it stands `dist` [min, max] from its safe lane's small camp's box centre, has no attack target, no lane
-- creep is within the row's quiet range, and the row's own question holds (`rowCamp`). `fog`: that small camp is also out of sight.
function ____exports.FarmReady(bot, mode, dist)
    local sp = CampRead.SpawnerFor(bot)
    if sp == nil then
        return "nocamp"
    end
    local d = GetUnitToLocationDistance(
        bot,
        Camps.BoxCenter(sp)
    )
    if d < dist[1] or d > dist[2] then
        return "dist"
    end
    if bot:GetAttackTarget() ~= nil and bot:GetAttackTarget() ~= nil then
        return "target"
    end
    for ____, enemy in ipairs({true, false}) do
        for ____, c in ipairs(bot:GetNearbyLaneCreeps(TAKE.QuietRange, enemy) or ({})) do
            if c:IsAlive() then
                return "lane"
            end
        end
    end
    if rowCamp(bot) == nil then
        return "camp"
    end
    if mode == "fog" and (CampClear.SeenAt(sp) > 0 or CampRead.CampStateOf(sp).vis) then
        return "insight"
    end
    return nil
end
--- The facts drill farm-loop logs on the cast's ready line: the placement, the record of its small camp, the row's `From` and its switch, the row's camp, the level and the items held.
function ____exports.Facts(bot)
    local sp = CampRead.SpawnerFor(bot)
    local from = Overrides.Get("FarmFrom")
    local rc = rowCamp(bot)
    return {
        cd = sp ~= nil and math.floor(GetUnitToLocationDistance(
            bot,
            Camps.BoxCenter(sp)
        ) + 0.5) or nil,
        cr = sp ~= nil and CampRead.Peek(sp).n or nil,
        fr = type(from) == "number" and from or TAKE.From,
        sw = Ours.On("FarmLoop") and 1 or 0,
        rci = rc and rc.idx,
        rcn = rc and rc.n,
        rcv = rc ~= nil and (rc.vis and 1 or 0) or nil,
        rlv = bot:GetLevel(),
        riw = bot:GetNetWorth() - bot:GetGold()
    }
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
local function priceFields(run)
    local p = run.price
    local m = run.model
    if p == nil or m == nil then
        return {}
    end
    return {
        {
            "ppsecs",
            r1(p.secs)
        },
        {
            "pphp",
            r2(p.hp)
        },
        {
            "pmsecs",
            r1(m.secs)
        },
        {
            "pmhp",
            r2(m.hp)
        },
        {
            "pmgross",
            r2(m.gross)
        },
        {
            "pfs",
            r2(p.f.fs)
        },
        {
            "pfh",
            p.f.fh ~= nil and r2(p.f.fh) or nil
        },
        {"pfn", p.f.n},
        {"pfnh", p.f.nh},
        {"pcset", p.f.set},
        {"pbase", p.base}
    }
end
--- Drill camp-price: what the clear taught the hero's factors, on the result line.
local function learnFields(bot, run, secs)
    local m = run.model
    if m == nil or secs == nil or run.hp0 == nil or m.pool <= 0 then
        return {}
    end
    local share = (m.pool - CampClear.PoolOf(run.units)) / m.pool
    local gross = math.max(0, run.hp0 - run.hpNow) + bot:GetHealthRegen() * secs / math.max(run.hpMax, 1)
    local spend = run.mpSpent
    local ended = run["end"] == "cleared" or run["end"] == "guard" or run["end"] == "hp" or run["end"] == "timeout"
    local taught = ended and run.maxN <= m.n
    local ____taught_7
    if taught then
        ____taught_7 = CampPrice.Learn(
            bot:GetPlayerID(),
            {
                type = run.spawner.type,
                msecs = m.secs,
                mgross = m.gross,
                secs = secs,
                gross = gross,
                share = share,
                spend = spend
            }
        )
    else
        ____taught_7 = nil
    end
    local l = ____taught_7
    return {
        {
            "kshare",
            r2(share)
        },
        {
            "gross",
            r2(gross)
        },
        {
            "spend",
            math.floor(spend + 0.5)
        },
        {
            "cfs",
            l ~= nil and r2(l.fs) or nil
        },
        {
            "cfh",
            l ~= nil and r2(l.fh) or nil
        },
        {
            "gproj",
            run.guardOut ~= nil and r2(run.guardOut) or nil
        }
    }
end
--- Drill camp-price: the farm loop's guard at a death among the release's neutrals (farm_loop.ts `guardAtDeath`).
local function guardAtDeath(bot, run, hp)
    if run.model == nil or run.hp0 == nil then
        return
    end
    local alive = 0
    for ____, u in ipairs(run.units) do
        if not u:IsNull() and u:IsAlive() then
            alive = alive + 1
        end
    end
    local died = alive < run.aliveN
    run.aliveN = alive
    if not died or alive == 0 then
        return
    end
    local left = CampClear.PoolOf(run.units)
    local rest = CampPrice.RestCost(run.hp0 - hp, run.model.pool - left, left)
    if rest == nil or hp - rest >= TAKE.LeaveHP then
        return
    end
    run.guardOut = rest
    finish(run, "guard")
    Tasks.Cancel(bot, "cancelled", "guard")
end
local function line(bot, run, ph, extra)
    local ____Telemetry_EventUntyped_9 = Telemetry.EventUntyped
    local ____array_8 = __TS__SparseArrayNew(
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
        ____array_8,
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
        {
            "nhp",
            math.floor(run.nhp + 0.5)
        },
        {
            "nmx",
            math.floor(run.nmx + 0.5)
        },
        {"abl", run.abl},
        {"abn", run.abn},
        {
            "mp0",
            r2(run.mp0)
        },
        unpack(ph == "start" and priceFields(run) or ({}))
    )
    __TS__SparseArrayPush(
        ____array_8,
        unpack(extra)
    )
    ____Telemetry_EventUntyped_9(
        "camp_clear",
        {__TS__SparseArraySpread(____array_8)}
    )
end
local function noteDead(run)
    if run.deadAt ~= nil then
        return
    end
    for ____, u in ipairs(run.units) do
        if not u:IsNull() and u:IsAlive() then
            return
        end
    end
    run.deadAt = DotaTime()
end
local function countKeys(t)
    local n = 0
    for _ in pairs(t) do
        n = n + 1
    end
    return n
end
local function result(bot, run)
    run.logged = true
    local killed = 0
    for ____, u in ipairs(run.units) do
        if u:IsNull() or not u:IsAlive() then
            killed = killed + 1
        end
    end
    noteDead(run)
    local stop = run["end"] == "cleared" and run.deadAt ~= nil and run.deadAt or run.endAt
    local secs = run.firstAt ~= nil and stop - run.firstAt or nil
    local casts = 0
    local names = {}
    do
        local i = 0
        while i < ____exports.SETTINGS.Slots do
            do
                local __continue85
                repeat
                    local n = run.casts[i]
                    if n == nil then
                        __continue85 = true
                        break
                    end
                    casts = casts + n
                    names[#names + 1] = ((run.slotName[i] or i) .. ":") .. tostring(n)
                    __continue85 = true
                until true
                if not __continue85 then
                    break
                end
            end
            i = i + 1
        end
    end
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
            {"strays", run.strays},
            {
                "lvl1",
                bot:GetLevel()
            },
            {
                "tdead",
                run.deadAt ~= nil and r1(run.deadAt - run.released) or nil
            },
            {
                "tend",
                r1(run.endAt - run.released)
            },
            {
                "nhp1",
                math.floor(sumHp(run.units, false) + 0.5)
            },
            {
                "hpg",
                run.hp0 ~= nil and r2(run.hpGross) or nil
            },
            {
                "mp1",
                r2(run.mpNow)
            },
            {"casts", casts},
            {
                "cl",
                table.concat(names, ",")
            },
            {"wv0", run.kind == ____exports.SETTINGS.WaveKind and run.wv0 or nil},
            {"nh", run.firstAt ~= nil and run.hits or nil},
            {
                "hsec",
                run.firstAt ~= nil and countKeys(run.hitSecs) or nil
            },
            {
                "hshare",
                run.firstAt ~= nil and secs ~= nil and r2(countKeys(run.hitSecs) / math.max(
                    1,
                    math.ceil(secs)
                )) or nil
            },
            {
                "mov",
                run.firstAt ~= nil and math.floor(run.moved + 0.5) or nil
            },
            {"na", run.firstAt ~= nil and run.attacks or nil},
            {"stp", run.steps},
            {
                "lh",
                bot:GetLastHits() - run.lh0
            },
            {
                "wv1",
                run.kind == ____exports.SETTINGS.WaveKind and waveAlive(bot, run.spawner) or nil
            },
            unpack(learnFields(bot, run, secs))
        }
    )
end
local body = __TS__Generator(function(bot, spawner, run)
    local plan = {
        at = Camps.BoxCenter(spawner),
        deadline = DotaTime() + ____exports.SETTINGS.Timeout,
        step = run.kind == ____exports.SETTINGS.StepKind,
        onStep = function()
            local ____run_10, ____steps_11 = run, "steps"
            local ____run_steps_12 = ____run_10[____steps_11]
            ____run_10[____steps_11] = ____run_steps_12 + 1
            return ____run_steps_12
        end
    }
    return __TS__DelegatedYield(Tasks.Jobs().clearCamp(bot, plan))
end)
--- Ready passed: the model for this hero and camp, then the clear.
function ____exports.Release(bot, rep, kind)
    local sp = CampRead.SpawnerFor(bot)
    if sp == nil then
        return
    end
    local units = CampClear.UnitsAt(sp)
    local sets = CampRead.SETTINGS.SetSize[sp.type]
    local stacks = math.max(0, #units / sets - 1)
    local a = bot
    local hp = share(bot)
    local ____rep_17 = rep
    local ____kind_18 = kind
    local ____DotaTime_result_19 = DotaTime()
    local ____units_20 = units
    local ____temp_21 = #units
    local ____CampClear_PlanPaths_result_22 = CampClear.PlanPaths(bot, sp, stacks)
    local ____stacks_23 = stacks
    local ____temp_24 = bot:GetLevel()
    local ____temp_25 = bot:GetAttackDamage()
    local ____opt_13 = a.GetSecondsPerAttack
    local ____temp_26 = ____opt_13 and ____opt_13(a) or 0
    local ____opt_15 = a.GetArmor
    local run = {
        rep = ____rep_17,
        kind = ____kind_18,
        released = ____DotaTime_result_19,
        spawner = sp,
        units = ____units_20,
        n0 = ____temp_21,
        paths = ____CampClear_PlanPaths_result_22,
        stacks = ____stacks_23,
        lvl0 = ____temp_24,
        atk = ____temp_25,
        spa = ____temp_26,
        arm = ____opt_15 and ____opt_15(a) or 0,
        hpMax = bot:GetMaxHealth(),
        regen = bot:GetHealthRegen(),
        lastAtk = bot:GetLastAttackTime(),
        hpMin = hp,
        hpNow = hp,
        hpPrev = hp,
        hpGross = 0,
        mp0 = Drill.MpShare(bot),
        mpNow = Drill.MpShare(bot),
        nhp = sumHp(units, false),
        nmx = sumHp(units, true),
        abl = levels(bot, false),
        abn = levels(bot, true),
        cdOn = {},
        slotName = {},
        casts = {},
        maxN = #units,
        lanes = laneCreeps(bot),
        strays = 0,
        hits = 0,
        hitSecs = {},
        moved = 0,
        pos = bot:GetLocation(),
        attacks = 0,
        steps = 0,
        lh0 = bot:GetLastHits(),
        wv0 = 0,
        logged = false,
        mana0 = bot:GetMana(),
        mpSpent = 0,
        aliveN = #units
    }
    if Drill.Name() == ____exports.SETTINGS.PriceDrill then
        run.model = CampClear.EngageRead(bot, sp).model
        run.price = CampPrice.PlanFor(bot, sp, #units, stacks)
    end
    do
        local i = 0
        while i < ____exports.SETTINGS.Slots do
            local ____run_cdOn_29 = run.cdOn
            local ____i_30 = i
            local ____opt_27 = abilityAt(bot, i)
            ____run_cdOn_29[____i_30] = (____opt_27 and ____opt_27:GetCooldownTimeRemaining() or 0) > 0
            i = i + 1
        end
    end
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
            guard = function() return share(bot) <= (run.model ~= nil and TAKE.LeaveHP or ____exports.SETTINGS.HPFloor) and "hp" or nil end,
            onEnd = function(r) return finish(
                run,
                endOf(r)
            ) end
        },
        function() return body(bot, sp, run) end
    )
    if not ok then
        finish(run, "refused")
    end
end
--- A cooldown that starts running between two frames is one cast of that slot (abilities without a cooldown are not seen).
local function noteCasts(bot, run)
    do
        local i = 0
        while i < ____exports.SETTINGS.Slots do
            local a = abilityAt(bot, i)
            local on = a ~= nil and a:GetCooldownTimeRemaining() > 0
            if on and run.cdOn[i] ~= true then
                run.casts[i] = (run.casts[i] or 0) + 1
                run.slotName[i] = a:GetName()
            end
            run.cdOn[i] = on
            i = i + 1
        end
    end
end
--- Every frame: the run's tracking, and its end when its rep does (the verb cancelled, the result logged once).
function ____exports.Tick(bot, rep)
    local run = runs[bot:GetPlayerID()]
    if run == nil or run.logged then
        return
    end
    if run["end"] == nil then
        noteDead(run)
    end
    if run["end"] == nil then
        local why = rep ~= run.rep and "rep_end" or (not bot:IsAlive() and "dead" or nil)
        if why ~= nil then
            finish(run, why)
            Tasks.Cancel(bot, "cancelled", why)
        end
    end
    if run["end"] == nil then
        local hp = share(bot)
        run.hpNow = hp
        run.hpMin = math.min(run.hpMin, hp)
        run.mpNow = Drill.MpShare(bot)
        local mana = bot:GetMana()
        run.mpSpent = run.mpSpent + math.max(0, run.mana0 - mana)
        run.mana0 = mana
        local at = bot:GetLastAttackTime()
        local here = bot:GetLocation()
        if run.firstAt ~= nil then
            guardAtDeath(bot, run, hp)
        end
        if run["end"] ~= nil then
            return
        end
        if run.firstAt == nil and at > run.lastAtk then
            run.firstAt = DotaTime()
            run.hp0 = hp
            run.wv0 = waveAlive(bot, run.spawner)
        elseif run.firstAt ~= nil then
            run.hpGross = run.hpGross + math.max(0, run.hpPrev - hp)
            if run.deadAt == nil then
                run.moved = run.moved + math.sqrt((here.x - run.pos.x) ^ 2 + (here.y - run.pos.y) ^ 2)
                if (run.hpPrev - hp) * run.hpMax > 0.5 then
                    run.hits = run.hits + 1
                    run.hitSecs[math.floor(DotaTime() - run.firstAt)] = true
                end
            end
        end
        if run.firstAt ~= nil and at > run.lastAtk then
            run.attacks = run.attacks + 1
            Telemetry.EventUntyped(
                "camp_clear",
                {
                    {"ph", "atk"},
                    {
                        "pid",
                        bot:GetPlayerID()
                    },
                    {"rep", run.rep},
                    {"kind", run.kind},
                    {
                        "rt",
                        r2(DotaTime() - run.released)
                    },
                    {
                        "px",
                        math.floor(here.x)
                    },
                    {
                        "py",
                        math.floor(here.y)
                    },
                    {
                        "hp",
                        r2(hp)
                    }
                }
            )
        end
        run.pos = here
        run.hpPrev = hp
        noteCasts(bot, run)
        run.lastAtk = at
        run.maxN = math.max(
            run.maxN,
            #CampClear.UnitsAt(run.spawner)
        )
        run.lanes = math.max(
            run.lanes,
            laneCreeps(bot)
        )
        run.strays = math.max(
            run.strays,
            strayCreeps(bot, run)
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
    local x, y, z = unpack(Drill.FOUNTAIN[bot:GetTeam()])
    bot:Action_MoveToLocation(Vector(x, y, z))
    return true
end
return ____exports
