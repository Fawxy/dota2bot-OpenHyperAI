--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__CountVarargs(...)
    return select("#", ...)
end

local function __TS__SparseArrayNew(...)
    local sparseArray = {...}
    sparseArray.sparseLength = __TS__CountVarargs(...)
    return sparseArray
end

local function __TS__SparseArrayPush(sparseArray, ...)
    local args = {...}
    local argsLen = __TS__CountVarargs(...)
    local listLen = sparseArray.sparseLength
    for i = 1, argsLen do
        sparseArray[listLen + i] = args[i]
    end
    sparseArray.sparseLength = listLen + argsLen
end

local function __TS__SparseArraySpread(sparseArray)
    local _unpack = unpack or table.unpack
    return _unpack(sparseArray, 1, sparseArray.sparseLength)
end
-- End of Lua Library inline imports
local ____exports = {}
local FR = require(GetScriptDirectory().."/FunLib/humaniser/fight_readings")
____exports.SETTINGS = {PathFactor = 1.2}
--- Seconds to walk `dist` at `speed`, the same estimate as `Eta` for callers with a distance and no unit (a rule's inputs).
function ____exports.Secs(dist, speed)
    return dist * ____exports.SETTINGS.PathFactor / math.max(1, speed)
end
--- Seconds for `u` to walk to `to`: through `via` in order when given (each leg a straight line), else straight there.
function ____exports.Eta(u, to, via)
    local d
    if via == nil then
        d = GetUnitToLocationDistance(u, to)
    else
        d = 0
        local from = u:GetLocation()
        local ____array_0 = __TS__SparseArrayNew(unpack(via))
        __TS__SparseArrayPush(____array_0, to)
        for ____, p in ipairs({__TS__SparseArraySpread(____array_0)}) do
            d, from = d + FR.Dist(from, p), p
        end
    end
    return ____exports.Secs(
        d,
        u:GetCurrentMovementSpeed()
    )
end
return ____exports
