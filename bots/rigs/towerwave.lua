-- Tower-wave rig: server Lua, not bot script. `script_reload_code bots/rigs/towerwave` (sv_cheats) registers one command.
--   rig_tower_wave <team 2|3>   arm the rig for that team's three tier-1 towers ("our" side; the other team's waves are natural)
-- Waves stay natural. Each of our lane creeps is gated once, 150 units past its T1 on the lane axis (T2 -> T1, outwards):
-- a wave of kind keep = {0,1,2,4}[(w + lane) % 4 + 1] (w = wave number, lane 0 top, 1 mid, 2 bot) keeps that many creeps,
-- rooted where they stand for 600 s (a rooted creep still attacks), and the rest die, as do the last wave's survivors. The enemy wave then walks into the
-- T1's reach with that many of our creeps beside the tower. Every 30 s (:00, :30) our towers and heroes are healed.
-- Log lines, all `[RIG] tw ...`: `armed` per lane (T1, axis, reach); `wave` 4 s after a wave's first creep is gated (arrived, kept,
-- killed); `meet` the first time an enemy lane creep is inside reach from a wave's first gating (it may precede the wave line) (our creeps within 1000, enemy
-- creeps in reach and within 1500); `st` once a second while one is inside reach (what the tower attacks, our nearest hero);
-- `lane_end` when a T1 dies; `error`. The think runs on a hero: a plain `map dota` game has no game-mode entity.
local function say(s) print("[RIG] " .. s) end

local LANES = { "top", "mid", "bot" }
local KEEPS = { 0, 1, 2, 4 }

local function targetOf(u)
	local ok, t = pcall(function() return u:GetAggroTarget() end)
	if ok and t ~= nil and not t:IsNull() then return t end
	ok, t = pcall(function() return u:GetAttackTarget() end)
	if ok and t ~= nil and not t:IsNull() then return t end
end

local function laneCreeps(team, c, r, relation)
	local out = {}
	for _, u in ipairs(FindUnitsInRadius(team, c, nil, r, relation, DOTA_UNIT_TARGET_BASIC, 0, 0, false)) do
		if u:IsAlive() and u:GetClassname() == "npc_dota_creep_lane" then table.insert(out, u) end
	end
	return out
end

local function kindOf(u)
	local n = u:GetUnitName()
	if n:find("siege", 1, true) then return "siege" end
	if n:find("_ranged", 1, true) then return "ranged" end
	return "melee"
end

-- Keep rule, decided per creep on arrival (the wave's size is not known yet) from what this wave has kept so far:
--   keep 0: none. keep 1: the first melee. keep 2: the first melee and the first ranged. keep 4: the first four of any kind
--   (so a siege creep is kept only here). Anything else is killed.
local function decide(w, u)
	local k = kindOf(u)
	if w.kept >= w.keep then return false end
	if w.keep == 4 then return true end
	if k == "melee" then return w.byKind.melee == 0 end
	if k == "ranged" then return w.keep == 2 and w.byKind.ranged == 0 end
	return false
end

local function arm(team)
	team = tonumber(team)
	if team ~= DOTA_TEAM_GOODGUYS and team ~= DOTA_TEAM_BADGUYS then return say("tw error team=" .. tostring(team)) end
	local side = team == DOTA_TEAM_GOODGUYS and "goodguys" or "badguys"
	local towers = Entities:FindAllByClassname("npc_dota_tower")
	local function tower(tier, lane)
		for _, t in ipairs(towers) do
			if t:GetTeamNumber() == team and t:GetUnitName():find(side .. "_tower" .. tier .. "_" .. lane, 1, true) then return t end
		end
	end
	local lanes = {}
	for i, name in ipairs(LANES) do
		local t1, t2 = tower(1, name), tower(2, name)
		if t1 == nil or t2 == nil then
			say("tw error no_tower lane=" .. name)
		else
			local p1, p2 = t1:GetAbsOrigin(), t2:GetAbsOrigin()
			local ax, ay = p1.x - p2.x, p1.y - p2.y
			local n = math.sqrt(ax * ax + ay * ay)
			ax, ay = ax / n, ay / n
			local reach = t1:Script_GetAttackRange() + t1:GetHullRadius() + 16
			table.insert(lanes, { name = name, idx = i - 1, t1 = t1, pos = Vector(p1.x, p1.y, 0), ax = ax, ay = ay, reach = reach,
				seen = {}, waves = {}, keptUnits = {}, awaitMeet = nil, lastSt = -1, ended = false })
			say(string.format("tw armed team=%d lane=%s t1=%d,%d axis=%.3f,%.3f reach=%d", team, name, p1.x, p1.y, ax, ay, reach))
		end
	end
	if #lanes == 0 then return end

	local function geom(L, o)
		local dx, dy = o.x - L.pos.x, o.y - L.pos.y
		return dx * L.ax + dy * L.ay, math.abs(-dx * L.ay + dy * L.ax), math.sqrt(dx * dx + dy * dy)
	end

	local function gate(L, t)
		for id, rec in pairs(L.seen) do
			if rec.u:IsNull() or not rec.u:IsAlive() then L.seen[id] = nil end
		end
		local cands = {}
		for _, u in ipairs(laneCreeps(team, L.pos, 4000, DOTA_UNIT_TARGET_TEAM_FRIENDLY)) do
			local id = u:entindex()
			local rec = L.seen[id]
			if rec == nil then
				rec = { u = u, t = t, handled = false }
				L.seen[id] = rec
			end
			if not rec.handled then
				local along, sd, dist = geom(L, u:GetAbsOrigin())
				-- An enemy wave already in reach stops our creeps short of the line: one fighting near the tower is gated where it stands.
				local met = dist <= 1500 and targetOf(u) ~= nil
				if (along >= 150 and sd <= 900 and dist <= 1500) or met then table.insert(cands, { u = u, rec = rec, along = along }) end
			end
		end
		-- the furthest past the tower arrived first
		table.sort(cands, function(p, q) return p.along > q.along end)
		for _, c in ipairs(cands) do
			c.rec.handled = true
			-- A wave is the creeps first seen within one 30 s bucket of the game clock: they spawn together at :00/:30 and are
			-- first seen within a few seconds of each other.
			local wn = math.floor(c.rec.t / 30)
			local w = L.waves[wn]
			if w == nil then
				w = { n = wn, keep = KEEPS[((wn + L.idx) % 4) + 1], arrived = 0, kept = 0, killed = 0, byKind = { melee = 0, ranged = 0, siege = 0 },
					firstHandled = t, logged = false }
				L.waves[wn] = w
				L.awaitMeet = wn
				-- Earlier waves' survivors would add to this wave's count: the kind is how many of ours stand there, so they go.
				for _, old in ipairs(L.keptUnits) do
					if not old:IsNull() and old:IsAlive() then old:ForceKill(false) end
				end
				L.keptUnits = {}
			end
			w.arrived = w.arrived + 1
			if decide(w, c.u) then
				w.kept = w.kept + 1
				w.byKind[kindOf(c.u)] = w.byKind[kindOf(c.u)] + 1
				c.u:AddNewModifier(c.u, nil, "modifier_rooted", { duration = 600 })
				table.insert(L.keptUnits, c.u)
			else
				w.killed = w.killed + 1
				c.u:ForceKill(false)
			end
		end
		for _, w in pairs(L.waves) do
			if not w.logged and t >= w.firstHandled + 4 then
				w.logged = true
				say(string.format("tw wave t=%.1f lane=%s w=%d keep=%d arrived=%d kept=%d killed=%d", t, L.name, w.n, w.keep, w.arrived, w.kept, w.killed))
			end
		end
	end

	local function watch(L, t)
		local enemies = laneCreeps(team, L.pos, 1500, DOTA_UNIT_TARGET_TEAM_ENEMY)
		local inReach = 0
		for _, u in ipairs(enemies) do
			local _, _, dist = geom(L, u:GetAbsOrigin())
			if dist <= L.reach then inReach = inReach + 1 end
		end
		local own = #laneCreeps(team, L.pos, 1000, DOTA_UNIT_TARGET_TEAM_FRIENDLY)
		if inReach > 0 and L.awaitMeet ~= nil then
			say(string.format("tw meet t=%.1f lane=%s w=%d own=%d enemy_in=%d enemy_near=%d", t, L.name, L.awaitMeet, own, inReach, #enemies))
			L.awaitMeet = nil
		end
		if inReach > 0 and math.floor(t) ~= L.lastSt then
			L.lastSt = math.floor(t)
			local tg = targetOf(L.t1)
			local hero, best = "-", 2000
			for _, h in ipairs(HeroList:GetAllHeroes()) do
				if h:GetTeamNumber() == team and h:IsAlive() and not h:IsIllusion() then
					local _, _, d = geom(L, h:GetAbsOrigin())
					if d <= best then best, hero = d, string.format("%d:%d", h:GetPlayerOwnerID(), d) end
				end
			end
			say(string.format("tw st t=%.1f lane=%s own=%d enemy_in=%d tower_on=%s hero=%s", t, L.name, own, inReach,
				tg ~= nil and tg:GetUnitName() or "-", hero))
		end
	end

	local function heal()
		for _, tw in ipairs(towers) do
			if not tw:IsNull() and tw:GetTeamNumber() == team and tw:IsAlive() then tw:SetHealth(tw:GetMaxHealth()) end
		end
		for _, h in ipairs(HeroList:GetAllHeroes()) do
			if h:GetTeamNumber() == team and h:IsAlive() and not h:IsIllusion() then
				h:SetHealth(h:GetMaxHealth())
				h:SetMana(h:GetMaxMana())
			end
		end
	end

	local healed = -1
	HeroList:GetAllHeroes()[1]:SetContextThink("rig_tower_wave", function()
		local t = GameRules:GetDOTATime(false, false)
		if t >= 0 and math.floor(t / 30) ~= healed then
			healed = math.floor(t / 30)
			local ok, err = pcall(heal)
			if not ok then say("tw error heal " .. tostring(err)) end
		end
		for _, L in ipairs(lanes) do
			if not L.ended then
				local ok, err = pcall(function()
					if L.t1:IsNull() or not L.t1:IsAlive() then
						L.ended = true
						say("tw lane_end lane=" .. L.name .. " why=tower")
						return
					end
					gate(L, t)
					watch(L, t)
				end)
				if not ok then say("tw error " .. L.name .. " " .. tostring(err)) end
			end
		end
		return 0.1
	end, 0)
end

Convars:RegisterCommand("rig_tower_wave", function(_, team)
	local ok, err = pcall(arm, team)
	if not ok then say("tw error " .. tostring(err)) end
end, "rig: gate our lane creeps at the tier-1 towers so each wave meets the enemy under the tower", FCVAR_CHEAT)

say("towerwave registered")
