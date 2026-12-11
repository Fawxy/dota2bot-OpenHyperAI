dofile(HARNESS_DIR .. "/lane_world.lua")
-- The leash shadow's lines (leash_shadow.ts): ev=leash for a melee hero in Valve's laning with no task of ours, and the Telemetry.Leash switch.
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
local function leashLines(all) local r = {} for _, l in ipairs(all) do if l:find("ev=leash", 1, true) then table.insert(r, l) end end return r end
local function errors(all) local r = {} for _, l in ipairs(all) do if l:find("lua_error", 1, true) then table.insert(r, l) end end return r end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end
local function num(line, k) return tonumber(field(line, k)) end

local function world(telemetry)
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = telemetry or { Enable = true } })
	CURRENT_TEAM, OBSERVER = 2, 1
	T = 100
	require("bots/FunLib/humaniser/threat").ResetCache()
	require("bots/FunLib/humaniser/fog_memory").ResetCache()
	local w = { targets = {} }
	local F = package.loaded["bots/FunLib/humaniser/tasks"].ForOurs
	F.Verbs = function()
		return { attackReach = REAL_ENGINE.Verbs.attackReach, laneTargets = function() return w.targets end }
	end
	w.LS = require("bots/FunLib/humaniser/leash_shadow")
	w.LS.ResetCache()
	return w
end

local function hero(pid, range)
	local h = MakeUnit({ pid = pid, team = 2, bot = true, loc = Vector(0, -5000), hp = 600, maxhp = 600, mode = dota.BotMode.Laning })
	h.range, h.pos = range or 150, 1
	return h
end

do -- a melee hero standing 400 from a creep, with an enemy hero 700 from it: the line carries both spots and the enemy
	local w = world()
	local h = hero(1)
	local foe = MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(700, -5000) })
	foe.range, foe.speed = 450, 300
	local c = MakeCreep({ team = 3, x = 400, y = -5000, hp = 80 })
	w.targets = { { creep = c, kind = "lasthit", eta = 0, due = 2, walk = 0, dies = 3, ranged = false } }
	local out = capture(function() w.LS.Stand(h) end)
	local l = leashLines(out)
	check("stand: one line, no error", #l == 1 and #errors(out) == 0, table.concat(out, "\n"))
	check("stand: names the use, the creep's due time and the binding enemy", field(l[1], "use") == "stand" and num(l[1], "due") == 2 and num(l[1], "bind") == 6 and field(l[1], "bsrc") == "attack", l[1])
	-- The enemy reaches 450 + 24 + 24 + a step of 300 * 0.3 = 588 on the hero; the hero stands 700 from it (clear by 112). The creep is
	-- between them and within the enemy's reach of the ring the leash keeps inside our reach, so every leash spot is covered.
	check("stand: the hero's place is clear, the leash spot is covered", num(l[1], "cl0") == 112 and num(l[1], "cl1") < 0 and num(l[1], "cov") == 1, l[1])
	out = capture(function() w.LS.Stand(h) end)
	check("stand: once a second a hero", #leashLines(out) == 0)
	T = 101
	out = capture(function() w.LS.Stand(h) end)
	check("stand: again the next second", #leashLines(out) == 1)
end

do -- an enemy out of sight counts from the fog read: its last place and seconds unseen, at its own range and speed
	local w = world()
	local h = hero(1)
	local hid = MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(500, -5000) })
	hid.range, hid.hull, hid.speed = 150, 24, 300
	local c = MakeCreep({ team = 3, x = 400, y = -5000, hp = 80 })
	w.targets = { { creep = c, kind = "lasthit", eta = 0, due = 2, walk = 0, dies = 3, ranged = false } }
	capture(function() w.LS.Stand(h) end) -- in sight: the fog read keeps its range, hull and speed
	hid.hiddenFrom = { [OBSERVER] = true }
	LAST_SEEN[7] = { location = Vector(500, -5000), time_since_seen = 2 }
	T = 101
	local out = capture(function() w.LS.Stand(h) end)
	local l = leashLines(out)
	check("unseen: counted in nun, not nen", #l == 1 and num(l[1], "nun") == 1 and num(l[1], "nen") == 0 and num(l[1], "bind") == 7, l[1])
	check("unseen: a melee hero binds at its own range and hulls plus two seconds of its speed, not at the 600 fallback", num(l[1], "brch") == 150 + 24 + 24 + 300 * 2 and field(l[1], "bsrc") == "attack", l[1])
end

do -- not for a ranged hero, a hero with a task or one not in Valve's laning
	local w = world()
	local ranged = hero(1, 600)
	local melee = hero(2)
	local busy = hero(3)
	busy.mode = dota.BotMode.Farm
	local c = MakeCreep({ team = 3, x = 300, y = -5000, hp = 80 })
	w.targets = { { creep = c, kind = "lasthit", eta = 0, due = 2, walk = 0, dies = 3, ranged = false } }
	local out = capture(function() w.LS.Stand(ranged) w.LS.Stand(busy) end)
	check("stand: a ranged hero and a hero in another mode write nothing", #leashLines(out) == 0, table.concat(out, "\n"))
	out = capture(function() w.LS.Stand(melee) end)
	check("stand: a melee hero in laning does", #leashLines(out) == 1)
end

do -- sbk: the step-back fires for an enemy inside its reach without the step, or one itself coming at us for CloseFor seconds, not for the step's padding, a short step-in, our own walk or a lure
	local function setup()
		local w = world()
		local h = hero(1, 600)
		local foe = MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(586, -5000) })
		foe.range, foe.speed = 450, 300
		local function swing()
			local out = capture(function()
				w.LS.Line({ use = "swing", ph = "act", bot = h, tgt = "hero:6", target = { x = foe.loc.x, y = -5000 }, ourReach = 648, heroTarget = true })
			end)
			return leashLines(out)[1]
		end
		-- The enemy walks 5 units a tenth of a second at the hero from 586 (its reach with the step is 588, without it 498).
		local function walk(from, to, check)
			local l
			for i = from, to do
				T = 300 + i / 10
				foe.loc = Vector(586 - 5 * i, -5000)
				w.LS.Check(h)
			end
			return swing()
		end
		return w, h, foe, swing, walk
	end
	local w, h, foe, swing, walk = setup()
	T = 300 w.LS.Check(h)
	T = 300.1 w.LS.Check(h)
	local l = swing()
	check("sbk: inside the reach only by the step and standing still, no step-back", num(l, "cl0") < 0 and num(l, "ecl") == 0 and num(l, "sbk") == 0 and num(l, "ein") == 0 and num(l, "ebd") == 1, l)
	w, h, foe, swing, walk = setup()
	l = walk(0, 2)
	check("sbk: a short step-in (0.2 s) is not coming yet", num(l, "ecl") > 0 and num(l, "cdur") < 0.4 and num(l, "sbk") == 0, l)
	l = walk(3, 5)
	check("sbk: a sustained walk-in (0.5 s) is a step-back, the enemy still outside its reach without the step", num(l, "cdur") >= 0.4 and num(l, "ein") == 0 and num(l, "sbk") == 1 and num(l, "lure") == 0, l)
	w, h, foe, swing, walk = setup()
	for _, i in ipairs({ 0, 6 }) do T = 300 + i / 10 foe.loc = Vector(586 - 5 * i, -5000) w.LS.Check(h) end
	l = swing()
	check("sbk: two samples 0.6 s apart are one movement, not a run held CloseFor", num(l, "ecl") > 0 and num(l, "cdur") < 0.4 and num(l, "sbk") == 0, l)
	w, h, foe, swing, walk = setup()
	h.loc = Vector(0, -5000)
	for i = 0, 6 do T = 300 + i / 10 h.loc = Vector(i * 3, -5000) foe.loc = Vector(586, -5000) w.LS.Check(h) end
	l = swing()
	check("sbk: our own walk at a standing enemy is not coming, however long", num(l, "ecl") == 0 and num(l, "cdur") == 0 and num(l, "sbk") == 0, l)
	w, h, foe, swing, walk = setup()
	for i = 0, 6 do T = 300 + i / 10 h.loc = Vector(-i * 3, -5000) foe.loc = Vector(586 + i * 3, -5000) w.LS.Check(h) end
	l = swing()
	check("sbk: both walking apart is not coming", num(l, "ecl") < 0 and num(l, "sbk") == 0, l)
	-- A lure: our lane creep under half HP within the enemy's reach of it plus 300.
	w, h, foe, swing, walk = setup()
	MakeCreep({ team = 2, x = 700, y = -5000, hp = 100, maxhp = 300 })
	l = walk(0, 5)
	check("sbk: a sustained walk-in at a hurt creep of ours is a lure, no step-back", num(l, "cdur") >= 0.4 and num(l, "lure") == 1 and num(l, "ein") == 0 and num(l, "sbk") == 0, l)
	l = walk(6, 20)
	check("sbk: inside its reach without the step counts even with the lure", num(l, "ein") == 1 and num(l, "lure") == 1 and num(l, "sbk") == 1, l)
end

do -- the switch
	local w = world({ Enable = true, Leash = false })
	local c = MakeCreep({ team = 3, x = 300, y = -5000, hp = 80 })
	w.targets = { { creep = c, kind = "lasthit", eta = 0, due = 2, walk = 0, dies = 3, ranged = false } }
	local out = capture(function() w.LS.Stand(hero(1)) end)
	check("switch: Telemetry.Leash off writes nothing", #leashLines(out) == 0)
end
finish()
