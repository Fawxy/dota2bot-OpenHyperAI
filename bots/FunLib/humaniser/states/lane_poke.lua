--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local UnitType = ____dota.UnitType
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local Threat = require(GetScriptDirectory().."/FunLib/humaniser/threat")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
____exports.SETTINGS = {
    StepIn = 200,
    OwnHp = 0.7,
    Radius = 1600,
    Late = 1,
    Gap = 0.6
}
--- The attack animations (engine lasthit.ts).
local ACTIVITY_ATTACK = 1503
local ACTIVITY_ATTACK2 = 1504
--- Why a hero does not start a poke; undefined when it does. `cooldown` is asked at the start only (`started` leaves it out).
function ____exports.Refusal(i, started)
    if i.hp < ____exports.SETTINGS.OwnHp then
        return "hp"
    end
    if i.targeted then
        return "targeted"
    end
    local step = math.max(0, i.dist - i.reach)
    if step > ____exports.SETTINGS.StepIn then
        return "far"
    end
    if i.towerGap ~= nil and i.towerGap <= 0 then
        return "tower"
    end
    if started ~= true and i.cooldown > step / math.max(100, i.speed) then
        return "cooldown"
    end
    return nil
end
local clicks = {}
function ____exports.Reset()
    for k in pairs(clicks) do
        clicks[k] = nil
    end
end
local function seen(e)
    return not e:IsNull() and e:IsAlive() and e:CanBeSeen()
end
local function between(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
local function nearest(bot)
    local at = bot:GetLocation()
    local best
    local bd = ____exports.SETTINGS.Radius
    for ____, e in ipairs(GetUnitList(UnitType.EnemyHeroes) or ({})) do
        do
            local __continue14
            repeat
                if not seen(e) or e:IsIllusion() then
                    __continue14 = true
                    break
                end
                local d = between(
                    at,
                    e:GetLocation()
                )
                if d < bd then
                    bd = d
                    best = e
                end
                __continue14 = true
            until true
            if not __continue14 then
                break
            end
        end
    end
    return best
end
local function targeted(bot)
    for ____, e in ipairs(bot:GetNearbyHeroes(____exports.SETTINGS.Radius, true, BotMode.None) or ({})) do
        if e:IsAlive() and e:GetAttackTarget() == bot then
            return true
        end
    end
    return false
end
local function read(bot, enemy)
    local at = bot:GetLocation()
    local eAt = enemy:GetLocation()
    local dist = between(at, eAt)
    local reach = Tasks.Verbs().attackReach(bot, enemy)
    local k = dist > reach and reach / dist or 1
    local stand = {x = eAt.x + (at.x - eAt.x) * k, y = eAt.y + (at.y - eAt.y) * k}
    local hull = bot:GetBoundingRadius()
    local towerGap
    for ____, t in ipairs(bot:GetNearbyTowers(____exports.SETTINGS.Radius, true) or ({})) do
        local g = between(
            stand,
            t:GetLocation()
        ) - WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) - hull
        if towerGap == nil or g < towerGap then
            towerGap = g
        end
    end
    return {
        hp = bot:GetHealth() / math.max(
            1,
            bot:GetMaxHealth()
        ),
        dist = dist,
        reach = reach,
        speed = bot:GetCurrentMovementSpeed(),
        cooldown = Tasks.Verbs().cooldownLeft(bot),
        targeted = targeted(bot),
        towerGap = towerGap
    }
end
local function windingUp(bot, enemy)
    local act = bot:GetAnimActivity()
    return (act == ACTIVITY_ATTACK or act == ACTIVITY_ATTACK2) and bot:GetAttackTarget() == enemy
end
--- Why the open click is over; undefined while it goes on.
local function over(bot, c, now)
    if now - c.at > ____exports.SETTINGS.Gap then
        return "cut"
    end
    if bot:GetLastAttackTime() > c.last0 then
        return "fire"
    end
    if not seen(c.enemy) then
        return "gone"
    end
    if windingUp(bot, c.enemy) then
        return nil
    end
    if now > c.fireBy + ____exports.SETTINGS.Late then
        return "late"
    end
    return ____exports.Refusal(
        read(bot, c.enemy),
        true
    )
end
local function close(bot, c, why, now)
    clicks[bot:GetPlayerID()] = nil
    local ____Telemetry_Event_2 = Telemetry.Event
    local ____temp_1 = {
        "pid",
        bot:GetPlayerID()
    }
    local ____c_enemy_IsNull_result_0
    if c.enemy:IsNull() then
        ____c_enemy_IsNull_result_0 = nil
    else
        ____c_enemy_IsNull_result_0 = c.enemy:GetPlayerID()
    end
    ____Telemetry_Event_2(
        "poke",
        {
            ____temp_1,
            {"epid", ____c_enemy_IsNull_result_0},
            {
                "d",
                math.floor(c.d)
            },
            {
                "rch",
                math.floor(c.rch)
            },
            {
                "hp",
                math.floor(c.hp * 100) / 100
            },
            {
                "ehp",
                math.floor(c.ehp * 100) / 100
            },
            {
                "dur",
                math.floor((now - c.t0) * 100) / 100
            },
            {"end", why}
        }
    )
end
--- Whether the poke has this laning frame: a click under way that is not over, or a new one that passes the start's rule.
function ____exports.Wants(bot)
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local open = clicks[pid]
    if open ~= nil then
        local why = over(bot, open, now)
        if why == nil then
            return true
        end
        close(bot, open, why, now)
    end
    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then
        return false
    end
    local enemy = nearest(bot)
    if enemy == nil then
        return false
    end
    local i = read(bot, enemy)
    if ____exports.Refusal(i) ~= nil then
        return false
    end
    local s = bot
    clicks[pid] = {
        enemy = enemy,
        t0 = now,
        last0 = s:GetLastAttackTime(),
        fireBy = now + math.max(0, i.dist - i.reach) / math.max(100, i.speed) + s:GetAttackPoint() / math.max(
            0.01,
            s:GetAttackSpeed()
        ),
        at = now,
        d = i.dist,
        rch = i.reach,
        hp = i.hp,
        ehp = enemy:GetHealth() / math.max(
            1,
            enemy:GetMaxHealth()
        )
    }
    return true
end
--- The frame's order for the open click: the attack, given once.
function ____exports.Step(bot)
    local c = clicks[bot:GetPlayerID()]
    if c == nil then
        return false
    end
    c.at = DotaTime()
    bot:Action_AttackUnit(c.enemy, true)
    return true
end
return ____exports
