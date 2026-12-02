--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArraySome(self, callbackfn, thisArg)
    for i = 1, #self do
        if callbackfn(thisArg, self[i], i - 1, self) then
            return true
        end
    end
    return false
end

local function __TS__Class(self)
    local c = {prototype = {}}
    c.prototype.__index = c.prototype
    c.prototype.constructor = c
    return c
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

local __TS__Iterator
do
    local function iteratorGeneratorStep(self)
        local co = self.____coroutine
        local status, value = coroutine.resume(co)
        if not status then
            error(value, 0)
        end
        if coroutine.status(co) == "dead" then
            return
        end
        return true, value
    end
    local function iteratorIteratorStep(self)
        local result = self:next()
        if result.done then
            return
        end
        return true, result.value
    end
    local function iteratorStringStep(self, index)
        index = index + 1
        if index > #self then
            return
        end
        return index, string.sub(self, index, index)
    end
    function __TS__Iterator(iterable)
        if type(iterable) == "string" then
            return iteratorStringStep, iterable, 0
        elseif iterable.____coroutine ~= nil then
            return iteratorGeneratorStep, iterable
        elseif iterable[Symbol.iterator] then
            local iterator = iterable[Symbol.iterator](iterable)
            return iteratorIteratorStep, iterator
        else
            return ipairs(iterable)
        end
    end
end

local Map
do
    Map = __TS__Class()
    Map.name = "Map"
    function Map.prototype.____constructor(self, entries)
        self[Symbol.toStringTag] = "Map"
        self.items = {}
        self.size = 0
        self.nextKey = {}
        self.previousKey = {}
        if entries == nil then
            return
        end
        local iterable = entries
        if iterable[Symbol.iterator] then
            local iterator = iterable[Symbol.iterator](iterable)
            while true do
                local result = iterator:next()
                if result.done then
                    break
                end
                local value = result.value
                self:set(value[1], value[2])
            end
        else
            local array = entries
            for ____, kvp in ipairs(array) do
                self:set(kvp[1], kvp[2])
            end
        end
    end
    function Map.prototype.clear(self)
        self.items = {}
        self.nextKey = {}
        self.previousKey = {}
        self.firstKey = nil
        self.lastKey = nil
        self.size = 0
    end
    function Map.prototype.delete(self, key)
        local contains = self:has(key)
        if contains then
            self.size = self.size - 1
            local next = self.nextKey[key]
            local previous = self.previousKey[key]
            if next ~= nil and previous ~= nil then
                self.nextKey[previous] = next
                self.previousKey[next] = previous
            elseif next ~= nil then
                self.firstKey = next
                self.previousKey[next] = nil
            elseif previous ~= nil then
                self.lastKey = previous
                self.nextKey[previous] = nil
            else
                self.firstKey = nil
                self.lastKey = nil
            end
            self.nextKey[key] = nil
            self.previousKey[key] = nil
        end
        self.items[key] = nil
        return contains
    end
    function Map.prototype.forEach(self, callback)
        for ____, key in __TS__Iterator(self:keys()) do
            callback(nil, self.items[key], key, self)
        end
    end
    function Map.prototype.get(self, key)
        return self.items[key]
    end
    function Map.prototype.has(self, key)
        return self.nextKey[key] ~= nil or self.lastKey == key
    end
    function Map.prototype.set(self, key, value)
        local isNewValue = not self:has(key)
        if isNewValue then
            self.size = self.size + 1
        end
        self.items[key] = value
        if self.firstKey == nil then
            self.firstKey = key
            self.lastKey = key
        elseif isNewValue then
            self.nextKey[self.lastKey] = key
            self.previousKey[key] = self.lastKey
            self.lastKey = key
        end
        return self
    end
    Map.prototype[Symbol.iterator] = function(self)
        return self:entries()
    end
    function Map.prototype.entries(self)
        local items = self.items
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = {key, items[key]}}
                key = nextKey[key]
                return result
            end
        }
    end
    function Map.prototype.keys(self)
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = key}
                key = nextKey[key]
                return result
            end
        }
    end
    function Map.prototype.values(self)
        local items = self.items
        local nextKey = self.nextKey
        local key = self.firstKey
        return {
            [Symbol.iterator] = function(self)
                return self
            end,
            next = function(self)
                local result = {done = not key, value = items[key]}
                key = nextKey[key]
                return result
            end
        }
    end
    Map[Symbol.species] = Map
end

local function __TS__New(target, ...)
    local instance = setmetatable({}, target.prototype)
    instance:____constructor(...)
    return instance
end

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
local holdOf, campDmgGate, ourTower, phaseNow, notePhase, share, freeCheck, laneCreepsNear, onNeutral, sample, sampleWave, countDiverted, Step, End, running, HOST
local GameRules = require(GetScriptDirectory().."/FunLib/humaniser/game_rules")
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local DamageType = ____dota.DamageType
local Lane = ____dota.Lane
local Team = ____dota.Team
local Tower = ____dota.Tower
local UnitType = ____dota.UnitType
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local LanePush = require(GetScriptDirectory().."/FunLib/humaniser/lane_push")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Walk = require(GetScriptDirectory().."/FunLib/humaniser/walk")
local PullTiming = require(GetScriptDirectory().."/FunLib/humaniser/pull_timing")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local SafeGather = require(GetScriptDirectory().."/FunLib/humaniser/safe_gather")
function holdOf(phase)
    return phase ~= nil and ____exports.PHASES[phase] == "soft" and "soft" or "hard"
end
--- The camp's expected damage on `bot` over `seconds` of its hits (the pull's HitSeconds by default; DefaultDps unseen).
function ____exports.CampDamage(bot, s, ____type, seconds)
    local exposure = seconds or ____exports.SETTINGS.HitSeconds
    if #s.units == 0 then
        return ____exports.SETTINGS.DefaultDps[____type] * exposure
    end
    local dmg = 0
    for ____, u in ipairs(s.units) do
        dmg = dmg + u:GetEstimatedDamageToTarget(true, bot, exposure, DamageType.All)
    end
    return dmg
end
function campDmgGate(bot, dmg)
    return bot:GetHealth() - dmg < bot:GetMaxHealth() * ____exports.SETTINGS.StartReserve and "camp-dmg" or nil
end
function ourTower(bot)
    local ids = bot:GetAssignedLane() == Lane.Top and ({Tower.Top1, Tower.Top2, Tower.Top3}) or ({Tower.Bot1, Tower.Bot2, Tower.Bot3})
    for ____, id in ipairs(ids) do
        local t = GetTower(
            bot:GetTeam(),
            id
        )
        if t ~= nil and t ~= nil and t:IsAlive() then
            return t:GetLocation()
        end
    end
    return nil
end
--- The wave a slot pulls: ours spawned on the last 30 s at or before the slot (aggro comes after the spawn).
function ____exports.PulledSpawn(slot)
    return math.floor((slot - 1) / GameRules.WAVE_EVERY) * GameRules.WAVE_EVERY
end
function phaseNow(p)
    if p.label == "watch" and p.shs ~= nil and DotaTime() - p.shs <= ____exports.SETTINGS.ShedFor then
        return "shed"
    end
    return p.label
end
function notePhase(bot, p)
    local ph = phaseNow(p)
    if ph == nil or ph == p.phase then
        return
    end
    p.phase = ph
    Telemetry.Event(
        "job",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"job", "pull"},
            {"aid", p.aid},
            {"phase", ph},
            {
                "hold",
                holdOf(ph)
            }
        }
    )
end
function share(p)
    return p.wave > 0 and math.floor(p.peak / p.wave * 100 + 0.5) / 100 or 0
end
function freeCheck(bot, p)
    if p.we ~= "free" or p.fn ~= nil or p.endAt == nil or DotaTime() < p.endAt + ____exports.SETTINGS.FreeCheckAfter or not bot:IsAlive() then
        return
    end
    local near = math.huge
    local on = 0
    for ____, u in ipairs(GetUnitList(UnitType.NeutralCreeps)) do
        do
            local __continue95
            repeat
                if not u:IsAlive() then
                    __continue95 = true
                    break
                end
                near = math.min(
                    near,
                    GetUnitToUnitDistance(u, bot)
                )
                if u:GetAttackTarget() == bot then
                    on = 1
                end
                __continue95 = true
            until true
            if not __continue95 then
                break
            end
        end
    end
    p.fn = near == math.huge and -1 or math.floor(near + 0.5)
    p.ft = on
end
function laneCreepsNear(p, radius)
    local out = {}
    for ____, c in ipairs(GetUnitList(UnitType.AlliedCreeps)) do
        do
            local __continue100
            repeat
                if not c:IsAlive() or not LanePush.IsLaneCreep(c:GetUnitName()) then
                    __continue100 = true
                    break
                end
                if GetUnitToLocationDistance(c, p.meet) <= radius or GetUnitToLocationDistance(c, p.spawner.location) <= radius then
                    out[#out + 1] = c
                end
                __continue100 = true
            until true
            if not __continue100 then
                break
            end
        end
    end
    return out
end
function onNeutral(c)
    local t = c:GetAttackTarget()
    return t ~= nil and t ~= nil and t:GetTeam() == Team.Neutral
end
function sample(p)
    if p.label ~= "lead" and p.label ~= "watch" then
        return
    end
    local now = DotaTime()
    if p.sampledAt ~= nil and now - p.sampledAt < ____exports.SETTINGS.WatchEvery then
        return
    end
    p.sampledAt = now
    local radii = LaneConfig.Settings().Radii
    for ____, c in ipairs(GetUnitList(UnitType.AlliedCreeps)) do
        do
            local __continue108
            repeat
                if not c:IsAlive() or not LanePush.IsLaneCreep(c:GetUnitName()) then
                    __continue108 = true
                    break
                end
                local d = GetUnitToLocationDistance(c, p.plan.meet)
                if p.near == nil or d < p.near then
                    p.near = d
                end
                __continue108 = true
            until true
            if not __continue108 then
                break
            end
        end
    end
    local nn = 0
    for ____, u in ipairs(GetUnitList(UnitType.NeutralCreeps)) do
        if u:IsAlive() and GetUnitToLocationDistance(u, p.plan.meet) <= radii.MeetWatch then
            nn = nn + 1
        end
    end
    p.neutrals = math.max(p.neutrals, nn)
    countDiverted(p)
end
function sampleWave(p)
    local now = DotaTime()
    if p.sampledAt ~= nil and now - p.sampledAt < ____exports.SETTINGS.WatchEvery then
        return
    end
    p.sampledAt = now
    countDiverted(p)
end
function countDiverted(p)
    local radii = LaneConfig.Settings().Radii
    local n = 0
    for ____, c in ipairs(laneCreepsNear(p.plan, radii.MeetWatch)) do
        if onNeutral(c) then
            n = n + 1
        end
    end
    if n == 0 then
        return
    end
    if p.wave == 0 then
        p.wave = math.max(
            1,
            #laneCreepsNear(p.plan, radii.WaveSize)
        )
    end
    p.peak = math.max(
        p.peak,
        math.min(n, p.wave)
    )
end
function Step(bot)
    local p = running[bot:GetPlayerID()]
    if p == nil then
        return false
    end
    if p.label == nil or p.label == "travel" or p.label == "wait" then
        local s = CampRead.CampStateOf(p.plan.spawner)
        s.dmg = ____exports.CampDamage(bot, s, p.plan.spawner.type)
        s.php = bot:GetHealth()
        local now = DotaTime()
        local close = GetUnitToLocationDistance(bot, p.plan.stand) <= ____exports.SETTINGS.CampReadNear
        CampRead.NoteSighting(p.plan.spawner, s, close)
        local gate = CampRead.CampGate(s, now, p.hitAt) or (CampRead.ReadsHit(s, now, p.hitAt) and CampRead.Known(p.plan.spawner).n < CampRead.SETTINGS.StrongAt and "weak" or nil)
        if gate == nil or not close then
            p.low = nil
        elseif p.low == nil or p.low.why ~= gate then
            p.low = {why = gate, at = now}
        end
        local hold = math.min(____exports.SETTINGS.CampLowHold, p.hitAt - now)
        local why = p.low ~= nil and now - p.low.at >= hold and p.low.why or nil or campDmgGate(bot, s.dmg)
        if why ~= nil then
            p.start = s
            End(bot, why)
            return false
        end
    end
    notePhase(bot, p)
    sample(p)
    return Tasks.Step(bot, HOST)
end
function End(bot, why)
    if running[bot:GetPlayerID()] ~= nil then
        Tasks.Cancel(bot, "cancelled", why)
    end
end
--- Telemetry only (`hit` on the pull's lines): a hero damaged the puller within this many seconds.
local HERO_HIT_WITHIN = 3
____exports.SETTINGS = {
    CampLowHold = 1.5,
    CampReadNear = 500,
    Early = 2,
    WantPast = 150,
    ArriveAfter = 12,
    PowerRatio = 1.2,
    WatchEvery = 0.25,
    TrailSec = 10,
    HitSeconds = 1.5,
    StartReserve = 0.25,
    DefaultDps = {small = 40, medium = 60, large = 80, ancient = 150},
    BailReserve = 0.25,
    BailGrace = 2,
    BailFor = 6,
    BailScan = 1200,
    BailStep = 700,
    ShedMargin = 300,
    ShedFor = 5,
    FreeFor = 0.5,
    ChaseRate = 150,
    FightNear = 300,
    FreeCheckAfter = 2,
    RecordEvery = 0.5
}
--- The pull's phases and each one's hold (offers proposal s6, ARCHITECTURE rule 8), read by the row's `soft` each decider round.
-- `travel`, `wait` and `aggro` are the verb's camp steps (the walk out, the wait at the stand, the hit to its confirmation);
-- `lead` walks the neutrals to the meet; `shed` is the watch's walk off the neutrals once our creeps are on them (SETTINGS
-- ShedMargin, at most ShedFor s); `watch` the stand at the meet before it, and after it the stand where the shed left the hero
-- (shedPoint returns that point once ShedFor has run); `bail` the step back. The shed's phase is read a frame after shedPoint starts
-- it (the verb sets `shs` inside its step), so a soft shed would hold soft a round late: name that when its cell changes. All hard as built (slice
-- oha-pull-phases: the same answers); softening a phase is a behaviour merge (rule 10 then names the commit point). A label not
-- listed holds hard.
____exports.PHASES = {
    travel = "hard",
    wait = "hard",
    aggro = "hard",
    lead = "hard",
    shed = "hard",
    watch = "hard",
    bail = "hard"
}
running = {}
local trailing = {}
--- Memos of reads, keyed by the wave (`SameWave`): asked again, they give the same answer.
local decided = {}
local timers = {}
local watchedAt = {}
function ____exports.ResetCache()
    for ____, t in ipairs({
        running,
        trailing,
        decided,
        timers,
        watchedAt
    }) do
        for k in pairs(t) do
            t[k] = nil
        end
    end
end
--- The row is for this lane's puller (the decider checks Ours.SupportPull, and Ours.Team scopes it, so the other team's puller is
-- shadowed). A hero a drill benches or stands as a statue is the drill's: the chooser never asked its jobs, and the row is not asked either.
local function rowWho(bot, reads)
    return reads.camp.IsPuller(bot) and not Drill.Held(bot)
end
--- A slot's key for the decider (`Decider.Line`): the wave it pulls, as `SameWave` compares slots.
local function slotKey(slot)
    return tostring(____exports.PulledSpawn(slot))
end
--- The next hit second at or after `from` among `seconds` of each minute (camp_jobs' NextAggroTime).
function ____exports.NextSlot(from, seconds, period)
    local base = math.floor(from / period) * period
    local best = math.huge
    for ____, s in ipairs(seconds) do
        for ____, t in ipairs({base + s, base + period + s}) do
            if t >= from and t < best then
                best = t
            end
        end
    end
    return best
end
--- The next wave's pull: its hit second from the wave plan (pull_timing), stand, lead and meet point.
local function planFor(bot, now, read)
    local camp = read.CampFor(bot)
    local ____temp_0
    if camp ~= nil then
        ____temp_0 = Camps.SpawnerByIdx(camp.campIdx)
    else
        ____temp_0 = nil
    end
    local spawner = ____temp_0
    if camp == nil or camp.pull == nil or spawner == nil then
        return nil
    end
    local t = LaneConfig.Settings().Timing
    local timing = PullTiming.ForCamp(camp)
    if #timing.seconds == 0 then
        return nil
    end
    local slot = ____exports.NextSlot(now - t.JobStartLate, timing.seconds, t.PullPeriod)
    if math.floor(slot / t.PullPeriod) * t.PullPeriod < t.NeutralFirstSpawn then
        return nil
    end
    local meet = camp.pull.meetPoint
    local lead = PullTiming.LeadPath(camp.pull, meet)
    local stand = Camps.StandPoint(
        spawner,
        lead[1],
        LaneConfig.Settings().Radii.StandOffset
    )
    return {
        camp = camp,
        spawner = spawner,
        stand = stand,
        lead = lead,
        meet = meet,
        timing = timing,
        slot = slot
    }
end
local function travel(bot, p)
    return Walk.Eta(bot, p.stand)
end
--- Where the puller steps back to while neutrals are about to kill it (SETTINGS BailReserve), else undefined.
local function bailPoint(bot)
    if not bot:IsAlive() then
        return nil
    end
    local at = bot:GetLocation()
    local dps = 0
    local cx = 0
    local cy = 0
    local k = 0
    for ____, u in ipairs(GetUnitList(UnitType.NeutralCreeps)) do
        do
            local __continue27
            repeat
                if not u:IsAlive() or u:GetAttackTarget() ~= bot or GetUnitToUnitDistance(u, bot) > ____exports.SETTINGS.BailScan then
                    __continue27 = true
                    break
                end
                local l = u:GetLocation()
                if l == nil or l == nil then
                    __continue27 = true
                    break
                end
                dps = dps + u:GetEstimatedDamageToTarget(true, bot, 1, DamageType.All)
                cx = cx + l.x
                cy = cy + l.y
                k = k + 1
                __continue27 = true
            until true
            if not __continue27 then
                break
            end
        end
    end
    if k == 0 then
        return nil
    end
    if bot:GetHealth() - dps * ____exports.SETTINGS.BailGrace >= bot:GetMaxHealth() * ____exports.SETTINGS.BailReserve then
        return nil
    end
    local tower = ourTower(bot)
    if tower ~= nil then
        return tower
    end
    local dx = at.x - cx / k
    local dy = at.y - cy / k
    local d = math.max(
        1,
        math.sqrt(dx * dx + dy * dy)
    )
    return Vector(at.x + dx * ____exports.SETTINGS.BailStep / d, at.y + dy * ____exports.SETTINGS.BailStep / d, at.z)
end
--- In the watch: where the puller walks to hand the neutrals to our creeps (SETTINGS ShedMargin), else undefined. Starts once
-- a lane creep of ours near the watch attacks a neutral while a neutral attacks the puller; once started it follows the
-- neutrals that still attack the puller for ShedFor seconds, and otherwise returns where it last walked to, so the watch
-- stays out of the fight.
local function shedPoint(bot, pull)
    if not bot:IsAlive() then
        return nil
    end
    local now = DotaTime()
    if pull.shs ~= nil and now - pull.shs > ____exports.SETTINGS.ShedFor then
        return pull.shedTo
    end
    local at = bot:GetLocation()
    local cx = 0
    local cy = 0
    local k = 0
    local range = 0
    for ____, u in ipairs(GetUnitList(UnitType.NeutralCreeps)) do
        do
            local __continue37
            repeat
                if not u:IsAlive() or u:GetAttackTarget() ~= bot or GetUnitToUnitDistance(u, bot) > ____exports.SETTINGS.BailScan then
                    __continue37 = true
                    break
                end
                local l = u:GetLocation()
                if l == nil or l == nil then
                    __continue37 = true
                    break
                end
                cx = cx + l.x
                cy = cy + l.y
                k = k + 1
                range = math.max(
                    range,
                    u:GetAttackRange()
                )
                __continue37 = true
            until true
            if not __continue37 then
                break
            end
        end
    end
    if k == 0 then
        return pull.shedTo
    end
    if pull.shs == nil and not __TS__ArraySome(
        laneCreepsNear(
            pull.plan,
            LaneConfig.Settings().Radii.MeetWatch
        ),
        function(____, c) return onNeutral(c) end
    ) then
        return nil
    end
    cx = cx / k
    cy = cy / k
    local function unit(x, y)
        local l = math.sqrt(x * x + y * y)
        return l < 1 and ({0, 0, 0}) or ({x / l, y / l, l})
    end
    local ax, ay, al = unpack(unit(at.x - cx, at.y - cy))
    local tower = ourTower(bot)
    local tx, ty, tl = unpack(tower ~= nil and unit(tower.x - at.x, tower.y - at.y) or ({0, 0, 0}))
    local dx, dy, dl = unpack(unit(ax + tx, ay + ty))
    if dl < 0.5 then
        dx, dy, dl = unpack(al > 0 and ({ax, ay, 1}) or ({tx, ty, tl}))
    end
    if dl == 0 then
        return pull.shedTo
    end
    if pull.shs == nil then
        pull.shs = now
        pull.shh = bot:GetHealth() / math.max(
            1,
            bot:GetMaxHealth()
        )
    end
    local r = range + ____exports.SETTINGS.ShedMargin
    pull.shedTo = Vector(cx + dx * r, cy + dy * r, at.z)
    return pull.shedTo
end
--- The neutrals are off the puller and on our creeps (SETTINGS FreeFor): true once that has held FreeFor s.
local function freed(bot, pull)
    local now = DotaTime()
    local ours = laneCreepsNear(
        pull.plan,
        LaneConfig.Settings().Radii.MeetWatch
    )
    local why = (not bot:IsAlive() or not __TS__ArraySome(
        ours,
        function(____, c) return onNeutral(c) end
    )) and "creep" or nil
    local last = pull.idleD or __TS__New(Map)
    local idle = __TS__New(Map)
    for ____, u in ipairs(GetUnitList(UnitType.NeutralCreeps)) do
        do
            local __continue50
            repeat
                if not u:IsAlive() then
                    __continue50 = true
                    break
                end
                local d = GetUnitToUnitDistance(u, bot)
                if d > ____exports.SETTINGS.BailScan then
                    __continue50 = true
                    break
                end
                local t = u:GetAttackTarget()
                if t == bot then
                    if why == nil then
                        why = "on"
                    end
                elseif t == nil or t == nil then
                    idle:set(u, {d = d, t = now})
                    local was = last:get(u)
                    local fighting = __TS__ArraySome(
                        ours,
                        function(____, c) return GetUnitToUnitDistance(c, u) <= ____exports.SETTINGS.FightNear end
                    )
                    if d <= u:GetAttackRange() + ____exports.SETTINGS.ShedMargin then
                        if why == nil then
                            why = "near"
                        end
                    elseif not fighting and was ~= nil and now > was.t and (was.d - d) / (now - was.t) >= ____exports.SETTINGS.ChaseRate then
                        if why == nil then
                            why = "close"
                        end
                    end
                end
                __continue50 = true
            until true
            if not __continue50 then
                break
            end
        end
    end
    pull.idleD = idle
    if why ~= nil then
        pull.wb = why
        pull.freeAt = nil
        return false
    end
    if pull.freeAt == nil then
        pull.freeAt = now
    end
    if now - pull.freeAt < ____exports.SETTINGS.FreeFor then
        return false
    end
    pull.we = "free"
    return true
end
--- The reading wants a pull: the clash is forecast beyond the lane's target point (`target`, from our T1) and is not coming
-- in. Lane aggro feeds on the same target and the wave hold meets their wave at it, so all three aim at one meeting point.
function ____exports.Wanted(g, target)
    if g == nil or g.own == nil then
        return false
    end
    return g.own > target + ____exports.SETTINGS.WantPast and g.ep <= ____exports.SETTINGS.PowerRatio * g.ap
end
--- Two slots pull the same wave. A slot is a float from the camp's timing, which is re-read at every timing read since the
-- neutral speed is (neutral-speed-at-order), so the same slot drifts by a fraction of a second between frames; comparing the
-- floats restarted a cancelled pull on its own slot (lctl9: 11 duplicate pull_job lines in 5 games, none in lctl4). Keyed by
-- the pulled wave instead.
function ____exports.SameWave(a, b)
    return a ~= nil and ____exports.PulledSpawn(a) == ____exports.PulledSpawn(b)
end
--- The nearest enemy hero to the pull site (stand or meet point), logged as `se`: no gate reads it.
local function siteEnemy(p)
    local near
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes)) do
        do
            local __continue70
            repeat
                if not e:IsAlive() or e:IsIllusion() then
                    __continue70 = true
                    break
                end
                local d = math.min(
                    GetUnitToLocationDistance(e, p.stand),
                    GetUnitToLocationDistance(e, p.meet)
                )
                if near == nil or d < near then
                    near = d
                end
                __continue70 = true
            until true
            if not __continue70 then
                break
            end
        end
    end
    return near
end
local function campFields(s)
    local function r0(x)
        return x ~= nil and math.floor(x + 0.5) or nil
    end
    local ____array_10 = __TS__SparseArrayNew(
        {"cn", s.n},
        {"cs", s.seen},
        {
            "chp",
            r0(s.hp)
        },
        {"cv", s.vis and 1 or 0}
    )
    local ____temp_1
    if s.full == nil then
        ____temp_1 = nil
    else
        ____temp_1 = s.full and 1 or 0
    end
    __TS__SparseArrayPush(
        ____array_10,
        {"cfv", ____temp_1},
        {
            "cdmg",
            r0(s.dmg)
        },
        {
            "php",
            r0(s.php)
        },
        {
            "se",
            r0(s.se)
        }
    )
    local ____opt_2 = s.known
    __TS__SparseArrayPush(____array_10, {"rn", ____opt_2 and ____opt_2.n})
    local ____opt_4 = s.known
    __TS__SparseArrayPush(____array_10, {"rsrc", ____opt_4 and ____opt_4.src})
    local ____opt_6 = s.known
    __TS__SparseArrayPush(____array_10, {"rage", ____opt_6 and ____opt_6.age})
    local ____opt_8 = s.known
    __TS__SparseArrayPush(____array_10, {"rh", ____opt_8 and ____opt_8.held})
    return {__TS__SparseArraySpread(____array_10)}
end
--- The slot's decision line for the decider to write (`Decider.Line`; its `slot` is the plan's hit second, so the line joins its
-- `pull_job` line). `close`, `late`, `hold`: as the decider reads them.
local function lineOf(bot, d, slot, camp, close, late, hold)
    local r = d.reading
    local function r1(x)
        return x ~= nil and math.floor(x + 0.5) or nil
    end
    local ____slotKey_result_28 = slotKey(slot)
    local ____slot_29 = slot
    local ____d_want_30 = d.want
    local ____close_31 = close
    local ____late_32 = late
    local ____hold_33 = hold
    local ____array_27 = __TS__SparseArrayNew(
        {"st", r and r.state},
        {
            "q",
            r ~= nil and math.floor(r.q * 100 + 0.5) / 100 or nil
        },
        {
            "mv",
            r1(r and r.move)
        },
        {
            "own",
            r1(r and r.own)
        },
        {
            "tgt",
            LanePush.TargetOf(bot:GetAssignedLane())
        },
        {"tw", r ~= nil and (r.tower and 1 or 0) or nil}
    )
    local ____opt_17 = d.gone
    __TS__SparseArrayPush(
        ____array_27,
        {
            "pa",
            r1(____opt_17 and ____opt_17.own)
        }
    )
    local ____opt_19 = d.gone
    __TS__SparseArrayPush(
        ____array_27,
        {
            "ap",
            r1(____opt_19 and ____opt_19.ap)
        }
    )
    local ____opt_21 = d.gone
    __TS__SparseArrayPush(
        ____array_27,
        {
            "ep",
            r1(____opt_21 and ____opt_21.ep)
        }
    )
    local ____opt_23 = d.gone
    __TS__SparseArrayPush(
        ____array_27,
        {"pw", ____opt_23 and ____opt_23.pw},
        {"rule", d.rule},
        {"ms", r and r.ms},
        unpack(campFields(camp))
    )
    return {
        kind = "pull",
        key = ____slotKey_result_28,
        slot = ____slot_29,
        want = ____d_want_30,
        close = ____close_31,
        late = ____late_32,
        hold = ____hold_33,
        fields = {__TS__SparseArraySpread(____array_27)}
    }
end
local function jobLine(bot, p, phase, why, cut)
    local ____Telemetry_Event_35 = Telemetry.Event
    local ____array_34 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"job", "pull"},
        {"aid", p.aid},
        {"phase", phase},
        {
            "tgt",
            phase == "start" and "camp:" .. tostring(p.plan.camp.campIdx) or nil
        },
        {"why", why},
        {"host", p.host},
        unpack(phase == "end" and ({{"hit", p.hit == true and 1 or 0}}) or ({}))
    )
    __TS__SparseArrayPush(
        ____array_34,
        {"cut", cut},
        {
            "hp",
            cut == "retreat" and math.floor(bot:GetHealth() / math.max(
                1,
                bot:GetMaxHealth()
            ) * 100 + 0.5) / 100 or nil
        }
    )
    ____Telemetry_Event_35(
        "job",
        {__TS__SparseArraySpread(____array_34)}
    )
end
--- Plan s4 step 8: the decider does not tell a row it was cut off, so a pull the engine ends because the host mode lost the
-- hero names what took it: `retreat` when the decider let go for stock's retreat or the retreat mode holds the hero (OHA's
-- latch outbids the hold), else the mode that does.
local function cutBy(bot, r)
    if r.success or r.reason ~= "preempted" then
        return nil
    end
    if Decider.LetGo(bot) or bot:GetActiveMode() == BotMode.Retreat then
        return "retreat"
    end
    return HDebug.ModeName(bot:GetActiveMode())
end
local function finish(bot, p, ____end, label)
    running[bot:GetPlayerID()] = nil
    local endWhy = ____end.success and (____end.message or "ok") or ____end.reason .. (____end.message ~= nil and ":" .. ____end.message or "")
    local r = ____end
    local why = r.success and "ok" or endWhy
    local cut = cutBy(bot, ____end)
    jobLine(
        bot,
        p,
        "end",
        why,
        cut
    )
    local function r1(x)
        return math.floor(x * 10) / 10
    end
    local ____array_37 = __TS__SparseArrayNew(
        {
            "pid",
            bot:GetPlayerID()
        },
        {"aid", p.aid},
        {
            "pos",
            LaneConfig.PositionOf(bot)
        },
        {
            "lane",
            bot:GetAssignedLane()
        },
        {"camp", p.plan.camp.campIdx},
        {"slot", p.plan.slot},
        {"res", r.success and "ok" or "fail"},
        {"why", why},
        {"label", label or p.label},
        {
            "div",
            share(p)
        },
        {"n", p.wave},
        {
            "left",
            r1(p.left)
        },
        {
            "away",
            r1(DotaTime() - p.left)
        },
        {
            "died",
            bot:IsAlive() and 0 or 1
        },
        {"hit", p.hit == true and 1 or 0},
        {"idle", p.idle},
        {
            "wd",
            p.near ~= nil and math.floor(p.near + 0.5) or nil
        },
        {"nn", p.neutrals},
        unpack(campFields(p.start))
    )
    __TS__SparseArrayPush(
        ____array_37,
        {
            "sh",
            math.floor((p.hitAt - p.plan.slot) * 10 + 0.5) / 10
        },
        {
            "s0",
            p.timer.first ~= nil and math.floor(p.timer.first * 10 + 0.5) / 10 or nil
        },
        {"lv", p.timer.reads},
        {
            "nsp",
            p.timer.timing.neutralSpeed ~= nil and math.floor(p.timer.timing.neutralSpeed + 0.5) or nil
        },
        {"hr", p.timer.hit ~= nil and "geo" or "plan"},
        {"hc", p.timer.n},
        {"hn", p.timer.next},
        {"hb", p.timer.back},
        {"ht", p.hat},
        {
            "shs",
            p.shs ~= nil and math.floor(p.shs * 10 + 0.5) / 10 or nil
        },
        {
            "shh",
            p.shh ~= nil and math.floor(p.shh * 100 + 0.5) / 100 or nil
        }
    )
    local ____r_success_36
    if r.success then
        ____r_success_36 = r.message == "done" and "free" or (r.message == "timer" and "timer" or nil)
    else
        ____r_success_36 = nil
    end
    __TS__SparseArrayPush(____array_37, {"we", ____r_success_36})
    local fields = {__TS__SparseArraySpread(____array_37)}
    if not r.success then
        Telemetry.Event("pull_job", fields)
        return
    end
    local now = DotaTime()
    p.endAt = now
    trailing[bot:GetPlayerID()] = {
        pull = p,
        fields = fields,
        ["until"] = math.max(
            now,
            PullTiming.WaveAt(p.timer) or now
        ) + ____exports.SETTINGS.TrailSec
    }
end
--- Samples a finished pull's wave until its trail ends, then writes its line with `dt`. A new pull's start writes it first.
local function trail(bot, flush)
    local pid = bot:GetPlayerID()
    local tr = trailing[pid]
    if tr == nil then
        return
    end
    if not flush and DotaTime() < tr["until"] then
        sampleWave(tr.pull)
        freeCheck(bot, tr.pull)
        return
    end
    trailing[pid] = nil
    local p = tr.pull
    local ____Telemetry_Event_39 = Telemetry.Event
    local ____array_38 = __TS__SparseArrayNew(unpack(tr.fields))
    __TS__SparseArrayPush(
        ____array_38,
        {
            "dt",
            share(p)
        },
        {"fn", p.fn},
        {"ft", p.ft},
        {"wb", p.wb}
    )
    ____Telemetry_Event_39(
        "pull_job",
        {__TS__SparseArraySpread(____array_38)}
    )
end
local function verbCamp(p)
    local radii = LaneConfig.Settings().Radii
    local o = p.spawner.location
    local d = math.sqrt((p.stand.x - o.x) ^ 2 + (p.stand.y - o.y) ^ 2)
    local approach = d > radii.StandApproach + radii.JobArrive and Vector(o.x + (p.stand.x - o.x) * radii.StandApproach / d, o.y + (p.stand.y - o.y) * radii.StandApproach / d, o.z) or nil
    return {
        stand = p.stand,
        approach = approach,
        box = {min = p.spawner.min, max = p.spawner.max},
        origin = o,
        margin = radii.BoxMargin,
        search = radii.NeutralSearch
    }
end
local function verbPlan(bot, pull, aggroAt)
    local p = pull.plan
    local s = LaneConfig.Settings()
    local camp = verbCamp(p)
    camp.earlier = function()
        pull.hitAt = PullTiming.Read(
            pull.timer,
            DotaTime()
        )
        return aggroAt - pull.hitAt
    end
    return {
        bail = function() return bailPoint(bot) end,
        bailFor = ____exports.SETTINGS.BailFor,
        camp = camp,
        aggroAt = aggroAt,
        lead = p.lead,
        watchAt = function() return shedPoint(bot, pull) end,
        watchDone = function() return freed(bot, pull) end,
        watchSec = s.Timing.WatchSec,
        watchUntil = function()
            local w = PullTiming.WaveAt(pull.timer)
            return w ~= nil and w + s.PullTiming.WatchAfterWave or nil
        end,
        leadDeadline = aggroAt + s.Timing.JobMaxAfterAggro,
        arrive = s.Radii.JobArrive,
        startLate = s.Timing.JobStartLate,
        approachLead = s.Timing.StandApproachLead,
        noCampAfter = s.Timing.NoCampAfter,
        confirmFor = s.Timing.AggroConfirm
    }
end
local body = __TS__Generator(function(bot, p, aggroAt, ctx)
    local hooks = {
        label = function(l)
            ctx.label(l)
            p.label = l
            pcall(notePhase, bot, p)
            if l == "lead" and p.hat == nil then
                p.hat = DotaTime()
            end
        end,
        urgent = ctx.urgent
    }
    return __TS__DelegatedYield(Tasks.Jobs().pull(
        bot,
        verbPlan(bot, p, aggroAt),
        hooks
    ))
end)
--- The slot this puller would have to leave for now, with the lane's read of it: undefined before the leave time and once
-- the slot's wave is handled. The lane is read once per wave, on the first frame at or after the leave time.
local function dueSlot(bot, now, camp)
    local pid = bot:GetPlayerID()
    local p = planFor(bot, now, camp)
    if p == nil or Decider.Closed(
        bot,
        "pull",
        slotKey(p.slot)
    ) then
        return nil
    end
    local walk = travel(bot, p)
    local timer = timers[pid]
    if timer == nil or not ____exports.SameWave(timer.slot, p.slot) then
        timer = PullTiming.Timer(
            p.timing,
            p.slot,
            LaneConfig.Settings().PullTiming.FullPast
        )
        timers[pid] = timer
    end
    local hitAt = PullTiming.Read(timer, now)
    if now < hitAt - walk - ____exports.SETTINGS.Early then
        return nil
    end
    local d = decided[pid]
    if d == nil or not ____exports.SameWave(d.slot, p.slot) then
        local reading = LanePush.Read(
            bot:GetTeam(),
            bot:GetAssignedLane()
        )
        local gone = LanePush.WaveGoneNow(
            bot:GetTeam(),
            bot:GetAssignedLane(),
            ____exports.PulledSpawn(p.slot),
            p.slot + ____exports.SETTINGS.ArriveAfter
        )
        local tgt = LanePush.TargetOf(bot:GetAssignedLane())
        local forced = Drill.ForcedAt(
            "pull",
            ____exports.PulledSpawn(p.slot)
        )
        if forced ~= nil then
            d = {
                slot = p.slot,
                want = forced == "on",
                reading = reading,
                gone = gone,
                rule = forced == "on" and "drill" or nil,
                drill = true
            }
        else
            local byNew = ____exports.Wanted(gone, tgt)
            d = {
                slot = p.slot,
                want = byNew,
                reading = reading,
                gone = gone,
                rule = byNew and "new" or nil
            }
        end
        decided[pid] = d
    end
    return {
        p = p,
        timer = timer,
        hitAt = hitAt,
        walk = walk,
        d = d
    }
end
HOST = BotMode.Farm
--- The record's look at the lane's camp while no pull of this hero runs (a running pull's walk looks in Step; after its hit
-- the neutrals are out of the box). Full when the hero stands within CampReadNear of the camp's origin. Both arms, so the
-- shadow line carries the same record.
local function watch(bot, read)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    if running[pid] ~= nil or now - (watchedAt[pid] or -math.huge) < ____exports.SETTINGS.RecordEvery then
        return
    end
    watchedAt[pid] = now
    local sp = read.SpawnerFor(bot)
    if sp == nil then
        return
    end
    read.NoteSighting(
        sp,
        read.CampStateOf(sp),
        bot:IsAlive() and GetUnitToLocationDistance(bot, sp.location) <= ____exports.SETTINGS.CampReadNear
    )
end
--- Why a wanted pull may not start now. Danger is the shared read's answer where the hero stands; a hero Valve's attack or a
-- retreat holds is left to it. The camp's damage is the pull's own check, since the shared read prices no neutral damage.
-- The old job's HP floor, hero-hit check, enemy-site rule and partner check are gone: once started, stopping is the
-- decider's (it lets go when stock would retreat) and the verb's bail.
local function startBlock(bot, camp, now, hitAt, read)
    local gate = read.CampGate(camp, now, hitAt)
    if gate ~= nil then
        return gate
    end
    if SafeGather.At(
        bot,
        bot:GetLocation(),
        {who = "pull_start"}
    ).level == "deadly" then
        return "enemy-near"
    end
    local own = not Ours.On("BusyFirst")
    local mode = bot:GetActiveMode()
    if (own or not Ours.On("FightFirst")) and mode == BotMode.Attack then
        return "busy"
    end
    if own and mode == BotMode.Retreat then
        return "busy"
    end
    return campDmgGate(bot, camp.dmg) or (own and Decider.Acting(bot) and "acting" or nil)
end
local seedsLogged = false
--- Once a game, the seeded pull camps' resolution (`ev=pull_camp_seed`), once the spawner list is in.
function ____exports.LogSeeds()
    if seedsLogged or not Telemetry.IsEnabled() then
        return
    end
    local reads = Camps.SeedReads()
    if #reads == 0 then
        return
    end
    seedsLogged = true
    for ____, r in ipairs(reads) do
        Telemetry.Event("pull_camp_seed", {
            {"key", r.key},
            {"idx", r.idx},
            {"td", r.td},
            {"ld", r.ld},
            {"ok", r.ok and 1 or 0}
        })
    end
end
--- The row's upkeep each decider round, for the lane's puller (`rowWho`), before `wants` (the seed line is `LogSeeds`, from the tick): the runner's tick, the hero-hit mark on a
-- running pull, the trail of the last one, and the record's look at the camp. Switched off (`on` false) only the look, and only with
-- telemetry on, so the shadow line carries the same record.
local function rowTick(bot, reads, on)
    if on then
        Tasks.Tick(bot)
        local cur = running[bot:GetPlayerID()]
        if cur ~= nil then
            if bot:WasRecentlyDamagedByAnyHero(HERO_HIT_WITHIN) then
                cur.hit = true
            end
            return
        end
        trail(bot, false)
        if Tasks.Jobs() == nil then
            return
        end
    elseif not Telemetry.IsEnabled() then
        return
    end
    if not LaneConfig.InLaningPhase() or not bot:IsAlive() then
        return
    end
    watch(bot, reads.camp)
end
--- The row's `wants`, asked every scoring round, with no side effects: an offer while a pull runs, or the slot due now with its line
-- (`Decider.Line`). The lane is read once per slot at the leave time; a wanted pull then is held back (`hold`) by `startBlock`
-- until it could no longer reach the camp by the hit's late limit (`close`, `late`). A pull the decider let go of (stock's retreat)
-- or another mode took is ended by the engine once the host has been without the hero for `preemptAfter`; its slot is closed, so it
-- does not start again. As a shadow (`shadow`, the switch off): the slot's line at the leave time, without the start checks; a
-- shadowed slot is where a puller standing where stock left it would have had to leave, so the two arms' slots match by wave.
local function rowWants(bot, reads, shadow)
    local read = reads.camp
    local cur = running[bot:GetPlayerID()]
    if cur ~= nil then
        return {tgt = "camp:" .. tostring(cur.plan.camp.campIdx)}
    end
    if shadow ~= true and Tasks.Jobs() == nil or not LaneConfig.InLaningPhase() or not bot:IsAlive() then
        return nil
    end
    local now = DotaTime()
    local due = dueSlot(bot, now, read)
    if due == nil then
        return nil
    end
    local p = due.p
    local timer = due.timer
    local hitAt = due.hitAt
    local walk = due.walk
    local d = due.d
    local camp = read.CampStateOf(p.spawner)
    camp.known = read.Known(p.spawner)
    if shadow == true then
        return {line = lineOf(bot, d, p.slot, camp)}
    end
    if not d.want then
        return {line = lineOf(
            bot,
            d,
            p.slot,
            camp,
            d.drill == true and "drill" or (d.reading == nil and "no-read" or "lane")
        )}
    end
    if camp.known.n < read.SETTINGS.StrongAt and read.CampGate(camp, now, hitAt) == nil then
        return {line = lineOf(
            bot,
            d,
            p.slot,
            camp,
            "weak"
        )}
    end
    camp.dmg = ____exports.CampDamage(bot, camp, p.spawner.type)
    camp.php = bot:GetHealth()
    camp.se = siteEnemy(p)
    local why = startBlock(
        bot,
        camp,
        now,
        hitAt,
        read
    )
    local late = hitAt + LaneConfig.Settings().Timing.JobStartLate
    if now + walk > late then
        return {line = lineOf(
            bot,
            d,
            p.slot,
            camp,
            why or "late",
            true
        )}
    end
    if why ~= nil then
        return {line = lineOf(
            bot,
            d,
            p.slot,
            camp,
            nil,
            nil,
            why
        )}
    end
    local pull = {
        plan = p,
        left = now,
        host = HOST,
        wave = 0,
        peak = 0,
        neutrals = 0,
        hitAt = hitAt,
        timer = timer,
        start = camp
    }
    local data = {pull = pull, aggroAt = hitAt}
    return {
        tgt = "camp:" .. tostring(p.camp.campIdx),
        by = late - walk,
        at = p.stand,
        secs = hitAt - now + walk,
        line = lineOf(bot, d, p.slot, camp),
        data = data
    }
end
--- The row's `begin`: starts the pull its offer carries; the decider writes the slot's line, with the attempt id set here.
local function rowBegin(bot, offer)
    local pid = bot:GetPlayerID()
    local pd = offer.data
    if pd == nil then
        return false
    end
    local pull = pd.pull
    local aggroAt = pd.aggroAt
    trail(bot, true)
    local ok = Tasks.Start(
        bot,
        {
            name = "pull",
            host = HOST,
            preemptAfter = 1,
            stallAfter = 4,
            onEnd = function(r, info) return finish(bot, pull, r, info.label) end
        },
        function(ctx) return body(bot, pull, aggroAt, ctx) end
    )
    if not ok then
        return false
    end
    pull.aid = Telemetry.NextAid(pid)
    offer.aid = pull.aid
    running[pid] = pull
    jobLine(bot, pull, "start", "trigger")
    return true
end
--- The row's verb: one frame of the pull; true once it has ended.
local function rowStep(bot)
    Step(bot)
    return running[bot:GetPlayerID()] == nil
end
--- The hold of the phase the running pull is in (`PHASES`), asked each decider round; hard with no pull running.
local function rowSoft(bot)
    local p = running[bot:GetPlayerID()]
    return p ~= nil and holdOf(p.phase) == "soft"
end
____exports.ROW = {
    name = "pull",
    switch = "SupportPull",
    who = rowWho,
    tick = rowTick,
    wants = rowWants,
    begin = rowBegin,
    step = rowStep,
    soft = rowSoft
}
function ____exports.Running(bot)
    return running[bot:GetPlayerID()] ~= nil
end
function ____exports.NoteIdleHeld(bot)
    local p = running[bot:GetPlayerID()]
    if p ~= nil then
        p.idle = (p.idle or 0) + 1
    end
end
return ____exports
