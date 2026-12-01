dofile(HARNESS_DIR .. "/lane_world.lua")
-- The core's approach as the creep row's soft phase (creep_row.ts, creep_approach.ts; Ours.CreepApproach, slice oha-creep-approach): the begin and its claim,
-- the soft hold, the hand-over to the row's go with the same attempt id, the ends, and the controls where it must not begin. The engine's laneTargets and
-- task runner are stubbed as in test_creep_row.lua; the body of the task is driven a frame at a time against a stub ctx.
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
local function lines(all, pat) local r = {} for _, l in ipairs(all) do if l:find(pat, 1, true) then table.insert(r, l) end end return r end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

local MELEE = "npc_dota_creep_badguys_melee"

-- o.approach: the switch (default on); o.melee: CoreMeleeCreeps (default on); o.pos: the hero's position.
-- w.targets: what laneTargets returns; w.within: the `within` it was last asked with; w.verb: the options the verb was handed at the hand-over.
local function world(o)
	o = o or {}
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	local Ours = package.loaded["bots/FunLib/custom_loader"].Ours
	Ours.LaneCreeps, Ours.CoreMeleeCreeps, Ours.CreepApproach = true, o.melee ~= false, o.approach ~= false
	Ours.CreepDeny, Ours.SupportCreeps, Ours.TowerCreeps, Ours.CreepSpells = false, true, false, false
	CURRENT_TEAM = 2
	T = 100
	TOWERS_W = { [2] = {}, [3] = {} }
	local w = { targets = {}, starts = 0 }
	local F = package.loaded["bots/FunLib/humaniser/tasks"].ForOurs
	F.Verbs = function()
		return {
			attackReach = REAL_ENGINE.Verbs.attackReach,
			laneTargets = function(_, opts) w.within = opts.within return w.targets end,
			hpForecast = function(bot, creep, horizon)
				return { hp = creep.hp, regen = 0, horizon = horizon, hits = {}, unphased = 0, unphasedTower = false, unphasedHits = {} }
			end,
			forecastHp = function(f) return f.hp end,
			turnTime = function() return 0 end,
			cooldownLeft = function() return 0 end,
			ownHitTime = function() return 0.3 end,
		}
	end
	F.Jobs = function() return {} end
	F.Running = function() return w.running end
	F.Tick = function() end
	F.Start = function(bot, opts, body)
		opts = package.loaded["bots/FunLib/humaniser/tasks"].WithRowEnd(bot, opts)
		w.starts = w.starts + 1
		w.opts = opts
		local task = { name = opts.name }
		w.running = task
		w.onEnd = function(r)
			if w.running == task then w.running = nil end
			opts.onEnd(r)
		end
		w.ctx = {
			now = function() return T end,
			ok = function() return { success = true, reason = "ok" } end,
			fail = function(reason, message) return { success = false, reason = reason, message = message } end,
			lastHit = function(opts2)
				w.verb = opts2
				return { ____coroutine = coroutine.create(function() return { success = true, reason = "ok" } end) }
			end,
		}
		w.gen = body(w.ctx)
		return true
	end
	F.Step = function() return true end
	package.loaded["bots/FunLib/humaniser/lane_hits"].Reset()
	w.CO, w.CR, w.D = H.CreepOffer, H.CreepRow, H.Decider
	w.CO.ResetCache()
	w.CR.ResetCache()
	w.CO.SETTINGS.Every = 0.1
	w.core = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, -5000), hp = 600, maxhp = 600 })
	w.core.pos, w.core.lane, w.core.range = o.pos or 1, Lane.Bot, 150
	-- Their melee creep 900 along the lane coming at the hero at 400 a second, due in 1 s with a walk of about 2.4: the walk-in fails the on-time check
	-- now and passes it a second on (the hold is 1.1 s).
	w.creep = MakeCreep({ team = 3, x = 900, y = -5000, hp = 80, name = MELEE })
	w.creep.GetExtrapolatedLocation = function(c, t) return Vector(c.loc.x - 400 * t, c.loc.y) end
	w.targets = { { creep = w.creep, kind = "lasthit", eta = 2.5, due = 1, walk = 2.5, dies = 5, ranged = false } }
	return w
end

BOT_ACTION_TYPE_ATTACK = BOT_ACTION_TYPE_ATTACK or 4
local function moves() return ActionsOf(1, "MoveToLocation") end

local function read(w, secs)
	T = T + (secs or 0.2)
	return capture(function() w.CO.Shadow(w.core) end)
end
local function host(w) return w.D.Host(w.core, function() return 0.123 end)() end
local function cidOf(c) return package.loaded["bots/FunLib/humaniser/telemetry"].CreepId(c) end
local function claimsOn(cid) return package.loaded["bots/FunLib/humaniser/claims"].ClaimsOn("creep:" .. cid) end
-- One frame of the task's body: true once it has returned, its result in w.res; the end goes through the task's onEnd as the runner's does.
local function frame(w)
	local r = w.gen:next()
	if not r.done then return false end
	w.res = r.value
	w.out = capture(function() w.onEnd(r.value) end)
	return true
end
-- Runs the next frames and returns the lines the task end wrote.
local function ends(w) frame(w) return w.out or {} end
-- The hero has walked to where the walk-in is on time: 200 from the creep, 10 over its reach, the creep due in 0.4 s.
local function arrive(w)
	w.core.loc = Vector(300, -5000)
	w.creep.loc = Vector(500, -5000)
	w.targets[1].due, w.targets[1].walk, w.targets[1].eta = 0.4, 0.05, 0.4
end

do -- the begin: the creep is claimed and the hold is soft; a support reads it claimed
	local w = world()
	local out = read(w)
	local cid = cidOf(w.creep)
	local ap = lines(out, "phase=approach")
	check("begin: one task starts, no swing, on the creep that fails the on-time check", w.starts == 1 and #ap == 1 and field(ap[1], "cid") == tostring(cid), table.concat(out, " | "))
	check("begin: the line says soft, names the rule's hold and the creep's due and need", field(ap[1], "hold") == "soft" and tonumber(field(ap[1], "apg")) > 0.9 and tonumber(field(ap[1], "apg")) < 1.3
		and tonumber(field(ap[1], "gd")) == 1 and field(ap[1], "k") == "lh" and field(ap[1], "aid") ~= nil, ap[1])
	local held = claimsOn(cid)[1]
	check("begin: the hero holds the claim from the begin, with the cell's rank", held ~= nil and held.pid == 1 and held.rank == 60 and held.k == "lh", tostring(held))
	check("begin: the decider's round holds it soft, under HARD", host(w) < w.D.HARD and w.D.Soft(w.core), tostring(host(w)))
	local sup = MakeUnit({ pid = 2, team = 2, bot = true, loc = Vector(-300, -5000) })
	sup.pos, sup.lane = 4, Lane.Bot
	check("begin: a support's free read of the creep is claimed", w.CR.FreeFor(sup, cid, T) == "claimed")
	check("begin: laneTargets is asked as far ahead as the approach looks (the horizon), not the lead", w.within == 4, tostring(w.within))
end

do -- off: the same read begins nothing and the lane is as today's
	local w = world({ approach = false })
	local out = read(w)
	check("off: no task, no claim, no approach line", w.starts == 0 and #claimsOn(cidOf(w.creep)) == 0 and #lines(out, "phase=approach") == 0, table.concat(out, " | "))
	check("off: laneTargets is asked with the lead, not the horizon", w.within == 3, tostring(w.within))
end

do -- the walk: one order, then one per change of spot; nothing over an attack under way; the claim stays
	local w = world()
	read(w)
	check("walk: the first frame orders the hero towards the stand spot, short of the creep", frame(w) == false and #moves() == 1 and moves()[1].args[1].x > 0 and moves()[1].args[1].x < 900, #moves())
	frame(w)
	frame(w)
	check("walk: no order a frame while the spot has not moved", #moves() == 1, #moves())
	w.creep.loc = Vector(700, -5000)
	frame(w)
	check("walk: a spot moved over the tolerance is ordered again", #moves() == 2, #moves())
	local w2 = world()
	w2.core.action = BOT_ACTION_TYPE_ATTACK
	read(w2)
	frame(w2)
	check("walk: no move order over an attack under way (rule 9)", #moves() == 0)
	local w3 = world()
	w3.core.queued = 1
	read(w3)
	check("begin: not while an action of the hero's is under way (a queued order)", w3.starts == 0)
end

do -- the hand-over: the row's go, with the attempt id and the claim, hard
	local w = world()
	local ap = lines(read(w), "phase=approach")[1]
	local cid = cidOf(w.creep)
	frame(w)
	arrive(w)
	local out = read(w, 1.2)
	local st = lines(out, "phase=start")
	check("hand-over: the go writes the start line with the same attempt id and the seconds in the approach", #st == 1 and field(st[1], "aid") == field(ap, "aid") and field(st[1], "aps") == "1.200" and field(st[1], "cid") == tostring(cid), table.concat(out, " | "))
	check("hand-over: still the one task, and the claim kept", w.starts == 1 and #claimsOn(cid) == 1 and claimsOn(cid)[1].pid == 1)
	check("hand-over: the hold is hard from the next round", host(w) == w.D.HARD and not w.D.Soft(w.core))
	-- The stub verb returns at once, so this frame also ends the attempt.
	frame(w)
	check("hand-over: the body runs the verb on the creep, waiting for it as the plain attempt does", w.verb ~= nil and w.verb.target == w.creep and math.abs(w.verb.maxWait - 1.9) < 1e-6, tostring(w.verb and w.verb.maxWait))
	out = w.out
	local e = lines(out, "phase=end")
	check("hand-over: the end line is the attempt's, with the approach seconds, and no approach_end", #e == 1 and field(e[1], "aid") == field(ap, "aid") and field(e[1], "aps") == "1.200" and #lines(out, "approach_end") == 0, table.concat(out, " | "))
	check("hand-over: the claim is released with the task", #claimsOn(cid) == 0)
	read(w)
	check("hand-over: the creep is not approached again after the attempt", w.starts == 1)
	RemoveCreep(w.creep)
	w.targets = {}
	local go = lines(read(w), "kind=creep")
	check("hand-over: the creep's choice line carries the go and the same aid", #go == 1 and field(go[1], "go") == "1" and field(go[1], "aid") == field(ap, "aid"), table.concat(go, " | "))
end

do -- ends: the creep gone, the rule far, claimed, the cell rule's refusal; each ends the task on its next step and the approach try is spent
	local w = world()
	read(w)
	local gid = cidOf(w.creep)
	RemoveCreep(w.creep)
	w.targets = {}
	read(w)
	local e = ends(w)
	check("end gone: the creep dead ends it", #lines(e, "phase=approach_end") == 1 and field(lines(e, "phase=approach_end")[1], "why") == "gone" and tonumber(field(lines(e, "phase=approach_end")[1], "aps")) > 0.1, table.concat(e, " | "))
	check("end gone: no start, no end line of the attempt, the claim released", #lines(e, "phase=start") == 0 and #lines(e, "phase=end") == 0 and #claimsOn(gid) == 0 and w.D.Soft(w.core) == false)

	w = world()
	read(w)
	-- The creep turned away and is 1,700 off: no second inside the 4 s horizon brings the walk-in on time.
	w.creep.loc = Vector(1700, -5000)
	w.creep.GetExtrapolatedLocation = function(c) return c.loc end
	read(w)
	e = ends(w)
	check("end far: a creep that no longer closes on the hero fails the rule again", field(lines(e, "phase=approach_end")[1], "why") == "far", table.concat(e, " | "))
	local out = read(w)
	check("end far: the creep's approach try is spent, it is not begun again", w.starts == 1 and #lines(out, "phase=approach") == 0)

	w = world()
	read(w)
	local cid = cidOf(w.creep)
	package.loaded["bots/FunLib/humaniser/claims"].Take("creep:" .. cid, { pid = 2, rank = 60, k = "lh" })
	read(w)
	e = ends(w)
	check("end claimed: a teammate's claim ends it", field(lines(e, "phase=approach_end")[1], "why") == "claimed", table.concat(e, " | "))

	w = world()
	read(w)
	arrive(w)
	local foe = MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(800, -5000) })
	foe.dmg, foe.range, foe.spa = 55, 150, 1.4
	read(w, 1.2)
	e = ends(w)
	check("end refused: the cell rule's refusal at the hand-over (an enemy hero that reaches the creep first) ends it refused:race, no start", field(lines(e, "phase=approach_end")[1], "why") == "refused:race" and #lines(e, "phase=start") == 0, table.concat(e, " | "))
end

do -- Valve's mode takes the hero in the soft phase: the rule is asked on at the reads, a cut ends it without spending the try, and the next read asks the go afresh
	local w = world()
	read(w)
	w.core.mode = dota.BotMode.Attack
	check("cut: the creep read still asks the rule while Valve's attack has the hero", #read(w) == 0 and w.gen ~= nil and w.starts == 1)
	local e = capture(function() w.onEnd({ success = false, reason = "preempted", message = "mode=" .. dota.BotMode.Attack }) end)
	local ae = lines(e, "phase=approach_end")[1]
	check("cut: the runner's cut ends it cut:<mode>", field(ae, "why") == "cut:attack" and field(ae, "cut") == "attack", tostring(ae))
	w.core.mode = dota.BotMode.None
	local out = read(w)
	check("cut: back with the hero, the next read begins a new approach on the same creep (the try is not spent), with its own aid", w.starts == 2 and #lines(out, "phase=approach") == 1 and field(lines(out, "phase=approach")[1], "aid") ~= field(ae, "aid"), table.concat(out, " | "))
end

do -- controls: where the approach must not begin
	local w = world()
	w.targets[1].dies = 0.5
	read(w)
	check("control: a creep that dies to the others' hits before the hero can be in range is not approached", w.starts == 0)

	w = world()
	local other = MakeCreep({ team = 3, x = 100, y = -5000, hp = 80, name = MELEE })
	table.insert(w.targets, { creep = other, kind = "lasthit", eta = 3.8, due = 3.8, walk = 0, dies = 6, ranged = false })
	read(w)
	check("control: another last hit of the hero's own comes due where it stands first (given): no approach", w.starts == 0)

	w = world({ pos = 4 })
	read(w)
	check("control: a support is not approached", w.starts == 0 and w.within ~= 4)

	w = world({ melee = false })
	read(w)
	check("control: a creep the row does not own (a melee creep without CoreMeleeCreeps) is not approached", w.starts == 0)

	w = world()
	package.loaded["bots/FunLib/humaniser/claims"].Take("creep:1", { pid = 2, rank = 60, k = "lh" })
	read(w)
	check("control: a creep a teammate holds is not approached", w.starts == 0)

	w = world()
	w.running = { name = "pull" }
	read(w)
	check("control: not over another task of the hero's", w.starts == 0)

	w = world()
	w.core.mode = dota.BotMode.Retreat
	read(w)
	check("control: not while stock's retreat has the hero", w.starts == 0)

	w = world()
	w.targets[1].due, w.targets[1].walk, w.targets[1].eta = 3.9, 5, 5
	w.creep.GetExtrapolatedLocation = function(c) return c.loc end
	read(w)
	check("control: a creep the walk cannot catch inside the horizon is far, none begun", w.starts == 0)
end

finish()
