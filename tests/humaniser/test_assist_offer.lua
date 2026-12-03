dofile(HARNESS_DIR .. "/lane_world.lua")
-- The assist shadow (assist_offer.ts, slice oha-assist-shadow): a partner attacking an enemy hero within a hero's reach, and the spell the hero could add.

local function field(line, k) return line and line:match(" " .. k .. "=(%S+)") end

local function spell(name, o)
	o = o or {}
	return {
		IsNull = function() return false end, GetName = function() return name end, GetLevel = function() return o.level or 1 end,
		IsHidden = function() return false end, IsPassive = function() return false end, IsUltimate = function() return false end,
		IsFullyCastable = function() return o.castable ~= false end, GetCooldownTimeRemaining = function() return o.cdLeft or 0 end, GetAbilityDamage = function() return o.dmg or 0 end,
		GetSpecialValueFloat = function() return 0 end, GetBehavior = function() return o.behavior or 8 end,
		GetCastRange = function() return o.range or 700 end, GetCastPoint = function() return 0.3 end,
		GetManaCost = function() return o.mana or 100 end, GetCooldown = function() return 8 end,
		GetTargetType = o.targetType and function() return o.targetType end or nil,
	}
end
local function nuke(o) o = o or {} o.dmg = o.dmg or 150 return spell(o.name or "test_nuke", o) end
local function disable(o) return spell("bane_nightmare", o) end
local function escape(o) o = o or {} o.behavior = 16 return spell("antimage_blink", o) end

local A, SpellReady, lines, H, P, E
-- H at the origin with 300 mana; P 300 from E; E `ed` from H; the partner attacks E.
local function world(o)
	o = o or {}
	LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = true } })
	CURRENT_TEAM, T = 2, 100
	A = require("bots/FunLib/humaniser/assist_offer")
	SpellReady = require("bots/FunLib/humaniser/spell_ready")
	A.ResetCache()
	lines = {}
	require("bots/FunLib/humaniser/telemetry").SetSink(function(l) table.insert(lines, l) end)
	local ed = o.ed or 600
	H = MakeUnit({ pid = 1, team = 2, loc = Vector(0, 0), hp = 100, maxhp = 100 })
	P = MakeUnit({ pid = 2, team = 2, loc = Vector(ed - 300, 0), hp = 100, maxhp = 100 })
	E = MakeUnit({ pid = 10, team = 3, loc = Vector(ed, 0), hp = 60, maxhp = 120 })
	H.mana, H.maxMana, H.pos, H.lane = o.mana or 300, 400, 1, 1
	H.abilities = o.abilities or { [0] = nuke({ range = 700 }) }
	P.target = E
end
local function step(dt) T = T + dt CURRENT_TEAM = 2 A.Shadow(H) end
local function run(secs) for _ = 1, math.floor(secs * 10 + 0.5) do step(0.1) end end
local function assists() local r = {} for _, l in ipairs(lines) do if l:find("kind=assist", 1, true) then table.insert(r, l) end end return r end

do -- the case: one line, with the pick and who is who
	world()
	run(1)
	local l = assists()
	check("case: one line", #l == 1, #l)
	local x = l[1]
	check("case: a shadow line that wants and goes nowhere", field(x, "src") == "shadow" and field(x, "go") == "0" and field(x, "want") == "1" and field(x, "why") == "off", x)
	check("case: the pick, its cost and damage", field(x, "asp") == "test_nuke" and field(x, "ask") == "d" and field(x, "asc") == "100" and field(x, "asd") == "150", x)
	check("case: partner and enemy", field(x, "apid") == "2" and field(x, "hep") == "10", x)
	check("case: distances and HP", field(x, "ahd") == "600" and field(x, "apd") == "300" and tonumber(field(x, "aehp")) == 0.5, x)
	check("case: heroes near and the spell list", field(x, "aen") == "1" and field(x, "aal") == "2" and field(x, "asl") == "test_nuke:d:100:0", x)
	check("case: mana left", field(x, "aov") == "200" and field(x, "aon") == "200", x)
end

do -- a slot writes once while held; after five seconds without, the next one writes again
	world()
	run(10)
	check("slot: held for ten seconds, one line", #assists() == 1, #assists())
	P.target = nil
	run(4.5)
	P.target = E
	run(1)
	check("slot: a gap under five seconds keeps the slot", #assists() == 1, #assists())
	P.target = nil
	run(5.2)
	P.target = E
	run(1)
	check("slot: after five seconds without, a second line", #assists() == 2, #assists())
	check("slot: it names its own opening", field(assists()[2], "slot") ~= field(assists()[1], "slot"))
end

do -- controls: no line
	local function none(name, setup, o)
		world(o)
		setup()
		run(8)
		check("control " .. name, #assists() == 0, #assists())
	end
	none("no ally attacking", function() P.target = nil end)
	none("the ally attacks a creep", function() P.target = MakeCreep({ team = 3, loc = Vector(500, 0), hp = 500, maxhp = 500 }) end)
	none("the enemy is unseen", function() E.CanBeSeen = function() return false end end)
	none("the enemy is an illusion", function() E.IsIllusion = function() return true end end)
	none("the enemy is 1,500 away", function() end, { ed = 1500 })
	none("not the laning phase", function() LANING = false end)
	none("the enemy is dead", function() E.alive = false end)
	none("the hero is dead", function() H.alive = false end)
	LANING = nil
	none("the partner is the hero itself", function() H.target = E P.target = nil end)
end

do -- no spell to add: the line is the close's, want=0, with what was missing
	local function missing(name, why, o, setup)
		world(o)
		if setup then setup() end
		run(2)
		check(name .. ": none while the situation holds", #assists() == 0)
		P.target = nil
		run(4.5)
		check(name .. ": none before the close", #assists() == 0)
		run(1)
		local l = assists()
		check(name .. ": one line at the close", #l == 1, #l)
		check(name .. ": want 0 and why " .. why, field(l[1], "want") == "0" and field(l[1], "why") == why, l[1])
		return l[1]
	end
	local x = missing("range", "range", { ed = 1000, abilities = { [0] = nuke({ range = 700 }) } })
	check("range: the gap is logged", field(x, "asl") == "test_nuke:d:100:300" and field(x, "asp") == nil, x)
	missing("mana", "mana", { mana = 50 })
	missing("nospell", "nospell", { abilities = {} })
	missing("only an escape", "nospell", { abilities = { [0] = escape() } })
	missing("only a disable on a disabled enemy", "disabled", { abilities = { [0] = disable() } }, function() E.IsStunned = function() return true end end)
end

do -- the pick
	world({ abilities = { [0] = nuke({ dmg = 400 }), [1] = disable({ mana = 80 }) } })
	run(1)
	local x = assists()[1]
	check("pick: a ready disable over a bigger nuke", field(x, "asp") == "bane_nightmare" and field(x, "ask") == "k" and field(x, "asd") == "0", x)
	world({ abilities = { [0] = nuke({ dmg = 400 }), [1] = disable({ mana = 80 }) } })
	E.IsStunned = function() return true end
	run(1)
	x = assists()[1]
	check("pick: the nuke when the enemy is stunned", field(x, "asp") == "test_nuke" and field(x, "adis") == "1", x)
	world({ abilities = { [0] = nuke({ dmg = 400 }), [1] = disable({ mana = 80 }) } })
	E.IsHexed = function() return true end
	run(1)
	check("pick: also when it is hexed", field(assists()[1], "asp") == "test_nuke")
	world({ abilities = { [0] = nuke({ dmg = 100 }), [1] = nuke({ name = "test_big", dmg = 300 }) } })
	run(1)
	check("pick: the most damage of two nukes", field(assists()[1], "asp") == "test_big")
	world({ abilities = { [0] = escape({ mana = 10 }), [1] = nuke({ dmg = 50 }) } })
	run(1)
	x = assists()[1]
	check("pick: an escape is never picked, nor listed", field(x, "asp") == "test_nuke" and not field(x, "asl"):find("antimage", 1, true), x)
end

do -- the three reserves
	world({ mana = 300, abilities = { [0] = nuke({ mana = 100 }), [1] = disable({ mana = 80 }), [2] = escape({ mana = 50 }) } })
	E.IsStunned = function() return true end
	run(1)
	local x = assists()[1]
	check("reserve: the creep rule's is the dearest other key spell, the escape-only one's the escape, none is 0",
		field(x, "asp") == "test_nuke" and field(x, "aov") == "120" and field(x, "aoe") == "150" and field(x, "aon") == "200", x)
end

do -- the creep read is the same as before; the hero read differs on the target and on a disable with no damage
	world({ abilities = { [0] = nuke(), [1] = disable(), [2] = nuke({ name = "hero_only", targetType = 1 }), [3] = nuke({ name = "creep_only", targetType = 2 }) } })
	local function names(r) local n = {} for _, s in ipairs(r.spells) do n[#n + 1] = s.name end table.sort(n) return table.concat(n, ",") end
	local hero = SpellReady.HeroSpellsOf(H)
	local creep = SpellReady.CreepSpellsOf(H)
	check("read: the creep read drops a disable with no damage and a hero-only spell", names(creep) == "creep_only,test_nuke", names(creep))
	check("read: the hero read keeps the disable and drops the creep-only spell", names(hero) == "bane_nightmare,hero_only,test_nuke", names(hero))
	check("read: both know the key spells' costs", creep.keys.bane_nightmare == 100 and hero.keys.bane_nightmare == 100)
end

do -- the spells that cannot be cast now, through the read
	local function closed(o)
		world(o)
		run(1)
		P.target = nil
		run(5.2)
		local l = assists()
		check("waiting: one line at the close", #l == 1, #l)
		return l[1]
	end
	local x = closed({ abilities = { [0] = nuke({ castable = false, cdLeft = 6.04 }) } })
	check("cooldown: on cooldown reads cooldown, with its count and seconds left", field(x, "why") == "cooldown" and field(x, "acd") == "1" and field(x, "acr") == "6" and field(x, "amc") == nil, x)
	x = closed({ mana = 50, abilities = { [0] = nuke({ castable = false, mana = 100 }) } })
	check("mana: off cooldown and too dear reads mana, with the cheapest cost", field(x, "why") == "mana" and field(x, "amc") == "100" and field(x, "acd") == nil, x)
	x = closed({ mana = 50, abilities = { [0] = nuke({ castable = false, mana = 100 }), [1] = nuke({ name = "dear", castable = false, mana = 200 }), [2] = nuke({ name = "cooling", castable = false, cdLeft = 3, mana = 10 }) } })
	check("mana: before cooldown, the cheapest of the dear ones, the cooling one counted", field(x, "why") == "mana" and field(x, "amc") == "100" and field(x, "acd") == "1" and field(x, "acr") == "3", x)
	x = closed({ abilities = { [0] = nuke({ castable = false }) } })
	check("block: off cooldown, paid for, not castable reads block", field(x, "why") == "block", x)
	x = closed({ abilities = { [0] = nuke({ castable = false, level = 0 }) } })
	check("nospell: an unlearned spell is not waiting", field(x, "why") == "nospell" and field(x, "acd") == nil, x)
	x = closed({ abilities = { [0] = escape({ castable = false, cdLeft = 5 }) } })
	check("nospell: a waiting escape does not count", field(x, "why") == "nospell" and field(x, "acd") == nil, x)
	x = closed({ ed = 1000, abilities = { [0] = nuke({ range = 700 }), [1] = nuke({ name = "cooling", castable = false, cdLeft = 2 }) } })
	check("range: a ready spell out of range keeps its reason; the waiting one is counted", field(x, "why") == "range" and field(x, "acd") == "1", x)

	world({ abilities = { [0] = nuke({ castable = false, cdLeft = 4 }), [1] = nuke({ name = "ready" }) } })
	local before = SpellReady.CreepSpellsOf(H)
	T = T + 1
	SpellReady.HeroSpellsOf(H)
	local after = SpellReady.CreepSpellsOf(H)
	check("creep read: lists the ready spell only, before and after a hero read", #before.spells == 1 and before.spells[1].name == "ready" and #after.spells == 1 and #before.waiting == 0 and #after.waiting == 0)
	check("hero read: the cooling spell waits", #SpellReady.HeroSpellsOf(H).waiting == 1)
end

do -- a read that fails writes no line, not an empty one
	world()
	H.GetMaxMana = function() error("boom") end
	for _ = 1, 10 do T = T + 0.1 CURRENT_TEAM = 2 pcall(A.Shadow, H) end
	P.target = nil
	H.GetMaxMana = nil
	run(6)
	local bare = 0
	for _, l in ipairs(lines) do if l:find("ev=choice", 1, true) and not l:find("kind=", 1, true) then bare = bare + 1 end end
	check("failure: no empty line and no assist line from a slot never read", bare == 0 and #assists() == 0, bare .. " " .. #assists())
end
finish()
