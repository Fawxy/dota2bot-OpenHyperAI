-- OHA sanity bundle 2 (oha_sanity.ts): case 2 of the escape teleport is held by a human ally hero fighting nearby, and for
-- Huskar and Slark from level 6 as case 1 exempts them; one ev=sanity line per run of holds.
dofile(HARNESS_DIR .. "/dota_stubs.lua")
ResetWorld()
local H = FreshHumaniser({ Enable = true, Telemetry = { Enable = true } })
local lines = {}
local M = require("bots/FunLib/humaniser/oha_sanity")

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

-- Case 2: a human ally fighting nearby holds it; an idle human or a fighting bot ally (OHA's own attack-mode count) does not.
reset()
allies = { bot, human }
check("case 2: an idle, unhurt human does not hold it", M.HoldsCase2(bot) == false)
attacking(human, enemy)
check("case 2: a human attacking an enemy hero holds it", M.HoldsCase2(bot) == true)
attacking(human, nil)
human.hitByHero = true
T = 102
check("case 2: a human just hit by an enemy hero holds it", M.HoldsCase2(bot) == true)
l = sanity("tp_ally")
check("case 2: a line per run, naming the human", #l == 2 and has(l[1], "why=human", "ap=1"), l[1])
human.hitByHero = false
allies = { bot, mate }
attacking(mate, enemy)
check("case 2: a bot ally is left to OHA's own rule", M.HoldsCase2(bot) == false)
-- A unit near the hero that answers IsBot() false but is no human player (a bots-only game did this) does not hold it.
local odd = MakeUnit({ pid = -1, team = 2, bot = false })
attacking(odd, enemy)
allies = { bot, odd }
check("case 2: a non-player unit answering IsBot() false does not hold it", M.HoldsCase2(bot) == false)

-- Case 2's exemption, as case 1: Huskar always, Slark from level 6.
reset()
bot.name, bot.level = "npc_dota_hero_slark", 5
check("exempt: Slark at level 5 may teleport", M.HoldsCase2(bot) == false)
bot.level = 6
check("exempt: Slark at level 6 is held", M.HoldsCase2(bot) == true)
bot.name, bot.level = "npc_dota_hero_huskar", 2
check("exempt: Huskar is held", M.HoldsCase2(bot) == true)
check("exempt: the line names the hero", has(sanity("tp_exempt")[1], "why=npc_dota_hero_slark"), sanity("tp_exempt")[1])
finish()
