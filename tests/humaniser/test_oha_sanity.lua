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

-- The channel: no teleport while an enemy hero in reach has just hit the hero.
reset()
enemies = { enemy }
check("channel: not hit, the teleport goes", M.HoldsChannel(bot, "撤退:2") == false)
bot.hitByHero = true
check("channel on: hit with an enemy in reach, held", M.HoldsChannel(bot, "撤退:2") == true)
l = sanity("tp_hit")
check("channel: the line names the case", #l == 1 and has(l[1], "why=escape2", "ne=1"), l[1])
local go = sanity("tp_go")
check("channel: the teleport let through before the hit wrote tp_go", #go == 1 and has(go[1], "why=escape2", "th=0", "ne=1"), go[1])
enemies = {}
check("channel: hit but no enemy hero in reach (a spell from range), the teleport goes", M.HoldsChannel(bot, "撤退:2") == false)

finish()
