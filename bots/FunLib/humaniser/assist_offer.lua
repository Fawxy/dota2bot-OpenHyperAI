--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local UnitType = ____dota.UnitType
local AbilityClasses = require(GetScriptDirectory().."/FunLib/humaniser/ability_classes")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local SpellReady = require(GetScriptDirectory().."/FunLib/humaniser/spell_ready")
local SpellSecure = require(GetScriptDirectory().."/FunLib/humaniser/spell_secure")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
____exports.SETTINGS = {
    PartnerRadius = 1600,
    Reach = 1400,
    Gap = 5,
    Near = 1000,
    TowerRadius = 2500,
    ListMax = 6
}
local slots = {}
local frames = {}
function ____exports.ResetCache()
    for k in pairs(slots) do
        slots[k] = nil
    end
    for k in pairs(frames) do
        frames[k] = nil
    end
end
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
local function r1(x)
    return math.floor(x * 10 + 0.5) / 10
end
local function r2(x)
    return math.floor(x * 100 + 0.5) / 100
end
local function whole(x)
    return math.floor(x + 0.5)
end
--- The team's heroes attacking a valid enemy hero, read once a frame per team (every bot of it asks).
local function attackers(team, now)
    local known = frames[team]
    if known ~= nil and known.t == now then
        return known.list
    end
    local list = {}
    do
        local i = 1
        while i <= 5 do
            do
                local __continue11
                repeat
                    local m = GetTeamMember(i)
                    if m == nil or m == nil or m:IsNull() or not m:IsAlive() then
                        __continue11 = true
                        break
                    end
                    local tg = m:GetAttackTarget()
                    if tg == nil or tg == nil or tg:IsNull() or not tg:IsHero() or tg:GetTeam() == team then
                        __continue11 = true
                        break
                    end
                    if not tg:IsAlive() or tg:IsIllusion() or not tg:CanBeSeen() then
                        __continue11 = true
                        break
                    end
                    list[#list + 1] = {p = m, e = tg}
                    __continue11 = true
                until true
                if not __continue11 then
                    break
                end
            end
            i = i + 1
        end
    end
    frames[team] = {t = now, list = list}
    return list
end
--- The enemy nearest the hero within reach and the nearest partner on it within the partner radius.
local function situation(bot, list)
    local me = bot:GetLocation()
    local e
    local ed = math.huge
    for ____, c in ipairs(list) do
        do
            local __continue16
            repeat
                if c.p == bot then
                    __continue16 = true
                    break
                end
                if dist(
                    me,
                    c.p:GetLocation()
                ) > ____exports.SETTINGS.PartnerRadius then
                    __continue16 = true
                    break
                end
                local d = dist(
                    me,
                    c.e:GetLocation()
                )
                if d <= ____exports.SETTINGS.Reach and d < ed then
                    ed = d
                    e = c.e
                end
                __continue16 = true
            until true
            if not __continue16 then
                break
            end
        end
    end
    if e == nil then
        return nil
    end
    local at = e:GetLocation()
    local p
    local pd = math.huge
    for ____, c in ipairs(list) do
        do
            local __continue22
            repeat
                if c.e ~= e or c.p == bot then
                    __continue22 = true
                    break
                end
                if dist(
                    me,
                    c.p:GetLocation()
                ) > ____exports.SETTINGS.PartnerRadius then
                    __continue22 = true
                    break
                end
                local d = dist(
                    at,
                    c.p:GetLocation()
                )
                if d < pd then
                    pd = d
                    p = c.p
                end
                __continue22 = true
            until true
            if not __continue22 then
                break
            end
        end
    end
    return p ~= nil and ({p = p, e = e}) or nil
end
function ____exports.DisabledNow(e)
    local u = e
    local ____opt_0 = u.IsStunned
    local ____temp_4 = (____opt_0 and ____opt_0(u)) == true
    if not ____temp_4 then
        local ____opt_2 = u.IsRooted
        ____temp_4 = (____opt_2 and ____opt_2(u)) == true
    end
    local ____temp_4_7 = ____temp_4
    if not ____temp_4_7 then
        local ____opt_5 = u.IsHexed
        ____temp_4_7 = (____opt_5 and ____opt_5(u)) == true
    end
    return ____temp_4_7
end
--- What a hero with `mana` could add on an enemy `d` away: the spells (HeroSpellsOf), E's disabled state, and the pick among them.
function ____exports.Offer(spells, mana, d, disabled)
    local ready = {}
    for ____, s in ipairs(spells.spells) do
        if not AbilityClasses.IsEscape(s.name) then
            ready[#ready + 1] = {
                s = s,
                gap = math.max(0, d - s.range)
            }
        end
    end
    local names = {}
    for ____, r in ipairs(ready) do
        if #names >= ____exports.SETTINGS.ListMax then
            break
        end
        names[#names + 1] = (((((r.s.name .. ":") .. (r.s.key and "k" or "d")) .. ":") .. tostring(whole(r.s.mana))) .. ":") .. tostring(whole(r.gap))
    end
    local list = #names > 0 and table.concat(names, ";") or nil
    local cdN = 0
    local cdLeft
    local minCost
    local blocked = 0
    for ____, w in ipairs(spells.waiting) do
        do
            local __continue35
            repeat
                if AbilityClasses.IsEscape(w.name) then
                    __continue35 = true
                    break
                end
                if w.cd > 0 then
                    cdN = cdN + 1
                    if cdLeft == nil or w.cd < cdLeft then
                        cdLeft = w.cd
                    end
                elseif w.mana > mana then
                    if minCost == nil or w.mana < minCost then
                        minCost = w.mana
                    end
                else
                    blocked = blocked + 1
                end
                __continue35 = true
            until true
            if not __continue35 then
                break
            end
        end
    end
    local inRange = 0
    local paid = 0
    local key
    local dmg
    for ____, r in ipairs(ready) do
        do
            local __continue43
            repeat
                if r.gap > 0 then
                    __continue43 = true
                    break
                end
                inRange = inRange + 1
                if r.s.mana > mana then
                    __continue43 = true
                    break
                end
                paid = paid + 1
                if r.s.key then
                    if key == nil then
                        key = r.s
                    end
                elseif dmg == nil or r.s.dmg > dmg.dmg then
                    dmg = r.s
                end
                __continue43 = true
            until true
            if not __continue43 then
                break
            end
        end
    end
    local pick = key ~= nil and not disabled and key or dmg
    if pick == nil then
        local why
        if #ready > 0 then
            why = inRange == 0 and "range" or (paid == 0 and "mana" or "disabled")
        elseif minCost ~= nil then
            why = "mana"
        elseif cdN > 0 then
            why = "cooldown"
        elseif blocked > 0 then
            why = "block"
        else
            why = "nospell"
        end
        return {
            want = false,
            why = why,
            list = list,
            cdN = cdN > 0 and cdN or nil,
            cdLeft = cdLeft,
            minCost = minCost
        }
    end
    local escape = 0
    for name, cost in pairs(spells.keys) do
        if name ~= pick.name and AbilityClasses.IsEscape(name) and cost > escape then
            escape = cost
        end
    end
    return {
        want = true,
        why = "off",
        list = list,
        cdN = cdN > 0 and cdN or nil,
        cdLeft = cdLeft,
        minCost = minCost,
        pick = pick,
        over = SpellSecure.OverReserve(mana, pick, spells.keys),
        overEscape = mana - pick.mana - escape,
        overNone = mana - pick.mana
    }
end
local function towerOn(bot, e)
    local at = e:GetLocation()
    local hull = e:GetBoundingRadius()
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.TowerRadius, true) or ({})) do
        do
            local __continue59
            repeat
                local tl = t:GetLocation()
                if tl == nil or tl == nil then
                    __continue59 = true
                    break
                end
                if dist(at, tl) <= WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) + hull then
                    return true
                end
                __continue59 = true
            until true
            if not __continue59 then
                break
            end
        end
    end
    return false
end
local function fieldsOf(bot, s, t0, lane)
    local me = bot:GetLocation()
    local at = s.e:GetLocation()
    local d = dist(me, at)
    local mana = bot:GetMana()
    local o = ____exports.Offer(
        SpellReady.HeroSpellsOf(bot),
        mana,
        d,
        ____exports.DisabledNow(s.e)
    )
    local team = bot:GetTeam()
    local enemies = 0
    for ____, u in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue64
            repeat
                if u:IsNull() or not u:IsAlive() or not u:CanBeSeen() or u:IsIllusion() or u:GetTeam() == team then
                    __continue64 = true
                    break
                end
                if dist(
                    me,
                    u:GetLocation()
                ) <= ____exports.SETTINGS.Near then
                    enemies = enemies + 1
                end
                __continue64 = true
            until true
            if not __continue64 then
                break
            end
        end
    end
    local allies = 0
    do
        local i = 1
        while i <= 5 do
            do
                local __continue68
                repeat
                    local m = GetTeamMember(i)
                    if m == nil or m == nil or m:IsNull() or not m:IsAlive() then
                        __continue68 = true
                        break
                    end
                    if dist(
                        at,
                        m:GetLocation()
                    ) <= ____exports.SETTINGS.Near then
                        allies = allies + 1
                    end
                    __continue68 = true
                until true
                if not __continue68 then
                    break
                end
            end
            i = i + 1
        end
    end
    local pick = o.pick
    local fields = {
        {
            "pid",
            bot:GetPlayerID()
        },
        {"kind", "assist"},
        {"go", 0},
        {"want", o.want and 1 or 0},
        {"why", o.why},
        {"src", "shadow"},
        {"lane", lane},
        {
            "slot",
            r1(t0)
        },
        {
            "apid",
            s.p:GetPlayerID()
        },
        {
            "hep",
            s.e:GetPlayerID()
        },
        {
            "aehp",
            r2(s.e:GetHealth() / math.max(
                1,
                s.e:GetMaxHealth()
            ))
        },
        {
            "ahd",
            whole(d)
        },
        {
            "apd",
            whole(dist(
                at,
                s.p:GetLocation()
            ))
        },
        {
            "hhp",
            r2(bot:GetHealth() / math.max(
                1,
                bot:GetMaxHealth()
            ))
        },
        {
            "amn",
            whole(mana)
        },
        {
            "amx",
            whole(bot:GetMaxMana())
        },
        {
            "mode",
            HDebug.ModeName(bot:GetActiveMode())
        },
        {"asl", o.list},
        {"asp", pick and pick.name},
        {"ask", pick ~= nil and (pick.key and "k" or "d") or nil},
        {
            "asc",
            pick ~= nil and whole(pick.mana) or nil
        },
        {
            "asd",
            pick ~= nil and whole(pick.dmg) or nil
        },
        {
            "aov",
            o.over ~= nil and whole(o.over) or nil
        },
        {
            "aoe",
            o.overEscape ~= nil and whole(o.overEscape) or nil
        },
        {
            "aon",
            o.overNone ~= nil and whole(o.overNone) or nil
        },
        {
            "aet",
            towerOn(bot, s.e) and 1 or 0
        },
        {"aen", enemies},
        {"aal", allies},
        {
            "adis",
            ____exports.DisabledNow(s.e) and 1 or 0
        },
        {"acd", o.cdN},
        {
            "acr",
            o.cdLeft ~= nil and r1(o.cdLeft) or nil
        },
        {
            "amc",
            o.minCost ~= nil and whole(o.minCost) or nil
        }
    }
    return {fields = fields, want = o.want}
end
--- The shadow's step, each tick per bot hero. Reads and logs; nothing is ordered.
function ____exports.Shadow(bot)
    if not Telemetry.IsEnabled() or not bot:IsBot() then
        return
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local list = attackers(
        bot:GetTeam(),
        now
    )
    local mine = slots[pid]
    if #list == 0 and mine == nil then
        return
    end
    local held
    if #list > 0 and bot:IsAlive() and LaneConfig.InLaningPhase() then
        held = situation(bot, list)
    end
    if mine ~= nil then
        for epid, slot in pairs(mine) do
            do
                local __continue76
                repeat
                    if slot == nil or now - slot.lastHeld < ____exports.SETTINGS.Gap then
                        __continue76 = true
                        break
                    end
                    mine[epid] = nil
                    if not slot.written then
                        Telemetry.Event("choice", slot.fields)
                    end
                    __continue76 = true
                until true
                if not __continue76 then
                    break
                end
            end
        end
    end
    if held == nil then
        return
    end
    local epid = held.e:GetPlayerID()
    local all = mine or ({})
    slots[pid] = all
    local known = all[epid]
    if known ~= nil and known.written then
        known.lastHeld = now
        return
    end
    local t0 = known ~= nil and known.t0 or now
    local lane = known ~= nil and known.lane or bot:GetAssignedLane()
    local f = fieldsOf(bot, held, t0, lane)
    local slot = known or ({
        t0 = t0,
        lastHeld = now,
        lane = lane,
        written = false,
        fields = f.fields
    })
    all[epid] = slot
    slot.lastHeld = now
    slot.fields = f.fields
    if f.want then
        slot.written = true
        Telemetry.Event("choice", f.fields)
    end
end
return ____exports
