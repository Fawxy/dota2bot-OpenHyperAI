-- lastHit `stand`: the walk ends at the spot the caller names, within reach and only while the walk fits before the swing.
local T = dofile("test/helpers.lua")
local Sim = dofile("test/sim.lua")
local tasks = dofile("../bots/FunLib/engine/tasks.lua")
local V = tasks.Verbs

local DT = 1 / 30

local function run(sim, g)
    for _ = 1, 3000 do
        local r = g:next()
        if r.done then return r.value end
        sim:step(DT)
    end
    error("generator did not finish", 0)
end

local function world()
    local sim = Sim.new()
    sim:adapter(tasks, { random = Sim.lcg(7), attackClock = function() return sim.t end })
    return sim
end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Reach is 150 + 24 + 16 = 190. The creep at (200, 0) loses `drain` hp a second from `hp`, due once it is under our 45.
local function scene(o)
    local sim = world()
    local bot = sim:addBot{ x = o.x or 0, y = 0, range = 150, hull = 24, damage = 45, attackPoint = 0.5, speed = 100 }
    local creep = sim:addCreep{ x = 200, y = 0, hp = o.hp, team = 3, passive = true, hull = 16, drain = o.drain }
    return sim, bot, creep
end

local function moves(bot)
    local out = {}
    for _, a in ipairs(bot.actions) do if a.kind == "move" then out[#out + 1] = a end end
    return out
end

local SPOT = { x = 110, y = 80 }

-- The walk ends at the spot: the first order is to it, the hero is on it when the swing comes, and it never heads for the creep.
do
    local sim, bot, creep = scene{ hp = 100, drain = 25 }
    local r = run(sim, V.lastHit(bot, { target = creep, maxWait = 5, stand = { tolerance = 30, at = function() return SPOT end } }))
    T.eq("walk to the spot: ok", r.reason, "ok")
    local m = moves(bot)
    T.check("walk to the spot: the first order is the spot, not the creep", #m > 0 and dist(m[1].loc, SPOT) < 1 and dist(m[1].loc, { x = 200, y = 0 }) > 50)
    local swing
    for _, a in ipairs(bot.actions) do if a.kind == "attack" then swing = a; break end end
    T.check("walk to the spot: on it when the swing is ordered", swing ~= nil and dist(bot.swingFrom or bot.loc, SPOT) <= 30, tostring(bot.loc.x) .. "," .. tostring(bot.loc.y))
    T.check("walk to the spot: reported with its distance", (r.message or ""):match(" st=%d+ sd=%d+ sk=%d+") ~= nil, r.message)
end

-- A spot beyond the reach is ignored: the walk is today's, to the creep.
do
    local sim, bot, creep = scene{ hp = 100, drain = 25 }
    local r = run(sim, V.lastHit(bot, { target = creep, maxWait = 5, stand = { tolerance = 30, at = function() return { x = 200, y = 260 } end } }))
    local m = moves(bot)
    T.check("spot out of reach: walks to the creep", #m > 0 and dist(m[1].loc, { x = 200, y = 0 }) < 1)
    T.check("spot out of reach: no stand report", not (r.message or ""):find(" st=", 1, true), r.message)
end

-- In reach and the creep due in 0.5 s, the spot 180 away (1.8 s): the hero stays and swings.
do
    local sim, bot, creep = scene{ x = 100, hp = 60, drain = 30 }
    local r = run(sim, V.lastHit(bot, { target = creep, maxWait = 5, stand = { tolerance = 30, at = function() return { x = 200, y = 150 } end } }))
    T.eq("walk does not fit: ok", r.reason, "ok")
    T.eq("walk does not fit: no move order", #moves(bot), 0)
    T.check("walk does not fit: the skips are reported", (r.message or ""):match("sk=[1-9]") ~= nil, r.message)
end

-- In reach and the creep due in about 2.7 s: the hero walks to the spot (1.8 s) first, once, and never moves after the swing is ordered.
do
    local sim, bot, creep = scene{ x = 100, hp = 100, drain = 20 }
    local r = run(sim, V.lastHit(bot, { target = creep, maxWait = 6, stand = { tolerance = 30, at = function() return { x = 200, y = 150 } end } }))
    T.eq("walk fits: ok", r.reason, "ok")
    local m = moves(bot)
    T.check("walk fits: moves to the spot", #m >= 1 and dist(m[1].loc, { x = 200, y = 150 }) < 1)
    local last = bot.actions[#bot.actions]
    T.eq("walk fits: nothing is ordered after the swing", last.kind, "attack")
end

-- A hero still in its own wind-up is not moved (an order would cancel the swing).
do
    local sim, bot, creep = scene{ x = 100, hp = 100, drain = 20 }
    bot.lastAttackTime = -0.2
    local g = V.lastHit(bot, { target = creep, maxWait = 6, stand = { tolerance = 30, at = function() return { x = 200, y = 150 } end } })
    g:next()
    T.eq("in its own wind-up: no move order yet", #moves(bot), 0)
end

-- The tolerance is the caller's: a hero 180 from the spot, with time to walk it, stays put when the caller allows 200 and walks when it allows 30.
do
    local function moved(tol)
        local sim, bot, creep = scene{ x = 100, hp = 100, drain = 20 }
        run(sim, V.lastHit(bot, { target = creep, maxWait = 6, stand = { tolerance = tol, at = function() return { x = 200, y = 150 } end } }))
        return #moves(bot)
    end
    T.eq("tolerance 200: no move order", moved(200), 0)
    T.check("tolerance 30: walks to the spot", moved(30) >= 1)
end

-- No option, or one that answers nothing: the same orders at the same times, and no stand report.
do
    local function trace(opts)
        local sim, bot, creep = scene{ hp = 100, drain = 25 }
        opts.target = creep
        opts.maxWait = 5
        local r = run(sim, V.lastHit(bot, opts))
        local s = {}
        for _, a in ipairs(bot.actions) do s[#s + 1] = string.format("%s@%.3f:%s", a.kind, a.t, a.loc and (math.floor(a.loc.x) .. "," .. math.floor(a.loc.y)) or "") end
        return table.concat(s, ";"), r
    end
    local a, ra = trace({})
    local b = trace({ stand = { tolerance = 30, at = function() return nil end } })
    T.eq("no spot: the same orders as no option", b, a)
    T.check("no option: no stand report", not (ra.message or ""):find(" st=", 1, true), ra.message)
end

print("standat [" .. T.runtime() .. "]")
T.finish()
