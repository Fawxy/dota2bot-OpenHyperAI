dofile(HARNESS_DIR .. "/lane_world.lua")
-- The camp take's shadow (camp_take.ts, slice oha-camp-take-shadow): the rule as a pure function, then the shadow's lines in a lane world.
local Lane = require("bots/ts_libs/dota/index").Lane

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

LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
local CT = require("bots/FunLib/humaniser/camp_take")

-- A stacked small camp 1,200 from a full-HP 700 HP core at 325 speed: a walk of 1200 / 325 x 1.5 = 5.5 s each way, a clear of 10 s
-- (away 21.1 s) losing 15% of max HP (26 gold at 0.25), 6 neutrals of 17.5 gold: 105 - 26 = 79 net with nothing missed.
local function inputs(o)
	local i = { n = 6, strongAt = 6, dist = 1200, creeps = 0, hpShare = 1, maxHP = 700, moveSpeed = 325, planSecs = 10, planHP = 0.15, gold = 17.5 }
	for k, v in pairs(o or {}) do i[k] = v end
	return i
end
local function missing(n, gold) return function() return { n = n, gold = gold, fc = true, hz = 20 } end end
local none = missing(0, 0)

do -- the go case, and what the rule asks the forecast
	local asked
	local v = CT.Rule(inputs(), function(away) asked = away return { n = 0, gold = 0, fc = true, hz = away } end)
	check("go: a stacked near camp, quiet, healthy, paying over the bar", v.go and v.why == "off", v.why)
	check("go: the forecast is asked for twice the walk plus the clear", math.abs(asked - (2 * 1200 / 325 * 1.5 + 10)) < 1e-6, asked)
	check("go: the net is the camp's gold less the HP term", math.abs(v.net - (105 - 0.25 * 0.15 * 700)) < 1e-6, v.net)
end

-- Each control changes one input of the go case and fails for its own reason; the go case passes without the change.
do
	local v = CT.Rule(inputs({ creeps = 1 }), none)
	check("control quiet: an enemy lane creep in range", not v.go and v.why == "quiet", v.why)
	v = CT.Rule(inputs({ n = 3 }), none)
	check("control record: under the bar", not v.go and v.why == "weak", v.why)
	check("control record: no neutral at all is its own reason", CT.Rule(inputs({ n = 0 }), none).why == "stack")
	v = CT.Rule(inputs({ dist = 2000 }), none)
	check("control far: beyond the go's 1,800", not v.go and v.why == "far", v.why)
	v = CT.Rule(inputs({ hpShare = 0.5 }), none)
	check("control hp: 0.5 less the clear's 0.15 is under 0.4", not v.go and v.why == "hp", v.why)
	v = CT.Rule(inputs(), missing(4, 158))
	check("control price: four lane creeps dying while away cost more than the camp", not v.go and v.why == "price" and v.net < 30, v.why .. " " .. v.net)
end

do -- the price reads the forecast at the hero's own away: walking farther costs the next wave
	local function wave(away) if away > 25 then return { n = 4, gold = 158, fc = true, hz = away } end return { n = 0, gold = 0, fc = true, hz = away } end
	check("away: 1,200 away is back before the wave", CT.Rule(inputs({ dist = 1200 }), wave).go)
	local v = CT.Rule(inputs({ dist = 1700 }), wave)
	check("away: 1,700 away is not, and only the price says so", not v.go and v.why == "price", v.why)
end

do -- the stack-free answer sets only the record's bar aside
	local v = CT.Rule(inputs({ n = 3, gold = 40 }), none)
	check("go1: an unstacked camp passing every other bar would go with the bar set aside, and `go` says weak", v.go1 and v.why1 == "ok" and not v.go and v.why == "weak", v.why1 .. " " .. v.why)
	v = CT.Rule(inputs({ n = 3, gold = 40, creeps = 1 }), none)
	check("go1: an enemy creep in range fails it for its own reason", not v.go1 and v.why1 == "quiet" and v.why == "weak", v.why1)
	v = CT.Rule(inputs({ n = 3, gold = 40, dist = 2000 }), none)
	check("go1: the distance bar is kept", not v.go1 and v.why1 == "far")
	check("go1: with the camp's gold at 17.5 three neutrals do not pay, and the price says so", CT.Rule(inputs({ n = 3 }), none).why1 == "price")
	v = CT.Rule(inputs({ n = 0 }), none)
	check("go1: an empty record is not a camp to take", not v.go1 and v.why1 == "stack")
	v = CT.Rule(inputs(), none)
	check("go1: a stacked camp passing everything agrees with go", v.go and v.go1)
end

do -- the first failing part names the verdict
	check("order: quiet before hp and price", CT.Rule(inputs({ creeps = 2, hpShare = 0.3 }), missing(4, 158)).why == "quiet")
	check("order: hp before price", CT.Rule(inputs({ hpShare = 0.3 }), missing(4, 158)).why == "hp")
end

do -- the wave answer: the same inputs, different only through the three fitted numbers and the dropped stack bar
	local function inp(o) local i = inputs(o) i.wv = (o and o.wv) or 2 return i end
	local plain = CT.Rule(inp({ n = 3, gold = 40, wv = 0 }), none)
	local v = CT.Rule(inp({ n = 3, gold = 40 }), none)
	check("wave: with two of our creeps at the camp it applies, and an unstacked camp is not refused for its stack", v.gow and v.whyw == "ok" and v.why == "weak", v.whyw .. " " .. v.why)
	check("wave: the plain answers are exactly what they were", plain.go == v.go and plain.why == v.why and plain.go1 == v.go1 and plain.why1 == v.why1 and plain.net == v.net and plain.away == v.away and plain.missed.gold == v.missed.gold)
	check("wave: pay is 0.6 of the camp, the HP term half of the plain plan's, the clear 0.6 of its seconds",
		math.abs(v.payw - 0.6 * 3 * 40) < 1e-6 and math.abs(v.hpgw - 0.25 * 0.15 * 0.5 * 700) < 1e-6
			and math.abs(v.awayw - (2 * 1200 / 325 * 1.5 + 10 * 0.6)) < 1e-6, v.payw .. " " .. v.hpgw .. " " .. v.awayw)
	check("wave: net is the wave pay less the HP term when nothing is missed", math.abs(v.netw - (72 - 0.25 * 0.15 * 0.5 * 700)) < 1e-6, v.netw)
	v = CT.Rule(inp({ wv = 1 }), none)
	check("wave: one creep is not a wave", not v.gow and v.whyw == "nowave")
	v = CT.Rule(inp({ wv = 0 }), none)
	check("wave: none is not a wave either, and the plain answer is untouched", not v.gow and v.whyw == "nowave" and v.go)
	v = CT.Rule(inputs(), none)
	check("wave: inputs with no count (before the field) read as no wave", not v.gow and v.whyw == "nowave")
	local three = { n = 6, gold = 40, planHP = 0.7 }
	check("wave: a clear losing 0.7 of max HP fails the plain rule's HP bar, and the wave's half of it (0.35) passes", CT.Rule(inp(three), none).whyw == "ok" and CT.Rule(inputs(three), none).why1 == "hp")
	v = CT.Rule(inp({ n = 3, gold = 30, creeps = 1 }), none)
	check("wave: the quiet bar is kept", not v.gow and v.whyw == "quiet")
	v = CT.Rule(inp({ dist = 2000 }), none)
	check("wave: the distance bar is kept", not v.gow and v.whyw == "far")
	v = CT.Rule(inp({ n = 0 }), none)
	check("wave: an empty record is not a camp", not v.gow and v.whyw == "stack")
	v = CT.Rule(inp({ n = 3, gold = 17.5 }), none)
	check("wave: 0.6 of three small neutrals' gold is under the bar", not v.gow and v.whyw == "price", v.whyw .. " " .. v.netw)
	local asked = {}
	CT.Rule(inp(), function(away) table.insert(asked, away) return { n = 0, gold = 0, fc = true, hz = away } end)
	check("wave: the forecast is asked again at the wave's shorter away", #asked == 2 and asked[2] < asked[1], #asked)
	asked = {}
	CT.Rule(inp({ wv = 0 }), function(away) table.insert(asked, away) return { n = 0, gold = 0, fc = true, hz = away } end)
	check("wave: with no wave it is asked once", #asked == 1)
end

-- The shadow in a lane world: the bot lane runs along y = -5000; a small camp 1,265 from the core, a large one 3,000 away.
local function world()
	LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	CURRENT_TEAM = 2
	T = 300
	local function spawner(x, ty)
		return { team = 2, type = ty, location = Vector(x, -5400, 0), min = Vector(x - 150, -5550, 0), max = Vector(x + 150, -5250, 0), speed = 0 }
	end
	SPAWNERS = { spawner(1200, "small"), spawner(3000, "large") }
	require("bots/FunLib/humaniser/camps").ResetCache()
	local CR = require("bots/FunLib/humaniser/camp_read")
	CR.ResetCache()
	local CC = require("bots/FunLib/humaniser/camp_clear")
	CC.ResetCache()
	local C = require("bots/FunLib/humaniser/camp_take")
	C.ResetCache()
	local core = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, -5000), hp = 700, maxhp = 700 })
	core.pos, core.lane = 1, Lane.Bot
	return { C = C, CR = CR, core = core }
end

do
	local w = world()
	local out = capture(function() w.C.Shadow(w.core) end)
	local ch = lines(out, "kind=camptake")
	check("shadow: the camp within 2,400 is priced, the one 3,000 away is not", #ch == 1 and field(ch[1], "ctidx") == "1", table.concat(ch, " | "))
	check("shadow: a camp the rules filled but nobody saw is `weak` at its record's 3 and carries every part of the price",
		field(ch[1], "why") == "weak" and field(ch[1], "ctn") == "3" and field(ch[1], "ctsrc") == "rules" and field(ch[1], "src") == "shadow"
			and tonumber(field(ch[1], "ctgold")) == 17.5 and field(ch[1], "ctdist") == "1265" and field(ch[1], "ctnet") ~= nil and field(ch[1], "go") == "0", ch[1])

	T = T + 0.2
	out = capture(function() w.C.Shadow(w.core) end)
	check("shadow: a second read inside the interval writes nothing", #lines(out, "kind=camptake") == 0)
	T = T + 1.1
	out = capture(function() w.C.Shadow(w.core) end)
	check("shadow: the same answer is not written again", #lines(out, "kind=camptake") == 0)

	w.CR.NoteStack(require("bots/FunLib/humaniser/camps").Spawners()[1], {}, 6)
	T = T + 1.1
	out = capture(function() w.C.Shadow(w.core) end)
	ch = lines(out, "kind=camptake")
	check("shadow: a record at the bar changes the answer, and it is written", #ch == 1 and field(ch[1], "ctstrong") == "1" and field(ch[1], "why") ~= "weak", table.concat(ch, " | "))

	MakeCreep({ team = 3, x = 500, y = -5000, hp = 500, name = "npc_dota_creep_badguys_melee" })
	T = T + 1.1
	out = capture(function() w.C.Shadow(w.core) end)
	ch = lines(out, "kind=camptake")
	check("shadow: an enemy lane creep within 1,200 is the new `why`", #ch == 1 and field(ch[1], "why") == "quiet" and field(ch[1], "ctq") == "1", table.concat(ch, " | "))
end

do -- Peek writes nothing: a first Known after minutes of Peeks is what a world with no Peek answers, age included
	local function known(peek)
		local w = world()
		local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
		if peek == "peek" then for t = 130, 400, 30 do T = t w.CR.Peek(sp) end end
		if peek == "known" then for t = 130, 400, 30 do T = t w.CR.Known(sp) end end
		T = 420
		local k = w.CR.Known(sp)
		return k.n .. "/" .. k.src .. "/" .. k.age .. "/" .. k.held
	end
	check("peek: Known after Peeks equals Known in a world with none", known("peek") == known("none"), known("peek") .. " vs " .. known("none"))
	check("control: Known itself creates the record, so its age differs", known("known") ~= known("none"), known("known"))
	local w = world()
	local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
	T = 300
	local p = w.CR.Peek(sp)
	check("peek: a camp with no record answers the spawn rule's set", p.n == 3 and p.src == "rules", p.n .. p.src)
end

do -- a hero that dies, leaves reach or ends its laning logs the same answer again on its return
	local w = world()
	local function n() return #lines(capture(function() w.C.Shadow(w.core) end), "kind=camptake") end
	check("return: the first read writes", n() == 1)
	T = T + 1.1
	w.core.alive = false
	n()
	w.core.alive = true
	T = T + 1.1
	check("return: after a death the same answer is written again", n() == 1)
	T = T + 1.1
	w.core.loc = Vector(0, 5000)
	check("return: out of reach nothing is written", n() == 0)
	T = T + 1.1
	w.core.loc = Vector(0, -5000)
	check("return: back in reach the camp is written again", n() == 1)
end

do -- a line is written when the stack-free answer changes though go and why do not
	local w = world()
	w.core.level = 10
	w.C.SETTINGS.MinNet = -1000
	local function read() T = T + 1.1 return lines(capture(function() w.C.Shadow(w.core) end), "kind=camptake") end
	local ch = read()
	check("go1 line: an unstacked camp passing every other bar is written ctgo1=1 with why=weak", #ch == 1 and field(ch[1], "why") == "weak" and field(ch[1], "ctgo1") == "1" and field(ch[1], "ctwhy1") == "ok", table.concat(ch, " | "))
	check("go1 line: unchanged, nothing", #read() == 0)
	MakeCreep({ team = 3, x = 500, y = -5000, hp = 500, name = "npc_dota_creep_badguys_melee" })
	ch = read()
	check("go1 line: an enemy lane creep in range changes ctwhy1 to quiet while why stays weak", #ch == 1 and field(ch[1], "why") == "weak" and field(ch[1], "ctgo1") == "0" and field(ch[1], "ctwhy1") == "quiet", table.concat(ch, " | "))
	w.core.loc = Vector(-1000, -5000)
	ch = read()
	check("go1 line: ctwhy1 alone changing (quiet to far; go1 0, why weak both) writes a line", #ch == 1 and field(ch[1], "ctwhy1") == "far" and field(ch[1], "why") == "weak" and field(ch[1], "ctgo1") == "0", table.concat(ch, " | "))
end

do -- the camps in reach of a point, nearest first
	local w = world()
	local near = w.CR.InReach(Vector(0, -5000), 2400)
	check("in reach: only the camp inside 2,400", #near == 1 and near[1].spawner.idx == 1, #near)
	local both = w.CR.InReach(Vector(0, -5000), 4000)
	check("in reach: both within 4,000, the nearer first", #both == 2 and both[1].spawner.idx == 1 and both[1].dist < both[2].dist)
	check("in reach: the distance is to the box centre", math.abs(both[1].dist - math.sqrt(1200 ^ 2 + 400 ^ 2)) < 1e-6, both[1].dist)
end

do -- the shadow alone writes no ev=arb line (the held share of hlog's held.js reads it as our code's hold)
	local w = world()
	local out = capture(function() w.C.Shadow(w.core) T = T + 1.1 w.C.Shadow(w.core) end)
	check("shadow: a camptake line was written", #lines(out, "kind=camptake") == 1)
	check("shadow: no ev=arb line", #lines(out, "ev=arb") == 0, table.concat(lines(out, "ev=arb"), " | "))
end

do -- who is read: a support, a dead hero and a hero past the laning stage are not
	local w = world()
	w.core.pos = 5
	check("shadow: a support is not read", #lines(capture(function() w.C.Shadow(w.core) end), "kind=camptake") == 0)
	w = world()
	w.core.alive = false
	check("shadow: a dead core is not read", #lines(capture(function() w.C.Shadow(w.core) end), "kind=camptake") == 0)
	w = world()
	LANING = false
	check("shadow: a core out of the laning stage is not read", #lines(capture(function() w.C.Shadow(w.core) end), "kind=camptake") == 0)
	LANING = nil
end

do -- the wave count at a camp and the shadow's lines for it
	local w = world()
	local sp = require("bots/FunLib/humaniser/camps").Spawners()[1]
	local function read() T = T + 1.1 return lines(capture(function() w.C.Shadow(w.core) end), "kind=camptake") end
	local first = read()
	check("wave line: no creeps at the camp, the line says so", #first == 1 and field(first[1], "ctwv") == "0" and field(first[1], "ctwe") == "0" and field(first[1], "ctwhyw") == "nowave" and field(first[1], "ctgow") == "0", first[1])
	check("wave line: no pull on the camp, no ctpull", field(first[1], "ctpull") == nil)
	MakeCreep({ team = 2, x = 1200, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	check("wave count: one of ours is not a wave and writes nothing", #read() == 0)
	MakeCreep({ team = 2, x = 1300, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	MakeCreep({ team = 3, x = 1000, y = -5400, hp = 500, name = "npc_dota_creep_badguys_melee" })
	MakeCreep({ team = 2, x = 2400, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	local ch = read()
	local wc = w.CR.WaveAt(sp)
	check("wave count: the creeps within 700 of the box centre, ours and theirs apart; the one 1,200 off is not counted", wc.own == 2 and wc.foe == 1, wc.own .. "/" .. wc.foe)
	check("wave line: two of ours at the camp is written once, ctwv 2 and ctwe 1", #ch == 1 and field(ch[1], "ctwv") == "2" and field(ch[1], "ctwe") == "1" and field(ch[1], "ctwhyw") ~= "nowave", ch[1])
	MakeCreep({ team = 2, x = 1250, y = -5250, hp = 500, name = "npc_dota_creep_goodguys_ranged" })
	check("wave line: a third creep changes the count, not the answer, so nothing is written", #read() == 0)
	MakeCreep({ team = 2, x = 1200, y = -5400, hp = 500, name = "npc_dota_neutral_kobold" })
	T = T + 1.1
	check("wave count: a neutral at the camp is not a lane creep", w.CR.WaveAt(sp).own == 3)
	-- A pull of ours holds the camp: the decider writes its row on the claim, and the line says so when it is written.
	require("bots/FunLib/humaniser/claims").Take("camp:" .. sp.idx, { pid = 3, row = "pull" })
	w.core.loc = Vector(-1000, -5000)
	ch = read()
	check("wave line: ctpull names the row holding the camp's claim", #ch == 1 and field(ch[1], "ctpull") == "pull", table.concat(ch, " | "))
	require("bots/FunLib/humaniser/claims").ResetCache()
end

do -- the line rate: a wave coming and going writes at its answer's changes, not at each creep
	local w = world()
	local function read() T = T + 1.1 return #lines(capture(function() w.C.Shadow(w.core) end), "kind=camptake") end
	read()
	local crs = {}
	for k = 1, 4 do crs[k] = MakeCreep({ team = 2, x = 1200 + k * 10, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" }) end
	local n = read()
	for k = 4, 3, -1 do RemoveCreep(crs[k]) n = n + read() end
	check("wave rate: four creeps arriving and two dying (the wave staying at 2 or more) write one line", n == 1, n)
	RemoveCreep(crs[2])
	check("wave rate: falling under two writes one", read() == 1)
	check("wave rate: and then nothing", read() == 0)
end

do -- the frame's census: one scan of each list for every asker, a new one when the clock moves, and their unseen creeps are not counted
	local w = world()
	local sps = require("bots/FunLib/humaniser/camps").Spawners()
	MakeCreep({ team = 2, x = 1200, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	MakeCreep({ team = 3, x = 1100, y = -5300, hp = 500, name = "npc_dota_creep_badguys_melee" })
	MakeCreep({ team = 3, x = 1150, y = -5350, hp = 500, name = "npc_dota_creep_badguys_melee" }).unseen = true
	local UT = require("bots/ts_libs/dota/index").UnitType
	GETUNITLIST_CALLS = {}
	T = T + 1
	local a, b = w.CR.WaveAt(sps[1]), w.CR.WaveAt(sps[2])
	check("census: two askers in a frame scan each list once", GETUNITLIST_CALLS[UT.AlliedCreeps] == 1 and GETUNITLIST_CALLS[UT.EnemyCreeps] == 1, tostring(GETUNITLIST_CALLS[UT.AlliedCreeps]) .. "/" .. tostring(GETUNITLIST_CALLS[UT.EnemyCreeps]))
	check("census: one of ours and one seen creep of theirs at the near camp, none at the far one; the unseen one is left out", a.own == 1 and a.foe == 1 and b.own == 0 and b.foe == 0, a.own .. "/" .. a.foe)
	MakeCreep({ team = 2, x = 1250, y = -5300, hp = 500, name = "npc_dota_creep_goodguys_melee" })
	check("census: the same frame answers from its scan, not a new one", w.CR.WaveAt(sps[1]).own == 1)
	T = T + 0.1
	check("census: a later frame scans again and sees the creep that came", w.CR.WaveAt(sps[1]).own == 2 and GETUNITLIST_CALLS[UT.AlliedCreeps] == 2, GETUNITLIST_CALLS[UT.AlliedCreeps])
end

finish()
