dofile(HARNESS_DIR .. "/lane_world.lua")
-- The leash read (leash.ts): clearance, the spot, the band and MinBand, as pure geometry.
LaneFresh({ Enable = true }, { skill = 1 })
local Leash = require("bots/FunLib/humaniser/leash")

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function foe(o)
	local f = { pid = 6, x = 0, y = 0, tss = 0, speed = 285, reach = 585, src = "attack" }
	for k, v in pairs(o or {}) do f[k] = v end
	return f
end

do -- the pos 2 warm-up (user_lobby_pfs_2, 0:29 to 0:33): Sniper at (-203, -16), Necrophos at (-512, -766), Death Pulse 475
	-- Necrophos's reach on Sniper: 475 + his hull 24 + a step of 285 * 0.3; Sniper's reach on him 598; Sniper's attack point 0.17.
	local necro = foe({ x = -512, y = -766, reach = 475 + 24 + 285 * 0.3, src = "necrolyte_death_pulse", spell = 499, step = 285 * 0.3 })
	local hero = { x = -203, y = -16 }
	local out = Leash.Spot({ hero = hero, target = necro, ourReach = 598, speed = 300, ap = 0.17, heroTarget = true, enemies = { necro } })
	check("warm-up: the band is narrower than what the enemy closes while we swing (its speed times our attack point)", out.bw ~= nil and out.mb ~= nil and out.bw < out.mb and math.abs(out.bw - 13) < 1 and math.abs(out.mb - 48.5) < 1, tostring(out.bw) .. " " .. tostring(out.mb))
	check("warm-up: the spell-only band is the same width and under MinBand", out.bws ~= nil and out.bws < out.mb and math.abs(out.bws - 13.5) < 1, tostring(out.bws))
	check("warm-up: Sniper is inside the Death Pulse's reach at 490, not at 811", Leash.InSpell({ x = necro.x + 490, y = necro.y }, { necro }) and not Leash.InSpell(hero, { necro }))
	check("warm-up: names the binding enemy and the spell", out.bind == 6 and out.bsrc == "necrolyte_death_pulse" and math.abs(out.brch - 584.5) < 1)
	-- Where the row stood him: about 490 from Necrophos along the line from where he was.
	local d = dist(hero, necro)
	local row = { x = necro.x + (hero.x - necro.x) * 490 / d, y = necro.y + (hero.y - necro.y) * 490 / d }
	local cl0 = Leash.ClearanceAt(row, { necro }).cl
	check("warm-up: the leash spot clears the enemy's reach by more than the row's", out.cl > cl0 and cl0 < -90, tostring(out.cl) .. " vs " .. tostring(cl0))
	check("warm-up: the spot stays inside our reach on the target", dist(out.spot, necro) <= 598 - Leash.SETTINGS.Depth + 1e-6)
end

do -- a band wide enough to swing in
	local e = foe({ x = 800, y = 0, reach = 300 })
	local out = Leash.Spot({ hero = { x = 0, y = 0 }, target = e, ourReach = 600, speed = 300, ap = 0.3, heroTarget = true, enemies = { e } })
	check("band: our reach less the enemy's is the width, positive", math.abs(out.bw - 300) < 1e-6 and out.bw > out.mb and out.cl > 0, tostring(out.bw))
	check("band: an attack-only enemy gives no spell band", out.bws == nil and not Leash.InSpell({ x = 500, y = 0 }, { e }))
	-- The farthest ring candidate from the enemy is on the far side of the target.
	check("band: every ring candidate is 525 from the target, so the shortest walk breaks the tie", math.abs(dist(out.spot, e) - 525) < 1e-6 and math.abs(out.spot.x - 275) < 1, tostring(out.spot.x))
end

do -- two enemies on opposite sides: nothing is clear, the least-negative spot comes back
	local target = { x = 0, y = 0 }
	local a = foe({ pid = 6, x = -400, y = 0, reach = 700 })
	local b = foe({ pid = 7, x = 400, y = 0, reach = 700 })
	local out = Leash.Spot({ hero = { x = 0, y = 300 }, target = target, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = { a, b } })
	check("squeezed: it still answers, with a negative clearance", out.spot ~= nil and out.cl < 0)
	-- Perpendicular to the line between them is the best of the ring: each is 400 away on x, so the best spot has x = 0.
	check("squeezed: the least-negative candidate", math.abs(out.spot.x) < 1 and math.abs(out.cl - (math.sqrt(400 ^ 2 + 525 ^ 2) - 700)) < 1, tostring(out.spot.x) .. " " .. tostring(out.cl))
	check("squeezed: a band is read for a hero target only", out.bw == nil)
end

do -- an unseen enemy's reach grows with the seconds unseen and stops at the cap
	local at0 = Leash.ReachOf(foe({ reach = 500, tss = 0, speed = 300 }))
	local at2 = Leash.ReachOf(foe({ reach = 500, tss = 2, speed = 300 }))
	local cap = require("bots/FunLib/humaniser/fog_memory").SETTINGS.RunFor
	local atCap = Leash.ReachOf(foe({ reach = 500, tss = cap, speed = 300 }))
	local past = Leash.ReachOf(foe({ reach = 500, tss = cap + 10, speed = 300 }))
	check("unseen: no growth when seen", at0 == 500)
	check("unseen: grows by speed times the seconds", math.abs(at2 - 1100) < 1e-6, at2)
	check("unseen: stops at the cap", atCap == past and math.abs(atCap - (500 + 300 * cap)) < 1e-6, past)
end

do -- the nearest clear spot beats a farther, clearer one
	local e = foe({ x = 2000, y = 0, reach = 300 })
	local near = Leash.Spot({ hero = { x = 600, y = 0 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = { e } })
	check("nearest: with every candidate clear the shortest walk wins, not the far side with the most clearance", near.cl >= 0 and math.abs(near.spot.x - 525) < 1 and near.walk < 0.3, tostring(near.spot.x) .. " " .. tostring(near.walk))
	-- Hero at 600, a creep due in 0.1 s (30 units of walk): the nearest candidate is 75 away, so none is reachable in time.
	local late = Leash.Spot({ hero = { x = 600, y = 0 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = { e }, due = 0.1 })
	check("due: a candidate the hero cannot walk to before the creep is due is dropped; none left, the hero's own place", late.spot.x == 600 and late.spot.y == 0 and late.walk == 0, tostring(late.spot.x))
	local ontime = Leash.Spot({ hero = { x = 600, y = 0 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = { e }, due = 0.5 })
	check("due: reachable in time, the nearest clear spot", math.abs(ontime.spot.x - 525) < 1)
	-- A covered nearest spot loses to a clear one farther away.
	local c = foe({ x = 700, y = 0, reach = 400 })
	local mixed = Leash.Spot({ hero = { x = 400, y = 0 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = { c } })
	check("nearest: a clear spot is taken over a nearer covered one", mixed.cl >= 0 and mixed.spot.x < 0 + 301, tostring(mixed.spot.x) .. " " .. tostring(mixed.cl))
end

do -- two equal spots are split by the tower the hero stays nearer
	local free = { hero = { x = 0, y = 0 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = {} }
	free.home = { x = -1000, y = 0 }
	local west = Leash.Spot(free)
	free.home = { x = 1000, y = 0 }
	local east = Leash.Spot(free)
	free.home = { x = 0, y = 1000 }
	local north = Leash.Spot(free)
	check("home: with every ring-325 spot equally near, the one nearer our tower", west.spot.x < -300 and east.spot.x > 300 and north.spot.y > 300, west.spot.x .. " " .. east.spot.x .. " " .. north.spot.y)
end

do -- the candidate checks and ties
	local e = foe({ x = 2000, y = 0, reach = 100 })
	local blocked = Leash.Spot({ hero = { x = 0, y = 0 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = { e }, ok = function(p) return p.x < 0 end })
	check("checks: only a candidate the place checks pass is chosen", blocked.spot.x < 0)
	local none = Leash.Spot({ hero = { x = 7, y = 9 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = {}, ok = function() return false end })
	check("checks: when none passes the hero's own place comes back", none.spot.x == 7 and none.spot.y == 9)
	local free = Leash.Spot({ hero = { x = 400, y = 0 }, target = { x = 0, y = 0 }, ourReach = 600, speed = 300, ap = 0.3, heroTarget = false, enemies = {} })
	check("ties: with no enemy the shortest walk wins", dist(free.spot, { x = 400, y = 0 }) < 200 and free.bind == nil and free.cl == math.huge)
end
finish()
