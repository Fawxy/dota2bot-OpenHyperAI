dofile(HARNESS_DIR .. "/lane_world.lua")
-- The fight join (fight_join.ts, Ours.FightJoin): a bot walks in to an ally's sustained fight that Valve's attack cannot see, through
-- mode_attack_generic's GetDesire and Think on the join window only.
local dota = require("bots/ts_libs/dota/index")
local ATTACK, LANING, RETREAT = dota.BotMode.Attack, dota.BotMode.Laning, dota.BotMode.Retreat

local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end
local function only(all, pat) local r = {} for _, l in ipairs(all) do if l:find(pat, 1, true) then table.insert(r, l) end end return r end

local FJ, DR, lines, danger
-- Radiant (team 2) on the bot lane. The ally A trades with Dire's E at (0, 0); the bot B, ranged (550), stands `o.d` west of E
-- (1,200: 2.0 s to stand in range at 300). `o.human`: A is a human. `o.on`: the switch. `danger(bot, place)` stands in for the
-- danger read (safe everywhere, no tower) unless `o.realDanger`.
local function world(o)
	o = o or {}
	LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	package.loaded["bots/FunLib/custom_loader"].Ours.FightJoin = o.on ~= false
	CURRENT_TEAM, T = 2, 300
	TOWERS_W[2], TOWERS_W[3] = {}, {}
	FJ = require("bots/FunLib/humaniser/fight_join")
	FJ.ResetCache()
	DR = require("bots/FunLib/humaniser/danger_read")
	DR.ResetCache()
	danger = function() return { cls = "safe", etw = 0 } end
	if not o.realDanger then DR.At = function(bot, place) return danger(bot, place) end end
	lines = {}
	require("bots/FunLib/humaniser/telemetry").SetSink(function(l) table.insert(lines, l) end)
	local e = MakeUnit({ pid = 7, team = 3, bot = true, loc = Vector(0, 0), hp = 600, maxhp = 600 })
	-- What the danger read asks of an enemy hero (as test_danger_read's foes): 10 damage a second, no disables.
	e.GetStunDuration = function() return 0 end
	e.GetSlowDuration = function() return 0 end
	e.GetEstimatedDamageToTarget = function(_, _, _, s) return 10 * s end
	local a = MakeUnit({ pid = 0, team = 2, bot = not o.human, loc = Vector(-300, 0), hp = 600, maxhp = 600 })
	a.mode = LANING
	local b = MakeUnit({ pid = 4, team = 2, bot = true, loc = Vector(-(o.d or 1200), 0), hp = 500, maxhp = 500 })
	b.mode, b.range = LANING, 550
	b.pings = {}
	b.ActionImmediate_Ping = function(self, x, y) table.insert(self.pings, { x = x, y = y }) end
	return { e = e, a = a, b = b }
end

-- A's spell hits E now (no right-click, so no attack target either way). The damage flag stays up for 1 s.
local function trade(w) w.e.heroHitAt, w.e.heroHitBy = T, w.a.pid end
local function tick(dt) T = T + (dt or 1) end
-- A fight: A hits E at 0 s and 1 s; `ask` is called at 0, 1 and 1.6 s (seen trading 1.6 s apart: a fight). Returns the last answer.
local function fight(w, ask)
	trade(w) ask() tick(1) trade(w) ask() tick(0.6)
	return ask()
end

do -- a one-second poke is not a fight: no join, and no line
	local w = world({ human = true })
	trade(w)
	local any = false
	for _ = 1, 6 do any = any or FJ.Desire(w.b) ~= nil tick(0.3) end
	check("poke: one hit (its flag up 1 s) is not a join", not any)
	check("poke: no line", #only(lines, "kind=join") == 0, table.concat(lines, " | "))
end

do -- a human's spell fight: the bot 1,200 away joins, pings once, aims and attacks
	local w = world({ human = true })
	local d = fight(w, function() return FJ.Desire(w.b) end)
	check("join: the desire beats team roam's 0.72 and stays under the decider's hard 0.98", d ~= nil and d > 0.72 and d < 0.98, d)
	local go = only(lines, "kind=join")
	check("join: one go line naming E and the human ally", #go == 1 and field(go[1], "go") == "1" and field(go[1], "jt") == "7"
		and field(go[1], "ja") == "0" and field(go[1], "jh") == "1", table.concat(go, " | "))
	check("join: one ping, on E", #w.b.pings == 1 and w.b.pings[1].x == 0 and field(go[1], "png") == "1")
	w.b.mode = ATTACK
	FJ.Think(w.b)
	local atk = ActionsOf(w.b.pid, "AttackUnit")
	check("think: Valve's target is E for OHA's spells, and an attack on E", w.b.setTarget == w.e and #atk == 1 and atk[1].args[1] == w.e)
	w.b.target = w.e
	FJ.Think(w.b)
	check("think: no second order over the attack already on E", #ActionsOf(w.b.pid, "AttackUnit") == 1)
	w.b.casting, w.b.target = {}, nil
	FJ.Think(w.b)
	check("think: no order over a cast", #ActionsOf(w.b.pid, "AttackUnit") == 1)
end

do -- B's own hits keep the join after A stops; it ends 3 s after the last exchange flag, once, and is not started again on E
	local w = world({ human = true })
	check("end: joined", fight(w, function() return FJ.Desire(w.b) end) ~= nil)
	w.b.mode = ATTACK
	tick(1)
	w.e.heroHitAt, w.e.heroHitBy = T, w.b.pid
	-- B's swing at E, read as the join's hit (E's damage flags read false on an enemy handle live).
	w.b.target, w.b.lastAttack = w.e, T
	local lastHit = T
	check("end: B's own hits keep it after A stops", FJ.Desire(w.b) ~= nil)
	w.b.target = nil
	local handed
	for _ = 1, 30 do
		tick(0.3)
		if FJ.Desire(w.b) == nil then handed = T break end
	end
	check("end: handed back 3 to 4.3 s after the last hit (its flag up 1 s, then the 3 s window)", handed ~= nil and handed - lastHit > 3 and handed - lastHit <= 4.3, handed and handed - lastHit)
	local fin = only(lines, "ev=join ")
	check("end: one result line, over, with B's hit", #fin == 1 and field(fin[1], "why") == "over" and field(fin[1], "hit") == "1", table.concat(fin, " | "))
	check("end: not started again on E inside the same slot", fight(w, function() return FJ.Desire(w.b) end) == nil)
	tick(3.5)
	check("end: a new fight after the slot closed is joined", fight(w, function() return FJ.Desire(w.b) end) ~= nil)
end

do -- the join is lost to another mode: one result line, not a new go every round
	local w = world({ human = true })
	fight(w, function() return FJ.Desire(w.b) end)
	w.b.mode = LANING
	tick(0.6)
	check("lost: another mode won the last choice, handed back", FJ.Desire(w.b) == nil)
	tick(0.3) trade(w)
	check("lost: not started again while the fight goes on", FJ.Desire(w.b) == nil)
	local fin = only(lines, "ev=join ")
	check("lost: one result line, lost; one go line", #fin == 1 and field(fin[1], "why") == "lost" and #only(lines, "go=1") == 1)
end

do -- a join held past the 3 s gap, then lost: the gap runs from the loss, so it is not started again at once
	local w = world({ human = true })
	fight(w, function() return FJ.Desire(w.b) end)
	w.b.mode = ATTACK
	local held = true
	for _ = 1, 14 do tick(0.3) trade(w) held = held and FJ.Desire(w.b) ~= nil end
	check("held 4 s: the join holds throughout", held)
	w.b.mode = LANING
	tick(0.3) trade(w)
	check("held 4 s, lost: handed back", FJ.Desire(w.b) == nil)
	tick(0.3) trade(w)
	check("held 4 s, lost: not started again 0.3 s later", FJ.Desire(w.b) == nil and #only(lines, "go=1") == 1, #only(lines, "go=1"))
end

do -- the checks at the fight's place and on B
	local cases = {
		{ "tower: the spot beside E is under their tower", function() danger = function(_, p) return { cls = "safe", etw = p.x > -800 and 1 or 0 } end end, "tower" },
		{ "lethal there: the danger read is lethal at the spot", function() danger = function(_, p) return { cls = p.x > -800 and "lethal" or "safe", etw = 0 } end end, "lethal_there" },
		{ "lethal here: the danger read is lethal where B stands", function() danger = function() return { cls = "lethal", etw = 0 } end end, "lethal" },
		{ "hp: B under 40%", function(w) w.b.hp = 190 end, "hp" },
		{ "retreat: B retreating", function(w) w.b.mode = RETREAT end, "retreat" },
		{ "stock: Valve's attack already has E", function(w) w.b.mode, w.b.target = ATTACK, w.e end, "stock" },
		{ "hit: B in its own exchange with another hero", function(w) HeroHit(w.b, T + 1.6) end, "hit" },
		{ "busy: B channelling", function(w) w.b.channeling = true end, "busy" },
	}
	for _, c in ipairs(cases) do
		local w = world({ human = true })
		c[2](w)
		local d = fight(w, function() return FJ.Desire(w.b) end)
		local l = only(lines, "kind=join")
		check(c[1] .. ": no join, why=" .. c[3], d == nil and #l == 1 and field(l[1], "want") == "0" and field(l[1], "why") == c[3]
			and #w.b.pings == 0, table.concat(l, " | "))
	end
end

do -- too far to arrive in 3 s: a melee hero 1,200 away (3.3 s) is not offered the fight; at 900 (2.4 s) it is
	local w = world({ human = true })
	w.b.range = 150
	check("arrive: melee at 1,200 is not offered", fight(w, function() return FJ.Desire(w.b) end) == nil and #only(lines, "kind=join") == 0)
	w.b.loc = Vector(-900, 0)
	tick(0.3) trade(w)
	check("arrive: melee at 900 joins", FJ.Desire(w.b) ~= nil)
end

do -- two bots join the same fight: one ping between them, not two
	local w = world({ human = true })
	local c = MakeUnit({ pid = 3, team = 2, bot = true, loc = Vector(0, -1000), hp = 500, maxhp = 500 })
	c.mode, c.range, c.pings = LANING, 550, {}
	c.ActionImmediate_Ping = w.b.ActionImmediate_Ping
	local both
	fight(w, function() both = { FJ.Desire(w.b), FJ.Desire(c) } end)
	check("ping: both join", both[1] ~= nil and both[2] ~= nil)
	check("ping: one ping on E for the team", #w.b.pings + #c.pings == 1, #w.b.pings + #c.pings)
end

do -- an all-bot team: a bot ally's fight from laning is joined too, with no ping
	local w = world({ human = false })
	check("bots only: joined, no ping", fight(w, function() return FJ.Desire(w.b) end) ~= nil and #w.b.pings == 0)
end

do -- switch off: Desire never answers; the shadow logs the same situation, src=shadow
	local w = world({ human = true, on = false })
	local d
	fight(w, function() d = d or FJ.Desire(w.b) FJ.Shadow(w.b) end)
	check("off: no desire", d == nil)
	local l = only(lines, "kind=join")
	check("off: one shadow line, wanted, go=0 why=off, no ping", #l == 1 and field(l[1], "src") == "shadow" and field(l[1], "want") == "1"
		and field(l[1], "go") == "0" and field(l[1], "why") == "off" and #w.b.pings == 0, table.concat(l, " | "))
end

do -- the real danger read at the spot runs with telemetry off and answers this quiet world as safe: the join goes
	local w = world({ human = true, realDanger = true })
	require("bots/FunLib/humaniser/telemetry").Get().Enable = false
	local ok, d = pcall(fight, w, function() return FJ.Desire(w.b) end)
	check("danger read: answers at a place, the join goes", ok and d ~= nil, tostring(d) .. " " .. table.concat(lines, " | "))
end

do -- mode_attack_generic: Think is ours only from a GetDesire that joined, and is handed back (target cleared) at the GetDesire that ends it
	local w = world({ human = true })
	package.loaded["bots/FunLib/utils"] = { BuggyHeroesDueToValveTooLazy = {} }
	w.b.IsInvulnerable = function() return false end
	w.b.name = "npc_dota_hero_lina"
	local text = io.open(BOTS_ROOT .. "/bots/mode_attack_generic.lua", "r"):read("a")
	local env = setmetatable({ GetBot = function() return w.b end }, { __index = _G })
	assert(load(text, "mode_attack_generic", "t", env))()
	check("file: switch on, GetDesire is defined and Think is not", type(env.GetDesire) == "function" and env.Think == nil)
	check("file: no window, -1 (Valve's C++ attack desire) and Think stays Valve's", env.GetDesire() == -1 and env.Think == nil)
	-- The team's exchanges are read once a frame: the fight starts on the next one.
	tick(0.1)
	local d = fight(w, function() return env.GetDesire() end)
	check("file: a window, the join's desire and a Lua Think", d > 0 and type(env.Think) == "function", d)
	w.b.mode = ATTACK
	env.Think()
	check("file: its Think attacks E", #ActionsOf(w.b.pid, "AttackUnit") == 1)
	tick(5)
	check("file: the window gone, -1 and Think handed back", env.GetDesire() == -1 and env.Think == nil)
	check("file: Valve's target cleared at the hand-back", w.b.setTargets[#w.b.setTargets] == "nil")
	package.loaded["bots/FunLib/custom_loader"].Ours.FightJoin = false
	local env2 = setmetatable({ GetBot = function() return w.b end }, { __index = _G })
	assert(load(text, "mode_attack_generic", "t", env2))()
	check("file: switch off, neither GetDesire nor Think is defined (stock)", env2.GetDesire == nil and env2.Think == nil)
end

finish()
