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
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local Shop = ____dota.Shop
local Team = ____dota.Team
local Tower = ____dota.Tower
local UnitType = ____dota.UnitType
local SpellReady = require(GetScriptDirectory().."/FunLib/humaniser/spell_ready")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
____exports.SETTINGS = {
    Window = 3,
    Every = 1,
    Until = 1200,
    CastCap = 1200,
    FountainReach = 1200,
    TtkCap = 30,
    Scan = 1600,
    SeenWithin = 5,
    FogSpeed = 350,
    FogRunCap = 1200,
    MinSpeed = 100,
    MinWindow = 0.5
}
local MAX_PLAYER_ID = 23
local TOWER_IDS = {
    {Tower.Top1, 1},
    {Tower.Top2, 2},
    {Tower.Top3, 3},
    {Tower.Mid1, 1},
    {Tower.Mid2, 2},
    {Tower.Mid3, 3},
    {Tower.Bot1, 1},
    {Tower.Bot2, 2},
    {Tower.Bot3, 3},
    {Tower.Base1, 4},
    {Tower.Base2, 4}
}
local function d2(ax, ay, bx, by)
    return math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by))
end
--- Seconds for a mover at `speed` to cover what is left of `gap`: the distance to the edge of a reach, 0 once inside.
local function secs(gap, speed)
    return math.max(0, gap) / math.max(____exports.SETTINGS.MinSpeed, speed)
end
--- A window rounded up to half a second and no shorter than `MinWindow`.
local function windowOf(eta)
    return math.max(
        ____exports.SETTINGS.MinWindow,
        math.ceil((____exports.SETTINGS.Window - eta) * 2 - 1e-9) / 2
    )
end
--- Seconds until `mover` is in reach of `foe`: the gap beyond its reach and both hulls, at its speed.
local function arrival(mx, my, mHull, mReach, mSpeed, fx, fy, fHull)
    return secs(
        d2(mx, my, fx, fy) - mReach - mHull - fHull,
        mSpeed
    )
end
function ____exports.Assess(i)
    local T = ____exports.SETTINGS.Window
    local near = {}
    local etas = {}
    local eta
    do
        local k = 0
        while k < #i.foes do
            do
                local __continue7
                repeat
                    local f = i.foes[k + 1]
                    if d2(i.x, i.y, f.x, f.y) > ____exports.SETTINGS.Scan then
                        __continue7 = true
                        break
                    end
                    local e = arrival(
                        f.x,
                        f.y,
                        f.hull,
                        f.reach,
                        f.speed,
                        i.x,
                        i.y,
                        i.hull
                    )
                    near[#near + 1] = k
                    etas[k + 1] = e
                    if eta == nil or e < eta then
                        eta = e
                    end
                    __continue7 = true
                until true
                if not __continue7 then
                    break
                end
            end
            k = k + 1
        end
    end
    local dmg = 0
    local stn = 0
    local stm = 0
    local slw = 0
    local inReach = {}
    for ____, k in ipairs(near) do
        do
            local __continue10
            repeat
                if etas[k + 1] > T then
                    __continue10 = true
                    break
                end
                local f = i.foes[k + 1]
                inReach[#inReach + 1] = k
                dmg = dmg + f.dmgOnMe(windowOf(etas[k + 1]))
                stn = stn + f.stun
                stm = math.max(stm, f.stun)
                slw = slw + f.slow
                __continue10 = true
            until true
            if not __continue10 then
                break
            end
        end
    end
    local wt
    local otw = 0
    for ____, t in ipairs(i.ours) do
        local d = d2(i.x, i.y, t.x, t.y)
        local gap = d - (t.reach + i.hull)
        local w = secs(gap, i.speed)
        if wt == nil or w < wt then
            wt = w
        end
        if gap <= 0 and (otw == 0 or t.tier < otw) then
            otw = t.tier
        end
    end
    local wf = secs(
        d2(i.x, i.y, i.fountain.x, i.fountain.y) - ____exports.SETTINGS.FountainReach,
        i.speed
    )
    local wc = wt ~= nil and math.min(wt, wf) or wf
    local etw = 0
    for ____, t in ipairs(i.theirs) do
        if d2(i.x, i.y, t.x, t.y) <= t.reach + i.hull then
            etw = 1
        end
    end
    local mg
    if eta ~= nil then
        mg = eta >= wc and eta - wc or eta - wc - stm
    end
    local ottk
    local na = 0
    local helping = {}
    for ____, k in ipairs(inReach) do
        local f = i.foes[k + 1]
        local sum = 0
        do
            local m = 0
            while m < #i.mates do
                do
                    local __continue22
                    repeat
                        local a = i.mates[m + 1]
                        local e = arrival(
                            a.x,
                            a.y,
                            a.hull,
                            a.reach(),
                            a.speed,
                            f.x,
                            f.y,
                            f.hull
                        )
                        if e > T then
                            __continue22 = true
                            break
                        end
                        if not a.self and helping[m] ~= true then
                            helping[m] = true
                            na = na + 1
                        end
                        sum = sum + a.dmgOn(
                            k,
                            windowOf(e)
                        )
                        __continue22 = true
                    until true
                    if not __continue22 then
                        break
                    end
                end
                m = m + 1
            end
        end
        local ttk = sum > 0 and math.min(____exports.SETTINGS.TtkCap, f.hp * T / sum) or ____exports.SETTINGS.TtkCap
        if ottk == nil or ttk < ottk then
            ottk = ttk
        end
    end
    local tttk = dmg > 0 and math.min(____exports.SETTINGS.TtkCap, i.hp * T / dmg) or nil
    local fog = 0
    for ____, p in ipairs(i.fog) do
        local run = math.min(____exports.SETTINGS.FogSpeed * p.seenAgo, ____exports.SETTINGS.FogRunCap)
        if d2(i.x, i.y, p.x, p.y) <= ____exports.SETTINGS.Scan + run then
            fog = fog + 1
        end
    end
    local cls
    if dmg >= i.hp then
        cls = "lethal"
    elseif mg ~= nil and mg < 0 then
        cls = "zone"
    elseif #inReach > 0 then
        cls = "chip"
    else
        cls = "safe"
    end
    return {
        hp = i.hp,
        hpp = math.floor(i.hp / math.max(1, i.hpMax) * 100 + 0.5),
        dmg = dmg,
        stn = stn,
        stm = stm,
        slw = slw,
        ne = #inReach,
        vis = #near,
        fog = fog,
        eta = eta,
        wt = wt,
        wf = wf,
        wc = wc,
        mg = mg,
        otw = otw,
        etw = etw,
        na = na,
        ottk = ottk,
        tttk = tttk,
        cls = cls
    }
end
local frames = {}
local scans = 0
local lastAt = {}
local positions
--- Clears the frames and cadence. Called by tests; hooked nowhere in the bot, as AssistOffer's and HarassOffer's are not (a frame is keyed by `DotaTime()` and goes stale on its own).
function ____exports.ResetCache()
    frames = {}
    scans = 0
    for k in pairs(lastAt) do
        lastAt[k] = nil
    end
end
--- How many team frames were scanned since the last ResetCache.
function ____exports.Scans()
    return scans
end
--- Replaces where the enemies are taken to be (a later fog memory read); undefined restores the default.
function ____exports.SetPositions(fn)
    positions = fn
end
local function sane(u)
    return u ~= nil and u ~= nil and not u:IsNull() and u:IsAlive()
end
--- Every enemy hero alive and in sight now, plus each alive one out of sight that was last seen within `SeenWithin`.
local function defaultPositions(team)
    local out = {}
    local seen = {}
    for ____, u in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue40
            repeat
                if not sane(u) or u:IsIllusion() or not u:CanBeSeen() or u:GetTeam() == team then
                    __continue40 = true
                    break
                end
                local at = u:GetLocation()
                if at == nil or at == nil then
                    __continue40 = true
                    break
                end
                seen[u:GetPlayerID()] = true
                out[#out + 1] = {
                    pid = u:GetPlayerID(),
                    at = at,
                    unit = u,
                    seenAgo = 0
                }
                __continue40 = true
            until true
            if not __continue40 then
                break
            end
        end
    end
    local enemy = team == Team.Radiant and Team.Dire or Team.Radiant
    do
        local pid = 0
        while pid <= MAX_PLAYER_ID do
            do
                local __continue44
                repeat
                    if seen[pid] == true or GetTeamForPlayer(pid) ~= enemy or not IsHeroAlive(pid) then
                        __continue44 = true
                        break
                    end
                    local info = GetHeroLastSeenInfo(pid)[1]
                    if info == nil or info.time_since_seen > ____exports.SETTINGS.SeenWithin then
                        __continue44 = true
                        break
                    end
                    out[#out + 1] = {pid = pid, at = info.location, seenAgo = info.time_since_seen}
                    __continue44 = true
                until true
                if not __continue44 then
                    break
                end
            end
            pid = pid + 1
        end
    end
    return out
end
--- The farthest this unit's spells or attack reach: its attack range, or the longest cast range of a spell it can cast now (within `CastCap`).
local function reachOf(u)
    local reach = u:GetAttackRange()
    do
        local slot = 0
        while slot < 6 do
            do
                local __continue48
                repeat
                    local a = u:GetAbilityInSlot(slot)
                    if a == nil or a == nil or a:IsNull() or a:IsHidden() or a:IsPassive() or not a:IsFullyCastable() then
                        __continue48 = true
                        break
                    end
                    local r = a:GetCastRange()
                    if type(r) == "number" and r >= 1 and r <= ____exports.SETTINGS.CastCap and r > reach then
                        reach = r
                    end
                    __continue48 = true
                until true
                if not __continue48 then
                    break
                end
            end
            slot = slot + 1
        end
    end
    return reach
end
local function bodyOf(u, at)
    return {
        unit = u,
        pid = u:GetPlayerID(),
        x = at.x,
        y = at.y,
        hull = u:GetBoundingRadius(),
        speed = u:GetCurrentMovementSpeed(),
        hp = u:GetHealth()
    }
end
--- A team's standing towers. An enemy tower may be in the fog, where it answers with a wrong attack range and TowerReach would cache
-- that for the whole game for every reader (Threat, retreat, sustain): so an enemy tower takes the game's reach, read from a tower the
-- team sees (WorldFacts.Reach), and TowerReach is asked of our own towers only.
local function towersOf(team, enemy)
    local out = {}
    local shared = enemy and WorldFacts.Reach(Threat.SETTINGS.TowerReach) or 0
    for ____, ____value in ipairs(TOWER_IDS) do
        local id = ____value[1]
        local tier = ____value[2]
        do
            local __continue53
            repeat
                local t = GetTower(team, id)
                if not sane(t) then
                    __continue53 = true
                    break
                end
                local at = t:GetLocation()
                if at == nil or at == nil then
                    __continue53 = true
                    break
                end
                out[#out + 1] = {
                    x = at.x,
                    y = at.y,
                    reach = enemy and shared or WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach),
                    tier = tier
                }
                __continue53 = true
            until true
            if not __continue53 then
                break
            end
        end
    end
    return out
end
local function frameOf(team, now)
    local known = frames[team]
    if known ~= nil and known.t == now then
        return known
    end
    scans = scans + 1
    local enemy = team == Team.Radiant and Team.Dire or Team.Radiant
    local foes = {}
    local fog = {}
    for ____, p in ipairs((positions or defaultPositions)(team)) do
        do
            local __continue59
            repeat
                if p.unit == nil then
                    fog[#fog + 1] = {x = p.at.x, y = p.at.y, seenAgo = p.seenAgo}
                    __continue59 = true
                    break
                end
                local b = bodyOf(p.unit, p.at)
                foes[#foes + 1] = __TS__ObjectAssign(
                    {},
                    b,
                    {
                        reach = reachOf(p.unit),
                        stun = p.unit:GetStunDuration(true),
                        slow = p.unit:GetSlowDuration(true)
                    }
                )
                __continue59 = true
            until true
            if not __continue59 then
                break
            end
        end
    end
    local mates = {}
    do
        local i = 1
        while i <= 5 do
            do
                local __continue62
                repeat
                    local m = GetTeamMember(i)
                    if not sane(m) then
                        __continue62 = true
                        break
                    end
                    local at = m:GetLocation()
                    if at == nil or at == nil then
                        __continue62 = true
                        break
                    end
                    mates[#mates + 1] = bodyOf(m, at)
                    __continue62 = true
                until true
                if not __continue62 then
                    break
                end
            end
            i = i + 1
        end
    end
    local home = GetShopLocation(team, Shop.Home)
    local f = {
        t = now,
        team = team,
        foes = foes,
        mates = mates,
        ours = towersOf(team, false),
        theirs = towersOf(enemy, true),
        fog = fog,
        fountain = {x = home.x, y = home.y},
        reaches = {},
        damage = {},
        scans = 1
    }
    frames[team] = f
    return f
end
local function reachMemo(f, b)
    local known = f.reaches[b.pid]
    if known ~= nil then
        return known
    end
    local r = reachOf(b.unit)
    f.reaches[b.pid] = r
    return r
end
local function damageOf(f, from, to, w)
    local key = (((tostring(from.pid) .. ":") .. tostring(to.pid)) .. ":") .. tostring(w)
    local known = f.damage[key]
    if known ~= nil then
        return known
    end
    local d = SpellReady.DamageOn(from.unit, to.unit, w)
    f.damage[key] = d
    return d
end
local function inputOf(f, bot, at)
    local me = {
        unit = bot,
        pid = bot:GetPlayerID(),
        x = at.x,
        y = at.y,
        hull = bot:GetBoundingRadius(),
        speed = bot:GetCurrentMovementSpeed(),
        hp = bot:GetHealth()
    }
    return {
        x = at.x,
        y = at.y,
        hp = me.hp,
        hpMax = bot:GetMaxHealth(),
        hull = me.hull,
        speed = me.speed,
        foes = __TS__ArrayMap(
            f.foes,
            function(____, e) return {
                x = e.x,
                y = e.y,
                hull = e.hull,
                reach = e.reach,
                speed = e.speed,
                hp = e.hp,
                stun = e.stun,
                slow = e.slow,
                dmgOnMe = function(w) return damageOf(f, e, me, w) end
            } end
        ),
        mates = __TS__ArrayMap(
            f.mates,
            function(____, a)
                local ____self = a.unit == bot
                local body = ____self and me or a
                return {
                    x = body.x,
                    y = body.y,
                    hull = body.hull,
                    reach = function() return reachMemo(f, body) end,
                    speed = body.speed,
                    self = ____self,
                    dmgOn = function(foe, w) return damageOf(f, body, f.foes[foe + 1], w) end
                }
            end
        ),
        ours = f.ours,
        theirs = f.theirs,
        fog = f.fog,
        fountain = f.fountain
    }
end
--- The read for this hero standing at `place` instead of where it is (the fight join's spot beside its target), from the same team
-- frame as the logged line. Runs with telemetry off; nothing is logged.
function ____exports.At(bot, place)
    return ____exports.Assess(inputOf(
        frameOf(
            bot:GetTeam(),
            DotaTime()
        ),
        bot,
        place
    ))
end
local function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
local function whole(x)
    return math.floor(x + 0.5)
end
local function one(x)
    local ____temp_0
    if x == nil then
        ____temp_0 = nil
    else
        ____temp_0 = r1(x)
    end
    return ____temp_0
end
local function line(bot, now)
    local at = bot:GetLocation()
    if at == nil or at == nil then
        return
    end
    local d = ____exports.Assess(inputOf(
        frameOf(
            bot:GetTeam(),
            now
        ),
        bot,
        at
    ))
    Telemetry.Event(
        "danger",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {
                "hp",
                whole(d.hp)
            },
            {"hpp", d.hpp},
            {
                "dmg",
                whole(d.dmg)
            },
            {
                "stn",
                r1(d.stn)
            },
            {
                "stm",
                r1(d.stm)
            },
            {
                "slw",
                r1(d.slw)
            },
            {"ne", d.ne},
            {"vis", d.vis},
            {"fog", d.fog},
            {
                "eta",
                one(d.eta)
            },
            {
                "wt",
                one(d.wt)
            },
            {
                "wf",
                r1(d.wf)
            },
            {
                "wc",
                r1(d.wc)
            },
            {
                "mg",
                one(d.mg)
            },
            {"otw", d.otw},
            {"etw", d.etw},
            {"na", d.na},
            {
                "ottk",
                one(d.ottk)
            },
            {
                "tttk",
                one(d.tttk)
            },
            {"cls", d.cls}
        }
    )
end
--- The step: one line per living bot hero per `Every` seconds up to `Until`. Reads and logs; nothing is ordered, and a fault is reported and swallowed.
function ____exports.Tick(bot)
    if not Telemetry.IsEnabled() or Telemetry.Get().Danger ~= true then
        return
    end
    local now = DotaTime()
    if now < 0 or now > ____exports.SETTINGS.Until then
        return
    end
    if not bot:IsBot() or not bot:IsHero() or bot:IsIllusion() or not bot:IsAlive() then
        return
    end
    local pid = bot:GetPlayerID()
    local last = lastAt[pid]
    if last ~= nil and now - last < ____exports.SETTINGS.Every - 0.000001 then
        return
    end
    lastAt[pid] = now
    local ok, err = pcall(line, bot, now)
    if not ok then
        Telemetry.Failed("DangerRead.Tick", err)
    end
end
return ____exports
