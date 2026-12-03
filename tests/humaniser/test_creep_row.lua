dofile(HARNESS_DIR .. "/lane_world.lua")
-- The creep row (creep_row.ts, Ours.LaneCreeps, doctrine D11): their ranged creep in the claimed cells, decided at the creep
-- offer read. The engine's laneTargets, hpForecast and task runner are stubbed (ForOurs), so these cover the decision, the
-- latch and the lines; the lastHit verb is the engine's (its own tests) and its execution is the rig's.

-- The engine's own attackReach: the stubbed Verbs below carry the real fact, so the row and the read answer as the verb does.
local REAL_ENGINE = dofile(BOTS_ROOT .. "/bots/FunLib/engine/tasks.lua")

local dota = require("bots/ts_libs/dota/index")
local Lane = dota.Lane

local function capture(fn)
	local printed, old = {}, print
	print = function(s) table.insert(printed, tostring(s)) end
	local ok, err = pcall(fn)
	print = old
	if not ok then error(err, 0) end
	return printed
end
-- The row's offer to the decider: one while its attempt runs (the latch).
local function holds(w) return w.CR.ROW.wants(w.core) ~= nil end
local function lines(all, pat) local r = {} for _, l in ipairs(all) do if l:find(pat, 1, true) then table.insert(r, l) end end return r end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

-- The creep answers (creep_claim.ts) and the claims by target (claims.ts, which the decider takes), with a claim keyed here by
-- the creep's id as the creep row's offer names it (`creep:<cid>`). Looked up afresh: a world reloads the modules.
local function claimApi()
	local A = package.loaded["bots/FunLib/humaniser/creep_claim"]
	local C = package.loaded["bots/FunLib/humaniser/claims"]
	return {
		Touch = A.Touch, AnswerOf = A.AnswerOf, ANSWER_FRESH = A.ANSWER_FRESH,
		Take = function(cid, c) return C.Take("creep:" .. cid, c) end,
		Release = C.Release,
		ClaimsOn = function(cid) return C.ClaimsOn("creep:" .. cid) end,
		HeldBy = function(pid) local t = C.HeldBy(pid) return t and tonumber(t:match("^creep:(%d+)$")) end,
	}
end

local RANGED = "npc_dota_creep_badguys_ranged"

-- o.on: the switch; o.refuse: the runner refuses; o.reserve: the reservation's real timing (otherwise its margin is unbounded, so
-- every attempt starts at its go and the checks of the read and the attempt need no decider rounds). w.targets: what laneTargets returns; w.starts, w.opts, w.body, w.onEnd: the
-- last Start's.
local function world(o)
	o = o or {}
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	package.loaded["bots/FunLib/custom_loader"].Ours.LaneCreeps = o.on ~= false
	package.loaded["bots/FunLib/custom_loader"].Ours.CreepDeny = o.deny == true
	package.loaded["bots/FunLib/custom_loader"].Ours.SupportCreeps = o.support == true
	package.loaded["bots/FunLib/custom_loader"].Ours.TowerCreeps = o.tower == true
	package.loaded["bots/FunLib/custom_loader"].Ours.CoreCreeps = o.core == true
	package.loaded["bots/FunLib/custom_loader"].Ours.CreepSpells = o.spells == true
	package.loaded["bots/FunLib/custom_loader"].Ours.TowerStay = o.stay == true
	package.loaded["bots/FunLib/custom_loader"].Ours.FightFirst = o.fight == true
	package.loaded["bots/FunLib/custom_loader"].Ours.AimedCasts = o.aimed == true
	CURRENT_TEAM = 2
	T = 100
	TOWERS_W = { [2] = {}, [3] = {} }
	local w = { targets = {}, hits = {}, starts = 0, steps = 0 }
	local F = package.loaded["bots/FunLib/humaniser/tasks"].ForOurs
	F.Verbs = function()
		return {
			attackReach = REAL_ENGINE.Verbs.attackReach,
			laneTargets = function() return w.targets end,
			hpForecast = function(bot, creep, horizon)
				return { hp = creep.hp, regen = 0, horizon = horizon, hits = w.hits[creep] or {}, unphased = 0, unphasedTower = false, unphasedHits = {} }
			end,
			forecastHp = function(f, t)
				local hp = f.hp
				for _, h in ipairs(f.hits) do if h.t <= t then hp = hp - h.damage end end
				return hp
			end,
			turnTime = function() return 0 end,
			cooldownLeft = function() return w.cd or 0 end,
			-- The engine's ownHitTime counts the cooldown left (ownCommitTime): 0.3 s of wind-up and turn after it.
			ownHitTime = function() return 0.3 + (w.cd or 0) end,
		}
	end
	F.Jobs = function() return {} end
	F.Running = function() return w.running end
	F.Tick = function() end
	-- The runner's current task: the decider reads it to see that the row's attempt runs; it ends with the task's onEnd.
	-- The real Start wraps a row's onEnd with the decider's end hook (Tasks.WithRowEnd), which releases the claim; so does the stub.
	F.Start = function(bot, opts, body)
		opts = package.loaded["bots/FunLib/humaniser/tasks"].WithRowEnd(bot, opts)
		w.starts = w.starts + 1
		w.opts, w.body = opts, body
		if o.refuse == true then return false end
		local task = { name = opts.name }
		w.running = task
		w.onEnd = function(r)
			if w.running == task then w.running = nil end
			opts.onEnd(r)
		end
		return true
	end
	F.Step = function() w.steps = w.steps + 1 return true end
	package.loaded["bots/FunLib/humaniser/lane_hits"].Reset()
	w.CO, w.CR = H.CreepOffer, H.CreepRow
	-- The runner's Cancel: ends the task through its onEnd, as the engine's does.
	F.Cancel = function(_, reason, message)
		w.cancelled = { reason = reason, message = message }
		w.onEnd({ success = false, reason = reason, message = message })
	end
	w.CO.ResetCache()
	w.CR.ResetCache()
	w.CO.SETTINGS.Every = 0.1
	if o.reserve ~= true then w.CR.SETTINGS.Margin = math.huge end
	w.core = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, -5000), hp = 600, maxhp = 600 })
	w.core.pos, w.core.lane = o.pos or 2, Lane.Bot
	return w
end

local function target(creep, o)
	local walk, due = o.walk or 0, o.due or 0
	return { creep = creep, kind = o.kind or "lasthit", eta = math.max(walk, due), due = due, walk = walk, dies = o.dies or 3, ranged = true }
end
local function ranged(x) return MakeCreep({ team = 3, x = x or 300, y = -5000, hp = 80, name = RANGED }) end
local function kill(c) RemoveCreep(c) end

-- One read at T, then the creeps killed and a read that closes their lines.
local function readThenClose(w, creeps)
	return capture(function()
		w.CO.Shadow(w.core)
		T = T + 0.1
		for _, c in ipairs(creeps) do kill(c) end
		w.targets = {}
		w.CO.Shadow(w.core)
	end)
end

local function lastHitOpts(w)
	local got
	w.body({ lastHit = function(opts) got = opts end })
	return got
end

do -- a near ranged creep about to come due, stock not on it: an attempt, the latch, the end
	local w = world()
	local c = ranged()
	w.targets = { target(c, { walk = 0.3, due = 0.5, dies = 3 }) }
	local a1, a2, s1, s2, a3
	local out = capture(function()
		w.CO.Shadow(w.core)
		a1 = holds(w)
		s1 = w.CR.ROW.step(w.core)
		w.onEnd({ success = true })
		s2 = w.CR.ROW.step(w.core)
		a3 = holds(w)
		T = T + 0.1
		kill(c)
		w.targets = {}
		w.CO.Shadow(w.core)
	end)
	local ch, jobs = lines(out, "kind=creep"), lines(out, "job=creep")
	check("go: one task started at the read, the row holds while it runs", w.starts == 1 and a1 == true and s1 == false, tostring(a1) .. " " .. w.starts)
	local opts = lastHitOpts(w)
	check("go: lastHit on that creep, waiting laneFarm's slack past the eta", opts ~= nil and opts.target == c and near(opts.maxWait, 2.0), tostring(opts and opts.maxWait))
	check("go: after the end the step finishes and the row lets go", s2 == true and a3 == false, tostring(s2) .. " " .. tostring(a3))
	check("go: the creep's line reads go=1 src=own with the read's walk", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "src") == "own"
		and field(ch[1], "why") == nil and field(ch[1], "gw") == "0.300", table.concat(ch, " | "))
	check("go: a job start and an end why=ok", #jobs == 2 and field(jobs[1], "phase") == "start" and field(jobs[2], "why") == "ok", table.concat(jobs, " | "))
end

do -- the attempt's lines: the creep, the walk at go, when the hero was first in the verb's range, the swing, HP at start and end
	local function attempt(endWith, moveIn)
		local w = world()
		w.core.range = 150
		local c = ranged(300)
		w.targets = { target(c, { walk = 0.3, due = 0.5, dies = 3 }) }
		return capture(function()
			w.CO.Shadow(w.core)
			holds(w)
			T = T + 0.4
			w.CR.ROW.step(w.core)
			if moveIn then
				c.loc = Vector(moveIn == true and 100 or moveIn, -5000)
				T = T + 0.3
				w.CR.ROW.step(w.core)
				T = T + 0.3
				w.CR.ROW.step(w.core)
			end
			w.core.hp = 540
			w.onEnd(endWith)
		end)
	end
	local jobs = lines(attempt({ success = false, reason = "denied", message = "w=1.00 hp=60 pred=0 mine=55 t=0.40 m=0.10 obs=20 idps=30 end=0 dt=0.30" }, true), "job=creep")
	check("lines: start names the creep and the walk at go", #jobs == 2 and field(jobs[1], "cid") ~= nil and field(jobs[1], "gw") == "0.300" and field(jobs[1], "gd") == "0.500", table.concat(jobs, " | "))
	check("lines: in range at the first step inside it, a swing read from the post-swing message, HP 600 to 540", field(jobs[2], "tin") == "0.700"
		and field(jobs[2], "sw") == "1" and field(jobs[2], "hp0") == "600" and field(jobs[2], "hp1") == "540" and field(jobs[2], "cid") == field(jobs[1], "cid"), jobs[2])
	-- 180 apart: past the range (150), inside the reach (190): the verb's test passes there, so tin is read there too.
	jobs = lines(attempt({ success = false, reason = "denied", message = "w=1.00 end=0 dt=0.30" }, 180), "job=creep")
	check("lines: tin is the first step inside the reach, past the bare range", field(jobs[2], "tin") == "0.700", jobs[2])
	jobs = lines(attempt({ success = false, reason = "taken_by_other", message = "w=1.20 why=range d=140" }, false), "job=creep")
	check("lines: never in range reads tin=-1; a pre-swing message reads sw=0 and is kept", field(jobs[2], "tin") == "-1" and field(jobs[2], "sw") == "0"
		and jobs[2]:find('msg="w=1.20 why=range d=140"', 1, true) ~= nil, jobs[2])
	jobs = lines(attempt({ success = true, message = "hit=other w=0.40 why=range d=80" }, false), "job=creep")
	check("lines: ok from a swing ordered before the verb's reads why=ok sw=0", field(jobs[2], "why") == "ok" and field(jobs[2], "sw") == "0", jobs[2])
	jobs = lines(attempt({ success = true, message = "w=1.00 hp=60 pred=0 mine=55 t=0.40 m=0.10 obs=20 idps=30 end=0 dt=0.30" }, true), "job=creep")
	check("lines: ok from the verb's own swing reads sw=1", field(jobs[2], "why") == "ok" and field(jobs[2], "sw") == "1", jobs[2])
	jobs = lines(attempt({ success = false, reason = "preempted", message = "mode=5" }, false), "job=creep")
	check("lines: a cut leaves the swing unknown", field(jobs[2], "sw") == nil, jobs[2])
end

do -- the start line says what held the row and what the spare was: need from the verb's own range, not the offer's walk
	local function run(prep)
		local w = world()
		w.core.range = 150
		w.core.speed = 300
		local c = ranged(500)
		w.targets = { target(c, { walk = 0.3, due = 1.4, dies = 3 }) }
		local out = capture(function()
			prep(w, c)
			w.CO.Shadow(w.core)
			holds(w)
		end)
		return lines(out, "job=creep")[1]
	end
	local first = run(function() end)
	-- 500 apart, reach 190 (range 150 and the hulls 24 and 16): 310 to walk at 300 a second.
	check("start line: need and spare from the verb's reach; a first read goes with no hw, nw=1 and hs=0", field(first, "gn") == "1.030"
		and field(first, "sp") == "0.370" and field(first, "rch") == "190" and field(first, "nw") == "1" and field(first, "hs") == "0" and field(first, "hw") == nil and field(first, "sa") == "0", first)
	local held = run(function(w, c)
		w.core.mode = 4
		w.CO.Shadow(w.core)
		T = T + 0.3
		w.core.mode = 0
		w.core.target = c
		w.targets = { target(c, { walk = 0.3, due = 1.4, dies = 3 }) }
	end)
	check("start line: held by retreat, then it went 0.3 s later: hw, hm, hs, sa=1 and nw=0", field(held, "hw") == "held" and field(held, "hm") == "retreat"
		and field(held, "hs") == "0.300" and field(held, "sa") == "1" and field(held, "nw") == "0", held)
	local acting = run(function(w)
		w.core.channeling = true
		w.CO.Shadow(w.core)
		T = T + 0.2
		w.core.channeling = false
	end)
	check("start line: acting is the reason, and hm is absent", field(acting, "hw") == "acting" and field(acting, "hm") == nil, acting)
end

do -- the record is dropped for a creep that is no longer listed: a creep back after a gap reads as new
	local w = world()
	local c = ranged(500)
	local out = capture(function()
		w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
		w.core.mode = 4
		w.CO.Shadow(w.core)
		T = T + 0.1
		w.targets = { target(ranged(900), { walk = 2.0, due = 9 }) }
		w.CO.Shadow(w.core)
		T = T + 0.1
		w.core.mode = 0
		w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
		w.CO.Shadow(w.core)
	end)
	local start = lines(out, "job=creep")[1]
	check("pruned: back after a read without it, no hw and nw=1", start ~= nil and field(start, "hw") == nil and field(start, "nw") == "1", tostring(start))
end

do -- a read with no targets at all drops the record too: a creep back after it reads as new, not with the old hw
	local w = world()
	local c = ranged(500)
	local out = capture(function()
		w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
		w.core.mode = 4
		w.CO.Shadow(w.core)
		T = T + 0.1
		w.targets = {}
		w.CO.Shadow(w.core)
		T = T + 0.1
		w.core.mode = 0
		w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
		w.CO.Shadow(w.core)
	end)
	local start = lines(out, "job=creep")[1]
	check("pruned by a read with no targets: no hw and nw=1", start ~= nil and field(start, "hw") == nil and field(start, "nw") == "1", tostring(start))
end

do -- the choice line keeps the first refusal in `why` and the last in `lw`, so a notime_* reason can be counted
	local w = world()
	w.core.range, w.core.speed = 150, 300
	local c = ranged(300)
	local out = capture(function()
		w.targets = { target(c, { walk = 0.5, due = 0.8, dies = 3 }) }
		w.core.mode = 4
		w.CO.Shadow(w.core)
		T = T + 0.1
		w.targets = { target(c, { walk = 0.5, due = 0.3, dies = 3 }) }
		w.CO.Shadow(w.core)
		T = T + 0.1
		kill(c)
		w.targets = {}
		w.CO.Shadow(w.core)
	end)
	local ch = lines(out, "kind=creep")
	check("lw: held first, then not on time after held", #ch == 1 and field(ch[1], "why") == "held" and field(ch[1], "lw") == "notime_held", table.concat(ch, " | "))
	w = world()
	c = ranged(300)
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	ch = lines(readThenClose(w, { c }), "kind=creep")
	check("lw: absent on a creep that went", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "lw") == nil, table.concat(ch, " | "))
end

do -- on time: the creep must come due no sooner than the hero can be in the verb's reach (range 150 and hulls 24 and 16: 190; speed 300, creep 300 away: 0.37 s)
	local function world3(due)
		local w = world()
		w.core.range, w.core.speed = 150, 300
		local c = ranged(300)
		w.targets = { target(c, { walk = 0.37, due = due, dies = 3 }) }
		return w, c
	end
	local w, c = world3(0.6)
	readThenClose(w, { c })
	check("on time: due 0.6 against a need of 0.37 goes", w.starts == 1)
	w, c = world3(0.3)
	local ch = lines(readThenClose(w, { c }), "kind=creep")
	check("not on time: due 0.3 against 0.37 is refused at its first read about to come due: notime_new", w.starts == 0 and #ch == 1 and field(ch[1], "why") == "notime_new", table.concat(ch, " | "))
	-- The offer's walk (0.2 here) says in range in time; the check reads the engine's reach, not that walk.
	w, c = world3(0.3)
	w.targets = { target(c, { walk = 0.2, due = 0.3, dies = 3 }) }
	readThenClose(w, { c })
	check("the verb's reach, not the offer's walk: walk 0.2 and due 0.3 is still refused", w.starts == 0, tostring(w.starts))
	-- 170 apart: past the range (150) but inside the reach (190, with the hulls), so the swing is ordered with no walk. The bare
	-- range would have said a 0.07 s walk and refused due 0.05.
	w = world()
	w.core.range, w.core.speed = 150, 300
	c = ranged(170)
	w.targets = { target(c, { walk = 0, due = 0.05, dies = 3 }) }
	readThenClose(w, { c })
	check("between the range and the reach there is nothing to walk: due 0.05 goes", w.starts == 1, tostring(w.starts))
end

do -- the refusal names what happened before, and a later read still goes once the times allow
	local function history(setup)
		local w = world()
		w.core.range, w.core.speed = 150, 300
		local c = ranged(300)
		local function read(due, mode)
			w.targets = { target(c, { walk = 0.5, due = due, dies = 3 }) }
			w.core.mode = mode or 0
			w.CO.Shadow(w.core)
			T = T + 0.1
		end
		local out = capture(function() setup(w, c, read) end)
		local starts = lines(lines(out, "job=creep"), "phase=start")
		return w, starts[#starts]
	end
	local w, start = history(function(w, c, read)
		read(0.8, 4) -- on time, stock's retreat holds the hero
		read(0.3) -- not on time any more
		read(0.7) -- on time again
	end)
	check("after a refusal on time for held, a later refusal is notime_held and the creep goes when on time again", w.starts == 1 and field(start, "hw") == "notime_held", tostring(start))
	w, start = history(function(w, c, read)
		w.core.channeling = true
		read(0.8)
		read(0.3)
		w.core.channeling = false
		read(0.7)
	end)
	check("after acting on time: notime_acting", w.starts == 1 and field(start, "hw") == "notime_acting", tostring(start))
	w, start = history(function(w, c, read)
		read(0.3) -- the first read about to come due is not on time
		read(0.7)
	end)
	check("not on time at the first read about to come due: notime_new, then it goes", w.starts == 1 and field(start, "hw") == "notime_new", tostring(start))
	w, start = history(function(w, c, read)
		w.targets = {}
		local b = ranged(200)
		local function both(dueA)
			w.targets = { target(c, { walk = 0.5, due = dueA, dies = 3 }), target(b, { walk = 0.5, due = 0.2, dies = 3 }) }
			w.CO.Shadow(w.core)
			T = T + 0.1
		end
		both(0.8) -- b is closer to due: it goes, c is refused as other (on time)
		w.onEnd({ success = false, reason = "timeout" })
		both(0.3) -- c is no longer on time
		w.targets = { target(c, { walk = 0.5, due = 0.7, dies = 3 }) }
		w.CO.Shadow(w.core)
	end)
	check("a refusal on time for something else, then not on time: plain notime", w.starts == 2 and field(start, "hw") == "notime" and field(start, "gd") == "0.700", tostring(start))
end

do -- stock is already attacking the creep: the row goes anyway (its swing lands as often as stock's)
	local w = world()
	local c = ranged()
	w.targets = { target(c, { walk = 0, due = 0.2 }) }
	w.core.target = c
	local ch = lines(readThenClose(w, { c }), "kind=creep")
	check("stock on it: the attempt starts", w.starts == 1 and #ch == 1 and field(ch[1], "go") == "1", table.concat(ch, " | "))
end

do -- the lead is the longer of one own attack cycle and EarlyLead (3 s): due past the walk plus it waits, within it goes
	local function goes(spa, walk, due)
		local w = world()
		w.core.spa = spa
		local c = ranged()
		w.targets = { target(c, { walk = walk, due = due }) }
		readThenClose(w, { c })
		return w.starts == 1
	end
	check("lead: a 1.7 s cycle goes at walk 0.5, due 3.4 (the early lead is the longer)", goes(1.7, 0.5, 3.4))
	check("control: a 1.7 s cycle waits at walk 0.5, due 3.6", not goes(1.7, 0.5, 3.6))
	check("lead: a 4 s cycle goes at walk 0.5, due 4.4 (the cycle is the longer)", goes(4, 0.5, 4.4))
	check("control: a 4 s cycle waits at walk 0.5, due 4.6", not goes(4, 0.5, 4.6))
	check("creep offer: laneTargets is asked for creeps due within the lead for a hero the row acts on, the read's own for one it is off for", (function()
		local w = world()
		w.core.spa = 1.6
		local a = w.CO.Within(w.core)
		local w2 = world({ on = false })
		w2.core.spa = 1.6
		return near(a, 3) and near(w2.CO.Within(w2.core), 1.6)
	end)())
end

do -- the hold is hard: Valve's attack does not stop it going; stock's retreat (the mode, or the decider letting go) still does
	local w = world()
	local c = ranged()
	w.core.mode = 2
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	capture(function() w.CO.Shadow(w.core) end)
	check("hard: the hero in Valve's attack mode goes", w.starts == 1 and lastHitOpts(w).target == c, tostring(w.starts))
	local D = package.loaded["bots/FunLib/humaniser/decider"]
	check("hard: while the attempt runs the decider holds the hero at HARD", D.Host(w.core, function() return 0 end)() == D.HARD)

	w = world()
	c = ranged()
	local out = capture(function()
		w.core.mode = 4
		w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
		w.CO.Shadow(w.core)
		local before = w.starts
		T = T + 0.1
		w.core.mode = 0
		w.CO.Shadow(w.core)
		check("held by retreat: nothing started while it holds", before == 0, tostring(before))
	end)
	check("held by retreat: once released the same creep goes", w.starts == 1 and lastHitOpts(w).target == c, tostring(w.starts))
	local start = lines(out, "phase=start")[1]
	check("held by retreat: the start line names it", field(start, "hw") == "held" and field(start, "hm") == "retreat", tostring(start))
end

do -- the hold per phase: HARD through every phase, the phase times and the swing order on the end line
	local D
	local function approx(s, v) return s ~= nil and math.abs(tonumber(s) - v) < 0.011 end
	local function attempt(phases, finish, due)
		local w = world()
		D = package.loaded["bots/FunLib/humaniser/decider"]
		w.targets = { target(ranged(170), { walk = 0, due = due or 2.0 }) }
		local desires, deciderLines, after = {}, {}, nil
		local out = capture(function()
			w.CO.Shadow(w.core)
			holds(w)
			local t0 = T
			local verb = lastHitOpts(w)
			for _, p in ipairs(phases) do
				T = t0 + p[2]
				verb.onPhase(p[1], T)
				desires[#desires + 1] = D.Host(w.core, function() return 0 end)()
			end
			T = t0 + finish[1]
			w.onEnd(finish[2])
			after = D.Host(w.core, function() return 0.123 end)()
		end)
		for _, l in ipairs(out) do if l:find("kind=decider", 1, true) and l:find("held=creep", 1, true) then deciderLines[#deciderLines + 1] = l end end
		return desires, deciderLines, lines(out, "job=creep")[2], after
	end

	local d, dl, e, after = attempt({ { "walk", 0.1 }, { "wait", 0.5 }, { "swing", 0.7 } }, { 1.0, { success = true, message = "end=0" } })
	check("hard: the hold is HARD in every phase, with the creep due in 2 s, and the decider's line says hs=hard only", d[1] == D.HARD and d[2] == D.HARD and d[3] == D.HARD and #dl == 1 and dl[1]:find("hs=hard", 1, true), table.concat(d, " ") .. " " .. table.concat(dl, " | "))
	check("end line: seconds per phase and the swing order", approx(field(e, "pw"), 0.4) and approx(field(e, "pq"), 0.2) and approx(field(e, "ps"), 0.3) and approx(field(e, "so"), 0.7), tostring(e))

	d, dl, e, after = attempt({ { "walk", 0.1 } }, { 0.6, { success = false, reason = "preempted", message = "mode=5" } })
	check("cut while walking: only pw is spent and no swing order is recorded", approx(field(e, "pw"), 0.5) and approx(field(e, "pq"), 0) and approx(field(e, "ps"), 0) and field(e, "so") == "-1", tostring(e))
	check("control: once the attempt has ended the row no longer holds and farm's own desire is returned", after == 0.123, tostring(after))
end

do -- the early go: a creep past the walk plus one cycle but inside the walk plus EarlyLead
	local function approx(s, v) return s ~= nil and math.abs(tonumber(s) - v) < 0.011 end
	-- A creep 640 away (a 1.5 s walk at 300 to the 190 reach) due in 2.8 s: past the walk plus a 1 s cycle (2.5), inside the walk plus 3 s.
	local function early(due)
		local w = world()
		w.core.range, w.core.speed, w.core.spa = 150, 300, 1.0
		local c = ranged(640)
		w.targets = { target(c, { walk = 1.5, due = due }) }
		return w, readThenClose(w, { c })
	end
	local w, out = early(2.8)
	check("early go: due 2.8 with a 1.5 s walk goes, and its start line names the lead in force", w.starts == 1 and approx(field(lines(out, "phase=start")[1], "ld"), 3), tostring(w.starts))
	w, out = early(1.0)
	local ch = lines(out, "kind=creep")
	check("control: the early lead does not waive the on-time check: due 1.0 against a 1.5 s walk is refused notime_new", w.starts == 0 and field(ch[1], "why") == "notime_new", table.concat(ch, " | "))

	-- The row's step gaps: another mode having the hero between steps is counted, and a creep whose attempt ended is not tried again.
	local function start(due)
		local w2 = world()
		w2.core.range, w2.core.speed, w2.core.spa = 150, 300, 1.0
		w2.c = ranged(170)
		w2.targets = { target(w2.c, { walk = 0, due = due }) }
		w2.out = {}
		w2.cap = function(fn) for _, l in ipairs(capture(fn)) do w2.out[#w2.out + 1] = l end end
		w2.cap(function() w2.CO.Shadow(w2.core) end)
		w2.t0 = T
		return w2
	end
	local function read(w2, dt, due)
		T = w2.t0 + dt
		w2.targets = { target(w2.c, { walk = 0, due = due }) }
		w2.cap(function() w2.CO.Shadow(w2.core) end)
	end
	local function step(w2, dt)
		T = w2.t0 + dt
		w2.CR.ROW.step(w2.core)
	end

	w = start(2.0)
	step(w, 0.1)
	step(w, 0.2)
	step(w, 1.2)
	read(w, 1.3, 1.0)
	local kept = holds(w)
	T = w.t0 + 1.5
	w.cap(function() w.onEnd({ success = true, message = "end=0" }) end)
	local e = lines(w.out, "phase=end")[1]
	check("taken during the walk and back: the attempt continues; the end line counts the time taken", kept and field(e, "tk") == "1" and approx(field(e, "tks"), 1.0), tostring(e))

	w = start(0.3)
	w.cap(function() w.onEnd({ success = false, reason = "timeout", message = "w=1.00 why=wait" }) end)
	local starts = w.starts
	read(w, 2.0, 2.0)
	check("an attempt that ended spends the creep's one try", w.starts == starts, tostring(w.starts))
end

do -- the decider has let the hero go to stock's retreat (an attempt's hold met a retreat that leads): a creep read then is not taken
	local w = world()
	local c, d = ranged(300), ranged(320)
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	capture(function() w.CO.Shadow(w.core) end)
	local D = package.loaded["bots/FunLib/humaniser/decider"]
	D.NoteDesire(w.core, "retreat", 0.9)
	D.Host(w.core, function() return 0 end)()
	local let = D.LetGo(w.core)
	w.onEnd({ success = false, reason = "preempted" })
	T = T + 0.1
	w.targets = { target(d, { walk = 0.3, due = 0.5 }) }
	capture(function() w.CO.Shadow(w.core) end)
	check("let go: the decider yields to retreat, and the next creep read starts nothing", let == true and w.starts == 1, tostring(let) .. " " .. w.starts)
end

do -- not yet about to come due, then due: waits, then goes on the same creep
	local w = world()
	local c = ranged()
	local out = capture(function()
		w.targets = { target(c, { walk = 0.5, due = 3.6 }) } -- due past walk + the 3 s lead
		w.CO.Shadow(w.core)
		local early = w.starts
		T = T + 0.1
		w.targets = { target(c, { walk = 0.4, due = 2.0 }) }
		w.CO.Shadow(w.core)
		check("early: nothing started on the first read", early == 0, tostring(early))
	end)
	check("then due: the attempt starts", w.starts == 1, tostring(w.starts))
end

do -- the cells: a long free walk goes; a covered long walk, an out-damaging enemy, our tower's range, a melee creep do not
	local function case(name, setup, want)
		local w = world()
		local c = ranged(900)
		local t = { walk = 2.0, due = 2.2, dies = 4 }
		setup(w, c, t)
		w.targets = { target(c, t) }
		local ch = lines(readThenClose(w, { c }), "kind=creep")
		local got = w.starts == 1 and "go" or field(ch[1], "why")
		check("cell: " .. name .. " -> " .. want, got == want, tostring(got) .. " | " .. table.concat(ch, " | "))
	end
	case("a 2 s walk with no enemy hero", function() end, "go")
	case("a 2 s walk to a spot an enemy hero's range covers", function()
		local foe = MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(700, -5000) })
		foe.dmg, foe.range, foe.spa = 20, 550, 1.7
	end, "covered")
	case("an enemy hero in range of the creep that hits harder", function(_, c, t)
		t.walk, t.due = 0, 0.2
		c.loc = Vector(300, -5000)
		local foe = MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(700, -5000) })
		foe.dmg, foe.range, foe.spa = 90, 600, 1.7
	end, "outdmg")
	case("inside our tower's range", function(_, c)
		local tw = MakeLaneTowers()[2][dota.Tower.Bot1]
		tw.loc = c.loc
		TOWERS_W[2] = { [dota.Tower.Bot1] = tw }
	end, "tower")
	-- The race: a melee enemy 800 from the creep reaches its own range of it in about 2.0 s, before the creep is due (2.2 s).
	local function foeAt(x, dmg)
		return function()
			local foe = MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(x, -5000) })
			foe.dmg, foe.range, foe.spa = dmg, 150, 1.4
		end
	end
	case("a 2 s walk with an enemy that can reach the creep first, hitting as hard", foeAt(1700, 55), "race")
	case("control: the same enemy hitting softer", foeAt(1700, 40), "go")
	case("control: the same enemy too far to reach it before it is due", foeAt(2400, 55), "go")
	case("control: in range, the enemy as close does not stop the swing", function(w, c, t)
		t.walk, t.due = 0, 0.3
		c.loc = Vector(300, -5000)
		foeAt(500, 55)()
	end, "go")
	case("a melee creep", function(_, c) c.name = "npc_dota_creep_badguys_melee" end, "kind")
	case("their deny of our creep", function(_, c, t) t.kind = "deny" end, "kind")
	case("a walk it cannot make before the creep dies", function(_, _, t) t.dies = 2.1 end, "late")
end

do -- the under-tower hit (Ours.TowerCreeps, slice oha-tower-creeps): a creep of any kind inside our tower's range is the core's
	local MELEE = "npc_dota_creep_badguys_melee"
	local function under(o, name, tower)
		local w = world(o)
		local c = ranged(900)
		c.name = name
		if tower then
			local tw = MakeLaneTowers()[2][dota.Tower.Bot1]
			tw.loc = c.loc
			TOWERS_W[2] = { [dota.Tower.Bot1] = tw }
			if tower == "attacking" then
				-- 40 HP under a tower hitting for 80: the creep is within the hero's own hit just before the killing shot.
				c.hp, tw.dmg, tw.target = 40, 80, c
			end
		end
		w.targets = { target(c, { walk = 2.0, due = 2.2, dies = 4 }) }
		local ch = lines(readThenClose(w, { c }), "kind=creep")
		return w, field(ch[1], "why"), table.concat(ch, " | ")
	end
	local w, why, ch = under({ tower = true }, MELEE, "attacking")
	check("tower creeps on: a melee creep inside our tower's range that the tower attacks is a last hit and goes", w.starts == 1 and w.CR.KindOf(w.core, "lasthit", "m", true) == "lh", tostring(w.starts) .. " | " .. ch)
	w, why, ch = under({ tower = true }, MELEE, false)
	check("tower creeps on, control: the same melee creep outside the tower's range is refused kind", w.starts == 0 and why == "kind", ch)
	w, why, ch = under({ tower = false }, RANGED, true)
	check("tower creeps off: a ranged creep inside our tower's range is still refused tower", w.starts == 0 and why == "tower", ch)
	w, why, ch = under({ tower = false }, MELEE, true)
	check("tower creeps off: a melee creep inside our tower's range is refused kind", w.starts == 0 and why == "kind", ch)
end

do -- the leftover rule (Ours.TowerCreeps, creep_row Verdict): the pure verdict
	local V = world({ tower = true }).CR.Verdict
	local function vd(...) local r = V(...) return r.vd, r.shots, r.leftover, r.need end
	local a, s, l = vd(550, 80, 72, 72, 1.5, 0, 1)
	check("verdict: a leftover within one lowest hit waits (550 HP, tower 80, hit 72: 70 left before the killing shot)", a == "wait" and s == 6 and l == 70, a .. s .. l)
	a, s, l = vd(550, 80, 43, 49, 1.5, 0, 1)
	check("verdict: the same creep under hits of 43 to 49 needs a pre-hit", a == "prehit" and s == 6 and l == 70, a .. s .. l)
	check("verdict: no tower shot left before the kill and one hit does not cover it is none", vd(62, 80, 43, 49, 1.5, 0, 1) == "none")
	check("verdict: a leftover between the lowest and highest hit is left to the verb, not pre-hit", vd(530, 80, 43, 60, 1.5, 0, 1) == "wait" and vd(530, 80, 43, 49, 1.5, 0, 1) == "prehit")
	a, s, l, n = vd(760, 130, 40, 45, 1.5, 0, 1)
	check("verdict: a leftover of 110 needs two pre-hits when there is time for two", a == "prehit" and l == 110 and n == 2, a .. l .. n)
	check("verdict: two pre-hits with the tower's shots too quick for two attack cycles is none", vd(760, 130, 40, 45, 0.3, 0, 1) == "none")
	check("verdict: the walk to the first attack counts against the time", vd(550, 80, 43, 49, 1.0, 5.5, 1) == "none" and vd(550, 80, 43, 49, 1.0, 5, 1) == "prehit")
	check("verdict: no shot before the killing one is none whatever the tower's period", vd(110, 130, 40, 45, 100, 0, 1) == "none")
	check("verdict: a leftover past three lowest hits is none", vd(550, 200, 40, 45, 1.5, 0, 1) == "none")
end

do -- the leftover rule in the row: the pre-hit, the claim, the controls
	local MELEE = "npc_dota_creep_badguys_melee"
	local function gen(fn) return { ____coroutine = coroutine.create(fn) } end
	-- o.hp the creep's HP, o.attack what the tower attacks (default the creep, false none), o.mate an own creep attacking it, o.on the switch,
	-- o.stay Ours.TowerStay.
	local function towered(o)
		local w = world({ tower = o.on ~= false, stay = o.stay })
		local c = MakeCreep({ team = 3, x = 900, y = -5000, hp = o.hp or 550, name = MELEE })
		local tw = MakeLaneTowers()[2][dota.Tower.Bot1]
		tw.loc, tw.dmg, tw.spa = c.loc, 80, 1.0
		tw.target = o.attack == nil and c or o.attack or nil
		tw.targetReads = 0
		tw.GetAttackTarget = function(self) self.targetReads = self.targetReads + 1 return self.target end
		TOWERS_W[2] = { [dota.Tower.Bot1] = tw }
		w.core.dmg, w.core.spa = 46, 1.0
		w.core.GetBaseDamageVariance = function() return 3 end
		if o.mate then MakeCreep({ team = 2, x = 850, y = -5000, hp = 300, target = c }) end
		local V = w.CR.Verdict
		local real = package.loaded["bots/FunLib/humaniser/tasks"].ForOurs.Verbs
		package.loaded["bots/FunLib/humaniser/tasks"].ForOurs.Verbs = function()
			local v = real()
			v.ownHitTime = function() return 0.3 end
			return v
		end
		w.targets = { target(c, { walk = 1.0, due = o.due or 5, dies = 8 }) }
		w.tower, w.creep = tw, c
		w.order = {}
		w.ctx = {
			now = function() return T end,
			fail = function(r, m) return { success = false, reason = r, message = m } end,
			attackAndConfirm = function(pick, opts)
				return gen(function()
					table.insert(w.order, "attack")
					w.attacked = pick()
					w.prehitOpts = opts
					c.hp = c.hp - 46
					return { success = true, reason = "ok" }
				end)
			end,
			lastHit = function(opts)
				return gen(function()
					table.insert(w.order, "lasthit")
					w.lhOpts = opts
					return { success = true, reason = "ok" }
				end)
			end,
		}
		-- Runs the attempt's body to its end, the clock moving a read's step (0.1 s) at each frame.
		w.drive = function()
			local co = w.body(w.ctx).____coroutine
			for _ = 1, 60 do
				local ok, v = coroutine.resume(co)
				if not ok then error(v, 0) end
				if coroutine.status(co) == "dead" then return v end
				T = T + 0.1
			end
		end
		return w, V
	end

	local w = towered({})
	local out = capture(function()
		w.CO.Shadow(w.core)
		w.res = w.drive()
		w.onEnd(w.res)
	end)
	local jobs = lines(out, "job=creep")
	check("leftover: a fresh melee creep the tower attacks, killable by one pre-hit, is gone for at once", w.starts == 1 and field(jobs[1], "vd") == "prehit", w.starts .. " | " .. table.concat(out, " | "))
	check("leftover: one plain attack on the creep, then the last hit on the same creep", table.concat(w.order, ",") == "attack,lasthit" and w.attacked == w.creep and w.lhOpts.target == w.creep and w.prehitOpts.aggroConfirms == false, table.concat(w.order, ","))
	check("leftover: the attack order is cancelled after the pre-hit so the hero does not swing again", #ActionsOf(1, "MoveToLocation") == 1)
	check("leftover: the start line has the leftover, the tower's damage, the shots and the verdict; the end line the pre-hits", field(jobs[1], "lf") == "70" and field(jobs[1], "tT") == "80" and field(jobs[1], "ts") == "6" and field(jobs[2], "ph") == "1", table.concat(jobs, " | "))

	w = towered({ mate = true })
	local ch = lines(capture(function() w.CO.Shadow(w.core) end), "kind=creep")
	check("leftover: one of our creeps attacking it blocks the pre-hit, reason mates", w.starts == 0, w.starts .. " | " .. table.concat(ch, " | "))
	w = towered({ mate = true })
	ch = lines(readThenClose(w, { w.creep }), "kind=creep")
	check("leftover: the mates refusal is on the creep's line", field(ch[1], "why") == "mates", table.concat(ch, " | "))

	w = towered({ attack = false })
	ch = lines(readThenClose(w, { w.creep }), "kind=creep")
	check("leftover: a melee creep in our tower's range that the tower is not attacking is refused notarget", w.starts == 0 and field(ch[1], "why") == "notarget", w.starts .. " | " .. table.concat(ch, " | "))

	w = towered({ hp = 62 })
	ch = lines(readThenClose(w, { w.creep }), "kind=creep")
	check("leftover: a creep no pre-hit makes killable is refused nowindow", w.starts == 0 and field(ch[1], "why") == "nowindow", w.starts .. " | " .. table.concat(ch, " | "))

	-- A running attempt: the verdict was `wait` at the go (leftover within the hero's hit), so the body goes straight to the last hit.
	w = towered({ hp = 40, due = 1.2 })
	out = capture(function() w.CO.Shadow(w.core) w.drive() end)
	local o = w.lhOpts
	local claim = claimApi()
	check("leftover: a wait verdict starts the attempt and goes straight to the last hit", w.starts == 1 and table.concat(w.order, ",") == "lasthit" and claim.HeldBy(1) ~= nil, table.concat(w.order, ","))
	check("leftover: while the verdict holds the attempt is not interrupted", o.interruptIf() == false)
	w.tower.target = nil
	check("leftover: the tower leaving the creep before a swing interrupts the attempt", o.interruptIf() == true)
	out = capture(function() w.onEnd({ success = false, reason = "interrupted" }) end)
	check("leftover: the claim is released at that end", claim.HeldBy(1) == nil and field(lines(out, "phase=end")[1], "cl") == "1", table.concat(out, " | "))
	w = towered({ hp = 40, due = 1.2 })
	capture(function() w.CO.Shadow(w.core) w.drive() end)
	o = w.lhOpts
	o.onPhase("swing", T)
	w.tower.target = nil
	check("leftover: an attempt whose swing is ordered is not interrupted", o.interruptIf() == false)

	-- The tower is still on the creep but the verdict turns none (more HP than any pre-hit can bring into a hit's reach): the attempt gives up.
	w = towered({ hp = 40, due = 1.2 })
	capture(function() w.CO.Shadow(w.core) w.drive() end)
	o = w.lhOpts
	check("leftover: a wait verdict that holds does not give the attempt up", o.interruptIf() == false and w.tower.target == w.creep)
	w.creep.hp = 62
	check("leftover: the verdict turning none with the tower still on the creep interrupts the attempt", o.interruptIf() == true and w.tower.target == w.creep)
	out = capture(function() w.onEnd({ success = false, reason = "interrupted" }) end)
	check("leftover: that end line says why it was given up, tl=nowindow", field(lines(out, "phase=end")[1], "tl") == "nowindow", table.concat(out, " | "))

	-- The third pre-hit is refused: two ordered, the creep's HP unchanged by them, the verdict still wants a pre-hit.
	w = towered({})
	w.ctx.attackAndConfirm = function(pick, opts)
		return gen(function()
			table.insert(w.order, "attack")
			return { success = true, reason = "ok" }
		end)
	end
	out = capture(function() w.CO.Shadow(w.core) w.res = w.drive() w.onEnd(w.res) end)
	check("leftover: a third pre-hit becomes none: two attacks, no last hit, the attempt ends interrupted", table.concat(w.order, ",") == "attack,attack" and w.res ~= nil and w.res.success == false and w.res.reason == "interrupted" and w.res.message == "nowindow", table.concat(w.order, ",") .. " | " .. tostring(w.res and w.res.message))
	check("leftover: the end line counts the two pre-hits", field(lines(out, "phase=end")[1], "ph") == "2", table.concat(out, " | "))

	-- A tower that is dead: the pre-hit's interrupt and the running attempt's both read it as the tower leaving the creep.
	w = towered({})
	capture(function() w.CO.Shadow(w.core) w.drive() end)
	check("leftover: a live tower on the creep does not interrupt the pre-hit", w.prehitOpts.interruptIf() == false)
	w.tower.alive = false
	check("leftover: a dead tower interrupts the pre-hit, even with its target still the creep", w.prehitOpts.interruptIf() == true and w.tower.target == w.creep)
	out = capture(function() w.onEnd({ success = false, reason = "interrupted" }) end)
	check("leftover: the pre-hit's end line says tl=tgt", field(lines(out, "phase=end")[1], "tl") == "tgt", table.concat(out, " | "))
	w = towered({ hp = 40, due = 1.2 })
	capture(function() w.CO.Shadow(w.core) w.drive() end)
	w.tower.alive = false
	check("leftover: a dead tower interrupts the running attempt before a swing", w.lhOpts.interruptIf() == true)
	out = capture(function() w.onEnd({ success = false, reason = "interrupted" }) end)
	check("leftover: its end line says tl=tgt", field(lines(out, "phase=end")[1], "tl") == "tgt", table.concat(out, " | "))

	-- Ours.TowerStay: the rule's refusal mid-attempt falls through to the plain last hit, noted once on the end line.
	w = towered({ hp = 40, due = 1.2, stay = true })
	capture(function() w.CO.Shadow(w.core) w.drive() end)
	o = w.lhOpts
	w.creep.hp = 62
	T = T + 0.5
	check("stay: the verdict turning none does not interrupt the last hit", o.interruptIf() == false and w.tower.target == w.creep)
	w.tower.target = nil
	check("stay: nor does the tower then leaving the creep", o.interruptIf() == false)
	out = capture(function() w.onEnd({ success = true, reason = "ok" }) end)
	local e = lines(out, "phase=end")[1]
	check("stay: the end line keeps the first refusal, its time from the go, and no creep of ours on it", field(e, "tl") == "nowindow" and tonumber(field(e, "tlt")) == 0.5 and field(e, "tlc") == "0", table.concat(out, " | "))

	local function noDamage(w)
		w.ctx.attackAndConfirm = function()
			return gen(function()
				table.insert(w.order, "attack")
				return { success = true, reason = "ok" }
			end)
		end
	end
	w = towered({ stay = true })
	noDamage(w)
	out = capture(function() w.CO.Shadow(w.core) w.res = w.drive() w.onEnd(w.res) end)
	check("stay: a refused third pre-hit falls through to the last hit", table.concat(w.order, ",") == "attack,attack,lasthit" and w.res.success == true, table.concat(w.order, ","))
	check("stay: that end line counts two pre-hits and the refusal", field(lines(out, "phase=end")[1], "ph") == "2" and field(lines(out, "phase=end")[1], "tl") == "nowindow", table.concat(out, " | "))

	w = towered({ stay = true })
	w.ctx.attackAndConfirm = function(_, opts)
		return gen(function()
			table.insert(w.order, "attack")
			w.tower.alive = false
			if opts.interruptIf() then return { success = false, reason = "interrupted" } end
			return { success = true, reason = "ok" }
		end)
	end
	out = capture(function() w.CO.Shadow(w.core) w.res = w.drive() w.onEnd(w.res) end)
	check("stay: the tower falling cuts the pre-hit, then the last hit", table.concat(w.order, ",") == "attack,lasthit" and w.res.success == true, table.concat(w.order, ","))
	check("stay: that end line says tl=tgt", field(lines(out, "phase=end")[1], "tl") == "tgt", table.concat(out, " | "))

	-- Our creep turns onto the creep after the go: the pre-hit is refused (mates). Off, the attempt ends; on, it goes to the last hit.
	for _, stay in ipairs({ false, true }) do
		w = towered({ stay = stay })
		capture(function() w.CO.Shadow(w.core) end)
		MakeCreep({ team = 2, x = 850, y = -5000, hp = 300, target = w.creep })
		out = capture(function() w.res = w.drive() w.onEnd(w.res) end)
		local tl = field(lines(out, "phase=end")[1], "tl")
		if stay then
			check("stay: our creeps on it after the go skip the pre-hit and go to the last hit, tlc=1", table.concat(w.order, ",") == "lasthit" and w.res.success == true and tl == "mates" and field(lines(out, "phase=end")[1], "tlc") == "1", table.concat(w.order, ",") .. " | " .. tostring(tl))
		else
			check("leftover: our creeps on it after the go end the attempt, tl=mates", #w.order == 0 and w.res.reason == "interrupted" and tl == "mates", table.concat(w.order, ",") .. " | " .. tostring(tl))
		end
	end

	-- The tower turns off the creep after the go, before any pre-hit is ordered. Off, the attempt ends; on, it goes to the last hit.
	for _, stay in ipairs({ false, true }) do
		w = towered({ stay = stay })
		capture(function() w.CO.Shadow(w.core) end)
		w.tower.target = nil
		out = capture(function() w.res = w.drive() w.onEnd(w.res) end)
		local tl = field(lines(out, "phase=end")[1], "tl")
		if stay then
			check("stay: the tower leaving before the pre-hit goes to the last hit, tl=tgt", table.concat(w.order, ",") == "lasthit" and w.res.success == true and tl == "tgt", table.concat(w.order, ",") .. " | " .. tostring(tl))
		else
			check("leftover: the tower leaving before the pre-hit ends the attempt, tl=tgt", #w.order == 0 and w.res.reason == "interrupted" and tl == "tgt", table.concat(w.order, ",") .. " | " .. tostring(tl))
		end
	end

	w = towered({ on = false })
	ch = lines(readThenClose(w, { w.creep }), "kind=creep")
	check("leftover: switch off, a melee creep under our tower is refused kind and the tower's target is not read", w.starts == 0 and field(ch[1], "why") == "kind" and w.tower.targetReads == 0, w.tower.targetReads .. " | " .. table.concat(ch, " | "))
end

do -- something else due where the hero stands: the walk-in gives it up, so the row stays
	local w = world()
	local c = ranged(900)
	local here = MakeCreep({ team = 3, x = 100, y = -5000, hp = 40 })
	w.targets = { target(c, { walk = 2.0, due = 2.2, dies = 4 }), target(here, { walk = 0, due = 1.0, dies = 5 }) }
	local ch = lines(readThenClose(w, { c, here }), "ck=r")
	check("given up: no attempt, why=given", w.starts == 0 and #ch == 1 and field(ch[1], "why") == "given", table.concat(ch, " | "))
end

do -- two claimed creeps: the one closest to due; one attempt a creep
	local w = world()
	local a, b = ranged(300), ranged(320)
	w.targets = { target(a, { walk = 0, due = 0.4 }), target(b, { walk = 0, due = 0.1 }) }
	local first
	capture(function()
		w.CO.Shadow(w.core)
		first = w.starts == 1 and lastHitOpts(w).target or nil
		w.onEnd({ success = false, reason = "timeout" })
		T = T + 0.1
		w.CO.Shadow(w.core)
	end)
	check("two: the first attempt is on b, due first", first == b, tostring(first))
	check("one attempt a creep: after b's ended, the next read went for a", w.starts == 2 and lastHitOpts(w).target == a, tostring(w.starts))
end

do -- off: the read's shadow lines, nothing started
	local w = world({ on = false })
	local c = ranged()
	w.targets = { target(c, { walk = 0, due = 0.2 }) }
	local ch = lines(readThenClose(w, { c }), "kind=creep")
	check("off: no attempt, the shadow line", w.starts == 0 and #ch == 1 and field(ch[1], "src") == "shadow" and field(ch[1], "why") == "off", table.concat(ch, " | "))
end

do -- a support: the trip table does not let it act (and the read does not cover it)
	local w = world({ pos = 5 })
	local c = ranged()
	w.targets = { target(c, { walk = 0, due = 0.2 }) }
	readThenClose(w, { c })
	check("pos 5: no attempt", w.starts == 0, tostring(w.starts))
end

do -- refused by the runner: no hold, why=refused
	local w = world({ refuse = true })
	local c = ranged()
	w.targets = { target(c, { walk = 0, due = 0.2 }) }
	local a
	local ch = lines(capture(function()
		w.CO.Shadow(w.core)
		a = holds(w)
		T = T + 0.1
		kill(c)
		w.targets = {}
		w.CO.Shadow(w.core)
	end), "kind=creep")
	check("refused: no hold, why=refused", a == false and #ch == 1 and field(ch[1], "why") == "refused", table.concat(ch, " | "))
end

do -- the deny: a support denies our own creep of any kind on the same go; the verb is the engine's deny
	local function support(o)
		o.pos = 5
		local w = world(o)
		local c = MakeCreep({ team = 2, x = 300, y = -5000, hp = 60, name = "npc_dota_creep_goodguys_melee" })
		return w, c
	end
	local function verbs(w)
		local called = {}
		-- The verbs return a task body (truthy), as the engine's do.
		w.body({ lastHit = function(opts) called.lastHit = opts return true end, deny = function(opts) called.deny = opts return true end })
		return called
	end
	local w, c = support({ deny = true, on = false })
	w.targets = { target(c, { kind = "deny", walk = 0.3, due = 0.5 }) }
	local ch = lines(readThenClose(w, { c }), "kind=creep")
	local called = w.starts == 1 and verbs(w) or {}
	check("deny: a support starts one on a due melee creep of ours, calling deny and not lastHit", called.deny ~= nil and called.deny.target == c and called.lastHit == nil, tostring(w.starts))
	check("deny: the go line reads go=1", #ch == 1 and field(ch[1], "go") == "1", table.concat(ch, " | "))

	w, c = support({ deny = true, on = false })
	w.targets = { target(c, { kind = "deny", walk = 0.3, due = 0.5 }) }
	local jobs = lines(capture(function() w.CO.Shadow(w.core) w.onEnd({ success = true }) end), "job=creep")
	check("deny: the job lines carry k=dn", #jobs == 2 and field(jobs[1], "k") == "dn" and field(jobs[2], "k") == "dn", table.concat(jobs, " | "))

	w, c = world({ pos = 2 }), nil
	local rc = ranged()
	w.targets = { target(rc, { walk = 0.3, due = 0.5 }) }
	jobs = lines(capture(function() w.CO.Shadow(w.core) w.onEnd({ success = true }) end), "job=creep")
	check("deny: a last hit's job lines carry k=lh", #jobs == 2 and field(jobs[1], "k") == "lh" and field(jobs[2], "k") == "lh", table.concat(jobs, " | "))

	w, c = support({ deny = false, on = false })
	w.targets = { target(c, { kind = "deny", walk = 0.3, due = 0.5 }) }
	readThenClose(w, { c })
	check("deny off: the same support starts nothing", w.starts == 0, tostring(w.starts))

	w, c = support({ deny = true, on = true })
	local rcreep = ranged()
	w.targets = { target(rcreep, { walk = 0, due = 0.2 }) }
	ch = lines(readThenClose(w, { rcreep }), "kind=creep")
	check("a support's last hit of their ranged creep is refused with kind, LaneCreeps on", w.starts == 0 and field(ch[1], "why") == "kind", table.concat(ch, " | "))

	w, c = support({ deny = true, on = false })
	local tw = MakeLaneTowers()[2][dota.Tower.Bot1]
	tw.loc = c.loc
	TOWERS_W[2] = { [dota.Tower.Bot1] = tw }
	w.targets = { target(c, { kind = "deny", walk = 0, due = 0.3 }) }
	ch = lines(readThenClose(w, { c }), "kind=creep")
	check("deny inside our tower's range: not refused for tower", w.starts == 1, tostring(w.starts) .. " | " .. table.concat(ch, " | "))

	w, c = support({ deny = true, on = false })
	local melee = MakeCreep({ team = 2, x = 900, y = -5000, hp = 60, name = "npc_dota_creep_goodguys_melee" })
	local near = MakeCreep({ team = 3, x = 100, y = -5000, hp = 40 })
	w.targets = { target(melee, { kind = "deny", walk = 2.0, due = 2.2, dies = 4 }), target(near, { walk = 0, due = 1.0, dies = 5 }) }
	readThenClose(w, { melee, near })
	check("deny: another target due where the support stands does not refuse the walk-in (no given)", w.starts == 1, tostring(w.starts))
end

do -- another task running for the hero (a pull or stack) is not replaced by an attempt
	local function support(running)
		local w = world({ pos = 5, deny = true, on = false })
		w.running = running
		local c = MakeCreep({ team = 2, x = 300, y = -5000, hp = 60, name = "npc_dota_creep_goodguys_melee" })
		w.targets = { target(c, { kind = "deny", walk = 0.3, due = 0.5 }) }
		return w, lines(readThenClose(w, { c }), "kind=creep")
	end
	local w, ch = support({ name = "pull" })
	check("row: a support with a pull running starts no deny and notes row", w.starts == 0 and #ch == 1 and field(ch[1], "why") == "row", table.concat(ch, " | "))
	w, ch = support(nil)
	check("control: the same support with no task running starts the deny", w.starts == 1 and field(ch[1], "go") == "1", tostring(w.starts))
end

do -- the read's go is offered to the decider, which begins the row in the same call: its line at the read names the creep
	local w = world()
	local c = ranged()
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	local out = capture(function() w.CO.Shadow(w.core) end)
	local dl = lines(out, "kind=decider")
	local start = lines(out, "phase=start")[1]
	check("offer: one start at the read, begun by the decider", w.starts == 1 and #dl == 1 and field(dl[1], "beg") == "creep" and field(dl[1], "held") == "creep", table.concat(dl, " | "))
	check("offer: the line's target is the started creep", start ~= nil and field(dl[1], "btgt") == "creep:" .. field(start, "cid"), tostring(dl[1]))
end

do -- Ours.FightFirst: the decider refuses the start while the hero is in a fight; the creep is noted `fight`, keeps no claim and
	-- no `tried`, and goes at a later read once the fight is over (slice oha-no-start-over-fight)
	local function run(flag)
		local w = world()
		local O = package.loaded["bots/FunLib/custom_loader"].Ours
		O.FightFirst = flag
		local c = ranged()
		w.targets = { target(c, { walk = 0.3, due = 1.4, dies = 3 }) }
		local first, starts0
		local out = capture(function()
			w.core.mode = 2 -- attack
			w.CO.Shadow(w.core)
			starts0 = w.starts
			first = package.loaded["bots/FunLib/humaniser/decider"].Refusal(w.core, "creep")
			T = T + 0.3
			w.core.mode = 1 -- laning
			w.core.target = c
			w.targets = { target(c, { walk = 0.3, due = 1.1, dies = 3 }) }
			w.CO.Shadow(w.core)
		end)
		O.FightFirst = nil
		return w, starts0, out, first
	end
	local w, starts0, out, first = run(true)
	local start = lines(out, "phase=start")[1]
	local ref = lines(out, "ref=creep")
	check("fight: no start in attack; the start goes at the next read out of it", starts0 == 0 and w.starts == 1, starts0 .. " " .. w.starts)
	check("fight: the row read the refusal itself (none left)", first == nil, tostring(first))
	check("fight: the start line says the fight held it, and from which mode", start ~= nil and field(start, "hw") == "fight" and field(start, "hm") == "attack",
		tostring(start))
	check("fight: one refusal line, naming the creep", #ref == 1 and field(ref[1], "why") == "fight" and field(ref[1], "bfrom") == "attack"
		and start ~= nil and field(ref[1], "btgt") == "creep:" .. field(start, "cid"), table.concat(ref, " | "))
	local w2, starts2 = run(false)
	check("control, flag off: the start goes in attack", starts2 == 1 and w2.starts == 1, tostring(starts2))
end

do -- a deny's start is refused while a hero hit the hero in the last second; the creep is noted
	-- with the reason, keeps no claim and no `tried`, and goes at a later read once the second has passed. A last hit is not guarded.
	local function read(o)
		local w = world({ pos = o.pos, deny = true, on = not o.deny })
		local c = o.deny and MakeCreep({ team = 2, x = 300, y = -5000, hp = 60, name = "npc_dota_creep_goodguys_melee" }) or ranged()
		local function tgt(due) return target(c, { kind = o.deny and "deny" or nil, walk = 0.3, due = due, dies = 3 }) end
		w.targets = { tgt(0.5) }
		w.core.heroHitAt = T - 0.2
		local starts0, held
		local out = capture(function()
			w.CO.Shadow(w.core)
			starts0 = w.starts
			held = claimApi().HeldBy(1)
			T = T + 1.3
			w.targets = { tgt(0.4) }
			w.CO.Shadow(w.core)
		end)
		return w, starts0, out, held
	end
	local w, starts0, out, held = read({ pos = 5, deny = true })
	local ref = lines(out, "ref=creep")
	local start = lines(out, "phase=start")[1]
	check("guard: a hit deny is not started; it goes at the read after the second", starts0 == 0 and w.starts == 1, starts0 .. " " .. w.starts)
	check("guard: the start line says the hit held it, and no claim was left", start ~= nil and field(start, "hw") == "hit" and held == nil, tostring(start))
	check("guard: one refusal line, `hit`", #ref == 1 and field(ref[1], "why") == "hit", table.concat(ref, " | "))
	local w3, starts3 = read({ pos = 2, deny = false })
	check("guard: a last hit is not guarded and starts under the same hit", starts3 == 1, tostring(starts3))
end

-- The creep claim (claims.ts, Reads.claims): the decider takes it after the row's begin and releases it at every end of the task.
local function claimOf(pid, cid) for _, c in ipairs(claimApi().ClaimsOn(cid)) do if c.pid == pid then return c end end end

do -- a started attempt holds the claim until the task ends, whatever the end
	local ends = {
		{ "landed", { success = true } },
		{ "cut", { success = false, reason = "timeout" } },
		{ "taken by another mode", { success = false, reason = "preempted" } },
	}
	for _, e in ipairs(ends) do
		local w = world()
		local c = ranged()
		w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
		local out = capture(function() w.CO.Shadow(w.core) end)
		local cid = tonumber(field(lines(out, "phase=start")[1], "cid"))
		local Claim = claimApi()
		local held = claimOf(1, cid)
		check("claim " .. e[1] .. ": held while the task runs, with the hero's rank and the due time", held ~= nil and held.rank == 60 and held.k == "lh" and near(held.due, 100.5) and Claim.HeldBy(1) == cid, tostring(held))
		local out2 = capture(function() w.onEnd(e[2]) end)
		check("claim " .. e[1] .. ": released at the end, which the end line says", claimOf(1, cid) == nil and Claim.HeldBy(1) == nil and field(lines(out2, "phase=end")[1], "cl") == "1", table.concat(out2, " | "))
	end
end

do -- the runner refusing the start leaves no claim; the verb's phase is on the claim
	local w = world({ refuse = true })
	local c = ranged()
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	capture(function() w.CO.Shadow(w.core) end)
	check("claim: a refused start takes none", claimApi().HeldBy(1) == nil)

	w = world()
	c = ranged()
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	local out = capture(function() w.CO.Shadow(w.core) end)
	local cid = tonumber(field(lines(out, "phase=start")[1], "cid"))
	local before = claimOf(1, cid).phase
	lastHitOpts(w).onPhase("wait", 100.2)
	check("claim: the verb's phase is carried on it", before == nil and claimOf(1, cid).phase == "wait")
end

do -- two heroes on one creep: both hold, the second sees the first, one release leaves the other
	local Claim = claimApi()
	world()
	local o1 = Claim.Take(7, { pid = 1, rank = 60, k = "lh", due = 10 })
	local o2 = Claim.Take(7, { pid = 2, rank = 60, k = "lh", due = 10.2 })
	check("two claims: the second names the first as already on the creep", #o1 == 0 and #o2 == 1 and o2[1] == 1)
	Claim.Release(1)
	local left = Claim.ClaimsOn(7)
	check("two claims: releasing one leaves the other", #left == 1 and left[1].pid == 2)
	Claim.Release(2)
	check("two claims: the last release frees the creep", #Claim.ClaimsOn(7) == 0)
end

do -- a hero's answer on a creep is dropped once a read no longer lists it
	local Claim = claimApi()
	world()
	Claim.Touch(1, { 5, 6 }, 100)[5].why = "race"
	Claim.Touch(1, { 5 }, 100.2)
	check("answers: the creep still listed keeps its answer, the one gone is dropped", Claim.AnswerOf(1, 5).why == "race" and Claim.AnswerOf(1, 6) == nil)
end

do -- a support is covered by the read but does not act with the deny switch off
	local w = world({ deny = false })
	w.core.pos = 4
	local c = MakeCreep({ team = 2, x = 300, y = -5000, hp = 80, name = "npc_dota_creep_goodguys_melee" })
	w.targets = { target(c, { walk = 0.3, due = 0.5, kind = "deny" }) }
	local ch = lines(capture(function() w.CO.Shadow(w.core) T = T + 0.1 kill(c) w.targets = {} w.CO.Shadow(w.core) end), "kind=creep")
	check("support: a shadow line with go=0 why=off, and no task started", #ch == 1 and field(ch[1], "src") == "shadow" and field(ch[1], "go") == "0" and field(ch[1], "why") == "off" and w.starts == 0, table.concat(ch, " | "))
end

-- Supports' last hit (Ours.SupportCreeps, slice oha-support-creeps). The task runner stub is one for all heroes, so a test frees it between heroes.
local function addSupport(o)
	o = o or {}
	local u = MakeUnit({ pid = o.pid or 5, team = 2, bot = o.bot ~= false, loc = Vector(0, -5000), hp = 600, maxhp = 600 })
	u.pos, u.lane = o.pos or 4, o.lane or Lane.Bot
	return u
end
local function cidOf(c) return package.loaded["bots/FunLib/humaniser/telemetry"].CreepId(c) end
local function readOf(w, unit, c)
	local out = capture(function() w.CO.Shadow(unit) T = T + 0.1 kill(c) w.targets = {} w.CO.Shadow(unit) end)
	return lines(out, "kind=creep")
end

do -- the free rule: claimed, human, wait, refused, and a core is never asked
	local w = world({ support = true })
	local Claim = claimApi()
	local sup = addSupport()
	check("free: a creep nobody lower has on offer is free", w.CR.FreeFor(sup, 77, T) == nil)
	Claim.Take(1, { pid = 1, rank = 60, k = "lh", due = 1 })
	check("free: a lower-cell hero's claim on another creep does not hold this one", w.CR.FreeFor(sup, 77, T) == nil)
	Claim.Release(1)
	Claim.Take(77, { pid = 1, rank = 60, k = "lh", due = 1 })
	check("free: a lower-cell hero's claim on it is `claimed`", w.CR.FreeFor(sup, 77, T) == "claimed")
	Claim.Release(1)
	Claim.Touch(1, { 77 }, T)
	check("free: on the core's offer with no refusal yet is `wait`", w.CR.FreeFor(sup, 77, T) == "wait")
	check("free: an answer the core stopped touching is not an offer", w.CR.FreeFor(sup, 77, T + 2) == nil)
	Claim.AnswerOf(1, 77).why = "race"
	check("free: once the core refuses it, free", w.CR.FreeFor(sup, 77, T) == nil)
	Claim.Take(77, { pid = 5, rank = 70, k = "lh", due = 1 })
	Claim.Touch(5, { 77 }, T)
	check("free: a core is never held by a support's claim or answer", w.CR.FreeFor(w.core, 77, T) == nil)
	Claim.Release(5)
	local human = addSupport({ pid = 3, pos = 3, bot = false })
	check("free: a human in the lane with a lower cell is `human`, a refusal of its cannot be read", w.CR.FreeFor(sup, 77, T) == "human")
	human.lane = Lane.Top
	check("free: a human in another lane does not freeze this one", w.CR.FreeFor(sup, 77, T) == nil)
	addSupport({ pid = 4, pos = 5 })
	Claim.Touch(4, { 77 }, T)
	Claim.Take(77, { pid = 4, rank = 70, k = "lh", due = 1 })
	check("free: a hero of the same cell never waits for or holds this one", w.CR.FreeFor(sup, 77, T) == nil)
end

do -- the row: the control (the core has it on offer, not refused), the core refusing, the switch off
	local w = world({ support = true })
	local Claim = claimApi()
	local sup = addSupport()
	local c = ranged()
	local cid = cidOf(c)
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	Claim.Touch(1, { cid }, T)
	local ch = readOf(w, sup, c)
	check("support: the core has it on offer and has not refused: no task, the line reads `wait`", w.starts == 0 and #ch >= 1 and field(ch[1], "why") == "wait", table.concat(ch, " | "))

	w = world({ support = true })
	Claim = claimApi()
	sup = addSupport()
	c = ranged()
	cid = cidOf(c)
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	Claim.Touch(1, { cid }, T)
	Claim.AnswerOf(1, cid).why = "race"
	local out = capture(function() w.CO.Shadow(sup) end)
	local held = claimOf(5, cid)
	check("support: the core refused it: the support goes, k=lh, and takes a claim at its own cell", w.starts == 1 and held ~= nil and held.rank == 70 and field(lines(out, "phase=start")[1], "k") == "lh", table.concat(out, " | "))
end

do -- the switch off: a support gets no last hit, a core keeps its own
	local w = world({ support = false })
	local sup = addSupport()
	check("switch off: a support has no lh kind and the row is off for it", w.CR.KindOf(sup, "lasthit", "r") == nil and not w.CR.On(sup) and w.CR.KindOf(w.core, "lasthit", "r") == "lh")
	w = world({ support = true })
	sup = addSupport()
	check("switch on: the support's kind is lh", w.CR.KindOf(sup, "lasthit", "r") == "lh" and w.CR.On(sup))
end

do -- Ours.TowerCreeps on: the under-tower hit stays a core's; a support takes their ranged creep outside our tower's range only (as audited)
	local w = world({ support = true, tower = true })
	local sup = addSupport()
	check("tower creeps on: a melee creep inside our tower's range is the core's kind, not the support's", w.CR.KindOf(w.core, "lasthit", "m", true) == "lh" and w.CR.KindOf(sup, "lasthit", "m", true) == nil)
	local c = ranged()
	local tw = MakeLaneTowers()[2][dota.Tower.Bot1]
	tw.loc = c.loc
	TOWERS_W[2] = { [dota.Tower.Bot1] = tw }
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	local ch = readOf(w, sup, c)
	check("tower creeps on: a support's ranged creep inside our tower's range is still refused tower", w.starts == 0 and field(ch[1], "why") == "tower", table.concat(ch, " | "))
end

do -- a core's creeps of any kind outside our tower's range (Ours.CoreCreeps, slice oha-core-creeps)
	local MELEE = "npc_dota_creep_badguys_melee"
	-- tower: nil, or "under" (inside our tower's range, not attacked).
	local function melee(o, name, tower)
		local w = world(o)
		local c = ranged(900)
		c.name = name
		if tower == "under" then
			local tw = MakeLaneTowers()[2][dota.Tower.Bot1]
			tw.loc = c.loc
			TOWERS_W[2] = { [dota.Tower.Bot1] = tw }
		end
		w.targets = { target(c, { walk = 2.0, due = 2.2, dies = 4 }) }
		local ch = lines(readThenClose(w, { c }), "kind=creep")
		return w, field(ch[1], "why"), table.concat(ch, " | ")
	end
	local w, why, ch = melee({ core = true }, MELEE)
	check("core creeps on: their melee creep outside our tower's range goes", w.starts == 1 and why == nil, tostring(w.starts) .. " | " .. ch)
	w, why, ch = melee({ core = false }, MELEE)
	check("core creeps off, control: the same creep is refused kind", w.starts == 0 and why == "kind", ch)
	w, why, ch = melee({ core = true, tower = true }, MELEE)
	check("core creeps and tower creeps on: a melee creep outside the tower's range is not notarget", w.starts == 1 and why == nil, tostring(w.starts) .. " | " .. ch)
	w, why, ch = melee({ core = true, tower = true }, MELEE, "under")
	check("core creeps and tower creeps on: inside our tower's range and not attacked is still notarget", w.starts == 0 and why == "notarget", ch)
	w, why, ch = melee({ core = true, tower = false }, MELEE, "under")
	check("core creeps on, tower creeps off: inside our tower's range is kind", w.starts == 0 and why == "kind", ch)

	local KO = world({ core = true }).CR.KindOf
	local core = world({ core = true }).core
	check("core creeps on: a core's melee creep outside our tower is a last hit, with it off it is not",
		KO(core, "lasthit", "m", false) == "lh" and world({ core = false }).CR.KindOf(core, "lasthit", "m", false) == nil)
	local sup = addSupport({ pos = 5 })
	local ws = world({ core = true, support = true })
	check("core creeps on: a support never takes their melee creep, outside or inside our tower", ws.CR.KindOf(sup, "lasthit", "m", false) == nil and ws.CR.KindOf(sup, "lasthit", "m", true) == nil)
	check("core creeps on, tower creeps off: a core's creep inside our tower's range is not a last hit", world({ core = true }).CR.KindOf(core, "lasthit", "m", true) == nil)
	check("core creeps and tower creeps on: a core's creep inside our tower's range is a last hit as before", world({ core = true, tower = true }).CR.KindOf(core, "lasthit", "m", true) == "lh")
end

do -- the start margin (Ours.CoreCreeps, slice oha-core-creeps): a core's plain last hit starts a cycle ahead, the rest on Margin
	local function decider() return package.loaded["bots/FunLib/humaniser/decider"] end
	local function host(w) return decider().Host(w.core, function() return 0.123 end)() end
	local function reserveWorld(o)
		local w = world({ reserve = true, core = o.core, support = o.support })
		w.core.range = 150
		w.core.spa = o.spa or 1.7
		w.c = ranged(100)
		w.targets = { target(w.c, { walk = 0, due = o.due }) }
		w.out = capture(function() w.CO.Shadow(w.core) end)
		return w
	end
	local function sm(o, who, k, tr)
		local w = world({ reserve = true, core = o.core, support = o.support })
		local u = who == "support" and addSupport({ pos = 5 }) or w.core
		u.spa = o.spa or 1.7
		return w.CR.StartMargin(u, k, tr), w.CR.SETTINGS.Margin
	end
	local m, M = sm({ core = true }, "core", "lh", nil)
	check("margin: a core's plain last hit with the switch on takes its attack cycle", near(m, 1.7), tostring(m))
	m = sm({ core = false }, "core", "lh", nil)
	check("margin: with the switch off the same core keeps Margin", near(m, M), tostring(m))
	m = sm({ core = true, support = true }, "support", "lh", nil)
	check("margin: a support with the switch on keeps Margin", near(m, M), tostring(m))
	m = sm({ core = true }, "core", "lh", { v = { vd = "wait" } })
	check("margin: a tower read (wait verdict) keeps Margin", near(m, M), tostring(m))
	m = sm({ core = true }, "core", "dn", nil)
	check("margin: a deny keeps Margin", near(m, M), tostring(m))
	m = sm({ core = true, spa = 0.4 }, "core", "lh", nil)
	check("margin: a cycle shorter than Margin leaves Margin", near(m, M), tostring(m))

	-- 2.0 s spare at the go: more than a round plus Margin (0.92) but not more than a round plus the 1.7 s cycle (2.02).
	local w = reserveWorld({ core = true, due = 2.0 })
	check("margin on: a spare of 2.0 s is within a round plus the cycle, so the attempt starts at the go, not reserved", w.starts == 1, tostring(w.starts))
	local st = lines(w.out, "job=creep")[1]
	check("margin on: the start line carries mg 1.70", field(st, "mg") == "1.700", tostring(st))
	w = reserveWorld({ core = false, due = 2.0 })
	check("margin off, control: the same spare is reserved on Margin", w.starts == 0)

	w = reserveWorld({ core = true, due = 3.0 })
	check("margin on: a spare of 3.0 s is reserved, not started", w.starts == 0 and host(w) == 0.123)
	T = T + 0.9
	check("margin on: 2.1 s spare is more than a round plus the cycle: not yet started", host(w) == 0.123 and w.starts == 0)
	T = T + 0.2
	check("margin on: 1.9 s spare starts the attempt (with Margin it would still wait)", host(w) == decider().HARD and w.starts == 1, tostring(w.starts))
	w = reserveWorld({ core = false, due = 3.0 })
	T = T + 1.1
	check("margin off, control: 1.9 s spare does not start", host(w) == 0.123 and w.starts == 0)
	T = T + 1.0
	check("margin off, control: 0.9 s spare starts on Margin", host(w) == decider().HARD and w.starts == 1)
end

do -- the yield: a lower-cell claim before the swing ends the attempt, with yd=1; after the swing order it does not
	local function supportAttempt()
		local w = world({ support = true })
		local Claim = claimApi()
		local sup = addSupport()
		local c = ranged()
		local cid = cidOf(c)
		w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
		capture(function() w.CO.Shadow(sup) end)
		return w, Claim, cid, lastHitOpts(w)
	end
	local w, Claim, cid, opts = supportAttempt()
	check("yield: no lower-cell claim, the attempt goes on", opts.interruptIf() == false)
	Claim.Take(cid, { pid = 1, rank = 60, k = "lh", due = 1 })
	check("yield: a core takes a claim on the creep before the swing: the attempt ends", opts.interruptIf() == true)
	local out = capture(function() w.onEnd({ success = false, reason = "interrupted" }) end)
	check("yield: the end line says so", field(lines(out, "phase=end")[1], "yd") == "1", table.concat(out, " | "))

	w, Claim, cid, opts = supportAttempt()
	Claim.Take(cid, { pid = 1, rank = 60, k = "lh", due = 1 })
	opts.onPhase("swing", T)
	check("yield: the swing already ordered, the support keeps it", opts.interruptIf() == false)

	w = world({ support = true })
	Claim = claimApi()
	local c = ranged()
	cid = cidOf(c)
	w.targets = { target(c, { walk = 0.3, due = 0.5 }) }
	capture(function() w.CO.Shadow(w.core) end)
	local copts = lastHitOpts(w)
	Claim.Take(cid, { pid = 5, rank = 70, k = "lh", due = 1 })
	Claim.Take(cid, { pid = 4, rank = 60, k = "lh", due = 1 })
	check("yield: a core never yields to a support, a hero of its own cell never yields to its mate", copts.interruptIf() == false)
end

-- The cast (Ours.CreepSpells, slice oha-creep-spells). A unit-target spell, 75 damage, range 800, cast point 0.3, landing at once; `special`
-- answers a table spell's damage key and the radius keys.
local function spell(o)
	o = o or {}
	return {
		IsNull = function() return false end, GetName = function() return o.name or "test_nuke" end, GetLevel = function() return 1 end,
		IsHidden = function() return false end, IsPassive = function() return false end, IsUltimate = function() return false end,
		IsFullyCastable = function() return true end, GetAbilityDamage = function() return o.dmg or 75 end,
		GetSpecialValueFloat = function(_, k) return (o.special or {})[k] or 0 end, GetBehavior = function() return 8 end,
		GetCastRange = function() return o.range or 800 end, GetCastPoint = function() return 0.3 end, GetManaCost = function() return o.mana or 100 end,
		GetCooldown = function() return 8 end,
	}
end

-- Their melee creep 300 away with 60 HP (one cast kills it), which a core's attack does not take (the row's kind is their ranged creep):
-- the attack ready in `cd` s and landing 0.3 s after its swing, the creep dying to the others' hits at `dies` s.
local function castWorld(o)
	o = o or {}
	local w = world({ spells = o.spells ~= false, aimed = o.aimed })
	w.cd = o.cd or 0.4
	w.core.mana = o.mana or 300
	w.core.abilities = o.abilities or { [0] = spell() }
	local c = MakeCreep({ team = 3, x = o.x or 300, y = -5000, hp = o.hp or 60 })
	w.targets = { target(c, { walk = o.walk or 0, due = 0, dies = o.dies or 0.5 }) }
	return w, c
end

local function castRead(w, c)
	return capture(function()
		w.CO.Shadow(w.core)
		T = T + 0.1
		kill(c)
		w.targets = {}
		w.CO.Shadow(w.core)
	end)
end

-- Runs the attempt's body to its end against a ctx whose cast records its order and succeeds; the clock moves a frame (0.03 s) each
-- resume and `frame(i)` runs before resume i + 1. Returns the result and the cast's ability and options (nil when no cast was ordered).
local function driveCast(w, frame)
	local got = {}
	local ctx = {
		now = function() return T end,
		fail = function(r, m) return { success = false, reason = r, message = m } end,
		cast = function(a, opts)
			return { ____coroutine = coroutine.create(function() got.a, got.opts = a, opts return { success = true, reason = "ok" } end) }
		end,
	}
	local co = w.body(ctx).____coroutine
	for i = 1, 60 do
		local ok, v = coroutine.resume(co)
		if not ok then error(v, 0) end
		if coroutine.status(co) == "dead" then return v, got end
		T = T + 0.03
		if frame then frame(i) end
	end
	return nil, got
end

do -- the attack's hit lands after the creep dies (on cooldown): the cast goes on the creep, and the lines say so
	local w, c = castWorld()
	local out = castRead(w, c)
	local ch, jobs = lines(out, "kind=creep"), lines(out, "job=creep")
	check("cast: one task started, the row's decision", w.starts == 1, tostring(w.starts))
	local _, got = driveCast(w)
	check("cast: the engine's cast of that spell on the creep", got ~= nil and got.a:GetName() == "test_nuke" and got.opts.target == c, table.concat(out, " | "))
	check("cast: the creep's line reads cg=1 with the cast's attempt id, the attack's refusal kept", #ch == 1 and field(ch[1], "cg") == "1" and field(ch[1], "cw") == nil
		and field(ch[1], "aid") ~= nil and field(ch[1], "go") == "0", table.concat(ch, " | "))
	check("cast: the job start reads k=sp with the spell, its landing and its mana over the reserve", #jobs >= 1 and field(jobs[1], "k") == "sp" and field(jobs[1], "ab") == "test_nuke"
		and field(jobs[1], "al") == "0.300" and field(jobs[1], "am") == "200", table.concat(jobs, " | "))
	local claims = claimApi().ClaimsOn(cidOf(c))
	check("cast: the claim is held as committed (phase swing, so no lower-cell start makes it yield)", #claims == 1 and claims[1].phase == "swing", #claims)
end

do -- the value rule's shadow (slice oha-cast-value-shadow): logged on the creep's line, nothing cast or started that today's rule would not
	local function vline(out) return lines(out, "kind=creep")[1] end

	-- The attack is ready and the creep lives 3 s: today's cast never weighs it. A melee creep in reach, uncontested, gains 37 x 0.31 = 11.5
	-- against 100 mana's bar of 33.
	local w, c = castWorld({ cd = 0, dies = 3 })
	w.core.maxMana = 600
	local out = castRead(w, c)
	local l = vline(out)
	check("value: a creep the attack can take is weighed (vad=1) in cell iu, under the bar: vk=0 vw=gain, and no cast", w.starts == 0 and field(l, "cg") == nil
		and field(l, "vk") == "0" and field(l, "vw") == "gain" and field(l, "vad") == "1" and field(l, "vc") == "iu" and field(l, "vgd") == "37"
		and field(l, "vgs") == "t" and tonumber(field(l, "vv")) == 11.5 and tonumber(field(l, "vb")) == 33 and field(l, "vs") == "test_nuke", l)

	-- The same creep with a 30-mana spell: the bar is 9.9, so the rule would cast; the shadow decides nothing.
	w, c = castWorld({ cd = 0, dies = 3, abilities = { [0] = spell({ mana = 30 }) } })
	w.core.maxMana = 600
	out = castRead(w, c)
	l = vline(out)
	check("value: the rule would cast (vk=1, va set) and still nothing starts, the cast never weighed", w.starts == 0 and field(l, "cg") == nil
		and field(l, "vk") == "1" and field(l, "vw") == nil and field(l, "va") ~= nil, l)

	-- Today's cast still goes where the attack cannot take the creep, whatever the rule says of it.
	w, c = castWorld()
	w.core.maxMana = 600
	out = castRead(w, c)
	l = vline(out)
	check("value: today's cast goes (cg=1) where the rule would not (vk=0 vw=gain, vad=0)", w.starts == 1 and field(l, "cg") == "1"
		and field(l, "vk") == "0" and field(l, "vw") == "gain" and field(l, "vad") == "0", l)

	-- 120 of 600 mana less 30 leaves 15%, under the floor of a fifth.
	w, c = castWorld({ cd = 0, dies = 3, mana = 120, abilities = { [0] = spell({ mana = 30 }) } })
	w.core.maxMana = 600
	out = castRead(w, c)
	l = vline(out)
	check("value: mana left under ManaFloor: vk=0 vw=floor", field(l, "vk") == "0" and field(l, "vw") == "floor" and tonumber(field(l, "vm")) == 0.15, l)

	-- A gate of the cast's stops the rule too, and the line names it with no pick.
	w, c = castWorld({ cd = 0, dies = 3, abilities = { [0] = spell({ mana = 30 }) } })
	w.core.mode = 4
	out = castRead(w, c)
	l = vline(out)
	check("value: stock's retreat holds the hero: vk=0 vw=held, no spell", field(l, "vk") == "0" and field(l, "vw") == "held" and field(l, "vs") == nil, l)

	-- The first read that would cast is kept: a later read with the mana under the floor does not overwrite it.
	w, c = castWorld({ cd = 0, dies = 3, abilities = { [0] = spell({ mana = 30 }) } })
	w.core.maxMana = 600
	out = capture(function()
		w.CO.Shadow(w.core)
		T = T + 0.2
		w.core.mana = 120
		w.CO.Shadow(w.core)
		T = T + 0.2
		kill(c)
		w.targets = {}
		w.CO.Shadow(w.core)
	end)
	l = vline(out)
	check("value: the first would-cast read is kept (vk=1, va=0) over a later floor refusal", field(l, "vk") == "1" and tonumber(field(l, "va")) == 0
		and field(l, "vw") == nil, l)

	-- A spell that cannot kill the creep: the rule does not weigh it.
	w, c = castWorld({ cd = 0, dies = 3, hp = 90 })
	out = castRead(w, c)
	check("value: no killing answer: no value fields", field(vline(out), "vk") == nil, vline(out))

	-- Ours.CreepSpells off: the cast pass runs as its shadow, and so does the rule's.
	w, c = castWorld({ cd = 0, dies = 3, spells = false, abilities = { [0] = spell({ mana = 30 }) } })
	w.core.maxMana = 600
	out = castRead(w, c)
	check("value: the cast switched off, the rule's shadow still writes", w.starts == 0 and field(vline(out), "vk") == "1", vline(out))
end

do -- controls: the cast waits while the attack can still take the creep, and keeps to its own rules
	local w, c = castWorld({ cd = 0, dies = 3 })
	local out = castRead(w, c)
	check("control: the attack is ready and the creep lives 3 s: no cast, the cast never weighed", w.starts == 0 and field(lines(out, "kind=creep")[1], "cg") == nil, table.concat(out, " | "))

	w, c = castWorld({ spells = false })
	out = castRead(w, c)
	check("switch off: no cast; the shadow marks the creep it would have cast on (cg=0 cw=off)", w.starts == 0 and field(lines(out, "kind=creep")[1], "cg") == "0"
		and field(lines(out, "kind=creep")[1], "cw") == "off", table.concat(out, " | "))

	w, c = castWorld({ hp = 90 })
	out = castRead(w, c)
	check("control: 90 HP against 75 damage: no cast, cw=nokill", w.starts == 0 and field(lines(out, "kind=creep")[1], "cg") == "0"
		and field(lines(out, "kind=creep")[1], "cw") == "nokill", table.concat(out, " | "))

	w, c = castWorld({ x = 1000 })
	out = castRead(w, c)
	check("control: the creep 1,000 away, range 800: no walk-in, cw=walk", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "walk", table.concat(out, " | "))

	w, c = castWorld({ mana = 180, abilities = { [0] = spell(), [1] = spell({ name = "sven_storm_bolt", mana = 110, special = { AbilityDamage = 100 } }) } })
	w.core.abilities[1].IsFullyCastable = function() return false end
	out = castRead(w, c)
	check("control: 180 mana less 100 leaves under the stun's 110: cw=reserve", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "reserve", table.concat(out, " | "))

	w, c = castWorld({ abilities = { [0] = spell({ name = "sven_storm_bolt", special = { AbilityDamage = 100 } }) } })
	out = castRead(w, c)
	check("control: a key spell with no enemy hero to hit: cw=key", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "key", table.concat(out, " | "))

	w, c = castWorld()
	w.core.IsCastingAbility = function() return true end
	out = castRead(w, c)
	check("control: the hero is already casting (OHA's own): no cast, cw=acting", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "acting", table.concat(out, " | "))

	w, c = castWorld()
	out = capture(function()
		w.CO.Shadow(w.core)
		w.onEnd({ success = false, reason = "timeout" })
		T = T + 0.1
		w.CO.Shadow(w.core)
	end)
	check("control: one attempt a creep: the cast timed out and the next read on the same creep casts again no more", w.starts == 1, tostring(w.starts))

	w, c = castWorld()
	w.core.mode = 4
	out = castRead(w, c)
	check("control: stock's retreat holds the hero: no cast, cw=held", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "held", table.concat(out, " | "))

	w, c = castWorld()
	w.running = { name = "pull" }
	out = castRead(w, c)
	check("control: another task runs for the hero (a pull): no cast, cw=row", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "row", table.concat(out, " | "))

	-- The harass row is below the creep row: its task is the cast's to take, as the attack's.
	w, c = castWorld()
	w.running = { name = "harass" }
	out = castRead(w, c)
	check("over the harass: a lower row's task does not hold the cast back", w.starts == 1 and w.running.name == "creep", table.concat(out, " | "))

	-- A support's cast and the core of its lane (pid 1) that has the creep on offer: still going for it, or refusing it for the creep's sake.
	for _, case in ipairs({ { why = "acting", casts = false }, { why = "covered", casts = true }, { why = "held", casts = true } }) do
		w, c = castWorld()
		local sup = addSupport({ pos = 4 })
		sup.mana, sup.abilities = 300, { [0] = spell() }
		claimApi().Touch(1, { cidOf(c) }, T)[cidOf(c)].why = case.why
		out = capture(function() w.CO.Shadow(sup) end)
		local ch = lines(out, "job=creep")
		if case.casts then
			check("support: the core cannot take the creep (" .. case.why .. "): the support casts", w.starts == 1 and field(ch[1], "k") == "sp", table.concat(out, " | "))
		else
			check("support: the core is still going for the creep (" .. case.why .. "): no cast", w.starts == 0, table.concat(out, " | "))
		end
	end

	w, c = castWorld()
	claimApi().Take(cidOf(c), { pid = 2, rank = 60, k = "lh", due = 1 })
	out = castRead(w, c)
	check("control: a teammate holds a claim on the creep: cw=claimed", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "claimed", table.concat(out, " | "))
end

do -- the attack first: a ranged creep the row attacks this read, and a melee creep the cast could take
	local w, c = castWorld()
	local r = ranged(320)
	table.insert(w.targets, target(r, { walk = 0, due = 0.5, dies = 3 }))
	local out = capture(function() w.CO.Shadow(w.core) end)
	local job = lines(out, "job=creep")[1]
	check("attack first: the row's attempt is the last hit of the ranged creep", w.starts == 1 and field(job, "k") == "lh" and field(job, "cid") == tostring(cidOf(r)), table.concat(out, " | "))
end

-- Slice oha-aimed-cast (Ours.AimedCasts): a raze (no target, a circle of 250 centred 450 in front of the hero) and Crystal Nova (an
-- area of 250 at a point; not a key spell), each 90 damage on the castWorld creep (60 HP) east of the hero at (0, -5000).
local Data = require("bots/FunLib/humaniser/spell_damage_data")
local function dmgKey(name) return (Data.SPELL_DAMAGE[name] or Data.SPELL_ADDED[name])[1] end
local function raze()
	local name = "nevermore_shadowraze2"
	local a = spell({ name = name, dmg = 0, range = 0, special = { [dmgKey(name)] = 90, shadowraze_radius = 250, shadowraze_range = 450 } })
	a.GetBehavior = function() return 4 end
	return a
end
local function nova()
	local name = "crystal_maiden_crystal_nova"
	local a = spell({ name = name, dmg = 0, range = 700, special = { [dmgKey(name)] = 90, radius = 250 } })
	a.GetBehavior = function() return 16 end
	return a
end

-- A read that starts the cast and leaves the creep alive (the turn checks it each frame).
local function castGo(w) return capture(function() w.CO.Shadow(w.core) end) end
local function angleTo(p, from) return math.deg(math.atan(p.y - from.y, p.x - from.x)) end

do -- the raze: the hero faces away, turns along the aim with a move order, then casts with no target
	local w, c = castWorld({ aimed = true, x = 450, abilities = { [0] = raze() } })
	w.core.facing = 180
	local out = castGo(w)
	check("raze: one cast started on the creep 450 east, the hero facing west", w.starts == 1, table.concat(out, " | "))
	local start = lines(out, "phase=start")[1]
	check("raze: the start line names the ring and its slack", field(start, "ag") == "r" and tonumber(field(start, "aw")) >= 0.1, start)
	local moves
	local r, got = driveCast(w, function(i)
		if i == 1 then
			moves = ActionsOf(1, "MoveToLocation")
			w.core.facing = 0
		end
	end)
	check("raze: the first frame orders a move along the aim, and no cast yet", #moves == 1 and math.abs(angleTo(moves[1].args[1], w.core.loc)) < 1, #moves)
	check("raze: once facing it, the cast is ordered with no target and no point", r.success and got.a:GetName() == "nevermore_shadowraze2" and got.opts.target == nil and got.opts.at == nil)
	out = capture(function() w.onEnd(r) end)
	local fin = lines(out, "phase=end")[1]
	check("raze: the end line has the turn's seconds and the facing's error at the cast", near(tonumber(field(fin, "aq")), 0.03) and field(fin, "ae") == "0", fin)
end

do -- the raze off the axes: the creep north-east, the hero facing 300 degrees, turning 20 then 40 degrees a frame
	local w = castWorld({ aimed = true, x = 300, abilities = { [0] = raze() } })
	local c = w.targets[1].creep
	c.loc = Vector(300, -4700)
	w.core.facing = 300
	castGo(w)
	local faced = { 20, 40 }
	local r, got = driveCast(w, function(i)
		if faced[i] then w.core.facing = faced[i] end
	end)
	local moves = ActionsOf(1, "MoveToLocation")
	check("off axis: every move order points at 45 degrees (degrees and radians, the sign of y)", #moves == 2 and math.abs(angleTo(moves[1].args[1], w.core.loc) - 45) < 1
		and math.abs(angleTo(moves[2].args[1], w.core.loc) - 45) < 1, #moves .. " " .. (moves[1] and angleTo(moves[1].args[1], w.core.loc) or ""))
	local out = capture(function() w.onEnd(r) end)
	local ae = tonumber(field(lines(out, "phase=end")[1], "ae"))
	check("off axis: 25 degrees off is outside half the slack, 5 degrees off is inside: the cast follows the second turn", r.success and got.a ~= nil and ae ~= nil and math.abs(ae - math.rad(5)) < 0.01, ae)
end

do -- the raze, controls: already facing, never facing, the creep gone mid-turn, the switch off, too little slack
	local w, c = castWorld({ aimed = true, x = 450, abilities = { [0] = raze() } })
	castGo(w)
	local r, got = driveCast(w)
	check("raze facing the aim already: the cast at once, no move order", r.success and got.a ~= nil and #ActionsOf(1, "MoveToLocation") == 0)

	w, c = castWorld({ aimed = true, x = 450, abilities = { [0] = raze() } })
	w.core.facing = 180
	castGo(w)
	r, got = driveCast(w)
	local stop = ActionsOf(1, "MoveToLocation")
	stop = stop[#stop].args[1]
	check("raze: the hero never turns: timeout (turn), no cast, and a move to where it stands ends the turn's walk", not r.success and r.reason == "timeout" and r.message == "turn"
		and got.a == nil and stop.x == w.core.loc.x and stop.y == w.core.loc.y, r.reason)
	local out = capture(function() w.onEnd(r) end)
	check("raze: never faced, the end line reads aq=-1", field(lines(out, "phase=end")[1], "aq") == "-1", table.concat(out, " | "))

	w, c = castWorld({ aimed = true, x = 450, abilities = { [0] = raze() } })
	w.core.facing = 180
	castGo(w)
	r, got = driveCast(w, function(i) if i == 1 then kill(c) end end)
	check("raze: the creep dies mid-turn: no_target and no cast (the cast takes no target to notice it)", not r.success and r.reason == "no_target" and got.a == nil, r.reason)

	w, c = castWorld({ aimed = false, x = 450, abilities = { [0] = raze() } })
	out = castRead(w, c)
	check("switch off: no raze; the line reads cw=aimoff", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "aimoff", table.concat(out, " | "))

	w, c = castWorld({ aimed = true, x = 698, abilities = { [0] = raze() } })
	out = castRead(w, c)
	check("a creep at the raze's far edge: under AimSlack, no cast, cw=aim", w.starts == 0 and field(lines(out, "kind=creep")[1], "cw") == "aim", table.concat(out, " | "))
end


do -- a point spell: cast at the aim's point, no turn of ours
	local w, c = castWorld({ aimed = true, x = 450, abilities = { [0] = nova() } })
	w.core.facing = 180
	local out = castRead(w, c)
	local start = lines(out, "phase=start")[1]
	check("point: one cast started, the start line names the area and no slack", w.starts == 1 and field(start, "ag") == "a" and field(start, "aw") == nil, table.concat(out, " | "))
	local r, got = driveCast(w)
	check("point: the cast is ordered at the creep's place, with no move order", r.success and got.opts.at ~= nil and math.abs(got.opts.at.x - 450) < 1
		and math.abs(got.opts.at.y + 5000) < 1 and #ActionsOf(1, "MoveToLocation") == 0, got.opts and got.opts.at and got.opts.at.x)
end

do -- the go rule's parts, pure
	local CR = world().CR
	check("AttackLate: ready at 0.4, landing 0.3 later (the engine's 0.7 counts the cooldown), after a death at 0.5", CR.AttackLate(0, 0, 0.4, 0.7, 0.5) == true)
	check("AttackLate: the cooldown is counted once: ready at 0.6, landing at 0.9, before a death at 1.0", CR.AttackLate(0, 0, 0.6, 0.9, 1.0) == false)
	check("AttackLate: due at 1, the hit at 1.3 beats a death at 2", CR.AttackLate(1, 0, 0, 0.3, 2) == false)
	check("AttackLate: a walk of 1.5 s sets the swing", CR.AttackLate(0, 1.5, 0, 0.3, 1.7) == true)
	check("AttackCannot: the row's covered refusal leaves the creep to the cast", CR.AttackCannot("covered", nil, true, false) == "covered")
	check("AttackCannot: the hero acting, a teammate's hit, a tried creep: not the cast's", CR.AttackCannot("acting", nil, true, true) == nil
		and CR.AttackCannot("mate", nil, true, true) == nil and CR.AttackCannot("tried", nil, true, true) == nil)
	check("AttackCannot: a creep the row does not hit, the cell rule refusing it as unsafe", CR.AttackCannot("kind", "race", true, false) == "race")
	check("AttackCannot: a creep the row does not hit, refused for another target (given): not the cast's", CR.AttackCannot("kind", "given", true, true) == nil)
	check("AttackCannot: not yet due and the hero cannot be in range in time", CR.AttackCannot("early", nil, false, false) == "notime")
	check("CastCell: out of reach with the stand spot covered is contested; in reach with nobody near is not",
		CR.CastCell(0.5, 0, 1) == "oc" and CR.CastCell(0, 0, 0) == "iu" and CR.CastCell(0, 1, 0) == "ic")
	-- The proposal's s4 examples, at 100 mana (bar 33), 400 of 1,000 mana, no tower.
	local function cv(cell, gold, also, o)
		o = o or {}
		return CR.CastValue({ cell = cell, gold = gold, cost = o.cost or 100, mana = o.mana or 400, maxMana = 1000, also = also, tower = o.tower == true })
	end
	check("CastValue: a ranged creep out of reach and contested gains 37.6, over 100 mana's 33: cast", cv("oc", 47, 0).why == nil)
	check("CastValue: a melee creep in reach and uncontested gains 11.5: not worth 100 mana", cv("iu", 37, 0).why == "gain")
	check("CastValue: the same creep contested gains 23.7, with a hero also hit 30.7: still under 33, over 90 mana's 29.7",
		cv("ic", 37, 1).why == "gain" and cv("ic", 37, 1, { cost = 90 }).why == nil)
	check("CastValue: a cast leaving 15% of max mana is refused under the floor", cv("oc", 47, 0, { mana = 250 }).why == "floor")
	check("CastValue: our tower on the creep refuses a cast that pays", cv("oc", 47, 0, { tower = true }).why == "tower")
	check("AttackCannot: not yet due, the attack can still take it", CR.AttackCannot("early", nil, true, false) == nil)
end

do -- The reservation: the creep is reserved at the go (claim, no hold) and started at the decider round that leaves a round plus the margin
	-- Looked up afresh: a world reloads the modules.
	local function decider() return package.loaded["bots/FunLib/humaniser/decider"] end
	local function host(w) return decider().Host(w.core, function() return 0.123 end)() end
	-- In the verb's reach (range 150 and the hulls: 190), so the need is 0 and the spare is the due.
	local function reserveWorld(o)
		o = o or {}
		local w = world({ reserve = true, fight = o.fight })
		w.core.range = 150
		w.c = ranged(100)
		w.targets = { target(w.c, { walk = 0, due = o.due or 2.5 }) }
		w.running = o.running
		w.out = capture(function() w.CO.Shadow(w.core) end)
		w.cid = cidOf(w.c)
		return w
	end
	local function jobLines(fn) return lines(capture(fn), "job=creep") end

	local w = reserveWorld()
	check("reserve: a creep due in 2.5 s is not started at its go, but its claim is the hero's", w.starts == 0 and claimApi().HeldBy(1) == w.cid,
		w.starts .. " " .. tostring(claimApi().HeldBy(1)))
	local rl = lines(w.out, "job=creep")
	check("reserve: the go writes one reserve line with the due and need, the denominator the reference arm's start gives", #rl == 1
		and field(rl[1], "phase") == "reserve" and field(rl[1], "cid") == tostring(w.cid) and field(rl[1], "gd") == "2.500" and field(rl[1], "gn") == "0", table.concat(rl, " | "))
	check("reserve: at a round with 2.5 s spare the decider does not hold the hero", host(w) == 0.123 and w.starts == 0)
	T = T + 1.5
	check("reserve: 1.0 s spare, more than a round plus the margin: still not held", host(w) == 0.123 and w.starts == 0)
	T = T + 0.1
	local start
	local all = capture(function() start = host(w) end)
	local st = lines(all, "job=creep")[1]
	local beg = lines(all, "bsec=")[1]
	check("reserve: the start's danger window is aged to the start (0.9 s, not the 2.5 s at the go)", field(beg, "bsec") == "0.900", tostring(beg))
	check("reserve: 0.9 s spare: the round starts it and holds hard", start == decider().HARD and w.starts == 1 and lastHitOpts(w).target == w.c, tostring(start) .. " " .. w.starts)
	check("reserve: the start line carries rv (1.6 s) and the due aged to the start", field(st, "phase") == "start" and field(st, "rv") == "1.600" and field(st, "gd") == "0.900", tostring(st))
	check("reserve: the verb's wait counts from the start: the eta aged plus the slack", near(lastHitOpts(w).maxWait, 0.9 + 1.5), tostring(lastHitOpts(w).maxWait))
	check("reserve: the claim is the started attempt's", claimApi().HeldBy(1) == w.cid)

	-- The harass (a row below) asked at each round: a reservation keeps it from beginning, which would take the hero and the claim.
	local function lowerAsked(w)
		local n = 0
		for _, r in ipairs(decider().ROWS) do
			if r.name == "harass" then r.wants = function() n = n + 1 return nil end end
		end
		host(w)
		return n
	end
	w = reserveWorld()
	check("reserve: while it stands a lower row (the harass) is not asked at the round", lowerAsked(w) == 0 and claimApi().HeldBy(1) == w.cid)
	w = world({ reserve = true })
	capture(function() w.CO.Shadow(w.core) end)
	check("control: with no reservation the harass is asked at the round", lowerAsked(w) == 1)

	w = reserveWorld({ running = { name = "harass" } })
	check("reserve: over a lower row's task (the harass) the attempt goes at once and takes the hero, no reservation", w.starts == 1 and w.running.name == "creep" and #lines(w.out, "phase=reserve") == 0, table.concat(w.out, " | "))

	w = reserveWorld({ due = 0.8 })
	local first = lines(w.out, "job=creep")[1]
	check("control: a spare under a round plus the margin at the go starts at once, with no rv", w.starts == 1 and field(first, "rv") == nil, tostring(first))

	w = reserveWorld()
	local dropped = jobLines(function()
		T = T + 0.2
		kill(w.c)
		w.targets = {}
		w.CO.Shadow(w.core)
	end)
	check("drop: the creep gone from the read drops it, the claim goes, no start", #dropped == 1 and field(dropped[1], "phase") == "drop" and field(dropped[1], "why") == "gone"
		and field(dropped[1], "rv") == "0.200" and claimApi().HeldBy(1) == nil and w.starts == 0, table.concat(dropped, " | "))

	w = reserveWorld()
	dropped = jobLines(function()
		T = T + 0.2
		w.targets = { target(w.c, { walk = 0, due = 3.5 }) }
		w.CO.Shadow(w.core)
	end)
	check("drop: a creep no longer about to come due drops it (early)", #dropped == 1 and field(dropped[1], "why") == "early" and claimApi().HeldBy(1) == nil, table.concat(dropped, " | "))
	capture(function()
		T = T + 0.2
		w.targets = { target(w.c, { walk = 0, due = 0.5 }) }
		w.CO.Shadow(w.core)
	end)
	check("drop: no try spent: the same creep coming due again starts", w.starts == 1, w.starts)

	w = reserveWorld()
	dropped = jobLines(function()
		T = T + 0.2
		w.running = { name = "pull" }
		w.CO.Shadow(w.core)
	end)
	check("drop: another task running for the hero drops it (row)", #dropped == 1 and field(dropped[1], "why") == "row", table.concat(dropped, " | "))

	-- The creep dies at 3 s (target's default).
	w = reserveWorld()
	capture(function()
		T = T + 2.6
		host(w)
	end)
	check("late: a round past its due but before it dies still starts it", w.starts == 1 and claimApi().HeldBy(1) == w.cid, w.starts)

	w = reserveWorld()
	dropped = jobLines(function()
		T = T + 3.1
		host(w)
	end)
	check("drop: a round past its death drops it late and starts nothing", #dropped == 1 and field(dropped[1], "why") == "late" and w.starts == 0 and claimApi().HeldBy(1) == nil,
		table.concat(dropped, " | "))

	-- The creep now 400 away: past the reach (190) at speed 300, a need of 0.7 s.
	w = reserveWorld()
	dropped = jobLines(function()
		T = T + 0.2
		w.c.loc = Vector(400, -5000)
		w.targets = { target(w.c, { walk = 0.7, due = 0.3, dies = 2 }) }
		w.CO.Shadow(w.core)
		host(w)
	end)
	check("read: a reserved creep the hero reaches after its due but before it dies is kept, and the round starts it", #dropped == 1
		and field(dropped[1], "phase") == "start" and w.starts == 1, table.concat(dropped, " | "))

	w = reserveWorld()
	dropped = jobLines(function()
		T = T + 0.2
		w.c.loc = Vector(400, -5000)
		w.targets = { target(w.c, { walk = 0.7, due = 0.3, dies = 0.5 }) }
		w.CO.Shadow(w.core)
	end)
	check("read: a reserved creep the hero cannot reach before it dies drops late", #dropped == 1 and field(dropped[1], "why") == "late" and w.starts == 0,
		table.concat(dropped, " | "))

	w = reserveWorld()
	capture(function()
		T = T + 0.2
		w.core.channeling = true
		w.targets = { target(w.c, { walk = 0, due = 2.3 }) }
		w.CO.Shadow(w.core)
		T = T + 1.4
		host(w)
	end)
	check("wait: the hero acting at the start round is not started, and the reservation stands", w.starts == 0 and claimApi().HeldBy(1) == w.cid, w.starts)
	capture(function()
		w.core.channeling = false
		w.targets = { target(w.c, { walk = 0, due = 0.9 }) }
		w.CO.Shadow(w.core)
		host(w)
	end)
	check("wait: once it acts no more, the next round starts it", w.starts == 1, w.starts)

	-- Under our tower (batch trsv1): a `wait` verdict reserves and starts late as the plain last hit does; `prehit` goes at once.
	-- Tower 80 a shot, the hero 43 to 49: 40 HP is `wait` (no shot before the killing one, within one hit), 150 HP `prehit` (one shot, 70 left).
	local function towerWorld(o)
		local tw2 = world({ reserve = true, tower = true })
		tw2.core.range = 150
		tw2.core.dmg, tw2.core.spa = 46, 1.0
		tw2.core.GetBaseDamageVariance = function() return 3 end
		tw2.c = MakeCreep({ team = 3, x = 100, y = -5000, hp = o.hp or 40, name = RANGED })
		local t2 = MakeLaneTowers()[2][dota.Tower.Bot1]
		t2.loc, t2.dmg, t2.spa = tw2.c.loc, 80, 1.0
		t2.target = o.attack ~= false and tw2.c or nil
		t2.GetAttackTarget = function(self) return self.target end
		TOWERS_W[2] = { [dota.Tower.Bot1] = t2 }
		tw2.tower = t2
		tw2.targets = { target(tw2.c, { walk = 0, due = 2.5, dies = 4 }) }
		tw2.out = capture(function() tw2.CO.Shadow(tw2.core) end)
		tw2.cid = cidOf(tw2.c)
		return tw2
	end
	w = towerWorld({})
	check("tower reserve: a wait verdict due in 2.5 s is reserved at its go, not started, the claim the hero's", w.starts == 0 and claimApi().HeldBy(1) == w.cid
		and field(lines(w.out, "phase=reserve")[1], "vd") == "wait", w.starts .. " | " .. table.concat(w.out, " | "))
	check("tower reserve: at a round with 2.5 s spare the decider does not hold the hero", host(w) == 0.123 and w.starts == 0)
	T = T + 1.6
	local tst = lines(capture(function() start = host(w) end), "job=creep")[1]
	check("tower reserve: 0.9 s spare: the round starts it hard, the start line carries rv and the verdict", start == decider().HARD and w.starts == 1
		and field(tst, "rv") == "1.600" and field(tst, "vd") == "wait", tostring(tst))
	-- The body is the leftover rule's (towerAttempt): with the tower off the creep before any swing it ends the attempt (TowerStay off).
	w.tower.target = nil
	local co = w.body({ now = function() return T end, fail = function(r, m) return { success = false, reason = r, message = m } end }).____coroutine
	local _, res = coroutine.resume(co)
	check("tower reserve: the started attempt runs the leftover rule (the tower leaving the creep ends it)", type(res) == "table" and res.reason == "interrupted", tostring(res and res.reason))

	w = towerWorld({ hp = 150 })
	local pst = lines(w.out, "job=creep")[1]
	check("tower reserve: a prehit verdict goes at once, no reservation", w.starts == 1 and field(pst, "phase") == "start" and field(pst, "vd") == "prehit", tostring(pst))

	-- Reserved with the tower not on it; the tower then attacks it. `wait` keeps the reservation; `prehit` drops it and starts at once.
	w = towerWorld({ attack = false })
	check("tower reserve: a ranged creep the tower is not on is reserved", w.starts == 0 and claimApi().HeldBy(1) == w.cid, w.starts)
	local kept = lines(capture(function()
		T = T + 0.2
		w.tower.target = w.c
		w.targets = { target(w.c, { walk = 0, due = 2.3, dies = 3.8 }) }
		w.CO.Shadow(w.core)
	end), "job=creep")
	check("tower reserve: the tower taking it with a wait verdict keeps the reservation (no drop, no start)", #kept == 0 and w.starts == 0 and claimApi().HeldBy(1) == w.cid, table.concat(kept, " | "))
	T = T + 1.4
	tst = lines(capture(function() host(w) end), "job=creep")[1]
	check("tower reserve: its start carries the read's tower verdict", w.starts == 1 and field(tst, "vd") == "wait" and field(tst, "rv") == "1.600", tostring(tst))

	w = towerWorld({ attack = false, hp = 150 })
	local handed2 = lines(capture(function()
		T = T + 0.2
		w.tower.target = w.c
		w.CO.Shadow(w.core)
	end), "job=creep")
	check("tower reserve: the tower taking it with a prehit verdict drops it (tower) and the same read starts the pre-hit at once",
		#handed2 == 2 and field(handed2[1], "why") == "tower" and field(handed2[2], "vd") == "prehit" and w.starts == 1, table.concat(handed2, " | "))

	-- A reserved creep the rule then refuses (62 HP: no shot before the killing one and one hit does not cover it, nowindow): dropped at the start round.
	w = towerWorld({})
	local nt = lines(capture(function()
		T = T + 0.2
		w.c.hp = 62
		w.targets = { target(w.c, { walk = 0, due = 2.3, dies = 3.8 }) }
		w.CO.Shadow(w.core)
		T = T + 1.4
		host(w)
	end), "job=creep")
	check("tower reserve: a reserved creep the rule refuses (nowindow) is dropped at the start round, nothing started", #nt == 1 and field(nt[1], "phase") == "drop"
		and field(nt[1], "why") == "nowindow" and w.starts == 0 and claimApi().HeldBy(1) == nil, table.concat(nt, " | "))

	w = world({ reserve = true, fight = true })
	w.core.range = 150
	w.core.mode = 2
	local c = ranged(100)
	w.targets = { target(c, { walk = 0, due = 2.5 }) }
	local out = capture(function() w.CO.Shadow(w.core) end)
	check("fight: no reservation while Valve has the hero in attack; the creep reads fight", w.starts == 0 and claimApi().HeldBy(1) == nil
		and #lines(out, "why=fight") > 0, table.concat(out, " | "))
end

do -- A guarded start on the reserved path: a pos-5 deny is reserved at the read; the round that would start it is refused while a hero's
	-- hit is under a second old, the reservation and its claim stand, and the start goes at a later round or the reservation drops `late`
	local function decider() return package.loaded["bots/FunLib/humaniser/decider"] end
	local function host(w) return decider().Host(w.core, function() return 0.123 end)() end
	local function denyWorld()
		local w = world({ reserve = true, pos = 5, deny = true, on = false })
		w.core.range = 150
		w.c = MakeCreep({ team = 2, x = 100, y = -5000, hp = 60, name = "npc_dota_creep_goodguys_melee" })
		w.targets = { target(w.c, { kind = "deny", walk = 0, due = 2.5, dies = 3 }) }
		w.t0 = T
		capture(function() w.CO.Shadow(w.core) end)
		w.cid = cidOf(w.c)
		return w
	end
	-- Rounds at the given offsets from the read; `hit` keeps a hero's hit 0.2 s old at each. Returns the round's lines.
	local function round(w, at, hit)
		T = w.t0 + at
		if hit then w.core.heroHitAt = T - 0.2 end
		return capture(function() host(w) end)
	end

	local w = denyWorld()
	check("guard reserved: the deny is reserved at the read", w.starts == 0 and claimApi().HeldBy(1) == w.cid, w.starts .. " " .. tostring(claimApi().HeldBy(1)))
	round(w, 1.0, false)
	local out = round(w, 1.7, true)
	local refs = lines(out, "ref=creep")
	check("guard reserved: the round that would start it is refused on the hit, once", w.starts == 0 and #refs == 1 and field(refs[1], "why") == "hit", table.concat(out, " | "))
	check("guard reserved: the reservation's claim is still held", claimApi().HeldBy(1) == w.cid, tostring(claimApi().HeldBy(1)))
	round(w, 2.6, false)
	check("guard reserved (a): the hit aged past a second, the start goes at a later round", w.starts == 1, tostring(w.starts))

	w = denyWorld()
	round(w, 1.7, true)
	local drops = {}
	for _, at in ipairs({ 2.0, 2.4, 2.8, 3.2 }) do
		for _, l in ipairs(lines(round(w, at, true), "phase=drop")) do drops[#drops + 1] = l end
	end
	check("guard reserved (b): a hit that stays fresh to the creep's death drops the reservation late, nothing started", w.starts == 0 and #drops == 1
		and field(drops[1], "why") == "late" and claimApi().HeldBy(1) == nil, w.starts .. " " .. table.concat(drops, " | "))

end

finish()
