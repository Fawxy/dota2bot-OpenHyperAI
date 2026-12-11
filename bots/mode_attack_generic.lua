local bot = GetBot()
local botName = bot:GetUnitName()
if bot == nil or bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end

local Utils = require( GetScriptDirectory()..'/FunLib/utils')

local local_mode_attack_generic
if bot:IsInvulnerable() or not bot:IsHero() or not string.find(botName, "hero") or bot:IsIllusion() then
	return
end

if Utils.BuggyHeroesDueToValveTooLazy[botName] then
	local_mode_attack_generic = dofile( GetScriptDirectory().."/FunLib/override_generic/mode_attack_generic" )
end

if local_mode_attack_generic ~= nil then
	function GetDesire() return local_mode_attack_generic.GetDesire() end
	function Think() return local_mode_attack_generic.Think() end
	function OnStart() return local_mode_attack_generic.OnStart() end
	function OnEnd() return local_mode_attack_generic.OnEnd() end
end
-- Valve's C++ attack mode runs where the branch above did not define GetDesire.
if GetDesire ~= nil then
	do local C = require(GetScriptDirectory()..'/FunLib/humaniser/index').Chooser; GetDesire = C.Gate(GetBot(), 'attack', GetDesire) end
	do local E = require(GetScriptDirectory()..'/FunLib/humaniser/telemetry').Entry; GetDesire, Think = E('mode_attack.GetDesire', GetDesire), E('mode_attack.Think', Think) end
end
-- Ours.FightJoin (Track B ticket 4a, humaniser fight_join.ts): on a join window GetDesire and Think are both Lua; otherwise GetDesire
-- answers as above (none: -1, Valve's C++ body) and Think is handed back. Think is switched only here, at the mode choice, never
-- inside a Think: Valve's attack Think on the frames between would copy the target its own GetDesire last cached
-- (master docs/team/VALVE-MODES-ENGINE.md s3, "Mixing Lua and C++ in attack mode").
do
	local FJ = require(GetScriptDirectory()..'/FunLib/humaniser/index').FightJoin
	if FJ.Enabled() then
		local innerDesire, innerThink = GetDesire, Think
		local function joinThink() FJ.Think(bot) end
		local joining = false
		GetDesire = function()
			local d = FJ.Desire(bot)
			if d ~= nil then
				Think = joinThink
				joining = true
				return d
			end
			Think = innerThink
			if joining then
				joining = false
				FJ.Release(bot)
			end
			if innerDesire ~= nil then return innerDesire() end
			return -1
		end
	end
end