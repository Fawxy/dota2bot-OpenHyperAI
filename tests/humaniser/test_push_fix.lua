dofile(HARNESS_DIR .. "/lane_world.lua")
-- Stock push mode's lane pick under Ours.Push (push_fix.ts): the pick as a pure rule, then LaneFor in a lane world (each lane's
-- Dire tier 1 at x 2,800; the lanes at y 5,000, 0, -5,000), its line and its shadow.
local dota = require("bots/ts_libs/dota/index")
local Lane = dota.Lane
-- The activity constants are the game's globals (BotScriptEnums compiles to its members); push_fix reads them at load.
ACTIVITY_RUN, ACTIVITY_ATTACK, ACTIVITY_ATTACK2, ACTIVITY_ATTACK_EVENT = 1502, 1503, 1504, 1505

local function capture(fn)
	local printed, old = {}, print
	print = function(s) table.insert(printed, tostring(s)) end
	local ok, err = pcall(fn)
	print = old
	if not ok then error(err, 0) end
	local r = {}
	for _, l in ipairs(printed) do if l:find("kind=push_lane", 1, true) then table.insert(r, l) end end
	return r
end
local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

-- The rule: the lowest wave-to-tower plus hero-to-wave; the current lane kept within 1,000 of the best; a lane with no score skipped.
do
	LaneFresh({ Enable = true })
	local PF = require("bots/FunLib/humaniser/push_fix")
	local function rd(lane, score) return { lane = lane, name = "x", foes = 0, ours = 1, score = score } end
	local r = { rd(Lane.Top, 6000), rd(Lane.Mid, 2800), rd(Lane.Bot, 9000) }
	check("pick: the lowest score", PF.Pick(r, nil).lane == Lane.Mid and PF.Pick(r, nil).why == "best")
	check("pick: the lane held kept within Stick of the best", PF.Pick({ rd(Lane.Top, 3500), rd(Lane.Mid, 2800) }, Lane.Top).lane == Lane.Top
		and PF.Pick({ rd(Lane.Top, 3500), rd(Lane.Mid, 2800) }, Lane.Top).why == "stick")
	check("pick: left once another is better by more than Stick", PF.Pick({ rd(Lane.Top, 4000), rd(Lane.Mid, 2800) }, Lane.Top).lane == Lane.Mid)
	check("pick: a held lane with no score is left", PF.Pick({ rd(Lane.Top, nil), rd(Lane.Mid, 9000) }, Lane.Top).lane == Lane.Mid)
	local none = PF.Pick({ rd(Lane.Top, nil), rd(Lane.Mid, nil), rd(Lane.Bot, nil) }, Lane.Top)
	check("pick: no lane scored, none (stock's own choice)", none.lane == nil and none.why == "none")
end

function GetOpposingTeam() return CURRENT_TEAM == 2 and 3 or 2 end

-- Radiant's fronts: top at x 2,100 (700 from the tower), mid and bot at x 0 (2,800 from theirs).
local function world(on)
	LaneFresh({ Enable = true }, { telemetry = { Enable = true } })
	package.loaded["bots/FunLib/custom_loader"].Ours.Push = on
	for _, t in pairs(TOWERS_W[3]) do t.IsInvulnerable = function() return false end end
	LANE_FRONT[2] = { [Lane.Top] = 0.65, [Lane.Mid] = 0.5, [Lane.Bot] = 0.5 }
	T = 900
	local PF = require("bots/FunLib/humaniser/push_fix")
	local bot = MakeUnit({ pid = 1, team = 2, bot = true, loc = Vector(0, 0) })
	return PF, bot
end

do -- a hero at mid's wave pushes mid, not the top wave at the tower 5,400 away; walked up to top's wave, it pushes top
	local PF, bot = world(true)
	local got
	local l = capture(function() got = PF.LaneFor(bot) end)
	check("lane: the hero's own walk weighs: mid (2,800 + 0) over top (700 + 5,423)", got == Lane.Mid and #l == 1 and field(l[1], "go") == "1"
		and field(l[1], "src") == "own" and field(l[1], "lane") == tostring(Lane.Mid), table.concat(l, " | "))
	check("lane: the line carries each lane's read", (field(l[1], "pls") or ""):find("top:700/5423/0/1", 1, true) ~= nil, l[1])
	l = capture(function() got = PF.LaneFor(bot) end)
	check("lane: inside the second the memo answers, no new line", got == Lane.Mid and #l == 0)
	bot.loc = Vector(0, 4500)
	T = 901
	l = capture(function() got = PF.LaneFor(bot) end)
	check("lane: near top's wave, top (700 + 2,159) over mid (2,800 + 4,500), one line for the change", got == Lane.Top and #l == 1, table.concat(l, " | "))
end

do -- two visible enemy heroes at top's wave against the hero alone there: top is skipped
	local PF, bot = world(true)
	bot.loc = Vector(0, 4500)
	MakeUnit({ pid = 6, team = 3, bot = true, loc = Vector(2100, 5000) })
	MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(2200, 5000) })
	local got
	capture(function() got = PF.LaneFor(bot) end)
	check("safety: outnumbered at top's wave, mid instead", got == Lane.Mid)
end

do -- switched off: stock's own lane (nil), the pick logged as a shadow
	local PF, bot = world(false)
	local got
	local l = capture(function() got = PF.LaneFor(bot) end)
	check("off: nil (stock's), one shadow line with the pick", got == nil and #l == 1 and field(l[1], "src") == "shadow" and field(l[1], "go") == "0"
		and field(l[1], "why") == "off" and field(l[1], "lane") == tostring(Lane.Mid), table.concat(l, " | "))
end

-- PushThink's busy gate under the switch: running is not busy; attacking and a queued action are.
do
	local PF, bot = world(true)
	bot.GetAnimActivity = function() return ACTIVITY_RUN end
	check("busy: a running hero is asked again", not PF.Busy(bot) and PF.Running(bot))
	bot.GetAnimActivity = function() return ACTIVITY_ATTACK end
	check("busy: an attack under way is busy", PF.Busy(bot))
	bot.GetAnimActivity = function() return 0 end
	bot.queued = 1
	check("busy: a queued action is busy", PF.Busy(bot))
end

finish()
