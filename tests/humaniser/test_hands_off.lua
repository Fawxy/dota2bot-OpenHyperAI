dofile(HARNESS_DIR .. "/lane_world.lua")
-- Hands off (hands_off.ts, slice oha-hands-off): a support in Valve's laning attacking an enemy lane creep a lower-cell human teammate is
-- on keeps off it under a soft hold, stepping sideways, until the creep dies or the human leaves; bot cores are left to stock. The row
-- under the decider in a lane world.
local dota = require("bots/ts_libs/dota/index")
local Lane, FARM, LANING = dota.Lane, dota.BotMode.Farm, dota.BotMode.Laning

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

-- The bot lane runs along y = -5000 (x grows towards Dire). A Radiant pos 5 at (0, -5000) attacks a Dire melee creep 150 in front; the
-- teammate, a pos 1, stands 100 beside the creep. `o.human`: the pos 1 is a human (else a bot). `o.on`: the switch. `o.mate`: where it stands.
local function world(o)
	o = o or {}
	package.loaded["bots/FunLib/engine/tasks"] = nil
	local H = LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	package.loaded["bots/FunLib/custom_loader"].Ours.HandsOff = o.on ~= false
	-- Only this row: the rows above it are off so a test of this one is not a test of theirs.
	for _, k in ipairs({ "LaneCreeps", "CreepDeny", "SupportCreeps", "LaneHarass", "FarmLoop" }) do package.loaded["bots/FunLib/custom_loader"].Ours[k] = false end
	CURRENT_TEAM = 2
	T = o.t or 120
	require("bots/FunLib/humaniser/claims").ResetCache()
	local C = require("bots/FunLib/humaniser/hands_off")
	C.ResetCache()
	H.Decider.Reset()
	local creep = MakeCreep({ team = 3, x = 150, y = -5000, hp = 550 })
	local sup = MakeUnit({ pid = 4, team = 2, bot = true, loc = Vector(0, -5000), hp = 500, maxhp = 500 })
	sup.pos, sup.lane, sup.mode, sup.target = 5, Lane.Bot, LANING, creep
	local mate = MakeUnit({ pid = 0, team = 2, bot = not o.human, loc = o.mate or Vector(150, -4900), hp = 700, maxhp = 700 })
	mate.pos, mate.lane, mate.mode = 1, Lane.Bot, LANING
	return { H = H, C = C, sup = sup, mate = mate, creep = creep }
end

-- One decider round as mode_farm_generic wires it. Held: farm, and a move order clears the attack target (as the engine does) and walks
-- the hero at 300 a second. Not held: Valve's laning, which keeps (or takes again) the creep as its target.
local function frame(w, dt)
	local H, bot = w.H, w.sup
	dt = dt or 0.1
	local n0 = #ACTIONS
	w.desire = H.Decider.Host(bot, H.Chooser.Gate(bot, "farm", function() return 0 end))()
	if w.desire > 0 then
		bot.mode = FARM
		H.Decider.HostThink(bot, H.Chooser.HostThink(bot, "farm", function() return false end, function() return false end), function() return false end)()
	else
		bot.mode = LANING
		bot.target = w.creep.alive ~= false and w.creep.hp > 0 and w.creep or nil
	end
	for i = n0 + 1, #ACTIONS do
		local a = ACTIONS[i]
		if a.pid == bot.pid and a.kind == "MoveToLocation" then w.goal, bot.target = Vector(a.args[1].x, a.args[1].y), nil end
	end
	if w.goal ~= nil then
		local dx, dy = w.goal.x - bot.loc.x, w.goal.y - bot.loc.y
		local d = math.sqrt(dx * dx + dy * dy)
		local step = 300 * dt
		bot.loc = d <= step and Vector(w.goal.x, w.goal.y) or Vector(bot.loc.x + dx / d * step, bot.loc.y + dy / d * step)
	end
	T = T + dt
end
local function run(w, untilT) return capture(function() while T < untilT do frame(w) end end) end
local function kill(c) c.hp = 0 c.alive = false end
local function running(w) return require("bots/FunLib/humaniser/tasks").ForOurs.Running(w.sup) ~= nil end

do -- a human core beside the creep: the support is held off it and steps sideways
	local w = world({ human = true })
	local out = run(w, 120.5)
	local ch = lines(out, "kind=handsoff")
	check("begin: one line for the creep, go=1, the human 100 from it", #ch == 1 and field(ch[1], "go") == "1"
		and field(ch[1], "hofp") == "0" and field(ch[1], "hofd") == "100", table.concat(ch, " | "))
	check("begin: held under the farm host on the soft hold", running(w) and w.sup.mode == FARM and w.H.Decider.Soft(w.sup) and w.desire < w.H.Decider.HARD, w.desire)
	-- holdAt stands the hero where it is once within its 50 tolerance of the spot, so the last order is 150 to 200 across.
	check("step: a move across the lane (y), level with where it stood (x)", w.goal ~= nil and math.abs(w.goal.x) < 1 and math.abs(w.goal.y + 5000) >= 150 and math.abs(w.goal.y + 5000) <= 200,
		w.goal and (w.goal.x .. "," .. w.goal.y))
	check("claim: the hold's key is its own, so our core's creep row is never refused the creep",
		#require("bots/FunLib/humaniser/claims").ClaimsOn("creep:" .. field(ch[1], "hofc")) == 0)
end

do -- the latch: our own step clears the attack target; the hold stays until the creep dies, then the hero is stock's again
	local w = world({ human = true })
	run(w, 121.5)
	check("latch: a second on, the target cleared by the step, still held", running(w) and w.sup.target == nil and w.sup.mode == FARM)
	kill(w.creep)
	local out = run(w, 122)
	local ends = lines(out, "phase=end")
	check("end: the creep's death ends it ok, `died`, by another's hit (hofo=0)", #ends == 1 and field(ends[1], "why") == "ok" and field(ends[1], "hofw") == "died"
		and field(ends[1], "hofo") == "0", table.concat(ends, " | "))
	check("end: back to Valve's laning", not running(w) and w.sup.mode == LANING)
end

do -- the support's own shot, already out at the begin, takes the creep: the end says so
	local w = world({ human = true })
	run(w, 120.5)
	w.sup.lh = 1
	kill(w.creep)
	local ends = lines(run(w, 121), "phase=end")
	check("end: the support's last-hit count rose during the hold: hofo=1", #ends == 1 and field(ends[1], "hofw") == "died" and field(ends[1], "hofo") == "1", table.concat(ends, " | "))
end

do -- the backstop, and a creep held once is not offered again
	local w = world({ human = true })
	local out = run(w, 124)
	local ends = lines(out, "phase=end")
	check("backstop: 3 s on a creep that lives ends `backstop`", #ends == 1 and field(ends[1], "hofw") == "backstop", table.concat(ends, " | "))
	check("once: Valve takes the creep again and the row does not offer it a second time", not running(w) and #lines(out, "kind=handsoff") == 1 and w.sup.target == w.creep)
end

do -- the teammate leaving ends it
	local w = world({ human = true })
	run(w, 120.5)
	w.mate.loc = Vector(150, -4000)
	local ends = lines(run(w, 121), "phase=end")
	check("mate: a teammate 1,000 from the creep is no longer on it", #ends == 1 and field(ends[1], "hofw") == "mate", table.concat(ends, " | "))
end

do -- controls: stock plays
	local alone = world({ human = true, mate = Vector(150, -3500) })
	local out = run(alone, 121)
	check("control alone: the human 1,500 from the creep and not attacking it: no line, no hold", #lines(out, "kind=handsoff") == 0 and not running(alone) and alone.sup.target == alone.creep)
	local bot = world()
	out = run(bot, 121)
	check("control bot core: a bot core beside the creep is stock's lane: no line, no hold", #lines(out, "kind=handsoff") == 0 and not running(bot) and bot.sup.target == bot.creep)
	-- sanity2_smoke2 11:08: in a bots-only game a unit answered IsBot() false; the player read (IsPlayerBot) is what names a human.
	local odd = world()
	odd.mate.IsBot = function() return false end
	out = run(odd, 121)
	check("a bot core whose unit answers IsBot() false is still a bot: no line, no hold", #lines(out, "kind=handsoff") == 0 and not running(odd))
	local row = world({ mate = Vector(150, -3500) })
	require("bots/FunLib/humaniser/claims").Take("creep:" .. require("bots/FunLib/humaniser/telemetry").CreepId(row.creep), { pid = 0, k = "lh", rank = 60 })
	out = run(row, 121)
	check("control row claim: a bot core holding our creep row's claim is not read either", #lines(out, "kind=handsoff") == 0 and not running(row))
	local off = world({ human = true, on = false })
	out = run(off, 121)
	local ch = lines(out, "kind=handsoff")
	check("off: the shadow's line once, go=0 why=off src=shadow, and stock keeps attacking", #ch == 1 and field(ch[1], "go") == "0" and field(ch[1], "why") == "off"
		and field(ch[1], "src") == "shadow" and not running(off) and off.goal == nil and off.sup.target == off.creep, table.concat(ch, " | "))
end

do -- the side: away from the nearest enemy hero; never into an enemy tower's reach
	local w = world({ human = true })
	local e = MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(100, -4600), hp = 600, maxhp = 600 })
	e.alive = true
	run(w, 120.5)
	check("side: an enemy hero on the +y side: the step goes to -y", w.goal ~= nil and w.goal.y < -5000, w.goal and w.goal.y)
	-- An enemy hero on the +y side makes -y the first choice; a Dire tower whose reach plus 200 covers the -y spot turns it back to +y.
	local t = world({ human = true })
	MakeUnit({ pid = 8, team = 3, bot = true, loc = Vector(100, -4600), hp = 600, maxhp = 600 })
	local tw = setmetatable({ pid = -1, team = 3, bot = true, alive = true, hp = 1300, modifiers = {}, loc = Vector(0, -5200 - 844 - 150) }, { __index = getmetatable(TOWERS_W[3][next(TOWERS_W[3])]).__index })
	tw.GetUnitName = function() return "tower_t1" end
	tw.range, tw.hull, tw.dmg = 700, 144, 0
	TOWERS_W[3] = { tw }
	run(t, 120.5)
	check("tower: the -y side inside an enemy tower's reach plus 200: the step goes to +y", t.goal ~= nil and t.goal.y > -5000, t.goal and t.goal.y)
	-- The same enemy hero on +y, no tower, but the -y side is not passable: the step goes to +y.
	local np = world({ human = true })
	MakeUnit({ pid = 8, team = 3, bot = true, loc = Vector(100, -4600), hp = 600, maxhp = 600 })
	IMPASSABLE = function(v) return v.y < -5100 end
	run(np, 120.5)
	IMPASSABLE = nil
	check("passable: the -y side not passable: the step goes to +y", np.goal ~= nil and np.goal.y > -5000, np.goal and np.goal.y)
end

finish()
