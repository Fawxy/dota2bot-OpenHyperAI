-- ev=bot `ours`: which Ours switches a game ran with, the only arm marker of a remote job (no --set).
dofile(HARNESS_DIR .. "/dota_stubs.lua")
FreshHumaniser({ Enable = false })
local Customize = package.loaded["bots/FunLib/custom_loader"]
-- The shipped defaults, not the suites' (dota_stubs.lua FreshHumaniser turns the features on).
package.loaded["bots/FunLib/humaniser/ours"] = nil
local Ours = require("bots/FunLib/humaniser/ours")
-- A game reads general.lua's block, which sets every key, so DEFAULTS alone do not say what ships (review).
package.loaded["bots.Customize.general"] = nil
local shipped = require("bots.Customize.general").Ours
-- Plan s5: a small row or a widening merges on as provisional until the checkpoint batch reads it; a row that beat the
-- reference arm in its own batch merges on.
local PROVISIONAL = { SupportCreeps = true, TowerStay = true, CreepSpells = true, FightFirst = true, BusyFirst = true, AimedCasts = true, LaneHarass = true }
-- Track B passes on its own gate (the fault gone, a no-regression batch, lobby games) and merges on too.
local ON = { LaneCreeps = true, CreepDeny = true, TowerCreeps = true, FarmLoop = true, RetreatClamp = true, HandsOff = true }
local stray = {}
for name in pairs(Ours.DEFAULTS) do local on = PROVISIONAL[name] == true or ON[name] == true
	if shipped[name] ~= on or Ours.DEFAULTS[name] ~= on then stray[#stray + 1] = name end end
for name in pairs(shipped) do if Ours.DEFAULTS[name] == nil then stray[#stray + 1] = name end end
check("ours: general.lua's block has every DEFAULTS key and no other, all off but the provisional rows and those merged on", #stray == 0, table.concat(stray, ","))
Customize.Ours = { Retreat = false, MidWater = true, SupportPull = true }
-- One entry per DEFAULTS key in name order; a slice adding a switch adds it here.
check("ours: the switch as set", Ours.Describe() == "AimedCasts:1,BurstReady:0,BusyFirst:1,ChoiceShadow:0,CreepDeny:1,CreepSpells:1,EscapeTp:0,ExitWindow:0,FarmLoop:1,FightFirst:1,FightJoin:0,HandsOff:1,IdleBar:0,JobChooser:0,LaneCreeps:1,LaneHarass:1,MidWater:1,Retreat:0,RetreatClamp:1,RoamGrab:0,RuneRotation:0,RuneSpawn:0,StackLate:0,StackSight:0,SupportCreeps:1,SupportPull:1,Sustain:0,Threat:0,TowerCreeps:1,TowerRead:0,TowerStay:1,TripRead:0", Ours.Describe())
Customize.Ours = {}
check("ours: a missing key takes its default, and every default is off but the provisional rows and those merged on", Ours.Describe() == "AimedCasts:1,BurstReady:0,BusyFirst:1,ChoiceShadow:0,CreepDeny:1,CreepSpells:1,EscapeTp:0,ExitWindow:0,FarmLoop:1,FightFirst:1,FightJoin:0,HandsOff:1,IdleBar:0,JobChooser:0,LaneCreeps:1,LaneHarass:1,MidWater:0,Retreat:0,RetreatClamp:1,RoamGrab:0,RuneRotation:0,RuneSpawn:0,StackLate:0,StackSight:0,SupportCreeps:1,SupportPull:0,Sustain:0,Threat:0,TowerCreeps:1,TowerRead:0,TowerStay:1,TripRead:0", Ours.Describe())
Customize.Enable = nil
Customize.Ours = { Team = "radiant", Retreat = true, SupportPull = true }
CURRENT_TEAM = 2
check("ours: Team=radiant leaves Radiant on", Ours.On("Retreat") and Ours.On("SupportPull"))
CURRENT_TEAM = 3
check("ours: Team=radiant turns every switch off for Dire", not Ours.Describe():find(":1", 1, true), Ours.Describe())
Customize.Ours = { Team = "dire", Retreat = true, Threat = true }
check("ours: Team=dire leaves Dire on", Ours.On("Retreat") and Ours.On("Threat"))
CURRENT_TEAM = 2
check("ours: Team=dire turns every switch off for Radiant", not Ours.Describe():find(":1", 1, true), Ours.Describe())
Customize.Ours = { Team = false, Retreat = true }
check("ours: Team=false scopes nothing", Ours.On("Retreat"))
Customize.Ours = { Team = "Radiant", Retreat = true }
CURRENT_TEAM = 3
check("ours: Team is case-insensitive", not Ours.On("Retreat"))
Customize.Ours = { Team = 3, Retreat = true }
check("ours: Team=3 leaves Dire on", Ours.On("Retreat"))
CURRENT_TEAM = 2
check("ours: Team=3 turns Radiant off", not Ours.On("Retreat"))
Customize.Ours = { Team = "dire", Retreat = true }
check("ours: the scope wins over an explicit switch value", not Ours.On("Retreat"))
-- One switch on one team (the per-switch head-to-head): both default on, so a fall-back to the default reads as on.
Customize.Ours = { FarmLoop = "radiant", LaneCreeps = "Dire" }
CURRENT_TEAM = 2
check("ours: a switch set to radiant is on for Radiant", Ours.On("FarmLoop"))
check("ours: a switch set to dire is off for Radiant, not its default", not Ours.On("LaneCreeps"))
CURRENT_TEAM = 3
check("ours: a switch set to radiant is off for Dire, not its default", not Ours.On("FarmLoop"))
check("ours: a switch set to dire (any case) is on for Dire", Ours.On("LaneCreeps"))
Customize.Ours = { FarmLoop = 2, LaneCreeps = 3 }
check("ours: a switch set to 2 or 3 names the team", not Ours.On("FarmLoop") and Ours.On("LaneCreeps"))
-- A value that would read as off on both teams (a typo) must raise, naming key and value, not run a wrong arm.
local function raises(fn, key, value)
	local ok, err = pcall(fn)
	return not ok and tostring(err):find("Customize.Ours." .. key .. ": " .. value .. " is not true", 1, true) ~= nil, tostring(err)
end
for _, case in ipairs({ { "radient" }, { "True" }, { "on" }, { 1 } }) do
	Customize.Ours = { FarmLoop = case[1] }
	local named, err = raises(function() return Ours.On("FarmLoop") end, "FarmLoop", tostring(case[1]))
	check("ours: a switch set to " .. tostring(case[1]) .. " raises, naming the key", named, err)
end
Customize.Ours = { Retreat = "radient" }
check("ours: Describe (the ev=bot line) raises on a bad switch value", (raises(Ours.Describe, "Retreat", "radient")))
Customize.Ours = { Team = "radient", Retreat = true }
check("ours: a misspelt Team raises instead of making the run a mirror", (raises(function() return Ours.On("Retreat") end, "Team", "radient")))
check("ours: ScopedTeam raises on a misspelt Team", (raises(Ours.ScopedTeam, "Team", "radient")))
Customize.Ours = { Team = true }
check("ours: Team=true raises", (raises(Ours.ScopedTeam, "Team", "true")))
Customize.Ours = { FarmLoop = "Radiant", LaneCreeps = 3, Team = 2 }
CURRENT_TEAM = 2
check("ours: a valid team value, any case or number, still scopes after the guard", Ours.On("FarmLoop") and not Ours.On("LaneCreeps"))
Customize.Ours = { Team = "radiant", FarmLoop = "dire" }
check("ours: Team wins over a switch's team on the team it turns off", not Ours.On("FarmLoop"))
CURRENT_TEAM = 2
check("ours: a switch's team turns it off on Team's own side", not Ours.On("FarmLoop"))
Customize.Ours = { Retreat = true, Threat = true }
Customize.Enable = false
check("ours: Customize.Enable = false turns every switch off", not Ours.Describe():find(":1", 1, true), Ours.Describe())
finish()
