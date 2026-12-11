-- OHA sanity bundle 2 (oha_sanity.ts): Ours.RoamGrab and Ours.EscapeTp refuse OHA's answer with the switch on; off, OHA's
-- answer stands and the same ev=sanity line is the shadow.
dofile(HARNESS_DIR .. "/dota_stubs.lua")
ResetWorld()
local H = FreshHumaniser({ Enable = true, Telemetry = { Enable = true } })
local lines = {}
local M = require("bots/FunLib/humaniser/oha_sanity")
local Ours = package.loaded["bots/FunLib/custom_loader"].Ours

local bot = MakeUnit({ pid = 0, team = 2, hp = 30, maxhp = 100, level = 8 })
local human = MakeUnit({ pid = 1, team = 2, bot = false })
local mate = MakeUnit({ pid = 2, team = 2 })
local enemy = MakeUnit({ pid = 5, team = 3 })
local allies, enemies = {}, {}
function bot:GetNearbyHeroes(r, isEnemy) return isEnemy and enemies or allies end
local function attacking(u, t) u.GetAttackTarget = function() return t end end
attacking(human, nil)
attacking(mate, nil)

local function reset()
	M.ResetCache()
	lines = {}
	H.Telemetry.SetSink(function(l) table.insert(lines, l) end)
	Ours.RoamGrab, Ours.EscapeTp = true, true
	allies, enemies = {}, {}
	attacking(human, nil)
	attacking(mate, nil)
	human.hitByHero, bot.hitByHero = false, false
	bot.name, bot.level = nil, 8
	T = 100
end
local function sanity(kind)
	local out = {}
	for _, l in ipairs(lines) do if l:find("ev=sanity") and l:find("kind=" .. kind, 1, true) then table.insert(out, l) end end
	return out
end
local function has(l, ...)
	if l == nil then return false end
	for _, s in ipairs({ ... }) do if not l:find(s, 1, true) then return false end end
	return true
end

-- The grab: only team roam's last-hit answer stops counting as going on someone; its other answers (help an ally, a
-- core's target) still engage.
reset()
M.NoteGrab(bot, false)
check("grab: team roam helping an ally is still engaged", M.Engaged(bot) == true)
bot.target = enemy
M.NoteGrab(bot, true)
check("grab on: the last-hit grab is not engaged", M.Engaged(bot) == false)
T = 100.5
M.Engaged(bot)
local l = sanity("grab_cast")
check("grab on: one line for the run, naming the stale hero target", #l == 1 and has(l[1], "on=1", "th=1"), l[1])
check("grab: a cast 0.6 s after the ask is the grab's", M.GrabCast(0, 101.1) == 1)
check("grab: a cast 2 s after the ask is not", M.GrabCast(0, 102.5) == nil)
Ours.RoamGrab = false
T = 103
check("grab off: OHA's answer stands", M.Engaged(bot) == true)
l = sanity("grab_cast")
check("grab off: a new run writes the shadow", #l == 2 and has(l[2], "on=0"), l[2])

-- The creep: Think attacks the creep only when the latest desire call picked it.
reset()
local creep = { IsNull = function() return false end }
M.NoteGrab(bot, true)
check("creep: the creep this call picked is attacked", M.GrabCreep(bot, creep) == true)
M.NoteGrab(bot, false)
check("creep on: a creep from an earlier call is refused", M.GrabCreep(bot, creep) == false)
M.GrabCreep(bot, creep)
l = sanity("grab_creep")
check("creep: one line for that creep", #l == 1 and has(l[1], "why=stale", "on=1"), l[1])
Ours.RoamGrab = false
check("creep off: OHA attacks it", M.GrabCreep(bot, { IsNull = function() return false end }) == true)

-- Case 2: a human ally fighting nearby holds it; an idle human or a fighting bot ally (OHA's own attack-mode count) does not.
reset()
allies = { bot, human }
check("case 2: an idle, unhurt human does not hold it", M.HoldsCase2(bot) == false)
attacking(human, enemy)
check("case 2 on: a human attacking an enemy hero holds it", M.HoldsCase2(bot) == true)
attacking(human, nil)
human.hitByHero = true
T = 102
check("case 2 on: a human just hit by an enemy hero holds it", M.HoldsCase2(bot) == true)
l = sanity("tp_ally")
check("case 2: a line per run, naming the human", #l == 2 and has(l[1], "why=human", "on=1", "ap=1"), #l)
human.hitByHero = false
allies = { bot, mate }
attacking(mate, enemy)
check("case 2: a bot ally is left to OHA's own rule", M.HoldsCase2(bot) == false)
-- A unit near the hero that answers IsBot() false but is no human player (a bots-only game did this) does not hold it.
local odd = MakeUnit({ pid = -1, team = 2, bot = false })
attacking(odd, enemy)
allies = { bot, odd }
check("case 2: a non-player unit answering IsBot() false does not hold it", M.HoldsCase2(bot) == false)
Ours.EscapeTp = false
allies = { bot, human }
attacking(human, enemy)
T = 110
check("case 2 off: OHA teleports", M.HoldsCase2(bot) == false)
check("case 2 off: the shadow", has(sanity("tp_ally")[3], "on=0"))

-- Case 2's exemption, as case 1: Huskar always, Slark from level 6.
reset()
bot.name, bot.level = "npc_dota_hero_slark", 5
check("exempt: Slark at level 5 may teleport", M.HoldsCase2(bot) == false)
bot.level = 6
check("exempt: Slark at level 6 is held", M.HoldsCase2(bot) == true)
bot.name, bot.level = "npc_dota_hero_huskar", 2
check("exempt: Huskar is held", M.HoldsCase2(bot) == true)

-- The channel: no teleport while the hero has just been hit by a hero and an enemy hero can reach it with a ready interrupt
-- (a hard disable that is not a silence, spell immunity or an escape; or an interrupt item).
local Reach = require("bots/FunLib/humaniser/enemy_reach")
local function spell(name, o)
	o = o or {}
	return {
		IsNull = function() return false end, GetName = function() return name end, GetLevel = function() return 1 end,
		IsHidden = function() return false end, IsPassive = function() return false end, IsUltimate = function() return false end,
		IsFullyCastable = function() return o.castable ~= false end, GetAbilityDamage = function() return 0 end,
		GetSpecialValueFloat = function(_, k) return (k == "radius" and o.radius) or 0 end, GetBehavior = function() return 8 end,
		GetCastRange = function() return o.range or 600 end, GetCastPoint = function() return 0.3 end,
		GetManaCost = function() return 100 end, GetCooldown = function() return 8 end,
	}
end
local function item(name, o)
	o = o or {}
	return {
		GetName = function() return name end, IsFullyCastable = function() return o.castable ~= false end,
		GetCastRange = function() return o.range or 1100 end, GetSpecialValueInt = function() return 0 end,
	}
end
local listed = {}
function GetUnitList() return listed end
function GetUnitToUnitDistance(a, b) return GetUnitToLocationDistance(a, b.loc) end
local foe = MakeUnit({ pid = 6, team = 3 })
local function world(dist, abilities, items)
	Reach.ResetCache()
	T = T + 5
	foe.loc = Vector(dist, 0)
	foe.abilities = abilities
	foe.GetItemInSlot = function(_, i) return items and items[i] or nil end
	listed = { foe }
	bot.hitByHero = true
end

reset()
bot.loc = Vector(0, 0)
world(1000, { [0] = spell("crystal_maiden_frostbite", { range = 600 }) })
bot.hitByHero = false
check("channel: not hit, the teleport goes, even with a root in reach", M.HoldsChannel(bot, "撤退:2") == false)
check("channel: the teleport let through wrote tp_go", has(sanity("tp_go")[1], "why=escape2", "th=0"), sanity("tp_go")[1])
-- Frostbite 600 + both hulls 48 + 2 s of a 300 walk = 1,248.
world(1000, { [0] = spell("crystal_maiden_frostbite", { range = 600 }) })
check("channel on: hit, a root reaches with its walk, held", M.HoldsChannel(bot, "撤退:2") == true)
l = sanity("tp_hit")
check("channel: the line names the interrupt, its caster and reach", #l == 1 and has(l[1], "why=escape2", "thr=crystal_maiden_frostbite", "tpid=6", "td=1000", "tr=1248"), l[1])
world(1300, { [0] = spell("crystal_maiden_frostbite", { range = 600 }) })
check("channel: the same root out of reach, the teleport goes", M.HoldsChannel(bot, "撤退:2") == false)
check("channel: and writes tp_free", #sanity("tp_free") == 1)
world(500, { [0] = spell("skywrath_mage_ancient_seal", { range = 700 }), [1] = spell("antimage_blink", { range = 1000 }) })
check("channel: a silence and an escape in reach do not stop a channel, the teleport goes", M.HoldsChannel(bot, "撤退:2") == false)
world(500, { [0] = spell("crystal_maiden_frostbite", { range = 600, castable = false }) })
check("channel: the root on cooldown, the teleport goes", M.HoldsChannel(bot, "撤退:2") == false)
-- Past GetNearbyHeroes' 1,600 cap: a long stun's cast range and radius still reach.
world(2200, { [0] = spell("earthshaker_fissure", { range = 1400, radius = 225 }) })
check("channel: a stun from 2,200 that reaches, held", M.HoldsChannel(bot, "撤退:2") == true)
world(1500, {}, { [2] = item("item_rod_of_atos", { range = 1100 }) })
check("channel: Rod of Atos ready within its reach, held", M.HoldsChannel(bot, "撤退:2") == true)
world(1500, {}, { [2] = item("item_rod_of_atos", { range = 1100, castable = false }) })
check("channel: Rod of Atos on cooldown, the teleport goes", M.HoldsChannel(bot, "撤退:2") == false)
world(1500, {}, { [2] = item("item_orchid", { range = 900 }) })
check("channel: Orchid (a silence) ready, the teleport goes", M.HoldsChannel(bot, "撤退:2") == false)
reset()
bot.loc = Vector(0, 0)
Ours.EscapeTp = false
world(1000, { [0] = spell("crystal_maiden_frostbite", { range = 600 }) })
check("channel off: OHA teleports", M.HoldsChannel(bot, "撤退:2") == false)
check("channel off: the shadow", has(sanity("tp_hit")[1], "on=0", "thr=crystal_maiden_frostbite"), sanity("tp_hit")[1])

finish()
