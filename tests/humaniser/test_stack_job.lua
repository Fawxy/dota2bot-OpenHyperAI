dofile(HARNESS_DIR .. "/lane_world.lua")
-- The stack row (stack_job.ts ROW, Ours.SupportPull) with the humaniser off: geometry and timing per camp on the 7.41 spawner
-- origins, then the verb's run, its outcome line and the row's decisions.
local dota = require("bots/ts_libs/dota/index")
local FARM, LANING = dota.BotMode.Farm, dota.BotMode.Laning
local RAD, DIRE = dota.Team.Radiant, dota.Team.Dire
local BUNDLE = "bots/FunLib/engine/tasks"

-- 7.41 spawner origins (test_lane_camps.lua's MAP_SPAWNERS, from maps/dota.vpk) with the four camps 7.42 moved at their live positions; boxes are 300 wide here.
local MAP = {
	{ "evil_1", DIRE, "large", -4824, 3915 }, { "evil_11", DIRE, "small", -4229, 8140 }, { "evil_12", DIRE, "medium", 2016, 7896 },
	{ "evil_13", DIRE, "small", 8430, 1263 }, { "evil_14", DIRE, "medium", 336, 7696 }, { "evil_15", DIRE, "medium", -2596, 3850 },
	{ "evil_2", DIRE, "small", -3911, 4829 }, { "evil_20", DIRE, "medium", -6408, 7816 }, { "evil_4", DIRE, "medium", 1224, 4176 },
	{ "evil_5", DIRE, "large", 1064, 2580 }, { "evil_6", DIRE, "medium", -852, 4940 }, { "evil_7", DIRE, "large", 7928, -120 },
	{ "evil_8", DIRE, "ancient", 4352, 48 }, { "evil_9", DIRE, "medium", 3392, -1408 },
	{ "good_1", RAD, "small", 3978, -5027 }, { "good_11", RAD, "medium", -720, -7696 }, { "good_12", RAD, "medium", -2415, -8402 },
	{ "good_13", RAD, "large", -8313, -553 }, { "good_14", RAD, "small", 4520, -8336 }, { "good_15", RAD, "medium", 1922, -3975 },
	{ "good_16", RAD, "small", -8023, -1838 }, { "good_2", RAD, "large", 4649, -3699 }, { "good_20", RAD, "medium", 6712, -7632 },
	{ "good_4", RAD, "medium", 186, -5197 }, { "good_5", RAD, "large", -1454, -3356 }, { "good_7", RAD, "medium", -4013, 992 },
	{ "good_8", RAD, "ancient", -5015, -96 }, { "good_9", RAD, "medium", -1983, -4815 },
}
-- Where each team's safe-lane pos5 stands at the trigger: beside its T1 (MAP_TOWERS in test_lane_camps.lua).
local SAFE_T1 = { [RAD] = Vector(4860, -6379), [DIRE] = Vector(-5275, 6036) }

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function world(o)
	o = o or {}
	package.loaded[BUNDLE] = nil
	local H = LaneFresh({ Enable = true }, { enable = false, skill = 1, telemetry = { Enable = true } })
	local Customize = package.loaded["bots/FunLib/custom_loader"]
	if o.ours ~= nil then Customize.Ours = o.ours end
	-- The 6:00 rune claim (slice rune-rotation): these tests run the stack alone unless rune = true.
	Customize.Ours = Customize.Ours or {}
	Customize.Ours.RuneRotation = o.rune == true
	-- Ours.TripRead (the start and running end on the safe read): on unless a test asks for the old floors and hit timer.
	if o.tripRead ~= nil then Customize.Ours.TripRead = o.tripRead end
	T = o.t or 200
	CURRENT_TEAM = 2
	FOGGED = o.fogged
	SPAWNERS = {}
	for _, s in ipairs(MAP) do
		table.insert(SPAWNERS, { team = s[2], type = s[3], location = Vector(s[4], s[5], 0), min = Vector(s[4] - 150, s[5] - 150, 0),
			max = Vector(s[4] + 150, s[5] + 150, 0), speed = 0 })
	end
	require("bots/FunLib/humaniser/camps").ResetCache()
	H.StackJob.ResetCache()
	local bot = MakeUnit({ pid = 5, team = 2, loc = o.at or SAFE_T1[RAD] })
	bot.pos = o.pos or 5
	return H, bot
end

local function idxOf(name) for i, s in ipairs(MAP) do if s[1] == name then return i end end end

local function capture(fn)
	local printed, old = {}, print
	print = function(s) table.insert(printed, tostring(s)) end
	local ok, err = pcall(fn)
	print = old
	if not ok then error(err, 0) end
	return printed
end

local function stackLines(lines)
	local r = {}
	for _, l in ipairs(lines) do if l:find("ev=stack ", 1, true) then table.insert(r, l) end end
	return r
end

local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

local function neutrals(at, n)
	for i = 1, n do MakeNeutral({ x = at.x + i * 10, y = at.y }) end
end

-- The stack row (families proposal s5, Ours.SupportPull with the pull): the lane's puller stacks its pull camp in a minute its
-- record of the camp (PullJob Known) is under the pull's bar, hosted by the decider; the stack's read becomes the record
-- the pull's trigger reads.
local function rowWorld(o)
	o = o or {}
	local H, bot = world({ t = 3 * 60 + 15, fogged = o.fogged, at = o.at, ours = { SupportPull = o.off ~= true } })
	bot.lane, bot.bot = dota.Lane.Bot, true
	-- The Radiant safe lane's T1, so the lane's pull camp seeds (the nearest small spawner: good_1).
	local tower = MakeUnit({ pid = -1, team = RAD, loc = SAFE_T1[RAD] })
	GetTower = function(team, id) if team == RAD and id == dota.Tower.Bot1 then return tower end return nil end
	require("bots/FunLib/humaniser/camps").ResetCache()
	H.PullJob.ResetCache()
	H.CampRead.ResetCache()
	local sp = H.CampRead.SpawnerFor(bot)
	return H, bot, sp
end
local function rowFrame(H, bot)
	local n0 = #ACTIONS
	if H.Decider.Host(bot, H.Chooser.Gate(bot, "farm", function() return 0 end))() > 0 then
		bot.mode = FARM
		H.Decider.HostThink(bot, H.Chooser.HostThink(bot, "farm", function() return false end, function() return false end), function() return false end)()
	else
		bot.mode = LANING
	end
	for i = #ACTIONS, n0 + 1, -1 do
		local a = ACTIONS[i]
		if a.pid == bot.pid and a.kind == "MoveToLocation" then bot.loc = Vector(a.args[1].x, a.args[1].y) break end
	end
	for i = n0 + 1, #ACTIONS do
		local a = ACTIONS[i]
		if a.pid == bot.pid and a.kind == "AttackUnit" and a.args[1].team == 4 then a.args[1].target = bot end
	end
	T = T + 0.1
end
local function choices(lines, kind)
	local r = {}
	for _, l in ipairs(lines) do if l:find("ev=choice ", 1, true) and field(l, "kind") == kind then table.insert(r, l) end end
	return r
end
-- One minute of the row: the camp holds `n` (seen at the start), a spawn of 3 at 4:00 unless `noSpawn`; to 4:00 + `tail`.
local function rowRun(o)
	local H, bot, sp = rowWorld(o)
	local camp = sp and sp.location or Vector(0, 0)
	neutrals(camp, o.n or 3)
	local printed = capture(function()
		while T < 4 * 60 do rowFrame(H, bot) end
		if not o.noSpawn then neutrals(camp, 3) end
		while T < 4 * 60 + (o.tail or 8) do rowFrame(H, bot) end
	end)
	return printed, H, bot, sp
end


-- E1: geometry and timing per camp, both teams.
do
	local H = world()
	local C, S = require("bots/FunLib/humaniser/camps"), require("bots/FunLib/humaniser/stacking")
	local R = H.LaneConfig.Settings().Radii
	for _, team in ipairs({ RAD, DIRE }) do
		local cands = H.StackJob.Candidates(team)
		check("candidates found for team " .. team, #cands >= 8, #cands)
		for _, data in ipairs(cands) do
			local name = MAP[data.campIdx][1]
			local sp = C.SpawnerByIdx(data.campIdx)
			check(name .. ": own side, not ancient", sp.team == team and sp.type ~= "ancient")
			local stand = H.StackJob.Stand(sp, data)
			check(name .. ": stand point outside the box", not C.InBox(data.campIdx, stand, 0))
			check(name .. ": stand point within reach of the origin", dist(stand, sp.location) <= R.StandReach + 300, dist(stand, sp.location))
			local path = H.StackJob.ExitPath(sp, data)
			local exit = path[#path]
			check(name .. ": exit ends outside the box and its margin", not C.InBox(data.campIdx, exit, R.BoxMargin))
			local from, to = S.Window(data.campIdx)
			local sec = S.AggroSec(data)
			check(name .. ": hit second inside Valve's window", from ~= nil and sec >= from and sec <= to, tostring(sec) .. " vs " .. tostring(from) .. "-" .. tostring(to))
		end
	end
end

-- Hand-set walk-offs (user 30/10/2026): good_1 runs east along the bottom lane, evil_2 west along the top lane.
do
	local H = world()
	local C = require("bots/FunLib/humaniser/camps")
	for _, c in ipairs({ { "good_1", 1 }, { "evil_2", -1 } }) do
		local sp = C.SpawnerByIdx(idxOf(c[1]))
		local data = C.ByIdx(sp.idx, sp.team)
		local exit = H.StackJob.ExitPath(sp, data)[1]
		check(c[1] .. ": walk-off along the lane", (exit.x - sp.location.x) * c[2] > 800 and math.abs(exit.y - sp.location.y) < 50, exit.x .. "," .. exit.y)
		local stand = H.StackJob.Stand(sp, data)
		check(c[1] .. ": stands on the walk-off side", (stand.x - sp.location.x) * c[2] > 0, stand.x)
	end
end
do
	local H = world()
	local C = require("bots/FunLib/humaniser/camps")
	local sp = C.SpawnerByIdx(idxOf("evil_1"))
	local data = C.ByIdx(sp.idx, sp.team)
	local exit = H.StackJob.ExitPath(sp, data)[1]
	local dx, dy = exit.x - sp.location.x, exit.y - sp.location.y
	check("evil_1: walk-off north", dy > 800 and math.abs(dx) < 50, exit.x .. "," .. exit.y)
	local stand = H.StackJob.Stand(sp, data)
	check("evil_1: stands north of the camp", stand.y > sp.location.y and math.abs(stand.x - sp.location.x) < 50, stand.x .. "," .. stand.y)
end
-- evil_13, the Dire shrine pair's easy camp (user replay review of dsolo4b, 31/10/2026): south, towards the offlane, not
-- north-west towards mid; south-west since 01/11/2026, where its stand sees the camp (visprobe1/2).
do
	local H = world()
	local C = require("bots/FunLib/humaniser/camps")
	local sp = C.SpawnerByIdx(idxOf("evil_13"))
	local data = C.ByIdx(sp.idx, sp.team)
	local exit = H.StackJob.ExitPath(sp, data)[1]
	local dx, dy = exit.x - sp.location.x, exit.y - sp.location.y
	check("evil_13: walk-off south-west", dy < -500 and dx < -500, exit.x .. "," .. exit.y)
	local stand = H.StackJob.Stand(sp, data)
	check("evil_13: stands south-west of the camp", stand.y < sp.location.y and stand.x < sp.location.x, stand.x .. "," .. stand.y)
end
-- The shrine pairs' camp B walks on to its wisdom shrine (user 31/10/2026): good_13 north. evil_7's south-east route was
-- blocked from a stand that sees the camp (fresh7c, fresh8c), north-east ran into the map edge (fresh9c); it stands
-- north-east (vision probe test below) and walks off north, clear of evil_13's box.
do
	local H = world({})
	local C = require("bots/FunLib/humaniser/camps")
	local e7 = C.SpawnerByIdx(idxOf("evil_7"))
	local ex = H.StackJob.ExitPath(e7, C.ByIdx(e7.idx, e7.team))[1]
	check("evil_7: walk-off north, west of evil_13's box", ex.y > e7.location.y + 800 and ex.x < 8192, ex.x .. "," .. ex.y)
	for _, c in ipairs({ { "good_13", -7948, 768 } }) do
		local sp = C.SpawnerByIdx(idxOf(c[1]))
		local exit = H.StackJob.ExitPath(sp, C.ByIdx(sp.idx, sp.team))[1]
		local shrine = Vector(c[2], c[3])
		check(c[1] .. ": walk-off towards its shrine", dist(exit, shrine) < dist(sp.location, shrine), exit.x .. "," .. exit.y)
		local stand = H.StackJob.Stand(sp, C.ByIdx(sp.idx, sp.team))
		check(c[1] .. ": stands east of the camp (the walk from A passes B's east side)", stand.x > sp.location.x + 200, stand.x .. "," .. stand.y)
	end
end

-- A full stack at 3:5x on good_1 (the row world's pull camp): starts in time, hit inside the window, outcome stacked.
local function stackRun(o)
	o = o or {}
	local H, bot = rowWorld({ fogged = o.fogged, at = o.at })
	if o.range then bot.range = o.range end
	if o.setup then o.setup(H, bot) end
	local camp = SPAWNERS[idxOf("good_1")].location
	neutrals(camp, 3)
	local lines = capture(function()
		-- blind: until the hit a neutral is seen only within 350 of the bot (trees or high ground; lich saw evil_1 from 274, not 428).
		local function step()
			-- Blind from the start of the stack: before it the row's record of the camp (seen) decides that a stack is wanted.
			if o.blind then local blind = T < 4 * 60 - 3 and H.StackJob.Running(bot) for _, n in ipairs(NEUTRALS) do n.unseen = blind and dist(bot.loc, n.loc) > (o.blindR or 350) end end
			if o.onFrame then o.onFrame(H, bot) end
			rowFrame(H, bot)
		end
		while T < 4 * 60 do step() end
		if not o.noSpawn then neutrals(camp, 3) end
		while T < 4 * 60 + (o.tail or 8) do step() end
	end)
	return stackLines(lines), H, bot
end

do
	local lines, H = stackRun()
	local l = lines[1]
	check("one line for the minute", #lines == 1, #lines)
	check("stacked", field(l, "res") == "stacked", l)
	check("camp good_1", tonumber(field(l, "camp")) == idxOf("good_1"), l)
	local from, to = require("bots/FunLib/humaniser/stacking").Window(idxOf("good_1"))
	local aggro = tonumber(field(l, "aggro"))
	check("hit inside the window (1 s slack for the confirm)", aggro ~= nil and aggro >= from - 0.5 and aggro <= to + 1, l)
	check("before 3, after 6", field(l, "before") == "3" and field(l, "after") == "6", l)
	local away = tonumber(field(l, "away"))
	check("away at most 25 s", away ~= nil and away <= 25, l)
	check("no death", field(l, "death") == "0", l)
	-- Stub neutrals never move, so box59 stays 3 here; the sample is taken with the bot out of the box at the exit point.
	check(":59.5 sample taken: bot outside the box, at the exit", tonumber(field(l, "box59")) ~= nil and field(l, "bot59") == "0" and field(l, "exit59") == "0", l)
	check("started just in time (after 3:40)", tonumber(field(l, "start")) >= 220, l)
	-- Phases and per-neutral state (user replay s4solo1: a cask and a neutral left in the box were not in the log).
	local arr, hit0, exit = tonumber(field(l, "arr")), tonumber(field(l, "hit0")), tonumber(field(l, "exit"))
	check("phases: at the stand, then hit order, then walk-off", arr ~= nil and hit0 ~= nil and exit ~= nil and arr <= hit0 and hit0 <= exit, l)
	check("hp at the hit order and walk-off", tonumber(field(l, "hpa")) ~= nil and tonumber(field(l, "hpe")) ~= nil and tonumber(field(l, "hp59")) ~= nil, l)
	check("no cast: casts=-", field(l, "casts") == "-", l)
	local n59 = field(l, "n59") or ""
	local _, kobolds = n59:gsub("kobold:%d+:in:", "")
	check("n59: the three camp neutrals, still in the box (stubs do not move)", kobolds == 3, n59)
	check("n2 sampled", (field(l, "n2") or "?") ~= "?", l)
	check("no lane creeps near the camp: lane=0", field(l, "lane") == "0", l)
end

-- A wave dragged into the camp (user watching s4solo7ab: evil_1's north-west route pulled the top lane): two creeps of each
-- team reach the camp after the hit, one stays on the lane.
do
	local placed = false
	local lines = stackRun({ onFrame = function()
		if placed or T < 3 * 60 + 58 then return end
		placed = true
		local c = SPAWNERS[idxOf("good_1")].location
		for _, team in ipairs({ 2, 3 }) do
			for i = 1, 2 do MakeCreep({ team = team, x = c.x + 100 * i, y = c.y + 200 }) end
		end
		MakeCreep({ team = 3, x = c.x + 1500, y = c.y })
	end })
	check("pull: four lane creeps near the camp, lane=4", field(lines[1] or "", "lane") == "4", lines[1])
end

-- Spells and items wait while the job runs (a cask before the hit drew the camp early, s4solo2); an enemy hero in reach
-- lifts the hold; no job, no hold.
do
	local before, during, enemy = nil, false, nil
	stackRun({ onFrame = function(H, bot)
		if before == nil then before = H.Chooser.HoldsCasts(bot) end
		if H.Chooser.HoldsRun(bot) and H.Chooser.HoldsCasts(bot) then during = true end
		if H.Chooser.HoldsRun(bot) and enemy == nil and T >= 3 * 60 + 56 then
			local e = MakeUnit({ pid = 12, team = 3, loc = Vector(bot.loc.x + 300, bot.loc.y) })
			enemy = H.Chooser.HoldsCasts(bot)
			e.alive = false
			for i, u in ipairs(UNITS[3]) do if u == e then table.remove(UNITS[3], i) break end end
		end
	end })
	check("no job yet: casts free", before == false)
	check("job running: casts held", during)
	check("enemy hero in reach: hold lifted", enemy == false, tostring(enemy))
end

-- Hit telemetry (s4 A_on_1: two `no-aggro` misses could not tell a hit that never landed from a camp slow to react): the
-- second the aimed neutral first lost HP (dmg) and the second a camp neutral first targeted the bot (react).
do
	local lines = stackRun({ onFrame = function(_, bot) for _, n in ipairs(NEUTRALS) do if n.target == bot then n.hp = n.hp - 1 end end end })
	local l = lines[1]
	local hit0, dmg, react = tonumber(field(l, "hit0")), tonumber(field(l, "dmg")), tonumber(field(l, "react"))
	check("dmg and react logged at or after the hit order", hit0 ~= nil and dmg ~= nil and react ~= nil and dmg >= hit0 and react >= hit0, l)
	-- The camp never turns and the hit never lands: both unknown, the attempt fails no-aggro.
	lines = stackRun({ onFrame = function() for _, n in ipairs(NEUTRALS) do n.target = nil end end })
	l = lines[1]
	check("no hit: dmg=? react=?, no-aggro", field(l, "dmg") == "?" and field(l, "react") == "?" and (field(l, "why") or ""):find("no%-aggro") ~= nil, l)
end

-- A spell cast while the job runs is logged with its second (witch doctor's cask, s4solo1 3:5x).
do
	local cask = { GetName = function() return "witch_doctor_paralyzing_cask" end }
	local lines = stackRun({ onFrame = function(_, bot) bot.casting = (T >= 3 * 60 + 55 and T < 3 * 60 + 55.3) and cask or nil end })
	check("cast logged once with its second", (field(lines[1], "casts") or ""):match("^witch_doctor_paralyzing_cask@55%.%d$") ~= nil, lines[1])
end

-- Neutrals that walk back into the box after :00 are not a spawn (s4solo3 11:0x, 12:0x: after rose by one with the box
-- occupied): the outcome counts only neutrals the bot had not seen before the spawn check.
do
	local phase = "in"
	local lines = stackRun({ noSpawn = true, onFrame = function()
		local shift = (phase == "in" and 700) or (phase == "out" and T >= 4 * 60 + 1 and -700) or nil
		if shift == nil then return end
		for i = 2, 3 do NEUTRALS[i].loc = Vector(NEUTRALS[i].loc.x + shift, NEUTRALS[i].loc.y) end
		phase = phase == "in" and "out" or "back"
	end })
	local l = lines[1]
	check("returning neutrals: before 1, after 3", field(l, "before") == "1" and field(l, "after") == "3", l)
	check("returning neutrals: fresh 0, not stacked", field(l, "fresh") == "0" and field(l, "res") == "not_stacked", l)
end

-- A stand point the bot cannot reach (trees): ~300 short and no closer for 1.5 s counts as reached, so the job waits and
-- hits instead of failing late (s4solo5: omniknight short of evil_1's lane-side stand, 15 of 20 Dire attempts late).
do
	local st
	local lines = stackRun({ onFrame = function(H, bot)
		if st == nil then
			local sp = SPAWNERS[idxOf("good_1")]
			st = H.StackJob.Stand(require("bots/FunLib/humaniser/camps").SpawnerByIdx(idxOf("good_1")), require("bots/FunLib/humaniser/camps").ByIdx(idxOf("good_1"), RAD))
		end
		if T < 3 * 60 + 52 and dist(bot.loc, st) < 300 then bot.loc = Vector(st.x, st.y + 300) end
	end })
	check("unreachable stand: not late", field(lines[1], "why") ~= "timeout:late", lines[1])
	check("unreachable stand: waited (arr) before the hit", tonumber(field(lines[1], "arr")) ~= nil and tonumber(field(lines[1], "arr")) < tonumber(field(lines[1], "hit0") or "0"), lines[1])
end

-- Nothing new in the box after :00: not stacked. Box never in sight: unseen, after=?, chk=?.
do
	local lines = stackRun({ noSpawn = true })
	check("no spawn: not stacked", field(lines[1], "res") == "not_stacked" and field(lines[1], "after") == "3", lines[1])
	lines = stackRun({ fogged = function() return true end })
	check("fogged: unseen, after and chk unknown", field(lines[1], "res") == "unseen" and field(lines[1], "after") == "?" and field(lines[1], "chk") == "?", lines[1])
end

-- The job ends at the walk-off (user 09/11/2026), not after a walk back to read the box; the outcome line follows the read.
do
	local printed, H = rowRun({})
	local endT, line
	for _, l in ipairs(printed) do
		if endT == nil and l:find(" ev=job ", 1, true) and field(l, "phase") == "end" then endT = tonumber(l:match("t=(%S+)")) end
		if l:find("ev=stack ", 1, true) then line = l end
	end
	local exitUntil = H.LaneConfig.Settings().Timing.StackExitUntil
	check("job ends by :00 + StackExitUntil", endT ~= nil and endT <= 4 * 60 + exitUntil + 0.3, tostring(endT))
	check("outcome read after the job: stacked, chk at or after StackOutcomeAt", field(line, "res") == "stacked"
		and tonumber(field(line, "chk") or "") ~= nil and tonumber(field(line, "chk")) >= 60 + H.LaneConfig.Settings().Timing.StackOutcomeAt, line)
end

-- The hero dies while its outcome is still read (box out of sight): the line is written at once as unseen, not at the
-- read window's end.
do
	local diedAt
	local lines = stackRun({ fogged = function() return true end, onFrame = function(H, bot)
		if diedAt == nil and T >= 4 * 60 + 2 and not H.StackJob.Running(bot) then bot.alive = false diedAt = T end
	end })
	local t = tonumber((lines[1] or ""):match("t=(%S+)"))
	check("died while reading: unseen, written within a frame of the death", field(lines[1], "res") == "unseen" and t ~= nil and diedAt ~= nil and t <= diedAt + 0.2, lines[1])
end

-- Camp unseen from the stand point (evil_1 in probe games 2-3: near=0 at 428 from the origin): the job steps in to
-- StandApproach from the origin StandApproachLead s before the hit, as camp_jobs does, and still stacks.
do
	local held = false
	local lines = stackRun({ blind = true, onFrame = function(H, bot) held = held or H.Chooser.HoldsRun(bot) end })
	check("HoldsRun while the job runs (OHA's creep clause skipped)", held)
	check("unseen from the stand: still stacked", field(lines[1], "res") == "stacked", lines[1])
	check("unseen from the stand: hit inside the window", tonumber(field(lines[1], "aggro") or "99") <= 58, lines[1])
end

-- OHA's idle relocation (jmz_func CheckBotIdleState, every 3 s from team_roam's GetDesire) replaced the hit order with an
-- attack-move to the lane in all 4 slice 4 no-aggro misses (s4 A_on_1 5:55 and 7:53, s4r3 C_on_3 7:54, s4x1 A_on_1 5:55:
-- ev=snap act=5 from the order to the miss). The job holds it while it runs and counts each hold on its line.
do
	local before, during, calls = nil, false, 0
	local lines = stackRun({ onFrame = function(H, bot)
		if before == nil then before = H.Chooser.HoldsIdle(bot) end
		if H.Chooser.HoldsRun(bot) and T >= 3 * 60 + 50 and T < 3 * 60 + 53 then
			during = H.Chooser.HoldsIdle(bot) or during
			calls = calls + 1
		end
	end })
	check("no job yet: idle check free", before == false, tostring(before))
	check("job running: idle check held", during)
	check("holds counted on the line: idle=<calls>", tonumber(field(lines[1], "idle")) == calls and calls > 0, lines[1])
	check("held relocations do not change the outcome", field(lines[1], "res") == "stacked", lines[1])
	local plain = stackRun()
	check("no hold asked: idle=0", field(plain[1], "idle") == "0", plain[1])
	local src = io.open(HARNESS_DIR .. "/../../bots/FunLib/jmz_func.lua", "r"):read("a")
	local body = src:match("function J%.CheckBotIdleState%(%)(.-)\nend\n")
	local hook = body and body:find("J.Humaniser.Chooser.HoldsIdle(bot)", 1, true)
	local clear = body and body:find("bot:Action_ClearActions(true)", 1, true)
	check("CheckBotIdleState asks HoldsIdle before it clears the bot's actions", hook ~= nil and clear ~= nil and hook < clear)
	check("CheckBotIdleState logs ev=oha_idle", body ~= nil and body:find("J.Humaniser.Telemetry.NoteOhaIdle(bot, bHeld)", 1, true) ~= nil)
end

-- OHA's farm run (or a defend ping) aborts the row's stack through the chooser: the stack fails with its reason.
do
	local lines = stackRun({ tail = 1, onFrame = function(H, bot)
		if T >= 3 * 60 + 50 and T < 3 * 60 + 50.1 and H.StackJob.Running(bot) then H.Chooser.Abort(bot, "run") end
	end })
	check("run abort: failed, cancelled:run", field(lines[1], "res") == "failed" and field(lines[1], "why") == "cancelled:run", lines[1])
end

-- good_15's single stack hits 1 s before Valve's window middle, good_13's 0.5 s (dsvA; sweep runs, 01/11/2026); others unchanged.
do
	local H = world()
	local C, S = require("bots/FunLib/humaniser/camps"), require("bots/FunLib/humaniser/stacking")
	for _, c in ipairs({ { "good_15", RAD, 1 }, { "good_13", RAD, 0.5 }, { "evil_7", DIRE, 0 }, { "evil_4", DIRE, 0 }, { "evil_5", DIRE, 0 }, { "good_9", RAD, 0 }, { "good_1", RAD, 0 }, { "evil_6", DIRE, 0 } }) do
		local d = C.ByIdx(idxOf(c[1]), c[2])
		check(c[1] .. ": single hit " .. c[3] .. " s before the window middle", math.abs(S.AggroSec(d) - H.StackJob.SingleSec(d) - c[3]) < 1e-6, H.StackJob.SingleSec(d))
	end
end

-- Vision probe (visprobe1, 01/11/2026): five camps stand on a side that sees their neutrals, and walk off that way.
do
	local H = world()
	local C = require("bots/FunLib/humaniser/camps")
	for _, c in ipairs({ { "good_5", RAD, 0, -1 }, { "good_9", RAD, 1, 0 }, { "evil_4", DIRE, -1, 0 }, { "evil_5", DIRE, 0.71, 0.71 }, { "evil_7", DIRE, 0.71, 0.71 } }) do
		local sp = C.SpawnerByIdx(idxOf(c[1]))
		local stand = H.StackJob.Stand(sp, C.ByIdx(idxOf(c[1]), c[2]))
		local dx, dy = stand.x - sp.location.x, stand.y - sp.location.y
		local len = math.sqrt(dx * dx + dy * dy)
		check(c[1] .. ": stand on the seeing side", (dx * c[3] + dy * c[4]) / len > 0.9, stand.x .. "," .. stand.y)
	end
end

-- Farm's Think hook, Ours.JobChooser off (the shipped default; on, the chooser's HostThink steps it): steps the row's running
-- stack (true), and nothing with none running (false, OHA's farm code runs).
do
	local before, during
	stackRun({ setup = function() package.loaded["bots/FunLib/custom_loader"].Ours.JobChooser = false end, onFrame = function(H, bot)
		if before == nil then before = H.Chooser.FarmThink(bot) end
		if during == nil and H.StackJob.Running(bot) and T >= 3 * 60 + 50 then during = H.Chooser.FarmThink(bot) end
	end })
	check("FarmThink: false with no stack running", before == false, tostring(before))
	check("FarmThink: steps the running stack", during == true, tostring(during))
end

-- Ours.StackLate (slice oha-stack-late): leaves on Walk.Eta plus LateLead, no step-in, the stand outside the box.
do
	local Ours = function(on) return function() package.loaded["bots/FunLib/custom_loader"].Ours.StackLate = on end end
	local function startOf(l) return tonumber(field(l, "start")) end
	local off = stackRun({ setup = Ours(false) })[1]
	local on, H = stackRun({ setup = Ours(true) })
	on = on[1]
	check("late: off still stacks as before", field(off, "res") == "stacked", off)
	check("late: on stacks", field(on, "res") == "stacked", on)
	check("late: on starts later", startOf(on) ~= nil and startOf(off) ~= nil and startOf(on) > startOf(off), tostring(startOf(on)) .. " vs " .. tostring(startOf(off)))
	check("late: eta logged in both arms", tonumber(field(on, "eta")) ~= nil and tonumber(field(off, "eta")) ~= nil, on)
	-- good_1's stand: capped inside the box off, StandOffset outside it on.
	local sp = SPAWNERS[idxOf("good_1")]
	local data
	for _, d in ipairs(H.StackJob.Candidates(RAD)) do if d.campIdx == idxOf("good_1") then data = d end end
	Ours(false)()
	local sOff = H.StackJob.Stand(sp, data)
	Ours(true)()
	local sOn = H.StackJob.Stand(sp, data)
	check("late: the stand StandOffset outside the box on, never nearer than off", sOn.x >= sp.max.x + 100 and sOn.x >= sOff.x, sOn.x .. " " .. sOff.x .. " " .. sp.max.x)
	-- The uncapped stand: an offset past StandReach (450) is cut off, not on.
	local C = require("bots/FunLib/humaniser/camps")
	local far = Vector(sp.location.x + 5000, sp.location.y, 0)
	local capped, free = C.StandPoint(sp, far, 1000), C.StandPoint(sp, far, 1000, math.huge)
	check("late: StandPoint's reach cap is lifted", free.x > capped.x and capped.x - sp.location.x <= 451, capped.x .. " " .. free.x)
	-- No step-in: the plan's camp carries no approach point on, one off.
	local a0 = {}
	Ours(true)()
	local pOn = H.StackJob.Plan(nil, data, sOn, 3, a0)
	Ours(false)()
	local pOff = H.StackJob.Plan(nil, data, sOff, 3, a0)
	check("late: no step-in on, the step-in off", pOn.camp.approach == nil and pOff.camp.approach ~= nil)
	-- A camp the stand cannot see (blind: neutrals seen only within 150, the test stand is 300 out; the step-in to 80 so it shows): on, the bot holds the stand until the hit order and
	-- the hit, if any, comes from the verb's short search (NO_CAMP_AFTER), not a step-in; off steps in 6 s before.
	local function nearest(on)
		local m = math.huge
		local l = stackRun({ blind = true, blindR = 150, setup = function(H) Ours(on)() H.StackJob.SETTINGS.ApproachDist = 80 end, onFrame = function(H, bot)
			if H.StackJob.Running(bot) and T < 3 * 60 + 54 then m = math.min(m, dist(bot.loc, sp.location)) end
		end })[1]
		return m, l
	end
	local saveAD = H.StackJob.SETTINGS.ApproachDist
	local mOn, lOn = nearest(true)
	local mOff = nearest(false)
	H.StackJob.SETTINGS.ApproachDist = saveAD
	check("late: blind camp on, no step-in before the hit order", mOn > mOff + 20, mOn .. " vs " .. mOff)
	check("late: blind camp on, a line with its end", field(lOn, "why") ~= nil, lOn)
	Ours(false)()
end

-- Ours.StackSight (slice oha-stack-sight): at the walk-off, enemy heroes we see within their vision range of the bot turn the
-- exit away from them (on) or are only logged (off); every exit covered cancels the walk-off (`cancelled:seen`).
do
	local function sightRun(o)
		local enemy
		local lines, H, bot = stackRun({ setup = function(H)
			package.loaded["bots/FunLib/custom_loader"].Ours.StackSight = o.on == true
			if o.reach then H.StackJob.SETTINGS.SeerReach = o.reach end
		end, onFrame = function(H, bot)
			if o.at and enemy == nil and H.StackJob.Running(bot) and T >= 3 * 60 + 50 then
				enemy = MakeUnit({ pid = 7, team = DIRE, loc = o.at(H, bot) })
			end
		end })
		return lines[1], H, bot
	end
	local saved = require("bots/FunLib/humaniser/stack_job").SETTINGS.SeerReach
	local l = sightRun({ on = true })
	check("sight: no seers, today's exit, see=0 xt=0", field(l, "see") == "0" and field(l, "xt") == "0" and field(l, "xon") == "1", l)
	-- A seer at today's exit's end, inside its 1800 vision of the bot.
	local exitEnd = function(H) local sp = SPAWNERS[idxOf("good_1")] return H.StackJob.ExitPath(sp, require("bots/FunLib/humaniser/camps").ByIdx(sp.idx, sp.team))[1] end
	l = sightRun({ on = false, at = exitEnd })
	check("sight off: logged as a shadow, the walk-off runs", field(l, "see") == "1" and field(l, "xon") == "0" and field(l, "xt") ~= "0" and field(l, "res") ~= "failed", l)
	local l0 = sightRun({ on = false })
	check("sight off: the same walk-off as with no seer", field(l, "exit") == field(l0, "exit") and field(l, "exit59") == field(l0, "exit59"), l)
	local lon, H, bot = sightRun({ on = true, at = exitEnd })
	check("sight on: the exit turns away from the seer", field(lon, "see") == "1" and field(lon, "xon") == "1" and field(lon, "xt") ~= "0" and field(lon, "xcov") == "0", lon)
	check("sight on: turned as the shadow would", field(lon, "xt") == field(l, "xt"), lon)
	l = sightRun({ on = true, at = exitEnd, reach = 100000 })
	check("sight on: every exit covered cancels the walk-off", field(l, "xcov") == "1" and field(l, "why") == "cancelled:seen" and field(l, "exit") == "?", l)
	require("bots/FunLib/humaniser/stack_job").SETTINGS.SeerReach = saved
	l = sightRun({ on = false, at = exitEnd, reach = 100000 })
	check("sight off: covered is logged, the walk-off still runs", field(l, "xcov") == "1" and field(l, "why") ~= "cancelled:seen", l)
	require("bots/FunLib/humaniser/stack_job").SETTINGS.SeerReach = saved
end

-- Hook (source pin: mode_farm_generic has no test world): OHA's run and a defend ping abort the stack; farm's Think steps a
-- running stack before OHA's code (the round the decider let go with farm still active); no stack desire hook.
do
	local function source(rel) return io.open(BOTS_ROOT .. '/' .. rel, 'r'):read('a') end
	local function has(text, needle) return text:find(needle, 1, true) ~= nil end
	local farm = source('bots/mode_farm_generic.lua')
	check('farm: no stack desire hook', not has(farm, 'Chooser.FarmDesire'))
	local think = farm:find('if not runMode and J.Humaniser.Chooser.FarmThink(bot) then return end', 1, true)
	check('farm: stack Think after the bench, before OHA\'s', think ~= nil and think > farm:find('if J.Humaniser.Chooser.Bench(bot) then return end', 1, true)
		and think < farm:find('J.Utils.IsBotThinkingMeaningfulAction(bot, Customize.ThinkLess, "farm")', 1, true))
	check('farm: OHA run aborts the job', has(farm, 'J.Humaniser.Chooser.Abort(bot, "run")'))
	-- A drill's benched hero or statue wins farm before OHA's run and defend-ping checks, and its Think comes first.
	local bench = farm:find('if J.Humaniser.Chooser.Benched(bot) then return BOT_MODE_DESIRE_ABSOLUTE * 1.2 end', 1, true)
	check('farm: bench desire first', bench ~= nil and bench < farm:find('function GetDesireHelper', 1, true))
	local benchThink = farm:find('if J.Humaniser.Chooser.Bench(bot) then return end', 1, true)
	check('farm: bench Think before OHA\'s', benchThink ~= nil and benchThink < farm:find('J.Utils.IsBotThinkingMeaningfulAction(bot, Customize.ThinkLess, "farm")', 1, true))
	local usage = source('bots/ability_item_usage_generic.lua')
	local _, spells = usage:gsub('if J.Humaniser.Chooser.HoldsCasts%(bot%) then return end', '')
	local _, items = usage:gsub('if J.Humaniser.Chooser.HoldsCasts%(bot, true%) then return end', '')
	check('usage: spells and items held for the stack job and the bench', spells == 1 and items == 1, spells .. ' ' .. items)
	-- OHA's creep clause in ShouldRun skips a running stack job (probe s4p4: 5 of 9 attempts cancelled after the hit).
	check('farm: creep clause holds for the stack job', has(farm, "and J.GetHP(botTarget) > J.GetHP(bot) - 0.15\n\tand not J.Humaniser.Chooser.HoldsRun(bot) then\n"))
	-- A hero in our retreat skips every ShouldRun branch: the episode decides where it goes.
	check('farm: a hero our retreat owns skips every ShouldRun branch', has(farm, 'shouldRunTime = J.Humaniser.Retreat.Owns(bot) and 0 or X.ShouldRun(bot);'))
	-- A defend ping zeroes farm before the hook (probe s4p2: three `preempted:stalled`); the job ends with its reason.
	local ping = farm:find("defendPings'%]%.pingedTime <= 5%.0 then")
	local abort = farm:find('J.Humaniser.Chooser.Abort(bot, "defend-ping")', 1, true)
	check('farm: a defend ping aborts the job', ping ~= nil and abort ~= nil and abort > ping and abort - ping < 200, tostring(ping) .. ' ' .. tostring(abort))
	-- Slice job-chooser: the job never names OHA, and OHA's files reach it only through the chooser or the decider. Its
	-- decider row reads the active mode for its start (a hero in attack or retreat is left to it) and names its host mode,
	-- as the pull row does.
	local jobSrc = source('typescript/bots/FunLib/humaniser/stack_job.ts')
	for _, word in ipairs({ 'OHA', 'mode_farm', 'ability_item', 'jmz_func' }) do
		check('StackJob does not mention ' .. word, not has(jobSrc, word))
	end
	for _, rel in ipairs({ 'bots/mode_farm_generic.lua', 'bots/mode_retreat_generic.lua', 'bots/ability_item_usage_generic.lua', 'bots/FunLib/jmz_func.lua' }) do
		check(rel .. ' calls no job', not has(source(rel), 'Humaniser.StackJob'))
	end
end

-- ev=job: one start and one end per attempt, with the stack line's why (the phase lines, which carry `hold`, are read in the
-- oha-stack-phases checks); hit=1 after a hero hit, 0 with none.
do
	local function jobLines(ls) local r = {} for _, l in ipairs(ls) do if l:find(" ev=job ", 1, true) and not l:find(" hold=", 1, true) then table.insert(r, l) end end return r end
	local H1, b1 = rowWorld()
	neutrals(SPAWNERS[idxOf("good_1")].location, 3)
	local ls = capture(function()
		while T < 3 * 60 + 50 do rowFrame(H1, b1) end
		b1.heroHitAt = T
		rowFrame(H1, b1)
		H1.StackJob.End(b1, "test")
		rowFrame(H1, b1)
	end)
	local js, st = jobLines(ls), stackLines(ls)
	check("ev=job: one start, one end", #js == 2 and field(js[1], "phase") == "start" and field(js[2], "phase") == "end", #js)
	check("ev=job: fields", field(js[1], "job") == "stack" and field(js[1], "pid") == "5" and tonumber(field(js[1], "host")) == FARM, js[1])
	check("ev=job: why as on the stack line", field(js[2], "why") == field(st[1], "why") and field(js[2], "why") == "cancelled:test", js[2])
	check("ev=job: hit=1 after a hero hit", field(js[2], "hit") == "1", js[2])
	H1, b1 = rowWorld()
	neutrals(SPAWNERS[idxOf("good_1")].location, 3)
	ls = capture(function()
		while T < 3 * 60 + 50 do rowFrame(H1, b1) end
		H1.StackJob.End(b1, "test")
	end)
	check("ev=job: hit=0 with no hero hit", field(jobLines(ls)[2], "hit") == "0", jobLines(ls)[2])

	-- A run state from before a stack ends by its clock and on OnEnd, so skipping OHA's farm during the stack leaves it no longer.
	local farmSrc = io.open(BOTS_ROOT .. "/bots/mode_farm_generic.lua", "r"):read("a")
	local helper = farmSrc:match("function GetDesireHelper%(%)(.-)\nend\n")
	local clock = helper and helper:find("DotaTime() < runTime + shouldRunTime", 1, true)
	local clear = helper and helper:find("runMode = false", 1, true)
	check("farm after a stack: runMode ends by its clock on the next desire", clock ~= nil and clear ~= nil and clock < clear)
	local onEnd = farmSrc:match("function OnEnd%(%)(.-)\nend\n")
	check("farm after a stack: OnEnd clears runMode", onEnd ~= nil and onEnd:find("runMode = false", 1, true) ~= nil)
	check("farm: wrapper line hosts Think", farmSrc:find("C.HostThink(GetBot(), 'farm', Think, J.CanNotUseAction)", 1, true) ~= nil)
end

-- Ours.FightFirst (slice oha-no-start-over-fight): a support in team roam through the minute is never begun; the minute's line says
-- `fight`. Control: the flag off, the same mode, the stack starts. (In attack the stack's own start check already says `busy`.)
do
	local function minute(flag)
		local H, bot, sp = rowWorld()
		package.loaded["bots/FunLib/custom_loader"].Ours.FightFirst = flag
		neutrals(sp and sp.location or Vector(0, 0), 3)
		local printed = capture(function()
			while T < 4 * 60 do
				bot.mode = 16 -- team roam
				rowFrame(H, bot)
			end
		end)
		package.loaded["bots/FunLib/custom_loader"].Ours.FightFirst = nil
		local ref = {}
		for _, l in ipairs(printed) do if l:find("ev=choice ", 1, true) and l:find("ref=stack", 1, true) then ref[#ref + 1] = l end end
		return choices(printed, "stack"), ref
	end
	local c, ref = minute(true)
	check("fight: the stack is not begun and its minute's line says fight", #c == 1 and field(c[1], "go") == "0" and field(c[1], "why") == "fight",
		table.concat(c, " | "))
	check("fight: one refusal line for the camp", #ref == 1 and field(ref[1], "bfrom") == "team_roam", table.concat(ref, " | "))
	c = minute(false)
	check("control, flag off: the stack starts in the same mode", #c >= 1 and field(c[1], "go") == "1", table.concat(c, " | "))
end

do
	local H, bot, sp = rowWorld()
	check("row world: the lane's pull camp is good_1", sp ~= nil and sp.idx == idxOf("good_1"), sp and sp.idx)
end

-- Under the bar: the record (the 3 in sight) wants a stack; the row starts it under the decider's hold and the stack's read
-- (the 3 it pulled out and the 3 that spawned) is the record after it.
do
	-- Read inside the stack's hold (to :06), so the record is the stack's read, not a later look.
	local printed, H, bot, sp = rowRun({ tail = 5.5 })
	local c = choices(printed, "stack")
	local st = stackLines(printed)
	check("weak: one stack line for 3:5x, wanted, started, the record's 3 from the rules", #c >= 1 and field(c[1], "go") == "1" and field(c[1], "want") == "1"
		and field(c[1], "rn") == "3" and field(c[1], "src") == "own", c[1])
	check("weak: the stack ran and stacked good_1", #st == 1 and field(st[1], "res") == "stacked" and tonumber(field(st[1], "camp")) == idxOf("good_1"), st[1])
	local k = H.CampRead.Known(sp)
	check("weak: the record after the stack holds the pulled 3 and the spawned 3, seen", k.n == 6 and k.src == "seen", k.n .. " " .. k.src)
end

-- Slice oha-stack-phases: each phase the row's stack enters writes one line with its hold (PHASES), between the job's start
-- and end lines and with its aid, in the verb's order: travel, wait, aggro, exit.
do
	local printed = rowRun({ tail = 5.5 })
	local seq, aid, ok, started, ended = {}, nil, true, false, false
	for _, l in ipairs(printed) do
		if l:find("ev=job ", 1, true) and field(l, "job") == "stack" then
			local ph = field(l, "phase")
			if ph == "start" then started, aid = true, field(l, "aid")
			elseif ph == "end" then ended = true
			else
				ok = ok and started and not ended and field(l, "hold") == "hard" and field(l, "aid") == aid
				table.insert(seq, ph)
			end
		end
	end
	check("phases: each line inside the job, hard, with the job's aid", ok and aid ~= nil and ended, table.concat(seq, ","))
	check("phases: travel, wait, aggro, exit, once each, in order", table.concat(seq, ",") == "travel,wait,aggro,exit", table.concat(seq, ","))
end

-- The table is the hold: a phase made soft in PHASES holds soft while the stack is in it, and the line says so (the cell a
-- later behaviour merge changes); hard again once the cell is.
do
	local H, bot, sp = rowWorld()
	neutrals(sp and sp.location or Vector(0, 0), 3)
	local S = H.StackJob
	S.PHASES.wait = "soft"
	local waitLine, softNow
	local old = print
	print = function(l)
		l = tostring(l)
		if l:find("ev=job ", 1, true) and l:find(" job=stack", 1, true) and l:find(" phase=wait", 1, true) then waitLine = l end
	end
	local ok, err = pcall(function()
		-- The verb labels wait inside the round's step; the next round asks the hold in it.
		while T < 4 * 60 and waitLine == nil do rowFrame(H, bot) end
		softNow = H.Decider.Host(bot, function() return 0 end)()
	end)
	print = old
	if not ok then error(err, 0) end
	S.PHASES.wait = "hard"
	local hardAgain = H.Decider.Host(bot, function() return 0 end)()
	check("soft cell: the wait line says soft", waitLine ~= nil and field(waitLine, "hold") == "soft", waitLine)
	check("soft cell: the decider holds soft in the wait", S.Running(bot) and softNow > 0 and softNow < H.Decider.HARD, softNow)
	check("soft cell: hard again once the cell is", S.Running(bot) and hardAgain == H.Decider.HARD, hardAgain)
end

-- The row takes the camp's facts from the reads it is passed: a record at the bar in those reads is `strong` although the real
-- record holds 3 (a row that imported the camp read would still want the stack).
do
	local H, bot, sp = rowWorld()
	neutrals(sp.location, 3)
	local strongReads = { camp = setmetatable({ Known = function(s) local k = H.CampRead.Known(s) return { n = 6, src = k.src, age = k.age, held = k.held } end }, { __index = H.CampRead }) }
	-- The row's `wants` writes nothing (offers proposal s9): its answer carries the minute's line for the decider.
	local ln
	while T < 4 * 60 and ln == nil do
		local o = H.StackJob.ROW.wants(bot, strongReads)
		ln = o and o.line
		T = T + 0.1
	end
	local rn
	for _, f in ipairs(ln and ln.fields or {}) do if f[1] == "rn" then rn = f[2] end end
	check("reads: the row's want follows the reads passed, not the module's record", ln ~= nil and ln.close == "strong" and not ln.want and rn == 6 and not H.StackJob.Running(bot), ln and ln.close)
end

-- At the bar the row does not stack: one line, not wanted, `strong`, and no job.
do
	local printed = rowRun({ n = 6 })
	local c = choices(printed, "stack")
	check("strong: one line, not wanted, why=strong", #c == 1 and field(c[1], "want") == "0" and field(c[1], "go") == "0" and field(c[1], "why") == "strong" and field(c[1], "rn") == "6", c[1])
	check("strong: no stack", #stackLines(printed) == 0)
end

-- While the row's stack runs, the camp's neutrals hitting the hero are not a reason for stock's retreat (mode_retreat's
-- creep-damage hook, Chooser.PullsNeutrals): pullstack_smoke1, the decider let go to that branch at the hit of 5 of 11.
do
	local H, bot, sp = rowWorld()
	neutrals(sp.location, 3)
	local before, during
	capture(function()
		before = H.Chooser.PullsNeutrals(bot)
		while T < 4 * 60 and not H.StackJob.Running(bot) do rowFrame(H, bot) end
		during = H.Chooser.PullsNeutrals(bot)
	end)
	check("retreat hook: not before the stack, set while the row's stack runs", before == false and during == true and H.StackJob.Running(bot))
end

-- A camp the record knows is empty is not stacked (nothing to pull out; the mark refills it): pullstackrow1 pid 6 at 7:5x,
-- a stack sent to a camp seen empty failed `no_target`.
do
	local printed = rowRun({ n = 0 })
	local c = choices(printed, "stack")
	check("empty: one line, not wanted, why=empty", #c == 1 and field(c[1], "want") == "0" and field(c[1], "why") == "empty" and field(c[1], "rn") == "0", c[1])
	check("empty: no stack", #stackLines(printed) == 0)
end

-- Every step the humaniser's tick lists is called by name: the stack row's shadow was listed in `steps` and never called
-- (review of oha-pull-row: no kind=stack src=shadow line in pullstack_smoke1, smoke2 or pullstack1_A_off_1).
do
	local src = io.open(BOTS_ROOT .. '/typescript/bots/FunLib/humaniser/index.ts', 'r'):read('a')
	local block = src:match("const steps = {(.-)\n};")
	local missing = {}
	for key in (block or ""):gmatch("\n%s*([%w_]+):") do
		if not src:find("steps." .. key, 1, true) then table.insert(missing, key) end
	end
	check("tick: every listed step is called", block ~= nil and #missing == 0, table.concat(missing, ","))
end

-- The box out of sight after the hit: the stack is read `unseen`, and the record adds a set by the rules.
do
	local printed, H, bot, sp = rowRun({ fogged = function() return true end })
	local st = stackLines(printed)
	local k = H.CampRead.Known(sp)
	check("unseen: stack read unseen, record 3 pulled + a set by the rules", field(st[1], "res") == "unseen" and k.n == 6 and k.src == "rules", tostring(st[1]) .. " " .. k.n)
end

-- Switched off: the same minute's read as a shadow, and no stack.
do
	local printed = rowRun({ off = true })
	local c = choices(printed, "stack")
	check("off: one shadow line, wanted, go=0 why=off", #c == 1 and field(c[1], "src") == "shadow" and field(c[1], "want") == "1" and field(c[1], "why") == "off", c[1])
	check("off: no stack", #stackLines(printed) == 0, stackLines(printed)[1])
end

finish()
