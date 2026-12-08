-- The poke (states/lane_poke, Ours.LaneThink): the start's rule as a pure function, and one click from its start to its end.
dofile(HARNESS_DIR .. "/dota_stubs.lua")
ResetWorld()
local H = FreshHumaniser({ Enable = true, Telemetry = { Enable = true } })
local lines = {}
H.Telemetry.SetSink(function(line) table.insert(lines, line) end)

package.loaded["bots/FunLib/humaniser/tasks"] = { ForOurs = { Verbs = function()
	return { attackReach = function(b) return b.reach end, cooldownLeft = function(b) return b.cooldown end }
end } }
package.loaded["bots/FunLib/humaniser/world_facts"] = { TowerReach = function() return 850 end }
package.loaded["bots/FunLib/humaniser/threat"] = { SETTINGS = { TowerReach = 850 } }
package.loaded["bots/FunLib/humaniser/states/lane_poke"] = nil
local Poke = require("bots/FunLib/humaniser/states/lane_poke")

local function input(o)
	local i = { hp = 0.9, dist = 600, reach = 600, speed = 300, cooldown = 0, targeted = false, towerGap = nil }
	for k, v in pairs(o or {}) do i[k] = v end
	return i
end

do -- the start's rule
	check("starts: healthy, in reach, the swing ready, nobody on the hero", Poke.Refusal(input()) == nil)
	check("no trade while an enemy hero targets ours", Poke.Refusal(input({ targeted = true })) == "targeted")
	check("a step in of 200 starts, a longer one does not", Poke.Refusal(input({ dist = 800 })) == nil and Poke.Refusal(input({ dist = 801 })) == "far")
	check("the swing must be ready by the end of the step in: 150 at speed 300 is 0.5 s",
		Poke.Refusal(input({ dist = 750, cooldown = 0.4 })) == nil and Poke.Refusal(input({ dist = 750, cooldown = 0.6 })) == "cooldown")
	check("in reach with the swing on cooldown: not yet", Poke.Refusal(input({ cooldown = 0.2 })) == "cooldown")
	check("a click under way is not ended by its own cooldown", Poke.Refusal(input({ cooldown = 0.2 }), true) == nil)
	check("not from inside a tower's reach", Poke.Refusal(input({ towerGap = -10 })) == "tower" and Poke.Refusal(input({ towerGap = 40 })) == nil)
	check("not under the HP floor", Poke.Refusal(input({ hp = 0.69 })) == "hp")
end

-- A hero of ours at the origin and an enemy hero on the x axis, as plain tables with the reads the poke takes.
local function hero(o)
	local u = { pid = o.pid, team = o.team, loc = Vector(o.x or 0, 0), hp = o.hp or 900, reach = o.reach or 600, cooldown = 0, lastAttack = -1000, activity = 1500, orders = {} }
	function u:GetPlayerID() return self.pid end
	function u:GetTeam() return self.team end
	function u:GetLocation() return self.loc end
	function u:IsNull() return false end
	function u:IsAlive() return self.dead ~= true end
	function u:CanBeSeen() return self.unseen ~= true end
	function u:IsIllusion() return false end
	function u:GetHealth() return self.hp end
	function u:GetMaxHealth() return 1000 end
	function u:GetCurrentMovementSpeed() return 300 end
	function u:GetBoundingRadius() return 24 end
	function u:GetAttackTarget() return self.target end
	function u:GetAnimActivity() return self.activity end
	function u:GetAttackPoint() return 0.4 end
	function u:GetAttackSpeed() return 1 end
	function u:GetLastAttackTime() return self.lastAttack end
	function u:IsChanneling() return false end
	function u:IsUsingAbility() return false end
	function u:IsCastingAbility() return false end
	function u:GetNearbyHeroes() return self.enemies or {} end
	function u:GetNearbyTowers() return self.towers or {} end
	function u:Action_AttackUnit(target, once) table.insert(self.orders, { target = target, once = once }) end
	return u
end

local function scene(o)
	Poke.Reset()
	lines = {}
	local bot = hero({ pid = 1, team = 2 })
	local enemy = hero({ pid = 6, team = 3, x = (o and o.x) or 700 })
	bot.enemies = { enemy }
	GetUnitList = function() return { enemy } end
	T = 100
	return bot, enemy
end

local function frame(bot, dt)
	T = T + (dt or 0.1)
	local wants = Poke.Wants(bot)
	if wants then Poke.Step(bot) end
	return wants
end

do -- a click that fires: the walk in, the wind-up held through a change, the fire, then no second click on cooldown
	local bot, enemy = scene()
	check("a click starts from a step in of 100 and orders one attack on the enemy", frame(bot) and #bot.orders == 1 and bot.orders[1].target == enemy and bot.orders[1].once == true)
	bot.loc, bot.target, bot.activity = Vector(100, 0), enemy, 1503
	enemy.target = bot
	check("past the swing's start the click goes on though the enemy now targets ours", frame(bot) and #bot.orders == 2 and #lines == 0)
	bot.lastAttack, bot.activity, bot.cooldown = T, 1500, 1.2
	check("the fire ends it, and the cooldown and the enemy's target hold the next", not frame(bot) and #lines == 1 and lines[1]:find("ev=poke", 1, true) ~= nil
		and lines[1]:find("end=fire", 1, true) ~= nil and lines[1]:find("epid=6", 1, true) ~= nil and lines[1]:find("d=700", 1, true) ~= nil, lines[1])
end

do -- before the wind-up the start's rule still holds the click
	local bot, enemy = scene()
	frame(bot)
	enemy.target = bot
	check("an enemy targeting ours before the wind-up ends the click", not frame(bot) and lines[1] ~= nil and lines[1]:find("end=targeted", 1, true) ~= nil, lines[1])
	bot, enemy = scene()
	frame(bot)
	enemy.loc = Vector(900, 0)
	check("an enemy that walks out of the step in ends it", not frame(bot) and lines[1]:find("end=far", 1, true) ~= nil, lines[1])
	bot, enemy = scene()
	frame(bot)
	enemy.unseen = true
	check("an enemy no longer seen ends it", not frame(bot) and lines[1]:find("end=gone", 1, true) ~= nil, lines[1])
end

do -- another mode took the hero: the click is not picked up where it stood
	local bot, enemy = scene()
	frame(bot)
	bot.cooldown = 1
	check("after frames the Think did not run, the old click closes as cut and none starts on cooldown", not frame(bot, 2) and lines[1]:find("end=cut", 1, true) ~= nil, lines[1])
end

do -- a tower: the stand is where the swing starts from, not where the hero is
	local bot, enemy = scene()
	bot.towers = { { GetLocation = function() return Vector(100 + 850 + 24 - 5, 0) end } }
	check("no click whose stand is inside their tower's reach", not frame(bot) and #bot.orders == 0)
	bot.towers = { { GetLocation = function() return Vector(100 + 850 + 24 + 5, 0) end } }
	check("a stand just outside it starts", frame(bot) and #bot.orders == 1)
end
finish()
