-- attackStep: one cycle of attack, then walk until the next attack can start. The bot's cooldown and the walk back are read
-- from the sim's own state (the swing start plus the seconds per attack; the geometry), never from the engine's facts.
local T = dofile("test/helpers.lua")
local Sim = dofile("test/sim.lua")
local tasks = dofile("../bots/FunLib/engine/tasks.lua")
local V = tasks.Verbs

local DT = 1 / 30
local HULL_BOT, HULL_CREEP = 24, 16
local TURN_RATE, TURN_SLACK = 0.6, 0.2

-- The bot at the origin facing east (or `o.facing`), the target `o.dist` east of it. A ranged bot differs by its range only: the
-- sim stamps a projectile's last attack time again on arrival, which the game does not (it stamps the fire).
local function scene(o)
    local sim = Sim.new()
    sim:adapter(tasks, { random = Sim.lcg(7), attackClock = (not o.noClock) and function() return sim.t end or nil })
    local bot = sim:addBot{
        x = 0, y = 0, team = 2, range = o.range, speed = o.speed, secondsPerAttack = o.spa, attackPoint = o.point or 0.3,
        cooldown = true, hull = HULL_BOT, facing = o.facing or 0, whiff = o.whiff,
    }
    local creep = sim:addCreep{ x = o.dist, y = 0, hp = 100000, maxHp = 100000, team = 3, passive = true, hull = HULL_CREEP }
    return sim, bot, creep
end

local function turnSecs(facingDeg, bot, creep)
    local want = math.atan2 and math.atan2(creep.loc.y - bot.loc.y, creep.loc.x - bot.loc.x)
        or math.atan(creep.loc.y - bot.loc.y, creep.loc.x - bot.loc.x)
    local d = math.abs(want - facingDeg * math.pi / 180) % (2 * math.pi)
    if d > math.pi then d = 2 * math.pi - d end
    return 0.03 * math.max(0, d - TURN_SLACK) / TURN_RATE
end

-- Ground truth at the sim's present moment.
local function truth(bot, creep)
    local reach = bot.range + HULL_BOT + HULL_CREEP
    local walk = math.max(0, Sim.dist(bot.loc, creep.loc) - reach) / bot.speed
    return {
        cd = (bot.lastSwingStart or -math.huge) + bot.secondsPerAttack - bot.sim.t,
        back = walk + (bot.facing and turnSecs(bot.facing, bot, creep) or 0),
        past = Sim.dist(bot.loc, creep.loc) - reach,
    }
end

-- Steps the verb and the sim a frame at a time; `onFrame(sim)` runs after each sim step. Returns the result and, taken at
-- the moment it returned, the ground truth. A body that mirrors the verb's turn: a bot walking away faces away.
local function drive(sim, bot, creep, g, onFrame)
    for _ = 1, 900 do
        local s = g:next()
        if s.done then return s.value, truth(bot, creep) end
        sim:step(DT)
        if onFrame then onFrame(sim) end
    end
    error("attackStep did not finish", 0)
end

local function turnsAway(bot, from)
    return function()
        if bot.loc.x < from - 1 then bot.facing = 180 end
    end
end

local function awayFrom(creep, far)
    return function() return { x = creep.loc.x - far, y = 0 } end
end

local function actionTimes(bot, kind)
    local out = {}
    for _, a in ipairs(bot.actions) do if a.kind == kind then out[#out + 1] = a.t end end
    return out
end

-- No move order before the attack fires, exactly one after; one attack order; the result says it fired and when.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 1.7, dist = 150 }
    local asked = 0
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() asked = asked + 1; return { x = -2000, y = 0 } end, { confirmFor = 1 }))
    T.eq("step: ok", r.reason, "ok")
    T.eq("step: success", r.success, true)
    T.eq("step: fired", r.fired, true)
    T.near("step: attack clock time of the fire", r.firedAt, bot.lastAttackTime)
    T.near("step: the fire is at the attack point", bot.lastAttackTime, 0.3)
    T.eq("step: one attack order", bot:actionsOf("attack"), 1)
    T.eq("step: one move order", bot:actionsOf("move"), 1)
    T.eq("step: the point asked once", asked, 1)
    local mv = actionTimes(bot, "move")[1]
    T.check("step: the move order is not before the fire (" .. tostring(mv) .. ")", mv ~= nil and mv >= bot.lastAttackTime - 1e-9)
    T.check("step: it walked away", r.stepped > 100 and bot.loc.x < -100)
end

-- At return the cooldown left is no greater than the way back and no more than a frame or two less: a melee and a ranged
-- reach, two speeds, two attack times, from inside the reach and from its edge, and a bot that turns away as it walks.
do
    local cases = {
        { name = "melee 300 spa 1.7", range = 150, speed = 300, spa = 1.7, dist = 150 },
        { name = "melee 355 spa 1.0", range = 150, speed = 355, spa = 1.0, dist = 190 },
        { name = "melee 300 spa 2.5 turn", range = 150, speed = 300, spa = 2.5, dist = 120, turn = true },
        { name = "ranged 330 spa 1.7", range = 600, speed = 330, spa = 1.7, dist = 600, ranged = true },
        { name = "ranged 280 spa 1.2 edge", range = 550, speed = 280, spa = 1.2, dist = 590, ranged = true },
        { name = "ranged 400 spa 2.0 turn", range = 500, speed = 400, spa = 2.0, dist = 300, ranged = true, turn = true },
    }
    for _, c in ipairs(cases) do
        local sim, bot, creep = scene(c)
        local hook = c.turn and turnsAway(bot, 0) or nil
        local budgetSeen
        local r, g = drive(sim, bot, creep, V.attackStep(bot, creep, function(b)
            budgetSeen = b
            return { x = -3000, y = 0 }
        end, { confirmFor = 1 }), hook)
        T.eq(c.name .. ": ok", r.reason, "ok")
        T.check(c.name .. ": stepped away (" .. r.stepped .. ")", r.stepped > 50)
        -- The engine reads its cooldown 0.01 s short of the sim's truth.
        T.check(c.name .. ": cooldown no greater than the way back (cd " .. g.cd .. " back " .. g.back .. ")", g.cd <= g.back + 0.011)
        T.check(c.name .. ": returned within two frames of the cooldown reaching it (cd " .. g.cd .. " back " .. g.back .. ")",
            g.back - g.cd <= 2 * DT + 0.011)
        T.check(c.name .. ": late is the engine's own view and within two frames (" .. r.late .. ")", r.late >= 0 and r.late <= 2 * DT + 0.011)
        -- The walk back that remains fits the cooldown: ordering the next attack now starts it on time to within that slack.
        T.check(c.name .. ": budget was the farthest walk (budget " .. tostring(budgetSeen) .. ", stepped " .. r.stepped .. ")",
            budgetSeen ~= nil and r.stepped <= budgetSeen + 1e-6)
    end
end

-- The budget is the formula's: min(W, (W - past) / 2) with W = speed * (cooldown left - turn), and an unbounded point is
-- walked exactly that far.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 2.5, dist = 170 }
    local seen
    local r, g = drive(sim, bot, creep, V.attackStep(bot, creep, function(b) seen = b; return { x = -5000, y = 0 } end, { confirmFor = 1 }))
    local atFire = (bot.lastAttackTime - 0.3 + 2.5) - bot.lastAttackTime -- cooldown left at the fire, from the sim's swing start
    local w = 300 * atFire
    local past = 170 - (150 + HULL_BOT + HULL_CREEP)
    T.near("budget: the formula's value, to the engine's 0.01 s cooldown read and a frame", seen, math.min(w, (w - past) / 2), 300 * (DT + 0.011))
    T.check("budget: walked to it, not past (" .. r.stepped .. " of " .. tostring(seen) .. ")", r.stepped <= seen + 1e-6 and r.stepped >= seen - 300 * 2 * DT)
    T.check("budget: on time at the end (cd " .. g.cd .. " back " .. g.back .. ")", g.cd <= g.back + 0.011)
end

-- maxStep caps the step below the budget; the verb then waits standing and still returns on time. Also `hold` is reported
-- while it walks and waits, and not before the attack fired.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 2.5, dist = 150 }
    local seen
    local r, g = drive(sim, bot, creep, V.attackStep(bot, creep, function(b) seen = b; return { x = -5000, y = 0 } end,
        { confirmFor = 1, maxStep = 120, hold = "step" }))
    T.check("maxStep: below the budget (" .. tostring(seen) .. ")", seen > 120)
    T.near("maxStep: walked exactly the cap", r.stepped, 120, 1e-6)
    T.eq("maxStep: ok", r.reason, "ok")
    T.check("maxStep: on time after standing (cd " .. g.cd .. " back " .. g.back .. ")", g.cd <= g.back + 0.011 and g.back - g.cd <= 2 * DT + 0.011)
    T.check("maxStep: held while walking and waiting", #sim.holds > 10)
    T.check("maxStep: no hold before the fire", sim.holds[1] ~= nil and sim.holds[1].t >= bot.lastAttackTime - 1e-9)
    T.eq("maxStep: hold tag", sim.holds[1] and sim.holds[1].tag, "step")
end

-- A point nearer than the budget is walked to and no farther; no point stands still but still waits for the cooldown.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 2.5, dist = 150 }
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() return { x = bot.loc.x - 60, y = 0 } end, { confirmFor = 1 }))
    T.near("near point: walked to it", r.stepped, 60, 1e-6)
    T.eq("near point: one move order", bot:actionsOf("move"), 1)

    local sim2, bot2, creep2 = scene{ range = 150, speed = 300, spa = 2.5, dist = 150 }
    local r2, g2 = drive(sim2, bot2, creep2, V.attackStep(bot2, creep2, function() return nil end, { confirmFor = 1 }))
    T.eq("no point: ok", r2.reason, "ok")
    T.eq("no point: no move order", bot2:actionsOf("move"), 0)
    T.near("no point: stood still", r2.stepped, 0)
    T.check("no point: waited for the cooldown (sim t " .. sim2.t .. ")", sim2.t >= 0.3 + 2.5 - 0.3 - 0.2)
    T.check("no point: on time (cd " .. g2.cd .. " back " .. g2.back .. ")", g2.cd <= g2.back + 0.011)
end

-- A cooldown no longer than the turn back: no step, no question to `to`, return at once with the shortfall as `late`.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 0.45, dist = 150, facing = 180 }
    local asked = 0
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() asked = asked + 1; return { x = -2000, y = 0 } end, { confirmFor = 1 }))
    T.eq("no step: ok", r.reason, "ok")
    T.eq("no step: fired", r.fired, true)
    T.eq("no step: not asked", asked, 0)
    T.eq("no step: no move order", bot:actionsOf("move"), 0)
    T.near("no step: stepped nothing", r.stepped, 0)
    T.near("no step: returned on the fire frame", sim.t, bot.lastAttackTime, DT + 1e-6)
    local turn = turnSecs(180, bot, creep)
    T.check("no step: late is the turn less the cooldown left (" .. r.late .. ")", r.late > 0 and r.late <= turn)

    -- The same bot a little above the threshold does step.
    local sim2, bot2, creep2 = scene{ range = 150, speed = 300, spa = 0.7, dist = 150, facing = 180 }
    local r2 = drive(sim2, bot2, creep2, V.attackStep(bot2, creep2, function() return { x = -2000, y = 0 } end, { confirmFor = 1 }))
    T.eq("step above the threshold: one move order", bot2:actionsOf("move"), 1)
    T.check("step above the threshold: it stepped (" .. r2.stepped .. ")", r2.stepped > 0)
end

-- The target dies during the step: success-like, fired, and the verb ends there.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 2.5, dist = 150 }
    sim:killAt(0.3 + 0.4, creep)
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() return { x = -2000, y = 0 } end, { confirmFor = 1 }))
    T.eq("target dies in the step: reason", r.reason, "no_target")
    T.eq("target dies in the step: success-like", r.success, true)
    T.eq("target dies in the step: fired", r.fired, true)
    T.check("target dies in the step: ended at its death (" .. sim.t .. ")", sim.t <= 0.3 + 0.4 + 2 * DT)
    T.check("target dies in the step: the step so far is reported", r.stepped > 0 and r.stepped < 200)
end

-- The target is gone before the attack fires: failure, nothing walked, no move order.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 1.7, dist = 150 }
    sim:killAt(0.1, creep)
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() error("not asked") end, { confirmFor = 1 }))
    T.eq("gone before the fire: reason", r.reason, "no_target")
    T.eq("gone before the fire: failure", r.success, false)
    T.eq("gone before the fire: not fired", r.fired, false)
    T.eq("gone before the fire: no move order", bot:actionsOf("move"), 0)

    local sim2, bot2, creep2 = scene{ range = 150, speed = 300, spa = 1.7, dist = 150 }
    creep2.hidden = true
    local r2 = drive(sim2, bot2, creep2, V.attackStep(bot2, creep2, function() error("not asked") end, { confirmFor = 1 }))
    T.eq("gone at the start: reason", r2.reason, "no_target")
    T.eq("gone at the start: no order at all", #bot2.actions, 0)
end

-- No attack clock in the adapter: unsupported, and no order given.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 1.7, dist = 150, noClock = true }
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() error("not asked") end, { confirmFor = 1 }))
    T.eq("no attack clock: reason", r.reason, "unsupported")
    T.eq("no attack clock: failure", r.success, false)
    T.eq("no attack clock: no order", #bot.actions, 0)
end

-- An attack that never fires: missed at confirmFor, one order, never a move.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 1.7, dist = 150, whiff = true }
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() error("not asked") end, { confirmFor = 0.5 }))
    T.eq("missed: reason", r.reason, "missed")
    T.eq("missed: not fired", r.fired, false)
    T.near("missed: at confirmFor", sim.t, 0.5, DT + 1e-6)
    T.eq("missed: one attack order, not repeated", bot:actionsOf("attack"), 1)
    T.eq("missed: no move order", bot:actionsOf("move"), 0)
end

-- interruptIf and deadline end the verb, after the fire too.
do
    local sim, bot, creep = scene{ range = 150, speed = 300, spa = 2.5, dist = 150 }
    local r = drive(sim, bot, creep, V.attackStep(bot, creep, function() return { x = -2000, y = 0 } end,
        { confirmFor = 1, interruptIf = function() return sim.t >= 0.8 end }))
    T.eq("interrupted in the step: reason", r.reason, "interrupted")
    T.eq("interrupted in the step: fired", r.fired, true)

    local sim2, bot2, creep2 = scene{ range = 150, speed = 300, spa = 2.5, dist = 150 }
    local r2 = drive(sim2, bot2, creep2, V.attackStep(bot2, creep2, function() return nil end, { confirmFor = 1, deadline = 0.1 }))
    T.eq("deadline before the fire: timeout", r2.reason, "timeout")
    T.eq("deadline before the fire: not fired", r2.fired, false)

    local sim3, bot3, creep3 = scene{ range = 150, speed = 300, spa = 2.5, dist = 150 }
    bot3.alive = false
    local r3 = drive(sim3, bot3, creep3, V.attackStep(bot3, creep3, function() return nil end, { confirmFor = 1 }))
    T.eq("dead bot: reason", r3.reason, "dead")
    T.eq("dead bot: no order", #bot3.actions, 0)
end

T.finish()
