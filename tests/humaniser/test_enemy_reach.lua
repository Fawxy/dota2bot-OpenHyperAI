dofile(HARNESS_DIR .. "/lane_world.lua")
-- The one home of an enemy's reach on us (enemy_reach.ts): attack reach as the engine's attackReach, and the ready spells' reach.
LaneFresh({ Enable = true }, { skill = 1 })
local ER = require("bots/FunLib/humaniser/enemy_reach")
local REAL_ENGINE = dofile(BOTS_ROOT .. "/bots/FunLib/engine/tasks.lua")

local function spell(name, o)
	return {
		IsNull = function() return false end,
		GetName = function() return name end,
		GetLevel = function() return 1 end,
		IsHidden = function() return false end,
		IsFullyCastable = function() return o.castable ~= false end,
		GetAbilityDamage = function() return o.dmg or 100 end,
		GetCastRange = function() return o.cast or 0 end,
		GetCastPoint = function() return 0.3 end,
		GetBehavior = function() return 0 end,
		GetSpecialValueFloat = function(_, key) return (o.special or {})[key] or 0 end,
	}
end

local me = MakeUnit({ pid = 1, team = 2 })
me.hull = 24
local function foe(abilities, o)
	o = o or {}
	ER.ResetCache()
	local e = MakeUnit({ pid = o.pid or 6, team = 3 })
	e.range, e.hull, e.speed = 450, 24, 285
	e.abilities = abilities
	return e
end

do -- the attack reach is the engine's
	local e = foe({})
	check("attack: range plus both hulls, as the engine's attackReach", ER.Attack(e, me) == 498 and ER.Attack(e, me) == REAL_ENGINE.Verbs.attackReach(e, me), ER.Attack(e, me))
	check("attack: a range already read", ER.Attack(e, me, 600) == 648)
	local o = ER.Of(e, me)
	check("of: no spells or step unless asked", o.attack == 498 and o.spell == 0 and o.step == 0 and o.total == 498 and o.src == "attack", o.total)
end

do -- a no-target area spell reads its radius
	local e = foe({ [0] = spell("necro_pulse", { special = { radius = 475 } }) })
	local o = ER.Of(e, me, { spells = true })
	check("spell: a no-target radius spell reaches its radius plus our hull", o.spell == 499 and o.spellName == "necro_pulse" and o.src == "necro_pulse" and o.total == 499, o.spell)
end

do -- a point or unit-target area spell reads cast range plus radius
	local e = foe({ [0] = spell("lina_array", { cast = 625, special = { radius = 250 } }) })
	local o = ER.Of(e, me, { spells = true })
	check("spell: cast range plus the area's radius", o.spell == 899 and o.total == 899, o.spell)
end

do -- a spell over SpellCap is left out and named
	local e = foe({ [0] = spell("sniper_assassinate", { cast = 2500 }), [1] = spell("test_hex", { cast = 600 }) })
	local o = ER.Of(e, me, { spells = true })
	check("spell: past the cap it is left out and named, the others count", o.scap == "sniper_assassinate" and o.spellName == "test_hex" and o.spell == 624, tostring(o.scap) .. " " .. o.spell)
end

do -- a spell on cooldown is left out
	local e = foe({ [0] = spell("necro_pulse", { special = { radius = 475 }, castable = false }) })
	local o = ER.Of(e, me, { spells = true })
	check("spell: on cooldown it adds nothing", o.spell == 0 and o.total == 498 and o.src == "attack" and o.scap == nil, o.spell)
end

do -- the step and a disable with no damage
	local e = foe({ [0] = spell("bane_nightmare", { cast = 700, dmg = 0 }) })
	local o = ER.Of(e, me, { spells = true, step = true })
	check("step: the enemy's speed times React", math.abs(o.step - 285 * 0.3) < 1e-6 and math.abs(o.total - (498 + 285 * 0.3)) < 1e-6, o.step)
	check("disables: a ready hard disable with no damage is named, not counted", o.sdis == "bane_nightmare" and o.spell == 0, tostring(o.sdis))
end
do -- a caller's own cap, and a no-damage disable counted when asked
	local e = foe({ [0] = spell("sniper_assassinate", { cast = 2500 }), [1] = spell("bane_nightmare", { cast = 700, dmg = 0 }) })
	local o = ER.Of(e, me, { spells = true, spellCap = math.huge })
	check("cap: with no cap the far spell binds and nothing is named", o.spellName == "sniper_assassinate" and o.spell == 2524 and o.scap == nil, tostring(o.scap) .. " " .. o.spell)
	local d = ER.Of(foe({ [0] = spell("bane_nightmare", { cast = 700, dmg = 0 }) }), me, { spells = true, disables = true })
	check("disables: counted when asked, and still named", d.spell == 724 and d.src == "bane_nightmare" and d.total == 724 and d.sdis == "bane_nightmare", d.spell)
end
finish()
