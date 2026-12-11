--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local readyOf, has, valueAt, firstKey, spellsOf, SLOTS, RADIUS_KEYS, WIDTH_KEYS, SPEED_KEYS, B_NO_TARGET, B_UNIT, B_POINT, B_CHANNELLED, B_TOGGLE, B_ATTACK, T_CREEP, T_ENEMY, T_HERO
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotScriptEnums = ____dota.BotScriptEnums
local DamageType = ____dota.DamageType
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local AbilityClasses = require(GetScriptDirectory().."/FunLib/humaniser/ability_classes")
local ____spell_damage_data = require(GetScriptDirectory().."/FunLib/humaniser/spell_damage_data")
local SPELL_ADDED = ____spell_damage_data.SPELL_ADDED
local SPELL_DAMAGE = ____spell_damage_data.SPELL_DAMAGE
local SPELL_SHAPE = ____spell_damage_data.SPELL_SHAPE
local SPELL_TARGET_ALSO = ____spell_damage_data.SPELL_TARGET_ALSO
function readyOf(a, added, zeroOk, waiting, area)
    if zeroOk == nil then
        zeroOk = false
    end
    if waiting == nil then
        waiting = false
    end
    if area == nil then
        area = false
    end
    if a:GetLevel() <= 0 or a:IsHidden() or not waiting and not a:IsFullyCastable() then
        return nil
    end
    local name = a:GetName()
    local row = SPELL_DAMAGE[name] or (added and SPELL_ADDED[name] or nil)
    local dmg = row ~= nil and a:GetSpecialValueFloat(row[1]) or a:GetAbilityDamage()
    local damages = type(dmg) == "number" and dmg > 0
    if not damages and not zeroOk then
        return nil
    end
    local range = a:GetCastRange()
    local cast = type(range) == "number" and range > 0 and range or 0
    if not (range > 0) then
        local r = a:GetSpecialValueFloat("radius")
        range = type(r) == "number" and r > 0 and r or 0
    end
    local dt = row ~= nil and row[3] or (a.GetDamageType ~= nil and a:GetDamageType() or DamageType.Magical)
    local out = {
        name = name,
        range = range,
        cp = a:GetCastPoint(),
        behavior = a:GetBehavior(),
        dmg = damages and dmg or 0,
        dtype = dt > 0 and dt or DamageType.Magical
    }
    if area then
        out.cast = cast
        out.radius = firstKey(a, RADIUS_KEYS)
    end
    return out
end
function has(bits, flag)
    return flag > 0 and math.floor(bits / flag) % 2 == 1
end
function valueAt(a, key)
    local v = a:GetSpecialValueFloat(key)
    return type(v) == "number" and v > 0 and v or 0
end
function firstKey(a, keys)
    for ____, k in ipairs(keys) do
        local v = a:GetSpecialValueFloat(k)
        if type(v) == "number" and v > 0 then
            return v
        end
    end
    return 0
end
function spellsOf(bot, hero, cache)
    local now = DotaTime()
    if now ~= cache.at then
        cache.at = now
        cache.by = {}
    end
    local pid = bot:GetPlayerID()
    local cached = cache.by[pid]
    if cached ~= nil then
        return cached
    end
    local keys = {}
    local learned = {}
    do
        local slot = 0
        while slot < SLOTS do
            do
                local __continue58
                repeat
                    local a = bot:GetAbilityInSlot(slot)
                    if a == nil or a == nil or a:IsNull() or a:GetLevel() <= 0 or a:IsHidden() or a:IsPassive() or a:IsUltimate() then
                        __continue58 = true
                        break
                    end
                    if AbilityClasses.Classify(
                        a:GetName(),
                        false
                    ) == "key" then
                        keys[a:GetName()] = a:GetManaCost()
                    end
                    learned[#learned + 1] = a
                    __continue58 = true
                until true
                if not __continue58 then
                    break
                end
            end
            slot = slot + 1
        end
    end
    local spells = {}
    local notCastable = {}
    for ____, a in ipairs(learned) do
        do
            local __continue61
            repeat
                local r = readyOf(
                    a,
                    true,
                    hero and keys[a:GetName()] ~= nil,
                    hero
                )
                if r == nil then
                    __continue61 = true
                    break
                end
                if hero and not a:IsFullyCastable() then
                    local ____opt_4 = a.GetCooldownTimeRemaining
                    local left = ____opt_4 and ____opt_4(a) or 0
                    notCastable[r.name] = left > 0 and left or 0
                end
                local row = SPELL_DAMAGE[r.name] or SPELL_ADDED[r.name]
                if row ~= nil and row[2] and not hero then
                    __continue61 = true
                    break
                end
                if has(r.behavior, B_CHANNELLED) or has(r.behavior, B_TOGGLE) or has(r.behavior, B_ATTACK) then
                    __continue61 = true
                    break
                end
                local geo = SPELL_SHAPE[r.name]
                local geoRadius = (geo and geo.radius) ~= nil and valueAt(a, geo.radius) or 0
                local shape
                if has(r.behavior, B_UNIT) then
                    local ____opt_8 = a.GetTargetType
                    local tt = ____opt_8 and ____opt_8(a)
                    if tt ~= nil and tt > 0 and not has(tt, hero and T_HERO or T_CREEP) then
                        __continue61 = true
                        break
                    end
                    local ____opt_10 = a.GetTargetTeam
                    local team = ____opt_10 and ____opt_10(a)
                    if team ~= nil and team > 0 and not has(team, T_ENEMY) then
                        __continue61 = true
                        break
                    end
                    shape = "u"
                elseif has(r.behavior, B_POINT) then
                    shape = "p"
                elseif has(r.behavior, B_NO_TARGET) and (r.range > 0 or geoRadius > 0) then
                    shape = "n"
                else
                    __continue61 = true
                    break
                end
                if shape ~= "u" and geo ~= nil then
                    local half = geo.width ~= nil and valueAt(a, geo.width) / 2 or (geo.half ~= nil and valueAt(a, geo.half) or 0)
                    local radius = geo.k == "l" and 0 or (geoRadius > 0 and geoRadius or (shape == "n" and r.range or 0))
                    local ____r_name_13 = r.name
                    local ____shape_14 = shape
                    local ____temp_15 = shape == "n" and geo.k == "s" and radius or r.range
                    local ____r_cp_16 = r.cp
                    local ____r_dmg_17 = r.dmg
                    local ____r_dtype_18 = r.dtype
                    local ____temp_19 = a:GetManaCost()
                    local ____temp_20 = a:GetCooldown()
                    local ____temp_21 = keys[r.name] ~= nil
                    local ____radius_22 = radius
                    local ____temp_23 = geo.k == "l" and half or 0
                    local ____temp_24 = geo.speed ~= nil and valueAt(a, geo.speed) or 0
                    local ____geo_k_25 = geo.k
                    local ____temp_26 = geo.k == "l" and math.max(
                        r.range,
                        geo.length ~= nil and valueAt(a, geo.length) or 0
                    ) or 0
                    local ____temp_27 = geo.delay ~= nil and valueAt(a, geo.delay) or 0
                    local ____temp_28 = geo.k == "r" and geo.offset ~= nil and valueAt(a, geo.offset) or 0
                    local ____temp_12
                    if geo.k == "l" then
                        ____temp_12 = geo.first
                    else
                        ____temp_12 = nil
                    end
                    spells[#spells + 1] = {
                        name = ____r_name_13,
                        shape = ____shape_14,
                        range = ____temp_15,
                        cp = ____r_cp_16,
                        dmg = ____r_dmg_17,
                        dtype = ____r_dtype_18,
                        mana = ____temp_19,
                        cd = ____temp_20,
                        key = ____temp_21,
                        radius = ____radius_22,
                        half = ____temp_23,
                        speed = ____temp_24,
                        geom = ____geo_k_25,
                        length = ____temp_26,
                        delay = ____temp_27,
                        offset = ____temp_28,
                        first = ____temp_12
                    }
                    __continue61 = true
                    break
                end
                local width = firstKey(a, WIDTH_KEYS)
                local half = width > 0 and width / 2 or (firstKey(a, {"start_radius"}) > 0 and firstKey(a, {"end_radius"}) or 0)
                local also = shape == "u" and SPELL_TARGET_ALSO[r.name] ~= nil and valueAt(a, SPELL_TARGET_ALSO[r.name]) or 0
                spells[#spells + 1] = {
                    name = r.name,
                    shape = shape,
                    range = r.range,
                    cp = r.cp,
                    dmg = r.dmg + also,
                    dtype = r.dtype,
                    mana = a:GetManaCost(),
                    cd = a:GetCooldown(),
                    key = keys[r.name] ~= nil,
                    radius = shape == "n" and r.range or firstKey(a, RADIUS_KEYS),
                    half = shape == "n" and 0 or half,
                    speed = shape == "n" and 0 or firstKey(a, SPEED_KEYS),
                    length = 0,
                    delay = 0,
                    offset = 0
                }
                __continue61 = true
            until true
            if not __continue61 then
                break
            end
        end
    end
    local ready = {}
    local waiting = {}
    for ____, sp in ipairs(spells) do
        local left = notCastable[sp.name]
        if left == nil then
            ready[#ready + 1] = sp
        else
            waiting[#waiting + 1] = {name = sp.name, mana = sp.mana, cd = left}
        end
    end
    local out = {spells = ready, keys = keys, waiting = waiting}
    cache.by[pid] = out
    return out
end
SLOTS = 6
local spentAt = -1
local spentBy = {}
local function spentOf(e)
    local now = DotaTime()
    if now ~= spentAt then
        spentAt = now
        spentBy = {}
    end
    local pid = e:GetPlayerID()
    local cached = spentBy[pid]
    if cached ~= nil then
        return cached
    end
    local list = {}
    spentBy[pid] = list
    if e.GetAbilityInSlot == nil then
        return list
    end
    do
        local slot = 0
        while slot < SLOTS do
            do
                local __continue6
                repeat
                    local a = e:GetAbilityInSlot(slot)
                    if a == nil or a == nil or a:IsNull() then
                        __continue6 = true
                        break
                    end
                    local row = SPELL_DAMAGE[a:GetName()]
                    if row == nil or a:GetLevel() <= 0 or a:IsHidden() or a:IsFullyCastable() then
                        __continue6 = true
                        break
                    end
                    local value = a:GetSpecialValueFloat(row[1])
                    if type(value) == "number" and value > 0 then
                        list[#list + 1] = {key = row[1], perSecond = row[2], type = row[3], value = value}
                    end
                    __continue6 = true
                until true
                if not __continue6 then
                    break
                end
            end
            slot = slot + 1
        end
    end
    return list
end
local addedAt = -1
local addedBy = {}
local addedLogged = {}
local addedLogger
--- Telemetry sets this at load: it imports this module, so this module cannot import it.
function ____exports.SetAddedLogger(fn)
    addedLogger = fn
end
local function addedOf(e)
    local now = DotaTime()
    if now ~= addedAt then
        addedAt = now
        addedBy = {}
    end
    local pid = e:GetPlayerID()
    local cached = addedBy[pid]
    if cached ~= nil then
        return cached
    end
    local list = {}
    addedBy[pid] = list
    if e.GetAbilityInSlot == nil then
        return list
    end
    do
        local slot = 0
        while slot < SLOTS do
            do
                local __continue15
                repeat
                    local a = e:GetAbilityInSlot(slot)
                    if a == nil or a == nil or a:IsNull() then
                        __continue15 = true
                        break
                    end
                    local name = a:GetName()
                    local row = SPELL_ADDED[name]
                    if row == nil or a:GetLevel() <= 0 or a:IsHidden() or not a:IsFullyCastable() then
                        __continue15 = true
                        break
                    end
                    local value = a:GetSpecialValueFloat(row[1])
                    if type(value) ~= "number" or not (value > 0) then
                        __continue15 = true
                        break
                    end
                    list[#list + 1] = {perSecond = row[2], type = row[3], value = value}
                    local logKey = (((tostring(pid) .. ":") .. name) .. ":") .. tostring(a:GetLevel())
                    if addedLogged[logKey] ~= true then
                        addedLogged[logKey] = true
                        if addedLogger ~= nil then
                            addedLogger(
                                pid,
                                name,
                                row[4],
                                row[1],
                                value,
                                a:GetLevel(),
                                e:GetTeam() == GetTeam() and 1 or 0
                            )
                        end
                    end
                    __continue15 = true
                until true
                if not __continue15 then
                    break
                end
            end
            slot = slot + 1
        end
    end
    return list
end
--- What `dmg` of type `dtype` takes off `target`. GetActualIncomingDamage reads 0 for pure damage (Brain Sap, Meat Hook: `sd=0` on
-- every line of batch sub1h; OHA's J.CanKillTarget counts pure in full for the same reason), so pure is `dmg` itself.
function ____exports.Taken(target, dmg, dtype)
    return dtype == DamageType.Pure and dmg or target:GetActualIncomingDamage(dmg, dtype)
end
--- The damage of `e`'s castable spells that Valve's estimate leaves out (SPELL_ADDED), on `target` over `window`; our own heroes included.
function ____exports.AddedOn(e, target, window)
    if e:IsIllusion() then
        return 0
    end
    local total = 0
    for ____, s in ipairs(addedOf(e)) do
        total = total + target:GetActualIncomingDamage(s.perSecond and s.value * window or s.value, s.type)
    end
    return total
end
local function attackPart(e, target, window)
    local ____this_3
    ____this_3 = e
    local ____opt_2 = ____this_3.GetSecondsPerAttack
    local spa = ____opt_2 and ____opt_2(____this_3)
    if spa == nil or spa <= 0 then
        return 0
    end
    return target:GetActualIncomingDamage(
        e:GetAttackDamage() * window / spa,
        DamageType.Physical
    )
end
--- The damage of `e`'s learned spells it cannot cast now, on `target` over `window`: 0 for a hero of our team (its estimate already counts them).
function ____exports.SpentOn(e, target, window)
    if e:IsIllusion() then
        return 0
    end
    local spent = spentOf(e)
    if #spent == 0 or e:GetTeam() == GetTeam() then
        return 0
    end
    local total = 0
    for ____, s in ipairs(spent) do
        total = total + target:GetActualIncomingDamage(s.perSecond and s.value * window or s.value, s.type)
    end
    return total
end
--- The damage spells `bot` can cast now (learned, shown, IsFullyCastable) with what the chase's catch read needs (kill-chances
-- step 3b): cast range, cast point and damage. A spell with no damage over 0 is left out.
function ____exports.ReadySpells(bot)
    local out = {}
    do
        local slot = 0
        while slot < SLOTS do
            do
                local __continue33
                repeat
                    local a = bot:GetAbilityInSlot(slot)
                    if a == nil or a == nil or a:IsNull() then
                        __continue33 = true
                        break
                    end
                    local r = readyOf(a, false)
                    if r ~= nil then
                        out[#out + 1] = r
                    end
                    __continue33 = true
                until true
                if not __continue33 then
                    break
                end
            end
            slot = slot + 1
        end
    end
    return out
end
--- `bot`'s damage spells it can cast now with their area (`ReadySpell.cast`, `.radius`), and the hard disables it can cast now that
-- deal no damage (AbilityClasses' key class; `dmg` 0, with their area too): one pass over the slots, for the enemy reach read.
function ____exports.ReadyScan(bot)
    local spells = {}
    local disables = {}
    do
        local slot = 0
        while slot < SLOTS do
            do
                local __continue42
                repeat
                    local a = bot:GetAbilityInSlot(slot)
                    if a == nil or a == nil or a:IsNull() then
                        __continue42 = true
                        break
                    end
                    local r = readyOf(
                        a,
                        false,
                        false,
                        false,
                        true
                    )
                    if r ~= nil then
                        spells[#spells + 1] = r
                    elseif AbilityClasses.Classify(
                        a:GetName(),
                        false
                    ) == "key" then
                        local d = readyOf(
                            a,
                            false,
                            true,
                            false,
                            true
                        )
                        if d ~= nil then
                            disables[#disables + 1] = d
                        end
                    end
                    __continue42 = true
                until true
                if not __continue42 then
                    break
                end
            end
            slot = slot + 1
        end
    end
    return {spells = spells, disables = disables}
end
--- Special-value keys an ability's numbers are found under, tried in order; GetSpecialValueFloat reads 0 for a key the ability lacks.
-- Key names, not heroes: the commonest in OHA's hero files (bots/BotLib) for a radius, a line's width and a projectile's speed.
-- `judgement`: a spell whose number sits under another key reads 0 (a radius of 0 hits only its target; a speed of 0 lands at once).
RADIUS_KEYS = {
    "radius",
    "aoe",
    "area_of_effect",
    "impact_radius",
    "damage_radius",
    "bolt_aoe",
    "jump_radius"
}
WIDTH_KEYS = {
    "width",
    "wave_width",
    "arrow_width",
    "burrow_width",
    "end_width"
}
SPEED_KEYS = {
    "speed",
    "projectile_speed",
    "bolt_speed",
    "blast_speed",
    "arrow_speed",
    "burrow_speed",
    "travel_speed",
    "missile_speed"
}
B_NO_TARGET = ABILITY_BEHAVIOR_NO_TARGET or 4
B_UNIT = ABILITY_BEHAVIOR_UNIT_TARGET or 8
B_POINT = ABILITY_BEHAVIOR_POINT or 16
B_CHANNELLED = ABILITY_BEHAVIOR_CHANNELLED or 128
B_TOGGLE = ABILITY_BEHAVIOR_TOGGLE or 512
B_ATTACK = ABILITY_BEHAVIOR_ATTACK or 131072
T_CREEP = ABILITY_TARGET_TYPE_CREEP or 2
T_ENEMY = ABILITY_TARGET_TEAM_ENEMY or 2
T_HERO = ABILITY_TARGET_TYPE_HERO or 1
local creepCache = {at = -1, by = {}}
local heroCache = {at = -1, by = {}}
--- The spells `bot` can cast now that could take a lane creep in one cast (slice oha-creep-spell-shadow): ReadySpells' list with
-- the SPELL_ADDED spells too, less ultimates, channelled, toggled and per-second spells, a unit-target spell that cannot target creeps, and a no-target one with no
-- radius; with each one's mana, cooldown, class, radius, line width and speed. Read once a frame per hero.
function ____exports.CreepSpellsOf(bot)
    return spellsOf(bot, false, creepCache)
end
--- The same read for an enemy hero as the target (slice oha-assist-shadow): a unit-target spell must be able to target an enemy hero
-- rather than a creep, a per-second spell stays (its `dmg` is a per-second figure), and a key spell with no damage stays: the creep
-- read drops it, a disable on a hero is the point. Ultimates, channelled and toggled spells stay out as in the creep read.
function ____exports.HeroSpellsOf(bot)
    return spellsOf(bot, true, heroCache)
end
--- Slice chase-log: the damage spells `bot` can cast now (ReadySpells), as `;`-joined records of name,cast range,cast point
-- (s, two places),behaviour bits (GetBehavior),damage. Logged; the catch read reads the same list.
function ____exports.ReadyDamage(bot)
    local out = {}
    for ____, s in ipairs(____exports.ReadySpells(bot)) do
        local cp = math.floor(s.cp * 100 + 0.5) / 100
        out[#out + 1] = table.concat(
            {
                s.name,
                math.floor(s.range),
                cp,
                s.behavior,
                math.floor(s.dmg + 0.5)
            },
            ","
        )
    end
    return #out > 0 and table.concat(out, ";") or nil
end
--- `e`'s GetEstimatedDamageToTarget on `target` over `window` (all damage types, spells it can cast now, plus the castable spells it leaves out: AddedOn); with BurstReady off, Valve's figure.
function ____exports.DamageOn(e, target, window)
    local est = e:GetEstimatedDamageToTarget(true, target, window, DamageType.All)
    if not Ours.On("BurstReady") then
        return est
    end
    local added = ____exports.AddedOn(e, target, window)
    if est <= 0 then
        return added > 0 and added or est
    end
    local spent = ____exports.SpentOn(e, target, window)
    if spent <= 0 then
        return est + added
    end
    return math.max(
        math.min(
            est,
            attackPart(e, target, window)
        ),
        est - spent
    ) + added
end
--- Slice cast-read: an ability's class for the cast read: `u` ultimate, `k` key (a hard disable or spell immunity,
-- AbilityClasses), `d` damage (a SPELL_DAMAGE row or GetAbilityDamage over 0), else `o`. Logged only.
local function classOf(a)
    if a:IsUltimate() then
        return "u"
    end
    if AbilityClasses.Classify(
        a:GetName(),
        false
    ) == "key" then
        return "k"
    end
    if SPELL_DAMAGE[a:GetName()] ~= nil then
        return "d"
    end
    local dmg = a:GetAbilityDamage()
    return type(dmg) == "number" and dmg > 0 and "d" or "o"
end
--- Slice cast-read: the class (as `rdy`) of `bot`'s ability `name`; undefined for an item or a name the hero lacks.
function ____exports.ClassByName(bot, name)
    if name == nil or string.sub(name, 1, 5) == "item_" then
        return nil
    end
    local a = bot:GetAbilityByName(name)
    if a == nil or a == nil or a:IsNull() then
        return nil
    end
    return classOf(a)
end
--- Slice cast-read: the spells `bot` can cast now (learned, shown, not passive, IsFullyCastable) as `;`-joined
-- `name:class`. Abilities only: lane items are left out. Logged only (ev=snap `rdy`).
function ____exports.ReadyList(bot)
    local out = {}
    do
        local slot = 0
        while slot < SLOTS do
            do
                local __continue93
                repeat
                    local a = bot:GetAbilityInSlot(slot)
                    if a == nil or a == nil or a:IsNull() then
                        __continue93 = true
                        break
                    end
                    if a:GetLevel() <= 0 or a:IsHidden() or a:IsPassive() or not a:IsFullyCastable() then
                        __continue93 = true
                        break
                    end
                    out[#out + 1] = (a:GetName() .. ":") .. classOf(a)
                    __continue93 = true
                until true
                if not __continue93 then
                    break
                end
            end
            slot = slot + 1
        end
    end
    return #out > 0 and table.concat(out, ";") or nil
end
return ____exports
