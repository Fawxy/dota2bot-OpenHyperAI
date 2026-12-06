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
-- of the 300 within the free minute, so the HP term is 0.25 x 180 = 45; 3 neutrals of 36.5 gold pay 109.5: net 64.5 with a lane paying
-- nothing. The hero stands at its lane's front (`backNow` 0).
local WAVE = (3 * 37 + 47) / 4
local function inputs(o)
	local i = { n = 3, dist = 1200, back = 1200, creeps = 0, modeOk = true, toMark = 40, hpShare = 1, maxHP = 1000, regen = 2, moveSpeed = 300, planSecs = 12, planHP = 0.3, gold = 36.5,
		laneRate = 0, backNow = 0, left = false, gone = 0 }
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
end

do -- the lane's side: the hero's lane rate x 0.4 x the seconds the camp keeps it away beyond walking back now, at a lane creep's gold
	local at = CT.Rule(inputs({ laneRate = 0.15 }), none)
	check("lane: at its lane's front a 9 a minute lane is charged 0.15 x 0.4 x 20.8 s of last hits",
		math.abs(at.absent - 20.8) < 1e-6 and math.abs(at.charge - 0.15 * 0.4 * 20.8 * WAVE) < 1e-6 and math.abs(at.net - (109.5 - 45 - at.charge)) < 1e-6 and at.go, at.charge)
	local busy = CT.Rule(inputs({ laneRate = 0.2 }), none)
	check("lane: the same camp from a lane paying 12 a minute does not pay", busy.why == "price" and busy.net < 15, busy.why .. " " .. busy.net)
	-- 1,500 from the front: walking back now takes 5.5 s, so the camp keeps it away 15.3 s more, not 20.8.
	local jungle = CT.Rule(inputs({ laneRate = 0.2, backNow = 1500 }), none)
	check("lane: from 1,500 off its front the same camp is charged only the seconds beyond walking back now, and goes",
		math.abs(jungle.absent - (20.8 - 5.5)) < 1e-6 and jungle.go and jungle.charge < busy.charge, jungle.absent .. " " .. jungle.why)
	local behind = CT.Rule(inputs({ laneRate = 0.25, backNow = 9000 }), none)
	check("lane: a camp on the way back costs the lane nothing", behind.absent == 0 and behind.charge == 0, behind.absent)
	-- 20 s into a chain the same camp's absence runs from 20 to 40.8 s: 10 s at 0.4 of the rate, 10.8 s past the wave gap at all of it.
	local later = CT.Rule(inputs({ laneRate = 0.15, gone = 20 }), none)
	check("lane: a continuation 20 s after leaving pays the full rate for its seconds past 30",
		math.abs(later.chA - 0.15 * 0.4 * 10 * WAVE) < 1e-6 and math.abs(later.chB - 0.15 * 10.8 * WAVE) < 1e-6 and later.charge > at.charge and at.chB == 0, later.chA .. " " .. later.chB)
	check("lane: the forecast is logged and not charged", CT.Rule(inputs(), missing(4, 158)).go and CT.Rule(inputs(), missing(4, 158)).missed.n == 4)
end

-- Each control changes one input of the go case and fails for its own reason.
do
	local v = CT.Rule(inputs({ creeps = 1 }), none)
	check("control quiet: an enemy lane creep in range holds a trip that is wanted", not v.go and v.want and v.why == "quiet", v.why)
	v = CT.Rule(inputs({ n = 0 }), none)
	check("control empty: a camp holding nothing", not v.go and not v.want and v.why == "empty", v.why)
	v = CT.Rule(inputs({ back = 30000 }), none)
	check("control far: a leg over the 120 s backstop", not v.go and v.why == "far" and v.away > 120, v.why .. " " .. v.away)
	check("control far: the backstop is on the chain: 20.8 s more after 100 s gone is over it, after 99 s not",
		CT.Rule(inputs({ gone = 100 }), none).why == "far" and CT.Rule(inputs({ gone = 99 }), none).go)
	v = CT.Rule(inputs({ left = true }), none)
	check("control left: a camp the hero left on the guard, not yet healed, is not wanted", not v.go and not v.want and v.why == "left", v.why)
	v = CT.Rule(inputs({ hpShare = 0.65 }), none)
	check("control hp: 0.65 less the clear's 0.3 is under 0.4", not v.go and v.why == "hp", v.why)
	v = CT.Rule(inputs({ planHP = 0.35 }), none)
	check("control hp: a clear costing over 0.3 of max HP is not begun at full HP either", not v.go and v.why == "hp", v.why)
	v = CT.Rule(inputs({ laneRate = 0.25 }), none)
	check("control price: a lane paying 15 a minute costs more than the camp", not v.go and v.why == "price" and v.net < 15, v.why .. " " .. v.net)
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

do -- the wave is the last part asked, so `quiet` means only the wave is in the way
	check("order: a trip that does not pay is not wanted, whatever the wave", CT.Rule(inputs({ creeps = 2, laneRate = 0.25 }), none).why == "price")
	check("order: hp before price", CT.Rule(inputs({ hpShare = 0.5, laneRate = 0.25 }), none).why == "hp")
end

do -- which camp is offered
	local ok, quiet, price = CT.Rule(inputs(), none), CT.Rule(inputs({ creeps = 1, gold = 100 }), none), CT.Rule(inputs({ gold = 5 }), none)
	check("better: a go beats a richer camp that waits on the wave, which beats one that does not pay", CT.Better(ok, quiet) and CT.Better(quiet, price) and not CT.Better(price, ok))
	-- Time is in the lane charge, so camps are ranked by net: with a lane paying nothing the farther camp paying more wins; with a
	-- 12 a minute lane its extra 4.4 s cost more than its extra 10.5 gold.
	local near, far = CT.Rule(inputs(), none), CT.Rule(inputs({ dist = 2400, gold = 40 }), none)
	check("better: a quiet lane, the farther camp paying more in all", far.net > near.net and CT.Better(far, near), near.net .. " " .. far.net)
	near, far = CT.Rule(inputs({ laneRate = 0.2 }), none), CT.Rule(inputs({ dist = 2400, gold = 40, laneRate = 0.2 }), none)
	check("better: a lane paying 12 a minute, the nearer nets more", near.net > far.net and CT.Better(near, far), near.net .. " " .. far.net)
end

-- The two-camp shadow: 1,500 off its front on a 15 a minute lane, a camp paying 75 nets 75 less 0.25 x 0.4 x 15.3 s of last hits, under
-- the bar; a second such camp 600 beyond it and as far from the front shares the walk back, so the pair is charged 29.5 s for 150 gold.
do
	local i = inputs({ laneRate = 0.25, backNow = 1500, gold = 25, planHP = 0.1 })
	local one = CT.Rule(i, none)
	local a = { idx = 1, x = 0, y = 0, value = 75, secs = 12, hp = 0.1 }
	local b = { idx = 2, x = 600, y = 0, value = 100, secs = 12, hp = 0.1 }
	local p = CT.PairNet(a, b, 1200, 1200, i)
	-- The pair's absence runs from 5.5 s (walking back now) to 35 s: 24.5 s at 0.4 of the lane rate, 5 s past the wave gap at all of it.
	check("pair: one camp alone does not pay; the pair, sharing the walk back, does, its seconds past 30 charged at the full rate", one.why == "price" and p ~= nil and p.net >= 15
		and math.abs(p.absent - 29.5) < 1e-6 and math.abs(p.net - (175 - 0.25 * WAVE * (0.4 * 24.5 + 5))) < 1e-6, one.net .. " " .. (p and p.net or "nil"))
	a.hp, b.hp = 0.25, 0.25
	check("pair: two clears each within 0.3 of max HP that together leave 0.8 HP under 0.4 are no pair",
		CT.PairNet(a, b, 1200, 1200, inputs({ laneRate = 0.25, backNow = 1500, hpShare = 0.8 })) == nil)
	check("control pair: from full HP the same two clears are a pair", CT.PairNet(a, b, 1200, 1200, i) ~= nil)
end

do -- the waves' contact from the hero's return, in a forecast run (fronts along the path; within 250 in contact)
	local function smp(t, r, d) return { t = 100 + t, front = { [2] = r, [3] = d }, dead = {} } end
	local run1 = { smp(0, 1000, 3000), smp(5, 1500, 2500), smp(10, 1900, 2100), smp(15, 1950, 2050), smp(20, 1950, nil) }
	check("wave: a hero back at 4 s waits 6 s for the waves to meet", CT.WaveMeet(run1, 4) == 6)
	check("wave: a hero back at 15 s finds them in contact since 10 s", CT.WaveMeet(run1, 15) == -5)
	check("wave: none after the enemy wave is gone", CT.WaveMeet(run1, 18) == nil)
end

do -- the trip's end from the engine's result
	check("end: the HP bar's interrupt is `hp`, the guard's `guard`, a lost host mode `cut`, the backstop `late`",
		CT.EndOf({ success = false, reason = "interrupted", message = "hp" }) == "hp" and CT.EndOf({ success = false, reason = "interrupted", message = "guard" }) == "guard"
			and CT.EndOf({ success = false, reason = "preempted" }) == "cut"
			and CT.EndOf({ success = false, reason = "timeout", message = "late" }) == "late")
	check("end: the verb's own message when it ends ok", CT.EndOf({ success = true, reason = "ok", message = "cleared" }) == "cleared")
end

-- The row in a lane world: the bot lane runs along y = -5000; a small camp 1,265 from the core, a large one 3,000 away (empty unless a test
-- fills it). `on`: the switch.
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
		return { { t = 0, front = {}, dead = { [2] = 0, [3] = 0 } }, { t = 5, front = {}, dead = { [2] = 0, [3] = w.dying } } }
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
	check("go: the camp of the hero's side 3,000 away is priced too (empty, so not the best)", field(ch[1], "ctcamps") == "2", ch[1])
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

-- A lane that pays: from 4:41, an enemy creep holds the trip (`quiet`) for 20 s while the hero takes a last hit every 2.5 s; the tick before the wave
-- dies has seen 7 of them (21 a minute). `lh` false: the same 20 s with no last hit.
local function laned(w, lh)
	local creep = MakeCreep({ team = 3, x = 500, y = -5000, hp = 500 })
	local n = 0
	capture(function() while T < 301 do frame(w) n = n + 1 if lh ~= false and n % 25 == 0 then w.core.lh = (w.core.lh or 0) + 1 end end end)
	RemoveCreep(creep)
end

do -- a trip that would cost the hero's own lane more than the camp is not taken
	local w = world({ t = 281 })
	laned(w)
	check("lane rate: 7 last hits over 20 s of lane time", math.abs(w.C.LaneRate(1).rate - 0.35) < 0.02 and math.abs(w.C.LaneRate(1).secs - 20) < 0.5, w.C.LaneRate(1).rate)
	local ch = choices(run(w, 333))
	check("price: the lane's rate, falling with each second it pays nothing, still charges the 16.3 s away more than the camp's 53 to the slot's end: its best read, 8 last hits over 48 s, 43 gold", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "price"
		and field(ch[1], "ctlr") == "10" and field(ch[1], "ctlsec") == "48" and field(ch[1], "ctlc") == "43" and not w.C.Running(w.core), table.concat(ch, " | "))
	check("price: the line says what the dead-wave reads answered", tonumber(field(ch[1], "ctdead")) > 8 and field(ch[1], "ctdwhy") == "price", ch[1])
	w = world({ t = 281 })
	laned(w, false)
	ch = lines(choices(run(w, 303)), "go=1")
	check("control price: the same 20 s with no last hit, the lane charges nothing and the trip starts", #ch == 1 and field(ch[1], "ctlc") == "0" and w.C.Running(w.core), table.concat(ch, " | "))
	local trip = lines(run(w, 320), "ev=camp_trip")
	check("lane rate: the trip's seconds and its neutral kills are not lane", #trip == 1 and tonumber(field(trip[1], "kills")) == 3 and w.C.LaneRate(1).rate == 0, w.C.LaneRate(1).rate)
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
	local cl = choices(run(w, 333))
	check("claim: a camp another hero of ours holds is not priced: the slot prices the empty large camp alone", #cl == 1 and field(cl[1], "ctcamps") == "1"
		and field(cl[1], "ctidx") == "2" and not w.C.Running(w.core), table.concat(cl, " | "))
	require("bots/FunLib/humaniser/claims").ResetCache()
end

do -- switched off: the decider writes the slot as a shadow at the moment the row would leave, and stock keeps the hero
	local w = world({ on = false })
	local out = run(w, 329)
	local ch = choices(out)
	check("shadow: one line for the slot, go=0 why=off src=shadow want=1, the rule's own answer on it", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "off"
		and field(ch[1], "src") == "shadow" and field(ch[1], "want") == "1" and field(ch[1], "ctwhy") == "ok" and field(ch[1], "slot") == "300", table.concat(ch, " | "))
	check("shadow: nothing started and no hold", #lines(out, "ev=job ") == 0 and not w.C.Running(w.core) and w.desire == 0)
	w = world({ on = false, t = 281 })
	laned(w)
	ch = choices(run(w, 333))
	check("shadow: a slot the rule refuses is counted too, at its end", #ch == 1 and field(ch[1], "why") == "off" and field(ch[1], "want") == "0" and field(ch[1], "ctwhy") == "price", table.concat(ch, " | "))
end

-- The chain: the large camp 3,000 from the lane, 1,800 beyond the small one, holds neutrals too. Its lane paying nothing, the hero takes the
-- larger first.
local LARGE = Vector(3000, -5400)
local function chained(o)
	local w = world(o)
	for k = 1, 3 do MakeNeutral({ x = LARGE.x + 20 * k, y = LARGE.y }) end
	return w
end

do -- a chain of two: at the first leg's end the row is asked again from the camp, goes on, and at the second's end hands the hero back
	local w = chained()
	local out = run(w, 320)
	local ch = choices(out)
	local trips = lines(out, "ev=camp_trip")
	local go = lines(ch, "go=1")
	check("chain: the first leg from the lane takes the large camp 3,000 away, a lane slot's line, leg 1",
		#go == 2 and field(go[1], "ctidx") == "2" and field(go[1], "ctleg") == "1" and field(go[1], "slot") == "300" and field(go[1], "ctchain") == nil
			and field(go[1], "ctgone") == "0", table.concat(ch, " | "))
	check("chain: the second leg is asked at the large camp's end, from where the hero stands, its own line: the small camp, leg 2 of the first leg's chain, the chain's seconds gone counted",
		field(go[2], "ctidx") == "1" and field(go[2], "ctleg") == "2" and field(go[2], "ctchain") == field(go[1], "aid") and tonumber(field(go[2], "ctx")) > 2000
			and tonumber(field(go[2], "ctbn")) > 2000 and tonumber(field(go[2], "ctgone")) > 5, go[2])
	check("chain: both legs cleared, each trip line naming its chain and leg", #trips == 2 and field(trips[1], "why") == "cleared" and field(trips[2], "why") == "cleared"
		and field(trips[1], "chain") == field(go[1], "aid") and field(trips[2], "chain") == field(go[1], "aid") and field(trips[2], "leg") == "2", table.concat(trips, " | "))
	check("pair shadow: the first leg's line names the two camps, worth more than the large alone",
		(field(go[1], "ct2a") .. field(go[1], "ct2b") == "12" or field(go[1], "ct2a") .. field(go[1], "ct2b") == "21") and tonumber(field(go[1], "ct2net")) > tonumber(field(go[1], "ctnet"))
			and tonumber(field(go[1], "ct2abs")) > tonumber(field(go[1], "ctabs")) and field(go[1], "ct2x") == nil, go[1])
	check("chain: at the second's end both camps in reach are the chain's own: the third ask prices none, writes no line, and the hero is stock's",
		#ch == 2 and not w.C.Running(w.core) and w.desire == 0 and w.core.mode == LANING, table.concat(ch, " | "))
	for k = 1, 3 do MakeNeutral({ x = SMALL.x + 20 * k, y = SMALL.y }) end
	check("chain: the lane slot the chain ended in starts no first leg, even with the small camp refilled", #choices(run(w, 329)) == 0 and not w.C.Running(w.core))
	ch = lines(choices(run(w, 333)), "ctleg=1")
	check("chain: the next slot is a first leg again, from where the hero stands", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "ctleg") == "1" and field(ch[1], "slot") == "330"
		and field(ch[1], "ctidx") == "1", table.concat(ch, " | "))
end

do -- a continuation takes no camp its chain has taken: the small camp, full again at the first leg's end, ends the chain
	local w = world()
	local began, refilled = false, false
	local out = capture(function()
		while T < 334 do
			frame(w)
			if w.C.Running(w.core) then
				began = true
			elseif began and not refilled then
				refilled = true
				for k = 1, 3 do MakeNeutral({ x = SMALL.x + 20 * k, y = SMALL.y }) end
			end
		end
	end)
	local go = lines(choices(out), "go=1")
	check("chain once: no continuation takes the refilled camp; the next lane slot's first leg does",
		refilled and #lines(lines(choices(out), "ctleg=2"), "ctidx=1") == 0 and #lines(go, "ctleg=2") == 0 and #go == 2 and field(go[2], "ctleg") == "1" and field(go[2], "slot") == "330" and field(go[2], "ctidx") == "1",
		table.concat(choices(out), " | "))
end

do -- a camp that fails the price ends the chain: the continuation's line says price, nothing starts, the hero is stock's
	local w = chained()
	run(w, 302)
	check("chain price: the first leg runs", w.C.Running(w.core))
	local bar = w.C.SETTINGS.MinNet
	w.C.SETTINGS.MinNet = 1000
	local out = run(w, 340)
	w.C.SETTINGS.MinNet = bar
	local ch = choices(out)
	check("chain price: one continuation line, leg 2, why=price, no second trip", #ch == 1 and field(ch[1], "ctleg") == "2" and field(ch[1], "why") == "price"
		and #lines(out, "ev=camp_trip") == 1 and #lines(out, "phase=start") == 0 and not w.C.Running(w.core) and w.desire == 0, table.concat(ch, " | "))
end

do -- the continuation draw (Ours.CampDraw): drawn at each continuation apart from the first leg's
	local w = chained()
	package.loaded["bots/FunLib/custom_loader"].Ours.CampDraw = true
	RANDOM_FRACTION = 0.1
	run(w, 302)
	check("draw chain: the first leg drawn go", w.C.Running(w.core))
	RANDOM_FRACTION = 0.9
	local out = run(w, 329)
	local ch = choices(out)
	check("draw chain: the continuation drawn go back: its line wanted, not gone, why=skip ctdraw=skip, leg 2; no second trip",
		#ch == 1 and field(ch[1], "ctleg") == "2" and field(ch[1], "why") == "skip" and field(ch[1], "ctdraw") == "skip" and field(ch[1], "want") == "1"
			and #lines(out, "ev=camp_trip") == 1 and not w.C.Running(w.core), table.concat(ch, " | "))
	w = chained()
	package.loaded["bots/FunLib/custom_loader"].Ours.CampDraw = true
	RANDOM_FRACTION = 0.1
	out = run(w, 329)
	ch = lines(choices(out), "go=1")
	check("control draw chain: drawn go at both, two legs, each line carrying its own draw", #ch == 2 and field(ch[1], "ctdraw") == "go" and field(ch[2], "ctdraw") == "go"
		and field(ch[2], "ctleg") == "2", table.concat(ch, " | "))
	RANDOM_FRACTION = nil
	package.loaded["bots/FunLib/custom_loader"].Ours.CampDraw = false
end

do -- the other side's camps: within 2,400 of where the hero stands, at a first leg and a continuation alike
	local w = chained()
	SPAWNERS[2].team = 3
	require("bots/FunLib/humaniser/camps").ResetCache()
	local out = run(w, 329)
	local first, c2 = lines(choices(out), "ctleg=1")[1], lines(choices(out), "ctleg=2")
	check("side: at a first leg the other side's full large camp 3,000 away is out of its 2,400: the small camp alone is priced",
		field(first, "ctcamps") == "1" and field(first, "ctidx") == "1", first)
	check("side: at the small camp's end the same camp, 1,800 away, is priced as a continuation and taken", #c2 == 1 and field(c2[1], "go") == "1" and field(c2[1], "ctidx") == "2"
		and field(c2[1], "ctteam") == "3" and #lines(out, "ev=camp_trip") == 2, table.concat(choices(out), " | "))
	check("side: the pair shadow sees it the same way", field(first, "ct2b") == "2", first)
	w = chained()
	SPAWNERS[2].team = 3
	SPAWNERS[2].location, SPAWNERS[2].min, SPAWNERS[2].max = Vector(4000, -5400, 0), Vector(3850, -5550, 0), Vector(4150, -5250, 0)
	require("bots/FunLib/humaniser/camps").ResetCache()
	for _, n in ipairs(NEUTRALS) do if n.loc.x > 2500 then n.loc = Vector(n.loc.x + 1000, n.loc.y) end end
	out = run(w, 329)
	first = lines(choices(out), "ctleg=1")[1]
	check("control side: 2,800 from the small camp the other side's camp is not offered to the continuation, nor to the pair",
		#lines(choices(out), "ctleg=2") == 0 and #lines(out, "ev=camp_trip") == 1 and field(first, "ct2net") == nil, table.concat(choices(out), " | "))
	w = chained()
	SPAWNERS[2].team = 3
	SPAWNERS[2].location, SPAWNERS[2].min, SPAWNERS[2].max = Vector(2000, -5400, 0), Vector(1850, -5550, 0), Vector(2150, -5250, 0)
	require("bots/FunLib/humaniser/camps").ResetCache()
	first = lines(choices(run(w, 303)), "ctleg=1")[1]
	check("control side: the other side's camp within 2,400 is priced at a first leg", field(first, "ctcamps") == "2", first)
end

do -- the danger check at a continuation's start: hit by an enemy hero at the first leg's end, the continuation is refused and its line says why
	local w = chained()
	run(w, 302)
	w.core.heroHitAt = 1e9
	local out = run(w, 330)
	local c2 = lines(choices(out), "ctleg=2")
	check("danger: the continuation's line carries the refusal (hit), no second trip", #c2 == 1 and field(c2[1], "go") == "0" and field(c2[1], "why") == "hit"
		and #lines(out, "ev=camp_trip") == 1 and field(lines(out, "ref=camptake")[1], "why") == "hit" and field(lines(out, "ref=camptake")[1], "dal") == "0",
		table.concat(choices(out), " | "))
	w.core.heroHitAt = nil
end

do -- a camp the guard left: no continuation, and not offered again until the hero's HP is back to its share at that leg's start
	local w = world()
	w.kills = false
	w.core.hp = 600
	w.core.regen = 0
	run(w, 304)
	local n = table.remove(NEUTRALS, 1)
	n.hp, n.removed = 0, true
	w.core.hp = 450
	local out = run(w, 329)
	check("left: the guard ends the leg and no continuation is asked", lines(out, "ev=camp_trip")[1] ~= nil and field(lines(out, "ev=camp_trip")[1], "why") == "guard"
		and #choices(out) == 0 and not w.C.Running(w.core), table.concat(lines(out, "ev="), " | "))
	w.core.hp = 590
	local ch = choices(run(w, 361))
	check("left: the next slot at 0.59 against the leg's 0.6 is refused `left`, though the two neutrals left would pass the HP bar", #ch == 1 and field(ch[1], "why") == "left"
		and field(ch[1], "go") == "0", table.concat(ch, " | "))
	w.core.hp = 600
	ch = choices(run(w, 363))
	check("left: back at 0.6 the camp is offered again in the same slot", #ch == 1 and field(ch[1], "go") == "1", table.concat(ch, " | "))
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
