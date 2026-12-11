dofile(HARNESS_DIR .. "/lane_world.lua")
-- The danger read (danger_read.ts): per hero at its own place, what the enemies who reach it within 3 s would do and how far it is from cover.
local dota = require("bots/ts_libs/dota/index")

local function field(line, k) local v = line and line:match(" " .. k .. "=(%S+)") return v and tonumber(v) or v end

local D, lines, H
-- A hero at the origin (550 attack range, 300 speed, 100 HP, 24 hull), no allied tower, our fountain about 9,500 away.
local function world(o)
	o = o or {}
	LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	CURRENT_TEAM, T = 2, 100
	D = require("bots/FunLib/humaniser/danger_read")
	D.ResetCache()
	require("bots/FunLib/humaniser/fog_memory").ResetCache()
	require("bots/FunLib/humaniser/threat").ResetCache()
	require("bots/FunLib/humaniser/safe_gather").ResetCache()
	lines = {}
	require("bots/FunLib/humaniser/telemetry").SetSink(function(l) table.insert(lines, l) end)
	TOWERS_W[2], TOWERS_W[3] = {}, {}
	H = MakeUnit({ pid = 1, team = 2, loc = Vector(0, 0), hp = o.hp or 100, maxhp = 100 })
end
-- An enemy hero `d` east of the origin; `dps` is what its estimate reads per second of window.
local function foe(pid, d, o)
	o = o or {}
	local e = MakeUnit({ pid = pid, team = 3, loc = Vector(d, 0), hp = o.hp or 300, maxhp = 300 })
	e.range, e.speed = o.range or 150, o.speed or 300
	e.GetStunDuration = function() return o.stun or 0 end
	e.GetSlowDuration = function() return o.slow or 0 end
	e.GetEstimatedDamageToTarget = function(_, _, _, w) return (o.dps or 10) * w end
	return e
end
local function ally(pid, x, dps, o)
	o = o or {}
	local a = MakeUnit({ pid = pid, team = 2, loc = Vector(x, 0), hp = 100, maxhp = 100, bot = o.bot })
	a.range = 550
	a.GetEstimatedDamageToTarget = function(_, _, _, w) return dps * w end
	return a
end
local function tower(x)
	local t = MakeLaneTowers()[2][dota.Tower.Top1]
	t.loc = Vector(x, 0)
	TOWERS_W[2][dota.Tower.Top1] = t
end
local function read(bot)
	lines = {}
	T = T + 1
	CURRENT_TEAM = 2
	D.Tick(bot or H)
	return lines[1]
end

do -- the margin's two branches; a stun counts only when the hero is caught
	world()
	foe(10, 1000, { stun = 2 })
	local l = read()
	local eta = (1000 - 150 - 48) / 300
	check("caught: eta", math.abs(field(l, "eta") - eta) < 0.06, l)
	check("caught: margin is eta less the walk, less the stun", math.abs(field(l, "mg") - (field(l, "eta") - field(l, "wc") - 2)) < 0.11, l)
	check("caught: the walk is to the fountain", field(l, "wt") == nil and field(l, "wc") == field(l, "wf"), l)

	world()
	foe(10, 1000, { stun = 2 })
	tower(-300)
	l = read()
	check("covered: inside our tower", field(l, "wt") == 0 and field(l, "wc") == 0 and field(l, "otw") == 1, l)
	check("covered: margin is eta, the stun does not count", field(l, "mg") == field(l, "eta"), l)
	check("covered but hit in reach is chip", field(l, "ne") == 1 and field(l, "cls") == "chip", l)
	check("stun is still reported", field(l, "stn") == 2 and field(l, "stm") == 2, l)
end

do -- precedence: lethal over zone over chip over safe
	world()
	foe(10, 1000, { dps = 1000 })
	check("lethal while also caught", field(read(), "cls") == "lethal")
	world()
	foe(10, 1000, { dps = 10 })
	local l = read()
	check("caught, not lethal: zone", field(l, "cls") == "zone" and field(l, "mg") < 0, l)
	world()
	foe(10, 1500)
	l = read()
	check("nobody in reach but cover is farther than the enemy: still zone", field(l, "ne") == 0 and field(l, "cls") == "zone", l)
	world()
	foe(10, 1500)
	tower(-300)
	l = read()
	check("nobody in reach and covered: safe", field(l, "ne") == 0 and field(l, "vis") == 1 and field(l, "cls") == "safe" and field(l, "dmg") == 0, l)
end

do -- a melee enemy out of reach against a ranged one in reach; the window shrinks with the arrival
	world()
	foe(10, 1300, { range = 150, dps = 1000 })
	foe(11, 1300, { range = 700, dps = 100 })
	local l = read()
	check("only the ranged enemy is in reach", field(l, "ne") == 1 and field(l, "vis") == 2, l)
	-- 1.84 s to arrive leaves 1.16 s of the window, rounded up to 1.5 s
	check("its damage is over the rounded remaining window", field(l, "dmg") == 150, l)
end

do -- a human ally (not a bot) is in the balance
	world()
	local e = foe(10, 600, { range = 700 })
	H.GetEstimatedDamageToTarget = function(_, _, _, w) return 100 * w end
	ally(2, 500, 200, { bot = false })
	local l = read()
	check("human counted in na", field(l, "na") == 1, l)
	-- (100 + 200) a second against 300 HP over a 3 s window: one second
	check("human's damage shortens the enemy's time to die", field(l, "ottk") == 1, l)
	check("only the hero is logged, not the human", #lines == 1)
	world()
	foe(10, 600, { range = 700 })
	H.GetEstimatedDamageToTarget = function(_, _, _, w) return 100 * w end
	ally(2, 3000, 200, { bot = false })
	l = read()
	check("a human out of reach is not counted", field(l, "na") == 0 and field(l, "ottk") == 3, l)
end

local function spell(name, cast, dmg)
	return {
		IsNull = function() return false end, GetName = function() return name end, GetLevel = function() return 1 end,
		IsHidden = function() return false end, IsPassive = function() return false end, IsFullyCastable = function() return true end,
		GetAbilityDamage = function() return dmg end, GetCastRange = function() return cast end, GetCastPoint = function() return 0.3 end,
		GetBehavior = function() return 0 end, GetSpecialValueFloat = function() return 0 end,
	}
end

do -- an enemy's reach is EnemyReach.Of's: any spell it can cast now, however far, and a disable with no damage
	-- Melee at 1500: 1302 to walk, 4.3 s, out of the 3 s window on its attack alone.
	world()
	foe(10, 1500)
	check("far melee alone is out of reach", field(read(), "ne") == 0)
	world()
	foe(10, 1500).abilities = { [0] = spell("sniper_assassinate", 2000, 300) }
	local l = read()
	check("a spell reaching past 1,200 (the old cast cap) puts its caster in reach", field(l, "ne") == 1 and field(l, "eta") == 0, l)
	-- 1150 away with a 700-range disable: (1150 - 724) / 300 = 1.4 s, so the stun counts and widens the margin.
	world()
	foe(10, 1150, { stun = 2 }).abilities = { [0] = spell("bane_nightmare", 700, 0) }
	l = read()
	check("a no-damage disable puts its caster in reach", field(l, "ne") == 1 and math.abs(field(l, "eta") - 1.4) < 0.06, l)
	check("and its stun widens the margin", field(l, "stm") == 2 and math.abs(field(l, "mg") - (field(l, "eta") - field(l, "wc") - 2)) < 0.11, l)
end

do -- an unseen foe keeps the reach this hero last read on it in sight, for EstimateKept; then its attack reach
	-- In sight at 900 with a 700-range spell: reach 724, 0.6 s to arrive.
	world()
	local e = foe(10, 900)
	e.abilities = { [0] = spell("lina_dragon_slave", 700, 50) }
	local l = read()
	check("in sight: the spell's reach binds", math.abs(field(l, "eta") - 0.6) < 0.06, l)
	-- Unseen 1 s: 724 + 300 run reaches it now; on its attack alone (198 + 300) it would take 1.3 s.
	e.CanBeSeen = function() return false end
	LAST_SEEN[10] = { location = Vector(900, 0), time_since_seen = 1 }
	l = read()
	check("unseen 1 s: the kept spell reach, grown by its run", field(l, "fne") == 1 and field(l, "eta") == 0, l)
	T = T + 7
	l = read()
	check("read in sight more than EstimateKept ago: its attack reach, grown by its run", field(l, "fne") == 1 and math.abs(field(l, "eta") - 1.3) < 0.06, l)
end

do -- the cadence: one line per hero per second, nothing after Until
	world()
	local H2 = MakeUnit({ pid = 2, team = 2, loc = Vector(100, 0), hp = 100, maxhp = 100 })
	foe(10, 1000)
	lines = {}
	for _ = 1, 100 do T = T + 0.1 CURRENT_TEAM = 2 D.Tick(H) D.Tick(H2) end
	local n = { [1] = 0, [2] = 0 }
	for _, l in ipairs(lines) do n[field(l, "pid")] = n[field(l, "pid")] + 1 end
	check("ten seconds, ten lines each", n[1] == 10 and n[2] == 10, n[1] .. "/" .. n[2])
	lines = {}
	T = 1200.5
	for _ = 1, 30 do T = T + 0.1 D.Tick(H) end
	check("none after Until", #lines == 0, #lines)
	world()
	H.alive = false
	check("a dead hero logs nothing", read() == nil)
end

do -- the team frame is scanned once for the team's heroes in a frame
	world()
	local H2 = MakeUnit({ pid = 2, team = 2, loc = Vector(100, 0), hp = 100, maxhp = 100 })
	foe(10, 1000)
	T = T + 1
	CURRENT_TEAM = 2
	GETUNITLIST_CALLS = {}
	D.Tick(H)
	D.Tick(H2)
	check("one scan for two heroes", D.Scans() == 1 and GETUNITLIST_CALLS[dota.UnitType.EnemyHeroes] == 1, tostring(D.Scans()))
	T = T + 1
	D.Tick(H)
	check("a new frame scans again", D.Scans() == 2)
end

do -- a fogged enemy tower is never asked its attack range (the cache is shared with Threat, retreat and sustain) and still counts at the fallback reach
	world()
	local t = MakeLaneTowers()[3][dota.Tower.Top1]
	t.loc = Vector(700, 0)
	t.CanBeSeen = function() return false end
	local asked = 0
	t.GetAttackRange = function() asked = asked + 1 return 200 end
	TOWERS_W[3][dota.Tower.Top1] = t
	local l = read()
	check("fogged tower: its range was not read", asked == 0, asked)
	check("fogged tower: etw 1 within the fallback reach", field(l, "etw") == 1, l)
end

do -- an enemy gone longer than RunFor feeds fog only
	world()
	local e = foe(10, 1000)
	e.CanBeSeen = function() return false end
	LAST_SEEN[10] = { location = Vector(1000, 0), time_since_seen = 4 }
	local l = read()
	check("unseen 4 s: fog counted, nothing in reach", field(l, "fog") == 1 and field(l, "vis") == 0 and field(l, "ne") == 0 and field(l, "fne") == 0 and field(l, "eta") == nil, l)
end

do -- a chaser that steps into the fog keeps its reach and its last estimate on this hero (the Windrunner case)
	world({ hp = 100 })
	local e = foe(10, 100, { range = 150, dps = 50 })
	local l = read()
	check("in sight: lethal on its own estimate (150 over 3 s against 100 HP)", field(l, "cls") == "lethal" and field(l, "dmg") == 150, l)
	e.CanBeSeen = function() return false end
	LAST_SEEN[10] = { location = Vector(100, 0), time_since_seen = 1 }
	l = read()
	check("unseen 1 s: still in reach, its kept estimate is the damage, still lethal",
		field(l, "fne") == 1 and field(l, "ne") == 0 and field(l, "vis") == 0 and field(l, "fdmg") == 150 and field(l, "cls") == "lethal", l)
	LAST_SEEN[10] = { location = Vector(100, 0), time_since_seen = 4 }
	l = read()
	check("unseen 4 s: dropped from reach", field(l, "fne") == 0 and field(l, "fdmg") == 0 and field(l, "fog") == 1, l)
	world({ hp = 100 })
	tower(-300)
	e = foe(10, 400, { range = 150, dps = 50 })
	e.CanBeSeen = function() return false end
	LAST_SEEN[10] = { location = Vector(400, 0), time_since_seen = 1 }
	l = read()
	check("unseen before any estimate on this hero: in reach with no damage, chip", field(l, "fne") == 1 and field(l, "fdmg") == 0 and field(l, "cls") == "chip", l)
end

do -- a kept estimate is used as it was made: one made over a short window (a nuke inside it) is not scaled up when the foe comes closer in the fog
	world({ hp = 1000 })
	local e = foe(10, 1000, { range = 150, dps = 100 })
	local l = read()
	local d = field(l, "dmg")
	check("in sight at 2.5 s: an estimate over the half second left", d == 50, l)
	e.CanBeSeen = function() return false end
	LAST_SEEN[10] = { location = Vector(300, 0), time_since_seen = 1 }
	l = read()
	check("unseen and in reach at once: the kept 50, not 300", field(l, "fne") == 1 and field(l, "fdmg") == d, l)
end

do -- a seen foe, an unseen one and a mate together: the trade reads the seen foe only
	world()
	H.GetEstimatedDamageToTarget = function(_, _, _, w) return 100 * w end
	foe(10, 600, { range = 700, hp = 300 })
	local g = foe(11, 200, { range = 150, hp = 50 })
	g.CanBeSeen = function() return false end
	LAST_SEEN[11] = { location = Vector(200, 0), time_since_seen = 1 }
	ally(2, 500, 200, { bot = false })
	local l = read()
	check("one seen, one unseen in reach; the mate helps against the seen one: ottk from its 300 HP, not the unseen one's 50",
		field(l, "ne") == 1 and field(l, "fne") == 1 and field(l, "na") == 1 and field(l, "ottk") == 1, l)
end

do -- enemy creeps and an enemy tower on the hero, with no enemy hero near (the Lich, Warlock and Tiny cases)
	world({ hp = 100 })
	local c = MakeCreep({ team = 3, x = 100, y = 0, target = H })
	c.dmg, c.spa = 20, 1
	local l = read()
	check("one creep on us: 20 a second over 3 s, chip at 100 HP", field(l, "ncr") == 1 and field(l, "cdmg") == 60 and field(l, "cls") == "chip", l)
	local c2 = MakeCreep({ team = 3, x = 120, y = 0, target = H })
	c2.dmg, c2.spa = 20, 1
	l = read()
	check("two creeps on us: 120, lethal at 100 HP though no hero is near", field(l, "cdmg") == 120 and field(l, "dmg") == 0 and field(l, "cls") == "lethal", l)
	c.target, c2.target = MakeUnit({ pid = 2, team = 2, loc = Vector(200, 0), hp = 100, maxhp = 100 }), nil
	l = read()
	check("creeps on someone else count nothing", field(l, "ncr") == 0 and field(l, "cdmg") == 0, l)

	world({ hp = 250 })
	local t = MakeLaneTowers()[3][dota.Tower.Top1]
	t.loc, t.dmg, t.spa, t.target = Vector(500, 0), 100, 1, H
	TOWERS_W[3][dota.Tower.Top1] = t
	l = read()
	check("an enemy tower on us: 300 over 3 s, lethal at 250 HP", field(l, "tdmg") == 300 and field(l, "etw") == 1 and field(l, "cls") == "lethal", l)
end

do -- damage already landing: a floor only when it repeats in both seconds (damage over time from a hero out of reach)
	world({ hp = 100 })
	foe(10, 20000) -- the hitter, out of reach: the flag names an enemy player
	local G = require("bots/FunLib/humaniser/safe_gather")
	H.maxhp = 1000
	-- one nuke of 60: one drop, flagged
	H.hp = 160
	G.Tick(H)
	T = T + 0.1
	H.hp = 100
	H.heroHitAt, H.heroHitBy = T, 10
	G.Tick(H)
	local l = read()
	check("one hit lands in one half: no floor", field(l, "sus") == 0 and field(l, "cls") == "safe", l)
	world({ hp = 100 })
	foe(10, 20000) -- the hitter, out of reach: the flag names an enemy player
	G = require("bots/FunLib/humaniser/safe_gather")
	H.maxhp = 1000
	-- 20 a second for 2 s, 10 every 0.5 s off the halves' edge, hero-flagged (a damage over time)
	local hp = 140
	H.hp = hp
	for _ = 1, 20 do
		T = T + 0.1
		if math.floor(T * 10 + 0.5) % 5 == 3 then hp = hp - 10 H.heroHitAt, H.heroHitBy = T, 10 end
		H.hp = hp
		G.Tick(H)
	end
	T = T - 1
	l = read()
	check("repeating 20 a second: a floor of about 60 over the window", math.abs(field(l, "sus") - 60) <= 1 and field(l, "tot") == field(l, "sus"), l)
	check("with no hero in reach the class is lethal only if the floor reaches HP: chip at 100", field(l, "cls") == "chip", l)
end

finish()
