dofile(HARNESS_DIR .. "/lane_world.lua")
-- Ours.HarassExit (harass_row.ts, harass_offer.ts `Refuse`, leash_shadow.ts `Check`): the harass window ends `closing` at a swing where the leash's
-- step-back condition holds, and no harass start is taken while it holds at the hero's place. The task runner is stubbed (the body runs as a coroutine).
local REAL_ENGINE = dofile(BOTS_ROOT .. "/bots/FunLib/engine/tasks.lua")
local dota = require("bots/ts_libs/dota/index")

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

-- o.exit: the switch. The hero is a ranged pos 2 at (0, -5000) with our creep behind it; the enemy starts o.ex away, outside its own attack reach (498) and the 588 with its step.
local function world(o)
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true, Leash = true } })
	package.loaded["bots/FunLib/custom_loader"].Ours.HarassExit = o.exit == true
	CURRENT_TEAM, OBSERVER = 2, 1
	T = 100
	TOWERS_W = { [2] = {}, [3] = {} }
	require("bots/FunLib/humaniser/threat").ResetCache()
	require("bots/FunLib/humaniser/fog_memory").ResetCache()
	local w = { starts = 0 }
	local F = package.loaded["bots/FunLib/humaniser/tasks"].ForOurs
	F.Verbs = function() return { attackReach = REAL_ENGINE.Verbs.attackReach, laneTargets = function() return {} end } end
	F.Jobs = function() return {} end
	F.Tick = function() end
	F.Running = function() return w.running end
	F.Start = function(bot, opts, body)
		opts = package.loaded["bots/FunLib/humaniser/tasks"].WithRowEnd(bot, opts)
		w.starts, w.opts, w.body = w.starts + 1, opts, body
		w.running = { name = opts.name }
		return true
	end
	package.loaded["bots/FunLib/humaniser/lane_hits"].Reset()
	w.HR = H.HarassRow or require("bots/FunLib/humaniser/harass_row")
	w.HO = require("bots/FunLib/humaniser/harass_offer")
	w.LS = require("bots/FunLib/humaniser/leash_shadow")
	w.HR.ResetCache() w.HO.ResetCache() w.LS.ResetCache()
	w.hero = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, -5000), hp = 600, maxhp = 600, mode = dota.BotMode.Laning })
	w.hero.range, w.hero.pos, w.hero.lane = 600, 2, dota.Lane.Mid
	w.attacks = 0
	function w.hero:Action_AttackUnit() w.attacks = w.attacks + 1 end
	function w.hero:GetLastAttackTime() return w.lastAttack or -1000 end
	w.foe = MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(o.ex or 700, -5000), hp = 600, maxhp = 600 })
	w.foe.range, w.foe.speed = 450, 300
	MakeCreep({ team = 2, x = -200, y = -5000, hp = 300 })
	return w
end

local function ctx(w)
	return {
		now = function() return T end,
		fail = function(r, m) return { success = false, reason = r, message = m } end,
		ok = function() return { success = true, reason = "ok" } end,
		walkTo = function() return { ____coroutine = coroutine.create(function() return { success = true } end) } end,
	}
end

-- Runs the harass body a frame at a time; `frame(i)` runs between resumes. Returns the result.
local function drive(w, frame)
	local co = w.body(ctx(w)).____coroutine
	for i = 1, 40 do
		local ok, v = coroutine.resume(co)
		if not ok then error(v, 0) end
		if coroutine.status(co) == "dead" then return v end
		T = T + 0.1
		if frame then frame(i) end
	end
end

-- A round of the decider: the row's offer, then its begin.
local function round(w)
	local offer = w.HR.ROW.wants(w.hero, {})
	if offer ~= nil and w.running == nil then w.HR.ROW.begin(w.hero, offer) end
	return offer
end

-- The enemy reaches 498 on the hero, 588 with its step. `still`: it stays at 700; else it walks in to 450 across the first swing.
local function attempt(o)
	local w = world(o)
	if o.lure then MakeCreep({ team = 2, x = 700, y = -5000, hp = 100, maxhp = 300 }) end
	local out = capture(function() round(w) end)
	local res
	out = capture(function()
		res = drive(w, function(i)
			if o.path then
				w.foe.loc = Vector(o.path(i), -5000)
				if i == o.swingAt then w.lastAttack = T end
				return
			end
			if i == 2 and not o.still then w.foe.loc = Vector(560, -5000) end
			if i == 3 then
				w.lastAttack = T
				if not o.still then w.foe.loc = Vector(450, -5000) end
			end
		end)
	end)
	return w, res, out
end

do -- on: the enemy walks in, the swing ends the window closing with no order of ours; the job's end says so
	local w, res, out = attempt({ exit = true })
	check("exit on: the window ends cancelled/closing", res ~= nil and res.reason == "cancelled" and res.message == "closing", res and (res.reason .. " " .. tostring(res.message)))
	local ex = lines(out, "kind=harass_exit")
	check("exit on: one exit line go=1 src=own why=closing naming the binding enemy", #ex == 1 and field(ex[1], "go") == "1" and field(ex[1], "src") == "own" and field(ex[1], "why") == "closing" and field(ex[1], "hbd") == "6", table.concat(out, "\n"))
	check("exit on: the leash's own swing line agrees (sbk=1)", field(lines(out, "use=swing")[1] or "", "sbk") == "1", table.concat(lines(out, "use=swing"), "\n"))
	check("exit on: the prime was the hero's only order", w.attacks == 1 and (w.hero.moves == nil or #w.hero.moves == 0), tostring(w.attacks))
	local ends = lines(capture(function() w.opts.onEnd(res) end), "phase=end")
	check("exit on: the job end names why=closing after one swing", #ends == 1 and field(ends[1], "why") == "closing" and field(ends[1], "xat") == "1", table.concat(ends, "\n"))
end

do -- off: the same walk-in keeps swinging to the end of the window; the exit is only a shadow line, once
	local w, res, out = attempt({ exit = false })
	check("exit off: the window runs on (not closing)", res ~= nil and res.message ~= "closing", res and (res.reason .. " " .. tostring(res.message)))
	local ex = lines(out, "kind=harass_exit")
	check("exit off: one shadow line go=0 src=shadow why=off", #ex == 1 and field(ex[1], "go") == "0" and field(ex[1], "src") == "shadow" and field(ex[1], "why") == "off", table.concat(out, "\n"))
	check("exit off: the leash swing line still says sbk=1", field(lines(out, "use=swing")[1] or "", "sbk") == "1")
end

do -- on, the enemy stays at 700: the swing is clear, no exit
	local w, res, out = attempt({ exit = true, still = true })
	check("exit clear: no exit line and the window does not end closing", #lines(out, "kind=harass_exit") == 0 and (res == nil or res.message ~= "closing"), table.concat(out, "\n"))
end

do -- the window: a short step-in, a lure walk-in and a sustained walk-in, each swung on the enemy 5 units a tenth of a second nearer than 586
	local function path(i) return 586 - 5 * i end
	local _, res, out = attempt({ exit = true, ex = 586, path = path, swingAt = 2 })
	check("window: a swing 0.2 s into a walk-in is not an exit", #lines(out, "kind=harass_exit") == 0 and (res == nil or res.message ~= "closing"), table.concat(out, "\n"))
	_, res, out = attempt({ exit = true, ex = 586, path = path, swingAt = 6 })
	check("window: a swing 0.6 s into a walk-in ends the window closing, the enemy outside its reach without the step", res ~= nil and res.message == "closing" and field(lines(out, "kind=harass_exit")[1], "ein") == "0" and field(lines(out, "kind=harass_exit")[1], "lure") == "0", table.concat(out, "\n"))
	_, res, out = attempt({ exit = true, ex = 586, path = path, swingAt = 6, lure = true })
	check("window: the same walk-in at a hurt creep of ours (the lure) is not an exit", #lines(out, "kind=harass_exit") == 0 and (res == nil or res.message ~= "closing"), table.concat(out, "\n"))
	_, res, out = attempt({ exit = true, ex = 586, path = function(i) return 586 - 8 * i end, swingAt = 12, lure = true })
	check("window: inside its reach without the step ends it even with the lure", res ~= nil and res.message == "closing" and field(lines(out, "kind=harass_exit")[1], "ein") == "1", table.concat(out, "\n"))
end

-- The guard: one round per position of the enemy, 0.3 s apart, the hero standing still; `lure` adds a hurt creep of ours beside the enemy.
local function guard(o, positions)
	local w = world(o)
	if o.lure then MakeCreep({ team = 2, x = 700, y = -5000, hp = 100, maxhp = 300 }) end
	local offers = {}
	local out = capture(function()
		for i, x in ipairs(positions) do
			if i > 1 then T = T + 0.3 end
			w.foe.loc = Vector(x, -5000)
			offers[i] = w.HR.ROW.wants(w.hero, {})
		end
	end)
	return w, offers, out
end

do
	local sustained = { 700, 586, 580 } -- 0.6 s of walking at the hero, inside its reach with the step, outside without
	local w, offers, out = guard({ exit = true }, sustained)
	local ch = lines(out, "why=closing")
	check("guard on: before the walk-in has run CloseFor the start is offered", offers[1] ~= nil and offers[2] ~= nil)
	check("guard on: a sustained walk-in is refused with one line why=closing src=own go=0 and the detail", offers[3] == nil and #ch == 1 and field(ch[1], "src") == "own" and field(ch[1], "go") == "0" and field(ch[1], "hep") == "6" and field(ch[1], "kind") == "harass" and field(ch[1], "ein") == "0" and field(ch[1], "lure") == "0" and tonumber(field(ch[1], "cdur")) >= 0.4, table.concat(out, "\n"))
	w, offers, out = guard({ exit = false }, sustained)
	ch = lines(out, "why=closing")
	check("guard off: the same read still offers, and logs the refusal as a shadow", offers[3] ~= nil and #ch == 1 and field(ch[1], "src") == "shadow", table.concat(out, "\n"))
	w, offers, out = guard({ exit = true }, { 700, 586 })
	check("guard on: a short step-in (0.3 s) is not refused", offers[2] ~= nil and #lines(out, "why=closing") == 0, table.concat(out, "\n"))
	w, offers, out = guard({ exit = true, lure = true }, sustained)
	check("guard on: a walk-in at a hurt creep of ours (the lure) is not refused", offers[3] ~= nil and #lines(out, "why=closing") == 0, table.concat(out, "\n"))
	w, offers, out = guard({ exit = true }, { 700, 586, 586, 586 })
	check("guard on: an enemy standing at 586 is not coming, not refused", offers[4] ~= nil and #lines(out, "why=closing") == 0, table.concat(out, "\n"))
	w, offers, out = guard({ exit = true, lure = true }, { 700, 560, 480 })
	ch = lines(out, "why=closing")
	check("guard on: inside its reach without the step is refused even with the lure", offers[3] == nil and #ch == 1 and field(ch[1], "ein") == "1" and field(ch[1], "lure") == "1", table.concat(out, "\n"))
end

do -- the shadow cycle (row off) takes the same guard: a first cycle ends when the enemy leaves sight; it comes back closing
	local function cycles(exit)
		local w = world({ exit = exit })
		package.loaded["bots/FunLib/custom_loader"].Ours.LaneHarass = false
		w.HO.SETTINGS.Every = 0.1
		return lines(capture(function()
			w.HO.Shadow(w.hero)
			T = 100.2 w.foe.loc = Vector(560, -5000) w.HO.Shadow(w.hero)
			T = 100.4 w.foe.alive = false w.HO.Shadow(w.hero)
			T = 100.6 w.foe.alive = true w.foe.loc = Vector(540, -5000) w.HO.Shadow(w.hero)
			T = 101 w.HO.Shadow(w.hero)
			T = 106 w.HO.Shadow(w.hero)
			T = 107 w.HO.Shadow(w.hero)
		end), "ev=choice")
	end
	local on, off = cycles(true), cycles(false)
	check("shadow cycle on: the closing return is refused and opens no second cycle", #lines(on, "why=closing") == 1 and #lines(on, "why=off") == 1, table.concat(on, "\n"))
	check("shadow cycle off: the same refusal is logged as a shadow and the second cycle runs", #lines(off, "why=closing") == 1 and #lines(off, "why=off") == 2, table.concat(off, "\n"))
end
finish()
