-- The lane's creeps from the laning Think (states/lane_creep, Ours.LaneThink): which offered creep, and one attempt's life.
dofile(HARNESS_DIR .. "/dota_stubs.lua")
ResetWorld()
local H = FreshHumaniser({ Enable = true, Telemetry = { Enable = true } })
local BotMode = require("bots/ts_libs/dota/index").BotMode
local lines = {}
H.Telemetry.SetSink(function(line) table.insert(lines, line) end)

-- The engine as the row sees it: the offers of the frame, one running task, and the verb the task's body asked for.
local world = { offers = {} }
package.loaded["bots/FunLib/humaniser/tasks"] = { ForOurs = {
	Verbs = function() return { laneTargets = function() return world.offers end } end,
	Running = function() return world.task end,
	Start = function(_, opts, body)
		if world.refuse then return false end
		world.task = { name = opts.name, host = opts.host, opts = opts }
		body({
			lastHit = function(o) world.task.verb, world.task.verbOpts = "lastHit", o end,
			deny = function(o) world.task.verb, world.task.verbOpts = "deny", o end,
		})
		return true
	end,
	Step = function(_, mode) world.steps = (world.steps or 0) + 1 world.stepMode = mode return true end,
} }
package.loaded["bots/FunLib/humaniser/states/lane_creep"] = nil
local Creep = require("bots/FunLib/humaniser/states/lane_creep")

local function target(o)
	local t = { creep = o.creep or {}, kind = o.kind or "lasthit", eta = o.eta or 0, due = o.eta or 0, walk = o.walk or 0, dies = o.dies or 10, ranged = o.ranged == true }
	return t
end

do -- which creep
	local lh, dn = target({ eta = 0.8 }), target({ kind = "deny", eta = 0 })
	check("a last hit before a deny that is due sooner", Creep.Pick({ dn, lh }) == lh)
	check("a deny when no last hit is on offer", Creep.Pick({ dn }) == dn)
	local soon, late = target({ eta = 0.2 }), target({ eta = 0.6 })
	check("the last hit that comes due first", Creep.Pick({ late, soon }) == soon)
	local melee, ranged = target({ eta = 0.4 }), target({ eta = 0.4, ranged = true })
	check("their ranged creep on a tie", Creep.Pick({ melee, ranged }) == ranged)
	local far = target({ eta = 1.5, walk = 1.5 })
	check("not a creep more than a second's walk away, nor one that dies before the walk and a swing",
		Creep.Pick({ far }) == nil and Creep.Pick({ target({ walk = 0.5, eta = 0.5, dies = 0.8 }) }) == nil)
	check("nothing on offer, nothing picked", Creep.Pick({}) == nil)
	local cur = target({ eta = 0.6 })
	check("the creep waited on is kept against one barely sooner", Creep.Pick({ cur, target({ eta = 0.4 }) }, cur) == cur)
	local sooner = target({ eta = 0.2 })
	check("and left for one clearly sooner", Creep.Pick({ cur, sooner }, cur) == sooner)
	local curDeny = target({ kind = "deny", eta = 0.1 })
	check("a deny waited on is left for any last hit", Creep.Pick({ curDeny, late }, curDeny) == late)
	local walking = target({ eta = 1.4, walk = 1.4 })
	check("the creep already walked to is not dropped for its walk", Creep.Pick({ walking }, walking) == walking)
end

local bot = { GetPlayerID = function() return 3 end, IsChanneling = function() return false end, IsUsingAbility = function() return false end, IsCastingAbility = function() return false end }
local function fresh(offers)
	Creep.Reset()
	lines = {}
	world.offers, world.task, world.steps, world.refuse = offers, nil, 0, nil
	T = 50
end
local function ends(result)
	local opts = world.task.opts
	world.task = nil
	opts.onEnd(result, { steps = 1 })
end

do -- an attempt: begun and stepped in the same frame, in laning mode, on the engine's verb for its kind
	local lh = target({ eta = 0.5, walk = 0.2 })
	fresh({ lh })
	check("a creep on offer: the row has the frame", Creep.Step(bot) == true)
	check("the engine's last hit on that creep, stepped at once in laning mode", world.task ~= nil and world.task.verb == "lastHit"
		and world.task.verbOpts.target == lh.creep and world.task.verbOpts.maxWait == 2 and world.steps == 1 and world.stepMode == BotMode.Laning and world.task.host == BotMode.Laning)
	check("the attempt under way keeps the frame and starts no second task", Creep.Step(bot) == true and world.steps == 2)
	ends({ success = true, reason = "ok" })
	check("its end is logged with the result", #lines == 1 and lines[1]:find("ev=lane_creep", 1, true) ~= nil and lines[1]:find("k=lh", 1, true) ~= nil
		and lines[1]:find("res=ok", 1, true) ~= nil and lines[1]:find("pid=3", 1, true) ~= nil, lines[1])
	local dn = target({ kind = "deny", eta = 0 })
	fresh({ dn })
	Creep.Step(bot)
	check("a deny runs the engine's deny", world.task.verb == "deny" and world.task.verbOpts.target == dn.creep)
end

do -- no creep, a refused start, another job's task: the frame is the next row's
	fresh({})
	check("nothing on offer: no task and the frame is left", Creep.Step(bot) == false and world.task == nil and world.steps == 0)
	fresh({ target({}) })
	world.refuse = true
	check("a start the runner refuses leaves the frame", Creep.Step(bot) == false and world.steps == 0)
	fresh({ target({}) })
	world.task = { name = "stack", host = BotMode.Farm }
	check("another job's task is not stepped or replaced", Creep.Step(bot) == false and world.task.name == "stack" and world.steps == 0)
end

do -- leaving a creep before the swing, never after
	local a, b = target({ eta = 0.9 }), target({ eta = 0.2 })
	fresh({ a })
	Creep.Step(bot)
	local leave = world.task.verbOpts.interruptIf
	T = T + 0.05
	world.offers = { a, b }
	check("the offers are looked at every 0.1 s, not every frame", leave() == false)
	T = T + 0.1
	check("a creep that comes due clearly sooner takes the attempt's place", leave() == true)
	ends({ success = false, reason = "interrupted" })
	check("logged as left for a sooner creep", lines[1]:find("res=interrupted", 1, true) ~= nil and lines[1]:find("cut=sooner", 1, true) ~= nil, lines[1])
	Creep.Step(bot)
	check("the next frame begins on that creep", world.task ~= nil and world.task.verbOpts.target == b.creep)

	fresh({ a })
	Creep.Step(bot)
	leave = world.task.verbOpts.interruptIf
	T = T + 0.2
	world.offers = {}
	check("a creep no longer on offer is left", leave() == true)
	ends({ success = false, reason = "interrupted" })
	check("logged as lost", lines[1]:find("cut=lost", 1, true) ~= nil, lines[1])

	fresh({ a })
	Creep.Step(bot)
	leave = world.task.verbOpts.interruptIf
	world.task.verbOpts.onPhase("swing", T)
	T = T + 0.2
	world.offers = { b }
	check("once the swing is ordered the attempt is finished whatever is on offer", leave() == false)
	world.task.verbOpts.onPhase("wait", T)
	T = T + 0.2
	check("back to waiting, it may be left again", leave() == true)
	ends({ success = false, reason = "interrupted" })
	check("an attempt that swung and went back to waiting is logged as having swung", lines[1]:find("sw=1", 1, true) ~= nil, lines[1])
end
finish()
