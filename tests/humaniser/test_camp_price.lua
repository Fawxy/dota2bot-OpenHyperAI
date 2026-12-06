dofile(HARNESS_DIR .. "/lane_world.lua")
-- A hero's measured clear price (camp_price.ts, slice oha-camp-price): the factors learned from its clears, how they are taken (mean
-- seconds, worst HP, the last three), the casts-on and casts-off sets, the price they give, and the guard's projection of the rest.
LaneFresh({ Enable = true }, { skill = 1, telemetry = { Enable = false } })
local CP = require("bots/FunLib/humaniser/camp_price")

-- A clear the model priced at 8 s and 0.2 of max HP gross, which took 12 s and cost 0.1, killing the whole pool, no mana.
local function clear(o)
	local m = { msecs = 8, mgross = 0.2, secs = 12, gross = 0.1, share = 1, spend = 0 }
	for k, v in pairs(o or {}) do m[k] = v end
	return m
end

do -- one clear: its ratios are actual over the model's for the part of the pool killed
	CP.ResetCache()
	local r = CP.Learn(1, clear())
	check("learn: 12 s against 8 s is a seconds factor of 1.5, 0.1 against 0.2 an HP factor of 0.5", near(r.fs, 1.5) and near(r.fh, 0.5) and not r.casts, r.fs .. " " .. r.fh)
	local f = CP.FactorsFor(1, 0)
	check("learn: the next price uses them, from one clear of the set without casts", f.set == "off" and f.n == 1 and near(f.fs, 1.5) and near(f.fh, 0.5), f.set .. " " .. f.n)
	r = CP.Learn(2, clear({ secs = 6, gross = 0.05, share = 0.5 }))
	check("learn: half the pool killed in 6 s and 0.05 is measured against half the model: the same factors", near(r.fs, 1.5) and near(r.fh, 0.5), r.fs .. " " .. r.fh)
	check("learn: a clear that killed under 0.3 of the pool teaches nothing", CP.Learn(3, clear({ share = 0.25 })) == nil and CP.FactorsFor(3, 0).set == "none")
	check("learn: a camp that barely hits the hero is measured against 0.01 of max HP, not a ratio over nothing",
		near(CP.Learn(4, clear({ mgross = 0, gross = 0.02 })).fh, 2))
end

do -- pessimism: seconds the mean of the last three clears, HP the worst of them
	CP.ResetCache()
	CP.Learn(1, clear({ secs = 8, gross = 0.4 }))
	CP.Learn(1, clear({ secs = 16, gross = 0.1 }))
	CP.Learn(1, clear({ secs = 24, gross = 0.12 }))
	local f = CP.FactorsFor(1, 0)
	check("pessimism: seconds factor the mean (1, 2, 3 -> 2), HP factor the worst (2, 0.5, 0.6 -> 2)", near(f.fs, 2) and near(f.fh, 2) and f.n == 3, f.fs .. " " .. f.fh)
	CP.Learn(1, clear({ secs = 8, gross = 0.14 }))
	f = CP.FactorsFor(1, 0)
	check("pessimism: a fourth clear drops the oldest, so its bad HP no longer counts (worst of 0.5, 0.6, 0.7)", near(f.fh, 0.7) and near(f.fs, 2) and f.n == 3, f.fs .. " " .. f.fh)
end

do -- casts: clears that spent mana are kept apart, and a hero under their spend is priced from those that did not
	CP.ResetCache()
	CP.Learn(1, clear({ secs = 4, gross = 0.04, spend = 80 }))
	local f = CP.FactorsFor(1, 100)
	check("casts: with only a casting clear and the mana for it, its factors", f.set == "on" and near(f.fs, 0.5) and near(f.fh, 0.2) and near(f.spend, 80), f.set)
	f = CP.FactorsFor(1, 50)
	check("casts: under the 80 it spent and no clear without casts, the model with the first-clear margin", f.set == "none" and near(f.fs, 1) and near(f.fh, CP.SETTINGS.FirstHP), f.set)
	CP.Learn(1, clear({ spend = 10 }))
	f = CP.FactorsFor(1, 50)
	check("casts: a clear spending under 30 is one without casts, and prices the hero short of mana", f.set == "off" and near(f.fs, 1.5) and near(f.fh, 0.5), f.set)
	check("casts: with the mana, the casting clear's factors again", CP.FactorsFor(1, 80).set == "on")
end

do -- the price: the model's answer times the factors, less the regen over the scaled seconds
	local p = CP.Price(10, 0.2, { fs = 2, fh = 1, n = 1, set = "off" }, 2, 1000)
	check("price: 10 s x 2 = 20 s; 0.2 gross less 20 s x 2 HP over 1,000 = 0.16", near(p.secs, 20) and near(p.hp, 0.16), p.secs .. " " .. p.hp)
	p = CP.Price(10, 0.2, CP.FactorsFor(99, 0), 0, 1000)
	check("price: with no factor the HP is the model's times 1.5, the seconds the model's", near(p.secs, 10) and near(p.hp, 0.3), p.hp)
end

do -- the guard's projection: the rest costs what the clear has cost so far per HP of pool killed
	check("guard: 0.2 lost killing 600 of a 900 pool leaves 300 to cost 0.1", near(CP.RestCost(0.2, 600, 300), 0.1))
	check("guard: nothing killed, no projection", CP.RestCost(0.2, 0, 900) == nil)
	check("guard: HP gained since the engage projects no cost", near(CP.RestCost(-0.05, 300, 600), 0))
end

finish()
