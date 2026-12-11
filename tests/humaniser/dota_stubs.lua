-- Minimal Dota bot-API stubs so humaniser modules can be loaded and exercised outside the game.
T = 0
GAME_STATE = 8
DIFFICULTY_INVALID, DIFFICULTY_PASSIVE, DIFFICULTY_EASY, DIFFICULTY_MEDIUM, DIFFICULTY_HARD, DIFFICULTY_UNFAIR = -1, 0, 1, 2, 3, 4
GAME_STATE_GAME_IN_PROGRESS = 8
GAME_STATE_PRE_GAME = 7
BOT_MODE_ASSEMBLE = 14
BOT_MODE_RETREAT = 4
function GetScriptDirectory() return "bots" end
function GameTime() return T end
function DotaTime() return T end
function GetGameState() return GAME_STATE end
function RandomFloat(a, b) return a + (b - a) * (RANDOM_FRACTION or 0.5) end
function RandomInt(a, b) return a end
function DebugDrawText() end
function DebugDrawCircle() end
CHAT_CALLBACKS = {}
function InstallChatCallback(fn) table.insert(CHAT_CALLBACKS, fn) end
CAST_CALLBACKS = {}
function InstallCastCallback(pid, fn) CAST_CALLBACKS[pid] = CAST_CALLBACKS[pid] or {} table.insert(CAST_CALLBACKS[pid], fn) end
function Vector(x, y, z) return { x = x, y = y, z = z or 0 } end
-- No sightings unless a world sets them (lane_world.lua's LAST_SEEN).
function GetHeroLastSeenInfo() return {} end

UNITS = { [2] = {}, [3] = {} }
CURRENT_TEAM = 2
function GetTeam() return CURRENT_TEAM end
TELEPORTS, TELEPORT_READS = {}, 0
function GetIncomingTeleports() TELEPORT_READS = TELEPORT_READS + 1 return TELEPORTS end
function GetTeamPlayers(team) local r = {} for _, u in ipairs(UNITS[team]) do table.insert(r, u.pid) end return r end
function GetTeamForPlayer(pid) for t = 2, 3 do for _, u in ipairs(UNITS[t]) do if u.pid == pid then return t end end end return -1 end
function GetTeamMember(i) return UNITS[CURRENT_TEAM][i] end
function GetHeroLevel(pid) for t = 2, 3 do for _, u in ipairs(UNITS[t]) do if u.pid == pid then return u.level end end end return 0 end
function IsPlayerBot(pid) for t = 2, 3 do for _, u in ipairs(UNITS[t]) do if u.pid == pid then return u.bot end end end return true end
function GetUnitToLocationDistance(u, loc) local dx, dy = u.loc.x - loc.x, u.loc.y - loc.y return math.sqrt(dx * dx + dy * dy) end

local Unit = {}
Unit.__index = Unit
function Unit:GetAssignedLane() return self.lane or 0 end
function Unit:GetPlayerID() return self.pid end
function Unit:GetTeam() return self.team end
function Unit:IsBot() return self.bot end
function Unit:IsIllusion() return false end
function Unit:GetNearbyLaneCreeps() return {} end
function Unit:IsHero() return true end
function Unit:GetNearbyNeutralCreeps() return self.neutrals or {} end
if GetUnitList == nil then function GetUnitList() return {} end end
function Unit:IsAlive() return self.alive end
function Unit:CanBeSeen() return true end
function Unit:IsNull() return self.removed == true end
function Unit:GetLocation() return self.loc end
function Unit:GetCurrentVisionRange() return self.vision or 1800 end
function Unit:GetUnitName() return self.name or ("npc_dota_hero_" .. self.pid) end
function Unit:GetAcquisitionRange() return self.acq or 500 end
function Unit:GetDifficulty() return self.difficulty end
function Unit:GetLevel() return self.level end
function Unit:HasModifier(name) return self.modifiers[name] ~= nil end
function Unit:GetModifierByName(name) if self.modifiers[name] then return 1 end return -1 end
function Unit:GetModifierStackCount(i) for _, v in pairs(self.modifiers) do return v end return 0 end
function Unit:IsChanneling() return false end
function Unit:GetActiveMode() return self.mode end
function Unit:GetActiveModeDesire() return self.desire or 0 end
function Unit:GetHealth() return self.hp end
function Unit:GetMaxHealth() return self.maxhp or 100 end
function Unit:GetMana() return self.mana or 100 end
function Unit:GetMaxMana() return self.maxmana or 100 end
function Unit:GetRespawnTime() return self.respawn or 0 end
function Unit:GetItemInSlot() return nil end
function Unit:GetAbilityInSlot(i) return self.abilities and self.abilities[i] or nil end
function Unit:GetAbilityByName(name)
	for _, a in pairs(self.abilities or {}) do if a:GetName() == name then return a end end
	return nil
end
function Unit:GetEstimatedDamageToTarget(current, target, duration, dtype) return self.estDamage or 0 end
function Unit:WasRecentlyDamagedByAnyHero(t) return self.hitByHero == true end
function Unit:WasRecentlyDamagedByPlayer(pid, t) return self.hitByHero == true end
function Unit:GetLastHits() return self.lh or 0 end
-- Intent arbitration (task 09): action queue, busy states and fountain distance.
BOT_ACTION_TYPE_NONE, BOT_ACTION_TYPE_IDLE, BOT_ACTION_TYPE_MOVE_TO = 0, 1, 2
function Unit:GetCurrentActionType() return self.action or BOT_ACTION_TYPE_IDLE end
function Unit:NumQueuedActions() return 0 end
function Unit:IsUsingAbility() return false end
function Unit:IsCastingAbility() return false end
function Unit:IsStunned() return false end
function Unit:IsHexed() return false end
function Unit:DistanceFromFountain() return self.fountainDist or 8000 end
-- tasks: unit API used by the lua-tasks verbs. Moves are recorded per unit.
function Unit:GetLastHits() return self.lastHits or 0 end
function Unit:GetAttackRange() return self.range or 150 end
function Unit:GetBoundingRadius() return self.hull or 24 end
function Unit:GetCurrentMovementSpeed() return self.speed or 300 end
-- A tower for world_facts when a test loads no lane model: 7.41 attack range 700, radius 144.
if GetTower == nil then
	local STUB_TOWER = setmetatable({ pid = -1, team = 2, range = 700, hull = 144 }, Unit)
	function GetTower() return STUB_TOWER end
end
function Unit:Action_MoveToLocation(loc) self.moves = self.moves or {} table.insert(self.moves, loc) end
-- Slice kill-chase: the target a hero names for its spells, its motion and the damage reads the catch read uses.
function Unit:SetTarget(u) self.target = u end
function Unit:GetTarget() return self.target end
function Unit:GetExtrapolatedLocation(s) local v = self.vel or Vector(0, 0) return Vector(self.loc.x + v.x * s, self.loc.y + v.y * s, self.loc.z) end
function Unit:GetActualIncomingDamage(d) return d * (self.dmgF or 1) end
function Unit:GetSecondsPerAttack() return self.spa or 1.7 end
function Unit:FindItemSlot() return -1 end
if Unit.GetAttackDamage == nil then function Unit:GetAttackDamage() return self.atk or 50 end end
ANCIENT = { IsAlive = function() return true end, GetHealth = function() return 4500 end, IsNull = function() return false end, GetLocation = function() return Vector(-6500, -6000, 0) end }
function GetAncient() return ANCIENT end
-- Lane geometry for telemetry's lane-front fields; lane_world.lua replaces these with a lane model.
function GetAmountAlongLane() return { amount = 0.5, distance = 0 } end
function GetLaneFrontLocation() return Vector(0, 0) end

function MakeUnit(o)
	local u = setmetatable({
		pid = o.pid, team = o.team or 2, bot = o.bot ~= false, alive = o.alive ~= false,
		loc = o.loc or Vector(0, 0), difficulty = o.difficulty or DIFFICULTY_MEDIUM,
		level = o.level or 1, modifiers = o.modifiers or {}, mode = o.mode or 0, hp = o.hp or 100, maxhp = o.maxhp,
	}, Unit)
	table.insert(UNITS[u.team], u)
	return u
end

function ResetWorld() UNITS = { [2] = {}, [3] = {} } CHAT_CALLBACKS = {} CAST_CALLBACKS = {} T = 0 GAME_STATE = 8 end

-- A test file may load a world (which loads these stubs again) after its first checks: keep the counts.
FAILS, PASSES = FAILS or 0, PASSES or 0
function check(name, cond, detail)
	if cond then PASSES = PASSES + 1 else FAILS = FAILS + 1 print("FAIL: " .. name .. (detail and (" -- " .. tostring(detail)) or "")) end
end
function near(a, b) return math.abs(a - b) < 1e-6 end
function finish() FINISHED = true print(string.format("%d passed, %d failed", PASSES, FAILS)) if FAILS > 0 then error("tests failed") end end

-- Each fresh require of the humaniser gives a new module instance (as if modules were per-bot).
function FreshHumaniser(customHumaniser)
	for k in pairs(package.loaded) do
		if k:find("humaniser") or k:find("Customize") or k:find("custom_loader") then package.loaded[k] = nil end
	end
	local Customize = require("bots.Customize.general")
	-- The suites step Tick a frame at a time and expect every step each call; test_tick_rate.lua covers the frames between.
	customHumaniser = customHumaniser or {}
	if customHumaniser.TickEvery == nil then customHumaniser.TickEvery = 1 end
	Customize.Humaniser = customHumaniser
	package.loaded["bots/FunLib/custom_loader"] = Customize
	local index = require("bots/FunLib/humaniser/index")
	-- Every Ours switch ships off (plan s7); the suites test the features, so a key a test does not set is on here, as
	-- the suites were written. Set through DEFAULTS, not Customize.Ours, because tests replace that table whole.
	-- test_ours_describe.lua reads the shipped defaults.
	local defaults = require("bots/FunLib/humaniser/ours").DEFAULTS
	for name in pairs(defaults) do defaults[name] = not SUITE_OFF[name] end
	Customize.Ours = {}
	return index
end
SUITE_OFF = { MidWater = true, ChoiceShadow = true, SupportCreeps = true, FightFirst = true, BusyFirst = true }
