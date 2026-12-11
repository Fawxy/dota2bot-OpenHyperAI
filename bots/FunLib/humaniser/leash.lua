--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
--- The leash read (design 2026-12-11-leash-read.md s4, ARCHITECTURE rule 18): where to stand to act on a target, kept inside our own reach
-- on it and as far from every enemy's reach on us as the ground allows. Pure geometry over plain numbers: no HP, gold or damage enters
-- it, it orders nothing and it refuses nothing (when every candidate is inside someone's reach it returns the least-negative one).
-- 
-- The spot is the nearest good-enough one: the shortest walk among the candidates that no enemy's reach covers, else the least covered.
-- Clearance `cl` is the least over the enemies of the distance to them less their reach: negative means inside someone's reach. A
-- seen enemy has `tss` 0; an unseen one is where it was last seen and its reach grows by its speed times `min(tss, UnseenCap)`, so a
-- fog-memory read later fills the same list.
____exports.SETTINGS = {
    Depth = 75,
    Ring = 100,
    Angles = 16,
    Rings = 3,
    UnseenCap = 3,
    Tie = 1,
    TieWalk = 0.005,
    MinSpeed = 100,
    CloseFor = 0.4
}
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
--- An enemy's reach as the read counts it: the unseen grow by their speed over the seconds unseen, capped.
function ____exports.ReachOf(e)
    return e.reach + (e.tss > 0 and e.speed * math.min(e.tss, ____exports.SETTINGS.UnseenCap) or 0)
end
--- The longest counted spell reach plus step among the enemies; undefined when none has a spell counted.
function ____exports.SpellReachOf(enemies)
    local best
    for ____, e in ipairs(enemies) do
        do
            local __continue5
            repeat
                if (e.spell or 0) <= 0 then
                    __continue5 = true
                    break
                end
                local r = (e.spell or 0) + (e.step or 0)
                if best == nil or r > best then
                    best = r
                end
                __continue5 = true
            until true
            if not __continue5 then
                break
            end
        end
    end
    return best
end
--- Whether `p` is inside some enemy's counted spell reach (step included).
function ____exports.InSpell(p, enemies)
    for ____, e in ipairs(enemies) do
        if (e.spell or 0) > 0 and dist(p, e) < (e.spell or 0) + (e.step or 0) then
            return true
        end
    end
    return false
end
--- Clearance at `p`: the least over the enemies of the distance to them less their reach.
function ____exports.ClearanceAt(p, enemies)
    local cl = math.huge
    local bind
    for ____, e in ipairs(enemies) do
        local c = dist(p, e) - ____exports.ReachOf(e)
        if c < cl then
            cl = c
            bind = e
        end
    end
    return {cl = cl, bind = bind}
end
--- The step-back condition at `p`: the one definition the shadow's `sbk` and the harass exit and its re-entry guard (Ours.HarassExit) share.
-- Under someone's reach (`cl` under 0), and the binding enemy either inside its reach without the step (`ein`), or coming at us (`ecl` over 0)
-- for at least `CloseFor` seconds without a break and not coming for one of our creeps (`lure`). `closing` and `lure` answer per enemy pid.
function ____exports.BreakAt(p, enemies, closing, lure)
    local c = ____exports.ClearanceAt(p, enemies)
    local bind = c.bind
    local ____temp_0
    if bind ~= nil then
        ____temp_0 = closing(bind.pid)
    else
        ____temp_0 = nil
    end
    local cs = ____temp_0
    local ein = bind ~= nil and dist(p, bind) < ____exports.ReachOf(bind) - (bind.step or 0)
    local ____temp_1
    if bind ~= nil and c.cl < 0 then
        ____temp_1 = lure(bind.pid)
    else
        ____temp_1 = false
    end
    local lured = ____temp_1
    local coming = cs ~= nil and cs.ecl > 0 and cs.cdur >= ____exports.SETTINGS.CloseFor
    return {
        sbk = c.cl < 0 and (ein or coming and not lured),
        cl = c.cl,
        bind = bind,
        ecl = cs and cs.ecl,
        cdur = cs and cs.cdur or 0,
        ein = ein,
        lure = lured
    }
end
--- The leash spot for `i`: the nearest candidate with clearance of at least 0, then the one nearer our tower; with none clear, the highest clearance.
function ____exports.Spot(i)
    local speed = math.max(i.speed, ____exports.SETTINGS.MinSpeed)
    local best
    local bestCl = -math.huge
    local bestWalk = math.huge
    local bestHome = math.huge
    do
        local k = 0
        while k < ____exports.SETTINGS.Rings do
            local r = math.max(0, i.ourReach - ____exports.SETTINGS.Depth - k * ____exports.SETTINGS.Ring)
            do
                local a = 0
                while a < ____exports.SETTINGS.Angles do
                    do
                        local __continue20
                        repeat
                            local p = {
                                x = i.target.x + math.cos(2 * math.pi * a / ____exports.SETTINGS.Angles) * r,
                                y = i.target.y + math.sin(2 * math.pi * a / ____exports.SETTINGS.Angles) * r
                            }
                            local walk = dist(i.hero, p) / speed
                            if i.due ~= nil and walk > i.due then
                                __continue20 = true
                                break
                            end
                            local cl = ____exports.ClearanceAt(p, i.enemies).cl
                            local home = i.home ~= nil and dist(p, i.home) or 0
                            if best ~= nil then
                                local clear = cl >= 0
                                local bestClear = bestCl >= 0
                                if clear ~= bestClear then
                                    if not clear then
                                        __continue20 = true
                                        break
                                    end
                                elseif clear then
                                    if walk > bestWalk + ____exports.SETTINGS.TieWalk then
                                        __continue20 = true
                                        break
                                    end
                                    if walk >= bestWalk - ____exports.SETTINGS.TieWalk and home >= bestHome then
                                        __continue20 = true
                                        break
                                    end
                                else
                                    if cl < bestCl - ____exports.SETTINGS.Tie then
                                        __continue20 = true
                                        break
                                    end
                                    if cl <= bestCl + ____exports.SETTINGS.Tie then
                                        if walk > bestWalk then
                                            __continue20 = true
                                            break
                                        end
                                        if walk == bestWalk and home >= bestHome then
                                            __continue20 = true
                                            break
                                        end
                                    end
                                end
                            end
                            if i.ok ~= nil and not i.ok(p) then
                                __continue20 = true
                                break
                            end
                            best = p
                            bestCl = cl
                            bestWalk = walk
                            bestHome = home
                            __continue20 = true
                        until true
                        if not __continue20 then
                            break
                        end
                    end
                    a = a + 1
                end
            end
            k = k + 1
        end
    end
    local spot = best or ({x = i.hero.x, y = i.hero.y})
    local c = ____exports.ClearanceAt(spot, i.enemies)
    local out = {
        spot = spot,
        cl = c.cl,
        walk = dist(i.hero, spot) / speed
    }
    if c.bind ~= nil then
        out.bind = c.bind.pid
        out.bsrc = c.bind.src
        out.brch = ____exports.ReachOf(c.bind)
        out.mb = c.bind.speed * i.ap
        if i.heroTarget then
            out.bw = i.ourReach - ____exports.ReachOf(c.bind)
        end
    end
    local sp = ____exports.SpellReachOf(i.enemies)
    if i.heroTarget and sp ~= nil then
        out.bws = i.ourReach - sp
    end
    return out
end
local frameAt = -1
local frame = {}
--- One answer per hero, target, use and due time per frame (`DotaTime()`); `make` builds the input only on the first ask.
function ____exports.Ask(pid, tgt, use, due, make)
    local now = DotaTime()
    if now ~= frameAt then
        frameAt = now
        for k in pairs(frame) do
            frame[k] = nil
        end
    end
    local key = (((((tostring(pid) .. "|") .. tgt) .. "|") .. use) .. "|") .. tostring(due or "-")
    local o = frame[key]
    if o == nil then
        o = ____exports.Spot(make())
        frame[key] = o
    end
    return o
end
function ____exports.ResetCache()
    frameAt = -1
    for k in pairs(frame) do
        frame[k] = nil
    end
end
return ____exports
