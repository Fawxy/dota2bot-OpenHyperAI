--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local SpellReady = require(GetScriptDirectory().."/FunLib/humaniser/spell_ready")
____exports.SETTINGS = {React = 0.3, SpellCap = 1000}
--- Attack range and both hull radii: where an attacker begins an attack without moving.
function ____exports.Reach(range, hull, onHull)
    return range + hull + onHull
end
--- `e`'s attack reach on `on` (`range` when the caller has already read `e`'s attack range).
function ____exports.Attack(e, on, range)
    local ____exports_Reach_6 = ____exports.Reach
    local ____temp_4 = range or e:GetAttackRange()
    local ____this_1
    ____this_1 = e
    local ____opt_0 = ____this_1.GetBoundingRadius
    local ____temp_5 = ____opt_0 and ____opt_0(____this_1) or 0
    local ____this_3
    ____this_3 = on
    local ____opt_2 = ____this_3.GetBoundingRadius
    return ____exports_Reach_6(
        ____temp_4,
        ____temp_5,
        ____opt_2 and ____opt_2(____this_3) or 0
    )
end
local scans = {}
function ____exports.ResetCache()
    for k in pairs(scans) do
        scans[k] = nil
    end
end
--- One scan of `e`'s abilities per enemy and frame, whoever asks (the team's heroes share it).
local function scanOf(e)
    local pid = e:GetPlayerID()
    local now = DotaTime()
    local known = scans[pid]
    if known ~= nil and known.t == now then
        return known
    end
    local r = SpellReady.ReadyScan(e)
    local s = {t = now, spells = r.spells, disables = r.disables}
    scans[pid] = s
    return s
end
--- The distance from the caster a spell affects: cast range plus the area's radius, or the radius of a no-target spell.
function ____exports.SpellReach(s)
    local cast = s.cast or 0
    local radius = s.radius or 0
    return cast > 0 and cast + radius or math.max(s.range, radius)
end
function ____exports.Of(e, on, opts)
    local attack = ____exports.Attack(e, on)
    local spell = 0
    local spellName
    local scap
    local sdis
    if (opts and opts.spells) == true then
        local s = scanOf(e)
        local ____this_10
        ____this_10 = on
        local ____opt_9 = ____this_10.GetBoundingRadius
        local hull = ____opt_9 and ____opt_9(____this_10) or 0
        for ____, sp in ipairs(s.spells) do
            local r = ____exports.SpellReach(sp)
            if r > ____exports.SETTINGS.SpellCap then
                if scap == nil then
                    scap = {}
                end
                scap[#scap + 1] = sp.name
            elseif r + hull > spell then
                spell = r + hull
                spellName = sp.name
            end
        end
        if #s.disables > 0 then
            sdis = table.concat(s.disables, ",")
        end
    end
    local step = (opts and opts.step) == true and math.max(
        0,
        e:GetCurrentMovementSpeed()
    ) * ____exports.SETTINGS.React or 0
    local beats = spell > attack
    return {
        attack = attack,
        spell = spell,
        spellName = spellName,
        step = step,
        total = math.max(attack, spell) + step,
        src = beats and spellName or "attack",
        scap = scap ~= nil and table.concat(scap, ",") or nil,
        sdis = sdis
    }
end
return ____exports
