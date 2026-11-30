dofile(HARNESS_DIR .. "/lane_world.lua")
-- CampClear.CanClear (camp_clear.ts): whether a core keeps 40% of its HP clearing a camp from full, the stack job's pos5
-- double gate. Moved from the deleted core camp trip with its answers unchanged.
local LARGE = Vector(1500, -6500)

local function world()
	local H = LaneFresh({ Enable = true }, { skill = 0.9, telemetry = { Enable = false } })
	T = 300
	CURRENT_TEAM = 2
	SPAWNERS = { { team = 2, type = "large", location = Vector(LARGE.x, LARGE.y, 0), min = Vector(LARGE.x - 150, LARGE.y - 150, 0),
		max = Vector(LARGE.x + 150, LARGE.y + 150, 0), speed = 0 } }
	require("bots/FunLib/humaniser/camps").ResetCache()
	local CC = require("bots/FunLib/humaniser/camp_clear")
	CC.ResetCache()
	-- 40 damage a second, 600 HP, no regen.
	local core = MakeUnit({ pid = 1, team = 2, loc = Vector(0, -5000) })
	core.dmg, core.spa, core.maxhp, core.hp, core.regen = 60, 1.5, 600, 600, 0
	return CC, core
end

local function neutral(dx)
	local n = MakeNeutral({ x = LARGE.x + dx, y = LARGE.y, hp = 1200, maxhp = 1200 })
	n.dmg = 5
	return n
end

-- A camp never seen is priced by its type's table: a large camp's 0.35 at level 6 grows 1/0.8 a level below it, so a level 3
-- core (0.68) would not keep 40%, a level 4 one (0.55) would, and not with one stack more (x 1.8).
do
	local CC, core = world()
	core.level = 3
	check("table: a level 3 core cannot clear an unseen large camp", CC.CanClear(core, 1, 0) == false)
	core.level = 4
	check("table: a level 4 core can, from full HP", CC.CanClear(core, 1, 0) == true)
	check("table: not with one stack on it", CC.CanClear(core, 1, 1) == false)
end

-- A live camp is priced by the model: each 1,200-HP neutral takes 30.6 s (30 of hits and a 0.6 s switch) at 5 damage a
-- second, one at a time. One costs 153 of 600 HP; two cost 153 + 306.
do
	local CC, core = world()
	core.level = 3
	neutral(0)
	check("live: one neutral the level 3 core clears though its table refuses the camp", CC.CanClear(core, 1, 0) == true)
	neutral(50)
	check("live: two cost 0.77 of its HP: refused", CC.CanClear(core, 1, 0) == false)
end

-- Fewer neutrals than the camp's untouched make-up, all at full HP, is a half-seen camp: priced as last seen, not as the one
-- in sight. Seen whole in fog, it is the last sighting scaled by the stacks.
do
	local CC, core = world()
	neutral(0)
	local far = neutral(50)
	CC.CanClear(core, 1, 0)
	far.loc = Vector(99999, 99999)
	check("half seen: one of the two in sight is priced as both", CC.CanClear(core, 1, 0) == false)
	CC.ResetCache()
	check("control: with no sighting of the second, the one in sight is the camp", CC.CanClear(core, 1, 0) == true)
end

-- A camp seen once and now in fog is its last sighting times 1 + 0.8 a stack: one neutral (0.255 of HP) clears with no
-- stack (where the level 3 table refuses) and not with two (0.66).
do
	local CC, core = world()
	core.level = 3
	local n = neutral(0)
	CC.CanClear(core, 1, 0)
	n.loc = Vector(99999, 99999)
	check("seen in fog: priced as last seen, not by the table", CC.CanClear(core, 1, 0) == true)
	check("seen in fog: two stacks on it refuse", CC.CanClear(core, 1, 2) == false)
end

-- Plan is the one model: seconds as well as HP, from the live neutral, from the last sighting scaled by the stacks, and from the table.
do
	local CC, core = world()
	local spawner = require("bots/FunLib/humaniser/camps").Spawners()[1]
	core.level = 3
	local n = neutral(0)
	local p = CC.Plan(core, spawner, 0)
	check("plan live: one 1,200 HP neutral at 40 damage a second takes 30 s and a 0.6 s switch, and 153 of 600 HP", math.abs(p.secs - 30.6) < 1e-6 and math.abs(p.hp - 0.255) < 1e-6, p.secs .. " " .. p.hp)
	n.loc = Vector(99999, 99999)
	local q = CC.Plan(core, spawner, 2)
	check("plan in fog: seconds and HP both scale by 1 + 0.8 a stack", math.abs(q.secs - 30.6 * 2.6) < 1e-6 and math.abs(q.hp - 0.255 * 2.6) < 1e-6, q.secs .. " " .. q.hp)
	local CC2, core2 = world()
	core2.level = 6
	local t = CC2.Plan(core2, require("bots/FunLib/humaniser/camps").Spawners()[1], 1)
	check("plan from the table: a large camp's 14 s and 0.35 of HP at level 6, times 1.8 for a stack", math.abs(t.secs - 25.2) < 1e-6 and math.abs(t.hp - 0.35 * 1.8) < 1e-6, t.secs .. " " .. t.hp)
end

-- The shadow's PlanRead stores nothing: a camp it priced in sight and then in fog is priced by the table, as in a world where it never ran.
do
	local CC, core = world()
	local spawner = require("bots/FunLib/humaniser/camps").Spawners()[1]
	core.level = 3
	local n = neutral(0)
	CC.PlanRead(core, spawner, 3, 0)
	n.loc = Vector(99999, 99999)
	check("planread: the sighting is not stored, the level 3 core's table refuses the large camp (as with no shadow)", CC.CanClear(core, 1, 0) == false)
	local CCs, coreS = world()
	coreS.level = 3
	local m = neutral(0)
	CCs.Plan(coreS, spawner, 0)
	m.loc = Vector(99999, 99999)
	check("control: Plan does store it, and the same fog read clears", CCs.CanClear(coreS, 1, 0) == true)
end

-- A stored sighting is priced as the record's count of that make-up through the model itself: seen three, recorded six, in fog, it is what
-- six live neutrals of the same make-up cost (the model's cost is not linear in the count, so no ratio stands in for it).
do
	local spawner
	local function six()
		local CC, core = world()
		spawner = require("bots/FunLib/humaniser/camps").Spawners()[1]
		core.level = 3
		for i = 0, 5 do neutral(i * 50) end
		return CC.PlanRead(core, spawner, 6, 1)
	end
	local live6 = six()
	local CC, core = world()
	core.level = 3
	local ns = { neutral(0), neutral(50), neutral(100) }
	CC.Plan(core, spawner, 0)
	for _, u in ipairs(ns) do u.loc = Vector(99999, 99999) end
	local p = CC.PlanRead(core, spawner, 6, 1)
	check("planread in fog: a stored sighting of three recorded as six is six neutrals' price", p.path == "seen" and p.count == 6 and math.abs(p.secs - live6.secs) < 1e-6 and math.abs(p.hp - live6.hp) < 1e-6, p.path .. " " .. p.secs .. " " .. live6.secs)
end

-- A part of the camp in sight is not a smaller camp (smoke 2: one neutral of seven in sight priced the camp at 6 s and 8% of HP, while all in sight read 55 s
-- and 263%): with the record at seven and one neutral in sight at full HP, the shadow's path prices seven of it, not one.
do
	local CC, core = world()
	local spawner = require("bots/FunLib/humaniser/camps").Spawners()[1]
	core.level = 3
	neutral(0)
	local part = CC.PlanRead(core, spawner, 7, 1)
	local CC1, core1 = world()
	core1.level = 3
	neutral(0)
	local one = CC1.PlanRead(core1, spawner, 1, 1)
	local CC7, core7 = world()
	core7.level = 3
	for i = 0, 6 do neutral(i * 50) end
	local all = CC7.PlanRead(core7, spawner, 7, 1)
	check("planread part: one of seven in sight is priced as seven of it", part.path == "live+" and part.count == 7 and math.abs(part.hp - all.hp) < 1e-6 and math.abs(part.secs - all.secs) < 1e-6, part.path .. " " .. part.hp .. " " .. all.hp)
	check("planread part: the control, a record of one in sight is the one neutral's price and a seven is far more", one.path == "live" and part.hp > 10 * one.hp, one.hp .. " " .. part.hp)
end

finish()
