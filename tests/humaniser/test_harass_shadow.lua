dofile(HARNESS_DIR .. "/lane_world.lua")
-- The harass's step-back shadow (harass_row.ts `exitShadow`, harass_offer.ts `RefuseShadow`, leash_shadow.ts `Check`): at a swing where the leash's
-- step-back condition holds one would-be exit line, and at a start where it holds at the hero's place one would-be refusal line; nothing is ended or
-- refused. The task runner is stubbed (the body runs as a coroutine).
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

-- The hero is a ranged pos 2 at (0, -5000) with our creep behind it; the enemy starts o.ex away, outside its own attack reach (498) and the 588 with its step.
local function world(o)
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true, Leash = true } })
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

-- The enemy reaches 498 on the hero, 588 with its step. `path(i)`: its x at frame i (a tenth of a second apart); the hero swings at `swingAt`.
local function attempt(o)
	local w = world(o)
	if o.lure then MakeCreep({ team = 2, x = 700, y = -5000, hp = 100, maxhp = 300 }) end
	local out = capture(function() round(w) end)
	local res
	local swings = {}
	out = capture(function()
		res = drive(w, function(i)
			w.foe.loc = Vector(o.path(i), -5000)
			if i == o.swingAt or (o.swingAt2 ~= nil and i == o.swingAt2) then w.lastAttack = T end
		end)
	end)
	return w, res, out
end
local function exitLines(out) return lines(out, "kind=harass_exit") end

do -- the window: a short step-in, a sustained walk-in, the same at a lure and inside the reach each write (or not) one shadow line and end nothing
	local function path(i) return 586 - 5 * i end
	local w, res, out = attempt({ ex = 586, path = path, swingAt = 2 })
	check("window: a swing 0.2 s into a walk-in writes no would-be exit", #exitLines(out) == 0, table.concat(out, "\n"))
	w, res, out = attempt({ ex = 586, path = path, swingAt = 6 })
	local ex = exitLines(out)
	check("window: a swing 0.6 s into a walk-in writes one would-be exit, go=0 src=shadow, the enemy outside its reach without the step", #ex == 1 and field(ex[1], "go") == "0" and field(ex[1], "src") == "shadow" and field(ex[1], "why") == "off" and field(ex[1], "ein") == "0" and field(ex[1], "lure") == "0" and field(ex[1], "hbd") == "6" and tonumber(field(ex[1], "cdur")) >= 0.4, table.concat(out, "\n"))
	check("window: and ends nothing (the job runs on, no closing end)", res ~= nil and res.message ~= "closing" and w.attacks >= 1, res and tostring(res.message))
	w, res, out = attempt({ ex = 586, path = path, swingAt = 6, swingAt2 = 8 })
	check("window: a second swing in the same attempt writes no second line", #exitLines(out) == 1, table.concat(out, "\n"))
	w, res, out = attempt({ ex = 586, path = path, swingAt = 6, lure = true })
	check("window: the same walk-in at a hurt creep of ours (the lure) writes none", #exitLines(out) == 0, table.concat(out, "\n"))
	w, res, out = attempt({ ex = 586, path = function(i) return 586 - 8 * i end, swingAt = 12, lure = true })
	check("window: inside its reach without the step writes one even with the lure", #exitLines(out) == 1 and field(exitLines(out)[1], "ein") == "1" and field(exitLines(out)[1], "lure") == "1", table.concat(out, "\n"))
end

-- A start: one round per position of the enemy, 0.3 s apart, the hero standing still.
local function starts(o, positions)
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
	local w, offers, out = starts({}, sustained)
	local ch = lines(out, "why=closing")
	check("start: a sustained walk-in is still offered, with one would-be refusal line (src=shadow go=0) and its detail", offers[3] ~= nil and #ch == 1 and field(ch[1], "src") == "shadow" and field(ch[1], "go") == "0" and field(ch[1], "hep") == "6" and field(ch[1], "ein") == "0" and field(ch[1], "lure") == "0" and tonumber(field(ch[1], "cdur")) >= 0.4, table.concat(out, "\n"))
	w, offers, out = starts({}, { 700, 586 })
	check("start: a short step-in (0.3 s) writes none", offers[2] ~= nil and #lines(out, "why=closing") == 0, table.concat(out, "\n"))
	w, offers, out = starts({ lure = true }, sustained)
	check("start: a walk-in at a hurt creep of ours (the lure) writes none", offers[3] ~= nil and #lines(out, "why=closing") == 0, table.concat(out, "\n"))
	w, offers, out = starts({}, { 700, 586, 586, 586 })
	check("start: an enemy standing at 586 is not coming, none", offers[4] ~= nil and #lines(out, "why=closing") == 0, table.concat(out, "\n"))
	w, offers, out = starts({ lure = true }, { 700, 560, 480 })
	ch = lines(out, "why=closing")
	check("start: inside its reach without the step writes one even with the lure, and is offered", offers[3] ~= nil and #ch == 1 and field(ch[1], "ein") == "1" and field(ch[1], "lure") == "1", table.concat(out, "\n"))
end

do -- the shadow cycle (row off) writes the same refusal line and opens its cycle all the same
	local w = world({})
	package.loaded["bots/FunLib/custom_loader"].Ours.LaneHarass = false
	w.HO.SETTINGS.Every = 0.1
	local out = lines(capture(function()
		w.HO.Shadow(w.hero)
		T = 100.2 w.foe.loc = Vector(560, -5000) w.HO.Shadow(w.hero)
		T = 100.4 w.foe.alive = false w.HO.Shadow(w.hero)
		T = 100.6 w.foe.alive = true w.foe.loc = Vector(540, -5000) w.HO.Shadow(w.hero)
		T = 101 w.HO.Shadow(w.hero)
		T = 106 w.HO.Shadow(w.hero)
		T = 107 w.HO.Shadow(w.hero)
	end), "ev=choice")
	check("shadow cycle: the closing return writes the would-be refusal and the second cycle still runs", #lines(out, "why=closing") == 1 and #lines(out, "why=off") == 2, table.concat(out, "\n"))
end
finish()
