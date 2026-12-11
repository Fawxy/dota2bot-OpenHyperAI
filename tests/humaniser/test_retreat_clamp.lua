-- Retreat clamp (Ours.RetreatClamp, retreat_clamp.ts): OHA's retreat desire is at least 0 with the switch on; off, OHA's
-- answer. Both arms log each run of negative answers at its end.
dofile(HARNESS_DIR .. "/dota_stubs.lua")
ResetWorld()
local H = FreshHumaniser({ Enable = true, Telemetry = { Enable = true } })
local lines = {}
local M = require("bots/FunLib/humaniser/retreat_clamp")
local Ours = package.loaded["bots/FunLib/custom_loader"].Ours

local bot = MakeUnit({ pid = 0, team = 2, hp = 80, maxhp = 100 })
local mode = BOT_MODE_LANING
function bot:GetActiveMode() return mode end

local function reset(on)
	M.ResetCache()
	lines = {}
	H.Telemetry.SetSink(function(l) table.insert(lines, l) end)
	Ours.RetreatClamp = on
	mode = BOT_MODE_LANING
	bot.hp = 80
	T = 100
end
local function has(l, ...)
	if l == nil then return false end
	for _, s in ipairs({ ... }) do if not l:find(s, 1, true) then return false end end
	return true
end
local function clampLines()
	local out = {}
	for _, l in ipairs(lines) do if l:find("ev=clamp") then table.insert(out, l) end end
	return out
end

-- On: a negative answer becomes 0; a positive one is OHA's.
reset(true)
check("on: a negative desire is clamped to 0", M.Apply(bot, -0.42) == 0)
check("on: a positive desire is OHA's", M.Apply(bot, 0.3) == 0.3)
local l = clampLines()
check("on: one line when the run ends, marked on", #l == 1 and has(l[1], "on=1", "why=rose", "min=-0.420"), l[1])

-- Off: OHA's negative answer stands (Valve's C++ retreat gets the hero) and the run is logged as a shadow, with whether
-- retreat had the hero during it, its lowest desire and the HP at its start and lowest.
reset(false)
check("off: OHA's negative desire stands", M.Apply(bot, -0.5) == -0.5)
mode = BOT_MODE_RETREAT
T = 100.5
bot.hp = 60
M.Apply(bot, -0.79)
T = 101.5
check("off: no line while the run is open", #clampLines() == 0)
M.Apply(bot, 0.1)
l = clampLines()
check("off: the shadow line", #l == 1 and has(l[1], "on=0", "secs=1.500", "min=-0.790", "hp=80", "hpl=60", "ret=1"), l[1])

-- Retreat active at the run's first ask was chosen by the desire before it, so it is not counted.
reset(false)
mode = BOT_MODE_RETREAT
M.Apply(bot, -0.3)
mode = BOT_MODE_LANING
T = 100.3
M.Apply(bot, -0.3)
M.Apply(bot, 0.2)
l = clampLines()
check("ret: retreat only at the first ask is not counted", #l == 1 and has(l[1], "ret=0"), l[1])

-- Under 40% HP (raw) the clamp is withheld and C++ retreat keeps a hurt hero walking home; at 40% it applies. The line
-- counts the guarded asks and the seconds after them, in both arms.
reset(true)
bot.hp = 39
check("guard: under 40% HP OHA's negative stands", M.Apply(bot, -0.3) == -0.3)
T = 101
bot.hp = 40
check("guard: at 40% HP the clamp applies", M.Apply(bot, -0.3) == 0)
T = 102
M.Apply(bot, 0.2)
l = clampLines()
check("guard: one guarded ask and the second after it", #l == 1 and has(l[1], "gn=1", "gs=1 ", "on=1"), l[1])
reset(false)
bot.hp = 20
M.Apply(bot, -0.3)
T = 101
M.Apply(bot, 0.2)
l = clampLines()
check("guard off: the shadow counts the guarded ask and the second after it to the run's end", #l == 1 and has(l[1], "gn=1", "gs=1 ", "on=0"), l[1])

-- A run not asked about for over 2 s (the hero died, or an earlier OHA branch answered) closes at its last ask.
reset(true)
M.Apply(bot, -0.2)
T = 101
M.Apply(bot, -0.2)
T = 110
M.Apply(bot, -0.1)
l = clampLines()
check("gap: the old run closed at its last ask and a new one opened", #l == 1 and has(l[1], "why=gap", "secs=1 "), l[1])

finish()
