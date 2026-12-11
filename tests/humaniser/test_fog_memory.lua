dofile(HARNESS_DIR .. "/lane_world.lua")
-- Anti-dummy sprint 1, ticket 3: the fog memory read (fog_memory.ts; perception only), its snapshot fields, threat.ts's sight
-- frame that it wraps, and OHA retreat's hand-off line (retreat_fall.ts, ev=retreat_fall).

local function world(o)
	o = o or {}
	local H = LaneFresh({ Enable = true }, { skill = 0.9, telemetry = { Enable = o.telemetry ~= false } })
	T = o.t or 800
	CURRENT_TEAM, OBSERVER = 2, 1
	local Threat = require("bots/FunLib/humaniser/threat")
	local Fog = require("bots/FunLib/humaniser/fog_memory")
	Threat.ResetCache()
	Fog.ResetCache()
	local bot = MakeUnit({ pid = 1, team = 2, loc = Vector(0, 0), level = 5 })
	bot.maxhp, bot.hp = 800, 400
	return H, Fog, Threat, bot
end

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
	for _, l in ipairs(all) do if l:find("ev=" .. ev .. " ", 1, true) then r[#r + 1] = l end end
	return r
end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

local function byPid(list)
	local r = {}
	for _, e in ipairs(list) do r[e.pid] = e end
	return r
end

-- One in sight, one out of sight with a sighting, one never seen, one dead with a sighting.
do
	local _, Fog, _, bot = world()
	local seen = MakeUnit({ pid = 10, team = 3, loc = Vector(600, 0) })
	seen.speed = 310
	local hid = MakeUnit({ pid = 11, team = 3, loc = Vector(5000, 5000) })
	hid.hiddenFrom = { [OBSERVER] = true }
	LAST_SEEN[11] = { location = Vector(900, 0), time_since_seen = 2.5 }
	local never = MakeUnit({ pid = 12, team = 3 })
	never.hiddenFrom = { [OBSERVER] = true }
	local dead = MakeUnit({ pid = 13, team = 3, alive = false })
	dead.hiddenFrom = { [OBSERVER] = true }
	LAST_SEEN[13] = { location = Vector(-300, 0), time_since_seen = 20 }
	local threatSpeedBefore = require("bots/FunLib/humaniser/threat").SeenSpeed(10)
	local e = byPid(Fog.Enemies(2))
	check("threat's last speed is not written by the fog read", require("bots/FunLib/humaniser/threat").SeenSpeed(10) == threatSpeedBefore and threatSpeedBefore == nil)
	check("in sight: tss 0, its place, its speed, its handle", e[10] and e[10].seen and e[10].tss == 0 and e[10].at.x == 600 and e[10].speed == 310 and e[10].unit == seen and e[10].alive)
	check("out of sight: the sighting's place and age, no handle", e[11] and not e[11].seen and e[11].at.x == 900 and e[11].tss == 2.5 and e[11].unit == nil and e[11].alive)
	check("out of sight: no speed before the read ever saw it", e[11] and e[11].speed == nil)
	check("never seen: left out", e[12] == nil)
	check("dead with a sighting: kept, alive false", e[13] and e[13].alive == false and not e[13].seen)
	-- The bot's own team is never listed.
	check("own heroes are not enemies", e[1] == nil)

	-- The snapshot's fields: the nearest in sight, then the alive ones out of sight within 3,000, nearest first.
	local s = Fog.SnapOf(bot)
	check("snap: vd is the nearest in sight", s.vd == 600, s.vd)
	check("snap: fog lists the alive unseen hero as pid:dist:tss", s.fog == "11:900:2.5", s.fog)

	-- The hero in sight walks into the fog: the next frame keeps the speed the read saw (stored).
	T = T + 1
	seen.hiddenFrom = { [OBSERVER] = true }
	LAST_SEEN[10] = { location = Vector(650, 0), time_since_seen = 0.4 }
	local after = byPid(Fog.Enemies(2))
	check("into fog: the stored speed is the last seen", after[10] and not after[10].seen and after[10].speed == 310, after[10] and after[10].speed)
	local s2 = Fog.SnapOf(bot)
	check("into fog: vd absent, fog lists both nearest first", s2.vd == nil and s2.fog == "10:650:0.4;11:900:2.5", s2.fog)
end

-- Rule 18: one scan a team and frame; each asker gets its own copy.
do
	local _, Fog, _, bot = world()
	MakeUnit({ pid = 10, team = 3, loc = Vector(600, 0) })
	local calls, teamFor = 0, GetTeamForPlayer
	GetTeamForPlayer = function(...) calls = calls + 1 return teamFor(...) end
	local a = Fog.Enemies(2)
	local c1 = calls
	a[1].tss = 99
	local b = Fog.Enemies(2)
	Fog.SnapOf(bot)
	check("frame: a second ask in the frame reads no player id", calls == c1, calls - c1)
	check("frame: one scan for three asks", Fog.Scans() == 1, Fog.Scans())
	check("copy: an asker's change does not reach the next asker", b[1].tss == 0)
	T = T + 0.1
	Fog.Enemies(2)
	check("frame: the next frame reads again", Fog.Scans() == 2)
	GetTeamForPlayer = teamFor
end

-- Threat's sightings come from the same sight frame: a read in the frame after the fog read reads no player id, and the
-- missing belief still sees the sighting.
do
	local _, Fog, Threat, bot = world({ t = 300 })
	FOGGED = function() return true end
	Threat.SETTINGS.DepthFactor = { { 1.01, 1 } }
	Threat.SETTINGS.DistFactor = { { math.huge, 1 } }
	local e = MakeUnit({ pid = 10, team = 3, loc = Vector(6000, 6000) })
	e.hiddenFrom = { [OBSERVER] = true }
	LAST_SEEN[10] = { location = Vector(-500, -7000), time_since_seen = 10 }
	Fog.Enemies(2)
	local calls, teamFor = 0, GetTeamForPlayer
	GetTeamForPlayer = function(...) calls = calls + 1 return teamFor(...) end
	local r = Threat.Read(bot, Vector(-2000, -5000), Vector(-1000, -6200), 4)
	GetTeamForPlayer = teamFor
	check("shared frame: threat's read reads no player id after the fog read", calls == 0, calls)
	check("shared frame: threat still counts the sighting", near(r.missing, 0.5) and r.mpids[1] == 10, r.missing)
	local copy = Threat.SightingOf(2, 10)
	copy.time_since_seen = 0
	check("SightingOf: a copy", Threat.SightingOf(2, 10).time_since_seen == 10)
	FOGGED = nil
end

-- OHA retreat's hand-off: one line when its desire first goes below zero, one when it comes back.
do
	local H, _, _, bot = world()
	local RF = H.RetreatFall
	RF.ResetCache()
	bot.mode, bot.desire = 1, 0.49
	local out = capture(function()
		RF.Note(bot, 0.3, false, 1, 1)
		T = T + 0.3
		RF.Note(bot, -0.4, true, 1, 0)
		T = T + 0.3
		RF.Note(bot, -0.9, true, 1, 0)
		T = T + 0.3
		RF.Note(bot, -0.1, false, 0, 0)
		T = T + 0.3
		RF.Note(bot, 0.2, false, 0, 0)
		T = T + 0.3
		RF.Note(bot, 0.25, false, 0, 0)
	end)
	local l = lines(out, "retreat_fall")
	check("fall: two lines, start then end", #l == 2 and field(l[1], "ph") == "start" and field(l[2], "ph") == "end", table.concat(out, "\n"))
	check("fall: start carries the value, the drop and that the drop alone took it below zero", tonumber(field(l[1], "d")) == -0.4 and field(l[1], "drop") == "1" and field(l[1], "push") == "1")
	check("fall: start carries OHA's own counts, HP and the active mode", field(l[1], "un") == "1" and field(l[1], "ne") == "0" and field(l[1], "hp") == "50" and field(l[1], "am") ~= nil)
	check("fall: end carries length, lowest, calls and the calls the drop alone took below zero", near(tonumber(field(l[2], "secs")), 0.9) and tonumber(field(l[2], "dmin")) == -0.9 and field(l[2], "calls") == "3" and field(l[2], "npush") == "1", l[2])
	-- A drop that leaves it below zero anyway is not a push.
	local out2 = capture(function()
		RF.Note(bot, -0.8, true, nil, nil)
		RF.Note(bot, 0, false, nil, nil)
	end)
	local l2 = lines(out2, "retreat_fall")
	check("fall: below zero without the drop too, push 0; a return of 0 ends it", #l2 == 2 and field(l2[1], "push") == "0" and field(l2[2], "ph") == "end")
	check("fall: OHA's counts absent when the formula returned before them", field(l2[1], "un") == nil)
	-- Not a number (OHA returns its own constants): ignored.
	local out3 = capture(function() RF.Note(bot, nil, false, nil, nil) end)
	check("fall: a missing value writes nothing", #lines(out3, "retreat_fall") == 0)
end

-- Telemetry off: nothing written.
do
	local H, _, _, bot = world({ telemetry = false })
	H.RetreatFall.ResetCache()
	local out = capture(function()
		H.RetreatFall.Note(bot, -0.5, true, 1, 0)
		H.RetreatFall.Note(bot, 0.5, false, 1, 0)
	end)
	check("fall: telemetry off writes nothing", #lines(out, "retreat_fall") == 0, table.concat(out, "\n"))
end

do -- an unseen enemy's run: none at or below 0 s, its speed over the seconds, stopped at RunFor
	local FM = require("bots/FunLib/humaniser/fog_memory")
	local cap = FM.SETTINGS.RunFor
	check("run: none when seen or at a negative age", FM.Run(300, 0) == 0 and FM.Run(300, -1) == 0)
	check("run: speed times seconds, capped", FM.Run(300, 2) == 600 and FM.Run(300, cap + 10) == 300 * cap)
end
finish()
