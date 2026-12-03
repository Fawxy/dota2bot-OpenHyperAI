dofile(HARNESS_DIR .. "/lane_world.lua")
-- The walk-in probe's pure rules (walk_probe.ts): when an opportunity opens and why a release is logged.

local W = require("bots/FunLib/humaniser/walk_probe")

local function opp(over)
	local f = { alive = true, laning = true, hp = 0.8, busy = false, due = 1.5, gap = 250, walk = 0.9, enemyMargin = 120, towerClear = true }
	for k, v in pairs(over or {}) do f[k] = v end
	return f
end

check("opportunity opens for a creep due soon, out of reach, with the swing point clear", W.Why(opp()) == nil)

-- Controls: each gate alone refuses, so none of them is satisfied by the default state.
local refused = {
	{ { alive = false }, "dead" }, { { laning = false }, "mode" }, { { hp = 0.39 }, "hp" }, { { busy = true }, "busy" },
	{ { due = 2.6 }, "early" }, { { gap = 100 }, "near" }, { { walk = 2.6 }, "far" }, { { enemyMargin = 0 }, "enemy" },
	{ { towerClear = false }, "tower" },
}
for _, r in ipairs(refused) do
	local got = W.Why(opp(r[1]))
	check("no opportunity: " .. r[2], got == r[2], tostring(got))
end
check("edges that still open: 40% HP, due at the lead, walk at the cap, gap just over", W.Why(opp({ hp = 0.4, due = 2.5, walk = 2.5, gap = 101 })) == nil)

local function rel(over)
	local f = { push = true, gone = false, gap = 200, attacking = false, laning = true, elapsed = 0.5, walk = 1 }
	for k, v in pairs(over or {}) do f[k] = v end
	return W.Release(f)
end
check("a push in progress has no release", rel() == nil)
check("reach", rel({ gap = 0 }) == "reach")
check("attack ends a push", rel({ attacking = true }) == "attack")
check("mode ends a push", rel({ laning = false }) == "mode")
check("gone", rel({ gone = true, gap = -1 }) == "gone")
check("cap is walk plus one second", rel({ elapsed = 1.99 }) == nil and rel({ elapsed = 2 }) == "cap")
check("a dead creep is gone, not reach, though its gap reads 0", rel({ gone = true, gap = 0 }) == "gone")
check("none draw ignores attack and mode", rel({ push = false, attacking = true, laning = false }) == nil)
check("none draw still releases on reach, gone and cap", rel({ push = false, gap = 0 }) == "reach" and rel({ push = false, gone = true, gap = -1 }) == "gone" and rel({ push = false, elapsed = 2 }) == "cap")

finish()
