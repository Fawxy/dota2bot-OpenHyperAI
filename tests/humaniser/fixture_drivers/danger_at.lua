-- Driver: Danger.At (the danger parts for a walk from the hero to a place over `secs`) on a world built from a replay frame
-- (tools/hlog/replay_world.js) or cut from a log; real map coordinates. The world and its API answers: cut_world.lua.
-- world: as cut_world.lua, plus place {x, y}, secs (absent: the gate horizon), sight [[x, y, r]] (what the bot's team sees: a point is
--        visible inside any disc; absent: everything is), and hn (alive enemy heroes never sighted).
-- Observation: parts {secs, dn, dbu, dal, dtw, nos, reach [{pid, dist, exp, dmg}], away [{pid, tss, dist}]}, the begin line's fields
-- without the rounding (danger.ts Fields).
local cutWorld = dofile(HARNESS_DIR .. "/fixture_drivers/cut_world.lua")

return function(fx)
	local w = fx.world
	local cw = cutWorld(w)
	local sight = w.sight
	if sight ~= nil then
		function IsLocationVisible(v)
			for _, d in ipairs(sight) do
				if (v.x - d[1]) ^ 2 + (v.y - d[2]) ^ 2 <= d[3] ^ 2 then return true end
			end
			return false
		end
	end
	local p = require("bots/FunLib/humaniser/danger").At(cw.bot, Vector(w.place.x, w.place.y), w.secs)
	local reach, away = {}, {}
	for _, e in ipairs(p.reach) do reach[#reach + 1] = { pid = e.pid, dist = e.dist, exp = e.exp, dmg = e.dmg } end
	for _, m in ipairs(p.away) do away[#away + 1] = { pid = m.pid, tss = m.tss, dist = m.dist } end
	return {
		parts = { secs = p.secs, dn = #p.reach, dbu = p.burst, dal = p.allies, dtw = p.tower and 1 or 0, nos = p.nos, reach = reach, away = away },
	}
end
