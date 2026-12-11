--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ObjectAssign(target, ...)
    local sources = {...}
    for i = 1, #sources do
        local source = sources[i]
        for key in pairs(source) do
            target[key] = source[key]
        end
    end
    return target
end

local function __TS__ArrayMap(self, callbackfn, thisArg)
    local result = {}
    for i = 1, #self do
        result[i] = callbackfn(thisArg, self[i], i - 1, self)
    end
    return result
end

local function __TS__ArraySort(self, compareFn)
    if compareFn ~= nil then
        table.sort(
            self,
            function(a, b) return compareFn(nil, a, b) < 0 end
        )
    else
        table.sort(self)
    end
    return self
end
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local UnitType = ____dota.UnitType
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
____exports.SETTINGS = {RunFor = 3}
--- How far an unseen enemy may have run since its sighting: its speed over the seconds unseen, capped at `RunFor`.
function ____exports.Run(speed, tss)
    return speed * math.min(
        math.max(tss, 0),
        ____exports.SETTINGS.RunFor
    )
end
local frames = {}
local speeds = {}
local bodies = {}
local scans = 0
--- Drops the frames and the stored speeds (tests; a new game).
function ____exports.ResetCache()
    frames = {}
    speeds = {}
    bodies = {}
    scans = 0
end
--- How many team frames were read since the last ResetCache.
function ____exports.Scans()
    return scans
end
local function valid(u)
    return u ~= nil and u ~= nil and not u:IsNull() and u:IsAlive() and not u:IsIllusion() and u:CanBeSeen()
end
local function frameOf(team, now)
    local known = frames[team]
    if known ~= nil and known.t == now then
        return known
    end
    scans = scans + 1
    local store = speeds[team] or ({})
    speeds[team] = store
    local body = bodies[team] or ({})
    bodies[team] = body
    local inSight = {}
    for ____, u in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue8
            repeat
                if not valid(u) or u:GetTeam() == team then
                    __continue8 = true
                    break
                end
                inSight[u:GetPlayerID()] = u
                __continue8 = true
            until true
            if not __continue8 then
                break
            end
        end
    end
    local list = {}
    for ____, p in ipairs(Threat.EnemyPlayers(team)) do
        do
            local __continue11
            repeat
                local u = p.alive and inSight[p.pid] or nil
                local loc = u ~= nil and u:GetLocation() or nil
                if u ~= nil and loc ~= nil and loc ~= nil then
                    local sp = u:GetCurrentMovementSpeed()
                    if sp ~= nil and sp > 0 then
                        store[p.pid] = sp
                    end
                    local rg = u:GetAttackRange()
                    local hl = u:GetBoundingRadius()
                    if rg ~= nil and hl ~= nil then
                        body[p.pid] = {rg, hl}
                    end
                    list[#list + 1] = {
                        pid = p.pid,
                        at = loc,
                        tss = 0,
                        alive = true,
                        seen = true,
                        speed = sp,
                        range = rg,
                        hull = hl,
                        unit = u
                    }
                    __continue11 = true
                    break
                end
                local s = Threat.SightingOf(team, p.pid)
                if s == nil then
                    __continue11 = true
                    break
                end
                local ____p_pid_4 = p.pid
                local ____s_location_5 = s.location
                local ____s_time_since_seen_6 = s.time_since_seen
                local ____p_alive_7 = p.alive
                local ____store_p_pid_8 = store[p.pid]
                local ____opt_0 = body[p.pid]
                local ____temp_9 = ____opt_0 and ____opt_0[1]
                local ____opt_2 = body[p.pid]
                list[#list + 1] = {
                    pid = ____p_pid_4,
                    at = ____s_location_5,
                    tss = ____s_time_since_seen_6,
                    alive = ____p_alive_7,
                    seen = false,
                    speed = ____store_p_pid_8,
                    range = ____temp_9,
                    hull = ____opt_2 and ____opt_2[2]
                }
                __continue11 = true
            until true
            if not __continue11 then
                break
            end
        end
    end
    local f = {t = now, list = list}
    frames[team] = f
    return f
end
--- Every enemy hero `team` can place, in player id order: in sight now, or with a sighting (alive or dead). A hero
-- never seen is left out. A fresh copy for each asker; the vectors and handles are shared.
function ____exports.Enemies(team)
    return __TS__ArrayMap(
        frameOf(
            team,
            DotaTime()
        ).list,
        function(____, e) return __TS__ObjectAssign({}, e) end
    )
end
--- The alive enemy heroes out of sight whose last-seen place is within `radius` of `at`, nearest first.
function ____exports.UnseenNear(team, at, radius)
    local out = {}
    for ____, e in ipairs(frameOf(
        team,
        DotaTime()
    ).list) do
        do
            local __continue20
            repeat
                if e.seen or not e.alive then
                    __continue20 = true
                    break
                end
                local d = math.sqrt((e.at.x - at.x) ^ 2 + (e.at.y - at.y) ^ 2)
                if d <= radius then
                    out[#out + 1] = __TS__ObjectAssign({}, e, {dist = d})
                end
                __continue20 = true
            until true
            if not __continue20 then
                break
            end
        end
    end
    __TS__ArraySort(
        out,
        function(____, a, b) return a.dist - b.dist end
    )
    return out
end
--- The alive enemy heroes in sight within `radius` of `at`: pid and place only, no copy of the entry.
function ____exports.SeenPlaces(team, at, radius)
    local out = {}
    for ____, e in ipairs(frameOf(
        team,
        DotaTime()
    ).list) do
        do
            local __continue26
            repeat
                if not e.seen then
                    __continue26 = true
                    break
                end
                local dx = e.at.x - at.x
                local dy = e.at.y - at.y
                if dx * dx + dy * dy <= radius * radius then
                    out[#out + 1] = {pid = e.pid, x = e.at.x, y = e.at.y}
                end
                __continue26 = true
            until true
            if not __continue26 then
                break
            end
        end
    end
    return out
end
--- The nearest alive enemy hero in sight within `radius` of `at` and its distance, or undefined.
function ____exports.NearestSeen(team, at, radius)
    local best
    for ____, e in ipairs(frameOf(
        team,
        DotaTime()
    ).list) do
        do
            local __continue31
            repeat
                if not e.seen then
                    __continue31 = true
                    break
                end
                local d = math.sqrt((e.at.x - at.x) ^ 2 + (e.at.y - at.y) ^ 2)
                if d <= radius and (best == nil or d < best.dist) then
                    best = {pid = e.pid, dist = d}
                end
                __continue31 = true
            until true
            if not __continue31 then
                break
            end
        end
    end
    return best
end
--- The radius the snapshot's `vd` and `fog` look within (judgement: a chase's length, near OHA retreat's 3,200 last-seen radius).
____exports.SNAP_RADIUS = 3000
--- The snapshot's two fields for `bot` (events.ts `vd`, `fog`): the nearest enemy hero in sight, and those out of sight nearby.
function ____exports.SnapOf(bot)
    local team = bot:GetTeam()
    local at = bot:GetLocation()
    local near = ____exports.NearestSeen(team, at, ____exports.SNAP_RADIUS)
    local parts = {}
    for ____, e in ipairs(____exports.UnseenNear(team, at, ____exports.SNAP_RADIUS)) do
        parts[#parts + 1] = (((tostring(e.pid) .. ":") .. tostring(math.floor(e.dist))) .. ":") .. tostring(math.floor(e.tss * 10 + 0.5) / 10)
    end
    return {
        vd = near ~= nil and math.floor(near.dist) or nil,
        fog = #parts > 0 and table.concat(parts, ";") or nil
    }
end
return ____exports
