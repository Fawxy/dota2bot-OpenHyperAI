dofile(HARNESS_DIR .. "/lane_world.lua")
-- The primed harass cycle's shadow (harass_offer.ts): the clearance, the spot and the chase, as pure functions.
LaneFresh({ Enable = true }, { skill = 1 })
local H = require("bots/FunLib/humaniser/harass_offer")

do -- the clearance: fighting creeps beyond 550, idle beyond 500
	check("clear: a fighting creep at 600 draws nothing", H.Clear({ x = 0, y = 0 }, { { x = 600, y = 0, fight = true } }))
	check("clear: a fighting creep at 500 is drawn", not H.Clear({ x = 0, y = 0 }, { { x = 500, y = 0, fight = true } }))
	check("clear: an idle creep at 450 is drawn", not H.Clear({ x = 0, y = 0 }, { { x = 450, y = 0, fight = false } }))
	local f580 = { { x = 580, y = 0, fight = true } }
	check("clear: a fighting creep at 580 passes the bar, not the bar and the read's margin", H.Clear({ x = 0, y = 0 }, f580) and not H.Clear({ x = 0, y = 0 }, f580, 50))
	local i530 = { { x = 530, y = 0, fight = false } }
	check("clear: an idle creep at 530 passes the bar, not the bar and the read's margin", H.Clear({ x = 0, y = 0 }, i530) and not H.Clear({ x = 0, y = 0 }, i530, 50))
	local n = H.Nearest({ x = 0, y = 0 }, { { x = 400, y = 0, fight = true }, { x = 0, y = 700, fight = false } })
	check("nearest: fighting and idle apart", n.fight == 400 and n.idle == 700, n.fight .. " " .. n.idle)
end

local function spotIn(o)
	local s = { hero = { x = 0, y = 0 }, enemy = { x = 800, y = 0 }, reach = 600, theirReach = 250, creeps = {}, own = { { x = -200, y = 0 } }, towers = {} }
	for k, v in pairs(o or {}) do s[k] = v end
	return s
end

do -- the spot
	local s = H.PickSpot(spotIn())
	check("spot: the hero's own place when it passes", s ~= nil and s.step == 0, s and s.step)
	local far = H.PickSpot(spotIn({ enemy = { x = 1150, y = 0 } }))
	check("spot: a step towards an enemy beyond reach plus the walk-in", far ~= nil and far.step == 300 and far.x > 250, far and far.step)
	local edge = H.PickSpot(spotIn({ enemy = { x = 880, y = 0 }, own = { { x = 0, y = 0 } } }))
	check("spot: the enemy within reach plus the walk-in, not less the read's margin, takes a step", edge ~= nil and edge.step > 0, edge and edge.step)
	local none = H.PickSpot(spotIn({ enemy = { x = 2000, y = 0 } }))
	check("spot: none when the enemy is beyond reach, walk-in and step", none == nil)
	local creep = H.PickSpot(spotIn({ creeps = { { x = -400, y = 0, fight = true } } }))
	check("spot: away from their fighting creep", creep ~= nil and creep.step > 0 and (creep.x + 400) ^ 2 + creep.y ^ 2 > 550 ^ 2, creep and creep.step)
	local close = H.PickSpot(spotIn({ enemy = { x = 300, y = 0 } }))
	check("spot: outside their reach plus the margin", close ~= nil and (close.x - 300) ^ 2 + close.y ^ 2 >= 350 ^ 2, close and close.step)
	local lone = H.PickSpot(spotIn({ own = { { x = -2000, y = 0 } } }))
	check("spot: none away from our creeps", lone == nil)
	local tower = H.PickSpot(spotIn({ towers = { { x = 0, y = 0, reach = 750 } } }))
	check("spot: none inside a tower's reach and margin", tower == nil)
	local walled = H.PickSpot(spotIn({ enemy = { x = 700, y = 0 }, passable = function(p) return p.x < -50 end }))
	check("spot: the nearest walkable one when the hero's own place is not", walled ~= nil and walled.step == 100 and walled.x < -50, walled and walled.step)
	local trees = H.PickSpot(spotIn({ passable = function() return false end }))
	check("spot: none when no candidate is walkable", trees == nil)
end

do -- the meet: their last-hit place and the late start
	local p = H.LastHitPlace({ x = 0, y = 0 }, { x = 500, y = 0 }, 200)
	check("meet: their place at their reach from our creep on the line to them", math.abs(p.x - 200) < 1e-6 and p.y == 0, p.x)
	local q = H.LastHitPlace({ x = 0, y = 0 }, { x = 150, y = 0 }, 200)
	check("meet: their own place when already within reach", q.x == 150)
	local t = H.MeetTimes(2.0, 0.4, 0.5, 0.3)
	check("meet: the prime so the first swing lands the lead before their hit", t ~= nil and math.abs(t.prime - 1.3) < 1e-6, t and t.prime)
	check("meet: the start the walk to the spot before the prime", t ~= nil and math.abs(t.start - 0.8) < 1e-6, t and t.start)
	check("meet: none when the start has passed", H.MeetTimes(0.5, 0.4, 0.5, 0) == nil)
	local l = H.MeetTimes(0.5, 0.4, 0.5, 0, 0.5)
	check("meet: a start passed by under the lateness goes now", l ~= nil and l.start == 0 and l.prime == 0.5, l and l.start)
	check("meet: none when passed by more", H.MeetTimes(0.2, 0.4, 0.5, 0, 0.5) == nil)
end

do -- the chase
	local h = H.Chase({ x = 0, y = 0 }, { x = 1000, y = 0 }, 600, 300)
	check("chase: a full step towards the enemy", math.abs(h.x - 300) < 1e-6, h.x)
	local s = H.Chase({ x = 300, y = 0 }, { x = 1000, y = 0 }, 600, 300)
	check("chase: stops at reach", math.abs(s.x - 400) < 1e-6, s.x)
	local i = H.Chase({ x = 500, y = 0 }, { x = 1000, y = 0 }, 600, 300)
	check("chase: within reach stays put", i.x == 500)
end
finish()
