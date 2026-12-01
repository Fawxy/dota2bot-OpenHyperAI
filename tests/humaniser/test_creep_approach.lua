dofile(HARNESS_DIR .. "/lane_world.lua")
-- The core's approach to its next last hit as a shadow (creep_approach.ts, slice oha-creep-approach-shadow): the rule as pure functions, then the
-- shadow's lines in a lane world whose engine laneTargets is a stub (w.targets). The stub map's bot lane runs along y = -5000.
local REAL_ENGINE = dofile(BOTS_ROOT .. "/bots/FunLib/engine/tasks.lua")
local Lane = require("bots/ts_libs/dota/index").Lane

local function capture(fn)
	local printed, old = {}, print
	print = function(s) table.insert(printed, tostring(s)) end
	local ok, err = pcall(fn)
	print = old
	if not ok then error(err, 0) end
	return printed
end
local function lines(all) local r = {} for _, l in ipairs(all) do if l:find("kind=approach", 1, true) then table.insert(r, l) end end return r end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
local CA = require("bots/FunLib/humaniser/creep_approach")

-- A creep failing the on-time check: due in 1 s, 2 s of walk, walking at the hero at 400 u/s (the hero's 300): the gap closes at 1.33 s a second, so
-- the walk-in is on time once 1 - t >= 2 - 2.33 t, from 0.75 s, and the first step of 0.1 s that passes is 0.8.
local function cand(o)
	local c = { cid = 7, need = 2, due = 1, dies = 5, closing = 400, claimed = false, own = false }
	for k, v in pairs(o or {}) do c[k] = v end
	return c
end
local function safe() return false end
local LEAD = 3

do -- the rule: one case per answer
	local v = CA.Decide({ cand() }, 300, LEAD, safe)
	check("go: due inside the horizon, the walk-in fails now, the creep's closing makes it fit", v.go and v.why == "off" and v.c.cid == 7 and math.abs(v.hold - 0.8) < 1e-6, tostring(v.hold) .. " " .. v.why)
	check("go: the creep counts", v.n == 1)
	v = CA.Decide({ cand({ need = 0 }) }, 300, LEAD, safe)
	check("in reach: the creep row's own, no approach", not v.go and v.why == "none" and v.c == nil and v.n == 0, v.why)
	v = CA.Decide({ cand({ need = 1, due = 3 }) }, 300, LEAD, safe)
	check("a walk-in that is on time now is the row's own, no approach", v.why == "none", v.why)
	v = CA.Decide({ cand({ due = 6, need = 8 }) }, 300, LEAD, safe)
	check("due beyond the horizon: none", v.why == "none" and v.n == 0, v.why)
	v = CA.Decide({ cand({ closing = 0, need = 6 }) }, 300, LEAD, safe)
	check("far: no second inside the horizon passes", not v.go and v.why == "far" and v.hold == nil and v.c.cid == 7, v.why)
	v = CA.Decide({ cand({ dies = 0.5 }) }, 300, LEAD, safe)
	check("far: the creep dies before the walk fits", v.why == "far", v.why)
	v = CA.Decide({ cand({ closing = -300 }) }, 300, LEAD, safe)
	check("far: a creep walking away never fits", v.why == "far", v.why)
end

do -- claims
	local v = CA.Decide({ cand({ claimed = true }) }, 300, LEAD, safe)
	check("claimed: a teammate holds it", not v.go and v.why == "claimed" and v.c.cid == 7, v.why)
	v = CA.Decide({ cand({ claimed = true, due = 1 }), cand({ cid = 8, due = 2, need = 3 }) }, 300, LEAD, safe)
	check("claimed: the soonest creep a teammate has is dropped for the next one", v.go and v.c.cid == 8 and v.n == 2, v.why .. tostring(v.c and v.c.cid))
	v = CA.Decide({ cand({ own = true }) }, 300, LEAD, safe)
	check("own: the hero's own claim means the row is on it", v.why == "none", v.why)
	v = CA.Decide({ cand({ cid = 9, due = 3, need = 4 }), cand({ cid = 8, due = 2, need = 3 }) }, 300, LEAD, safe)
	check("the soonest due is the one", v.c.cid == 8, v.c.cid)
end

do -- danger is asked of a go only
	local asked = 0
	local v = CA.Decide({ cand() }, 300, LEAD, function() asked = asked + 1 return true end)
	check("danger: refused when the walk is dangerous", not v.go and v.why == "danger" and v.hold ~= nil and asked == 1, v.why)
	asked = 0
	CA.Decide({ cand({ closing = 0, need = 6 }) }, 300, LEAD, function() asked = asked + 1 return true end)
	CA.Decide({ cand({ claimed = true }) }, 300, LEAD, function() asked = asked + 1 return true end)
	CA.Decide({}, 300, LEAD, function() asked = asked + 1 return true end)
	check("danger: not asked of a far, claimed or absent creep", asked == 0, asked)
	check("DangerOf: a tower over the place", CA.DangerOf({ tower = true, reach = {} }))
	check("DangerOf: an enemy hero's range over the walk", CA.DangerOf({ tower = false, reach = { { exp = 0.4 } } }))
	check("DangerOf: a hero that reaches for no seconds is not danger", not CA.DangerOf({ tower = false, reach = { { exp = 0 } } }))
end

do -- who is read
	check("reads: the cores", CA.Reads(1) and CA.Reads(2) and CA.Reads(3))
	check("reads: no support, no unknown position", not CA.Reads(4) and not CA.Reads(5) and not CA.Reads(nil))
end

local function world()
	LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	CURRENT_TEAM = 2
	T = 100
	local w = { targets = {} }
	local F = package.loaded["bots/FunLib/humaniser/tasks"].ForOurs
	F.Verbs = function()
		return {
			attackReach = REAL_ENGINE.Verbs.attackReach,
			laneTargets = function(bot, opts) w.opts = opts return w.targets end,
		}
	end
	package.loaded["bots/FunLib/humaniser/lane_hits"].Reset()
	package.loaded["bots/FunLib/humaniser/claims"].ResetCache()
	w.CA = require("bots/FunLib/humaniser/creep_approach")
	w.CA.ResetCache()
	w.CA.SETTINGS.Every = 0.1
	w.core = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, -5000), hp = 700, maxhp = 700 })
	w.core.pos, w.core.lane = 1, Lane.Bot
	-- Their creep 900 along the lane, coming at the hero at 400 a second, due in 1 s with a walk of about 2.5.
	w.creep = MakeCreep({ team = 3, x = 900, y = -5000, hp = 80 })
	w.creep.GetExtrapolatedLocation = function() return Vector(500, -5000) end
	w.targets = { { creep = w.creep, kind = "lasthit", eta = 2.5, due = 1, walk = 2.5, dies = 5, ranged = false } }
	w.read = function(bot) T = T + 0.2 return lines(capture(function() w.CA.Shadow(bot or w.core) end)) end
	return w
end

do -- the shadow's line, and when it is written
	local w = world()
	local ch = w.read()
	local cid = require("bots/FunLib/humaniser/telemetry").CreepId(w.creep)
	check("shadow: the soonest failing creep is a go, labelled off and a shadow", #ch == 1 and field(ch[1], "go") == "1" and field(ch[1], "why") == "off" and field(ch[1], "src") == "shadow", table.concat(ch, " | "))
	check("shadow: the line names the creep by the id the creep lines use, its stand spot and the hold",
		tonumber(field(ch[1], "cid")) == cid and tonumber(field(ch[1], "appx")) > 0 and tonumber(field(ch[1], "appx")) < 900 and field(ch[1], "appgo") ~= nil and field(ch[1], "appdue") ~= nil, ch[1])
	check("shadow: laneTargets is asked with the shadow's own within, the horizon", w.opts.within == w.CA.SETTINGS.ApproachHorizon, tostring(w.opts.within))
	check("shadow: the danger parts are on a go line", field(ch[1], "dn") ~= nil, ch[1])
	check("shadow: the same answer is not written again", #w.read() == 0)
	w.core.target = w.creep
	check("shadow: nor when only the hero's attack target changes", #w.read() == 0)
	require("bots/FunLib/humaniser/claims").Take("creep:" .. cid, { pid = 2, rank = 1, k = "lh" })
	ch = w.read()
	check("shadow: a teammate's claim changes the answer to claimed", #ch == 1 and field(ch[1], "why") == "claimed" and field(ch[1], "go") == "0" and field(ch[1], "cid") == tostring(cid), table.concat(ch, " | "))
	w.targets = {}
	ch = w.read()
	check("shadow: no creep left writes the return to none once", #ch == 1 and field(ch[1], "why") == "none" and field(ch[1], "cid") == nil, table.concat(ch, " | "))
	check("shadow: and then nothing", #w.read() == 0)
end

do -- a creep no line is written for is given no id, and a flicker of the same creep is one line each way
	local w = world()
	local T2 = MakeCreep({ team = 3, x = 950, y = -5000, hp = 80 })
	w.targets[2] = { creep = T2, kind = "lasthit", eta = 3, due = 3, walk = 2.7, dies = 6, ranged = false }
	w.read()
	check("ids: the creep the line is about has one, the later creep has none", require("bots/FunLib/humaniser/telemetry").PeekCreepId(w.creep) ~= nil and require("bots/FunLib/humaniser/telemetry").PeekCreepId(T2) == nil)
	local c1 = w.targets[1]
	w.targets = {}
	w.read()
	w.targets = { c1 }
	check("ids: the same creep returning after none is written again, with its own id", #w.read() == 1)
end

do -- creeps the row has or does not need
	local w = world()
	w.core.loc = Vector(800, -5000)
	check("shadow: a creep in reach writes nothing (the row's own)", #w.read() == 0)
	w = world()
	w.targets[1].due = 6
	check("shadow: a creep due beyond the horizon writes nothing", #w.read() == 0)
	w = world()
	w.targets[1].kind = "deny"
	check("shadow: a deny target is not a last hit to walk to", #w.read() == 0)
end

do -- who is read, and a hero that dies closes its line
	local w = world()
	w.core.pos = 4
	check("shadow: a support gets no line", #w.read() == 0)
	w = world()
	w.core.pos = 3
	check("shadow: a position 3 core does", #w.read() == 1)
	w = world()
	w.read()
	w.core.alive = false
	local ch = w.read()
	check("shadow: a core that dies mid-approach closes it with a none line", #ch == 1 and field(ch[1], "why") == "none", table.concat(ch, " | "))
	w.core.alive = true
	check("shadow: and the same approach is written again after the return", #w.read() == 1)
	w = world()
	LANING = false
	check("shadow: a core out of the laning stage is not read", #w.read() == 0)
	LANING = nil
end

do -- the switches do not change it: the creep's kind is not asked, so a melee creep is read with CoreMeleeCreeps off or on
	local O = package.loaded["bots/FunLib/custom_loader"].Ours
	O.CoreMeleeCreeps = false
	local w = world()
	check("switches: a melee creep is read with CoreMeleeCreeps off", #w.read() == 1)
	O.CoreMeleeCreeps = true
	w = world()
	check("switches: and with it on", #w.read() == 1)
	O.CoreMeleeCreeps = false
end

finish()
