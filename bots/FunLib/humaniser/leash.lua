--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local EnemyReach = require(GetScriptDirectory().."/FunLib/humaniser/enemy_reach")
____exports.SETTINGS = {
    Depth = 75,
    Ring = 100,
    Angles = 16,
    Rings = 3,
    UnseenCap = 3,
    Tie = 1,
    MinSpeed = 100
}
local function dist(a, b)
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
end
--- An enemy's reach as the read counts it: the unseen grow by their speed over the seconds unseen, capped.
function ____exports.ReachOf(e)
    return e.reach + (e.tss > 0 and e.speed * math.min(e.tss, ____exports.SETTINGS.UnseenCap) or 0)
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
--- The leash spot for `i`: the highest clearance among the ring candidates, then the shorter walk, then the one nearer our tower.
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
                        local __continue10
                        repeat
                            local p = {
                                x = i.target.x + math.cos(2 * math.pi * a / ____exports.SETTINGS.Angles) * r,
                                y = i.target.y + math.sin(2 * math.pi * a / ____exports.SETTINGS.Angles) * r
                            }
                            local cl = ____exports.ClearanceAt(p, i.enemies).cl
                            local walk = dist(i.hero, p) / speed
                            local home = i.home ~= nil and dist(p, i.home) or 0
                            if best ~= nil then
                                if cl < bestCl - ____exports.SETTINGS.Tie then
                                    __continue10 = true
                                    break
                                end
                                if cl <= bestCl + ____exports.SETTINGS.Tie then
                                    if walk > bestWalk then
                                        __continue10 = true
                                        break
                                    end
                                    if walk == bestWalk and home >= bestHome then
                                        __continue10 = true
                                        break
                                    end
                                end
                            end
                            if i.ok ~= nil and not i.ok(p) then
                                __continue10 = true
                                break
                            end
                            best = p
                            bestCl = cl
                            bestWalk = walk
                            bestHome = home
                            __continue10 = true
                        until true
                        if not __continue10 then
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
        out.mb = c.bind.speed * (i.ap + EnemyReach.SETTINGS.React)
        if i.heroTarget then
            out.bw = i.ourReach - ____exports.ReachOf(c.bind)
        end
    end
    return out
end
local frameAt = -1
local frame = {}
--- One answer per hero and target per frame (`DotaTime()`); `make` builds the input only on the first ask.
function ____exports.Ask(pid, tgt, make)
    local now = DotaTime()
    if now ~= frameAt then
        frameAt = now
        for k in pairs(frame) do
            frame[k] = nil
        end
    end
    local key = (tostring(pid) .. "|") .. tgt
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
