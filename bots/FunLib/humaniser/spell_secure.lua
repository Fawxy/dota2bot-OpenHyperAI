--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArrayIndexOf(self, searchElement, fromIndex)
    if fromIndex == nil then
        fromIndex = 0
    end
    local len = #self
    if len == 0 then
        return -1
    end
    if fromIndex >= len then
        return -1
    end
    if fromIndex < 0 then
        fromIndex = len + fromIndex
        if fromIndex < 0 then
            fromIndex = 0
        end
    end
    for i = fromIndex + 1, len do
        if self[i] == searchElement then
            return i - 1
        end
    end
    return -1
end
-- End of Lua Library inline imports
local ____exports = {}
local SpellAim = require(GetScriptDirectory().."/FunLib/humaniser/spell_aim")
____exports.SETTINGS = {ChaseFloor = 0.2, StandMargin = 25, StandOff = 150}
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
--- When the spell's damage lands on a creep `d` away, the hero walking straight into range at `heroSpeed` and turning for `turn` s.
-- The flight is from where the hero casts (no farther than the cast range). The cast range is read centre to centre: whether
-- Valve adds hulls is not checked, so `gap` near 0 is uncertain by a hull (about 16 to 24).
function ____exports.TimingOf(s, d, heroSpeed, turn)
    local gap = d - s.range
    local walk = math.max(0, gap) / math.max(100, heroSpeed)
    if s.shape == "n" then
        return {gap = gap, walk = walk, land = walk + s.cp}
    end
    local flight = s.speed > 0 and math.min(d, s.range) / s.speed or 0
    return {gap = gap, walk = walk, land = walk + turn + s.cp + flight}
end
--- The spell kills the creep: it is alive when the damage lands (`hp` the forecast HP then) and the damage after resistance covers it.
function ____exports.Kills(hp, taken)
    return hp > 0 and hp <= taken
end
--- Mana left after the cast over the reserve (user 27/11/2026: after the cast the hero can still cast its disable): the dearest of
-- the hero's other learned key spells, castable now or not. 0 or more meets the reserve.
function ____exports.OverReserve(mana, s, keys)
    local reserve = 0
    for name, cost in pairs(keys) do
        if name ~= s.name and cost > reserve then
            reserve = cost
        end
    end
    return mana - s.mana - reserve
end
--- Enemy heroes the cast aimed at the creep would also hit. A line (`half` over 0, not `n`): from the hero through the creep to the
-- farther of the cast range and the creep, within `half` plus the foe's hull of it. Otherwise an area (`radius` over 0) around the
-- creep, or around the hero for `n`. Else none. A bounce (Arc Lightning's jump radius) reads as an area around the creep.
function ____exports.AlsoHit(s, hero, creep, foes)
    local n = 0
    if s.half > 0 and s.shape ~= "n" then
        local d = dist(hero, creep)
        if d <= 0 then
            return 0
        end
        local ux = (creep.x - hero.x) / d
        local uy = (creep.y - hero.y) / d
        local len = math.max(s.range, d)
        for ____, f in ipairs(foes) do
            do
                local __continue12
                repeat
                    local px = f.x - hero.x
                    local py = f.y - hero.y
                    local along = px * ux + py * uy
                    if along < 0 or along > len then
                        __continue12 = true
                        break
                    end
                    if math.abs(px * uy - py * ux) <= s.half + f.hull then
                        n = n + 1
                    end
                    __continue12 = true
                until true
                if not __continue12 then
                    break
                end
            end
        end
        return n
    end
    if s.radius <= 0 then
        return 0
    end
    local centre = s.shape == "n" and hero or creep
    for ____, f in ipairs(foes) do
        if dist(f, centre) <= s.radius + f.hull then
            n = n + 1
        end
    end
    return n
end
--- Where a point or no-target spell lands (slice oha-spell-aim): SPELL_SHAPE's kind, else for a spell with no row the read before it
-- (a line when it has a width, else an area at the point; a no-target spell around the hero).
function ____exports.GeomOf(s)
    local k = s.geom or (s.shape == "n" and "s" or (s.half > 0 and "l" or "a"))
    return {
        k = k,
        range = s.range,
        radius = k == "s" and s.radius <= 0 and s.range or s.radius,
        half = s.half,
        length = k == "l" and math.max(s.length, s.range) or 0,
        offset = s.offset
    }
end
local function movedBy(u, t)
    return {
        x = u.x + u.vx * t,
        y = u.y + u.vy * t,
        hull = u.hull,
        vx = u.vx,
        vy = u.vy
    }
end
--- A `p` or `n` spell's landing on an aim: the walk, the turn (not for a spell around the hero), the cast point, the flight from
-- where it casts, the delay. `flight` is returned apart: an `s` spell with a speed (Death Pulse) picks its units at the cast and
-- homes on them, so they are placed `flight` before the landing, and its flight is a chase: the creep's speed away from where it
-- casts slows the closing (a lane creep's 325 is 0.81 of Death Pulse's 400).
local function aimedTiming(s, g, aim, creep, heroSpeed, turn)
    local walk = aim.gap / math.max(100, heroSpeed)
    local flight = 0
    if s.speed > 0 and g.k == "s" then
        local d = dist(aim.from, creep)
        local away = d > 0 and ((creep.x - aim.from.x) * creep.vx + (creep.y - aim.from.y) * creep.vy) / d or 0
        flight = d / math.max(s.speed * ____exports.SETTINGS.ChaseFloor, s.speed - away)
    elseif s.speed > 0 then
        flight = dist(aim.from, g.k == "l" and creep or aim.at) / s.speed
    end
    return {timing = {gap = aim.gap, walk = walk, land = walk + (g.k == "s" and 0 or turn) + s.cp + flight + s.delay}, flight = flight}
end
--- Seconds from now until the spell's units are placed: at the landing, or at the cast for a homing `s` spell.
local function placedAt(g, t)
    return g.k == "s" and t.timing.land - t.flight or t.timing.land
end
--- A `p` or `n` spell aimed at the creep (spell_aim.ts): aimed at the creep and the foes where they are, then again where their
-- velocities put them when that cast lands, and timed on the second aim. `others` (their other creeps) are counted where they are.
-- `turn` is the turn to face the creep: a line or ring aimed off it to catch a hero turns at most its arc further (a hundredth
-- of a second or two). `centre`: the foes the same cast hits aimed straight at the creep, for the line to show what the aim added.
function ____exports.Aimed(s, hero, heroSpeed, turn, creep, foes, others)
    local g = ____exports.GeomOf(s)
    local first = SpellAim.AimAt(
        g,
        hero,
        creep,
        foes,
        others
    )
    local t = placedAt(
        g,
        aimedTiming(
            s,
            g,
            first,
            creep,
            heroSpeed,
            turn
        )
    )
    local c2 = movedBy(creep, t)
    local f2 = {}
    for ____, f in ipairs(foes) do
        f2[#f2 + 1] = movedBy(f, t)
    end
    local aim = SpellAim.AimAt(
        g,
        hero,
        c2,
        f2,
        others
    )
    local centre = SpellAim.AimAt(
        g,
        hero,
        c2,
        {},
        f2
    ).others
    return {
        aim = aim,
        timing = aimedTiming(
            s,
            g,
            aim,
            c2,
            heroSpeed,
            turn
        ).timing,
        centre = centre
    }
end
local function toward(p, to, by)
    local d = dist(p, to)
    if d <= 0 or by == 0 then
        return {x = p.x, y = p.y}
    end
    return {x = p.x + (to.x - p.x) * by / d, y = p.y + (to.y - p.y) * by / d}
end
--- A point within `r` of `creep` and `r` plus the foe's hull of `foe`, each less StandMargin; undefined when they stand too far apart.
local function lensMid(creep, foe, r)
    local rc = r - ____exports.SETTINGS.StandMargin
    local rf = r + foe.hull - ____exports.SETTINGS.StandMargin
    local d = dist(creep, foe)
    if rc <= 0 or d > rc + rf then
        return nil
    end
    return toward(
        creep,
        foe,
        (math.max(0, d - rf) + math.min(rc, d)) / 2
    )
end
local function inLens(p, creep, foe, r)
    return dist(p, creep) <= r - ____exports.SETTINGS.StandMargin and dist(p, foe) <= r + foe.hull - ____exports.SETTINGS.StandMargin
end
--- The point of the stretch from `mid` (inside) to `hero` nearest the hero that is still `inside`.
local function nearestIn(hero, mid, inside)
    if inside(hero) then
        return {x = hero.x, y = hero.y}
    end
    local lo = 0
    local hi = 1
    do
        local i = 0
        while i < 8 do
            local m = (lo + hi) / 2
            if inside({x = mid.x + (hero.x - mid.x) * m, y = mid.y + (hero.y - mid.y) * m}) then
                lo = m
            else
                hi = m
            end
            i = i + 1
        end
    end
    return {x = mid.x + (hero.x - mid.x) * lo, y = mid.y + (hero.y - mid.y) * lo}
end
--- The point nearest `hero` on the line through `b` and `a`, beyond `a` (the order is the point, `a`, `b`), from StandOff of `a` out to
-- where `b` is still within `len` less StandMargin; undefined when `b` is too far behind `a` for any.
local function onAxis(hero, a, b, len)
    local d = dist(a, b)
    local room = len - ____exports.SETTINGS.StandMargin - d
    if d <= 0 or room < ____exports.SETTINGS.StandOff then
        return nil
    end
    local ux = (a.x - b.x) / d
    local uy = (a.y - b.y) / d
    local t = math.max(
        ____exports.SETTINGS.StandOff,
        math.min(room, (hero.x - a.x) * ux + (hero.y - a.y) * uy)
    )
    return {x = a.x + ux * t, y = a.y + uy * t}
end
--- Places the hero could cast `s` from so that it hits the creep and one of `foes` (slice oha-cast-walk), one or two a foe; `CastFrom`
-- says what a cast from each hits. A line: on the line through the two, behind either. A circle around the hero: the nearest point
-- that has both inside. A circle in front of the hero: its offset from a centre that has both. An area at a point: within cast range
-- of such a centre. A unit-target spell that hits only around the creep has none: where the hero stands does not change it.
function ____exports.Stands(s, hero, creep, foes)
    local out = {}
    local ____temp_0
    if s.shape == "u" then
        ____temp_0 = s.half > 0
    else
        ____temp_0 = ____exports.GeomOf(s).k == "l"
    end
    local line = ____temp_0
    if s.shape == "u" and not line then
        return out
    end
    local g = ____exports.GeomOf(s)
    for ____, f in ipairs(foes) do
        do
            local __continue43
            repeat
                if line then
                    local len = s.shape == "u" and s.range or g.length
                    local a = onAxis(hero, creep, f, len)
                    if a ~= nil then
                        out[#out + 1] = a
                    end
                    local b = onAxis(hero, f, creep, len)
                    if b ~= nil then
                        out[#out + 1] = b
                    end
                    __continue43 = true
                    break
                end
                local mid = lensMid(creep, f, g.radius)
                if mid == nil then
                    __continue43 = true
                    break
                end
                if g.k == "s" then
                    out[#out + 1] = nearestIn(
                        hero,
                        mid,
                        function(p) return inLens(p, creep, f, g.radius) end
                    )
                elseif g.k == "r" then
                    out[#out + 1] = dist(hero, mid) > 0 and toward(mid, hero, g.offset) or ({x = mid.x + g.offset, y = mid.y})
                else
                    out[#out + 1] = toward(
                        hero,
                        mid,
                        math.max(
                            0,
                            dist(hero, mid) - g.range + ____exports.SETTINGS.StandMargin
                        )
                    )
                end
                __continue43 = true
            until true
            if not __continue43 then
                break
            end
        end
    end
    return out
end
--- The cast of `s` on the creep from the place `at`, the hero walking there first: the timing (`gap` the distance to `at`), the enemy
-- heroes it also hits and for a point or no-target spell the aim. Undefined when the spell does not reach the creep from there.
function ____exports.CastFrom(s, hero, heroSpeed, turn, at, creep, foes, others)
    local gap = dist(hero, at)
    local walk = gap / math.max(100, heroSpeed)
    if s.shape == "u" then
        local d = dist(at, creep)
        if d > s.range then
            return nil
        end
        return {
            timing = {gap = gap, walk = walk, land = walk + turn + s.cp + (s.speed > 0 and d / s.speed or 0)},
            also = ____exports.AlsoHit(s, at, creep, foes)
        }
    end
    local g = ____exports.GeomOf(s)
    local aim = SpellAim.AimAt(
        g,
        at,
        creep,
        foes,
        others
    )
    if aim.gap > 1 then
        return nil
    end
    return {
        timing = {
            gap = gap,
            walk = walk,
            land = walk + aimedTiming(
                s,
                g,
                aim,
                creep,
                heroSpeed,
                turn
            ).timing.land
        },
        also = aim.also,
        aim = aim
    }
end
--- The stand from which `s` hits the creep and an enemy hero and lands soonest, the units placed `lead` seconds on (the landing of the
-- same spell cast at the creep alone); undefined when no stand hits both.
function ____exports.Both(s, hero, heroSpeed, turn, creep, foes, others, lead)
    if #foes == 0 then
        return nil
    end
    local c2 = movedBy(creep, lead)
    local f2 = {}
    for ____, f in ipairs(foes) do
        f2[#f2 + 1] = movedBy(f, lead)
    end
    local best
    for ____, at in ipairs(____exports.Stands(s, hero, c2, f2)) do
        do
            local __continue61
            repeat
                local r = ____exports.CastFrom(
                    s,
                    hero,
                    heroSpeed,
                    turn,
                    at,
                    c2,
                    f2,
                    others
                )
                if r == nil or r.also <= 0 then
                    __continue61 = true
                    break
                end
                if best == nil or r.timing.land < best.timing.land then
                    best = {stand = at, timing = r.timing, also = r.also, aim = r.aim}
                end
                __continue61 = true
            until true
            if not __continue61 then
                break
            end
        end
    end
    return best
end
--- Where the hero casts a unit-target spell from when the creep is `gap` out of its range: straight towards the creep.
function ____exports.StandTowards(hero, creep, gap)
    return toward(hero, creep, gap)
end
--- HP still to lose before the spell would kill.
local function short(a)
    return a.hp - a.taken
end
--- The best of a read's answers (the line's, nothing decides on it; a stand chosen for a hero hit, `both`, is not one of them): a kill before none, then the reserve met, then no walk, then the cheaper. With no kill: the creep alive when it
-- lands before dead by then, then the one with the least HP still to lose.
function ____exports.Best(as)
    local best
    for ____, a in ipairs(as) do
        do
            local __continue68
            repeat
                if a.both == true then
                    __continue68 = true
                    break
                end
                if best == nil then
                    best = a
                    __continue68 = true
                    break
                end
                if a.kill ~= best.kill then
                    if a.kill then
                        best = a
                    end
                    __continue68 = true
                    break
                end
                if a.kill then
                    if a.over >= 0 ~= (best.over >= 0) then
                        if a.over >= 0 then
                            best = a
                        end
                    elseif a.timing.gap <= 0 ~= (best.timing.gap <= 0) then
                        if a.timing.gap <= 0 then
                            best = a
                        end
                    elseif a.spell.mana < best.spell.mana then
                        best = a
                    end
                elseif a.hp > 0 ~= (best.hp > 0) then
                    if a.hp > 0 then
                        best = a
                    end
                elseif short(a) < short(best) then
                    best = a
                end
                __continue68 = true
            until true
            if not __continue68 then
                break
            end
        end
    end
    return best
end
--- Whether the cast lands where the hero faces, so the hero turns before it (slice oha-aimed-cast): a no-target line or circle in front
-- of the hero. A point spell turns the hero to its point in the game's own order; a spell around the hero needs no facing.
function ____exports.Turns(s)
    if s.shape ~= "n" then
        return false
    end
    local k = ____exports.GeomOf(s).k
    return k == "l" or k == "r"
end
--- The facing (radians) an aimed line or ring casts at (the aim's `th`); undefined for any other answer.
function ____exports.FacingOf(a)
    local ____opt_1 = a.aim
    return ____opt_1 and ____opt_1.th
end
local CAST_STAGES = {
    "shape",
    "nokill",
    "walk",
    "wfar",
    "wgiven",
    "wcov",
    "wtower",
    "reserve",
    "key",
    "aim",
    "aimoff"
}
local function castWhyOf(a, o)
    if a.spell.shape ~= "u" and a.aim == nil then
        return "shape"
    end
    if not a.kill then
        return "nokill"
    end
    if a.timing.gap > 0 then
        if o.walk == nil or a.stand == nil then
            return "walk"
        end
        local w = o.walk(a)
        if w ~= nil then
            return w
        end
    end
    if a.over < 0 then
        return "reserve"
    end
    if a.spell.key and a.also <= 0 then
        return "key"
    end
    if a.spell.shape == "u" then
        return nil
    end
    if ____exports.Turns(a.spell) and (a.aim.slack or 0) < o.slack then
        return "aim"
    end
    local ____o_aimed_3
    if o.aimed then
        ____o_aimed_3 = nil
    else
        ____o_aimed_3 = "aimoff"
    end
    return ____o_aimed_3
end
--- Whether `a` is the better of two casts that both pass: a damage spell before a key spell, a unit-target one before an aimed one, then
-- the cheaper. With `walks` (Ours.CastWalk), after the first: one that also hits an enemy hero before one that does not (user
-- 01/12/2026), then the shorter walk. The row takes a pick that walks only when no cast passes from where the hero stands.
local function castBefore(a, b, walks)
    if a.spell.key ~= b.spell.key then
        return not a.spell.key
    end
    if walks then
        if a.also > 0 ~= (b.also > 0) then
            return a.also > 0
        end
        local aw = math.max(0, a.timing.gap)
        local bw = math.max(0, b.timing.gap)
        if aw ~= bw then
            return aw < bw
        end
    end
    local au = a.spell.shape == "u"
    if au ~= (b.spell.shape == "u") then
        return au
    end
    return a.spell.mana < b.spell.mana
end
local UNIT_ONLY = {aimed = false, slack = 0}
--- The cast the creep row may order (slices oha-creep-spells, oha-aimed-cast, oha-cast-walk): a spell that kills now, needs no walk or one `o.walk` allows, meets the reserve,
-- and is a damage spell or also hits an enemy hero; a point or no-target one only aimed, with `o.aimed`, and with the slack to turn to
-- when it turns the hero. Of those `castBefore`'s order. With none, `why` is the furthest any answer got (`CAST_STAGES`' order), so the
-- line says what came closest.
function ____exports.CastPick(as, o)
    if o == nil then
        o = UNIT_ONLY
    end
    local pick
    local far = -1
    for ____, a in ipairs(as) do
        do
            local __continue103
            repeat
                if a.both == true and o.walk == nil then
                    __continue103 = true
                    break
                end
                local why = castWhyOf(a, o)
                if why == nil then
                    if pick == nil or castBefore(a, pick, o.walk ~= nil) then
                        pick = a
                    end
                    __continue103 = true
                    break
                end
                local at = __TS__ArrayIndexOf(CAST_STAGES, why)
                if at > far then
                    far = at
                end
                __continue103 = true
            until true
            if not __continue103 then
                break
            end
        end
    end
    if pick ~= nil then
        return {pick = pick}
    end
    return {why = far >= 0 and CAST_STAGES[far + 1] or nil}
end
return ____exports
