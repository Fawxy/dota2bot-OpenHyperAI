dofile(HARNESS_DIR .. "/lane_world.lua")
-- hero_hit.ts: an enemy hero's damage on a unit, as opposed to the API's any-hero flag, which a hero's damage to itself also sets
-- (farm-loop smoke 2026-12-09T17-50-25, t=821, 841.2 and 880: Pudge's Rot ended three camp trips `danger:hit`, the nearest enemy hero 3,150 away).

local function world()
	local H = LaneFresh({ Enable = true }, { enable = false, skill = 1, telemetry = { Enable = false } })
	T = 300
	local bot = MakeUnit({ pid = 1, team = 2, loc = Vector(0, 0, 0) })
	local mate = MakeUnit({ pid = 2, team = 2, loc = Vector(300, 0, 0) })
	local seen = MakeUnit({ pid = 6, team = 3, loc = Vector(900, 0, 0) })
	local fogged = MakeUnit({ pid = 7, team = 3, loc = Vector(1200, 0, 0) })
	CURRENT_TEAM, OBSERVER = 2, 1
	fogged.hiddenFrom = { [OBSERVER] = true }
	return require("bots/FunLib/humaniser/hero_hit"), bot, mate, seen, fogged
end

do
	local HeroHit, bot = world()
	bot.selfHitAt = T - 0.2
	check("own damage, enemy heroes in the list and out of sight: no hit", HeroHit.By(bot, 1) == 0 and HeroHit.Recent(bot, 1) == false, tostring(HeroHit.By(bot, 1)))
end
do
	local HeroHit, bot, mate = world()
	bot.heroHitAt, bot.heroHitBy = T - 0.2, mate.pid
	check("a teammate's damage is no enemy's hit", HeroHit.By(bot, 1) == 0, tostring(HeroHit.By(bot, 1)))
end
do
	local HeroHit, bot, _, _, fogged = world()
	bot.heroHitAt, bot.heroHitBy = T - 0.2, fogged.pid
	check("an enemy hero out of sight that did the damage is a hit, by its player", HeroHit.By(bot, 1) == 1, tostring(HeroHit.By(bot, 1)))
	check("the same hit is outside a shorter window", HeroHit.By(bot, 0.1) == 0, tostring(HeroHit.By(bot, 0.1)))
	bot.selfHitAt = T
	check("own damage on top of an enemy's keeps the hit", HeroHit.By(bot, 1) == 1, tostring(HeroHit.By(bot, 1)))
end
do -- the player flag silent (a unit the player does not own in the API's eyes) and the listed hero's flag set: still a hit
	local HeroHit, bot, _, seen = world()
	bot.heroHitAt, bot.heroHitBy = T - 0.2, 99
	bot.hitBy = { [seen] = T - 0.2 }
	check("a listed enemy hero's damage is a hit when no player answers for it", HeroHit.By(bot, 1) == 2, tostring(HeroHit.By(bot, 1)))
end

finish()
