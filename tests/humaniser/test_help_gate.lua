-- Help gate (Ours.HelpGate, help_gate.ts): team roam's help bids stand down at a lethal danger read with the switch on; off,
-- or at any other class, the bid stands. Both arms log one line per run of a branch's bids and when its answer changes.
dofile(HARNESS_DIR .. "/dota_stubs.lua")
ResetWorld()
local H = FreshHumaniser({ Enable = true, Telemetry = { Enable = true } })
local lines = {}
local M = require("bots/FunLib/humaniser/help_gate")
local DR = require("bots/FunLib/humaniser/danger_read")
local Ours = package.loaded["bots/FunLib/custom_loader"].Ours

local bot = MakeUnit({ pid = 0, team = 2, hp = 44, maxhp = 100 })
function bot:GetActiveMode() return BOT_MODE_RETREAT end
local foe = MakeUnit({ pid = 6, team = 3, hp = 500, maxhp = 500 })

local cls, reads = "lethal", 0
DR.At = function() reads = reads + 1; return { cls = cls, tot = 900, tttk = 2.1, hp = 44 } end

local function reset(on, c)
	M.ResetCache()
	lines = {}
	H.Telemetry.SetSink(function(l) table.insert(lines, l) end)
	Ours.HelpGate = on
	cls = c
	reads = 0
	T = 900
end
local function has(l, ...)
	if l == nil then return false end
	for _, s in ipairs({ ... }) do if not l:find(s, 1, true) then return false end end
	return true
end
local function gateLines()
	local out = {}
	for _, l in ipairs(lines) do if l:find("kind=help_gate", 1, true) then table.insert(out, l) end end
	return out
end

-- On, lethal: both branches stand down; one line each, marked own and go.
reset(true, "lethal")
check("on lethal: the core bid stands down", M.Allow(bot, "core", 0.86, foe) == false)
check("on lethal: the ally bid stands down", M.Allow(bot, "ally", 0.73, foe) == false)
local l = gateLines()
check("on lethal: a line per branch", #l == 2 and has(l[1], "src=own", "want=1", "go=1", "hbr=core", "hbid=0.860", "htgt=6", "mode=retreat", "dtot=900")
	and has(l[2], "hbr=ally"), l[1])

-- The run stays one line while bids repeat within the gap; the read is reused while fresh.
T = 900.1
M.Allow(bot, "core", 0.86, foe)
check("on lethal: a repeated bid writes no line", #gateLines() == 2)
check("on lethal: the read is reused within Fresh", reads == 1, tostring(reads))
T = 901.5
M.Allow(bot, "core", 0.86, foe)
check("on lethal: a bid after the gap opens a new run", #gateLines() == 3)

-- On, not lethal: the bid stands, and the line says why it was not wanted.
reset(true, "zone")
check("on zone: the bid stands", M.Allow(bot, "core", 0.86, foe) == true)
l = gateLines()
check("on zone: an unwanted line with the class", #l == 1 and has(l[1], "src=own", "want=0", "go=0", "why=zone"), l[1])
-- The answer changing to lethal inside the run writes a new line.
T = 900.3
cls = "lethal"
check("on: lethal inside the run stands the bid down", M.Allow(bot, "core", 0.86, foe) == false)
check("on: the change writes a line", #gateLines() == 2 and has(gateLines()[2], "want=1", "go=1"))

-- A lethal read stands for one period of the danger line: a zone read 0.5 s later still stands the bid down (the line
-- says the read now), and one 1.5 s after the lethal read lets the bid stand.
reset(true, "lethal")
M.Allow(bot, "core", 0.86, foe)
T = 900.5
cls = "zone"
check("hold: zone 0.5 s after lethal stands down", M.Allow(bot, "core", 0.86, foe) == false)
check("hold: one line while the answer is unchanged", #gateLines() == 1)
T = 901.5
check("hold: zone 1.5 s after lethal stands", M.Allow(bot, "core", 0.86, foe) == true)
l = gateLines()
check("hold: the release writes a line with the class", #l == 2 and has(l[2], "want=0", "why=zone", "dcls=zone"), l[2])
reset(true, "lethal")
M.Allow(bot, "core", 0.86, foe)
T = 900.2
cls = "chip"
M.Allow(bot, "ally", 0.73, foe)
l = gateLines()
check("hold: the cached read is reused under Fresh, and the hold is per hero", #l == 2 and has(l[2], "hbr=ally", "want=1", "dcls=lethal"), l[2])
T = 900.6
M.Allow(bot, "ally", 0.73, foe)
T = 902.0
M.Allow(bot, "ally", 0.73, foe)
l = gateLines()
check("hold: a held line names the read's class", #l == 3 and has(l[3], "hbr=ally", "want=0", "dcls=chip"), l[3])

-- Off: OHA's answer stands at lethal; the shadow line says what the gate would have done.
reset(false, "lethal")
check("off lethal: the bid stands", M.Allow(bot, "ally", 0.98, foe) == true)
l = gateLines()
check("off lethal: the shadow line", #l == 1 and has(l[1], "src=shadow", "want=1", "go=0", "why=off"), l[1])
finish()
