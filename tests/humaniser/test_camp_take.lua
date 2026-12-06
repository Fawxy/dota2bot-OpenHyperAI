dofile(HARNESS_DIR .. "/lane_world.lua")
-- The camp take (camp_take.ts, slice oha-camp-cycle): the rule as a pure function, then the row under the decider in a lane world, then the
-- camp reads it rests on (camp_read's Peek, InReach and WaveAt).
local dota = require("bots/ts_libs/dota/index")
local Lane, FARM, LANING, RETREAT, DEFEND = dota.Lane, dota.BotMode.Farm, dota.BotMode.Laning, dota.BotMode.Retreat, dota.BotMode.DefendTowerBot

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

LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
local CT = require("bots/FunLib/humaniser/camp_take")

-- A large camp of 3 neutrals 1,200 from a full-HP 1,000 HP core at 300 speed, 1,200 from the lane's front, 40 s before the minute
-- mark: a walk of 1200 / 300 x 1.1 = 4.4 s each way and a clear of 12 s (away 20.8 s) losing 0.3 of max HP; 2 HP a second regenerates 120
-- of the 300 within the free minute, so the HP term is 0.25 x 180 = 45; 3 neutrals of 36.5 gold pay 109.5: net 64.5 with nothing missed.
local function inputs(o)
	local i = { n = 3, dist = 1200, back = 1200, creeps = 0, modeOk = true, toMark = 40, hpShare = 1, maxHP = 1000, regen = 2, moveSpeed = 300, planSecs = 12, planHP = 0.3, gold = 36.5 }
	for k, v in pairs(o or {}) do i[k] = v end
	return i
end
local function missing(n, gold) return function() return { n = n, gold = gold, fc = true, hz = 20 } end end
local none = missing(0, 0)

do -- the go case, and what the rule asks the forecast
	local asked
	local v = CT.Rule(inputs(), function(away) asked = away return { n = 0, gold = 0, fc = true, hz = away } end)
	check("go: a near camp holding neutrals, the wave dead, healthy, paying over the bar", v.go and v.want and v.why == "ok", v.why)
	check("go: the forecast is asked for the walk there, the clear and the walk to the lane's front", math.abs(asked - 20.8) < 1e-6, asked)
	check("go: the net is the camp's gold less the HP beyond a minute's regeneration", math.abs(v.net - (109.5 - 45)) < 1e-6, v.net)
	check("go: camps are ranked by net per second away", math.abs(v.rate - 64.5 / 20.8) < 1e-6, v.rate)
end

-- Each control changes one input of the go case and fails for its own reason.
do
	local v = CT.Rule(inputs({ creeps = 1 }), none)
	check("control quiet: an enemy lane creep in range holds a trip that is wanted", not v.go and v.want and v.why == "quiet", v.why)
	v = CT.Rule(inputs({ n = 0 }), none)
	check("control empty: a camp holding nothing", not v.go and not v.want and v.why == "empty", v.why)
	v = CT.Rule(inputs({ back = 9000 }), none)
	check("control far: a camp whose way back to the lane makes the trip over 45 s", not v.go and v.why == "far" and v.away > 45, v.why .. " " .. v.away)
	v = CT.Rule(inputs({ hpShare = 0.65 }), none)
	check("control hp: 0.65 less the clear's 0.3 is under 0.4", not v.go and v.why == "hp", v.why)
	v = CT.Rule(inputs({ planHP = 0.35 }), none)
	check("control hp: a clear costing over 0.3 of max HP is not begun at full HP either", not v.go and v.why == "hp", v.why)
	v = CT.Rule(inputs(), missing(4, 158))
	check("control price: four lane creeps dying while away cost more than the camp", not v.go and v.why == "price" and v.net < 15, v.why .. " " .. v.net)
	v = CT.Rule(inputs({ modeOk = false }), none)
	check("control mode: a hero in a mode no trip starts from", not v.go and not v.want and v.why == "mode", v.why)
end

do -- the minute mark: a clear that would hold the box at the spawn waits; one that ends before it, or begins after it, goes
	local v = CT.Rule(inputs({ toMark = 15 }), none)
	check("mark: arriving at 4.4 s and clearing to 16.4 s with the mark at 15 s is wanted and waits", not v.go and v.want and v.why == "mark", v.why)
	check("mark: 3 s of margin for the hero to leave the box", CT.Rule(inputs({ toMark = 19 }), none).why == "mark" and CT.Rule(inputs({ toMark = 19.5 }), none).go)
	check("mark: a hero that arrives after the mark clears the fresh camp", CT.Rule(inputs({ toMark = 4 }), none).go)
	check("mark: the wave is asked after the mark, so a slot that waited on both says quiet only when the mark is clear",
		CT.Rule(inputs({ toMark = 15, creeps = 2 }), none).why == "mark" and CT.Rule(inputs({ creeps = 2 }), none).why == "quiet")
end

do -- HP the hero has back within the free minute costs nothing; HP beyond it is paid for
	check("regen: 5 HP a second covers the clear's 300 HP, so the net is the camp's gold", math.abs(CT.Rule(inputs({ regen = 5 }), none).net - 109.5) < 1e-6)
	local v = CT.Rule(inputs({ regen = 0, gold = 25 }), none)
	check("regen: with none the same clear costs 75 gold, and a camp paying 75 does not go", v.why == "price" and math.abs(v.net) < 1e-6, v.why .. " " .. v.net)
end

do -- the price reads the forecast at the hero's own away: a farther camp costs the next wave
	local function wave(away) if away > 22 then return { n = 4, gold = 158, fc = true, hz = away } end return { n = 0, gold = 0, fc = true, hz = away } end
	check("away: 20.8 s away is back before the wave", CT.Rule(inputs(), wave).go)
	local v = CT.Rule(inputs({ dist = 1700, back = 1700 }), wave)
	check("away: 24.5 s away is not, and only the price says so", not v.go and v.why == "price", v.why)
end

do -- the wave is the last part asked, so `quiet` means only the wave is in the way
	check("order: a trip that does not pay is not wanted, whatever the wave", CT.Rule(inputs({ creeps = 2 }), missing(4, 158)).why == "price")
	check("order: hp before price", CT.Rule(inputs({ hpShare = 0.5 }), missing(4, 158)).why == "hp")
end

do -- which camp is offered
	local ok, quiet, price = CT.Rule(inputs(), none), CT.Rule(inputs({ creeps = 1, gold = 100 }), none), CT.Rule(inputs({ gold = 5 }), none)
	check("better: a go beats a richer camp that waits on the wave, which beats one that does not pay", CT.Better(ok, quiet) and CT.Better(quiet, price) and not CT.Better(price, ok))
	local near, far = CT.Rule(inputs(), none), CT.Rule(inputs({ dist = 2400, gold = 40 }), none)
	check("better: of two that go, the nearer paying less in all but more per second", far.net > near.net and CT.Better(near, far), near.rate .. " " .. far.rate)
end

do -- the trip's end from the engine's result
	check("end: the HP bar's interrupt is `hp`, the guard's `guard`, a lost host mode `cut`, the backstop `late`",
		CT.EndOf({ success = false, reason = "interrupted", message = "hp" }) == "hp" and CT.EndOf({ success = false, reason = "interrupted", message = "guard" }) == "guard"
			and CT.EndOf({ success = false, reason = "preempted" }) == "cut"
			and CT.EndOf({ success = false, reason = "timeout", message = "late" }) == "late")
	check("end: the verb's own message when it ends ok", CT.EndOf({ success = true, reason = "ok", message = "cleared" }) == "cleared")
end

-- The row in a lane world: the bot lane runs along y = -5000; a small camp 1,265 from the core, a large one 3,000 away. `on`: the switch.
-- The lane's forecast is stubbed (`w.dying`: their creeps dying within the trip).
local SMALL = Vector(1200, -5400)
local function world(o)
	o = o or {}
	package.loaded["bots/FunLib/engine/tasks"] = nil
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	package.loaded["bots/FunLib/custom_loader"].Ours.CampTake = o.on ~= false
	CURRENT_TEAM = 2
	OBSERVER = 1
	T = o.t or 301
	FOGGED = nil
	for k in pairs(NEUTRALS) do NEUTRALS[k] = nil end
	local function spawner(x, ty)
		return { team = 2, type = ty, location = Vector(x, -5400, 0), min = Vector(x - 150, -5550, 0), max = Vector(x + 150, -5250, 0), speed = 0 }
	end
	SPAWNERS = { spawner(1200, "small"), spawner(3000, "large") }
	LANE_FRONT[2][Lane.Bot] = 0.5
	require("bots/FunLib/humaniser/camps").ResetCache()
	local CR = require("bots/FunLib/humaniser/camp_read")
	CR.ResetCache()
	require("bots/FunLib/humaniser/camp_clear").ResetCache()
	require("bots/FunLib/humaniser/claims").ResetCache()
	local C = require("bots/FunLib/humaniser/camp_take")
	C.ResetCache()
	H.Decider.Reset()
	local core = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, -5000), hp = 1000, maxhp = 1000, level = 7 })
	core.pos, core.lane, core.mode, core.regen = o.pos or 1, Lane.Bot, LANING, 4
	-- 150 a hit each second: the clear model's three 300 HP neutrals take 7.8 s, so the trip is 20 s.
	core.dmg, core.spa = 150, 1
	local w = { H = H, C = C, CR = CR, core = core, dying = 0, kills = true }
	package.loaded["bots/FunLib/humaniser/lane_push"].Forecast = function()
		return { { t = 0, dead = { [2] = 0, [3] = 0 } }, { t = 5, dead = { [2] = 0, [3] = w.dying } } }
	end
	if o.camp ~= false then
		w.neutrals = {}
		for k = 1, 3 do w.neutrals[k] = MakeNeutral({ x = SMALL.x + 20 * k, y = SMALL.y }) end
	end
	return w
end

-- One decider round as mode_farm_generic wires it; the hero walks toward its last move order at 300 a second, and (`w.kills`) an attack
-- order kills its target.
local function frame(w, dt)
	local H, bot = w.H, w.core
	dt = dt or 0.1
	local n0 = #ACTIONS
	if w.retreat then H.Decider.NoteDesire(bot, "retreat", w.retreat) end
	w.desire = H.Decider.Host(bot, H.Chooser.Gate(bot, "farm", function() return 0 end))()
	if w.desire > 0 then
		bot.mode = FARM
		H.Decider.HostThink(bot, H.Chooser.HostThink(bot, "farm", function() return false end, function() return false end), function() return false end)()
	else
		bot.mode = w.retreat and RETREAT or (w.mode or LANING)
		w.goal = nil
	end
	for i = n0 + 1, #ACTIONS do
		local a = ACTIONS[i]
		if a.pid == bot.pid and a.kind == "MoveToLocation" then w.goal, w.target = Vector(a.args[1].x, a.args[1].y), nil end
		if a.pid == bot.pid and a.kind == "AttackUnit" then w.goal, w.target = nil, a.args[1] end
	end
	-- An attack order walks the hero into its range of the target first.
	local to = w.goal or (w.target ~= nil and not w.target.removed and w.target.loc) or nil
	if to ~= nil then
		local dx, dy = to.x - bot.loc.x, to.y - bot.loc.y
		local d = math.sqrt(dx * dx + dy * dy)
		local step = 300 * dt
		if w.target ~= nil and d <= bot:GetAttackRange() then
			if w.kills then
				local n = w.target
				for k = #NEUTRALS, 1, -1 do if NEUTRALS[k] == n then table.remove(NEUTRALS, k) n.hp = 0 n.removed = true bot.lh = (bot.lh or 0) + 1 end end
				w.target = nil
			end
		else
			bot.loc = d <= step and Vector(to.x, to.y) or Vector(bot.loc.x + dx / d * step, bot.loc.y + dy / d * step)
		end
	end
	T = T + dt
end
local function run(w, untilT) return capture(function() while T < untilT do frame(w) end end) end
local function choices(out) return lines(out, "kind=camptake") end

do -- the trip: started on a dead wave, walked, cleared, logged, and the camp's record corrected
	local w = world()
	local out = run(w, 303)
	run0 = out
	local ch = choices(out)
	check("go: one line for the slot, go=1 want=1 with the attempt's id, the small camp and the slot's first second",
		#ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "want") == "1" and field(ch[1], "aid") ~= nil and field(ch[1], "ctidx") == "1"
			and field(ch[1], "slot") == "300" and field(ch[1], "ctwhy") == "ok" and field(ch[1], "src") == "own", table.concat(ch, " | "))
	check("go: the camp 3,000 away is not priced", field(ch[1], "ctcamps") == "1", ch[1])
	local starts = lines(out, "ev=job ")
	check("go: the job's start names the camp and shares the id", field(starts[1], "job") == "camptake" and field(starts[1], "phase") == "start"
		and field(starts[1], "tgt") == "camp:1" and field(starts[1], "aid") == field(ch[1], "aid"), starts[1])
	check("go: held under the farm host on the decider's hard hold", w.C.Running(w.core) and w.core.mode == FARM and w.desire == w.H.Decider.HARD, w.desire)
	check("go: stock's creep-damage retreat and idle check leave the trip alone, and its casts stay free",
		w.H.Chooser.PullsNeutrals(w.core) and w.H.Chooser.HoldsIdle(w.core) and not w.H.Chooser.HoldsCasts(w.core))
	check("go: the camp is this hero's claim", #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 1)
	out = run(w, 312)
	local trip = lines(out, "ev=camp_trip")
	check("clear: one result line, cleared, three neutrals seen and three last hits, the go line's id",
		#trip == 1 and field(trip[1], "why") == "cleared" and field(trip[1], "res") == "ok" and field(trip[1], "n0") == "3" and field(trip[1], "kills") == "3"
			and field(trip[1], "aid") == field(ch[1], "aid") and field(trip[1], "camp") == "1", trip[1])
	check("clear: the phases were the walk and the clear, both hard", #lines(out, "phase=farm hold=hard") == 1, table.concat(lines(out, " hold="), " | "))
	check("clear: the hero is handed back and the claim released", not w.C.Running(w.core) and w.core.mode == LANING and #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0)
	check("clear: the camp's record is what the hero left, so the same camp is not taken again", w.CR.Peek(require("bots/FunLib/humaniser/camps").Spawners()[1]).n == 0)
	-- The next slots: the camp is empty until the minute's spawn; then the hero's own clear prices it.
	out = run(w, 362)
	ch = choices(out)
	check("after: the next slot ends unstarted on the empty camp, one line", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "empty" and field(ch[1], "want") == "0"
		and field(ch[1], "slot") == "330", table.concat(ch, " | "))
	for k = 1, 3 do MakeNeutral({ x = SMALL.x + 20 * k, y = SMALL.y }) end
	out = run(w, 366)
	ch = lines(choices(out), "go=1")
	local cfs = tonumber(field(trip[1], "cfs"))
	check("factor: the first trip was priced with none and taught one, its clear's seconds over the model's for the neutrals at the engage",
		field(lines(choices(run0), "go=1")[1], "ctcset") == "none" and cfs ~= nil and tonumber(field(trip[1], "msecs")) > 0 and field(trip[1], "nm") == "3"
			and field(trip[1], "pool") == "900" and math.abs(cfs - tonumber(field(trip[1], "clear")) / tonumber(field(trip[1], "msecs"))) < 0.05, trip[1])
	local secs, msecs = tonumber(field(ch[1], "ctsecs")), tonumber(field(ch[1], "ctmsecs"))
	check("factor: the second trip is priced by the model times that factor, from one clear without casts, of the same camp type",
		#ch == 1 and field(ch[1], "ctcset") == "off" and field(ch[1], "ctfn") == "1" and field(ch[1], "ctfnh") == "1" and field(ch[1], "ctbase") == "model" and math.abs(secs - msecs * cfs) < 0.15 and secs < msecs, table.concat(choices(out), " | "))
end

do -- the wave in the way: held, then started when it dies; a slot that ends held says so
	local w = world()
	local creep = MakeCreep({ team = 3, x = 500, y = -5000, hp = 500 })
	local out = run(w, 310)
	check("quiet: an enemy lane creep within 1,200 starts nothing and writes nothing yet", #choices(out) == 0 and not w.C.Running(w.core) and w.desire == 0, table.concat(choices(out), " | "))
	RemoveCreep(creep)
	out = run(w, 313)
	local ch = choices(out)
	check("quiet: the creep dead, the trip starts in the same slot", #ch == 1 and field(ch[1], "go") == "1" and w.C.Running(w.core), table.concat(ch, " | "))

	w = world()
	MakeCreep({ team = 3, x = 500, y = -5000, hp = 500 })
	out = run(w, 333)
	ch = choices(out)
	check("quiet: a slot held to its end is one line, wanted and not gone, why=quiet", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "want") == "1"
		and field(ch[1], "why") == "quiet" and field(ch[1], "slot") == "300" and field(ch[1], "ctq") == "1", table.concat(ch, " | "))
	check("quiet: the line counts the slot's reads, none of them with the wave dead", (field(ch[1], "ctreads") or ""):find("^quiet:%d+$") ~= nil and field(ch[1], "ctdead") == "0"
		and field(ch[1], "ctdwhy") == nil, ch[1])
end

do -- a trip that would cost the next wave is not taken
	local w = world()
	w.dying = 4
	local out = run(w, 333)
	local ch = choices(out)
	check("price: four creeps dying in the lane while away, no start, the slot's line says price", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "price"
		and field(ch[1], "ctmn") == "4" and not w.C.Running(w.core), table.concat(ch, " | "))
	check("price: the line says what the dead-wave reads answered", tonumber(field(ch[1], "ctdead")) > 20 and field(ch[1], "ctdwhy") == "price" and field(ch[1], "ctdmn") == "4", ch[1])
end

do -- the minute mark in the world: 14 s before it the trip waits, and starts once the hero would arrive after it
	local w = world({ t = 346 })
	local out = run(w, 350)
	check("mark: a clear that would hold the box at 6:00 is not begun, and nothing is written yet", #choices(out) == 0 and not w.C.Running(w.core), table.concat(choices(out), " | "))
	out = run(w, 358)
	local ch = choices(out)
	check("mark: it starts in the same slot once the walk ends after the mark", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "slot") == "330" and w.C.Running(w.core)
		and (field(ch[1], "ctreads") or ""):find("mark:", 1, true) ~= nil, table.concat(ch, " | "))
end

do -- the HP bar ends a running trip
	local w = world()
	w.kills = false
	run(w, 304)
	check("hp: the trip runs", w.C.Running(w.core))
	w.core.hp = 300
	local out = run(w, 305)
	local trip = lines(out, "ev=camp_trip")
	check("hp: under 0.35 of max HP the trip ends `hp` and the hero is stock's", #trip == 1 and field(trip[1], "why") == "hp" and field(trip[1], "res") == "fail"
		and not w.C.Running(w.core) and w.desire == 0, table.concat(trip, " | "))
	local ends = lines(out, "phase=end")
	check("hp: the job's end carries the same reason", #ends == 1 and field(ends[1], "why") == "hp", ends[1])
end

do -- the guard: at a neutral's death the rest is projected from what the clear has cost per HP of pool killed
	local function guarded(hpAfter)
		local w = world()
		w.kills = false
		w.core.hp = 600
		run(w, 304)
		local engaged = w.C.Running(w.core)
		-- One of the three 300 HP neutrals dies; the hero has lost hpAfter of its 600.
		local n = table.remove(NEUTRALS, 1)
		n.hp, n.removed = 0, true
		w.core.hp = hpAfter
		return w, engaged, lines(run(w, 305), "ev=camp_trip")
	end
	local w, engaged, trip = guarded(450)
	check("guard: 0.15 lost for a third of the pool projects 0.3 for the rest; 0.45 less it is under 0.35, so the hero leaves `guard`",
		engaged and #trip == 1 and field(trip[1], "why") == "guard" and field(trip[1], "gproj") == "0.300" and not w.C.Running(w.core), table.concat(trip, " | "))
	check("guard: the clear it left still teaches its factors (a third of the pool killed)", field(trip[1], "kshare") == "0.330" and field(trip[1], "cfs") ~= nil, trip[1])
	w, engaged, trip = guarded(550)
	check("control guard: 0.05 for a third projects 0.1, 0.55 less it stays over 0.35, the clear goes on", engaged and #trip == 0 and w.C.Running(w.core), table.concat(trip, " | "))
end

do -- a clear of more neutrals than the engage saw teaches nothing: its cost is not the cost of the neutrals the model priced
	local w = world()
	w.kills = false
	run(w, 304)
	MakeNeutral({ x = SMALL.x + 80, y = SMALL.y })
	w.kills = true
	local trip = lines(run(w, 312), "ev=camp_trip")
	check("unseen: a fourth neutral fought after the engage's three, cleared, no factor taught", #trip == 1 and field(trip[1], "why") == "cleared" and field(trip[1], "nm") == "3"
		and field(trip[1], "kills") == "4" and field(trip[1], "cfs") == nil, table.concat(trip, " | "))
end

do -- the mana a clear spends: the sum of its drops; regen at full mana is no spend
	local w = world()
	w.kills = false
	w.core.mregen = 2
	run(w, 304)
	w.core.mana = 20
	w.kills = true
	local trip = lines(run(w, 312), "ev=camp_trip")
	check("mana: 80 spent mid-clear is a clear with casts", #trip == 1 and field(trip[1], "spend") == "80" and field(trip[1], "cast") == "1", table.concat(trip, " | "))
	w = world()
	w.core.mregen = 2
	trip = lines(run(w, 312), "ev=camp_trip")
	check("control mana: full mana throughout, 2 a second of regen, is no spend and no casts", #trip == 1 and field(trip[1], "spend") == "0" and field(trip[1], "cast") == "0", table.concat(trip, " | "))
end

do -- the judging draw (Ours.CampDraw): once a slot at its first go; a skip closes the slot, a go carries the draw
	local w = world()
	package.loaded["bots/FunLib/custom_loader"].Ours.CampDraw = true
	RANDOM_FRACTION = 0.9
	local out = run(w, 329)
	local ch = choices(out)
	check("draw: a skip writes the slot's one line, wanted, not gone, why=skip ctdraw=skip, and starts nothing for the rest of the slot",
		#ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "want") == "1" and field(ch[1], "why") == "skip" and field(ch[1], "ctdraw") == "skip"
			and field(ch[1], "slot") == "300" and not w.C.Running(w.core) and #lines(out, "ev=job ") == 0, table.concat(ch, " | "))
	RANDOM_FRACTION = 0.1
	ch = choices(run(w, 333))
	check("draw: the next slot is drawn afresh; a go starts the trip and its line carries the draw",
		#ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "ctdraw") == "go" and field(ch[1], "slot") == "330" and w.C.Running(w.core), table.concat(ch, " | "))
	RANDOM_FRACTION = nil
	w = world()
	ch = choices(run(w, 303))
	check("control draw: switched off, the go has no draw", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "ctdraw") == nil, table.concat(ch, " | "))
end

do -- a camp the rules filled but something else emptied: seen empty on the walk in, the trip ends before the camp
	local w = world({ camp = false })
	FOGGED = function(v) return math.abs(v.x - SMALL.x) < 600 and math.abs(v.y - SMALL.y) < 600 end
	local out = run(w, 302)
	check("empty: with the camp in fog the record's set is taken on trust", #lines(choices(out), "go=1") == 1 and field(choices(out)[1], "ctsrc") == "rules", table.concat(choices(out), " | "))
	FOGGED = nil
	out = run(w, 304)
	local trip = lines(out, "ev=camp_trip")
	check("empty: its origin in sight and nothing there ends the trip `empty` on the walk, before the camp is reached",
		#trip == 1 and field(trip[1], "why") == "empty" and field(trip[1], "n0") == "0" and tonumber(field(trip[1], "away")) < 3, table.concat(trip, " | "))
end

do -- stock's retreat takes the hero from a trip
	local w = world()
	w.kills = false
	run(w, 303)
	w.retreat = 1.1
	local out = run(w, 306)
	local ends = lines(out, "phase=end")
	check("retreat: the decider lets go, the engine ends the trip and its end names the retreat", #ends == 1 and field(ends[1], "cut") == "retreat" and not w.C.Running(w.core), table.concat(ends, " | "))
	check("retreat: the result line says cut", field(lines(out, "ev=camp_trip")[1], "why") == "cut")
end

do -- whom and when the row leaves alone
	local w = world({ pos = 5 })
	check("who: a support is not asked", #choices(run(w, 333)) == 0 and not w.C.Running(w.core))
	w = world()
	w.core.alive = false
	check("who: a dead core has no opportunity and no line", #choices(run(w, 333)) == 0)
	-- No level bar: with no factor the small camp's table, 0.12 of max HP at level 6 and 1.25 times more each level below, times the 1.5 margin.
	w = world()
	w.core.level = 4
	local lv = choices(run(w, 303))
	check("level: a level 4 core with no factor goes, priced from the table: 0.12 x 1.56 x 1.5 = 0.28, under the 0.3 bar",
		#lv == 1 and field(lv[1], "go") == "1" and field(lv[1], "ctcset") == "none" and field(lv[1], "ctbase") == "table" and field(lv[1], "ctphp") == "0.280", table.concat(lv, " | "))
	w = world()
	w.core.level = 3
	lv = choices(run(w, 333))
	check("control level: at level 3 the same price is 0.35, over the bar: refused on hp, not on the level", #lv == 1 and field(lv[1], "go") == "0" and field(lv[1], "why") == "hp", table.concat(lv, " | "))
	w = world()
	lv = choices(run(w, 303))
	check("level: from level 6, where the table is fitted, a first price takes it as it is: 0.12 x 0.8 at level 7",
		#lv == 1 and field(lv[1], "ctcset") == "none" and field(lv[1], "ctbase") == "table" and field(lv[1], "ctphp") == "0.100", table.concat(lv, " | "))
	w = world()
	w.mode = DEFEND
	w.core.mode = DEFEND
	local ch = choices(run(w, 333))
	check("mode: a core defending a tower is not taken; the slot's line says mode", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "mode" and field(ch[1], "ctmode") ~= nil, table.concat(ch, " | "))
	w = world()
	require("bots/FunLib/humaniser/claims").Take("camp:1", { pid = 3, row = "pull" })
	check("claim: a camp another hero of ours holds is not priced", #choices(run(w, 333)) == 0 and not w.C.Running(w.core))
	require("bots/FunLib/humaniser/claims").ResetCache()
end

do -- switched off: the decider writes the slot as a shadow at the moment the row would leave, and stock keeps the hero
	local w = world({ on = false })
	local out = run(w, 329)
	local ch = choices(out)
	check("shadow: one line for the slot, go=0 why=off src=shadow want=1, the rule's own answer on it", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "off"
		and field(ch[1], "src") == "shadow" and field(ch[1], "want") == "1" and field(ch[1], "ctwhy") == "ok" and field(ch[1], "slot") == "300", table.concat(ch, " | "))
	check("shadow: nothing started and no hold", #lines(out, "ev=job ") == 0 and not w.C.Running(w.core) and w.desire == 0)
	w = world({ on = false })
	w.dying = 4
	ch = choices(run(w, 333))
	check("shadow: a slot the rule refuses is counted too, at its end", #ch == 1 and field(ch[1], "why") == "off" and field(ch[1], "want") == "0" and field(ch[1], "ctwhy") == "price", table.concat(ch, " | "))
end

-- camp_read: the reads the row rests on.
local function campWorld()
	LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	CURRENT_TEAM = 2
	T = 300
	local function spawner(x, ty)
		return { team = 2, type = ty, location = Vector(x, -5400, 0), min = Vector(x - 150, -5550, 0), max = Vector(x + 150, -5250, 0), speed = 0 }
	end
	SPAWNERS = { spawner(1200, "small"), spawner(3000, "large") }
	require("bots/FunLib/humaniser/camps").ResetCache()
	local CR = require("bots/FunLib/humaniser/camp_read")
	CR.ResetCache()
	return { CR = CR }
end

do -- Peek writes nothing: a first Known after minutes of Peeks is what a world with no Peek answers, age included
	local function known(peek)
		local w = campWorld()
		local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
		if peek == "peek" then for t = 130, 400, 30 do T = t w.CR.Peek(sp) end end
		if peek == "known" then for t = 130, 400, 30 do T = t w.CR.Known(sp) end end
		T = 420
		local k = w.CR.Known(sp)
		return k.n .. "/" .. k.src .. "/" .. k.age .. "/" .. k.held
	end
	check("peek: Known after Peeks equals Known in a world with none", known("peek") == known("none"), known("peek") .. " vs " .. known("none"))
	check("control: Known itself creates the record, so its age differs", known("known") ~= known("none"), known("known"))
	local w = campWorld()
	local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
	T = 300
	local p = w.CR.Peek(sp)
	check("peek: a camp with no record answers the spawn rule's set", p.n == 3 and p.src == "rules", p.n .. p.src)
end

do -- the camps in reach of a point, nearest first
	local w = campWorld()
	local near = w.CR.InReach(Vector(0, -5000), 2400)
	check("in reach: only the camp inside 2,400", #near == 1 and near[1].spawner.idx == 1, #near)
	local both = w.CR.InReach(Vector(0, -5000), 4000)
	check("in reach: both within 4,000, the nearer first", #both == 2 and both[1].spawner.idx == 1 and both[1].dist < both[2].dist)
	check("in reach: the distance is to the box centre", math.abs(both[1].dist - math.sqrt(1200 ^ 2 + 400 ^ 2)) < 1e-6, both[1].dist)
end

do -- the frame's census: one scan of each list for every asker, a new one when the clock moves, and their unseen creeps are not counted
	local w = campWorld()
	local sps = require("bots/FunLib/humaniser/camps").Spawners()
	MakeCreep({ team = 2, x = 1200, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	MakeCreep({ team = 3, x = 1100, y = -5300, hp = 500, name = "npc_dota_creep_badguys_melee" })
	MakeCreep({ team = 3, x = 1150, y = -5350, hp = 500, name = "npc_dota_creep_badguys_melee" }).unseen = true
	MakeCreep({ team = 2, x = 2100, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	local UT = require("bots/ts_libs/dota/index").UnitType
	GETUNITLIST_CALLS = {}
	T = T + 1
	local a, b = w.CR.WaveAt(sps[1]), w.CR.WaveAt(sps[2])
	check("census: two askers in a frame scan each list once", GETUNITLIST_CALLS[UT.AlliedCreeps] == 1 and GETUNITLIST_CALLS[UT.EnemyCreeps] == 1, tostring(GETUNITLIST_CALLS[UT.AlliedCreeps]) .. "/" .. tostring(GETUNITLIST_CALLS[UT.EnemyCreeps]))
	check("census: one of ours and one seen creep of theirs within 700 of the near camp, none at the far one; the unseen one and the one 900 from both are left out", a.own == 1 and a.foe == 1 and b.own == 0 and b.foe == 0, a.own .. "/" .. a.foe)
	MakeCreep({ team = 2, x = 1250, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	check("census: the same frame answers from its scan, not a new one", w.CR.WaveAt(sps[1]).own == 1)
	T = T + 0.1
	check("census: a later frame scans again and sees the creep that came", w.CR.WaveAt(sps[1]).own == 2 and GETUNITLIST_CALLS[UT.AlliedCreeps] == 2, GETUNITLIST_CALLS[UT.AlliedCreeps])
end

finish()
