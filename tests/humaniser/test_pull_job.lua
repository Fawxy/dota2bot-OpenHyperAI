dofile(HARNESS_DIR .. "/lane_world.lua")
-- The whole-wave pull (Ours.SupportPull) as a row of the decider. The lane push reading is stubbed per world, so these
-- tests cover the row's decision, its hold and its hand-back, not the fight model (test_lane_push.lua).

local dota = require("bots/ts_libs/dota/index")
local Lane, FARM, LANING, RETREAT = dota.Lane, dota.BotMode.Farm, dota.BotMode.Laning, dota.BotMode.Retreat

-- As test_lane_pull_timing: Radiant bot lane along y = -5000, the small camp south of it, wave-timed pulls at 300 speed.
local SMALL = Vector(-1600, -6200)
local PATH = { { -9400, -5000 }, { 7000, -5000 } }

-- The camp's box out of our team's sight (an empty box then says nothing about the camp), as in lane before a ward or a
-- puller is near; `visible` worlds see it.
local function campFog(v) return math.abs(v.x - SMALL.x) < 600 and math.abs(v.y - SMALL.y) < 600 end

local function capture(fn)
	local printed, old = {}, print
	print = function(s) table.insert(printed, tostring(s)) end
	local ok, err = pcall(fn)
	print = old
	if not ok then error(err, 0) end
	return printed
end
local function lines(all, ev)
	local r = {}
	-- `choice`: the pull's lines; the decider's own (kind=decider) are read where a test names them. `job`: the start and end
	-- lines; the phase lines (they carry `hold`) are `phases`.
	for _, l in ipairs(all) do
		if l:find("ev=" .. ev .. " ", 1, true) and not (ev == "choice" and l:find("kind=decider", 1, true)) and not (ev == "job" and l:find(" hold=", 1, true)) then table.insert(r, l) end
	end
	return r
end
local function phases(all)
	local r = {}
	for _, l in ipairs(all) do if l:find("ev=job ", 1, true) and l:find(" hold=", 1, true) then table.insert(r, l) end end
	return r
end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

-- `reading`: what LanePush.Read returns (nil: no clash); `reads` counts the calls.
local function world(o)
	o = o or {}
	package.loaded["bots/FunLib/engine/tasks"] = nil
	local H = LaneFresh({ Enable = true, PullTiming = { LanePaths = { radiant_bot = PATH }, NeutralSpeed = { small = 300 }, LiveEvery = o.liveEvery } },
		{ skill = 1, telemetry = { Enable = o.telemetry ~= false }, supportPull = o.on ~= false })
	T = o.t or 61
	for k in pairs(NEUTRALS) do NEUTRALS[k] = nil end
	FOGGED = not o.visible and campFog or nil
	CURRENT_TEAM = 2
	OBSERVER = 1
	SPAWNERS = { { team = 2, type = "small", location = SMALL, min = Vector(SMALL.x - 150, SMALL.y - 150, 0),
		max = Vector(SMALL.x + 150, SMALL.y + 150, 0), speed = 0 } }
	require("bots/FunLib/humaniser/camps").ResetCache()
	H.PullJob.ResetCache()
	H.CampRead.ResetCache()
	-- The puller's record of the camp: strong (the bar) unless the world says `weak`; a look at the camp replaces it.
	if not o.weak then H.CampRead.NoteStack(require("bots/FunLib/humaniser/camps").SpawnerByIdx(1), {}, o.known or 6) end
	local data = require("bots/FunLib/humaniser/camps").ByIdx(1)
	local stand = require("bots/FunLib/humaniser/camps").BoxEdgePoint(require("bots/FunLib/humaniser/camps").SpawnerByIdx(1), data.pull.path[1], 150)
	local sup = MakeUnit({ pid = 5, team = 2, bot = true, loc = o.supAt or Vector(stand.x + 600, stand.y), hp = o.supHp or 600, maxhp = 600 })
	sup.lane, sup.pos = Lane.Bot, 5
	-- The pull verb's hit lead reads the puller's wind-up (GetAttackPoint, on this unit only: the shared stub's absence
	-- keeps the stack verb's default aggro lead in test_stack_job).
	sup.GetAttackPoint = function() return 0.4 end
	local core = MakeUnit({ pid = 1, team = 2, loc = Vector(0, -5000), hp = o.coreHp })
	core.lane, core.pos = Lane.Bot, 1
	local P = package.loaded["bots/FunLib/humaniser/lane_push"]
	local w = { H = H, sup = sup, core = core, reads = 0, stand = stand }
	P.Read = function()
		w.reads = w.reads + 1
		return o.reading
	end
	-- `gone`: what LanePush.WaveGoneNow returns; by default the reading's 30 s forecast, with equal powers.
	P.WaveGoneNow = function()
		if o.gone ~= nil then return o.gone end
		return o.reading and { own = o.reading.own + o.reading.move, ap = 1000, ep = 1000 }
	end
	return w
end

local function frame(w, dt)
	local H, bot = w.H, w.sup
	local n0 = #ACTIONS
	-- mode_farm_generic's wiring: the decider wraps the chooser's gate. `w.retreat`: the retreat file's desire that frame
	-- (stock would retreat when it leads), and the hero is then in the retreat mode.
	if w.retreat then H.Decider.NoteDesire(bot, "retreat", w.retreat) end
	w.desire = H.Decider.Host(bot, H.Chooser.Gate(bot, "farm", function() return 0 end))()
	if w.desire > 0 then
		bot.mode = FARM
		H.Decider.HostThink(bot, H.Chooser.HostThink(bot, "farm", function() return false end, function() return false end), function() return false end)()
	else
		bot.mode = w.retreat and RETREAT or LANING
	end
	for i = #ACTIONS, n0 + 1, -1 do
		local a = ACTIONS[i]
		if a.pid == bot.pid and a.kind == "MoveToLocation" then bot.loc = Vector(a.args[1].x, a.args[1].y) break end
	end
	T = T + (dt or 0.1)
end

local function run(w, untilT) return capture(function() while T < untilT do frame(w) end end) end

local OUT = { state = "OUT", clash = 9000, move = 640, q = 0.7, own = 3160, tower = false, ms = 3.1 }
-- The lane pushes out: at the leave time the support reads the lane once, starts, walks to the camp under the farm host.
do
	local w = world({ reading = OUT })
	local out = run(w, 75)
	local choice = lines(out, "choice")
	check("OUT: one choice line, go=1 want=1, the reading's fields", #choice == 1 and field(choice[1], "go") == "1" and field(choice[1], "want") == "1"
		and field(choice[1], "st") == "OUT" and field(choice[1], "own") == "3160" and field(choice[1], "tgt") == "900" and field(choice[1], "kind") == "pull", choice[1])
	local starts = lines(out, "job")
	check("OUT: the row started a pull job", #starts == 1 and field(starts[1], "job") == "pull" and field(starts[1], "phase") == "start", starts[1])
	check("OUT: running under the farm host on the decider's hard hold", w.H.PullJob.Running(w.sup) and w.sup.mode == FARM and w.desire == w.H.Decider.HARD, w.desire)
	check("OUT: the lane read once for the slot", w.reads == 1, w.reads)
	-- No neutrals in this world: the verb ends at the camp with no camp to hit, and the attempt is logged (before the next
	-- slot's pull, about 30 s later, could end too).
	out = run(w, 100)
	local pulls = lines(out, "pull_job")
	check("end: one pull_job line, failed for no camp, slot as chosen, alive", #pulls == 1 and field(pulls[1], "res") == "fail"
		and field(pulls[1], "why"):find("no-camp", 1, true) ~= nil and field(pulls[1], "slot") == field(choice[1], "slot") and field(pulls[1], "died") == "0", pulls[1])
	check("end: the hero is handed back to lane", not w.H.PullJob.Running(w.sup) and w.sup.mode == LANING)
end

-- A pull that ends ok: the wave's later creeps reach the neutrals after the job has handed the hero back, so the line waits
-- for the trail and carries both shares (sp2: pulls logged at div 0.25 moved the lane back the most).
do
	local w = world({ reading = OUT })
	for k in pairs(NEUTRALS) do NEUTRALS[k] = nil end
	local kobold = MakeNeutral({ x = SMALL.x, y = SMALL.y })
	kobold.target = w.sup
	local wave, ended = {}, nil
	local out = capture(function()
		while T < 140 and ended == nil do
			frame(w)
			-- The wave walks with the hero, so it is at the meet point while the hero watches there.
			if #wave == 0 and w.H.PullJob.Running(w.sup) then
				for i = 1, 4 do wave[i] = MakeCreep({ team = 2, x = 0, y = 0 }) end
				wave[1].target = kobold
			end
			for _, c in ipairs(wave) do c.loc = Vector(w.sup.loc.x, w.sup.loc.y) end
			if #wave > 0 and not w.H.PullJob.Running(w.sup) then ended = T end
		end
	end)
	check("ok pull: no pull_watch line (oha-pull-diag-cut)", #lines(out, "pull_watch") == 0)
	local atEnd = ended ~= nil and #lines(out, "pull_job") or -1
	check("ok pull: the job ended with the wave there", ended ~= nil and #wave == 4, ended)
	for i = 2, 4 do wave[i].target = kobold end
	out = run(w, (ended or 0) + 1)
	check("ok pull: no line while the trail runs", atEnd == 0 and #lines(out, "pull_job") == 0, out[1])
	out = run(w, (ended or 0) + 30)
	local pulls = lines(out, "pull_job")
	check("ok pull: one line after the trail, div from the job, dt with the creeps that came later", #pulls == 1
		and field(pulls[1], "res") == "ok" and tonumber(field(pulls[1], "div")) == 0.25 and tonumber(field(pulls[1], "dt")) == 1, pulls[1])
	check("ok pull: the line keeps the hit's time (ht) and writes none of slice pull-diag's camp fields", pulls[1] ~= nil and field(pulls[1], "ht") ~= nil
		and field(pulls[1], "g4") == nil and field(pulls[1], "gu") == nil and field(pulls[1], "wa") == nil and field(pulls[1], "nm") == nil, pulls[1])
end

-- The neutrals walk back and the wave follows them into the camp, out of the meet point's watch radius: it still counts
-- (pw1: Radiant safe small, camp about 1100 from its meet point, logged undiverted while the camp's neutrals hit our wave;
-- ~/.dotactl/logs/2026-11-03T00-27-18-pw1_B_on_2.log t=549.2, slot 530.4).
do
	local w = world({ reading = OUT })
	for k in pairs(NEUTRALS) do NEUTRALS[k] = nil end
	local kobold = MakeNeutral({ x = SMALL.x, y = SMALL.y })
	kobold.target = w.sup
	local meet = require("bots/FunLib/humaniser/camps").ByIdx(1).pull.meetPoint
	local far = math.sqrt((meet.x - SMALL.x) ^ 2 + (meet.y - SMALL.y) ^ 2) > w.H.LaneConfig.Settings().Radii.MeetWatch
	local wave, ended = {}, nil
	capture(function()
		while T < 140 and ended == nil do
			frame(w)
			if #wave == 0 and w.H.PullJob.Running(w.sup) then
				for i = 1, 4 do wave[i] = MakeCreep({ team = 2, x = SMALL.x + 50 * i, y = SMALL.y, target = kobold }) end
			end
			if #wave > 0 and not w.H.PullJob.Running(w.sup) then ended = T end
		end
	end)
	local out = run(w, (ended or 0) + 30)
	local pulls = lines(out, "pull_job")
	check("camp fight: the camp lies outside the meet point's watch, and the wave fighting there is diverted", far and #pulls == 1
		and tonumber(field(pulls[1], "div")) == 1 and tonumber(field(pulls[1], "n")) == 4, pulls[1])
end

-- A wave of four creeps 150 apart on the lane path, `shift(now)` seconds behind the one whose front creep FullPast (100)
-- puts a full pull's hit on its slot: WaveAlongs stubbed for the creep timer.
local function waveBehind(shift)
	return function(t, aggroAt, now)
		if t.meetAlong == nil or t.walk == nil then return {} end
		local a0 = t.meetAlong + 100 - 325 * (aggroAt + t.walk - now) - 325 * shift(now)
		return { a0, a0 - 150, a0 - 300, a0 - 450 }
	end
end

local function stubAlongs(fn, body)
	local PT = package.loaded["bots/FunLib/humaniser/pull_timing"]
	local alongs = PT.WaveAlongs
	PT.WaveAlongs = fn
	local ok, r = pcall(body)
	PT.WaveAlongs = alongs
	if not ok then error(r, 0) end
	return r
end

-- An early wave moves the hit earlier (its creeps time it): the support leaves that much earlier, so a pull it starts can
-- still be made (pw2: 12 starts planned against the unshifted slot failed `late` while still walking; first in
-- ~/.dotactl/logs/2026-11-03T00-51-30-pw2_A_on_1.log t=108.8).
do
	local function startAt(shift)
		local w = world({ reading = OUT })
		return stubAlongs(waveBehind(function() return shift end), function()
			local at
			capture(function() while T < 90 and at == nil do frame(w) if w.H.PullJob.Running(w.sup) then at = T end end end)
			return at
		end)
	end
	local on, early = startAt(0), startAt(-4)
	check("early wave: the pull starts 4 s earlier than on time", on ~= nil and early ~= nil and math.abs((on - early) - 4) < 0.15, tostring(on) .. " " .. tostring(early))
	-- Held back (a hero that can kill the puller where it stands) until 6 s after that early leave time: past the moved hit's
	-- late limit (leave + Early 2 + JobStartLate 2), short of the unshifted slot's (4 s later): the pull is skipped as late.
	local w = world({ reading = OUT })
	local enemy = MakeUnit({ pid = 10, team = 3, loc = Vector(-1600, -6600) })
	enemy.lane, enemy.pos = Lane.Bot, 3
	enemy.estDamage = 5000
	local out = stubAlongs(waveBehind(function() return -4 end), function()
		return capture(function()
			while T < 90 do
				if early ~= nil and T >= early + 6 then enemy.loc = Vector(9000, 9000) end
				frame(w)
			end
		end)
	end)
	local choice = lines(out, "choice")
	check("early wave, held back past the moved hit's late limit: no start, the hold named", #lines(out, "job") == 0 and #choice == 1
		and field(choice[1], "go") == "0" and field(choice[1], "why") == "enemy-near", choice[1])
end

-- Ours.BusyFirst (slice oha-busy-first): a puller in stock's retreat the whole slot is never begun; on, the decider refuses it and the
-- slot ends with why `retreat`; off, the row's own check holds it back as before (`busy`).
do
	local function slot(flag)
		local w = world({ reading = OUT })
		package.loaded["bots/FunLib/custom_loader"].Ours.BusyFirst = flag
		local started = false
		local out = stubAlongs(waveBehind(function() return 0 end), function()
			return capture(function()
				while T < 90 do
					w.sup.mode = RETREAT
					frame(w)
					if w.H.PullJob.Running(w.sup) then started = true end
				end
			end)
		end)
		package.loaded["bots/FunLib/custom_loader"].Ours.BusyFirst = nil
		local pull, ref = {}, {}
		for _, l in ipairs(out) do
			if l:find("ev=choice ", 1, true) and l:find("kind=pull", 1, true) then pull[#pull + 1] = l end
			if l:find("ev=choice ", 1, true) and l:find("ref=pull", 1, true) then ref[#ref + 1] = l end
		end
		return started, pull, ref
	end
	local started, choice, ref = slot(true)
	check("busy first: the pull in retreat is not begun and its slot ends with why=retreat", not started and #choice == 1
		and field(choice[1], "go") == "0" and field(choice[1], "why") == "retreat", table.concat(choice, " | "))
	check("busy first: one refusal line for the camp", #ref == 1 and field(ref[1], "why") == "retreat", table.concat(ref, " | "))
	started, choice, ref = slot(false)
	check("busy first off: the row's own check, why=busy, no refusal line", not started and #choice == 1 and field(choice[1], "why") == "busy"
		and #ref == 0, table.concat(choice, " | "))
	-- BusyFirst on with FightFirst off: in Valve's attack the row's own check still holds the pull back (nothing else refuses it).
	local w = world({ reading = OUT })
	local O = package.loaded["bots/FunLib/custom_loader"].Ours
	O.BusyFirst, O.FightFirst = true, false
	local began = false
	local out = stubAlongs(waveBehind(function() return 0 end), function()
		return capture(function()
			while T < 90 do
				w.sup.mode = dota.BotMode.Attack
				frame(w)
				if w.H.PullJob.Running(w.sup) then began = true end
			end
		end)
	end)
	O.BusyFirst, O.FightFirst = nil, nil
	local c = lines(out, "choice")
	check("busy first on, fight first off: in attack the pull is not begun, why=busy", not began and #c == 1 and field(c[1], "why") == "busy",
		table.concat(c, " | "))
end

-- Ours.FightFirst (slice oha-no-start-over-fight): a puller in team roam the whole slot is never begun; the slot ends late with why
-- `fight`. Control: the flag off, the same mode, the pull starts. (In attack the pull's own start check already says `busy`.)
do
	local function slot(flag)
		local w = world({ reading = OUT })
		package.loaded["bots/FunLib/custom_loader"].Ours.FightFirst = flag
		local started = false
		local out = stubAlongs(waveBehind(function() return 0 end), function()
			return capture(function()
				while T < 90 do
					w.sup.mode = 16 -- team roam (attack is the pull's own `busy`)
					frame(w)
					if w.H.PullJob.Running(w.sup) then started = true end
				end
			end)
		end)
		package.loaded["bots/FunLib/custom_loader"].Ours.FightFirst = nil
		local pull, ref = {}, {}
		for _, l in ipairs(out) do
			if l:find("ev=choice ", 1, true) and l:find("kind=pull", 1, true) then pull[#pull + 1] = l end
			if l:find("ev=choice ", 1, true) and l:find("ref=pull", 1, true) then ref[#ref + 1] = l end
		end
		return started, pull, ref, out
	end
	local started, choice, ref = slot(true)
	check("fight: the pull is not begun and its slot ends with why=fight", not started and #choice == 1 and field(choice[1], "go") == "0"
		and field(choice[1], "why") == "fight", table.concat(choice, " | "))
	check("fight: one refusal line for the camp", #ref == 1 and field(ref[1], "bfrom") == "team_roam", table.concat(ref, " | "))
	started = slot(false)
	check("control, flag off: the pull starts in the same mode", started, tostring(started))
end

-- A pull with the camp's one neutral on the puller and the wave stubbed by `o.alongs` (default waveBehind(0)); `o.onFrame`
-- runs after each frame. Returns the pull_job line.
local function livePull(o)
	o = o or {}
	local w = world({ reading = o.reading or OUT, liveEvery = 0 })
	ACTIONS = {}
	for k in pairs(NEUTRALS) do NEUTRALS[k] = nil end
	local kobold = MakeNeutral({ x = SMALL.x, y = SMALL.y })
	kobold.target = o.noTarget ~= true and w.sup or nil
	local fn = o.alongs or waveBehind(function() return 0 end)
	local ok, out = pcall(stubAlongs, fn, function()
		return capture(function()
			while T < (o.till or 120) do
				frame(w)
				if o.onFrame ~= nil then o.onFrame(w) end
			end
		end)
	end)
	if not ok then error(out, 0) end
	return lines(out, "pull_job")[1], out
end

do
	-- A full pull's hit is timed on its front creep: on its slot for a wave on time, 1.5 s later for one that falls 1.5 s
	-- behind after the start.
	local started
	local steady = livePull()
	local slowed = livePull({
		onFrame = function(w) if started == nil and w.H.PullJob.Running(w.sup) then started = T end end,
		alongs = waveBehind(function(now) if started ~= nil and now >= started + 1 then return 1.5 end return 0 end),
	})
	local d = tonumber(field(slowed, "ht")) - tonumber(field(steady, "ht"))
	check("creep hit: a wave slowed after the start moves the hit with it (1.5 s)", math.abs(d - 1.5) <= 0.15, d)
	check("creep hit: sh the shift at the order, s0 the first read's, hr=geo, hc=4", tonumber(field(slowed, "sh")) == 1.5
		and tonumber(field(slowed, "s0")) == 0 and field(slowed, "hr") == "geo" and field(slowed, "hc") == "4", slowed)
	check("creep hit: the next creep 50 short, the back one 350 short at the neutrals' arrival", field(steady, "hn") == "-50"
		and field(steady, "hb") == "-350", steady)
	local plan = livePull({ alongs = function() return {} end })
	check("creep hit: no creeps read, the plan's slot (hr=plan)", field(plan, "hr") == "plan" and field(plan, "sh") == "0", plan)
end

-- The lane comes in (or holds short of the target): no pull; the slot is decided once, not re-read every frame.
for _, case in ipairs({
	{ "IN", { state = "IN", clash = 7000, move = -500, q = 0.3, own = 1300, tower = false } },
	{ "HOLD short of the target", { state = "HOLD", clash = 8000, move = 100, q = 0.15, own = 700, tower = false } },
}) do
	local w = world({ reading = case[2] })
	local out = run(w, 75)
	local choice = lines(out, "choice")
	check(case[1] .. ": go=0 want=0 why=lane", #choice == 1 and field(choice[1], "go") == "0" and field(choice[1], "want") == "0" and field(choice[1], "why") == "lane", choice[1])
	check(case[1] .. ": no job, read once", #lines(out, "job") == 0 and w.reads == 1, w.reads)
end

-- HOLD beyond the target wants the pull.
do
	local w = world({ reading = { state = "HOLD", clash = 9500, move = 50, q = 0.62, own = 2800, tower = false } })
	local out = run(w, 75)
	check("HOLD beyond the target: pull started", #lines(out, "job") == 1 and field(lines(out, "choice")[1], "go") == "1")
end

-- The trigger (slice pull-gate, Decision 06/11/2026): with the pulled wave gone, the clash once the current wave's fight
-- resolves is forecast beyond the lane's target point, and their creeps in lane are not clearly stronger than ours.
do
	local W = world({}).H.PullJob.Wanted
	local function g(own, ap, ep) return { own = own, ap = ap, ep = ep } end
	check("trigger: past the side target with even waves: pull", W(g(1300, 1000, 1000), 900))
	check("trigger: inside the target's margin: no pull", not W(g(1000, 1000, 1000), 900))
	check("trigger: mid's target sits further out, the same clash wants no pull there", not W(g(1300, 1000, 1000), 1300))
	check("trigger: their creeps 1.5 times ours: no pull (their wave would run into our tower)", not W(g(3000, 1000, 1500), 900))
	check("trigger: no clash at the arrival: no pull", not W(g(nil, 1000, 1000), 900))
	check("trigger: no reading: no pull", not W(nil, 900))
	local PS = world({}).H.PullJob.PulledSpawn
	check("trigger: the wave a slot pulls spawned on the 30 s before it, not at the slot itself", PS(77.4) == 60 and PS(90) == 60)
end

-- An IN reading is no refusal (obs0611_A_on_1 t=74.4, ES offlane: our wave dying under their T1, refused st=IN): with the
-- pulled wave gone the clash stays out and their wave is the smaller, so the pull goes; a bigger enemy wave keeps it.
do
	local IN_T1 = { state = "IN", clash = 11500, move = -56, q = 0.95, own = 3509, tower = true }
	local function first(gone)
		local out = run(world({ reading = IN_T1, gone = gone }), 75)
		return lines(out, "choice")[1]
	end
	local go = first({ own = 3721, ap = 1542, ep = 400 })
	check("IN at their T1, smaller enemy wave: pull, the inputs logged", field(go, "go") == "1" and field(go, "st") == "IN"
		and field(go, "pa") == "3721" and field(go, "ap") == "1542" and field(go, "ep") == "400", go)
	local stay = first({ own = 3721, ap = 555, ep = 3014 })
	check("IN at their T1, their wave much bigger: stays (why=lane)", field(stay, "go") == "0" and field(stay, "why") == "lane", stay)
end

-- Here the 30 s forecast is past the target but the clash with the pulled wave gone is not: the support stays (why=lane).
do
	local w = world({ reading = OUT, gone = { own = 900, ap = 1000, ep = 1000 } })
	local c = lines(run(w, 75), "choice")[1]
	check("the clash with the pulled wave gone is short of the target: stays (why=lane), no rule", field(c, "go") == "0" and field(c, "why") == "lane"
		and field(c, "rule") == nil, c)
end

-- What Wants asks of the lane: our team's view of the bot's lane, the wave spawned on the 30 s before the slot, read
-- ArriveAfter (12 s) after the slot.
do
	local w = world({ reading = OUT })
	local P = package.loaded["bots/FunLib/humaniser/lane_push"]
	local args
	P.WaveGoneNow = function(team, lane, ts, at)
		args = { team, lane, ts, at }
		return { own = 3000, ap = 1000, ep = 1000, pw = 1 }
	end
	local c = lines(run(w, 75), "choice")[1]
	local slot = tonumber(field(c, "slot"))
	check("Wants: WaveGoneNow gets our team, the lane, the pulled wave's spawn and slot + 12", args ~= nil and args[1] == 2
		and args[2] == Lane.Bot and args[3] == math.floor((slot - 1) / 30) * 30 and math.abs(args[4] - slot - 12) < 0.01
		and field(c, "pw") == "1", c)
end

-- The row keeps no private danger rule: a low core with an enemy beside it does not hold the pull (the old partner check),
-- nor does an enemy hero by the camp who cannot kill the puller (the old enemy-site rule; its distance is still logged). The
-- shared danger read does: a hero who can kill the puller where it stands holds the start as `enemy-near`.
do
	local w = world({ reading = OUT, coreHp = 30 })
	local enemy = MakeUnit({ pid = 10, team = 3, loc = Vector(300, -5000) })
	enemy.lane, enemy.pos = Lane.Bot, 3
	local out = run(w, 80)
	local choice = lines(out, "choice")
	check("partner low: the pull starts", #choice == 1 and field(choice[1], "go") == "1" and #lines(out, "job") >= 1, choice[1])
end
for _, case in ipairs({
	{ "a hero at the camp who can kill the puller", "0", 5000 },
	{ "a hero at the camp who cannot kill", "1", 0 },
}) do
	local w = world({ reading = OUT })
	local enemy = MakeUnit({ pid = 10, team = 3, loc = Vector(-1600, -6600) })
	enemy.lane, enemy.pos = Lane.Bot, 3
	enemy.estDamage = case[3]
	local out = run(w, 80)
	local choice = lines(out, "choice")
	local se = tonumber(field(choice[1], "se") or "")
	if case[2] == "0" then
		check(case[1] .. ": go=0 why=enemy-near, se logged, no job", #choice == 1 and field(choice[1], "go") == "0"
			and field(choice[1], "why") == "enemy-near" and se ~= nil and se <= 1200 and #lines(out, "job") == 0, choice[1])
	else
		check(case[1] .. ": the pull starts, se logged", #lines(out, "job") >= 1 and field(choice[1], "go") == "1" and se ~= nil and se <= 1200, choice[1])
	end
end

-- The row needs no other switch: with the job chooser off it still holds the hero and pulls.
do
	local w = world({ reading = OUT })
	package.loaded["bots/FunLib/custom_loader"].Ours.JobChooser = false
	local out = run(w, 75)
	package.loaded["bots/FunLib/custom_loader"].Ours.JobChooser = nil
	check("job chooser off: the pull starts and holds the hero", w.H.PullJob.Running(w.sup) and w.sup.mode == FARM and #lines(out, "job") == 1, lines(out, "choice")[1])
end

-- Stock would retreat while a pull runs: the decider lets go, the hero is not stepped, and the engine ends the pull once the
-- host has been without the hero for a second. Its end line names retreat and the HP; the wave is not pulled again.
do
	local w = world({ reading = OUT })
	local out = capture(function()
		while T < 75 and not w.H.PullJob.Running(w.sup) do frame(w) end
		w.sup.hp = 240
		w.retreat = 0.8
		local n0 = #ACTIONS
		while T < 80 do frame(w) end
		w.cutActions = #ACTIONS - n0
		w.retreat = nil
		while T < 90 do frame(w) end
	end)
	local jobs = lines(out, "job")
	check("cut by retreat: no order from the pull while stock retreats", w.cutActions == 0, w.cutActions)
	check("cut by retreat: one start, one end naming retreat and the HP share", #jobs == 2 and field(jobs[2], "phase") == "end"
		and field(jobs[2], "cut") == "retreat" and tonumber(field(jobs[2], "hp")) == 0.4, jobs[2])
	check("cut by retreat: the wave is not pulled again once the retreat is over", not w.H.PullJob.Running(w.sup) and w.sup.mode == LANING and #lines(out, "choice") == 1)
	local let = {}
	for _, l in ipairs(out) do if l:find("kind=decider", 1, true) and field(l, "let") == "retreat" then let[#let + 1] = l end end
	check("cut by retreat: the decider's line says it let go", #let >= 1 and field(let[1], "held") == "-", let[1])
end

-- Both supports in the bot lane: the pos5 pulls, the pos4 does not apply.
do
	local w = world({ reading = OUT })
	local four = MakeUnit({ pid = 4, team = 2, bot = true, loc = Vector(0, -5000) })
	four.lane, four.pos = Lane.Bot, 4
	check("shared lane: pos5 is the puller, pos4 is not", w.H.CampRead.IsPuller(w.sup) and not w.H.CampRead.IsPuller(four))
	four.lane = Lane.Top
	check("pos4 in its own lane with no pull camp there: no puller", not w.H.CampRead.IsPuller(four))
end


-- An empty camp the team sees whole is not pulled, unless a spawn minute comes before the hit (pw3: `no-camp` 19 of 89
-- starts); out of sight, an empty box says nothing and the pull goes (the first test above).
do
	local w = world({ reading = OUT, visible = true })
	local out = run(w, 90)
	local choice = lines(out, "choice")
	check("empty, seen: no start, why=empty, the probe says nothing there in a visible box", #lines(out, "job") == 0 and #choice == 1
		and field(choice[1], "why") == "empty" and field(choice[1], "cn") == "0" and field(choice[1], "cv") == "1", choice[1])
	local s = { n = 0, seen = 0, hp = 0, vis = true, units = {} }
	check("empty, seen, a spawn minute before the hit: no gate", w.H.CampRead.CampGate(s, 58, 63) == nil and w.H.CampRead.CampGate(s, 61, 78) == "empty")
	-- One neutral left in a camp the team sees: not pulled (user 04/11/2026); two are; out of sight or a spawn before the
	-- hit says nothing.
	local one = { n = 1, seen = 1, hp = 300, vis = true, units = {} }
	local two = { n = 2, seen = 2, hp = 600, vis = true, units = {} }
	local fogged = { n = 1, seen = 1, hp = 300, vis = false, units = {} }
	check("one neutral, seen: why=one; two: no gate; out of sight or a spawn first: no gate", w.H.CampRead.CampGate(one, 61, 78) == "one"
		and w.H.CampRead.CampGate(two, 61, 78) == nil and w.H.CampRead.CampGate(fogged, 61, 78) == nil and w.H.CampRead.CampGate(one, 58, 63) == nil)
	-- drill pull ldr6 (~/.dotactl/logs/2026-11-07T18-31-07-drill_pull_ldr6.log, pid 3 t=249): the origin in sight, part of the
	-- box in fog, one full-HP neutral returned of a freshly spawned camp: the count is a floor, so no `one` or `empty` yet.
	check("the live read logs full (the test world sees every point)", w.H.CampRead.CampStateOf(require("bots/FunLib/humaniser/camps").SpawnerByIdx(require("bots/FunLib/humaniser/camps").PullCampsFor(2, Lane.Bot)[1].campIdx)).full == true)
end

-- A camp the puller cannot take is not pulled: its estimated damage for HitSeconds would leave less than StartReserve of
-- max HP. Eight neutrals (a stacked camp) against a single spawn's three, same puller (pw3_C_on_3 t=262.5, the one death:
-- 8 neutrals led alone; ~/.dotactl/logs/2026-11-03T01-32-12-pw3_C_on_3.log). The window is 1.5 s (`judgement`, between the measured 1.1 s of the hard camp and 2.4 s of the small camp), not a
-- share of the lead (user 06/11/2026, the off-lane gates): a seen single spawn at 62% HP starts (120 dps x 1.5 s = 180 leaves
-- 192 of 600, above the 150 reserve; the old 0.5 x 3.9 s lead share priced it at 330 and held it), and the choice line's
-- `cdmg` is the damage the gate used.
do
	-- `single`: a strong camp (the bar, six) with a single spawn's damage, 120 dps, since only a strong camp is pulled.
	local function camp(k, hp, dps)
		local w = world({ reading = OUT, visible = true, supHp = hp })
		for i = 1, k do MakeNeutral({ x = SMALL.x + 20 * i, y = SMALL.y }).dps = dps or 40 end
		local out = run(w, 80)
		return lines(out, "choice")[1], #lines(out, "job")
	end
	local stacked, jobsS = camp(8)
	local single, jobs1 = camp(6, nil, 20)
	local low, jobsL = camp(6, 372, 20)
	check("stacked camp in sight: no start, why=camp-dmg, the probe counts its 8 neutrals", jobsS == 0 and field(stacked, "why") == "camp-dmg"
		and field(stacked, "cn") == "8" and field(stacked, "cv") == "1" and field(stacked, "cdmg") == "480", stacked)
	check("single spawn: the same puller starts", jobs1 >= 1 and field(single, "go") == "1" and field(single, "cn") == "6", single)
	check("single spawn at 62% HP: starts on the 1.5 s window, cdmg=180", jobsL >= 1 and field(low, "go") == "1" and field(low, "cdmg") == "180", low)
end

-- A camp out of sight at the start (the API returns nothing, so the estimate is one spawn at DefaultDps) that the walk
-- finds stacked: the job ends `cancelled:camp-dmg` before the hit, and its line carries the camp it saw on the walk.
-- This is the in-game path for a fogged stacked camp like the pw3 death (review 2026-11-03-pull-camp-5f7d8a4 M1).
do
	local w = world({ reading = OUT })
	local seen
	local out = capture(function()
		while T < 120 and not (seen and not w.H.PullJob.Running(w.sup)) do
			if not seen and w.H.PullJob.Running(w.sup) then
				seen = T
				for i = 1, 8 do MakeNeutral({ x = SMALL.x + 20 * i, y = SMALL.y }).dps = 40 end
			end
			frame(w)
		end
	end)
	local pull = lines(out, "pull_job")[1]
	check("walk finds a stacked camp: cancelled:camp-dmg before the hit, with the walk's camp", seen ~= nil
		and field(pull, "why") == "cancelled:camp-dmg" and field(pull, "cn") == "8" and (field(pull, "label") or "travel") ~= "aggro", pull)
end

-- drill pull ldr6 (~/.dotactl/logs/2026-11-07T18-31-07-drill_pull_ldr6.log, pid 3 t=249): the walk brings the camp into sight
-- one neutral at a time; `one` (or `empty`) ends the pull only once it has held CampLowHold s.
do
	local function walkIn(more, set)
		local w = world({ reading = OUT })
		for k, v in pairs(set or {}) do w.H.PullJob.SETTINGS[k] = v end
		local seen, ended, added
		local out = capture(function()
			while T < 120 and not (seen and not w.H.PullJob.Running(w.sup)) do
				if not seen and w.H.PullJob.Running(w.sup) then
					seen = T
					FOGGED = nil
					MakeNeutral({ x = SMALL.x, y = SMALL.y })
				end
				if seen and more and not added and T >= seen + 0.5 then
					added = true
					MakeNeutral({ x = SMALL.x + 30, y = SMALL.y })
					MakeNeutral({ x = SMALL.x - 30, y = SMALL.y })
				end
				frame(w)
			end
			ended = T
		end)
		return seen, ended, lines(out, "pull_job")[1]
	end
	local seen, ended, pull = walkIn(true)
	check("walk: one neutral seen, two more half a second later: the pull goes on", seen ~= nil and field(pull, "why") ~= "cancelled:one", pull)
	seen, ended, pull = walkIn(false)
	local PJ = package.loaded["bots/FunLib/humaniser/pull_job"]
	local hold = PJ.SETTINGS.CampLowHold
	check("walk: one neutral that stays: cancelled:one after the hold", seen ~= nil and field(pull, "why") == "cancelled:one" and ended - seen >= hold, (pull or "nil") .. " after " .. tostring(ended and seen and ended - seen))
	-- Review L6: a low read beyond CampReadNear of the stand never ends the pull (the bot stands still out there).
	seen, ended, pull = walkIn(false, { CampReadNear = -1 })
	check("walk: a low read outside the ring does not end the pull", seen ~= nil and field(pull, "why") ~= "cancelled:one", pull)
	-- Review M3: a puller that reaches the ring under CampLowHold before the hit still reads the camp before it hits.
	seen, ended, pull = walkIn(false, { CampLowHold = 1000 })
	check("walk: the hold shrinks to the time before the hit: cancelled:one, never hit", seen ~= nil and field(pull, "why") == "cancelled:one"
		and (field(pull, "label") or "travel") ~= "aggro", pull)
end

-- After the hit (slot 78.5) a neutral hits the puller from T=79 at `dps` while it has `hp` of 600. Returns whether it walked
-- towards our tower and the job's pull_job line.
local function hitAfterPull(hp, dps)
	local w = world({ reading = OUT })
	TOWERS_W[2][dota.Tower.Bot1] = MakeUnit({ pid = 90, team = 2, loc = Vector(3000, -5500) })
	local kobold = MakeNeutral({ x = SMALL.x, y = SMALL.y })
	kobold.target = w.sup
	local bailed
	local out = capture(function()
		while T < 140 and not ((bailed or T > 79) and not w.H.PullJob.Running(w.sup)) do
			if T >= 79 and not bailed then kobold.dps, w.sup.hp, kobold.loc = dps, hp, Vector(w.sup.loc.x + 100, w.sup.loc.y) end
			local n0 = #ACTIONS
			frame(w)
			for i = n0 + 1, #ACTIONS do
				local a = ACTIONS[i]
				if a.pid == 5 and a.kind == "MoveToLocation" and a.args[1].x == 3000 then bailed = true end
			end
			if bailed then kobold.target = nil end
		end
	end)
	TOWERS_W[2][dota.Tower.Bot1] = nil
	return bailed, lines(out, "pull_job")[1]
end

-- About to die (60 HP, 40 dps): it steps back while hit, then the job ends `interrupted:bail` with the puller alive.
do
	local bailed, pull = hitAfterPull(60, 40)
	check("bail: the puller walked towards our tower while hit", bailed == true)
	check("bail: the job ended interrupted:bail, alive", field(pull, "why") == "interrupted:bail" and field(pull, "died") == "0", pull)
end

-- A puller with HP to spare keeps leading although the camp's dps over the whole lead would take it under the reserve:
-- pc1 bailed 12 times about 1 s after the hit at 58-100% HP (~/.dotactl/logs/2026-11-03T02-37-32-pc1_B_on_2.log t=590.3).
do
	local bailed, pull = hitAfterPull(330, 80)
	check("no bail with HP to spare: the lead goes on", not bailed and field(pull, "why") ~= "interrupted:bail", pull)
end

-- The shed (user 06/11/2026: "get the neutrals onto your allied creeps and not tank asap after pull succeeds"): in the watch,
-- once a creep of ours attacks the neutral that still hits the puller, the puller walks out of its range plus ShedMargin and
-- stays there; the job still ends ok. Bug-hunt mark 13, ~/.dotactl/logs/2026-11-05T18-13-16-bug-hunt_observe_team-bots_e3fcbd4.log
-- t=322-330 (WD pid 7, camp 26): held the watch point at 67% -> 44% HP while 1-4 creeps fought the neutrals from t=324.
local function dist2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- `opp` (slice oha-pull-shed-end, the opposite rule): once our creep is on the kobold, a second neutral with no attack target
-- either stands beside the puller (`idle`) or closes on it at 300 a second from 1,100 to its attack range plus 400, then stops
-- there (`chase`; returned: when it stopped, and when the job ended).
local function shedPull(engage, opp)
	local w = world({ reading = OUT })
	for k in pairs(NEUTRALS) do NEUTRALS[k] = nil end
	local kobold = MakeNeutral({ x = SMALL.x, y = SMALL.y })
	kobold.target = w.sup
	local meet = require("bots/FunLib/humaniser/camps").ByIdx(1).pull.meetPoint
	local creep, far, ended, extra, ed, stopT
	local out = capture(function()
		while T < 140 and ended == nil do
			frame(w)
			local running = w.H.PullJob.Running(w.sup)
			-- The neutral chases the puller 100 behind it until our creep reaches it, then fights where it stands.
			if running and creep == nil and w.sup.loc.y > SMALL.y + 300 then kobold.loc = Vector(w.sup.loc.x, w.sup.loc.y - 100) end
			if engage and running and creep == nil and dist2(w.sup.loc, meet) < 50 then
				creep = MakeCreep({ team = 2, x = kobold.loc.x, y = kobold.loc.y - 50, target = kobold })
			end
			if creep ~= nil and kobold.target == w.sup and dist2(w.sup.loc, kobold.loc) > kobold:GetAttackRange() + 200 then kobold.target = creep end
			if creep ~= nil then far = math.max(far or 0, dist2(w.sup.loc, kobold.loc)) end
			if opp ~= nil and creep ~= nil and running then
				if extra == nil then
					extra = MakeNeutral({ x = w.sup.loc.x, y = w.sup.loc.y })
					ed = 1100
				end
				local r = extra:GetAttackRange()
				ed = opp == "idle" and r + 100 or math.max(r + 400, ed - 30)
				if opp == "chase" and ed == r + 400 and stopT == nil then stopT = T end
				extra.loc = Vector(w.sup.loc.x + ed, w.sup.loc.y)
			end
			if (creep ~= nil or T > 100) and not running then ended = T end
		end
	end)
	local during = out
	out = capture(function() local t = T while T < t + 30 do frame(w) end end)
	for _, l in ipairs(out) do table.insert(during, l) end
	-- The first pull's line: a later slot's pull may write first in the 30 s after (a failed one has no trail to wait for).
	local first
	for _, l in ipairs(lines(during, "pull_job")) do if first == nil and field(l, "res") == "ok" then first = l end end
	return first or lines(out, "pull_job")[1], far, kobold, w, during, stopT, ended
end
do
	local pull, far, kobold, w = shedPull(true)
	check("shed: the puller walked out of the neutral's range plus ShedMargin, and it turned onto our creep", far ~= nil
		and far >= kobold:GetAttackRange() + 300 - 1 and kobold.target ~= nil and kobold.target ~= w.sup, far)
	check("shed: the job ended ok (not a bail) with the shed's start and HP logged", pull ~= nil and field(pull, "res") == "ok"
		and field(pull, "shs") ~= nil and field(pull, "shh") ~= nil, pull)
	local plain, _, _, _, plainOut = shedPull(false)
	check("shed: no creep on the neutral, no shed", plain ~= nil and field(plain, "shs") == nil, plain)
	check("shed end: with no creep on the neutral the watch runs to its timer", plain ~= nil and field(plain, "we") == "timer", plain)
	-- The opposite rule: a neutral beside the puller, or one closing on it from out of range, keeps the watch to its timer.
	local held = shedPull(true, "idle")
	check("shed end: a neutral idle beside the puller holds the watch to its timer", held ~= nil and field(held, "res") == "ok"
		and field(held, "we") == "timer" and field(held, "wb") == "near", held)
	local chased, _, _, _, _, stopT, endT = shedPull(true, "chase")
	check("shed end: a neutral closing on the puller holds the release until it stops closing", chased ~= nil and field(chased, "res") == "ok"
		and stopT ~= nil and endT ~= nil and endT >= stopT and field(chased, "wb") == "close", tostring(stopT) .. " " .. tostring(endT) .. " " .. tostring(chased))
	check("shed end: a free release logs the neutrals' distance to the puller 2 s after, none on it", pull ~= nil
		and tonumber(field(pull, "fn") or "") ~= nil and field(pull, "ft") == "0", pull)
	check("phases: no shed line without a creep on the neutral", (function()
		for _, l in ipairs(phases(plainOut)) do if field(l, "phase") == "shed" then return false end end
		return #phases(plainOut) > 0
	end)())
end

-- Slice oha-pull-phases: each phase the pull enters writes one line with its hold (PHASES), between the job's start and end
-- lines and with its aid; the shed is its own phase inside the watch, and the watch follows it once ShedFor has run out.
do
	local pull, _, _, w, out = shedPull(true)
	local seq, aid, ok = {}, nil, true
	local watchT, endT
	local started, ended = false, false
	for _, l in ipairs(out) do
		if l:find("ev=job ", 1, true) and field(l, "job") == "pull" then
			local ph = field(l, "phase")
			-- The trail runs into the next slot's pull: only the first attempt's lines are read.
			if aid ~= nil and field(l, "aid") ~= aid then
			elseif ph == "start" then started, aid = true, field(l, "aid")
			elseif ph == "end" then ended, endT = true, tonumber(l:match("t=([%d.]+)"))
			else
				if ph == "watch" and watchT == nil then watchT = tonumber(l:match("t=([%d.]+)")) end
				ok = ok and started and not ended and field(l, "hold") == "hard" and field(l, "aid") == aid
				table.insert(seq, ph)
			end
		end
	end
	local function index(name, from)
		for i = from or 1, #seq do if seq[i] == name then return i end end
	end
	local tr = index("travel")
	local ag = tr and index("aggro", tr)
	local ld = ag and index("lead", ag)
	local wt = ld and index("watch", ld)
	local sh = wt and index("shed", wt)
	check("phases: each line inside the job, hard, with the job's aid", ok and aid ~= nil, table.concat(seq, ","))
	check("phases: travel, aggro, lead, watch, shed, in order, and the job ends in the shed", sh ~= nil and sh == #seq, table.concat(seq, ","))
	-- Slice oha-pull-shed-end: the neutral is off the puller and on our creep, so the watch ends `free`, well before its timer (8 s past
	-- the meet at the least).
	check("shed end: the ok pull's watch ended free", pull ~= nil and field(pull, "res") == "ok" and field(pull, "we") == "free", pull)
	check("shed end: the job ended within the watch's first 8 s", watchT ~= nil and endT ~= nil and endT - watchT < 8,
		tostring(watchT) .. " " .. tostring(endT))
	check("phases: no phase written twice in a row", (function()
		for i = 2, #seq do if seq[i] == seq[i - 1] then return false end end
		return true
	end)(), table.concat(seq, ","))
end

-- The table is the hold: a phase made soft in PHASES holds soft while the pull is in it, and the line says so (the cell a later
-- behaviour merge changes).
do
	local w = world({ reading = OUT })
	local P = w.H.PullJob
	P.PHASES.travel = "soft"
	local out = capture(function()
		local t = T
		while T < t + 20 and not P.Running(w.sup) do frame(w) end
		-- The verb's first step (this frame) labels travel; the next round asks the hold in it (this world moves the hero to
		-- its order in one frame, so the round after is the wait).
		frame(w)
	end)
	local travel
	for _, l in ipairs(phases(out)) do if field(l, "phase") == "travel" then travel = l end end
	local softNow = w.desire
	P.PHASES.travel = "hard"
	frame(w)
	local hardAgain = w.desire
	check("soft cell: the travel line says soft", travel ~= nil and field(travel, "hold") == "soft", travel)
	check("soft cell: the decider holds soft in travel", P.Running(w.sup) and softNow < w.H.Decider.HARD and softNow > 0, softNow)
	check("soft cell: back to hard, the hold is HARD at the next round", hardAgain == w.H.Decider.HARD, hardAgain)
end

-- Only the supports pull (the trip table): a pos3 is no puller.
do
	local w = world({ reading = OUT })
	w.sup.pos = 3
	check("a pos3 is no puller", not w.H.CampRead.IsPuller(w.sup))
end

-- A slot drifts by a fraction of a second as the camp's timing is re-read (neutral-speed-at-order); the bookkeeping keys by the
-- pulled wave, so a cancelled pull does not restart on its own slot (lctl10, ~/.dotactl/logs lctl10_A_on_1, pid 9 slot 376.424
-- cancelled:one at t=375.3, then slot 376.359 started again and ended ok at t=400.3).
do
	local w = world({ reading = OUT })
	local P = w.H.PullJob
	check("same wave: a drifted slot", P.SameWave(376.424, 376.359))
	check("same wave: the camp's other slot is another wave", not P.SameWave(376.4, 346.4))
	check("same wave: nothing handled yet", not P.SameWave(nil, 376.4))
end

-- Drill `pull` (humaniser/drill.ts): the rep of the pulled wave decides; a control rep stays (why=drill).
do
	local function drilled(o)
		local w = world({ reading = OUT })
		local cust = package.loaded["bots/FunLib/custom_loader"]
		cust.Overrides = { Drill = "pull" }
		w.H.Drill.ResetCache()
		local tab = w.H.Drill.TABLE.pull
		local control = tab.rep.control
		-- control 1 withholds every rep.
		if o.off then tab.rep.control = 1 end
		-- `o.pos`: the lane's puller is a pos4, which the drill benches.
		if o.pos then w.sup.pos = o.pos end
		local puller = w.H.CampRead.IsPuller(w.sup)
		local role = w.H.Drill.RoleOf(w.sup)
		local out = run(w, 75)
		tab.rep.control = control
		cust.Overrides = nil
		w.H.Drill.ResetCache()
		return role, lines(out, "choice")[1], lines(out, "job")[1], puller
	end
	local role, choice, job = drilled({})
	check("drill pull: the pos5 is the cast", role == "cast", role)
	check("drill pull: an input-on rep pulls (rule drill)", choice ~= nil and field(choice, "go") == "1" and field(choice, "rule") == "drill" and job ~= nil, choice)
	role, choice, job = drilled({ off = true })
	check("drill pull: a control rep stays (why=drill)", choice ~= nil and field(choice, "go") == "0" and field(choice, "why") == "drill" and job == nil, choice)
	-- pullrig1: the three benched pullers each wrote an input-on line (why=late from their fountains) and could have started.
	local puller
	role, choice, job, puller = drilled({ pos = 4 })
	check("drill pull: a benched puller is not asked", puller and role == "bench" and choice == nil and job == nil, tostring(role) .. " " .. tostring(choice))
end

-- The shadow (plan s5), written by the decider for a row with `switch`: a puller whose pull is switched off logs the slot the on arm's puller decides, with the same want,
-- once per wave, and nothing is ordered. The on arm's own line is the comparison, from the same world.
do
	local function shadowed(w, untilT)
		return capture(function()
			while T < untilT do
				frame(w)
			end
		end)
	end
	local on = lines(run(world({ reading = OUT }), 75), "choice")[1]
	local w = world({ reading = OUT, on = false })
	local n0 = #ACTIONS
	local off = lines(shadowed(w, 75), "choice")
	check("shadow: switched off, one line for the slot the on arm decided, wanted, not started", #off == 1 and field(off[1], "slot") == field(on, "slot")
		and field(off[1], "want") == "1" and field(off[1], "go") == "0" and field(off[1], "why") == "off" and field(off[1], "src") == "shadow"
		and field(off[1], "pa") == field(on, "pa") and field(on, "src") == "own", off[1])
	check("shadow: no job, no order, the hero stays in lane", not w.H.PullJob.Running(w.sup) and w.sup.mode == LANING and #ACTIONS == n0, #ACTIONS - n0)
	check("shadow: the lane read once for the slot", w.reads == 1, w.reads)
	local nextWave = lines(shadowed(w, 105), "choice")
	check("shadow: the next wave's slot gets its own line", #nextWave == 1 and tonumber(field(nextWave[1], "slot")) == tonumber(field(on, "slot")) + 30, nextWave[1])
	w = world({ reading = { state = "IN", clash = 7000, move = -500, q = 0.3, own = 500, tower = false }, on = false })
	off = lines(shadowed(w, 75), "choice")
	check("shadow: a lane coming in is logged as not wanted", #off == 1 and field(off[1], "want") == "0" and field(off[1], "why") == "off", off[1])
	w = world({ reading = OUT })
	local both = lines(shadowed(w, 75), "choice")
	check("shadow: silent where the pull is switched on", #both == 1 and field(both[1], "src") == "own" and field(both[1], "go") == "1", #both)
	w = world({ reading = OUT, on = false })
	w.sup.pos = 3
	check("shadow: silent for a hero that is not the lane's puller", #lines(shadowed(w, 75), "choice") == 0)
end

-- The row's `wants` has no side effects (offers proposal s9, slice oha-row-pure): asked outside the decider, at every frame to the
-- leave time and twice in the frame, it writes no line, starts nothing, and gives the same slot and target each time.
do
	local w = world({ reading = OUT })
	local R = require("bots/FunLib/humaniser/reads").READS
	local first, second
	local printed = capture(function()
		while T < 75 and first == nil do
			local o = w.H.PullJob.ROW.wants(w.sup, R)
			if o ~= nil and o.tgt ~= nil then
				first = o
				second = w.H.PullJob.ROW.wants(w.sup, R)
			end
			T = T + 0.1
		end
	end)
	check("pure wants: a start offered with its line, and the same answer asked again", first ~= nil and second ~= nil and first.tgt == second.tgt
		and first.line ~= nil and second.line ~= nil and first.line.key == second.line.key and first.line.close == nil and first.line.hold == nil
		and first.data ~= nil, first and first.tgt)
	check("pure wants: no line written, nothing started", #lines(printed, "choice") == 0 and #lines(printed, "job") == 0 and not w.H.PullJob.Running(w.sup), #printed)
	check("pure wants: the lane read once for the slot", w.reads == 1, w.reads)
	-- A closing answer (the lane coming in) and the shadow's, asked twice each: the same line, nothing written.
	w = world({ reading = { state = "IN", clash = 7000, move = -500, q = 0.3, own = 500, tower = false } })
	local c1, c2, s1
	printed = capture(function()
		while T < 75 and c1 == nil do
			local o = w.H.PullJob.ROW.wants(w.sup, R)
			if o ~= nil then
				c1 = o
				c2 = w.H.PullJob.ROW.wants(w.sup, R)
				s1 = w.H.PullJob.ROW.wants(w.sup, R, true)
			end
			T = T + 0.1
		end
	end)
	check("pure wants: a closing answer, the same when asked again, and as a shadow", c1 ~= nil and c1.tgt == nil and c1.line.close == "lane" and not c1.line.want
		and c2 ~= nil and c2.line.close == "lane" and c2.line.key == c1.line.key and s1 ~= nil and s1.line.close == nil and s1.line.key == c1.line.key and s1.tgt == nil,
		c1 and c1.line.close)
	check("pure wants: a closing answer writes nothing", #lines(printed, "choice") == 0, #printed)
end


-- The puller's record of its camp (families proposal s5: the trigger reads the camp fogged, cn 0 in every pullchain1 slot).
-- A look replaces it only when full (the box's corners in sight, or the hero at the camp); a partial look only raises it.
-- Between looks it moves by the game's rules: a neutral seen dying drops out, and an empty camp gets a set at the mark.
do
	local w = world({ reading = OUT, visible = true, weak = true })
	local P, sp = w.H.CampRead, require("bots/FunLib/humaniser/camps").SpawnerByIdx(1)
	T = 70
	local seen = {}
	for i = 1, 3 do seen[i] = MakeNeutral({ x = SMALL.x + 20 * i, y = SMALL.y }) end
	P.NoteSighting(sp, P.CampStateOf(sp), false)
	local k = P.Known(sp)
	check("record: a full look sets it from the camp (3, seen)", k.n == 3 and k.src == "seen", k.n .. " " .. k.src)
	FOGGED = campFog
	seen[1].hp, seen[2].removed = 0, true
	check("record: in fog, neutrals seen dying drop out of it", P.Known(sp).n == 1, P.Known(sp).n)
	T = 121
	check("record: a leftover in the box blocks the 2:00 spawn", P.Known(sp).n == 1 and P.Known(sp).src == "seen", P.Known(sp).n)
	seen[3].hp = 0
	T = 181
	k = P.Known(sp)
	check("record: an empty camp gets a set at the 3:00 mark, by the rules, aged from the last look", k.n == 3 and k.src == "rules" and k.age == 111, k.n .. " " .. k.src .. " " .. k.age)
	-- A partial look (origin in sight, the box's corners not, the hero away): only a higher count replaces the record.
	P.NoteStack(sp, {}, 7)
	local function look(n, close)
		local units = {}
		for i = 1, n do units[i] = MakeNeutral({ x = SMALL.x, y = SMALL.y }) end
		P.NoteSighting(sp, { n = n, seen = n, hp = 0, vis = true, full = false, units = units }, close)
	end
	look(2, false)
	check("record: a partial look of 2 leaves a record of 7", P.Known(sp).n == 7, P.Known(sp).n)
	look(9, false)
	check("record: a partial look of 9 raises it", P.Known(sp).n == 9, P.Known(sp).n)
	-- The hero at the camp sees two; the others on the record are out of its view, so not in the camp.
	for _, u in ipairs(NEUTRALS) do u.unseen = true end
	look(2, true)
	check("record: the hero's own look at the camp lowers it", P.Known(sp).n == 2, P.Known(sp).n)
	P.Hold(sp, T + 10)
	look(8, true)
	check("record: a stack's hold keeps every look out", P.Known(sp).n == 2, P.Known(sp).n)
	P.NoteStack(sp, {}, nil)
	check("record: a stack read unseen adds a set by the rules and ends the hold", P.Known(sp).n == 3 and P.Known(sp).src == "rules", P.Known(sp).n)
end

-- The look at the camp scans the neutral list once a frame however many rows ask (the pull asks for the record, the decision
-- and its first step in one frame), and each asker gets a copy it may write its decision onto.
do
	local w = world({ reading = OUT, visible = true, weak = true })
	local P, sp = w.H.CampRead, require("bots/FunLib/humaniser/camps").SpawnerByIdx(1)
	for i = 1, 3 do MakeNeutral({ x = SMALL.x + 20 * i, y = SMALL.y }) end
	local scans, list = 0, GetUnitList
	GetUnitList = function(...) scans = scans + 1 return list(...) end
	T = 70
	local a, b = P.CampStateOf(sp), P.CampStateOf(sp)
	a.dmg = 99
	local n1 = scans
	T = 70.1
	local c = P.CampStateOf(sp)
	GetUnitList = list
	check("camp look: two asks in a frame scan once, the next frame scans again", n1 == 1 and scans == 2 and a.n == 3 and b.n == 3 and c.n == 3, n1 .. " " .. scans)
	check("camp look: a decision field written on one ask is not on the next", b.dmg == nil and c.dmg == nil)
end

-- Only a strong camp is pulled: a wanted slot with the record under the bar is not started (`why=weak`), the line carries
-- the record; the stack row is what builds the camp.
do
	local w = world({ reading = OUT, weak = true })
	local out = run(w, 90)
	local choice = lines(out, "choice")
	check("weak: one line, wanted, not started, why=weak, rn from the rules", #choice == 1 and field(choice[1], "want") == "1" and field(choice[1], "go") == "0"
		and field(choice[1], "why") == "weak" and field(choice[1], "rn") == "3" and field(choice[1], "rsrc") == "rules", choice[1])
	check("weak: no job, the hero stays in lane", #lines(out, "job") == 0 and w.sup.mode == LANING)
end

-- The record says strong, but the puller's own look on arrival counts three: the pull is cancelled `weak` before the hit.
do
	local w = world({ reading = OUT })
	for i = 1, 3 do MakeNeutral({ x = SMALL.x + 20 * i, y = SMALL.y }).dps = 1 end
	-- Fogged at the trigger (the record decides), in sight once the puller nears the camp.
	FOGGED = function(v) return campFog(v) and (T < 72 or GetUnitToLocationDistance(w.sup, SMALL) > 700) end
	local out = run(w, 100)
	local choice, pulls = lines(out, "choice"), lines(out, "pull_job")
	check("arrival: started on the record of 6", field(choice[1], "go") == "1" and field(choice[1], "rn") == "6", choice[1])
	check("arrival: the look at the camp cancels it weak", #pulls == 1 and field(pulls[1], "res") == "fail" and (field(pulls[1], "why") or ""):find("weak", 1, true) ~= nil
		and field(pulls[1], "hit") == "0", pulls[1])
	check("arrival: the record now holds the look", w.H.CampRead.Known(require("bots/FunLib/humaniser/camps").SpawnerByIdx(1)).n == 3)
end

-- A switched-off puller still looks at its camp with telemetry off: the farm loop prices camps from this shared record, so
-- a released game (telemetry off) farms on the same record as a test game.
do
	for _, tel in ipairs({ true, false }) do
		local w = world({ reading = OUT, on = false, visible = true, telemetry = tel, supAt = SMALL })
		for i = 1, 3 do MakeNeutral({ x = SMALL.x + 20 * i, y = SMALL.y }) end
		run(w, 63)
		local n = w.H.CampRead.Known(require("bots/FunLib/humaniser/camps").SpawnerByIdx(1)).n
		check("switched off, telemetry " .. tostring(tel) .. ": the look replaces the record of 6 with 3", n == 3, n)
	end
end

finish()
