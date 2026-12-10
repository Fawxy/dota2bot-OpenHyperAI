dofile(HARNESS_DIR .. "/lane_world.lua")
-- The tower hit (Ours.TowerHit) as a row of the decider: its offer, its shadow, its verb and its hold. Radiant's hero near Dire's bot tier-1
-- tower (2800, -5000: range 700, hull 144) with Radiant's lane creeps at it.

local dota = require("bots/ts_libs/dota/index")
local Tower, Lane, FARM, LANING = dota.Tower, dota.Lane, dota.BotMode.Farm, dota.BotMode.Laning

local function capture(fn)
	local printed, old = {}, print
	print = function(s) table.insert(printed, tostring(s)) end
	local ok, err = pcall(fn)
	print = old
	if not ok then error(err, 0) end
	return printed
end
local function lines(all, ev, kind)
	local r = {}
	for _, l in ipairs(all) do
		if l:find("ev=" .. ev .. " ", 1, true) and (kind == nil or l:find("kind=" .. kind, 1, true)) and not (ev == "job" and l:find(" hold=", 1, true)) then table.insert(r, l) end
	end
	return r
end
local function phases(all)
	local r = {}
	for _, l in ipairs(all) do if l:find("ev=job ", 1, true) and l:find(" hold=", 1, true) then table.insert(r, l) end end
	return r
end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Mocks the shared stubs lack: the tower's invulnerability and the creeps a hero's nearby read lists (their team's, and the neutrals).
local U
local function mocks(tw)
	U = getmetatable(tw).__index
	function U:IsInvulnerable() return self.inv == true end
	function U:GetNearbyCreeps(r, enemy)
		local out = {}
		for _, list in ipairs({ CREEPS[enemy and 3 or 2], NEUTRALS }) do
			for _, c in ipairs(list) do if not c.removed and dist(c.loc, self.loc) <= r then table.insert(out, c) end end
		end
		return out
	end
end

-- `o.on` false: the switch is off. `o.clock`: Customize.Overrides.ClockOffset. `o.heroAt`: the hero's place. `o.creeps` false: none of our creeps.
local function world(o)
	o = o or {}
	package.loaded["bots/FunLib/engine/tasks"] = nil
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	local C = package.loaded["bots/FunLib/custom_loader"]
	C.Ours = {}
	for name in pairs(H.Ours.DEFAULTS) do C.Ours[name] = false end
	C.Ours.TowerHit = o.on ~= false
	C.Overrides = C.Overrides or {}
	C.Overrides.ClockOffset = o.clock
	T = o.t or 700
	CURRENT_TEAM = 2
	local tw = TOWERS_W[3][Tower.Bot1]
	mocks(tw)
	tw.loc = Vector(2800, -5000)
	local hero = MakeUnit({ pid = 1, team = 2, loc = o.heroAt or Vector(1900, -5000), hp = 600, maxhp = 600 })
	hero.lane, hero.pos = Lane.Bot, 1
	local w = { H = H, hero = hero, tw = tw, ours = {}, foes = {} }
	if o.creeps ~= false then
		for i = 1, 2 do w.ours[i] = MakeCreep({ team = 2, x = 2500 - 60 * i, y = -5000 }) end
	end
	return w
end

-- mode_farm_generic's wiring: the decider wraps the chooser's gate. Orders land at once: a move puts the hero there.
local function frame(w)
	local H, bot = w.H, w.hero
	local n0 = #ACTIONS
	w.desire = H.Decider.Host(bot, H.Chooser.Gate(bot, "farm", function() return 0 end))()
	if w.desire > 0 then
		bot.mode = FARM
		H.Decider.HostThink(bot, H.Chooser.HostThink(bot, "farm", function() return false end, function() return false end), function() return false end)()
	else
		bot.mode = LANING
	end
	for i = n0 + 1, #ACTIONS do
		local a = ACTIONS[i]
		if a.pid == bot.pid and a.kind == "MoveToLocation" then
			bot.action, bot.target, bot.loc = 2, nil, Vector(a.args[1].x, a.args[1].y)
		elseif a.pid == bot.pid and a.kind == "AttackUnit" then
			bot.action, bot.target = 4, a.args[1]
		end
	end
	T = T + 0.1
end
local function run(w, secs, each)
	local untilT = T + secs - 1e-6
	return capture(function() while T < untilT do frame(w) if each then each() end end end)
end
local function orders(w, kind, from)
	local r = {}
	for i = (from or 0) + 1, #ACTIONS do if ACTIONS[i].pid == w.hero.pid and ACTIONS[i].kind == kind then table.insert(r, ACTIONS[i]) end end
	return r
end
local function started(out) return #lines(out, "choice", "tower_hit") == 1 and field(lines(out, "choice", "tower_hit")[1], "go") == "1" end

-- The offer: the wave in range, the hero within reach, from 10:00.
do
	local w = world()
	local out = run(w, 1)
	local ch = lines(out, "choice", "tower_hit")
	check("offer: one tower_hit line, a start, with every input of the gate", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "want") == "1"
		and field(ch[1], "twid") == tostring(Tower.Bot1) and field(ch[1], "twtier") == "1" and field(ch[1], "twd") == "900" and field(ch[1], "twnc") == "2"
		and field(ch[1], "twat") == "none" and field(ch[1], "twmode") ~= nil and field(ch[1], "slot") == "700" and field(ch[1], "aid") ~= nil, ch[1])
	local jobs = lines(out, "job")
	check("offer: a job start naming the tower, the decider's begin line holds the tower_hit row", #jobs >= 1 and field(jobs[1], "job") == "tower_hit"
		and field(jobs[1], "phase") == "start" and field(jobs[1], "tgt") == "tower:2:" .. Tower.Bot1 and field(jobs[1], "aid") == field(ch[1], "aid"), jobs[1])
	check("offer: the row holds the hero", w.H.Decider.Held(w.hero) ~= nil and w.H.Decider.Held(w.hero).name == "tower_hit")
end

-- Not offered: each variation of the world that takes the offer away (and the same world offers, above).
local function offered(o, mutate)
	local w = world(o)
	if mutate then mutate(w) end
	local out = run(w, 1)
	return started(out) or #lines(out, "choice", "tower_hit") > 0, out, w
end
do
	check("no offer before 10:00", not offered({ t = 599 }))
	check("no offer with no creep of ours in the tower's range", not offered({ creeps = false }))
	check("no offer with the creeps beyond the tower's range plus the hulls (range 700 + 150)", not offered({}, function(w) for _, c in ipairs(w.ours) do c.loc = Vector(2800 - 900, -5000) end end))
	check("no offer with the tower invulnerable", not offered({}, function(w) w.tw.inv = true end))
	check("no offer with the tower glyphed", not offered({}, function(w) w.tw.modifiers = { modifier_fountain_glyph = 1 } end))
	check("no offer with the hero beyond 2,000 of the tower", not offered({ heroAt = Vector(700, -5000) }))
	check("an offer with the hero at 1,900", offered({ heroAt = Vector(900, -5000) }))
	check("no offer when the hero is dead", not offered({}, function(w) w.hero.alive = false end))
	-- A tier-2 tower behind a standing tier-1: the creeps at it do not make an offer.
	local t2 = nil
	local o2 = offered({}, function(w)
		t2 = setmetatable({ pid = -1, team = 3, bot = true, alive = true, hp = 1300, modifiers = {}, loc = Vector(4600, -5000), range = 700, hull = 144, dmg = 0 }, getmetatable(w.tw))
		TOWERS_W[3][Tower.Bot2] = t2
		for _, c in ipairs(w.ours) do c.loc = Vector(4500, -5000) end
	end)
	check("no offer for the tier-2 behind a standing tier-1", not o2)
	-- The tier-1 down, the tier-2 is the lane's lowest standing: the same creeps now make an offer, for tier 2.
	local ok, out = offered({}, function(w)
		local t = setmetatable({ pid = -1, team = 3, bot = true, alive = true, hp = 1300, modifiers = {}, loc = Vector(4600, -5000), range = 700, hull = 144, dmg = 0 }, getmetatable(w.tw))
		TOWERS_W[3][Tower.Bot2] = t
		w.tw.alive = false
		for _, c in ipairs(w.ours) do c.loc = Vector(4500, -5000) end
		w.hero.loc = Vector(3500, -5000)
	end)
	local ch = lines(out, "choice", "tower_hit")
	check("with the tier-1 down, the tier-2 is offered", ok and field(ch[1], "twid") == tostring(Tower.Bot2) and field(ch[1], "twtier") == "2", ch[1])
end

-- The row's clock is Config.Now: a rig fakes 10:00 with ClockOffset.
do
	check("DotaTime 300 with ClockOffset 300 offers", offered({ t = 300, clock = 300 }))
	check("DotaTime 300 with no offset does not", not offered({ t = 300 }))
end

-- The switch off: the shadow line, and nothing else.
do
	local w = world({ on = false })
	local out = run(w, 1)
	local ch = lines(out, "choice", "tower_hit")
	check("switch off: the shadow line (go=0 why=off src=shadow, want=1)", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "off" and field(ch[1], "src") == "shadow"
		and field(ch[1], "want") == "1" and field(ch[1], "twnc") == "2", ch[1])
	check("switch off: no job, no order", #lines(out, "job") == 0 and #ACTIONS == 0)
	local row
	for _, r in ipairs(w.H.Decider.ROWS) do if r.name == "tower_hit" then row = r end end
	local offer = row and row.wants(w.hero, require("bots/FunLib/humaniser/reads").READS, true)
	check("wants(bot, reads, true) returns the line alone", offer ~= nil and offer.line ~= nil and offer.line.kind == "tower_hit" and offer.tgt == nil, offer and offer.line)
	local silent = world({ on = false, t = 599 })
	check("switch off, before 10:00: no shadow line", #lines(run(silent, 1), "choice", "tower_hit") == 0)
end

-- The verb.
do
	-- Walks to a stand point inside the hero's reach, on the hero's side, then hits the tower once and does not repeat the order.
	local w = world({ heroAt = Vector(1500, -5000) })
	run(w, 0.5)
	local moves = orders(w, "MoveToLocation")
	check("go: a move towards the tower ends inside the hero's attack reach (718) and short of the tower", #moves >= 1 and dist(moves[1].args[1], w.tw.loc) < 718 and moves[1].args[1].x < 2800, moves[1] and moves[1].args[1].x)
	local n0 = #ACTIONS
	run(w, 2)
	local atk = orders(w, "AttackUnit", n0)
	local all = orders(w, "AttackUnit")
	check("hit: the tower is attacked", #all >= 1 and all[1].args[1] == w.tw)
	check("hit: one order over two seconds of the same action, not one a frame", #atk == 0 and #all == 1, #all)
	local ph = phases(run(w, 0.1))
	check("phases are written once each, soft", #ph == 0)
end
do
	local w = world({ heroAt = Vector(1500, -5000) })
	local out = run(w, 3)
	local ph = phases(out)
	check("phase lines: go then hit, hold=soft", #ph == 2 and field(ph[1], "phase") == "go" and field(ph[2], "phase") == "hit" and field(ph[1], "hold") == "soft" and field(ph[2], "hold") == "soft", ph[1])
	check("held soft under the farm host: a desire under the hard hold, over nothing", w.desire > 0 and w.desire < w.H.Decider.HARD and w.hero.mode == FARM and w.H.Decider.Soft(w.hero), w.desire)
end

-- The tower targets the hero: back off to range + 250 on the hero's side, hold there, and return once it turns.
do
	local w = world({ heroAt = Vector(2300, -5000) })
	run(w, 1)
	check("backoff setup: the hero attacks the tower first", #orders(w, "AttackUnit") == 1 and orders(w, "AttackUnit")[1].args[1] == w.tw)
	w.tw.target = w.hero
	local n0 = #ACTIONS
	run(w, 1)
	local mv = orders(w, "MoveToLocation", n0)
	check("back-off: one move to the point 950 from the tower on the hero's side", #mv == 1 and math.abs(mv[1].args[1].x - (2800 - 950)) < 1 and math.abs(mv[1].args[1].y + 5000) < 1, mv[1] and mv[1].args[1].x)
	local n1 = #ACTIONS
	run(w, 2)
	check("back-off: stays there while the tower targets it (no further order)", #ACTIONS == n1)
	w.tw.target = w.ours[1]
	run(w, 1)
	check("the tower turned: the hero walks back in and hits it", #orders(w, "MoveToLocation", n1) >= 1 or #orders(w, "AttackUnit", n1) >= 1)
	local last = orders(w, "AttackUnit")
	check("the tower turned: the last order is an attack on the tower", last[#last].args[1] == w.tw)
end

-- Their creeps first: the lowest HP lane creep, never a neutral; the tower once none is left.
do
	local w = world({ heroAt = Vector(2150, -5000) })
	local hi = MakeCreep({ team = 3, x = 2600, y = -5000, hp = 300 })
	local lo = MakeCreep({ team = 3, x = 2620, y = -5000, hp = 100 })
	local neutral = MakeNeutral({ x = 2500, y = -5000, hp = 10 })
	run(w, 1)
	local atk = orders(w, "AttackUnit")
	check("foes: the first attack is on the lowest HP lane creep (not the tower, not the neutral)", #atk == 1 and atk[1].args[1] == lo, atk[1] and atk[1].args[1].hp)
	RemoveCreep(lo)
	run(w, 1)
	atk = orders(w, "AttackUnit")
	check("foes: then the next lowest", #atk == 2 and atk[2].args[1] == hi)
	RemoveCreep(hi)
	run(w, 1)
	atk = orders(w, "AttackUnit")
	check("foes: with none left the tower, the neutral still ignored", #atk == 3 and atk[3].args[1] == w.tw and atk[3].args[1] ~= neutral)
end
do
	-- The back-off outranks the creeps.
	local w = world({ heroAt = Vector(2150, -5000) })
	MakeCreep({ team = 3, x = 2600, y = -5000, hp = 100 })
	w.tw.target = w.hero
	run(w, 1)
	check("back-off first: with the tower on the hero it moves and attacks nothing", #orders(w, "AttackUnit") == 0 and #orders(w, "MoveToLocation") >= 1)
end

-- Ends.
local function ends(o, change, secs)
	local w = world(o)
	run(w, 0.5)
	local out = run(w, secs or 1, nil)
	return w, out
end
local function endLine(out)
	for _, l in ipairs(out) do if l:find("ev=job ", 1, true) and l:find("phase=end", 1, true) then return l end end
end
do
	-- A unit the nearby read lists with no location (smoke2's throw in foesOf) is passed over, and the task goes on to the tower.
	local w = world({ heroAt = Vector(2150, -5000) })
	local ghost = MakeCreep({ team = 3, x = 2600, y = -5000, hp = 100 })
	ghost.unseen = true
	local out = run(w, 1)
	local atk = orders(w, "AttackUnit")
	check("no location: no end line, the tower attacked", endLine(out) == nil and #atk >= 1 and atk[#atk].args[1] == w.tw, endLine(out))
end
do
	local w = world({ heroAt = Vector(2150, -5000) })
	run(w, 0.5)
	w.tw.alive = false
	local e = endLine(run(w, 1))
	check("end fallen: the tower dead", e ~= nil and field(e, "why") == "fallen" and field(e, "aid") ~= nil, e)
	check("end fallen: the hero is handed back", w.H.Decider.Held(w.hero) == nil or w.H.Decider.Held(w.hero).name ~= "tower_hit")
end
do
	local w = world({ heroAt = Vector(2150, -5000) })
	run(w, 0.5)
	w.tw.inv = true
	local e = endLine(run(w, 1))
	check("end shielded: the tower invulnerable", e ~= nil and field(e, "why") == "shielded", e)
end
do
	local w = world({ heroAt = Vector(2150, -5000) })
	run(w, 0.5)
	for _, c in ipairs(w.ours) do RemoveCreep(c) end
	local out = run(w, 1.0)
	check("wave: not ended after 1 s without our creeps", endLine(out) == nil, endLine(out))
	out = run(w, 1.5)
	local e = endLine(out)
	check("wave: ended after 2 s without them", e ~= nil and field(e, "why") == "wave", e)
	-- A creep of ours back in range inside the 2 s keeps it.
	local w2 = world({ heroAt = Vector(2150, -5000) })
	run(w2, 0.5)
	for _, c in ipairs(w2.ours) do RemoveCreep(c) end
	run(w2, 1.0)
	MakeCreep({ team = 2, x = 2500, y = -5000 })
	local out2 = run(w2, 3)
	check("wave: a creep arriving inside the 2 s keeps the task", endLine(out2) == nil, endLine(out2))
end
do
	local w = world({ heroAt = Vector(2150, -5000) })
	local e = endLine(run(w, 61))
	check("end late: the 60 s backstop", e ~= nil and field(e, "why") == "late", e)
end
do
	local w = world({ heroAt = Vector(2150, -5000) })
	run(w, 0.5)
	w.hero.alive = false
	local e = endLine(run(w, 0.5))
	check("end dead", e ~= nil and field(e, "why") == "dead", e)
end
do
	-- The decider's danger watch: a hit from a hero ends it `danger:hit`.
	local w = world({ heroAt = Vector(2150, -5000) })
	run(w, 0.5)
	HeroHit(w.hero, T)
	local out = run(w, 2)
	local e = endLine(out)
	check("end danger: a hero's hit ends the task, named for the watch", e ~= nil and field(e, "why") == "danger:hit", e)
end
do
	-- Another mode takes the hero for longer than the ride: the end is `cut`, naming what took it.
	local w = world({ heroAt = Vector(2150, -5000) })
	run(w, 0.5)
	local out = capture(function()
		for _ = 1, 100 do
			w.H.Decider.Reset()
			w.hero.mode = LANING
			T = T + 0.1
			w.H.Tasks.Tick(w.hero)
		end
	end)
	local e = endLine(out)
	check("end cut: a mode that keeps the hero past the ride ends the task, naming it", e ~= nil and field(e, "why") == "cut" and field(e, "cut") ~= nil, e)
end

-- While the task runs, wants answers the running tower alone: no new slot, no line, even with another open tower nearer or a new run of creeps.
do
	local w = world({ heroAt = Vector(2150, -5000) })
	run(w, 0.5)
	local row
	for _, r in ipairs(w.H.Decider.ROWS) do if r.name == "tower_hit" then row = r end end
	local reads = require("bots/FunLib/humaniser/reads").READS
	local near = TOWERS_W[3][Tower.Mid1]
	near.loc = Vector(2200, -5000)
	local c = MakeCreep({ team = 2, x = 2300, y = -5000 })
	local offer = row.wants(w.hero, reads)
	check("running: wants answers the running tower's target alone (no line, no place)", offer ~= nil and offer.tgt == "tower:2:" .. Tower.Bot1 and offer.line == nil and offer.at == nil, offer and offer.tgt)
	local out = run(w, 2)
	check("running: no second start while the task runs, however many towers are in reach", #lines(out, "choice", "tower_hit") == 0 and #lines(out, "job") == 0, lines(out, "job")[1])
end

finish()
