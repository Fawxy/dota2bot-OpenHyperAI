dofile(HARNESS_DIR .. "/lane_world.lua")
-- The farm loop's camp target (farm_loop.ts, slice oha-farm-loop): the rule as a pure function, then the row under the decider in a lane
-- world, then the camp reads it rests on (camp_read's Peek and InReach).
local dota = require("bots/ts_libs/dota/index")
local Lane, FARM, LANING, RETREAT, ATTACK = dota.Lane, dota.BotMode.Farm, dota.BotMode.Laning, dota.BotMode.Retreat, dota.BotMode.Attack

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
local FL = require("bots/FunLib/humaniser/farm_loop")

-- A large camp of 3 neutrals 1,200 from a full-HP 1,000 HP core at 300 speed, 40 s before the minute mark, at 10:00: a walk of 1200 / 300 x
-- 1.1 = 4.4 s and a clear of 12 s (away 16.4 s off the lanes, 20.8 s with the walk to a lane's front 1,200 on) losing 0.3 of max HP; 2 HP a second
-- regenerates 120 of the 300 within the free minute, so the HP term is 0.25 x 180 = 45; 3 neutrals of 36.5 gold pay 109.5: net 64.5.
local function inputs(o)
	local i = { now = 700, creeps = 0, target = false, ally = 0, defend = 0, team = 0, orig = "off", foes = 0, meet = nil, mine = true, claimed = false, left = false,
		n = 3, dist = 1200, back = 0, toMark = 40, hpShare = 1, maxHP = 1000, regen = 2, moveSpeed = 300, planSecs = 12, planHP = 0.3, gold = 36.5 }
	for k, v in pairs(o or {}) do i[k] = v end
	return i
end
local function why(o) return FL.Rule(inputs(o)).why end

do -- the go case
	local v = FL.Rule(inputs())
	check("go: a camp on the hero's side holding neutrals, nothing to hit, healthy, paying over the bars", v.go and v.want and v.why == "ok", v.why)
	check("go: an off-lane trip is the walk there and the clear, no walk back", math.abs(v.away - 16.8) < 1e-6, v.away)
	check("go: the net is the camp's gold less the HP beyond a minute's regeneration, the rate the camp's gold over the seconds", math.abs(v.net - (109.5 - 45)) < 1e-6 and math.abs(v.rate - 109.5 / 16.8) < 1e-6, v.net)
end

-- Each control changes one input of the go case and fails for its own reason.
do
	check("creeps: an enemy lane creep alive in range", why({ creeps = 1 }) == "creeps")
	check("target: the hero has something to hit", why({ target = true }) == "target")
	check("ally: an allied hero fighting a hero within range", why({ ally = 1 }) == "ally")
	check("defend: a defend-tower desire at 0.75 is a call, 0.74 is not", why({ defend = 0.75 }) == "defend" and why({ defend = 0.74 }) == "ok")
	check("team: a Roshan or assemble desire at 0.75 is a call, 0.74 is not", why({ team = 0.75 }) == "team" and why({ team = 0.74 }) == "ok")
	check("side: a camp on the other side of the map", why({ mine = false }) == "side")
	check("claim: a camp another hero of ours holds", why({ claimed = true }) == "claim")
	check("empty: a camp holding nothing", why({ n = 0 }) == "empty")
	check("left: a camp the hero left on the guard, not yet healed", why({ left = true }) == "left")
	check("hp: 0.65 less the clear's 0.3 is under 0.4; a clear over 0.3 of max HP is not begun at full HP either", why({ hpShare = 0.65 }) == "hp" and why({ planHP = 0.35 }) == "hp")
	check("order: the hero's gates come before the camp's", why({ creeps = 1, mine = false }) == "creeps" )
end

do -- the price: net over MinNet, and the camp's gold over the trip's seconds over MinRate
	check("cheap: with no regeneration the same clear costs 75 gold, and a camp paying 75 does not go", why({ regen = 0, gold = 25 }) == "cheap")
	check("regen: 5 HP a second covers the clear's 300 HP, so the net is the camp's gold", math.abs(FL.Rule(inputs({ regen = 5 })).net - 109.5) < 1e-6)
	-- Pay 30 clears the net bar of 15 (no HP term) but is 1.8 gold over 16.4 s.
	check("cheap: a camp that clears the net bar but pays under 2 gold a second of the trip", why({ regen = 5, gold = 10 }) == "cheap" and FL.Rule(inputs({ regen = 5, gold = 10 })).net >= 15)
	check("control cheap: 36 gold over the same 16.4 s is 2.2 a second", why({ regen = 5, gold = 12 }) == "ok")
end

do -- the origin: a lane origin goes only with no enemy hero at its front and back before the lane's waves meet; an off origin has no lane rule
	check("lane: back 1,200 on, away 21.6 s; the waves meeting in 30 s is after it", FL.Rule(inputs({ orig = "lane", back = 1200, meet = 30 })).go and math.abs(FL.Rule(inputs({ orig = "lane", back = 1200, meet = 30 })).away - 21.6) < 1e-6)
	check("own: the waves meeting at 20 s, before the trip is back at 21.6 s", why({ orig = "lane", back = 1200, meet = 20 }) == "own")
	check("own: the waves already in contact (negative) or no forecast answer", why({ orig = "lane", back = 1200, meet = -5 }) == "own" and why({ orig = "lane", back = 1200, meet = nil }) == "own")
	check("contest: an enemy hero visible at the front", why({ orig = "lane", back = 1200, meet = 30, foes = 1 }) == "contest" and why({ orig = "lane", back = 1200, meet = nil, foes = 1 }) == "contest")
	check("control off: the same enemy hero and no forecast are no reason to an off origin", why({ orig = "off", foes = 1, meet = nil }) == "ok")
end

do -- the minute mark: a clear that would hold the box at the spawn waits; one that ends before it, or begins after it, goes
	local v = FL.Rule(inputs({ toMark = 15 }))
	check("mark: arriving at 4.8 s and clearing to 16.8 s with the mark at 15 s is wanted and waits", not v.go and v.want and v.why == "mark", v.why)
	check("mark: 3 s of margin for the hero to leave the box", why({ toMark = 19 }) == "mark" and why({ toMark = 20 }) == "ok")
	check("mark: a hero that arrives after the mark clears the fresh camp", why({ toMark = 4 }) == "ok")
	check("mark: the wait is asked last, so a camp that fails anything else does not wait", why({ toMark = 15, creeps = 2 }) == "creeps" and why({ toMark = 15, orig = "lane", back = 1200, foes = 1 }) == "contest")
end

do -- which camp is offered
	local ok, mark, cheap = FL.Rule(inputs()), FL.Rule(inputs({ toMark = 15 })), FL.Rule(inputs({ gold = 5 }))
	check("better: a go beats a camp that waits on the mark, which beats one that does not pay", FL.Better(ok, mark) and FL.Better(mark, cheap) and not FL.Better(cheap, ok))
	local rich = FL.Rule(inputs({ gold = 40 }))
	check("better: of two goes the higher net", FL.Better(rich, ok) and not FL.Better(ok, rich))
end

do -- the waves' contact from now, in a forecast run (fronts along the path; within 250 in contact)
	local function smp(t, r, d) return { t = 100 + t, front = { [2] = r, [3] = d }, dead = {} } end
	local run1 = { smp(0, 1000, 3000), smp(5, 1500, 2500), smp(10, 1900, 2100), smp(15, 1950, 2050), smp(20, 1950, nil) }
	check("wave: a hero back at 4 s waits 6 s for the waves to meet", FL.WaveMeet(run1, 4) == 6)
	check("wave: a hero back at 15 s finds them in contact since 10 s", FL.WaveMeet(run1, 15) == -5)
	check("wave: none after the enemy wave is gone", FL.WaveMeet(run1, 18) == nil)
end

do -- the trip's end from the engine's result
	check("end: the HP bar's interrupt is `hp`, the guard's `guard`, a lost host mode `cut`, the backstop `late`",
		FL.EndOf({ success = false, reason = "interrupted", message = "hp" }) == "hp" and FL.EndOf({ success = false, reason = "interrupted", message = "guard" }) == "guard"
			and FL.EndOf({ success = false, reason = "preempted" }) == "cut"
			and FL.EndOf({ success = false, reason = "timeout", message = "late" }) == "late")
	check("end: the verb's own message when it ends ok", FL.EndOf({ success = true, reason = "ok", message = "cleared" }) == "cleared")
	check("end: the row's own cancels and the decider's danger watch keep their reason",
		FL.EndOf({ success = false, reason = "cancelled", message = "ally" }) == "ally" and FL.EndOf({ success = false, reason = "cancelled", message = "defend" }) == "defend"
			and FL.EndOf({ success = false, reason = "cancelled", message = "team" }) == "team" and FL.EndOf({ success = false, reason = "cancelled", message = "empty" }) == "empty"
			and FL.EndOf({ success = false, reason = "cancelled", message = "danger:alone" }) == "danger:alone" and FL.EndOf({ success = false, reason = "cancelled", message = "danger:hit" }) == "danger:hit")
end

-- The row in a lane world: the bot lane runs along y = -5000; a small camp 1,265 from the core, a large one 3,000 away (out of reach, empty
-- unless a test fills it). The core stands off every lane's front (the bot front is at 0.9 of the lane), so its origin is `off`; `o.lane` puts the
-- bot front at the core's feet. The lane's forecast is stubbed: `w.meet` seconds to the waves' contact (nil: none in the run). `on`: the switch.
local SMALL = Vector(1200, -5400)
local function world(o)
	o = o or {}
	package.loaded["bots/FunLib/engine/tasks"] = nil
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	package.loaded["bots/FunLib/custom_loader"].Ours.FarmLoop = o.on ~= false
	package.loaded["bots/FunLib/custom_loader"].Overrides = o.from ~= nil and { FarmFrom = o.from } or {}
	CURRENT_TEAM = 2
	OBSERVER = 1
	T = o.t or 601
	FOGGED = nil
	for k in pairs(NEUTRALS) do NEUTRALS[k] = nil end
	local function spawner(x, ty)
		return { team = 2, type = ty, location = Vector(x, -5400, 0), min = Vector(x - 150, -5550, 0), max = Vector(x + 150, -5250, 0), speed = 0 }
	end
	SPAWNERS = { spawner(1200, "small"), spawner(3000, "large") }
	LANE_FRONT[2][Lane.Bot] = o.lane and 0.5 or 0.9
	require("bots/FunLib/humaniser/camps").ResetCache()
	local CR = require("bots/FunLib/humaniser/camp_read")
	CR.ResetCache()
	require("bots/FunLib/humaniser/camp_clear").ResetCache()
	require("bots/FunLib/humaniser/claims").ResetCache()
	local C = require("bots/FunLib/humaniser/farm_loop")
	C.ResetCache()
	H.Decider.Reset()
	local core = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, -5000), hp = 1000, maxhp = 1000, level = 7 })
	core.pos, core.lane, core.mode, core.regen = o.pos or 1, Lane.Bot, LANING, 4
	-- 150 a hit each second: the clear model's three 300 HP neutrals take 7.8 s, so the trip is 20 s.
	core.dmg, core.spa = 150, 1
	local w = { H = H, C = C, CR = CR, core = core, kills = true, meet = o.meet }
	package.loaded["bots/FunLib/humaniser/lane_push"].Forecast = function()
		if w.meet == nil then return { { t = 0, front = {}, dead = {} } } end
		return { { t = 0, front = { [2] = 0, [3] = 5000 }, dead = {} }, { t = w.meet, front = { [2] = 2500, [3] = 2600 }, dead = {} } }
	end
	if o.camp ~= false then
		w.neutrals = {}
		for k = 1, 3 do w.neutrals[k] = MakeNeutral({ x = SMALL.x + 20 * k, y = SMALL.y }) end
	end
	return w
end

-- One decider round as mode_farm_generic wires it; the hero walks toward its last move order at 300 a second, and (`w.kills`) an attack
-- order kills its target. `w.defend`, `w.roshan`: the raw desires the gated mode files return; `w.retreat`: the retreat file's; `w.cut`: a
-- mode that has the hero for the round whatever the decider holds (Valve's attack).
local function frame(w, dt)
	local H, bot = w.H, w.core
	dt = dt or 0.1
	local n0 = #ACTIONS
	if w.retreat then H.Decider.NoteDesire(bot, "retreat", w.retreat) end
	if w.defend then H.Decider.NoteDesire(bot, "defend_tower_bot", w.defend) end
	if w.roshan then H.Decider.NoteDesire(bot, "roshan", w.roshan) end
	w.desire = H.Decider.Host(bot, H.Chooser.Gate(bot, "farm", function() return 0 end))()
	if w.cut ~= nil then
		bot.mode = w.cut
		T = T + dt
		return
	end
	if w.desire > 0 then
		bot.mode = FARM
		H.Decider.HostThink(bot, H.Chooser.HostThink(bot, "farm", function() return false end, function() return false end), function() return false end)()
	else
		bot.mode = w.retreat and RETREAT or LANING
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
local function choices(out) return lines(out, "kind=farm_loop") end
local function ticking(w, cond, limit) return capture(function() while T < limit and not cond() do frame(w) end end) end
local function label(w) local r = require("bots/FunLib/humaniser/tasks").ForOurs.Running(w.core) return r and r.label end

do -- the trip: started on a quiet camp at 10:00, walked, cleared, logged, and the camp's record corrected
	local w = world()
	local out = run(w, 603)
	run0 = out
	local ch = choices(out)
	check("go: one line for the slot, go=1 want=1 with the attempt's id, the small camp, an off origin and the slot's first second",
		#ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "want") == "1" and field(ch[1], "aid") ~= nil and field(ch[1], "ctidx") == "1" and field(ch[1], "ctorig") == "off"
			and field(ch[1], "slot") == "600" and field(ch[1], "ctwhy") == "ok" and field(ch[1], "src") == "own" and field(ch[1], "ctside") == "1", table.concat(ch, " | "))
	check("go: the line carries each gate's input", field(ch[1], "ctq") == "0" and field(ch[1], "cttgt") == "0" and field(ch[1], "ctally") == "0" and tonumber(field(ch[1], "ctdef")) == 0
		and tonumber(field(ch[1], "cttmd")) == 0 and field(ch[1], "ctfoe") == "0" and tonumber(field(ch[1], "ctrate")) >= 2 and field(ch[1], "cttom") ~= nil, ch[1])
	check("go: the large camp of the hero's side 3,000 away is out of the 2,000 reach: the small camp alone is priced", field(ch[1], "ctcamps") == "1", ch[1])
	local starts = lines(out, "ev=job ")
	check("go: the job's start names the camp and shares the id", field(starts[1], "job") == "farm_loop" and field(starts[1], "phase") == "start"
		and field(starts[1], "tgt") == "camp:1" and field(starts[1], "aid") == field(ch[1], "aid"), starts[1])
	check("go: held under the farm host on the decider's soft hold", w.C.Running(w.core) and w.core.mode == FARM and w.desire > 0.4 and w.desire < w.H.Decider.HARD and w.H.Decider.Soft(w.core), w.desire)
	check("go: stock's creep-damage retreat and idle check leave the trip alone, and its casts stay free",
		w.H.Chooser.PullsNeutrals(w.core) and w.H.Chooser.HoldsIdle(w.core) and not w.H.Chooser.HoldsCasts(w.core))
	check("go: the camp is this hero's claim", #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 1)
	out = run(w, 612)
	local trip = lines(out, "ev=camp_trip")
	check("clear: one result line, cleared, three neutrals seen and three last hits, the go line's id, the origin and no cuts",
		#trip == 1 and field(trip[1], "why") == "cleared" and field(trip[1], "res") == "ok" and field(trip[1], "n0") == "3" and field(trip[1], "kills") == "3"
			and field(trip[1], "aid") == field(ch[1], "aid") and field(trip[1], "camp") == "1" and field(trip[1], "orig") == "off" and field(trip[1], "cuts") == "0" and tonumber(field(trip[1], "cutsec")) == 0, trip[1])
	check("clear: the phases were the walk and the clear, both soft", #lines(out, "phase=farm hold=soft") == 1, table.concat(lines(out, " hold="), " | "))
	check("clear: the hero is handed back and the claim released", not w.C.Running(w.core) and w.core.mode == LANING and #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0)
	check("clear: the camp's record is what the hero left, so the same camp is not taken again", w.CR.Peek(require("bots/FunLib/humaniser/camps").Spawners()[1]).n == 0)
	-- The next slots: the camp is empty until the minute's spawn; then the hero's own clear prices it.
	out = run(w, 662)
	ch = choices(out)
	check("after: the next slot ends unstarted on the empty camp, one line", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "empty" and field(ch[1], "want") == "0"
		and field(ch[1], "slot") == "630", table.concat(ch, " | "))
	for k = 1, 3 do MakeNeutral({ x = SMALL.x + 20 * k, y = SMALL.y }) end
	out = run(w, 666)
	ch = lines(choices(out), "go=1")
	local cfs = tonumber(field(trip[1], "cfs"))
	check("factor: the first trip was priced with none and taught one, its clear's seconds over the model's for the neutrals at the engage",
		field(lines(choices(run0), "go=1")[1], "ctcset") == "none" and cfs ~= nil and tonumber(field(trip[1], "msecs")) > 0 and field(trip[1], "nm") == "3"
			and field(trip[1], "pool") == "900" and math.abs(cfs - tonumber(field(trip[1], "clear")) / tonumber(field(trip[1], "msecs"))) < 0.05, trip[1])
	local secs, msecs = tonumber(field(ch[1], "ctsecs")), tonumber(field(ch[1], "ctmsecs"))
	check("factor: the second trip is priced by the model times that factor, from one clear without casts, of the same camp type",
		#ch == 1 and field(ch[1], "ctcset") == "off" and field(ch[1], "ctfn") == "1" and field(ch[1], "ctfnh") == "1" and field(ch[1], "ctbase") == "model" and math.abs(secs - msecs * cfs) < 0.15 and secs < msecs, table.concat(choices(out), " | "))
end

do -- before 10:00 nothing, in either arm: no line, no offer; at 10:00 the line appears
	for _, on in ipairs({ true, false }) do
		local w = world({ t = 590, on = on })
		local out = run(w, 599)
		check("time: at 9:59 with the camp full and in reach and the switch " .. (on and "on" or "off") .. ", no line, no start, no offer",
			#choices(out) == 0 and #lines(out, "ev=job ") == 0 and not w.C.Running(w.core) and w.desire == 0 and w.C.ROW.wants(w.core, require("bots/FunLib/humaniser/reads").READS, not on) == nil)
		out = run(w, 603)
		local ch = choices(out)
		check("time: at 10:00 the slot's line appears (" .. (on and "a go" or "the shadow") .. ")", #ch == 1 and field(ch[1], "slot") == "600" and field(ch[1], "go") == (on and "1" or "0")
			and field(ch[1], "why") == (not on and "off" or nil), table.concat(ch, " | "))
	end
end

do -- the drill's clock: Overrides.FarmFrom moves the row's start, nothing else about it
	local w = world({ t = 301, from = 0 })
	local ch = choices(run(w, 303))
	check("from: with FarmFrom 0 the row reads and starts at 5:03", #ch == 1 and field(ch[1], "go") == "1" and w.C.Running(w.core), table.concat(ch, " | "))
	w = world({ t = 301 })
	check("from: without it nothing at 5:03", #choices(run(w, 303)) == 0 and not w.C.Running(w.core))
end

do -- an enemy lane creep within 1,600 stops it; one beyond does not
	local w = world()
	MakeCreep({ team = 3, x = 1500, y = -5000, hp = 500 })
	local out = run(w, 633)
	local ch = choices(out)
	check("creeps: a creep 1,500 from the hero starts nothing; the slot is one line why=creeps with the count", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "creeps"
		and field(ch[1], "ctq") == "1" and (field(ch[1], "ctreads") or ""):find("^creeps:%d+$") ~= nil and not w.C.Running(w.core) and w.desire == 0, table.concat(ch, " | "))
	w = world()
	MakeCreep({ team = 3, x = 1700, y = -5000, hp = 500 })
	ch = choices(run(w, 603))
	check("control creeps: 1,700 away it does not", #ch == 1 and field(ch[1], "go") == "1" and w.C.Running(w.core), table.concat(ch, " | "))
	w = world()
	local creep = MakeCreep({ team = 3, x = 1500, y = -5000, hp = 500 })
	run(w, 610)
	RemoveCreep(creep)
	check("creeps: the creep dead, the trip starts in the same slot", #lines(choices(run(w, 613)), "go=1") == 1 and w.C.Running(w.core))
end

do -- an attack target
	local w = world()
	w.core.target = MakeCreep({ team = 3, x = 2500, y = -3000, hp = 500 })
	local ch = choices(run(w, 633))
	check("target: a hero hitting something starts nothing; the line says why=target", #ch == 1 and field(ch[1], "why") == "target" and field(ch[1], "cttgt") == "1" and not w.C.Running(w.core), table.concat(ch, " | "))
end

do -- the camp's side and claim
	local w = world()
	SPAWNERS[1].team = 3
	require("bots/FunLib/humaniser/camps").ResetCache()
	local ch = choices(run(w, 633))
	check("side: the other side's camp in reach is not offered; the line says why=side with the camp's team", #ch == 1 and field(ch[1], "why") == "side" and field(ch[1], "ctteam") == "3"
		and field(ch[1], "ctside") == "0" and not w.C.Running(w.core), table.concat(ch, " | "))
	w = world()
	require("bots/FunLib/humaniser/claims").Take("camp:1", { pid = 3, row = "pull" })
	ch = choices(run(w, 633))
	check("claim: a camp another hero of ours holds is not offered; the line says why=claim", #ch == 1 and field(ch[1], "why") == "claim" and not w.C.Running(w.core), table.concat(ch, " | "))
	require("bots/FunLib/humaniser/claims").ResetCache()
	w = world()
	SPAWNERS = { SPAWNERS[2] }
	require("bots/FunLib/humaniser/camps").ResetCache()
	ch = choices(run(w, 633))
	check("none: an idle hero with no camp in reach writes the slot's line, why=none, no camp on it", #ch == 1 and field(ch[1], "why") == "none" and field(ch[1], "ctcamps") == "0" and field(ch[1], "ctidx") == nil, table.concat(ch, " | "))
	w = world()
	SPAWNERS = { SPAWNERS[2] }
	require("bots/FunLib/humaniser/camps").ResetCache()
	MakeCreep({ team = 3, x = 1500, y = -5000, hp = 500 })
	check("none: a hero that is not idle has no opportunity to write", #choices(run(w, 633)) == 0)
end

-- An allied hero 2,000 from the core fighting a hero: its attack target is one.
local function fighter(w, far)
	local foe = MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(6000, 0) })
	local ally = MakeUnit({ pid = 2, team = 2, bot = true, loc = far and Vector(-5000, 0) or Vector(0, -3000) })
	ally.target = foe
	return ally
end

do -- an ally fighting within 3,500: no start, and a running trip ends
	local w = world()
	fighter(w)
	local ch = choices(run(w, 633))
	check("ally: an allied hero within 3,500 attacking a hero starts nothing; the line says why=ally with the count", #ch == 1 and field(ch[1], "why") == "ally" and field(ch[1], "ctally") == "1"
		and not w.C.Running(w.core), table.concat(ch, " | "))
	w = world()
	local ally = MakeUnit({ pid = 2, team = 2, bot = true, loc = Vector(0, -3000) })
	HeroHit(ally, 1e9)
	check("ally: an allied hero a hero hit within 2 s counts too", field(choices(run(w, 633))[1], "why") == "ally")
	w = world()
	ally = MakeUnit({ pid = 2, team = 2, bot = true, loc = Vector(0, -3000) })
	ally.selfHitAt = 1e9
	check("control ally: an allied hero hurt only by its own damage (Rot) is not fighting", #lines(choices(run(w, 603)), "go=1") == 1 and w.C.Running(w.core))
	w = world()
	ally = fighter(w, true)
	check("control ally: the same fight 7,000 away is not the hero's", #lines(choices(run(w, 603)), "go=1") == 1 and w.C.Running(w.core))
	w = world()
	w.kills = false
	run(w, 604)
	check("ally: the trip runs", w.C.Running(w.core))
	fighter(w)
	local out = run(w, 605)
	local trip = lines(out, "ev=camp_trip")
	check("ally: a fight within 3,500 starting mid-trip ends it `ally`, in the trip line and the job's end, and the hero is stock's", #trip == 1 and field(trip[1], "why") == "ally" and field(trip[1], "res") == "fail"
		and field(lines(out, "phase=end")[1], "why") == "ally" and not w.C.Running(w.core) and w.desire == 0, table.concat(trip, " | "))
end

do -- a defend, Roshan or assemble desire at 0.75: no start, and a running trip ends; 0.74 does neither
	local w = world()
	w.defend = 0.76
	local ch = choices(run(w, 633))
	check("defend: a defend-tower desire of 0.76 starts nothing; the line says why=defend with the desire", #ch == 1 and field(ch[1], "why") == "defend" and tonumber(field(ch[1], "ctdef")) == 0.76
		and not w.C.Running(w.core), table.concat(ch, " | "))
	w = world()
	w.defend = 0.74
	check("control defend: 0.74 starts the trip", #lines(choices(run(w, 603)), "go=1") == 1 and w.C.Running(w.core))
	w = world()
	w.roshan = 0.76
	ch = choices(run(w, 633))
	check("team: a Roshan desire of 0.76 starts nothing; the line says why=team", #ch == 1 and field(ch[1], "why") == "team" and tonumber(field(ch[1], "cttmd")) == 0.76 and not w.C.Running(w.core), table.concat(ch, " | "))
	w = world()
	w.kills = false
	run(w, 604)
	w.defend = 0.76
	local out = run(w, 605)
	local trip = lines(out, "ev=camp_trip")
	check("defend: a desire of 0.76 mid-trip ends it `defend`", #trip == 1 and field(trip[1], "why") == "defend" and not w.C.Running(w.core), table.concat(trip, " | "))
	w = world()
	w.kills = false
	run(w, 604)
	w.defend = 0.74
	run(w, 606)
	check("control defend: 0.74 mid-trip does not end it", w.C.Running(w.core))
	w = world()
	w.kills = false
	run(w, 604)
	w.roshan = 0.76
	trip = lines(run(w, 605), "ev=camp_trip")
	check("team: a Roshan desire of 0.76 mid-trip ends it `team`", #trip == 1 and field(trip[1], "why") == "team", table.concat(trip, " | "))
end

do -- the lane origin: at a lane's front the trip goes only with no enemy hero there and back before the waves meet
	local w = world({ lane = true, meet = 60 })
	local ch = choices(run(w, 603))
	check("lane origin: no enemy hero at the front and the waves meeting in 60 s, the trip goes; the line and the trip say orig=lane",
		#ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "ctorig") == "lane" and field(ch[1], "ctfc") == "1" and tonumber(field(ch[1], "ctwm")) == 60 and field(ch[1], "ctfl") == tostring(Lane.Bot)
			and tonumber(field(ch[1], "ctback")) > 1000 and w.C.Running(w.core), table.concat(ch, " | "))
	check("lane origin: the trip line carries the origin", field(lines(run(w, 625), "ev=camp_trip")[1], "orig") == "lane")
	w = world({ lane = true, meet = 10 })
	ch = choices(run(w, 633))
	check("own: the waves meeting in 10 s, before the trip is back at the front: no start, the slot says why=own", #ch == 1 and field(ch[1], "why") == "own" and field(ch[1], "go") == "0"
		and tonumber(field(ch[1], "ctaway")) > 10 and not w.C.Running(w.core), table.concat(ch, " | "))
	w = world({ lane = true })
	ch = choices(run(w, 633))
	check("own: a forecast with no contact in its run is no answer, no start", #ch == 1 and field(ch[1], "why") == "own" and field(ch[1], "ctwm") == nil and not w.C.Running(w.core), table.concat(ch, " | "))
	w = world({ lane = true, meet = 60 })
	MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(100, -4800) })
	ch = choices(run(w, 633))
	check("contest: an enemy hero visible at the front: no start, why=contest with the count", #ch == 1 and field(ch[1], "why") == "contest" and field(ch[1], "ctfoe") == "1" and not w.C.Running(w.core), table.concat(ch, " | "))
	w = world({ lane = true, meet = 60 })
	MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(0, 0) }).loc = nil
	MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(100, -4800) })
	ch = choices(run(w, 633))
	check("contest: a living enemy hero with no location (th1: the read raised) is passed over, the one at the front still counted", #ch == 1 and field(ch[1], "why") == "contest" and field(ch[1], "ctfoe") == "1", table.concat(ch, " | "))
	w = world({ meet = 60 })
	MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(100, -4800) })
	check("control origin: off a lane's front, the same enemy hero and a forecast that does not fit are no rule", w.meet == 60 and #lines(choices(run(w, 603)), "go=1") == 1)
end

do -- the minute mark in the world: 14 s before it the trip waits, and starts once the hero would arrive after it
	local w = world({ t = 646 })
	local out = run(w, 650)
	check("mark: a clear that would hold the box at 11:00 is not begun, and nothing is written yet", #choices(out) == 0 and not w.C.Running(w.core), table.concat(choices(out), " | "))
	out = run(w, 658)
	local ch = choices(out)
	check("mark: it starts in the same slot once the walk ends after the mark", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "slot") == "630" and w.C.Running(w.core)
		and (field(ch[1], "ctreads") or ""):find("mark:", 1, true) ~= nil, table.concat(ch, " | "))
end

do -- the HP bar ends a running trip
	local w = world()
	w.kills = false
	run(w, 604)
	check("hp: the trip runs", w.C.Running(w.core))
	w.core.hp = 300
	local out = run(w, 605)
	local trip = lines(out, "ev=camp_trip")
	check("hp: under 0.35 of max HP the trip ends `hp` and the hero is stock's", #trip == 1 and field(trip[1], "why") == "hp" and field(trip[1], "res") == "fail"
		and not w.C.Running(w.core) and w.desire == 0, table.concat(trip, " | "))
	local ends = lines(out, "phase=end")
	check("hp: the job's end carries the same reason", #ends == 1 and field(ends[1], "why") == "hp", ends[1])
	check("hp: the claim on the camp is released", #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0)
end

do -- the guard: at a neutral's death the rest is projected from what the clear has cost per HP of pool killed
	local function guarded(hpAfter)
		local w = world()
		w.kills = false
		w.core.hp = 600
		run(w, 604)
		local engaged = w.C.Running(w.core)
		-- One of the three 300 HP neutrals dies; the hero has lost hpAfter of its 600.
		local n = table.remove(NEUTRALS, 1)
		n.hp, n.removed = 0, true
		w.core.hp = hpAfter
		return w, engaged, lines(run(w, 605), "ev=camp_trip")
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
	run(w, 604)
	MakeNeutral({ x = SMALL.x + 80, y = SMALL.y })
	w.kills = true
	local trip = lines(run(w, 612), "ev=camp_trip")
	check("unseen: a fourth neutral fought after the engage's three, cleared, no factor taught", #trip == 1 and field(trip[1], "why") == "cleared" and field(trip[1], "nm") == "3"
		and field(trip[1], "kills") == "4" and field(trip[1], "cfs") == nil, table.concat(trip, " | "))
end

do -- the mana a clear spends: the sum of its drops; regen at full mana is no spend
	local w = world()
	w.kills = false
	w.core.mregen = 2
	run(w, 604)
	w.core.mana = 20
	w.kills = true
	local trip = lines(run(w, 612), "ev=camp_trip")
	check("mana: 80 spent mid-clear is a clear with casts", #trip == 1 and field(trip[1], "spend") == "80" and field(trip[1], "cast") == "1", table.concat(trip, " | "))
	w = world()
	w.core.mregen = 2
	trip = lines(run(w, 612), "ev=camp_trip")
	check("control mana: full mana throughout, 2 a second of regen, is no spend and no casts", #trip == 1 and field(trip[1], "spend") == "0" and field(trip[1], "cast") == "0", table.concat(trip, " | "))
end

do -- a camp the rules filled but something else emptied: seen empty on the walk in, the trip ends before the camp
	local w = world({ camp = false })
	FOGGED = function(v) return math.abs(v.x - SMALL.x) < 600 and math.abs(v.y - SMALL.y) < 600 end
	local out = run(w, 602)
	check("empty: with the camp in fog the record's set is taken on trust", #lines(choices(out), "go=1") == 1 and field(choices(out)[1], "ctsrc") == "rules", table.concat(choices(out), " | "))
	FOGGED = nil
	out = run(w, 604)
	local trip = lines(out, "ev=camp_trip")
	check("empty: its origin in sight and nothing there ends the trip `empty` on the walk, before the camp is reached",
		#trip == 1 and field(trip[1], "why") == "empty" and field(trip[1], "n0") == "0" and tonumber(field(trip[1], "away")) < 3, table.concat(trip, " | "))
end

do -- the end of a trip is a full look at the camp: a hero that clears a large box from beyond Near leaves the record empty, so the camp is not offered again the same minute
	local w = world()
	-- The hero ends 245 from the box's centre, which a large box makes "not near" (Near is 600 on a real map): Near 100 here. The box's corners are out of sight; its origin is in sight.
	local near = w.C.SETTINGS.Near
	w.C.SETTINGS.Near = 100
	FOGGED = function(v) return math.abs(v.x - SMALL.x) > 140 or math.abs(v.y - SMALL.y) > 140 end
	local out = run(w, 603)
	check("record: the trip starts", w.C.Running(w.core), table.concat(choices(out), " | "))
	out = ticking(w, function() return not w.C.Running(w.core) end, 640)
	local trip = lines(out, "ev=camp_trip")
	local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
	local gone = GetUnitToLocationDistance(w.core, require("bots/FunLib/humaniser/camps").BoxCenter(sp))
	check("record: a clear from a ranged hero's distance, cleared", #trip == 1 and field(trip[1], "why") == "cleared" and gone > 100, tostring(gone) .. " " .. table.concat(trip, " | "))
	check("record: the camp reads empty at the trip's end, not the rules' three", w.CR.Peek(sp).n == 0, w.CR.Peek(sp).n)
	local after = choices(run(w, 662))
	check("record: the next slot offers nothing at the camp until its spawn", #after == 1 and field(after[1], "go") == "0" and field(after[1], "why") == "empty", table.concat(after, " | "))
	FOGGED = nil
	w.C.SETTINGS.Near = near
end

do -- a trip that ends `empty` on a partial look (the camp's centre alone in sight, from afar) does not set the shared record: the hero alone remembers the camp empty until the next mark
	local w = world({ camp = false })
	local near = w.C.SETTINGS.Near
	w.C.SETTINGS.Near = 100
	local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
	FOGGED = function(v) return math.abs(v.x - SMALL.x) < 600 and math.abs(v.y - SMALL.y) < 600 end
	run(w, 602)
	check("empty, partial: the trip starts on trust of the record", w.C.Running(w.core))
	FOGGED = function(v) return math.abs(v.x - SMALL.x) > 1 or math.abs(v.y - SMALL.y) > 1 end
	local trip = lines(run(w, 606), "ev=camp_trip")
	check("empty, partial: the trip ends `empty` on the centre's look", #trip == 1 and field(trip[1], "why") == "empty", table.concat(trip, " | "))
	check("empty, partial: the shared record still holds the rules' three: a look that sees the box's centre only is not the camp's count", w.CR.Peek(sp).n == 3, w.CR.Peek(sp).n)
	FOGGED = function() return true end
	local after = choices(run(w, 662))
	check("empty, partial: the hero, seeing nothing of the camp, is not offered the camp again the same minute, the slot says why=empty", #after >= 1 and field(after[1], "slot") == "630" and field(after[1], "go") == "0" and field(after[1], "why") == "empty", table.concat(after, " | "))
	FOGGED = nil
	w.C.SETTINGS.Near = near
end

do -- a camp the hero emptied outside any trip (stock's farm mode) is the hero's record once it has walked off: it is not offered again until the next spawn
	local function emptiedThenAway(on)
		local w = world({ camp = false, on = on })
		local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
		w.core.loc = Vector(1200, -5300)
		run(w, 602)
		w.core.loc = Vector(0, -5000)
		FOGGED = function() return true end
		local after = choices(run(w, 662))
		FOGGED = nil
		return w, sp, after
	end
	local w, sp, after = emptiedThenAway(true)
	check("outside: the hero stood at the camp with nothing in it, then walked off: the camp is not offered at the next slot", #after >= 1 and field(after[1], "go") == "0" and field(after[1], "why") == "empty" and field(after[1], "ctn") == "0", table.concat(after, " | "))
	w, sp, after = emptiedThenAway(false)
	check("outside, switch off: the tick writes nothing, the record keeps the rules' three and the walked-off hero is offered the camp", #after >= 1 and field(after[1], "ctn") == "3" and field(after[1], "ctsrc") == "rules", table.concat(after, " | "))
end

do -- a hero taken from the walk (a teleport): the trip ends `moved` at once, not at its backstop
	local w = world()
	run(w, 601.5)
	check("moved: the trip is walking", w.C.Running(w.core))
	w.core.loc = Vector(-3500, -5000)
	local out = run(w, 604)
	local trip = lines(out, "ev=camp_trip")
	check("moved: ended `moved` within the second, nothing engaged, the claim released", #trip == 1 and field(trip[1], "why") == "moved" and field(trip[1], "kills") == "0"
		and tonumber(field(trip[1], "away")) < 3 and not w.C.Running(w.core) and #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0, table.concat(trip, " | "))
end

do -- a read taken before a teleport landed starts no trip after it (rig7: stock's scroll landed, the trip began on the old place's read and ended `moved`)
	local w = world()
	package.loaded["bots/FunLib/custom_loader"].Ours.BusyFirst = true
	w.core.channeling = true
	run(w, 601.6)
	check("teleport: no trip begins over the hero's own channel", not w.C.Running(w.core))
	w.core.loc = Vector(-6000, -5000)
	w.core.channeling = false
	-- Before the next read (one a second): the memo still holds the read from the old place, 1,265 from the camp.
	local out = run(w, 601.9)
	check("teleport: the read from before the landing is not begun", not w.C.Running(w.core) and #lines(out, "ev=camp_trip") == 0, table.concat(lines(out, "ev=camp_trip"), " | "))
	out = run(w, 632)
	check("teleport: from the landing no camp is in reach, so no trip and no `moved` end", #lines(out, "ev=camp_trip") == 0 and #lines(choices(out), "go=1") == 0, table.concat(choices(out), " | "))
	package.loaded["bots/FunLib/custom_loader"].Ours.BusyFirst = nil
end

do -- the hero's own cast kills the camp from range on the walk in: the box is empty when the verb would reach it, and the trip is a clear, not `empty`
	local function castOnTheWalk(lastHits)
		local w = world()
		local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
		-- The verb is not stepped while OHA's cast runs, so it never has the neutrals; the row's look at the box counts them.
		local nearby = w.core.GetNearbyNeutralCreeps
		w.core.GetNearbyNeutralCreeps = function() return {} end
		run(w, 602)
		for k = #NEUTRALS, 1, -1 do NEUTRALS[k].hp = 0 NEUTRALS[k].removed = true table.remove(NEUTRALS, k) end
		w.core.lh = (w.core.lh or 0) + lastHits
		w.core.GetNearbyNeutralCreeps = nearby
		local trip = lines(ticking(w, function() return not w.C.Running(w.core) end, 625), "ev=camp_trip")
		return w, sp, trip
	end
	local w, sp, trip = castOnTheWalk(3)
	check("cast: all three seen and last hit by the hero before the engage: `cleared`, res ok", #trip == 1 and field(trip[1], "why") == "cleared" and field(trip[1], "res") == "ok"
		and field(trip[1], "n0") == "3" and field(trip[1], "kills") == "3", table.concat(trip, " | "))
	check("cast: the camp's record is empty, so it is not offered again this minute", w.CR.Peek(sp).n == 0, w.CR.Peek(sp).n)
	w, sp, trip = castOnTheWalk(1)
	check("cast, control: one of three last hit and the rest gone to something else stays `empty`", #trip == 1 and field(trip[1], "why") == "empty" and field(trip[1], "res") == "fail", table.concat(trip, " | "))
end

do -- the outside-trip record is written in a slot a trip began in too (rig7: five camps killed under stock's farm mode after a trip in the same half-minute were offered again)
	local w = world()
	local large = require("bots/FunLib/humaniser/camps").Spawners()[2]
	ticking(w, function() return w.C.Running(w.core) end, 605)
	ticking(w, function() return not w.C.Running(w.core) end, 625)
	check("outside, same slot: the trip began and ended inside the 600 slot, and the large camp is the rules' three", T < 628 and not w.C.Running(w.core) and w.CR.Peek(large).n == 3, T .. " " .. w.CR.Peek(large).n)
	w.core.loc = Vector(3000, -5300)
	run(w, T + 1.5)
	check("outside, same slot: the hero stands at the large camp with nothing in it before the slot ends: its record is empty", T < 630 and w.CR.Peek(large).n == 0, T .. " " .. w.CR.Peek(large).n)
end

do -- the hold is soft in both phases: a Lua mode's desire is capped while the trip runs, and the hold ends with it
	local w = world()
	w.kills = false
	local D = w.H.Decider
	ticking(w, function() return label(w) == "go" end, 610)
	capture(function() frame(w) end)
	check("soft: on the walk in a Lua mode's 0.9 is capped to the hold's ceiling, retreat's is not", w.C.Running(w.core) and D.Soft(w.core) and D.Cap(w.core, "roam", 0.9) == D.CAP and D.Cap(w.core, "retreat", 0.9) == 0.9,
		tostring(w.C.Running(w.core)) .. " " .. tostring(D.Soft(w.core)) .. " " .. tostring(D.Cap(w.core, "roam", 0.9)) .. " " .. tostring(label(w)))
	ticking(w, function() return label(w) == "farm" end, 625)
	capture(function() frame(w) end)
	check("soft: on the clear too", w.C.Running(w.core) and label(w) == "farm" and D.Soft(w.core) and D.Cap(w.core, "roam", 0.9) == D.CAP)
	w.kills = true
	run(w, 640)
	check("soft: the trip over, nothing is capped", not w.C.Running(w.core) and D.Cap(w.core, "roam", 0.9) == 0.9)
end

do -- a mode cut shorter than RideCut leaves the trip running, counted; a longer one ends it, naming the mode
	local w = world()
	run(w, 604)
	w.cut = ATTACK
	run(w, 607)
	check("cut: three seconds under Valve's attack leave the trip running", w.C.Running(w.core))
	w.cut = nil
	local trip = lines(run(w, 625), "ev=camp_trip")
	check("cut: the trip goes on to clear the camp, one cut ridden of about three seconds counted on its line", #trip == 1 and field(trip[1], "why") == "cleared" and field(trip[1], "cuts") == "1"
		and math.abs(tonumber(field(trip[1], "cutsec")) - 3) < 0.7, table.concat(trip, " | "))
	w = world()
	run(w, 604)
	w.cut = ATTACK
	local out = run(w, 614)
	trip = lines(out, "ev=camp_trip")
	local ends = lines(out, "phase=end")
	check("cut: nine seconds under it end the trip `cut`, the job's end naming the mode, and the cut is not counted as ridden", #trip == 1 and field(trip[1], "why") == "cut" and field(ends[1], "cut") == "attack"
		and field(trip[1], "cuts") == "0" and not w.C.Running(w.core), table.concat(trip, " | ") .. " / " .. tostring(ends[1]))
	check("cut: the claim on the camp is released", #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0)
	w = world()
	w.kills = false
	run(w, 604)
	w.retreat = 1.1
	run(w, 607)
	check("retreat: a stock retreat of three seconds is ridden too", w.C.Running(w.core))
	w.retreat = nil
	w.kills = true
	trip = lines(run(w, 630), "ev=camp_trip")
	check("retreat: the hero back, the trip clears the camp with the cut counted", #trip == 1 and field(trip[1], "why") == "cleared" and field(trip[1], "cuts") == "1", table.concat(trip, " | "))
	w = world()
	w.kills = false
	run(w, 604)
	w.retreat = 1.1
	out = run(w, 614)
	ends = lines(out, "phase=end")
	check("retreat: a retreat that holds the hero past RideCut ends the trip, the end naming the retreat", #ends == 1 and field(ends[1], "cut") == "retreat" and field(lines(out, "ev=camp_trip")[1], "why") == "cut", table.concat(ends, " | "))
	w = world()
	w.kills = false
	ticking(w, function() return label(w) == "farm" end, 625)
	check("cut after the engage: the trip is clearing", label(w) == "farm" and #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 1)
	w.cut = ATTACK
	out = run(w, T + 10)
	trip = lines(out, "ev=camp_trip")
	check("cut after the engage: nine seconds under Valve's attack end the trip `cut` with the camp engaged, and release the claim", #trip == 1 and field(trip[1], "why") == "cut" and tonumber(field(trip[1], "away")) > 5
		and not w.C.Running(w.core) and #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0, table.concat(trip, " | "))
	w = world()
	w.kills = false
	run(w, 604)
	w.retreat = 1.1
	run(w, 607)
	w.core.hp = 380
	w.retreat = nil
	out = run(w, 609)
	trip = lines(out, "ev=camp_trip")
	check("resume: the retreat ridden, the hero at 0.38 is under the go rule's HP bound (0.4 less the clear's share) though over the 0.35 floor: the trip ends `hp` and does not walk back in",
		#trip == 1 and field(trip[1], "why") == "hp" and field(trip[1], "cuts") == "1" and not w.C.Running(w.core), table.concat(trip, " | "))
	check("resume: the claim is released with it", #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0)
	w = world({ lane = true, meet = 17.6 })
	w.kills = false
	run(w, 602)
	check("resume, lane: the trip goes with the waves meeting in 17.6 s, against a 17.1 s trip: back in time with 0.5 s to spare", w.C.Running(w.core))
	w.retreat = 1.1
	run(w, 607)
	w.retreat = nil
	trip = lines(run(w, 610), "ev=camp_trip")
	check("resume, lane: five seconds of retreat ridden, the trip would no longer be back before the waves meet: it ends `late`", #trip == 1 and field(trip[1], "why") == "late" and not w.C.Running(w.core), table.concat(trip, " | "))
	w = world({ lane = true, meet = 60 })
	w.kills = false
	run(w, 602)
	w.retreat = 1.1
	run(w, 607)
	w.retreat = nil
	run(w, 610)
	check("resume, lane control: the same cut with the waves 60 s away, the trip resumes", w.C.Running(w.core))
end

do -- danger: the offer asks the decider's check at the start and again while it runs
	local w = world()
	HeroHit(w.core, 1e9)
	local out = run(w, 603)
	local READS = require("bots/FunLib/humaniser/reads").READS
	local offer = w.C.ROW.wants(w.core, READS)
	check("guard: hit by an enemy hero the start is refused on `hit`", #lines(out, "ev=job ") == 0 and field(lines(out, "ref=farm_loop")[1], "why") == "hit" and not w.C.Running(w.core), table.concat(lines(out, "ref=farm_loop"), " | "))
	check("guard: the offer the refusal was made on is guarded and watched once a second", offer ~= nil and offer.guard == true and offer.watch == 1 and offer.tgt == "camp:1" and offer.at ~= nil and offer.secs > 0)
	w = world()
	w.kills = false
	run(w, 604)
	check("watch: the trip runs", w.C.Running(w.core))
	HeroHit(w.core, 1e9)
	out = run(w, 606)
	local trip = lines(out, "ev=camp_trip")
	check("watch: hit by an enemy hero mid-trip ends it `danger:hit`, in the trip line and the job's end", #trip == 1 and field(trip[1], "why") == "danger:hit" and field(lines(out, "phase=end")[1], "why") == "danger:hit" and not w.C.Running(w.core), table.concat(trip, " | "))
	check("watch: the claim on the camp is released with the danger end", #require("bots/FunLib/humaniser/claims").ClaimsOn("camp:1") == 0)
	-- The smoke of 10/12/2026: Pudge's Rot set the API's any-hero flag and ended three of his trips `danger:hit` within 0.4 s of the engage.
	w = world()
	w.kills = false
	w.core.selfHitAt = 1e9
	out = run(w, 606)
	check("watch: the hero's own damage refuses no start and ends no trip", #lines(out, "ref=farm_loop") == 0 and #lines(out, "ev=camp_trip") == 0 and w.C.Running(w.core), table.concat(lines(out, "ev=camp_trip"), " | "))
end

do -- a camp the guard left is not offered again until the hero's HP is back to its share at that trip's start
	local w = world()
	w.kills = false
	w.core.hp = 600
	w.core.regen = 0
	run(w, 604)
	local n = table.remove(NEUTRALS, 1)
	n.hp, n.removed = 0, true
	w.core.hp = 450
	local out = run(w, 629)
	check("left: the guard ends the trip", field(lines(out, "ev=camp_trip")[1], "why") == "guard" and not w.C.Running(w.core), table.concat(lines(out, "ev="), " | "))
	w.core.hp = 590
	local ch = choices(run(w, 661))
	check("left: the next slot at 0.59 against the trip's 0.6 is refused `left`, though the two neutrals left would pass the HP bar", #ch == 1 and field(ch[1], "why") == "left"
		and field(ch[1], "go") == "0", table.concat(ch, " | "))
	w.core.hp = 600
	ch = choices(run(w, 663))
	check("left: back at 0.6 the camp is offered again in the same slot", #ch == 1 and field(ch[1], "go") == "1", table.concat(ch, " | "))
end

do -- whom and when the row leaves alone
	local w = world({ pos = 5 })
	check("who: a support is not asked", #choices(run(w, 633)) == 0 and not w.C.Running(w.core))
	w = world()
	w.core.alive = false
	check("who: a dead core has no opportunity and no line", #choices(run(w, 633)) == 0)
	-- No level bar: with no factor the small camp's table, 0.12 of max HP at level 6 and 1.25 times more each level below, times the 1.5 margin.
	w = world()
	w.core.level = 4
	local lv = choices(run(w, 603))
	check("level: a level 4 core with no factor goes, priced from the table: 0.12 x 1.56 x 1.5 = 0.28, under the 0.3 bar",
		#lv == 1 and field(lv[1], "go") == "1" and field(lv[1], "ctcset") == "none" and field(lv[1], "ctbase") == "table" and field(lv[1], "ctphp") == "0.280", table.concat(lv, " | "))
	w = world()
	w.core.level = 3
	lv = choices(run(w, 633))
	check("control level: at level 3 the same price is 0.35, over the bar: refused on hp, not on the level", #lv == 1 and field(lv[1], "go") == "0" and field(lv[1], "why") == "hp", table.concat(lv, " | "))
	w = world()
	lv = choices(run(w, 603))
	check("level: from level 6, where the table is fitted, a first price takes it as it is: 0.12 x 0.8 at level 7",
		#lv == 1 and field(lv[1], "ctcset") == "none" and field(lv[1], "ctbase") == "table" and field(lv[1], "ctphp") == "0.100", table.concat(lv, " | "))
end

do -- switched off: the decider writes the slot as a shadow at the moment the row would leave, and stock keeps the hero
	local w = world({ on = false })
	local out = run(w, 629)
	local ch = choices(out)
	check("shadow: one line for the slot, go=0 why=off src=shadow want=1, the rule's own answer on it", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "off"
		and field(ch[1], "src") == "shadow" and field(ch[1], "want") == "1" and field(ch[1], "ctwhy") == "ok" and field(ch[1], "slot") == "600" and field(ch[1], "ctorig") == "off", table.concat(ch, " | "))
	check("shadow: nothing started and no hold", #lines(out, "ev=job ") == 0 and not w.C.Running(w.core) and w.desire == 0)
	w = world({ on = false })
	MakeCreep({ team = 3, x = 1500, y = -5000, hp = 500 })
	ch = choices(run(w, 633))
	check("shadow: a slot the rule refuses is counted too, at its end, with the gate's input", #ch == 1 and field(ch[1], "why") == "off" and field(ch[1], "want") == "0" and field(ch[1], "ctwhy") == "creeps" and field(ch[1], "ctq") == "1", table.concat(ch, " | "))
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

finish()
