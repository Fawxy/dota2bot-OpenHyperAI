--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]

local ____modules = {}
local ____moduleCache = {}
local ____originalRequire = require
local function require(file, ...)
    if ____moduleCache[file] then
        return ____moduleCache[file].value
    end
    if ____modules[file] then
        local module = ____modules[file]
        local value = nil
        if (select("#", ...) > 0) then value = module(...) else value = module(file) end
        ____moduleCache[file] = { value = value }
        return value
    else
        if ____originalRequire then
            return ____originalRequire(file)
        else
            error("module '" .. file .. "' not found")
        end
    end
end
____modules = {
["types"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
return ____exports
 end,
["abort"] = function(...) 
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
local TAG = {}
--- Ends the running task with `result` from any generator depth; the runner finishes it as if returned.
function ____exports.abortWith(result)
    local thrown = {tag = TAG, result = result}
    error(thrown, 0)
end
function ____exports.abort(reason, message)
    return ____exports.abortWith({success = false, reason = reason, message = message})
end
--- The carried result if `err` was raised by `abort`/`must`, else undefined.
function ____exports.aborted(err)
    if type(err) ~= "table" then
        return nil
    end
    local t = err
    return rawequal(t.tag, TAG) and t.result or nil
end
--- Runs `g` and returns its result if it succeeded; a failure ends the whole task with that result, its message
-- replaced by `message` when given.
____exports.must = __TS__Generator(function(g, message)
    local r = __TS__DelegatedYield(g)
    if r == nil then
        return {success = true, reason = "ok"}
    end
    if not r.success then
        ____exports.abortWith(message == nil and r or ({success = false, reason = r.reason, message = message}))
    end
    return r
end)
return ____exports
 end,
["adapter"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local current
--- Host integration: the host injects claims, etiquette, time, logging and the kill switch here.
function ____exports.init(a)
    current = a
end
function ____exports.get()
    return current
end
return ____exports
 end,
["skill"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local ____adapter = require("adapter")
local get = ____adapter.get
--- Last-hit error half-width (fraction of own damage) at skill 0 and 1. Skill 1 is exact (user 12/11/2026), here and below.
____exports.LAST_HIT_ERROR_LOW = 0.15
____exports.LAST_HIT_ERROR_HIGH = 0
--- Seconds of swing-timing error per unit of last-hit error: 0.15 -> 0.3 s.
____exports.TIMING_PER_ERROR = 2
--- Chance per creep of a lapse (a clearly late swing) at skill 0 and 1, when the profile has no `lapse`.
____exports.LAPSE_LOW = 0.15
____exports.LAPSE_HIGH = 0
function ____exports.lerp(low, high, t)
    return low + (high - low) * t
end
--- Uniform [0, 1) from the adapter's `random` (tests seed it), else `math.random`.
function ____exports.random()
    local a = get()
    if a ~= nil and a.random ~= nil then
        return a.random()
    end
    return math.random()
end
--- The bot's skill in [0, 1], read through the adapter every call; 1 when the host gives none.
function ____exports.of(bot)
    local a = get()
    local s = a ~= nil and a.skill ~= nil and a.skill(bot) or nil
    if s == nil then
        return 1
    end
    return math.max(
        0,
        math.min(1, s)
    )
end
function ____exports.profile(bot)
    local a = get()
    local p = a ~= nil and a.profile ~= nil and a.profile(bot) or nil
    return p or ({react = 0, jitter = 0})
end
--- `secs` scaled by a uniform factor in 1 +- jitter/2 of the bot's profile.
function ____exports.jitter(bot, secs)
    local j = ____exports.profile(bot).jitter
    return secs * (1 - j / 2 + ____exports.random() * j)
end
--- One sampled reaction delay: the profile's `react` +- jitter/2. 0 when the host gives no profile.
function ____exports.react(bot)
    return ____exports.jitter(
        bot,
        ____exports.profile(bot).react
    )
end
--- Half-width of the per-creep damage-estimate error: the host's `lastHitError`, else lerped from skill.
function ____exports.lastHitError(bot)
    local a = get()
    if a ~= nil and a.lastHitError ~= nil then
        return math.max(
            0,
            a.lastHitError(bot)
        )
    end
    return ____exports.lerp(
        ____exports.LAST_HIT_ERROR_LOW,
        ____exports.LAST_HIT_ERROR_HIGH,
        ____exports.of(bot)
    )
end
function ____exports.lapseChance(bot)
    return ____exports.profile(bot).lapse or ____exports.lerp(
        ____exports.LAPSE_LOW,
        ____exports.LAPSE_HIGH,
        ____exports.of(bot)
    )
end
--- Gaussian sigma (s) of a timed action's error at skill 0 and 1.
____exports.TIMING_SIGMA_LOW = 1.5
____exports.TIMING_SIGMA_HIGH = 0
--- Draws past this many sigmas are clamped, so one roll can never wreck a job outright.
____exports.TIMING_CLAMP = 2.5
--- Standard normal (Box-Muller) from `random()`.
function ____exports.gauss()
    local u1 = math.max(
        0.000001,
        ____exports.random()
    )
    local u2 = ____exports.random()
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end
function ____exports.timingSigma(bot)
    return ____exports.lerp(
        ____exports.TIMING_SIGMA_LOW,
        ____exports.TIMING_SIGMA_HIGH,
        ____exports.of(bot)
    )
end
--- One sampled timing error in seconds for a timed action (pull/stack aggro, rune arrival); positive is late.
function ____exports.timingError(bot)
    local s = ____exports.timingSigma(bot)
    return math.max(
        -____exports.TIMING_CLAMP * s,
        math.min(
            ____exports.TIMING_CLAMP * s,
            ____exports.gauss() * s
        )
    )
end
return ____exports
 end,
["verbs_util"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local ____adapter = require("adapter")
local get = ____adapter.get
function ____exports.ok()
    return {success = true, reason = "ok"}
end
function ____exports.fail(reason, message)
    return {success = false, reason = reason, message = message}
end
function ____exports.now()
    return get().now()
end
--- True once game time has reached `deadline`; verbs then fail `timeout`.
function ____exports.expired(deadline)
    return deadline ~= nil and ____exports.now() >= deadline
end
--- A point built through the adapter's `vector` when it has one.
function ____exports.vec(x, y, z)
    local make = get().vector
    return make ~= nil and make(x, y, z or 0) or ({x = x, y = y, z = z})
end
function ____exports.dist(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end
--- Reports a deliberate stand-still to the adapter's `hold`; no tag, no report.
function ____exports.hold(bot, tag)
    if tag == nil then
        return
    end
    local a = get()
    if a.hold ~= nil then
        a.hold(bot, tag)
    end
end
--- Released, dead or out of sight.
function ____exports.targetLost(t)
    local ____this_1
    ____this_1 = t
    local ____opt_0 = ____this_1.IsNull
    local ____temp_2 = ____opt_0 and ____opt_0(____this_1)
    if ____temp_2 == nil then
        ____temp_2 = false
    end
    local ____temp_6 = ____temp_2 or not t:IsAlive()
    if not ____temp_6 then
        local ____this_4
        ____this_4 = t
        local ____opt_3 = ____this_4.CanBeSeen
        local ____temp_5 = ____opt_3 and ____opt_3(____this_4)
        if ____temp_5 == nil then
            ____temp_5 = true
        end
        ____temp_6 = not ____temp_5
    end
    return ____temp_6
end
--- `interrupted` or `timeout` when `opts` says to stop now, else undefined.
function ____exports.stopped(opts)
    if opts.interruptIf ~= nil and opts.interruptIf() then
        return ____exports.fail("interrupted")
    end
    if ____exports.expired(opts.deadline) then
        return ____exports.fail("timeout")
    end
    return nil
end
return ____exports
 end,
["verbs"] = function(...) 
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
-- End of Lua Library inline imports
local ____exports = {}
local ____skill = require("skill")
local random = ____skill.random
local ____verbs_util = require("verbs_util")
local dist = ____verbs_util.dist
local expired = ____verbs_util.expired
local fail = ____verbs_util.fail
local hold = ____verbs_util.hold
local now = ____verbs_util.now
local ok = ____verbs_util.ok
local stopped = ____verbs_util.stopped
local targetLost = ____verbs_util.targetLost
local vec = ____verbs_util.vec
--- Walks through `points` in order. Each frame, every leading waypoint already within tolerance is skipped,
-- so a bot that starts at (or overshoots onto) later waypoints never walks back. `timeout` runs from the
-- start of the walk; stuck detection restarts at each new waypoint and is disabled by `stuckSecs = math.huge`.
____exports.walkPath = __TS__Generator(function(bot, points, opts)
    if opts == nil then
        opts = {}
    end
    local tolerance = opts.tolerance or 150
    local timeout = opts.timeout or 10
    local stuckSecs = opts.stuckSecs or 1.5
    local start = now()
    local i = 0
    local tracking = -1
    local prev = start
    local best = 0
    local stuckClock = 0
    while true do
        local t = now()
        if not bot:IsAlive() then
            return fail("dead")
        end
        while i < #points and dist(
            bot:GetLocation(),
            points[i + 1]
        ) <= tolerance do
            i = i + 1
        end
        if i >= #points then
            return ok()
        end
        if opts.interruptIf ~= nil and opts.interruptIf() then
            return fail("interrupted")
        end
        if t - start > timeout or expired(opts.deadline) then
            return fail("timeout")
        end
        local d = dist(
            bot:GetLocation(),
            points[i + 1]
        )
        if tracking ~= i then
            tracking = i
            best = d
            stuckClock = 0
        elseif d <= best - 25 then
            best = d
            stuckClock = 0
        else
            local ____this_1
            ____this_1 = bot
            local ____opt_0 = ____this_1.IsStunned
            local ____temp_2 = ____opt_0 and ____opt_0(____this_1)
            if ____temp_2 == nil then
                ____temp_2 = false
            end
            if not ____temp_2 then
                stuckClock = stuckClock + (t - prev)
            end
        end
        prev = t
        if stuckClock >= stuckSecs then
            return fail("stuck")
        end
        bot:Action_MoveToLocation(points[i + 1])
        coroutine.yield()
    end
end)
____exports.walkTo = __TS__Generator(function(bot, loc, opts)
    if opts == nil then
        opts = {}
    end
    return __TS__DelegatedYield(____exports.walkPath(bot, {loc}, opts))
end)
____exports.wait = __TS__Generator(function(bot, secs, opts)
    if opts == nil then
        opts = {}
    end
    local start = now()
    while true do
        if not bot:IsAlive() then
            return fail("dead")
        end
        if opts.interruptIf ~= nil and opts.interruptIf() then
            return fail("interrupted")
        end
        if now() - start >= secs then
            return ok()
        end
        if expired(opts.deadline) then
            return fail("timeout")
        end
        coroutine.yield()
    end
end)
--- Finishes as soon as game time reaches `t`, on the first resume without yielding if it already has.
____exports.waitUntil = __TS__Generator(function(bot, t, opts)
    if opts == nil then
        opts = {}
    end
    while true do
        if not bot:IsAlive() then
            return fail("dead")
        end
        if now() >= t then
            return ok()
        end
        if opts.interruptIf ~= nil and opts.interruptIf() then
            return fail("interrupted")
        end
        if expired(opts.deadline) then
            return fail("timeout")
        end
        hold(bot, opts.hold)
        coroutine.yield()
    end
end)
--- `walkTo(opts.safe)` with retreat defaults: tolerance 300, timeout 20, stuckSecs 3.
____exports.retreatTo = __TS__Generator(function(bot, opts)
    return __TS__DelegatedYield(____exports.walkTo(
        bot,
        opts.safe,
        __TS__ObjectAssign({}, opts, {tolerance = opts.tolerance or 300, timeout = opts.timeout or 20, stuckSecs = opts.stuckSecs or 3})
    ))
end)
--- Orders a queued attack on `pick()` and finishes `ok` once it is confirmed to have landed: the bot's last
-- attack time rose past its reading at the order (never compared with another clock), the target is
-- attacking the bot, or `opts.confirmed()`. A target that dies or vanishes before confirmation is dropped and
-- a new one picked and ordered the next frame, which restarts the `confirmFor` clock.
____exports.attackAndConfirm = __TS__Generator(function(bot, pick, opts)
    if bot.GetLastAttackTime == nil then
        return fail("unsupported")
    end
    local start = now()
    local target
    local baseline = 0
    local orderedAt = 0
    while true do
        if not bot:IsAlive() then
            return fail("dead")
        end
        local stop = stopped(opts)
        if stop ~= nil then
            return stop
        end
        if target == nil then
            target = pick()
            if target ~= nil then
                bot:Action_AttackUnit(target, true)
                baseline = bot:GetLastAttackTime()
                orderedAt = now()
            elseif now() - start >= opts.findFor then
                return fail("no_target")
            elseif opts.searchAt ~= nil then
                bot:Action_MoveToLocation(opts.searchAt)
            end
        else
            local ____temp_6 = bot:GetLastAttackTime() > baseline
            if not ____temp_6 then
                local ____temp_5 = opts.aggroConfirms ~= false
                if ____temp_5 then
                    local ____this_4
                    ____this_4 = target
                    local ____opt_3 = ____this_4.GetAttackTarget
                    ____temp_5 = (____opt_3 and ____opt_3(____this_4)) == bot
                end
                ____temp_6 = ____temp_5
            end
            local ____temp_6_10 = ____temp_6
            if not ____temp_6_10 then
                local ____opt_7 = opts.confirmed
                local ____temp_9 = ____opt_7 and ____opt_7()
                if ____temp_9 == nil then
                    ____temp_9 = false
                end
                ____temp_6_10 = ____temp_9
            end
            if ____temp_6_10 then
                return ok()
            elseif now() - orderedAt >= opts.confirmFor then
                return fail("missed")
            elseif targetLost(target) then
                target = nil
            else
                hold(bot, opts.hold)
            end
        end
        coroutine.yield()
    end
end)
local function scattered(p, r)
    if r <= 0 then
        return p
    end
    local a = random() * 2 * math.pi
    local d = random() * r
    return vec(
        p.x + math.cos(a) * d,
        p.y + math.sin(a) * d,
        p.z
    )
end
local function stepped(from, p, r, min, max)
    local len = min + random() * (max - min)
    local a = random() * 2 * math.pi
    local x = from.x + math.cos(a) * len
    local y = from.y + math.sin(a) * len
    if dist({x = x, y = y}, p) > r then
        local d = dist(from, p)
        if d > 0.000001 then
            x = from.x + (p.x - from.x) / d * len
            y = from.y + (p.y - from.y) / d * len
        end
        local e = dist({x = x, y = y}, p)
        if e > r then
            x = p.x + (x - p.x) / e * r
            y = p.y + (y - p.y) / e * r
        end
    end
    return vec(x, y, p.z)
end
--- Posture verb: keeps the bot within `tolerance` of `point()` (re-read every frame) and never ends `ok` by itself.
-- A new spot is picked when the point moves more than half the tolerance or every `repath` s (+jitter). An order
-- is issued on every resume (walk to the spot, or stand on the bot's own location), so an order the host gave
-- between resumes never sticks. `point()` returning undefined stands the bot still.
____exports.holdAt = __TS__Generator(function(bot, point, opts)
    if opts == nil then
        opts = {}
    end
    local tolerance = opts.tolerance or 100
    local repath = opts.repath or 1
    local jitter = opts.jitter or 0.3
    local scatter = opts.scatter or 50
    local follow = opts.follow or tolerance / 2
    local anchor
    local spot
    local nextPick = 0
    while true do
        if not bot:IsAlive() then
            return fail("dead")
        end
        if opts.interruptIf ~= nil and opts.interruptIf() then
            return fail("interrupted")
        end
        if expired(opts.deadline) then
            return fail("timeout")
        end
        local t = now()
        local p = point()
        if p == nil then
            anchor = nil
            bot:Action_MoveToLocation(bot:GetLocation())
            hold(bot, opts.hold)
        else
            if anchor == nil or t >= nextPick or dist(p, anchor) > follow then
                local step = opts.step
                local here = bot:GetLocation()
                spot = step ~= nil and dist(here, p) <= scatter + tolerance and stepped(
                    here,
                    p,
                    scatter,
                    step[1],
                    step[2]
                ) or scattered(p, scatter)
                anchor = p
                nextPick = t + repath * (1 + jitter * (random() - 0.5))
            end
            if dist(
                bot:GetLocation(),
                spot
            ) > tolerance then
                bot:Action_MoveToLocation(spot)
            else
                bot:Action_MoveToLocation(bot:GetLocation())
                hold(bot, opts.hold)
            end
        end
        coroutine.yield()
    end
end)
return ____exports
 end,
["verbs_cast"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
-- End of Lua Library inline imports
local ____exports = {}
local ____verbs = require("verbs")
local walkTo = ____verbs.walkTo
local ____verbs_util = require("verbs_util")
local dist = ____verbs_util.dist
local fail = ____verbs_util.fail
local now = ____verbs_util.now
local ok = ____verbs_util.ok
local stopped = ____verbs_util.stopped
local targetLost = ____verbs_util.targetLost
local REORDER_SECS = 0.5
local CHANNEL_SLACK = 0.25
local function inPhase(bot, ability)
    local ____this_1
    ____this_1 = ability
    local ____opt_0 = ____this_1.IsInAbilityPhase
    local ____temp_4 = ____opt_0 and ____opt_0(____this_1)
    if ____temp_4 == nil then
        local ____this_3
        ____this_3 = bot
        local ____opt_2 = ____this_3.IsCastingAbility
        ____temp_4 = ____opt_2 and ____opt_2(____this_3)
    end
    local ____temp_4_5 = ____temp_4
    if ____temp_4_5 == nil then
        ____temp_4_5 = false
    end
    return ____temp_4_5
end
local function channeling(bot, ability)
    local ____this_7
    ____this_7 = ability
    local ____opt_6 = ____this_7.IsChanneling
    local ____temp_10 = ____opt_6 and ____opt_6(____this_7)
    if ____temp_10 == nil then
        local ____this_9
        ____this_9 = bot
        local ____opt_8 = ____this_9.IsChanneling
        ____temp_10 = ____opt_8 and ____opt_8(____this_9)
    end
    return ____temp_10
end
local function orderFor(bot, ability, opts)
    local target = opts.target
    if target ~= nil then
        if bot.Action_UseAbilityOnEntity == nil then
            return nil
        end
        return function() return bot:Action_UseAbilityOnEntity(ability, target) end
    end
    local at = opts.at
    if at ~= nil then
        if bot.Action_UseAbilityOnLocation == nil then
            return nil
        end
        return function() return bot:Action_UseAbilityOnLocation(ability, at) end
    end
    if bot.Action_UseAbility == nil then
        return nil
    end
    return function() return bot:Action_UseAbility(ability) end
end
--- Casts `ability` and finishes `ok` only once its effect is seen: the cooldown rose above its reading at the
-- order, or mana fell by at least half the mana cost. A cast phase that is seen and then ends without that
-- effect (two frames in a row, allowing the effect to show a frame late) fails `interrupted`; a unit target
-- that dies or vanishes first fails `no_target`.
-- 
-- Re-ordering: while neither the cast phase nor the effect has been seen, the order is re-issued every
-- 0.5 s (another order in the same frame may have replaced it). Never once the phase is seen, since
-- re-issuing during the cast point risks restarting it, and only when a phase signal exists at all.
-- Failing (including `interruptIf`/`deadline`) does not cancel a cast in progress in-game.
-- 
-- The default `timeout` assumes the caster is already in range and facing; pass a longer one when the order
-- has to walk the bot into cast range first.
-- 
-- Channels (`channel: true`): after the effect, waits for the channel; ends `ok` if it ran within 0.25 s of
-- `GetChannelTime()`, else `interrupted`. Early ends shorter than that slack are indistinguishable from
-- natural ones. A target dying mid-channel counts as an early end.
-- 
-- UNVERIFIED in-game: that `GetCooldownTimeRemaining` / mana drop are visible within a frame of the cast
-- point ending; that `IsInAbilityPhase` is true for the whole cast point; that a stun-cancelled cast starts
-- no cooldown and costs no mana; that re-issuing the same cast order before its phase starts is harmless;
-- that channelled abilities start their cooldown when the channel starts; `IsChanneling` on the handle
-- (falls back to the unit's). Abilities with neither cooldown nor mana cost (and not channelled) can never
-- be confirmed and time out; charge-based abilities may not raise the cooldown and rely on mana.
____exports.cast = __TS__Generator(function(bot, ability, opts)
    if opts == nil then
        opts = {}
    end
    local ____temp_14 = ability == nil
    if not ____temp_14 then
        local ____this_12
        ____this_12 = ability
        local ____opt_11 = ____this_12.IsNull
        local ____temp_13 = ____opt_11 and ____opt_11(____this_12)
        if ____temp_13 == nil then
            ____temp_13 = false
        end
        ____temp_14 = ____temp_13
    end
    if ____temp_14 then
        return fail("not_castable", "no ability")
    end
    local order = orderFor(bot, ability, opts)
    if order == nil then
        return fail("unsupported")
    end
    local ____this_16
    ____this_16 = ability
    local ____opt_15 = ____this_16.GetManaCost
    local cost = ____opt_15 and ____opt_15(____this_16) or 0
    local canSeeChannel = channeling(bot, ability) ~= nil and ability.GetChannelTime ~= nil
    if opts.channel == true and not canSeeChannel then
        return fail("unsupported")
    end
    local canSeeEffect = ability.GetCooldownTimeRemaining ~= nil or bot.GetMana ~= nil and cost > 0
    if not canSeeEffect then
        return fail("unsupported")
    end
    local canSeePhase = ability.IsInAbilityPhase ~= nil or bot.IsCastingAbility ~= nil
    if not bot:IsAlive() then
        return fail("dead")
    end
    local early = stopped(opts)
    if early ~= nil then
        return early
    end
    if not ability:IsFullyCastable() then
        return fail("not_castable")
    end
    if opts.target ~= nil and targetLost(opts.target) then
        return fail("no_target")
    end
    local start = now()
    local ____opts_timeout_19 = opts.timeout
    if ____opts_timeout_19 == nil then
        local ____this_18
        ____this_18 = ability
        local ____opt_17 = ____this_18.GetCastPoint
        ____opts_timeout_19 = (____opt_17 and ____opt_17(____this_18) or 0) + 1
    end
    local timeout = ____opts_timeout_19
    local ____this_21
    ____this_21 = ability
    local ____opt_20 = ____this_21.GetCooldownTimeRemaining
    local cd0 = ____opt_20 and ____opt_20(____this_21)
    local ____this_23
    ____this_23 = bot
    local ____opt_22 = ____this_23.GetMana
    local mana0 = ____opt_22 and ____opt_22(____this_23)
    local function effectSeen()
        local ____this_25
        ____this_25 = ability
        local ____opt_24 = ____this_25.GetCooldownTimeRemaining
        local cd = ____opt_24 and ____opt_24(____this_25)
        if cd ~= nil and cd0 ~= nil and cd > cd0 + 0.05 then
            return true
        end
        local ____this_27
        ____this_27 = bot
        local ____opt_26 = ____this_27.GetMana
        local mana = ____opt_26 and ____opt_26(____this_27)
        return cost > 0 and mana ~= nil and mana0 ~= nil and mana0 - mana >= cost * 0.5
    end
    order()
    local orderedAt = start
    local phaseSeen = false
    local phaseGone = 0
    while true do
        coroutine.yield()
        if not bot:IsAlive() then
            return fail("dead")
        end
        if effectSeen() or opts.channel == true and channeling(bot, ability) == true then
            break
        end
        if opts.target ~= nil and targetLost(opts.target) then
            return fail("no_target", "target lost before cast")
        end
        if inPhase(bot, ability) then
            phaseSeen = true
            phaseGone = 0
        elseif phaseSeen then
            phaseGone = phaseGone + 1
            if phaseGone >= 2 then
                return fail("interrupted", "cast phase cancelled")
            end
        end
        local stop = stopped(opts)
        if stop ~= nil then
            return stop
        end
        if now() - start >= timeout then
            return fail("timeout")
        end
        if canSeePhase and not phaseSeen and now() - orderedAt >= REORDER_SECS and ability:IsFullyCastable() then
            order()
            orderedAt = now()
        end
    end
    if opts.channel ~= true then
        return ok()
    end
    local channelTime = ability:GetChannelTime()
    local castAt = now()
    local channelStart
    while true do
        if not bot:IsAlive() then
            return fail("dead")
        end
        local ch = channeling(bot, ability) == true
        if channelStart == nil then
            if ch then
                channelStart = now()
            elseif now() - castAt > CHANNEL_SLACK then
                return fail("interrupted", "channel never started")
            end
        elseif not ch then
            if now() - channelStart >= channelTime - CHANNEL_SLACK then
                return ok()
            end
            return fail("interrupted", "channel ended early")
        elseif now() - channelStart > channelTime + 1 then
            return fail("timeout", "still channelling past channel time")
        end
        local stop = stopped(opts)
        if stop ~= nil then
            return stop
        end
        coroutine.yield()
    end
end)
local MAIN_SLOTS = 6
local function findMainItem(bot, name)
    if bot.FindItemSlot ~= nil then
        local slot = bot:FindItemSlot(name)
        local ____temp_28
        if slot >= 0 and slot < MAIN_SLOTS then
            ____temp_28 = bot:GetItemInSlot(slot)
        else
            ____temp_28 = nil
        end
        return ____temp_28
    end
    do
        local slot = 0
        while slot < MAIN_SLOTS do
            local item = bot:GetItemInSlot(slot)
            local ____temp_31 = item ~= nil
            if ____temp_31 then
                local ____opt_29 = item.GetName
                ____temp_31 = (____opt_29 and ____opt_29(item)) == name
            end
            if ____temp_31 then
                return item
            end
            slot = slot + 1
        end
    end
    return nil
end
--- Finds `itemName` in the six main inventory slots (backpack, stash, TP and neutral slots are not searched)
-- and casts it with `cast`, so the same options and confirmation apply.
-- UNVERIFIED in-game: that `FindItemSlot` returns the main-slot copy when the bot holds several.
____exports.useItem = __TS__Generator(function(bot, itemName, opts)
    if opts == nil then
        opts = {}
    end
    if bot.GetItemInSlot == nil then
        return fail("unsupported")
    end
    local item = findMainItem(bot, itemName)
    if item == nil then
        return fail("no_item", itemName)
    end
    return __TS__DelegatedYield(____exports.cast(bot, item, opts))
end)
local function dotaGlobal(name)
    return rawget(_G, name)
end
--- Walks to the rune at location constant `rune`, orders `Action_PickUpRune` and finishes `ok` when the
-- rune's status leaves `RUNE_STATUS_AVAILABLE` while we are within `tolerance` having ordered the pick-up
-- (or, with `confirmed`, when that says so). A rune that disappears before then fails `taken_by_other`;
-- one already reported missing fails `no_target` without moving. Re-orders the pick-up every 0.5 s.
-- 
-- Reads the Dota globals `GetRuneStatus`, `GetRuneSpawnLocation` and `RUNE_STATUS_AVAILABLE`/`_MISSING`
-- through `_G`, failing `unsupported` when absent.
-- 
-- UNVERIFIED in-game: that `GetRuneStatus` leaves `AVAILABLE` within a frame of the pick-up; that a rune
-- vanishing while we stand on it with a pick-up ordered was ours (another hero grabbing it at the same
-- moment reads as ok unless `confirmed` is given); that `Action_PickUpRune` is a no-op once it is gone.
____exports.pickUpRune = __TS__Generator(function(bot, rune, opts)
    if opts == nil then
        opts = {}
    end
    local status = dotaGlobal("GetRuneStatus")
    local available = dotaGlobal("RUNE_STATUS_AVAILABLE")
    local missing = dotaGlobal("RUNE_STATUS_MISSING")
    local spawnAt = dotaGlobal("GetRuneSpawnLocation")
    local loc = opts.at or (spawnAt ~= nil and spawnAt(rune) or nil)
    if status == nil or available == nil or missing == nil then
        return fail("unsupported")
    end
    if loc == nil or bot.Action_PickUpRune == nil then
        return fail("unsupported")
    end
    if not bot:IsAlive() then
        return fail("dead")
    end
    if status(rune) == missing then
        return fail("no_target", "rune missing")
    end
    local tolerance = opts.tolerance or 150
    local confirmFor = opts.confirmFor or 2
    local start = now()
    local deadline = start + (opts.timeout or 15)
    local seen = false
    local function gone()
        local s = status(rune)
        if s == available then
            seen = true
        end
        return s == missing or seen and s ~= available
    end
    local function lost()
        return seen and fail("taken_by_other") or fail("no_target", "rune missing")
    end
    local walked = __TS__DelegatedYield(walkTo(
        bot,
        loc,
        {
            tolerance = tolerance,
            timeout = deadline - start,
            stuckSecs = 3,
            interruptIf = function() return gone() or stopped(opts) ~= nil end
        }
    ))
    if not walked.success then
        if walked.reason ~= "interrupted" then
            return walked
        end
        if gone() then
            return lost()
        end
        return stopped(opts) or walked
    end
    if gone() then
        return lost()
    end
    if not seen then
        return fail("no_target", "rune not seen at location")
    end
    local orderedAt = now()
    local firstOrder = orderedAt
    bot:Action_PickUpRune(rune)
    while true do
        coroutine.yield()
        if not bot:IsAlive() then
            return fail("dead")
        end
        if gone() then
            if opts.confirmed ~= nil then
                return opts.confirmed() and ok() or fail("taken_by_other")
            end
            return dist(
                bot:GetLocation(),
                loc
            ) <= tolerance and ok() or fail("taken_by_other")
        end
        local stop = stopped(opts)
        if stop ~= nil then
            return stop
        end
        if now() >= deadline then
            return fail("timeout")
        end
        if now() - firstOrder >= confirmFor then
            return fail("missed")
        end
        if now() - orderedAt >= REORDER_SECS then
            bot:Action_PickUpRune(rune)
            orderedAt = now()
        end
    end
end)
return ____exports
 end,
["lasthit"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__StringIncludes(self, searchString, position)
    if not position then
        position = 1
    else
        position = position + 1
    end
    local index = string.find(self, searchString, position, true)
    return index ~= nil
end

local function __TS__New(target, ...)
    local instance = setmetatable({}, target.prototype)
    instance:____constructor(...)
    return instance
end

local function __TS__Class(self)
    local c = {prototype = {}}
    c.prototype.__index = c.prototype
    c.prototype.constructor = c
    return c
end

local function __TS__ClassExtends(target, base)
    target.____super = base
    local staticMetatable = setmetatable({__index = base}, base)
    setmetatable(target, staticMetatable)
    local baseMetatable = getmetatable(base)
    if baseMetatable then
        if type(baseMetatable.__index) == "function" then
            staticMetatable.__index = baseMetatable.__index
        end
        if type(baseMetatable.__newindex) == "function" then
            staticMetatable.__newindex = baseMetatable.__newindex
        end
    end
    setmetatable(target.prototype, base.prototype)
    if type(base.prototype.__index) == "function" then
        target.prototype.__index = base.prototype.__index
    end
    if type(base.prototype.__newindex) == "function" then
        target.prototype.__newindex = base.prototype.__newindex
    end
    if type(base.prototype.__tostring) == "function" then
        target.prototype.__tostring = base.prototype.__tostring
    end
end

local Error, RangeError, ReferenceError, SyntaxError, TypeError, URIError
do
    local function getErrorStack(self, constructor)
        if debug == nil then
            return nil
        end
        local level = 1
        while true do
            local info = debug.getinfo(level, "f")
            level = level + 1
            if not info then
                level = 1
                break
            elseif info.func == constructor then
                break
            end
        end
        if __TS__StringIncludes(_VERSION, "Lua 5.0") then
            return debug.traceback(("[Level " .. tostring(level)) .. "]")
        else
            return debug.traceback(nil, level)
        end
    end
    local function wrapErrorToString(self, getDescription)
        return function(self)
            local description = getDescription(self)
            local caller = debug.getinfo(3, "f")
            local isClassicLua = __TS__StringIncludes(_VERSION, "Lua 5.0") or _VERSION == "Lua 5.1"
            if isClassicLua or caller and caller.func ~= error then
                return description
            else
                return (description .. "\n") .. tostring(self.stack)
            end
        end
    end
    local function initErrorClass(self, Type, name)
        Type.name = name
        return setmetatable(
            Type,
            {__call = function(____, _self, message) return __TS__New(Type, message) end}
        )
    end
    local ____initErrorClass_1 = initErrorClass
    local ____class_0 = __TS__Class()
    ____class_0.name = ""
    function ____class_0.prototype.____constructor(self, message)
        if message == nil then
            message = ""
        end
        self.message = message
        self.name = "Error"
        self.stack = getErrorStack(nil, self.constructor.new)
        local metatable = getmetatable(self)
        if metatable and not metatable.__errorToStringPatched then
            metatable.__errorToStringPatched = true
            metatable.__tostring = wrapErrorToString(nil, metatable.__tostring)
        end
    end
    function ____class_0.prototype.__tostring(self)
        return self.message ~= "" and (self.name .. ": ") .. self.message or self.name
    end
    Error = ____initErrorClass_1(nil, ____class_0, "Error")
    local function createErrorClass(self, name)
        local ____initErrorClass_3 = initErrorClass
        local ____class_2 = __TS__Class()
        ____class_2.name = ____class_2.name
        __TS__ClassExtends(____class_2, Error)
        function ____class_2.prototype.____constructor(self, ...)
            ____class_2.____super.prototype.____constructor(self, ...)
            self.name = name
        end
        return ____initErrorClass_3(nil, ____class_2, name)
    end
    RangeError = createErrorClass(nil, "RangeError")
    ReferenceError = createErrorClass(nil, "ReferenceError")
    SyntaxError = createErrorClass(nil, "SyntaxError")
    TypeError = createErrorClass(nil, "TypeError")
    URIError = createErrorClass(nil, "URIError")
end

local function __TS__ObjectGetOwnPropertyDescriptors(object)
    local metatable = getmetatable(object)
    if not metatable then
        return {}
    end
    return rawget(metatable, "_descriptors") or ({})
end

local function __TS__Delete(target, key)
    local descriptors = __TS__ObjectGetOwnPropertyDescriptors(target)
    local descriptor = descriptors[key]
    if descriptor then
        if not descriptor.configurable then
            error(
                __TS__New(
                    TypeError,
                    ((("Cannot delete property " .. tostring(key)) .. " of ") .. tostring(target)) .. "."
                ),
                0
            )
        end
        descriptors[key] = nil
        return true
    end
    target[key] = nil
    return true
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
-- End of Lua Library inline imports
local ____exports = {}
local now, dist, locOf, listedGone, laneCreeps, enemyHeroes, others, physical, flightTime, launchFlight, projectileSpeed, windupOf, windupSeconds, windupLeft, windupLanding, attackersByTarget, flightsAt, sameShot, phaseOf, scanAttackers, ownOf, ownWindup, ownRange, cooldownAt, turnAt, ownCommitTime, ownHit, lowestHit, ACTIVITY_ATTACK, ACTIVITY_ATTACK2, RANGED_ABOVE, HERO_LAUNCH_OFFSET, CREEP_LAUNCH_OFFSET, QUERY_RADIUS, TOWER_DROP, HIT_HEIGHT, WINDUP_GAP, windups, FORECAST_MAX, atan2, TURN_RATE, TURN_SLACK
local ____adapter = require("adapter")
local get = ____adapter.get
local Skill = require("skill")
function now()
    return get().now()
end
function dist(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end
function locOf(n, u)
    local l = n.loc[u]
    if l == nil then
        l = u:GetLocation() or false
        n.loc[u] = l
    end
    local ____temp_3
    if l == false then
        ____temp_3 = nil
    else
        ____temp_3 = l
    end
    return ____temp_3
end
function listedGone(n, u)
    local g = n.dead[u]
    if g == nil then
        g = not u:IsAlive() or locOf(n, u) == nil
        n.dead[u] = g
    end
    return g
end
function laneCreeps(bot, n, enemies)
    if enemies then
        if n.enemyCreeps == nil then
            local ____n_6 = n
            local ____this_5
            ____this_5 = bot
            local ____opt_4 = ____this_5.GetNearbyLaneCreeps
            ____n_6.enemyCreeps = ____opt_4 and ____opt_4(____this_5, QUERY_RADIUS, true) or ({})
        end
        return n.enemyCreeps
    end
    if n.allyCreeps == nil then
        local ____n_9 = n
        local ____this_8
        ____this_8 = bot
        local ____opt_7 = ____this_8.GetNearbyLaneCreeps
        ____n_9.allyCreeps = ____opt_7 and ____opt_7(____this_8, QUERY_RADIUS, false) or ({})
    end
    return n.allyCreeps
end
function enemyHeroes(bot, n)
    if n.enemyHeroes == nil then
        local ____n_12 = n
        local ____this_11
        ____this_11 = bot
        local ____opt_10 = ____this_11.GetNearbyHeroes
        ____n_12.enemyHeroes = ____opt_10 and ____opt_10(____this_11, QUERY_RADIUS, true, 0) or ({})
    end
    return n.enemyHeroes
end
function others(bot, n)
    if n.others ~= nil then
        return n.others
    end
    local out = {}
    local towers = {}
    local heroes = {}
    local hostile = {}
    for ____, enemies in ipairs({true, false}) do
        local ____enemies_15
        if enemies then
            ____enemies_15 = enemyHeroes(bot, n)
        else
            local ____this_14
            ____this_14 = bot
            local ____opt_13 = ____this_14.GetNearbyHeroes
            ____enemies_15 = ____opt_13 and ____opt_13(____this_14, QUERY_RADIUS, false, 0) or ({})
        end
        for ____, h in ipairs(____enemies_15) do
            if h.GetLocation ~= nil and h.IsAlive ~= nil then
                out[#out + 1] = h
                heroes[h] = true
                if enemies then
                    hostile[h] = true
                end
            end
        end
        local ____this_17
        ____this_17 = bot
        local ____opt_16 = ____this_17.GetNearbyTowers
        for ____, t in ipairs(____opt_16 and ____opt_16(____this_17, QUERY_RADIUS, enemies) or ({})) do
            out[#out + 1] = t
            towers[t] = true
            if enemies then
                hostile[t] = true
            end
        end
    end
    n.others = out
    n.hostile = hostile
    n.towers = towers
    n.heroes = heroes
    return out
end
function physical(creep, raw)
    if creep.GetActualIncomingDamage == nil then
        return raw
    end
    return creep:GetActualIncomingDamage(raw, DAMAGE_TYPE_PHYSICAL or 1)
end
function flightTime(ground, drop, speed)
    return math.sqrt(ground * ground + drop * drop) / speed
end
function launchFlight(a, creep, n, bot, speed)
    if speed <= 0 then
        return 0
    end
    others(bot, n)
    local ground = math.max(
        0,
        dist(
            locOf(n, a),
            locOf(n, creep)
        ) - CREEP_LAUNCH_OFFSET
    )
    return flightTime(ground, n.towers[a] == true and TOWER_DROP or 0, speed)
end
function projectileSpeed(u)
    local ____this_19
    ____this_19 = u
    local ____opt_18 = ____this_19.GetAttackRange
    if (____opt_18 and ____opt_18(____this_19) or 0) <= RANGED_ABOVE then
        return 0
    end
    local ____this_21
    ____this_21 = u
    local ____opt_20 = ____this_21.GetAttackProjectileSpeed
    local speed = ____opt_20 and ____opt_20(____this_21) or 0
    return speed > 0 and speed or 0
end
function windupOf(point, speed)
    return (point or 0) / math.max(0.01, speed or 1)
end
function windupSeconds(a)
    local ____windupOf_27 = windupOf
    local ____this_23
    ____this_23 = a
    local ____opt_22 = ____this_23.GetAttackPoint
    local ____temp_26 = ____opt_22 and ____opt_22(____this_23)
    local ____this_25
    ____this_25 = a
    local ____opt_24 = ____this_25.GetAttackSpeed
    return ____windupOf_27(
        ____temp_26,
        ____opt_24 and ____opt_24(____this_25)
    )
end
function windupLeft(a)
    if a.GetAnimActivity == nil then
        return nil
    end
    local act = a:GetAnimActivity()
    if act ~= ACTIVITY_ATTACK and act ~= ACTIVITY_ATTACK2 then
        windups[a] = nil
        return nil
    end
    if a.GetAnimCycle == nil or a.GetAttackPoint == nil then
        return nil
    end
    local t = now()
    local cycle = a:GetAnimCycle()
    local ____this_29
    ____this_29 = a
    local ____opt_28 = ____this_29.GetAttackSpeed
    local reading = ____opt_28 and ____opt_28(____this_29)
    local speed = math.max(0.01, reading or 1)
    local point = a:GetAttackPoint()
    local w = windups[a]
    if w == nil or cycle < w.c or t < w.t or t - w.t > WINDUP_GAP then
        w = {t0 = t, c0 = cycle, t = t, c = cycle}
        windups[a] = w
    else
        w.t = t
        w.c = cycle
    end
    local left = windupOf(point, reading) - (t - w.t0) - w.c0 / speed
    return left > 0 and left or nil
end
function windupLanding(bot, a, creep, n, known)
    local t = windupLeft(a)
    if t == nil then
        return nil
    end
    return t + launchFlight(
        a,
        creep,
        n,
        bot,
        known ~= nil and known or projectileSpeed(a)
    )
end
function attackersByTarget(bot, n)
    if n.byTarget ~= nil then
        return n.byTarget
    end
    local by = {}
    local ____this_31
    ____this_31 = bot
    local ____opt_30 = ____this_31.GetTeam
    local myTeam = ____opt_30 and ____opt_30(____this_31)
    local function add(a, enemy, neutral)
        if neutral == nil then
            neutral = false
        end
        if a == bot or listedGone(n, a) then
            return
        end
        local ____temp_35 = not neutral and (myTeam == nil or enemy)
        if ____temp_35 then
            local ____this_33
            ____this_33 = a
            local ____opt_32 = ____this_33.CanBeSeen
            local ____temp_34 = ____opt_32 and ____opt_32(____this_33)
            if ____temp_34 == nil then
                ____temp_34 = true
            end
            ____temp_35 = not ____temp_34
        end
        if ____temp_35 then
            return
        end
        local ____this_37
        ____this_37 = a
        local ____opt_36 = ____this_37.GetAttackTarget
        local target = ____opt_36 and ____opt_36(____this_37)
        if target == nil or target == nil then
            return
        end
        local list = by[target]
        if list == nil then
            list = {}
            by[target] = list
        end
        list[#list + 1] = a
    end
    for ____, c in ipairs(laneCreeps(bot, n, true)) do
        add(c, true)
    end
    for ____, c in ipairs(laneCreeps(bot, n, false)) do
        add(c, false)
    end
    local ____this_39
    ____this_39 = bot
    local ____opt_38 = ____this_39.GetNearbyNeutralCreeps
    for ____, c in ipairs(____opt_38 and ____opt_38(____this_39, QUERY_RADIUS) or ({})) do
        add(c, false, true)
    end
    for ____, o in ipairs(others(bot, n)) do
        add(o, n.hostile[o] == true)
    end
    n.byTarget = by
    return by
end
function flightsAt(bot, creep, withSelf, n)
    local flights = {}
    local latest = {}
    local here = locOf(n, creep)
    local ____this_50
    ____this_50 = creep
    local ____opt_49 = ____this_50.GetIncomingTrackingProjectiles
    for ____, p in ipairs(____opt_49 and ____opt_49(____this_50) or ({})) do
        do
            local __continue66
            repeat
                local c = p.caster
                local ____temp_43 = p.is_attack ~= true or c == nil or c == nil
                if not ____temp_43 then
                    local ____opt_40 = c.IsNull
                    local ____temp_42 = ____opt_40 and ____opt_40(c)
                    if ____temp_42 == nil then
                        ____temp_42 = false
                    end
                    ____temp_43 = ____temp_42
                end
                if ____temp_43 then
                    __continue66 = true
                    break
                end
                if not withSelf and c == bot then
                    __continue66 = true
                    break
                end
                local ____opt_44 = c.GetAttackProjectileSpeed
                local speed = ____opt_44 and ____opt_44(c) or 0
                if speed <= 0 then
                    __continue66 = true
                    break
                end
                local t = flightTime(
                    dist(p.location, here),
                    math.max(0, (p.location.z or 0) - (here.z or 0) - HIT_HEIGHT),
                    speed
                )
                local ____t_48 = t
                local ____opt_46 = c.GetAttackDamage
                flights[#flights + 1] = {
                    caster = c,
                    t = ____t_48,
                    damage = ____opt_46 and ____opt_46(c) or 0
                }
                latest[c] = math.max(latest[c] or -math.huge, t)
                __continue66 = true
            until true
            if not __continue66 then
                break
            end
        end
    end
    return {flights = flights, latest = latest}
end
function sameShot(land, flight, period)
    return land ~= nil and flight ~= nil and math.abs(land - flight) < period / 2
end
function phaseOf(bot, a, creep, n, latest, period, known)
    local seen = windupLanding(
        bot,
        a,
        creep,
        n,
        known
    )
    local ____sameShot_result_51
    if sameShot(seen, latest[a], period) then
        ____sameShot_result_51 = nil
    else
        ____sameShot_result_51 = seen
    end
    local land = ____sameShot_result_51
    return {land = land, last = land or latest[a]}
end
function scanAttackers(bot, creep, horizon, n)
    horizon = math.min(horizon, FORECAST_MAX)
    local raw = 0
    local dps = 0
    local between = 0
    local ____flightsAt_result_52 = flightsAt(bot, creep, false, n)
    local flights = ____flightsAt_result_52.flights
    local latest = ____flightsAt_result_52.latest
    for ____, f in ipairs(flights) do
        if f.t <= horizon then
            raw = raw + f.damage
        end
    end
    for ____, a in ipairs(attackersByTarget(bot, n)[creep] or ({})) do
        do
            local __continue77
            repeat
                if a == creep then
                    __continue77 = true
                    break
                end
                local ____opt_53 = a.GetAttackDamage
                local damage = ____opt_53 and ____opt_53(a) or 0
                local ____opt_55 = a.GetSecondsPerAttack
                local period = ____opt_55 and ____opt_55(a) or 1
                local ____phaseOf_result_57 = phaseOf(
                    bot,
                    a,
                    creep,
                    n,
                    latest,
                    period
                )
                local land = ____phaseOf_result_57.land
                local last = ____phaseOf_result_57.last
                if land ~= nil and land <= horizon then
                    raw = raw + damage
                end
                dps = dps + damage / period
                if last == nil then
                    between = between + damage / period
                else
                    local ____temp_60 = period > 0
                    if ____temp_60 then
                        local ____opt_58 = n.heroes
                        ____temp_60 = (____opt_58 and ____opt_58[a]) ~= true
                    end
                    if ____temp_60 then
                        do
                            local t = last + period
                            while t <= horizon do
                                raw = raw + damage
                                t = t + period
                            end
                        end
                    end
                end
                __continue77 = true
            until true
            if not __continue77 then
                break
            end
        end
    end
    return {raw = raw, dps = dps, between = between}
end
function ownOf(n, bot)
    local o = n.owns[bot]
    if o == nil then
        o = {}
        n.owns[bot] = o
    end
    return o
end
function ownWindup(bot, n)
    local o = ownOf(n, bot)
    if o.windup == nil then
        o.windup = windupSeconds(bot)
    end
    return o.windup
end
function ownRange(bot, n)
    local o = ownOf(n, bot)
    if o.range == nil then
        o.range = bot:GetAttackRange()
    end
    return o.range
end
function cooldownAt(bot, n)
    local o = ownOf(n, bot)
    if o.cooldown == nil then
        local a = get()
        local left = 0
        if a.attackClock ~= nil and bot.GetSecondsPerAttack ~= nil and bot.GetLastAttackTime ~= nil then
            local idle = bot:GetSecondsPerAttack() - ownWindup(bot, n)
            local since = a.attackClock() - bot:GetLastAttackTime() + 0.01
            if since >= -0.1 then
                left = math.max(0, since) < idle and idle - math.max(0, since) or 0
            end
        end
        o.cooldown = left
    end
    return o.cooldown
end
function turnAt(bot, creep, n)
    local o = ownOf(n, bot)
    if o.facing == nil then
        local ____this_112
        ____this_112 = bot
        local ____opt_111 = ____this_112.GetFacing
        o.facing = ____opt_111 and ____opt_111(____this_112) or false
    end
    local facing = o.facing
    if facing == false then
        return 0
    end
    local a = locOf(n, bot)
    local b = locOf(n, creep)
    local want = atan2(b.y - a.y, b.x - a.x)
    local d = math.abs(want - facing * math.pi / 180) % (2 * math.pi)
    if d > math.pi then
        d = 2 * math.pi - d
    end
    return 0.03 * math.max(0, d - TURN_SLACK) / TURN_RATE
end
function ownCommitTime(bot, creep, n)
    return ownWindup(bot, n) + cooldownAt(bot, n) + turnAt(bot, creep, n)
end
function ownHit(bot, creep, n)
    local t = ownCommitTime(bot, creep, n)
    local o = ownOf(n, bot)
    if o.shot == nil then
        local ____this_117
        ____this_117 = bot
        local ____opt_116 = ____this_117.GetAttackProjectileSpeed
        o.shot = ____opt_116 and ____opt_116(____this_117) or 0
    end
    local speed = o.shot
    local range = ownRange(bot, n)
    if range > RANGED_ABOVE and speed > 0 then
        local d = dist(
            locOf(n, bot),
            locOf(n, creep)
        ) - HERO_LAUNCH_OFFSET
        t = t + math.min(
            math.max(0, d),
            range
        ) / speed
    end
    return t
end
function lowestHit(bot, creep, n, scale)
    if scale == nil then
        scale = 1
    end
    local o = ownOf(n, bot)
    if o.damage == nil then
        o.damage = bot:GetAttackDamage()
        local ____this_124
        ____this_124 = bot
        local ____opt_123 = ____this_124.GetBaseDamageVariance
        o.variance = ____opt_123 and ____opt_123(____this_124) or 0
    end
    return physical(creep, (o.damage - o.variance) * scale)
end
ACTIVITY_ATTACK = 1503
ACTIVITY_ATTACK2 = 1504
RANGED_ABOVE = 320
HERO_LAUNCH_OFFSET = 39
CREEP_LAUNCH_OFFSET = 22
QUERY_RADIUS = 1600
--- Skill above which, of several creeps killable now, the ranged/siege one is taken.
local RANGED_PRIORITY_SKILL = 0.6
--- Extra seconds a lapse delays the swing, on top of the normal timing error.
local LAPSE_MIN = 0.15
local LAPSE_MAX = 0.4
--- Seconds a hit must land before ours to be relied on: one server tick at 30 fps.
local MIN_MARGIN = 0.034
--- The frame margin: 1.2x the observed gap between the frames the verb is stepped at (MIN_MARGIN to MAX_MARGIN).
-- It only bounds how early in the attack cooldown an order may be given; the prediction horizon uses MIN_MARGIN.
local MAX_MARGIN = 0.3
--- Seconds of the creep's HP history the observed damage rate is read over (at least one lane creep attack cycle, 1 s,
-- with room for the hits to be unevenly spaced), and the least history it needs (under one creep hit apart: shorter
-- and a single hit reads as a huge rate).
local OBSERVE_WINDOW = 1.5
local OBSERVE_MIN = 0.3
--- Seconds ahead over which attacks are visible as wind-ups (a creep's attack point is 0.467 s).
local SEEN_AHEAD = 0.45
--- An attack order may be given this long before the cooldown ends: Dota queues it and the swing starts on time.
local COOLDOWN_QUEUE = 0.25
--- Seconds after the predicted hit time before an unresolved swing counts as `missed`.
local CONFIRM_SLACK = 0.5
--- A gap between the frames the verb is stepped at longer than this is a pause (the host stopped stepping the body, e.g.
-- its mode changed), not a slow frame: frame gaps run under MAX_MARGIN / 1.2. Message attribution only (`wb=paused`).
local PAUSE_GAP = 0.5
local function ok()
    return {success = true, reason = "ok"}
end
local function fail(reason)
    return {success = false, reason = reason}
end
local function expired(deadline)
    return deadline ~= nil and now() >= deadline
end
--- Dead, released, or out of our sight: a handle of a unit in the fog stays valid and alive but reads no location,
-- so `dist` on it would error.
local function gone(u)
    local ____this_1
    ____this_1 = u
    local ____opt_0 = ____this_1.IsNull
    local ____temp_2 = ____opt_0 and ____opt_0(____this_1)
    if ____temp_2 == nil then
        ____temp_2 = false
    end
    return ____temp_2 or not u:IsAlive() or u:GetLocation() == nil
end
local nearbyCache = {}
local function nearby(bot)
    local id = bot:GetPlayerID()
    local t = now()
    local hit = nearbyCache[id]
    if hit ~= nil and hit.t == t then
        return hit
    end
    local n = {t = t, owns = {}, loc = {}, dead = {}}
    nearbyCache[id] = n
    return n
end
TOWER_DROP = 150
HIT_HEIGHT = 110
WINDUP_GAP = 0.25
windups = setmetatable({}, {__mode = "k"})
--- Damage (after armour) the creep takes from others within `horizon` seconds (cut to FORECAST_MAX): attack projectiles in
-- flight, every attacker of either team winding up an attack on it, and (since slice pre-hit, 05/11/2026) the repeats of a
-- tower's or lane creep's such hit one attack cycle apart within the horizon, its phase being known. Attacks of an attacker
-- whose phase is unknown are not counted; the prediction runs every frame, so they enter it once their wind-up begins or
-- their projectile flies.
function ____exports.incomingDamage(bot, creep, horizon)
    return physical(
        creep,
        scanAttackers(
            bot,
            creep,
            horizon,
            nearby(bot)
        ).raw
    )
end
--- Damage per second (after armour) of the attackers targeting the creep: `dps` all of them, `between` only those whose
-- phase is unknown (no wind-up now and no attack projectile in flight: their next hit lands at an unknown time within one
-- attack cycle, so it is extrapolated; one winding up or with a projectile in flight is credited with that hit and its
-- repeats by `incomingDamage`; since slice pre-hit, 05/11/2026, before which only a wind-up counted as known).
function ____exports.incomingDps(bot, creep)
    local s = scanAttackers(
        bot,
        creep,
        0,
        nearby(bot)
    )
    return {
        dps = physical(creep, s.dps),
        between = physical(creep, s.between)
    }
end
FORECAST_MAX = 10
--- The creep's HP over the next `horizon` seconds from the hits the attacker index already sees: projectiles in flight
-- (arrival = distance / projectile speed), wind-ups (`windupLanding`), and for a tower or lane creep, its latest known hit
-- repeated every `GetSecondsPerAttack` while it attacks the creep now (UNVERIFIED in-game that it stays on it: a tower re-targets
-- on hero aggro or when the creep leaves its range, and a lane creep on aggro, which the repeats do not foresee). Heroes are not repeated: their next attacks are choices, not a cycle. Repeats assume the distance, and so the
-- flight time, stays as now. A fact for a caller that plans more than the one swing `lastHit` makes (the pre-hit under a
-- tower); `forecastHp` reads it.
function ____exports.hpForecast(bot, creep, horizon)
    horizon = math.min(horizon, FORECAST_MAX)
    local n = nearby(bot)
    others(bot, n)
    local towers = n.towers
    local heroes = n.heroes
    local function kindOf(a)
        return a == bot and "self" or (towers[a] == true and "tower" or (heroes[a] == true and "hero" or "creep"))
    end
    local hits = {}
    local ____flightsAt_result_61 = flightsAt(bot, creep, true, n)
    local flights = ____flightsAt_result_61.flights
    local latest = ____flightsAt_result_61.latest
    for ____, f in ipairs(flights) do
        if f.t <= horizon then
            hits[#hits + 1] = {
                t = f.t,
                damage = physical(creep, f.damage),
                by = kindOf(f.caster),
                attacker = f.caster,
                commit = 0
            }
        end
    end
    local unphased = 0
    local unphasedTower = false
    local unphasedHits = {}
    for ____, a in ipairs(attackersByTarget(bot, n)[creep] or ({})) do
        do
            local __continue89
            repeat
                if a == creep then
                    __continue89 = true
                    break
                end
                local kind = kindOf(a)
                local ____physical_65 = physical
                local ____creep_64 = creep
                local ____opt_62 = a.GetAttackDamage
                local damage = ____physical_65(
                    ____creep_64,
                    ____opt_62 and ____opt_62(a) or 0
                )
                local ____opt_66 = a.GetSecondsPerAttack
                local period = ____opt_66 and ____opt_66(a) or 1
                local speed = projectileSpeed(a)
                local ____phaseOf_result_68 = phaseOf(
                    bot,
                    a,
                    creep,
                    n,
                    latest,
                    period,
                    speed
                )
                local land = ____phaseOf_result_68.land
                local last = ____phaseOf_result_68.last
                local flight = launchFlight(
                    a,
                    creep,
                    n,
                    bot,
                    speed
                )
                if land ~= nil and land <= horizon then
                    hits[#hits + 1] = {
                        t = land,
                        damage = damage,
                        by = kind,
                        attacker = a,
                        commit = math.max(0, land - flight)
                    }
                end
                if last == nil then
                    unphased = unphased + damage / period
                    if kind == "tower" then
                        unphasedTower = true
                    end
                    unphasedHits[#unphasedHits + 1] = {
                        damage = damage,
                        period = period,
                        first = windupSeconds(a) + flight,
                        last = period + flight
                    }
                    __continue89 = true
                    break
                end
                if kind == "hero" or period <= 0 then
                    __continue89 = true
                    break
                end
                do
                    local t = last + period
                    while t <= horizon do
                        hits[#hits + 1] = {
                            t = t,
                            damage = damage,
                            by = kind,
                            attacker = a,
                            commit = math.max(0, t - flight)
                        }
                        t = t + period
                    end
                end
                __continue89 = true
            until true
            if not __continue89 then
                break
            end
        end
    end
    table.sort(
        hits,
        function(x, y) return x.t < y.t end
    )
    local ____temp_71 = creep:GetHealth()
    local ____this_70
    ____this_70 = creep
    local ____opt_69 = ____this_70.GetHealthRegen
    return {
        hp = ____temp_71,
        regen = ____opt_69 and ____opt_69(____this_70) or 0,
        horizon = horizon,
        hits = hits,
        unphased = unphased,
        unphasedTower = unphasedTower,
        unphasedHits = unphasedHits
    }
end
--- The forecast's HP `t` seconds from now (may go below 0: the creep is dead by then), the unknown-phase hits placed by `schedule`.
function ____exports.forecastHp(f, t, schedule)
    if schedule == nil then
        schedule = "spread"
    end
    local hp = f.hp + f.regen * t
    if schedule == "spread" then
        hp = hp - f.unphased * math.max(0, t - SEEN_AHEAD)
    else
        for ____, u in ipairs(f.unphasedHits) do
            local first = schedule == "early" and u.first or u.last
            if t >= first and u.period > 0 then
                hp = hp - u.damage * (math.floor((t - first) / u.period) + 1)
            end
        end
    end
    for ____, h in ipairs(f.hits) do
        if h.t > t then
            break
        end
        hp = hp - h.damage
    end
    return hp
end
--- How the belief counted a tower attacking the creep within `horizon` (the swing's relied horizon), read as `scanAttackers`
-- reads it: `n` its hits counted, `q` its projectiles in flight landing inside the horizon and `f` the earliest of them (s; -1
-- none), `u` its wind-up left and `l` that wind-up's landing (s; -1 not winding up, `l` also when it is the shot in flight), `d` the flight time by its distance and
-- projectile speed (0: read as no projectile), `r` the repeats counted and `p` its attack cycle (s). Undefined with no tower on
-- the creep. Swing-message attribution only.
local function towerCount(bot, creep, horizon)
    horizon = math.min(horizon, FORECAST_MAX)
    local n = nearby(bot)
    others(bot, n)
    local towers = n.towers
    for ____, a in ipairs(attackersByTarget(bot, n)[creep] or ({})) do
        do
            local __continue108
            repeat
                if towers[a] ~= true then
                    __continue108 = true
                    break
                end
                local q = 0
                local first = -1
                local ____flightsAt_result_72 = flightsAt(bot, creep, false, n)
                local flights = ____flightsAt_result_72.flights
                local latest = ____flightsAt_result_72.latest
                for ____, f in ipairs(flights) do
                    do
                        local __continue110
                        repeat
                            if f.caster ~= a or f.t > horizon then
                                __continue110 = true
                                break
                            end
                            q = q + 1
                            if first < 0 or f.t < first then
                                first = f.t
                            end
                            __continue110 = true
                        until true
                        if not __continue110 then
                            break
                        end
                    end
                end
                local left = windupLeft(a)
                local ____opt_73 = a.GetSecondsPerAttack
                local period = ____opt_73 and ____opt_73(a) or 1
                local ____phaseOf_result_75 = phaseOf(
                    bot,
                    a,
                    creep,
                    n,
                    latest,
                    period
                )
                local land = ____phaseOf_result_75.land
                local last = ____phaseOf_result_75.last
                local speed = projectileSpeed(a)
                local flight = launchFlight(
                    a,
                    creep,
                    n,
                    bot,
                    speed
                )
                local hits = q
                if land ~= nil and land <= horizon then
                    hits = hits + 1
                end
                local repeats = 0
                if last ~= nil and period > 0 then
                    do
                        local t = last + period
                        while t <= horizon do
                            repeats = repeats + 1
                            t = t + period
                        end
                    end
                end
                return string.format(
                    "tn=%d tq=%d tf=%.2f tu=%.2f tl=%.2f td=%.2f tr=%d tp=%.2f",
                    hits + repeats,
                    q,
                    first,
                    left or -1,
                    land or -1,
                    flight,
                    repeats,
                    period
                )
            until true
            if not __continue108 then
                break
            end
        end
    end
    return nil
end
--- The tower attacking the creep, if any. Swing-message attribution only.
local function towerOn(bot, creep)
    local n = nearby(bot)
    others(bot, n)
    for ____, a in ipairs(attackersByTarget(bot, n)[creep] or ({})) do
        if n.towers[a] == true then
            return a
        end
    end
    return nil
end
--- Seconds until the earliest attack projectile of `a` in flight at the creep lands, or undefined with none. Attribution only.
local function shotOf(bot, creep, a)
    local first
    for ____, f in ipairs(flightsAt(
        bot,
        creep,
        false,
        nearby(bot)
    ).flights) do
        if f.caster == a and (first == nil or f.t < first) then
            first = f.t
        end
    end
    return first
end
--- Enemy heroes in the attacker index on the creep whose wind-up lands within `horizon` (the hits `believe` credited
-- as certain): their count, raw damage, and the latest of their commit points (seconds until their attack point).
-- Swing-message attribution only.
local function enemyHeroWindups(bot, creep, horizon)
    local heroes = {}
    for ____, h in ipairs(enemyHeroes(
        bot,
        nearby(bot)
    )) do
        heroes[h] = true
    end
    local n = 0
    local raw = 0
    local commit = 0
    local frame = nearby(bot)
    for ____, a in ipairs(attackersByTarget(bot, frame)[creep] or ({})) do
        do
            local __continue129
            repeat
                if heroes[a] ~= true then
                    __continue129 = true
                    break
                end
                local land = windupLanding(bot, a, creep, frame)
                if land == nil or land > horizon then
                    __continue129 = true
                    break
                end
                n = n + 1
                local ____opt_76 = a.GetAttackDamage
                raw = raw + (____opt_76 and ____opt_76(a) or 0)
                commit = math.max(
                    commit,
                    windupLeft(a) or 0
                )
                __continue129 = true
            until true
            if not __continue129 then
                break
            end
        end
    end
    return {n = n, raw = raw, commit = commit}
end
local function watchHeroes(bot, creep, w)
    local seen = false
    local winding = false
    for ____, h in ipairs(enemyHeroes(
        bot,
        nearby(bot)
    )) do
        do
            local __continue134
            repeat
                local a = h
                local ____opt_78 = a.GetAttackTarget
                if (____opt_78 and ____opt_78(a)) ~= creep then
                    __continue134 = true
                    break
                end
                seen = true
                local up = windupLeft(a) ~= nil
                if up then
                    winding = true
                end
                if not up and (winding or w.windup > 0) then
                    __continue134 = true
                    break
                end
                local ____w_82 = w
                local ____opt_80 = a.GetAnimActivity
                ____w_82.act = ____opt_80 and ____opt_80(a) or -1
                local ____w_85 = w
                local ____opt_83 = a.GetAnimCycle
                ____w_85.cycle = ____opt_83 and ____opt_83(a) or -1
                local ____w_88 = w
                local ____opt_86 = a.GetAttackPoint
                ____w_88.point = ____opt_86 and ____opt_86(a) or -1
                __continue134 = true
            until true
            if not __continue134 then
                break
            end
        end
    end
    if seen then
        w.frames = w.frames + 1
    end
    if winding then
        w.windup = w.windup + 1
    end
end
local function watchCreeps(bot, creep, w)
    local n = nearby(bot)
    others(bot, n)
    for ____, a in ipairs(attackersByTarget(bot, n)[creep] or ({})) do
        do
            local __continue142
            repeat
                local ____temp_91 = a == creep
                if not ____temp_91 then
                    local ____opt_89 = n.heroes
                    ____temp_91 = (____opt_89 and ____opt_89[a]) == true
                end
                if ____temp_91 then
                    __continue142 = true
                    break
                end
                w.n = w.n + 1
                if windupLeft(a) ~= nil then
                    w.windup = w.windup + 1
                end
                local ____w_94 = w
                local ____opt_92 = a.GetAnimActivity
                ____w_94.act = ____opt_92 and ____opt_92(a) or -1
                local ____w_97 = w
                local ____opt_95 = a.GetAnimCycle
                ____w_97.cycle = ____opt_95 and ____opt_95(a) or -1
                local ____w_100 = w
                local ____opt_98 = a.GetAttackPoint
                ____w_100.point = ____opt_98 and ____opt_98(a) or -1
                local ____w_103 = w
                local ____opt_101 = a.GetSecondsPerAttack
                ____w_103.spa = ____opt_101 and ____opt_101(a) or -1
                __continue142 = true
            until true
            if not __continue142 then
                break
            end
        end
    end
end
local function creepWatchText(w)
    if w.n == 0 then
        return " cf=0 cwf=0"
    end
    return string.format(
        " cf=%d cwf=%d ca=%d cc=%.2f cpt=%.2f cs=%.2f",
        w.n,
        w.windup,
        w.act,
        w.cycle,
        w.point,
        w.spa
    )
end
local function heroWatchText(w)
    if w.frames == 0 then
        return " hf=0 hwf=0"
    end
    return string.format(
        " hf=%d hwf=%d ha=%d hc=%.2f hpt=%.2f",
        w.frames,
        w.windup,
        w.act,
        w.cycle,
        w.point
    )
end
--- The centre-to-centre distance within which `attacker` begins an attack on `target` without moving: its attack range plus
-- both hull radii (`GetBoundingRadius`, 0 for a handle without one). `range` is the attacker's attack range when the caller
-- has already read it. Source: banked games (commit 628bfdd0, docs/contracts/attackReach.md), 21,212 hero attacks on lane creeps begun
-- within 0.12 s of the creep's death in 1,394 games: they began up to range + 40 from a melee creep (hull 16) and range + 32
-- from a ranged creep (hull 8) for heroes of hull 24, and 28 of 21,212 began farther.
function ____exports.attackReach(attacker, target, range)
    local ____temp_106 = range or attacker:GetAttackRange()
    local ____this_105
    ____this_105 = attacker
    local ____opt_104 = ____this_105.GetBoundingRadius
    local ____temp_109 = ____temp_106 + (____opt_104 and ____opt_104(____this_105) or 0)
    local ____this_108
    ____this_108 = target
    local ____opt_107 = ____this_108.GetBoundingRadius
    return ____temp_109 + (____opt_107 and ____opt_107(____this_108) or 0)
end
--- Seconds until the bot can start its next swing (0 without the adapter's `attackClock`).
function ____exports.cooldownLeft(bot)
    return cooldownAt(
        bot,
        nearby(bot)
    )
end
local ____math_atan2_110 = math.atan2
if ____math_atan2_110 == nil then
    ____math_atan2_110 = math.atan
end
atan2 = ____math_atan2_110
TURN_RATE = 0.6
TURN_SLACK = 0.2
--- Seconds to turn to face the creep (0 without GetFacing).
function ____exports.turnTime(bot, creep)
    return turnAt(
        bot,
        creep,
        nearby(bot)
    )
end
--- Walking speed in game units per second: the handle's current speed, at least 100 (the game's floor), 300 when it gives none.
local function moveSpeed(bot)
    local ____math_max_115 = math.max
    local ____this_114
    ____this_114 = bot
    local ____opt_113 = ____this_114.GetCurrentMovementSpeed
    return ____math_max_115(
        100,
        ____opt_113 and ____opt_113(____this_114) or 300
    )
end
--- The distance from the bot to `target` less `attackReach`: negative inside the reach.
local function pastReach(bot, target, n)
    return dist(
        locOf(n, bot),
        locOf(n, target)
    ) - ____exports.attackReach(
        bot,
        target,
        ownRange(bot, n)
    )
end
--- Seconds for the bot to be in attack reach of `target` (`attackReach`) at its current speed and facing it (`turnTime`):
-- the walk of the distance past the reach, plus the turn.
function ____exports.returnTime(bot, target)
    local n = nearby(bot)
    return math.max(
        0,
        pastReach(bot, target, n)
    ) / moveSpeed(bot) + turnAt(bot, target, n)
end
--- An upper bound, in game units, on a walk straight away from `target` that still gets back in attack reach as the cooldown
-- ends (0 when there is none). With W = speed * (`cooldownLeft` - `turnTime`) and `past` = the distance to the target less
-- `attackReach` (negative inside it), the walk out d and back take (d + max(0, past + d)) / speed, so d <= min(W, (W - past) / 2),
-- floored at 0. It reads the turn now (about 0 just after an attack) and leaves out the turn away and the turn back (about
-- 0.15 s each), so a caller that walks the whole budget out and back is late by about 0.3 s. It is exact only with a per-frame
-- check of `cooldownLeft` against `returnTime`, as `attackStep` does.
function ____exports.stepBudget(bot, target)
    local n = nearby(bot)
    local w = moveSpeed(bot) * (cooldownAt(bot, n) - turnAt(bot, target, n))
    return math.max(
        0,
        math.min(
            w,
            (w - pastReach(bot, target, n)) / 2
        )
    )
end
--- Seconds from an attack order now until the bot's hit lands: wind-up (attack point / attack speed), the
-- cooldown left from its last attack (only with the adapter's `attackClock`), and projectile travel for a
-- ranged bot, and the turn to face the creep (`turnTime`).
function ____exports.ownHitTime(bot, creep)
    return ownHit(
        bot,
        creep,
        nearby(bot)
    )
end
local rolls = {}
--- Clears this module's state that outlives a frame: the wind-up records, the per-bot skill rolls and the nearby index. For a
-- test's setup, or a host starting a new game; play needs no call (the wind-up record restarts on its own guards, the
-- index on a new frame).
function ____exports.resetLastHitState()
    for k in pairs(windups) do
        windups[k] = nil
    end
    for k in pairs(rolls) do
        __TS__Delete(rolls, k)
    end
    for k in pairs(nearbyCache) do
        __TS__Delete(nearbyCache, k)
    end
end
local function rollFor(bot, creep)
    local id = bot:GetPlayerID()
    local byCreep = rolls[id]
    if byCreep == nil then
        byCreep = setmetatable({}, {__mode = "k"})
        rolls[id] = byCreep
    end
    local r = byCreep[creep]
    if r == nil then
        local width = Skill.lastHitError(bot)
        local shift = (2 * Skill.random() - 1) * width * Skill.TIMING_PER_ERROR
        if Skill.random() < Skill.lapseChance(bot) then
            shift = shift - Skill.lerp(
                LAPSE_MIN,
                LAPSE_MAX,
                Skill.random()
            )
        end
        r = {
            eps = 2 * Skill.random() - 1,
            shift = shift
        }
        byCreep[creep] = r
    end
    return r
end
--- True once the bot's error for this creep has been rolled (a peek: never rolls one, so it draws no random number).
local function hasRoll(bot, creep)
    local ____opt_118 = rolls[bot:GetPlayerID()]
    return (____opt_118 and ____opt_118[creep]) ~= nil
end
--- What the bot believes about a swing ordered now. A negative timing shift shortens the horizon (late swing);
-- a positive one extends it with the attackers' DPS, i.e. counts hits that have not started yet (early swing):
-- the visible prediction alone cannot over-anticipate, so without that extrapolation early errors vanish.
-- `observedDps` is the creep's measured HP loss per second while the caller watched it (0 when unknown). The part
-- of it the attacker index does not account for (observed minus the indexed attackers' DPS) is damage from
-- attackers the index misses (fogged, untracked), extrapolated over the horizon; where the index sees every
-- attacker the belief is unchanged, so the seen wind-ups keep their phase information. In the lane-only
-- calibration games (llhscn1, 03/11/2026) the seen hits came to about half the damage that landed before our hit.
local function believe(bot, creep, withError, observedDps, n, known)
    if observedDps == nil then
        observedDps = 0
    end
    if n == nil then
        n = nearby(bot)
    end
    local tHit = ownHit(bot, creep, n)
    local ____temp_122
    if known ~= nil then
        ____temp_122 = known.regen
    else
        local ____this_121
        ____this_121 = creep
        local ____opt_120 = ____this_121.GetHealthRegen
        ____temp_122 = ____opt_120 and ____opt_120(____this_121) or 0
    end
    local regen = ____temp_122
    local hp = known ~= nil and known.hp or creep:GetHealth()
    local relied = math.max(0, tHit - MIN_MARGIN)
    local s = scanAttackers(bot, creep, relied, n)
    local dps = physical(creep, s.dps)
    local between = physical(creep, s.between)
    local unseen = math.max(0, observedDps + regen - dps)
    local certain = hp + regen * tHit - physical(creep, s.raw)
    local visible = certain - math.max(0, relied - SEEN_AHEAD) * between - unseen * relied
    local believed = visible
    local reliedUsed = relied
    local width = 0
    local eps = 0
    if withError then
        local r = rollFor(bot, creep)
        width = Skill.lastHitError(bot)
        eps = r.eps
        if r.shift < 0 then
            local h = math.max(0, relied + r.shift)
            reliedUsed = h
            believed = hp + regen * h - physical(
                creep,
                scanAttackers(bot, creep, h, n).raw
            ) - math.max(0, h - SEEN_AHEAD) * between - unseen * h
        elseif r.shift > 0 then
            believed = visible + regen * r.shift - dps * r.shift
        end
    end
    return {
        tHit = tHit,
        survives = certain > 0,
        hpAtHit = believed,
        relied = reliedUsed,
        mine = known ~= nil and not withError and known.mine or lowestHit(bot, creep, n, 1 + eps * width),
        dps = dps
    }
end
--- Swing now: the creep survives everyone else until our hit lands, and (as believed) our hit then kills it.
local function due(b)
    return b.survives and b.hpAtHit <= b.mine
end
local function windowText(w)
    return string.format(
        " wo=%.2f wb=%s wn=%d wg=%.2f",
        w.at,
        w.by,
        w.frames,
        w.gap
    )
end
local function isRangedCreep(c)
    local ____this_126
    ____this_126 = c
    local ____opt_125 = ____this_126.GetUnitName
    local name = ____opt_125 and ____opt_125(____this_126)
    if name == nil then
        return false
    end
    return (string.find(name, "ranged", 1, true)) ~= nil or (string.find(name, "siege", 1, true)) ~= nil
end
local function deniable(c)
    local ____this_128
    ____this_128 = c
    local ____opt_127 = ____this_128.GetMaxHealth
    local max = ____opt_127 and ____opt_127(____this_128)
    return max == nil or c:GetHealth() < max / 2
end
--- Of `creeps`, the one closest to dying to our hit (exact prediction, no error), preferring a ranged or siege
-- creep already killable when the bot's skill is above RANGED_PRIORITY_SKILL.
local function choose(bot, creeps)
    local best
    local bestMargin = math.huge
    local ranged
    local preferRanged = Skill.of(bot) > RANGED_PRIORITY_SKILL
    for ____, c in ipairs(creeps) do
        local b = believe(bot, c, false)
        local margin = b.hpAtHit - b.mine
        if margin < bestMargin then
            bestMargin = margin
            best = c
        end
        if preferRanged and ranged == nil and b.survives and margin <= 0 and isRangedCreep(c) then
            ranged = c
        end
    end
    return ranged or best
end
--- Deny heuristic, UNVERIFIED in-game: assumes an enemy hero attacking the creep on its last live frame
-- landed the killing blow, and that Dota hands back the same handle for the same unit so `==` matches.
local function enemyTargeting(bot, creep)
    local ____this_130
    ____this_130 = bot
    local ____opt_129 = ____this_130.GetNearbyHeroes
    local heroes = ____opt_129 and ____opt_129(____this_130, 1200, true, 0)
    if heroes == nil then
        return false
    end
    for ____, h in ipairs(heroes) do
        local ____opt_131 = h.GetAttackTarget
        if (____opt_131 and ____opt_131(h)) == creep then
            return true
        end
    end
    return false
end
--- True only where `etaOf`'s full belief answers undefined anyway, read without it: no attacker in the index on the creep
-- and no attack projectile of another's in flight at it (incoming DPS 0), no drain (regen >= 0: the believed HP at our
-- hit is then at least its HP now), and its HP above the bot's lowest-roll hit (the belief's `mine` without error), so
-- the margin is positive with nothing to close it. Reads nothing that holds state (no wind-up record, no roll).
local function cannotComeDue(bot, c, n, cur)
    if cur.regen < 0 then
        return false
    end
    if cur.hp - cur.mine <= 0.000001 then
        return false
    end
    for ____, a in ipairs(attackersByTarget(bot, n)[c] or ({})) do
        if a ~= c then
            return false
        end
    end
    return #flightsAt(bot, c, false, n).flights == 0
end
--- Seconds until the creep is killable by a swing ordered then, the walk into attack reach (`attackReach`), and until it dies to the
-- others at their current DPS (hp at our hit over that DPS, plus our hit time; infinite with no one on it).
local function etaOf(bot, c, walkSpeed, n)
    local ____temp_135 = c:GetHealth()
    local ____this_134
    ____this_134 = c
    local ____opt_133 = ____this_134.GetHealthRegen
    local cur = {
        hp = ____temp_135,
        regen = ____opt_133 and ____opt_133(____this_134) or 0,
        mine = lowestHit(bot, c, n)
    }
    if cannotComeDue(bot, c, n, cur) then
        return nil
    end
    local b = believe(
        bot,
        c,
        false,
        0,
        n,
        cur
    )
    if not b.survives then
        return nil
    end
    local walk = math.max(
        0,
        pastReach(bot, c, n)
    ) / walkSpeed
    local margin = b.hpAtHit - b.mine
    local dps = b.dps + math.max(0, -cur.regen)
    local dies = dps > 0 and b.tHit + b.hpAtHit / dps or math.huge
    if margin <= 0 then
        return {0, walk, dies}
    end
    if dps <= 0 then
        return nil
    end
    return {margin / dps, walk, dies}
end
--- The lane creeps that become killable within `within` seconds of the bot reaching attack reach (`attackReach`), enemy creeps
-- first, then allied ones (a caller's tie-break may rely on that order; within each side, the host's creep order): enemy creeps to last-hit (the adapter's `lastHitFilter` applies) and allied creeps to deny. Facts only, with
-- exact prediction and no skill error (the verbs apply that when they swing): eta is when the creep becomes
-- killable by a swing ordered then (from incoming DPS), or the walk into attack reach if longer. Which one to go for is
-- the caller's choice.
function ____exports.laneTargets(bot, opts)
    if opts == nil then
        opts = {}
    end
    local out = {}
    if bot.GetAttackDamage == nil or bot.GetAttackPoint == nil or bot.GetNearbyLaneCreeps == nil then
        return out
    end
    local adapter = get()
    local n = nearby(bot)
    local radius = opts.radius or math.max(
        800,
        ownRange(bot, n) + 400
    )
    local within = opts.within or 1
    local speed = moveSpeed(bot)
    local here = locOf(n, bot)
    local function consider(c, kind)
        if listedGone(n, c) or dist(
            here,
            locOf(n, c)
        ) > radius then
            return
        end
        if kind == "lasthit" and adapter.lastHitFilter ~= nil and not adapter.lastHitFilter(bot, c) then
            return
        end
        local e = etaOf(bot, c, speed, n)
        if e == nil or e[1] - e[2] > within then
            return
        end
        out[#out + 1] = {
            creep = c,
            kind = kind,
            eta = math.max(e[1], e[2]),
            due = e[1],
            walk = e[2],
            dies = e[3],
            ranged = isRangedCreep(c)
        }
    end
    if opts.lastHit ~= false then
        for ____, c in ipairs(laneCreeps(bot, n, true)) do
            consider(c, "lasthit")
        end
    end
    if opts.deny ~= false and bot.GetDenies ~= nil then
        for ____, c in ipairs(laneCreeps(bot, n, false)) do
            consider(c, "deny")
        end
    end
    return out
end
local strike = __TS__Generator(function(bot, mode, opts)
    local observedDps
    local adapter = get()
    if bot.GetAttackDamage == nil or bot.GetAttackPoint == nil then
        return fail("unsupported")
    end
    if mode == "deny" and bot.GetDenies == nil then
        return fail("unsupported")
    end
    local start = now()
    local maxWait = opts.maxWait or 1.5
    local creep = opts.target
    if creep == nil then
        if bot.GetNearbyLaneCreeps == nil then
            return fail("unsupported")
        end
        local radius = opts.searchRadius or bot:GetAttackRange() + 300
        local here = bot:GetLocation()
        local n = nearby(bot)
        local candidates = 0
        local allowed = {}
        for ____, c in ipairs(laneCreeps(bot, n, mode ~= "deny")) do
            if not gone(c) and dist(
                here,
                c:GetLocation()
            ) <= radius then
                candidates = candidates + 1
                if mode == "deny" or adapter.lastHitFilter == nil or adapter.lastHitFilter(bot, c) then
                    allowed[#allowed + 1] = c
                end
            end
        end
        creep = choose(bot, allowed)
        if creep == nil then
            return fail(candidates > 0 and "etiquette" or "no_target")
        end
    elseif mode == "lasthit" and adapter.lastHitFilter ~= nil and not adapter.lastHitFilter(bot, creep) then
        return fail("etiquette")
    end
    local function counter()
        return mode == "deny" and bot:GetDenies() or bot:GetLastHits()
    end
    local function lostReason(enemyOnIt)
        return mode == "lasthit" and enemyOnIt and "denied" or "taken_by_other"
    end
    local baseline = counter()
    local enemyOnIt = false
    local tHit = 0
    local heroes = {
        frames = 0,
        windup = 0,
        act = -1,
        cycle = -1,
        point = -1
    }
    local creeps = {
        n = 0,
        windup = 0,
        act = -1,
        cycle = -1,
        point = -1,
        spa = -1
    }
    local diag = ""
    local held = "start"
    local phase
    local function enter(p)
        if p == phase then
            return
        end
        phase = p
        if opts.onPhase ~= nil then
            opts.onPhase(
                p,
                now()
            )
        end
    end
    local win = {at = -1, by = "none", frames = 0, gap = 0}
    local function openNow()
        return due(believe(
            bot,
            creep,
            hasRoll(bot, creep),
            observedDps
        ))
    end
    local function opened(t, gap, by)
        if win.frames == 0 then
            win.at = t - start
            win.by = by ~= "swing" and gap > PAUSE_GAP and "paused" or by
        end
        win.frames = win.frames + 1
    end
    local function early(r)
        r.message = ((string.format(
            "w=%.2f why=%s",
            now() - start,
            held
        ) .. windowText(win)) .. heroWatchText(heroes)) .. creepWatchText(creeps)
        return r
    end
    local lastFrame
    local tower
    local margin = MIN_MARGIN
    local gapSum = 0
    local gapN = 0
    local seen = {}
    observedDps = 0
    local lastCount = baseline
    while true do
        local t = now()
        local gap = 0
        if lastFrame ~= nil and t > lastFrame then
            gap = t - lastFrame
            margin = math.min(
                MAX_MARGIN,
                math.max(MIN_MARGIN, 1.2 * gap)
            )
            gapSum = gapSum + gap
            gapN = gapN + 1
            win.gap = math.max(win.gap, gap)
        end
        lastFrame = t
        if not gone(creep) then
            lastCount = counter()
            local hp = creep:GetHealth()
            seen[#seen + 1] = {t = t, hp = hp}
            while #seen > 1 and t - seen[2].t >= OBSERVE_WINDOW do
                table.remove(seen, 1)
            end
            local span = t - seen[1].t
            local biggest = 0
            do
                local i = 1
                while i < #seen do
                    biggest = math.max(biggest, seen[i].hp - seen[i + 1].hp)
                    i = i + 1
                end
            end
            observedDps = span >= OBSERVE_MIN and math.max(0, (seen[1].hp - hp - biggest) / span) or 0
        end
        if not bot:IsAlive() then
            return early(fail("dead"))
        end
        if gone(creep) then
            if counter() > lastCount then
                local r = early(ok())
                r.message = "hit=other " .. tostring(r.message)
                return r
            end
            return early(fail(lostReason(enemyOnIt)))
        end
        if opts.interruptIf ~= nil and opts.interruptIf() then
            return early(fail("interrupted"))
        end
        if now() - start > maxWait or expired(opts.deadline) then
            return early(fail("timeout"))
        end
        if mode == "lasthit" then
            enemyOnIt = enemyTargeting(bot, creep)
        end
        watchHeroes(bot, creep, heroes)
        watchCreeps(bot, creep, creeps)
        local away = dist(
            bot:GetLocation(),
            creep:GetLocation()
        ) - ____exports.attackReach(bot, creep)
        if away > 0 then
            enter("walk")
            held = string.format(
                "range d=%d",
                math.floor(away)
            )
            if openNow() then
                opened(t, gap, "range")
            end
            bot:Action_MoveToLocation(creep:GetLocation())
        else
            enter("wait")
            local cd = ____exports.cooldownLeft(bot)
            held = mode == "deny" and not deniable(creep) and "hp50" or string.format("cd c=%.2f", cd)
            if (mode == "lasthit" or deniable(creep)) and ____exports.cooldownLeft(bot) <= math.max(margin, COOLDOWN_QUEUE) then
                local b = believe(bot, creep, true, observedDps)
                held = string.format(
                    "wait hp=%d pred=%d mine=%d",
                    math.floor(creep:GetHealth()),
                    math.floor(b.hpAtHit),
                    math.floor(b.mine)
                )
                if due(b) then
                    opened(t, gap, "swing")
                    tHit = b.tHit
                    diag = string.format(
                        "w=%.2f hp=%d pred=%d mine=%d t=%.2f m=%.2f obs=%d idps=%d",
                        now() - start,
                        math.floor(creep:GetHealth()),
                        math.floor(b.hpAtHit),
                        math.floor(b.mine),
                        b.tHit,
                        margin,
                        math.floor(observedDps),
                        math.floor(b.dps)
                    )
                    local ew = enemyHeroWindups(bot, creep, b.relied)
                    if ew.n > 0 then
                        diag = string.format(
                            "%s ew=%d er=%d ec=%.2f oc=%.2f",
                            diag,
                            ew.n,
                            b.hpAtHit + physical(creep, ew.raw) > b.mine and 1 or 0,
                            ew.commit,
                            ownCommitTime(
                                bot,
                                creep,
                                nearby(bot)
                            )
                        )
                    end
                    local tc = towerCount(bot, creep, b.relied)
                    if tc ~= nil then
                        diag = (diag .. " ") .. tc
                    end
                    tower = towerOn(bot, creep)
                    if tower ~= nil and shotOf(bot, creep, tower) ~= nil then
                        tower = nil
                    end
                    bot:Action_AttackUnit(creep, true)
                    enter("swing")
                    break
                end
            elseif openNow() then
                opened(
                    t,
                    gap,
                    mode == "deny" and not deniable(creep) and "hp50" or "cd"
                )
            end
            if opts.hold ~= nil and adapter.hold ~= nil then
                adapter.hold(bot, opts.hold)
            end
        end
        coroutine.yield()
    end
    local swingAt = now()
    local function landBy()
        return now() - swingAt >= tHit
    end
    local ____this_137
    ____this_137 = bot
    local ____opt_136 = ____this_137.GetLastAttackTime
    local atk0 = ____opt_136 and ____opt_136(____this_137)
    local fireAt
    local landHp
    local shotAt
    local shotLands = -1
    local shotHeight = -1
    local towerOnIt = 1
    local towerHitAt
    local towerGone = false
    local hpBefore = gone(creep) and 0 or creep:GetHealth()
    local ____temp_142
    if tower ~= nil then
        local ____physical_141 = physical
        local ____creep_140 = creep
        local ____this_139
        ____this_139 = tower
        local ____opt_138 = ____this_139.GetAttackDamage
        ____temp_142 = ____physical_141(
            ____creep_140,
            ____opt_138 and ____opt_138(____this_139) or 0
        )
    else
        ____temp_142 = 0
    end
    local towerHit = ____temp_142
    local function out(r)
        local hp = gone(creep) and 0 or math.floor(creep:GetHealth())
        local shot = tower ~= nil and string.format(
            " tk=%.2f tz=%.2f tg=%d ty=%d th=%.2f",
            shotAt or -1,
            shotLands,
            towerOnIt,
            shotHeight,
            towerHitAt or -1
        ) or ""
        r.message = ((string.format(
            "%s%s end=%d dt=%.2f fa=%.2f lhp=%d fg=%.3f",
            diag,
            shot,
            hp,
            now() - swingAt,
            fireAt or -1,
            landHp or -1,
            gapN > 0 and gapSum / gapN or 0
        ) .. windowText(win)) .. heroWatchText(heroes)) .. creepWatchText(creeps)
        return r
    end
    while true do
        coroutine.yield()
        local t = now()
        if t > lastFrame then
            win.gap = math.max(win.gap, t - lastFrame)
        end
        lastFrame = t
        if fireAt == nil and atk0 ~= nil and bot:GetLastAttackTime() > atk0 then
            fireAt = now() - swingAt
        end
        if landHp == nil and landBy() then
            landHp = gone(creep) and 0 or math.floor(creep:GetHealth())
        end
        if tower ~= nil and not towerGone and gone(tower) then
            towerGone = true
        end
        if tower ~= nil and towerHitAt == nil then
            local hp = gone(creep) and 0 or creep:GetHealth()
            if shotAt ~= nil and hpBefore - hp >= 0.6 * towerHit then
                towerHitAt = t - swingAt
            end
            hpBefore = hp
        end
        if tower ~= nil and not towerGone and shotAt == nil and not gone(creep) then
            local lands = shotOf(bot, creep, tower)
            if lands ~= nil then
                shotAt = t - swingAt
                shotLands = lands
                local ____this_144
                ____this_144 = creep
                local ____opt_143 = ____this_144.GetIncomingTrackingProjectiles
                for ____, p in ipairs(____opt_143 and ____opt_143(____this_144) or ({})) do
                    if p.caster == tower then
                        shotHeight = math.floor((p.location.z or 0) - (creep:GetLocation().z or 0))
                    end
                end
            else
                local ____this_146
                ____this_146 = tower
                local ____opt_145 = ____this_146.GetAttackTarget
                towerOnIt = (____opt_145 and ____opt_145(____this_146)) == creep and 1 or 0
            end
        end
        if counter() > baseline then
            return out(ok())
        end
        if gone(creep) then
            return out(fail(landBy() and (fireAt ~= nil or (landHp or 0) > 0) and "missed" or lostReason(enemyOnIt)))
        end
        if not bot:IsAlive() then
            return out(fail("dead"))
        end
        if now() - swingAt > tHit + CONFIRM_SLACK then
            return out(fail("missed"))
        end
        if mode == "lasthit" then
            enemyOnIt = enemyTargeting(bot, creep)
        end
        if not gone(creep) then
            watchHeroes(bot, creep, heroes)
            watchCreeps(bot, creep, creeps)
        end
    end
end)
--- Last-hits an enemy lane creep (`opts.target`, or the best one within `searchRadius` that the adapter's
-- `lastHitFilter` allows). Waits in attack reach (`attackReach`) until the bot believes its hit, ordered now, lands after
-- everyone else's incoming damage and kills: `creepHP + regen * t - incoming(t) <= ownDamage`, where t is the
-- own hit time (wind-up, cooldown, projectile travel) and incoming counts attack projectiles in flight and
-- wind-ups of creeps, heroes and towers targeting the creep. The belief carries a per-creep error from the
-- bot's skill (see docs/API.md): misses are early swings (`missed`) or late ones (`taken_by_other`/`denied`).
-- Ok once the bot's last-hit count rises.
____exports.lastHit = __TS__Generator(function(bot, opts)
    if opts == nil then
        opts = {}
    end
    return __TS__DelegatedYield(strike(bot, "lasthit", opts))
end)
--- Denies an allied lane creep: as `lastHit`, but only swings while the creep is below 50% HP (Dota refuses
-- the order above it), and confirms on the bot's deny count. `lastHitFilter` does not apply; whether a core
-- should deny rather than last-hit is the body's decision. Lost to an enemy last hit: `taken_by_other`.
____exports.deny = __TS__Generator(function(bot, opts)
    if opts == nil then
        opts = {}
    end
    return __TS__DelegatedYield(strike(bot, "deny", opts))
end)
return ____exports
 end,
["verbs_step"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
local ____adapter = require("adapter")
local get = ____adapter.get
local ____lasthit = require("lasthit")
local cooldownLeft = ____lasthit.cooldownLeft
local returnTime = ____lasthit.returnTime
local stepBudget = ____lasthit.stepBudget
local ____verbs_util = require("verbs_util")
local dist = ____verbs_util.dist
local hold = ____verbs_util.hold
local now = ____verbs_util.now
local stopped = ____verbs_util.stopped
local targetLost = ____verbs_util.targetLost
local vec = ____verbs_util.vec
local function lost(t)
    return targetLost(t) or t:GetLocation() == nil
end
--- One cycle of attack, then walk until the next attack can start. Orders one attack on `target` and waits for it to fire (never
-- moves before). After it fired, once the cooldown left exceeds the time to be back in reach facing the target (`returnTime`),
-- `to(budget)` is asked once for a point (`budget`: `stepBudget`) and one move order goes toward it, capped at
-- min(budget, `maxStep`) from the bot; then the verb waits until the cooldown left is no longer than the way back and returns, so
-- the caller's next attack order fires as the cooldown ends. `to` answering nothing stands the bot still. A target gone after the
-- attack fired ends `no_target` with success; before it, with failure.
____exports.attackStep = __TS__Generator(function(bot, target, to, opts)
    local firedAt
    local from
    local function finish(reason, success, late)
        if late == nil then
            late = 0
        end
        return {
            success = success,
            reason = reason,
            fired = firedAt ~= nil,
            firedAt = firedAt,
            stepped = from ~= nil and dist(
                from,
                bot:GetLocation()
            ) or 0,
            late = late
        }
    end
    if bot.GetLastAttackTime == nil or get().attackClock == nil then
        return finish("unsupported", false)
    end
    local ordered = false
    local baseline = 0
    local orderedAt = 0
    local asked = false
    while true do
        do
            local __continue6
            repeat
                if not bot:IsAlive() then
                    return finish("dead", false)
                end
                local stop = stopped(opts)
                if stop ~= nil then
                    return finish(stop.reason, false)
                end
                if firedAt == nil then
                    if not ordered then
                        if lost(target) then
                            return finish("no_target", false)
                        end
                        bot:Action_AttackUnit(target, true)
                        baseline = bot:GetLastAttackTime()
                        orderedAt = now()
                        ordered = true
                        coroutine.yield()
                        __continue6 = true
                        break
                    end
                    local last = bot:GetLastAttackTime()
                    if last > baseline then
                        firedAt = last
                        from = bot:GetLocation()
                    elseif lost(target) then
                        return finish("no_target", false)
                    elseif now() - orderedAt >= opts.confirmFor then
                        return finish("missed", false)
                    else
                        coroutine.yield()
                        __continue6 = true
                        break
                    end
                end
                if lost(target) then
                    return finish("no_target", true)
                end
                local back = returnTime(bot, target)
                local left = cooldownLeft(bot)
                if left <= back then
                    return finish("ok", true, back - left)
                end
                if not asked then
                    asked = true
                    local budget = stepBudget(bot, target)
                    local ____temp_0
                    if budget > 0 then
                        ____temp_0 = to(budget)
                    else
                        ____temp_0 = nil
                    end
                    local point = ____temp_0
                    if point ~= nil then
                        local here = bot:GetLocation()
                        local d = dist(here, point)
                        if d > 1 then
                            local len = math.min(d, budget, opts.maxStep or math.huge)
                            bot:Action_MoveToLocation(vec(here.x + (point.x - here.x) / d * len, here.y + (point.y - here.y) / d * len, here.z))
                        end
                    end
                end
                hold(bot, opts.hold)
                coroutine.yield()
                __continue6 = true
            until true
            if not __continue6 then
                break
            end
        end
    end
end)
return ____exports
 end,
["lane"] = function(...) 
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
local ____adapter = require("adapter")
local get = ____adapter.get
local ____verbs = require("verbs")
local attackAndConfirm = ____verbs.attackAndConfirm
local holdAt = ____verbs.holdAt
local ____lasthit = require("lasthit")
local deny = ____lasthit.deny
local lastHit = ____lasthit.lastHit
local laneTargets = ____lasthit.laneTargets
local ownHitTime = ____lasthit.ownHitTime
--- Seconds past the expected attack before a pre-hit that has not fired counts as `missed`.
local PREHIT_SLACK = 0.5
local function dist(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end
local function enemyHeroNear(bot, r)
    local ____this_4
    ____this_4 = bot
    local ____opt_3 = ____this_4.GetNearbyHeroes
    for ____, h in ipairs(____opt_3 and ____opt_3(____this_4, r, true, 0) or ({})) do
        local ____opt_0 = h.IsAlive
        local ____temp_2 = ____opt_0 and ____opt_0(h)
        if ____temp_2 == nil then
            ____temp_2 = true
        end
        if ____temp_2 then
            return true
        end
    end
    return false
end
--- Posture verb for a laner: holds `spot()` (re-read every frame) and, while `lastHits()` allows, breaks off for
-- the creep `pick` chooses from laneTargets (walking in so it arrives as the creep becomes killable), swings with the
-- skill-scaled lastHit/deny verbs (a `prehit` pick with one plain attack), then walks back. Never ends ok by itself; ends on death, `deadline`,
-- `interruptIf`. Labels phases `walk` / `hold` / `lasthit` / `deny` / `prehit`.
____exports.laneFarm = __TS__Generator(function(bot, spot, opts)
    if opts == nil then
        opts = {}
    end
    local dropped
    local near = opts.near or 600
    local far = opts.far or 1200
    local leash = opts.leash or 900
    local label = opts.label or (function() return nil end)
    local function away()
        local p = spot()
        return p ~= nil and dist(
            bot:GetLocation(),
            p
        ) or 0
    end
    local target
    local scanEvery = opts.scanEvery or 0.1
    local scannedAt = -math.huge
    local function pick()
        local t = get().now()
        if t - scannedAt < scanEvery then
            return false
        end
        scannedAt = t
        if opts.pick == nil or opts.lastHits ~= nil and not opts.lastHits() then
            return false
        end
        if away() > leash then
            return false
        end
        target = opts.pick(laneTargets(bot, {within = opts.within, radius = opts.radius}))
        return target ~= nil
    end
    local function stop()
        return opts.interruptIf ~= nil and opts.interruptIf() or opts.deadline ~= nil and get().now() >= opts.deadline
    end
    local function retarget(current)
        if not opts.retarget then
            return false
        end
        local t = get().now()
        if t - scannedAt < scanEvery then
            return false
        end
        scannedAt = t
        if opts.pick == nil or opts.lastHits ~= nil and not opts.lastHits() then
            return false
        end
        local offered = laneTargets(bot, {within = opts.within, radius = opts.radius})
        local function drops()
            local ____temp_5
            if type(opts.dropLost) == "function" then
                ____temp_5 = opts.dropLost(current)
            else
                ____temp_5 = opts.dropLost == true
            end
            return ____temp_5
        end
        local still
        for ____, o in ipairs(offered) do
            if o.creep == current.creep then
                still = o
            end
        end
        if still ~= nil then
            local next = opts.pick(offered, still)
            if next == nil and drops() then
                dropped = true
                return true
            end
            if next == nil or next.creep == current.creep and next.kind == current.kind then
                return false
            end
            target = next
            return true
        end
        target = opts.pick(offered)
        if target == nil and drops() then
            dropped = true
        end
        return target ~= nil or dropped
    end
    dropped = false
    local atSpot = false
    local passAt
    while true do
        do
            local __continue27
            repeat
                local t0 = get().now()
                if passAt == t0 then
                    coroutine.yield()
                end
                passAt = get().now()
                if target == nil then
                    label(atSpot and "hold" or "walk")
                    local r = __TS__DelegatedYield(holdAt(
                        bot,
                        spot,
                        __TS__ObjectAssign(
                            {},
                            opts.hold or ({}),
                            {
                                deadline = opts.deadline,
                                interruptIf = function()
                                    if stop() then
                                        return true
                                    end
                                    local d = spot() ~= nil and away() or nil
                                    local ____atSpot_6
                                    if atSpot then
                                        ____atSpot_6 = (d or 0) > far
                                    else
                                        ____atSpot_6 = (d or math.huge) <= near
                                    end
                                    if ____atSpot_6 then
                                        return true
                                    end
                                    return pick()
                                end
                            }
                        )
                    ))
                    if r.reason ~= "interrupted" then
                        return r
                    end
                    if stop() then
                        return {success = false, reason = "interrupted"}
                    end
                    if target == nil then
                        local d = spot() ~= nil and away() or nil
                        atSpot = d ~= nil and d <= (atSpot and far or near)
                        __continue27 = true
                        break
                    end
                end
                local t = target
                target = nil
                dropped = false
                local contested = enemyHeroNear(bot, opts.contestRadius or 1000)
                label(t.kind)
                local ____t_creep_9 = t.creep
                local ____temp_10 = t.eta + 1.5
                local ____opts_deadline_11 = opts.deadline
                local ____opt_7 = opts.hold
                local o = {
                    target = ____t_creep_9,
                    maxWait = ____temp_10,
                    deadline = ____opts_deadline_11,
                    hold = ____opt_7 and ____opt_7.hold,
                    interruptIf = function() return stop() or away() > leash or retarget(t) end
                }
                local ____temp_18
                if t.kind == "prehit" then
                    local ____attackAndConfirm_17 = attackAndConfirm
                    local ____bot_15 = bot
                    local function ____temp_16()
                        return t.creep:IsAlive() and t.creep or nil
                    end
                    local ____temp_14 = t.walk + ownHitTime(bot, t.creep) + PREHIT_SLACK
                    local ____opt_12 = opts.hold
                    ____temp_18 = __TS__DelegatedYield(____attackAndConfirm_17(
                        ____bot_15,
                        ____temp_16,
                        {
                            findFor = 0,
                            confirmFor = ____temp_14,
                            aggroConfirms = false,
                            hold = ____opt_12 and ____opt_12.hold,
                            deadline = opts.deadline,
                            interruptIf = function() return stop() or away() > leash end
                        }
                    ))
                else
                    ____temp_18 = t.kind == "lasthit" and __TS__DelegatedYield(lastHit(bot, o)) or __TS__DelegatedYield(deny(bot, o))
                end
                local res = ____temp_18
                if t.kind == "prehit" then
                    bot:Action_MoveToLocation(bot:GetLocation())
                end
                if res.reason == "interrupted" and (target ~= nil or dropped) then
                    res.message = ((res.message or "") .. " sw=") .. tostring(target ~= nil and 1 or 0)
                end
                if opts.onAttempt ~= nil then
                    opts.onAttempt(t, res, contested)
                end
                if res.reason == "dead" then
                    return res
                end
                __continue27 = true
            until true
            if not __continue27 then
                break
            end
        end
    end
end)
return ____exports
 end,
["verbs_all"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
do
    local ____export = require("verbs")
    for ____exportKey, ____exportValue in pairs(____export) do
        if ____exportKey ~= "default" then
            ____exports[____exportKey] = ____exportValue
        end
    end
end
do
    local ____export = require("verbs_cast")
    for ____exportKey, ____exportValue in pairs(____export) do
        if ____exportKey ~= "default" then
            ____exports[____exportKey] = ____exportValue
        end
    end
end
do
    local ____export = require("verbs_step")
    for ____exportKey, ____exportValue in pairs(____export) do
        if ____exportKey ~= "default" then
            ____exports[____exportKey] = ____exportValue
        end
    end
end
do
    local ____export = require("lasthit")
    for ____exportKey, ____exportValue in pairs(____export) do
        if ____exportKey ~= "default" then
            ____exports[____exportKey] = ____exportValue
        end
    end
end
do
    local ____export = require("lane")
    for ____exportKey, ____exportValue in pairs(____export) do
        if ____exportKey ~= "default" then
            ____exports[____exportKey] = ____exportValue
        end
    end
end
return ____exports
 end,
["ctx"] = function(...) 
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
-- End of Lua Library inline imports
local ____exports = {}
local ____adapter = require("adapter")
local get = ____adapter.get
local ____abort = require("abort")
local abort = ____abort.abort
local must = ____abort.must
local Skill = require("skill")
local Verbs = require("verbs_all")
function ____exports.makeCtx(bot, c)
    local function now()
        return get().now()
    end
    return {
        bot = bot,
        now = now,
        elapsed = function() return now() - c.startedAt end,
        label = c.label,
        urgent = c.urgent,
        ok = function() return {success = true, reason = "ok"} end,
        fail = function(reason, message) return {success = false, reason = reason, message = message} end,
        abort = abort,
        must = must,
        skill = function() return Skill.of(bot) end,
        react = function() return Skill.react(bot) end,
        jitter = function(secs) return Skill.jitter(bot, secs) end,
        walkTo = function(loc, opts) return Verbs.walkTo(bot, loc, opts) end,
        walkPath = function(points, opts) return Verbs.walkPath(bot, points, opts) end,
        holdAt = function(point, opts) return Verbs.holdAt(bot, point, opts) end,
        wait = function(secs, opts) return Verbs.wait(bot, secs, opts) end,
        waitUntil = function(t, opts) return Verbs.waitUntil(bot, t, opts) end,
        retreatTo = function(opts) return Verbs.retreatTo(bot, opts) end,
        lastHit = function(opts) return Verbs.lastHit(bot, opts) end,
        laneFarm = function(spot, opts) return Verbs.laneFarm(
            bot,
            spot,
            __TS__ObjectAssign({label = c.label}, opts)
        ) end,
        deny = function(opts) return Verbs.deny(bot, opts) end,
        attackAndConfirm = function(pick, opts) return Verbs.attackAndConfirm(bot, pick, opts) end,
        attackStep = function(target, to, opts) return Verbs.attackStep(bot, target, to, opts) end,
        cast = function(ability, opts) return Verbs.cast(bot, ability, opts) end,
        useItem = function(name, opts) return Verbs.useItem(bot, name, opts) end,
        pickUpRune = function(rune, opts) return Verbs.pickUpRune(bot, rune, opts) end
    }
end
return ____exports
 end,
["support"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
--- True iff the VM exposes a usable `coroutine` library (generators compile to coroutines).
function ____exports.Supported()
    local co = rawget(_G, "coroutine")
    if type(co) ~= "table" then
        return false
    end
    local t = co
    return type(t.create) == "function" and type(t.resume) == "function" and type(t.status) == "function" and type(t.yield) == "function"
end
return ____exports
 end,
["runner"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local finish, running, last
local ____abort = require("abort")
local aborted = ____abort.aborted
local ____adapter = require("adapter")
local getAdapter = ____adapter.get
local ____ctx = require("ctx")
local makeCtx = ____ctx.makeCtx
local ____support = require("support")
local Supported = ____support.Supported
function finish(bot, t, result)
    if t.ended then
        return
    end
    t.ended = true
    local id = bot:GetPlayerID()
    if running[id] == t then
        running[id] = nil
    end
    last[id] = {name = t.name, result = result}
    local a = getAdapter()
    if a ~= nil then
        a.release(bot, t.source, t.host)
    end
    local onEnd = t.onEnd
    if onEnd == nil then
        return
    end
    local ok, err = pcall(function() return onEnd(result, {label = t.label, steps = t.steps}) end)
    if not ok and a ~= nil then
        a.log(
            "tasks",
            (("task " .. t.name) .. " onEnd error: ") .. tostring(err)
        )
    end
end
function ____exports.Cancel(bot, reason, message)
    local t = running[bot:GetPlayerID()]
    if t == nil then
        return
    end
    finish(bot, t, {success = false, reason = reason, message = message})
end
--- Seconds a task may wait for its first `Step`, whatever the active mode, before it is cancelled.
____exports.START_GRACE = 1
local DEFAULT_TIER = "LANE_PLAN"
local DEFAULT_FLOOR = 0.6
local DEFAULT_STALL_AFTER = 2
local MAX_REPLACE = 8
running = {}
last = {}
local loggedRefusals = {}
local function refuse(why)
    local a = getAdapter()
    if a ~= nil and loggedRefusals[why] == nil then
        loggedRefusals[why] = true
        a.log("tasks", "task refused: " .. why)
    end
    return false
end
local function claim(a, bot, t)
    local now = a.now()
    if t.claimedAt == now and t.claimedUrgent == t.urgent then
        return
    end
    t.claimedAt = now
    t.claimedUrgent = t.urgent
    a.claim(bot, {
        source = t.source,
        mode = t.host,
        tier = t.tier,
        floor = t.floor,
        urgent = t.urgent
    })
end
local function guarded(bot, t)
    if t.guard == nil then
        return false
    end
    local message = t.guard()
    if message == nil then
        return false
    end
    finish(bot, t, {success = false, reason = "interrupted", message = message})
    return true
end
function ____exports.task(bot, opts, body)
    local a = getAdapter()
    if a == nil then
        return refuse("no_adapter")
    end
    if not a.enabled() then
        return refuse("disabled")
    end
    if not Supported() then
        return refuse("unsupported")
    end
    do
        local i = 0
        while i < MAX_REPLACE and running[bot:GetPlayerID()] ~= nil do
            ____exports.Cancel(bot, "cancelled", "replaced")
            i = i + 1
        end
    end
    if running[bot:GetPlayerID()] ~= nil then
        return refuse("onEnd restarts endlessly")
    end
    local now = a.now()
    local t = {
        name = opts.name,
        host = opts.host,
        tier = opts.tier or DEFAULT_TIER,
        floor = opts.floor or DEFAULT_FLOOR,
        source = "task:" .. opts.name,
        startedAt = now,
        steps = 0,
        body = body,
        onEnd = opts.onEnd,
        guard = opts.guard,
        stallAfter = opts.stallAfter or DEFAULT_STALL_AFTER,
        preemptAfter = opts.preemptAfter or 0,
        lastStepAt = now,
        urgent = false,
        ended = false
    }
    t.ctx = makeCtx(
        bot,
        {
            startedAt = now,
            label = function(label)
                t.label = label
            end,
            urgent = function(on)
                t.urgent = on
            end
        }
    )
    running[bot:GetPlayerID()] = t
    return true
end
function ____exports.Step(bot, host)
    local a = getAdapter()
    local t = running[bot:GetPlayerID()]
    if a == nil or t == nil or t.host ~= host or not a.enabled() then
        return false
    end
    if guarded(bot, t) then
        return false
    end
    claim(a, bot, t)
    local ok, res = pcall(function()
        if t.gen == nil then
            t.gen = t.body(t.ctx)
        end
        return t.gen:next()
    end)
    t.steps = t.steps + 1
    t.lastStepAt = a.now()
    if not ok then
        local thrown = aborted(res)
        if thrown ~= nil then
            finish(bot, t, thrown)
            return true
        end
        local message = tostring(res)
        a.log("tasks", (("task " .. t.name) .. " error: ") .. message)
        finish(bot, t, {success = false, reason = "error", message = message})
    elseif res.done then
        finish(bot, t, res.value or ({success = true, reason = "ok"}))
    end
    return true
end
--- Every frame from the host's global tick. Re-posts the claim while the task is live, so the host can win
-- the mode before the first `Step`; the grace and stall limits keep an unstepped task from pinning it.
function ____exports.Tick(bot)
    local a = getAdapter()
    local t = running[bot:GetPlayerID()]
    if t == nil then
        return
    end
    if a == nil or not a.enabled() then
        ____exports.Cancel(bot, "cancelled", "disabled")
        return
    end
    if not bot:IsAlive() then
        ____exports.Cancel(bot, "dead")
        return
    end
    if guarded(bot, t) then
        return
    end
    local now = a.now()
    if t.steps == 0 then
        if now - t.startedAt > ____exports.START_GRACE then
            ____exports.Cancel(bot, "preempted", "never_started")
            return
        end
    else
        local mode = bot:GetActiveMode()
        if mode == t.host then
            t.awaySince = nil
        else
            if t.awaySince == nil then
                t.awaySince = now
            end
            if now - t.awaySince >= t.preemptAfter then
                ____exports.Cancel(
                    bot,
                    "preempted",
                    "mode=" .. tostring(mode)
                )
                return
            end
        end
        if now - t.lastStepAt > t.stallAfter then
            ____exports.Cancel(bot, "preempted", "stalled")
            return
        end
    end
    claim(a, bot, t)
end
--- Sets or clears urgency on the current task's claims from the next one posted; callable from a body.
function ____exports.Urgent(bot, on)
    local t = running[bot:GetPlayerID()]
    if t ~= nil then
        t.urgent = on
    end
end
--- Sets a free-form label on the current task, shown by `Current`/`Describe` and passed to `onEnd`.
function ____exports.Label(bot, label)
    local t = running[bot:GetPlayerID()]
    if t ~= nil then
        t.label = label
    end
end
function ____exports.Current(bot)
    local t = running[bot:GetPlayerID()]
    if t == nil then
        return nil
    end
    local name = t.name
    local host = t.host
    local startedAt = t.startedAt
    local steps = t.steps
    local label = t.label
    local preemptAfter = t.preemptAfter
    return {
        name = name,
        host = host,
        startedAt = startedAt,
        steps = steps,
        label = label,
        preemptAfter = preemptAfter
    }
end
function ____exports.Last(bot)
    return last[bot:GetPlayerID()]
end
function ____exports.Describe(bot)
    local t = running[bot:GetPlayerID()]
    if t ~= nil then
        return ((t.name .. (t.label ~= nil and ":" .. t.label or "")) .. " step=") .. tostring(t.steps)
    end
    local l = last[bot:GetPlayerID()]
    if l ~= nil then
        return (("- last=" .. l.name) .. " ") .. (l.result.success and "ok" or l.result.reason)
    end
    return "-"
end
return ____exports
 end,
["states"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArrayFind(self, predicate, thisArg)
    for i = 1, #self do
        local elem = self[i]
        if predicate(thisArg, elem, i - 1, self) then
            return elem
        end
    end
    return nil
end
-- End of Lua Library inline imports
local ____exports = {}
local taskName, ours, cancelOurs
local ____adapter = require("adapter")
local getAdapter = ____adapter.get
local Tasks = require("runner")
function taskName(spec)
    return "state:" .. spec.name
end
function ours(bot, s)
    local t = Tasks.Current(bot)
    return t ~= nil and s.current ~= nil and t.name == taskName(s.current)
end
function cancelOurs(bot, s, message)
    if not ours(bot, s) then
        return
    end
    s.cancelling = true
    Tasks.Cancel(bot, "cancelled", message)
    s.cancelling = false
end
local config = {
    interval = 0.25,
    sticky = 0.1,
    minDwell = 3,
    jobBreak = 0.9,
    cooldown = 5,
    restart = 1
}
function ____exports.configure(c)
    for k, v in pairs(c) do
        config[k] = v
    end
end
local bots = {}
local function ownedFn()
    return false
end
--- Which states the engine runs for which bot; read at every selection, so it may change during the game.
function ____exports.SetOwned(fn)
    ownedFn = fn
end
local function emit(name, fields)
    local a = getAdapter()
    if a == nil then
        return
    end
    if a.event ~= nil then
        a.event(name, fields)
        return
    end
    local parts = {"ev=" .. name}
    for ____, ____value in ipairs(fields) do
        local k = ____value[1]
        local v = ____value[2]
        if v ~= nil then
            parts[#parts + 1] = (k .. "=") .. tostring(v)
        end
    end
    a.log(
        "states",
        table.concat(parts, " ")
    )
end
--- Registers (or replaces) a bot's states. The current state is kept if a spec of that name remains.
function ____exports.define(bot, specs)
    local id = bot:GetPlayerID()
    local s = bots[id]
    if s == nil then
        bots[id] = {
            specs = specs,
            since = 0,
            owned = false,
            forceSelect = true,
            cooldownUntil = {},
            jobEnded = false,
            cancelling = false,
            starts = 0
        }
        return
    end
    s.specs = specs
    if s.current ~= nil then
        local name = s.current.name
        s.current = __TS__ArrayFind(
            specs,
            function(____, sp) return sp.name == name end
        )
    end
end
function ____exports.Forget(bot)
    local s = bots[bot:GetPlayerID()]
    if s == nil then
        return
    end
    cancelOurs(bot, s, "forgotten")
    bots[bot:GetPlayerID()] = nil
end
local function scoreOf(bot, spec)
    local ok, v = pcall(function() return spec.score(bot) end)
    if not ok then
        local ____opt_0 = getAdapter()
        if ____opt_0 ~= nil then
            ____opt_0.log(
                "states",
                (("score " .. spec.name) .. " error: ") .. tostring(v)
            )
        end
        return nil
    end
    return v
end
local function jobActive(s)
    return s.current ~= nil and s.current.kind == "job" and s.owned and not s.jobEnded
end
local function change(bot, s, next, score, why, now)
    local prev = s.current
    cancelOurs(bot, s, "state:" .. (next and next.name or "none"))
    s.current = next
    s.since = now
    s.score = score
    s.owned = next ~= nil and ownedFn(bot, next.name)
    s.jobEnded = false
    s.lastEnd = nil
    emit(
        "state",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"from", prev and prev.name or "none"},
            {"to", next and next.name or "none"},
            {"score", score},
            {"owned", s.owned},
            {"why", why}
        }
    )
end
local function select(bot, s, now)
    s.lastSelect = now
    s.forceSelect = false
    local cur = s.current
    local best
    local bestRaw
    local bestEff = -math.huge
    local curRaw
    for ____, spec in ipairs(s.specs) do
        do
            local __continue28
            repeat
                if (s.cooldownUntil[spec.name] or -math.huge) > now then
                    __continue28 = true
                    break
                end
                if spec == cur and s.jobEnded then
                    __continue28 = true
                    break
                end
                local raw = scoreOf(bot, spec)
                if raw == nil then
                    __continue28 = true
                    break
                end
                if spec == cur then
                    curRaw = raw
                end
                local eff = spec == cur and raw + config.sticky or raw
                if eff > bestEff then
                    bestEff = eff
                    best = spec
                    bestRaw = raw
                end
                __continue28 = true
            until true
            if not __continue28 then
                break
            end
        end
    end
    if cur ~= nil and best ~= cur then
        if jobActive(s) then
            if curRaw == nil and not ours(bot, s) then
                change(
                    bot,
                    s,
                    best,
                    bestRaw,
                    "n/a",
                    now
                )
                return
            end
            if best == nil or bestRaw < config.jobBreak then
                return
            end
            change(
                bot,
                s,
                best,
                bestRaw,
                "break",
                now
            )
            return
        end
        local dwelling = cur.kind == "posture" and curRaw ~= nil and now - s.since < config.minDwell
        if dwelling and best ~= nil and best.kind == "posture" then
            return
        end
        local why = s.jobEnded and "ended" or (curRaw == nil and "n/a" or "best")
        change(
            bot,
            s,
            best,
            bestRaw,
            why,
            now
        )
        return
    end
    if cur == nil then
        if best ~= nil then
            change(
                bot,
                s,
                best,
                bestRaw,
                "start",
                now
            )
        end
        return
    end
    s.score = curRaw
    local owned = ownedFn(bot, cur.name)
    if owned ~= s.owned then
        if not owned then
            cancelOurs(bot, s, "disowned")
        end
        s.owned = owned
        emit(
            "state",
            {
                {
                    "pid",
                    bot:GetPlayerID()
                },
                {"from", cur.name},
                {"to", cur.name},
                {"score", curRaw},
                {"owned", owned},
                {"why", owned and "own" or "disown"}
            }
        )
    end
end
local function ended(bot, s, spec, r, info)
    emit(
        "state_task",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"state", spec.name},
            {"result", r.success and "ok" or "fail"},
            {"reason", r.reason},
            {"msg", r.message},
            {"label", info.label},
            {"steps", info.steps}
        }
    )
    if s.cancelling or s.current ~= spec then
        return
    end
    local now = getAdapter().now()
    s.lastEnd = {at = now, reason = r.reason}
    if spec.kind == "job" and r.reason ~= "preempted" and r.reason ~= "dead" then
        s.jobEnded = true
        s.forceSelect = true
        if not r.success then
            s.cooldownUntil[spec.name] = now + config.cooldown
        end
    end
end
local function maybeStart(bot, s, now)
    local spec = s.current
    if spec == nil or not s.owned or s.jobEnded or not bot:IsAlive() then
        return
    end
    if Tasks.Current(bot) ~= nil then
        return
    end
    local last = s.lastEnd
    if last ~= nil then
        local waited = now - last.at >= config.restart
        local inHost = bot:GetActiveMode() == spec.host
        local quickOk = last.reason == "preempted" or last.reason == "dead"
        local canPull = (spec.floor or 0) > 0
        if not (inHost and (quickOk or waited) or waited and canPull) then
            return
        end
    end
    local started = Tasks.task(
        bot,
        {
            name = taskName(spec),
            host = spec.host,
            tier = spec.tier,
            floor = spec.floor or 0,
            preemptAfter = spec.preemptAfter or (spec.kind == "posture" and 3 or 0),
            stallAfter = spec.stallAfter or math.huge,
            guard = spec.guard,
            onEnd = function(r, info)
                ended(
                    bot,
                    s,
                    spec,
                    r,
                    info
                )
                local ____opt_8 = spec.onEnd
                if ____opt_8 ~= nil then
                    ____opt_8(r, info)
                end
            end
        },
        spec.body
    )
    if not started then
        return
    end
    s.starts = s.starts + 1
    emit(
        "state_start",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"state", spec.name},
            {"n", s.starts},
            {"gap", last ~= nil and now - last.at or nil},
            {"after", last and last.reason}
        }
    )
end
--- Every frame from the host's global tick, before the runner's Tick. Selects at `interval`, starts and restarts.
function ____exports.Tick(bot)
    local a = getAdapter()
    local s = bots[bot:GetPlayerID()]
    if a == nil or s == nil or not a.enabled() then
        return
    end
    local now = a.now()
    if s.forceSelect or s.lastSelect == nil or now - s.lastSelect >= config.interval then
        select(bot, s, now)
    end
    maybeStart(bot, s, now)
end
--- From the host mode's Think(): steps the current owned state's task when it runs on `host`; false otherwise.
function ____exports.Step(bot, host)
    local s = bots[bot:GetPlayerID()]
    if s == nil or s.current == nil or not s.owned or s.current.host ~= host or not ours(bot, s) then
        return false
    end
    return Tasks.Step(bot, host)
end
function ____exports.Current(bot)
    local s = bots[bot:GetPlayerID()]
    if s == nil or s.current == nil then
        return nil
    end
    local c = s.current
    return {
        name = c.name,
        kind = c.kind,
        host = c.host,
        since = s.since,
        score = s.score,
        owned = s.owned,
        running = ours(bot, s),
        starts = s.starts
    }
end
return ____exports
 end,
["combinators"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
-- End of Lua Library inline imports
local ____exports = {}
local ____adapter = require("adapter")
local get = ____adapter.get
local function settle(value)
    return value or ({success = true, reason = "ok"})
end
--- Steps `g` once per frame. Before each step `check()` may return a message, which ends the combinator with
-- `interrupted` carrying it; `g` is then abandoned (its `finally` blocks do not run).
____exports.watch = __TS__Generator(function(g, check)
    while true do
        local message = check()
        if message ~= nil then
            return {success = false, reason = "interrupted", message = message}
        end
        local s = g:next()
        if s.done then
            return settle(s.value)
        end
        coroutine.yield()
    end
end)
--- Ends with `timeout` once `secs` have passed since its first step, unless `g` finished first.
____exports.withTimeout = __TS__Generator(function(g, secs)
    local now = get().now
    local start = now()
    while true do
        if now() - start >= secs then
            return {success = false, reason = "timeout"}
        end
        local s = g:next()
        if s.done then
            return settle(s.value)
        end
        coroutine.yield()
    end
end)
--- Runs `factory()` up to `times` times, starting a fresh attempt the frame after a failed one, while
-- `shouldRetry(result)` allows (default: any failure). Returns the last attempt's result.
____exports.retry = __TS__Generator(function(times, factory, shouldRetry)
    local r = {success = false, reason = "error", message = "retry: times < 1"}
    do
        local attempt = 1
        while attempt <= times do
            r = settle(__TS__DelegatedYield(factory(attempt)))
            if r.success then
                return r
            end
            if shouldRetry ~= nil and not shouldRetry(r) then
                return r
            end
            if attempt < times then
                coroutine.yield()
            end
            attempt = attempt + 1
        end
    end
    return r
end)
--- Steps every branch once per frame, in order, and returns the first to finish; the rest are abandoned.
-- Branches stepped after an acting one in the same frame override its orders, so let one branch act and make
-- the others watchers (`waitUntil`, conditions).
____exports.race = __TS__Generator(function(...)
    local branches = {...}
    if #branches == 0 then
        return {success = false, reason = "error", message = "race: no branches", winner = 0}
    end
    while true do
        do
            local i = 0
            while i < #branches do
                local s = branches[i + 1]:next()
                if s.done then
                    local r = settle(s.value)
                    return {success = r.success, reason = r.reason, message = r.message, winner = i + 1}
                end
                i = i + 1
            end
        end
        coroutine.yield()
    end
end)
--- Never acts; finishes `ok` on the first frame `cond()` holds (without yielding if it already does).
____exports["until"] = __TS__Generator(function(cond)
    while not cond() do
        coroutine.yield()
    end
    return {success = true, reason = "ok"}
end)
return ____exports
 end,
["simple_host"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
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
local run
local ____adapter = require("adapter")
local init = ____adapter.init
local Runner = require("runner")
function run(gen)
    while true do
        local r = gen:next()
        if r.done == true then
            return r.value
        end
        coroutine.yield()
    end
end
local claims = {}
local tickedAt = {}
local opts = {}
local switchedOn = true
local function global(name)
    return rawget(_G, name)
end
local function now()
    return opts.now ~= nil and opts.now() or global("DotaTime")()
end
local function enabled()
    return switchedOn and (opts.enabled == nil or opts.enabled())
end
____exports.adapter = {
    claim = function(bot, c)
        local id = bot:GetPlayerID()
        local ____claims_id_1 = claims[id]
        if ____claims_id_1 == nil then
            local ____temp_0 = {}
            claims[id] = ____temp_0
            ____claims_id_1 = ____temp_0
        end
        local byMode = ____claims_id_1
        local ____byMode_c_mode_3 = byMode[c.mode]
        if ____byMode_c_mode_3 == nil then
            local ____temp_2 = {}
            byMode[c.mode] = ____temp_2
            ____byMode_c_mode_3 = ____temp_2
        end
        local bySource = ____byMode_c_mode_3
        bySource[c.source] = {
            floor = c.floor,
            urgent = c.urgent == true,
            at = now()
        }
    end,
    release = function(bot, source, mode)
        local ____opt_4 = claims[bot:GetPlayerID()]
        local bySource = ____opt_4 and ____opt_4[mode]
        if bySource ~= nil then
            bySource[source] = nil
        end
    end,
    now = function() return now() end,
    log = function(tag, msg)
        if opts.debug == true then
            print((("[" .. tag) .. "] ") .. msg)
        end
    end,
    enabled = function() return enabled() end
}
--- Installs the host as the runner's adapter. Returns false (and installs nothing) without a clock. Points verbs
-- build themselves are made with `opts.vector`, else the script's `Vector`, as Dota's move orders require.
function ____exports.install(o)
    if o == nil then
        o = {}
    end
    if o.now == nil and type(global("DotaTime")) ~= "function" then
        print("[tasks] SimpleHost.install: no DotaTime; pass opts.now")
        return false
    end
    opts = o
    local V = global("Vector")
    ____exports.adapter.vector = o.vector or (V ~= nil and (function(x, y, z) return V(x, y, z) end) or nil)
    init(____exports.adapter)
    return true
end
--- Kill switch. Off: the next `desire` call cancels the running task (`cancelled`/`disabled`).
function ____exports.SetEnabled(on)
    switchedOn = on
end
--- The strongest live claim on `mode` for this bot: highest floor, urgent if any live claim is.
function ____exports.ClaimOf(bot, mode)
    local ____opt_6 = claims[bot:GetPlayerID()]
    local bySource = ____opt_6 and ____opt_6[mode]
    if bySource == nil or not enabled() then
        return nil
    end
    local t = now()
    local ttl = opts.claimTTL or 1
    local best
    for ____, c in pairs(bySource) do
        do
            local __continue18
            repeat
                if c == nil or t - c.at > ttl then
                    __continue18 = true
                    break
                end
                if best == nil then
                    best = {floor = c.floor, urgent = c.urgent}
                else
                    best.floor = math.max(best.floor, c.floor)
                    best.urgent = best.urgent or c.urgent
                end
                __continue18 = true
            until true
            if not __continue18 then
                break
            end
        end
    end
    return best
end
--- Call from mode `mode`'s `GetDesire` with the desire it would return without tasks (nil falls through to
-- Valve's). Ticks the runner once per bot per frame, then returns `max(base, floor)` while a task holds a
-- live claim on `mode`, else `base`. Urgency is not used: this host has no hysteresis to suppress.
function ____exports.desire(bot, mode, base)
    local id = bot:GetPlayerID()
    local t = now()
    if tickedAt[id] ~= t then
        tickedAt[id] = t
        Runner.Tick(bot)
    end
    local c = ____exports.ClaimOf(bot, mode)
    if c == nil then
        return base
    end
    return base == nil and c.floor or math.max(base, c.floor)
end
--- Call from mode `mode`'s `Think`; steps this bot's task if it is hosted on `mode`. True if one ran.
function ____exports.think(bot, mode)
    return Runner.Step(bot, mode)
end
--- Call from mode `mode`'s `OnEnd`. A started task hosted on `mode` ends `preempted`, as the runner's `Tick`
-- would on the next frame; one with `preemptAfter` set is left to `Tick`, and an unstarted one to the grace.
function ____exports.onEnd(bot, mode)
    local t = Runner.Current(bot)
    if t == nil or t.host ~= mode or t.steps == 0 or t.preemptAfter > 0 then
        return
    end
    Runner.Cancel(bot, "preempted", "mode_end")
end
--- Layers task hosting on a mode file's functions:
--   local M = tasks.SimpleHost.wrapMode(BOT_MODE_FARM, { GetDesire = GetDesire, Think = Think, OnEnd = OnEnd })
--   GetDesire, Think, OnStart, OnEnd = M.GetDesire, M.Think, M.OnStart, M.OnEnd
-- `Think` runs the task, else the original. Defining `Think` replaces Valve's built-in one for the mode, so a
-- file with no `Think` of its own should not let `GetDesire` fall through (nil) to Valve's desire.
function ____exports.wrapMode(mode, original, getBot)
    if original == nil then
        original = {}
    end
    local function bot()
        return (getBot or global("GetBot"))()
    end
    return {
        GetDesire = function()
            local ____exports_desire_11 = ____exports.desire
            local ____bot_result_9 = bot()
            local ____mode_10 = mode
            local ____temp_8
            if original.GetDesire ~= nil then
                ____temp_8 = original.GetDesire()
            else
                ____temp_8 = nil
            end
            return ____exports_desire_11(____bot_result_9, ____mode_10, ____temp_8)
        end,
        Think = function()
            if not ____exports.think(
                bot(),
                mode
            ) and original.Think ~= nil then
                original.Think()
            end
        end,
        OnStart = function()
            if original.OnStart ~= nil then
                original.OnStart()
            end
        end,
        OnEnd = function()
            ____exports.onEnd(
                bot(),
                mode
            )
            if original.OnEnd ~= nil then
                original.OnEnd()
            end
        end
    }
end
--- A task body written as a plain function, for Lua callers (who cannot write generators). Inside `fn`,
-- `coroutine.yield()` ends this frame's slice and `run(verb)` runs a verb to completion, one slice per frame,
-- returning its `Result`; `run(ctx.must(verb))` ends the task on failure. Returning nothing counts as ok.
function ____exports.body(fn)
    return __TS__Generator(function(ctx)
        return fn(run, ctx)
    end)
end
return ____exports
 end,
["index"] = function(...) 
--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local Tasks = require("runner")
local States = require("states")
do
    local ____support = require("support")
    local Supported = ____support.Supported
    ____exports.Supported = Supported
end
do
    local ____adapter = require("adapter")
    local init = ____adapter.init
    ____exports.init = init
end
____exports.Tasks = Tasks
____exports.States = States
do
    local ____export = require("types")
    for ____exportKey, ____exportValue in pairs(____export) do
        if ____exportKey ~= "default" then
            ____exports[____exportKey] = ____exportValue
        end
    end
end
____exports.Verbs = require("verbs_all")
____exports.Flow = require("combinators")
____exports.Skill = require("skill")
do
    local ____abort = require("abort")
    local abort = ____abort.abort
    local must = ____abort.must
    ____exports.abort = abort
    ____exports.must = must
end
____exports.SimpleHost = require("simple_host")
return ____exports
 end,
}
return require("index", ...)
