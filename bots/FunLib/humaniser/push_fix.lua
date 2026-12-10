--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
-- Lua Library inline imports
local function __TS__ArrayFilter(self, callbackfn, thisArg)
    local result = {}
    local len = 0
    for i = 1, #self do
        if callbackfn(thisArg, self[i], i - 1, self) then
            len = len + 1
            result[len] = self[i]
        end
    end
    return result
end

local function __TS__ArrayFind(self, predicate, thisArg)
    for i = 1, #self do
        local elem = self[i]
        if predicate(thisArg, elem, i - 1, self) then
            return elem
        end
    end
    return nil
end

local function __TS__ArrayMap(self, callbackfn, thisArg)
    local result = {}
    for i = 1, #self do
        result[i] = callbackfn(thisArg, self[i], i - 1, self)
    end
    return result
end

local function __TS__ArrayIncludes(self, searchElement, fromIndex)
    if fromIndex == nil then
        fromIndex = 0
    end
    local len = #self
    local k = fromIndex
    if fromIndex < 0 then
        k = len + fromIndex
    end
    if k < 0 then
        k = 0
    end
    for i = k + 1, len do
        if self[i] == searchElement then
            return true
        end
    end
    return false
end
-- End of Lua Library inline imports
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotScriptEnums = ____dota.BotScriptEnums
local Lane = ____dota.Lane
local Tower = ____dota.Tower
local FR = require(GetScriptDirectory().."/FunLib/humaniser/fight_readings")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
____exports.SETTINGS = {Every = 1, Stick = 1000, Safe = 1600}
function ____exports.On()
    return Ours.On("Push")
end
local LANES = {{Lane.Top, "top", {Tower.Top1, Tower.Top2, Tower.Top3}}, {Lane.Mid, "mid", {Tower.Mid1, Tower.Mid2, Tower.Mid3}}, {Lane.Bot, "bot", {Tower.Bot1, Tower.Bot2, Tower.Bot3}}}
--- The lane's first standing enemy tower that can be hit (T2 and T3 are invulnerable while the tier below stands).
local function towerOf(towers)
    local enemy = GetOpposingTeam()
    for ____, id in ipairs(towers) do
        do
            local __continue4
            repeat
                local t = GetTower(enemy, id)
                if t == nil or t == nil or not t:IsAlive() then
                    __continue4 = true
                    break
                end
                local ____t_IsInvulnerable_result_0
                if t:IsInvulnerable() then
                    ____t_IsInvulnerable_result_0 = nil
                else
                    ____t_IsInvulnerable_result_0 = t
                end
                return ____t_IsInvulnerable_result_0
            until true
            if not __continue4 then
                break
            end
        end
    end
    return nil
end
--- Each lane's read for `bot`: its wave's distance to the tower, the hero's to the wave, the heroes there; `score` absent when the
-- lane has no tower to hit or its enemies outnumber ours there.
function ____exports.Reads(bot)
    local team = GetTeam()
    local out = {}
    for ____, ____value in ipairs(LANES) do
        local lane = ____value[1]
        local name = ____value[2]
        local towers = ____value[3]
        local tw = towerOf(towers)
        local front = GetLaneFrontLocation(team, lane, 0)
        local foes = #__TS__ArrayFilter(
            FR.EnemiesNear(front, ____exports.SETTINGS.Safe),
            function(____, e) return e:CanBeSeen() end
        )
        local ours = #FR.AlliesNear(front, ____exports.SETTINGS.Safe, {bot})
        local r = {lane = lane, name = name, foes = foes, ours = ours}
        if tw ~= nil then
            r.wave = FR.Dist(
                front,
                tw:GetLocation()
            )
            r.hero = GetUnitToLocationDistance(bot, front)
            if foes <= ours then
                r.score = r.wave + r.hero
            end
        end
        out[#out + 1] = r
    end
    return out
end
--- The pick from `reads`: the best score, the current lane kept while it scores within `Stick` of it.
function ____exports.Pick(reads, cur)
    local best
    for ____, r in ipairs(reads) do
        if r.score ~= nil and (best == nil or r.score < best.score) then
            best = r
        end
    end
    if best == nil then
        return {why = "none"}
    end
    local kept = __TS__ArrayFind(
        reads,
        function(____, r) return r.lane == cur end
    )
    if kept ~= nil and kept.score ~= nil and kept.score <= best.score + ____exports.SETTINGS.Stick then
        return {lane = kept.lane, why = kept.lane == best.lane and "best" or "stick"}
    end
    return {lane = best.lane, why = "best"}
end
local memos = {}
local function fieldOf(reads)
    local function n(v)
        return v == nil and "-" or tostring(math.floor(v + 0.5))
    end
    return table.concat(
        __TS__ArrayMap(
            reads,
            function(____, r) return (((((((r.name .. ":") .. n(r.wave)) .. "/") .. n(r.hero)) .. "/") .. tostring(r.foes)) .. "/") .. tostring(r.ours) end
        ),
        ";"
    )
end
--- The lane `bot`'s push goes to, or undefined for stock's own (the hook in aba_push GetPushDesireHelper, asked once per lane each
-- frame it gets that far). Read once a `Every`; each change of the pick writes `ev=choice kind=push_lane`, as a shadow
-- (`src=shadow go=0 why=off`) with the switch off and telemetry on, so both arms log the same picks.
function ____exports.LaneFor(bot)
    local on = ____exports.On()
    if not on and not Telemetry.IsEnabled() then
        return nil
    end
    local pid = bot:GetPlayerID()
    local now = DotaTime()
    local m = memos[pid]
    if m == nil then
        m = {at = -math.huge}
        memos[pid] = m
    end
    if now - m.at >= ____exports.SETTINGS.Every then
        m.at = now
        local reads = ____exports.Reads(bot)
        local ____exports_Pick_result_1 = ____exports.Pick(reads, m.lane)
        local lane = ____exports_Pick_result_1.lane
        local why = ____exports_Pick_result_1.why
        m.lane = lane
        local key = tostring(lane or 0)
        if key ~= m.logged then
            m.logged = key
            Telemetry.Event(
                "choice",
                {
                    {"pid", pid},
                    {"kind", "push_lane"},
                    {"want", lane ~= nil and 1 or 0},
                    {"go", on and lane ~= nil and 1 or 0},
                    {"why", on and why or "off"},
                    {"src", on and "own" or "shadow"},
                    {"lane", lane or 0},
                    {
                        "slot",
                        math.floor(now * 10 + 0.5) / 10
                    },
                    {
                        "pls",
                        fieldOf(reads)
                    }
                }
            )
        end
    end
    local ____on_2
    if on then
        ____on_2 = m.lane
    else
        ____on_2 = nil
    end
    return ____on_2
end
--- Stock's busy activities (utils `IsBotThinkingMeaningfulAction`) without running: a hero on the way is asked again.
local BUSY = {
    ACTIVITY_ATTACK,
    ACTIVITY_ATTACK2,
    ACTIVITY_ATTACK_EVENT,
    ACTIVITY_CAST_ABILITY_1,
    ACTIVITY_CAST_ABILITY_2,
    ACTIVITY_CAST_ABILITY_3,
    ACTIVITY_CAST_ABILITY_4,
    ACTIVITY_CAST_ABILITY_5,
    ACTIVITY_CAST_ABILITY_6,
    ACTIVITY_CHANNEL_ABILITY_1,
    ACTIVITY_CHANNEL_ABILITY_2,
    ACTIVITY_CHANNEL_ABILITY_3,
    ACTIVITY_CHANNEL_ABILITY_4,
    ACTIVITY_CHANNEL_ABILITY_5,
    ACTIVITY_CHANNEL_ABILITY_6
}
--- PushThink's busy gate under the switch: an attack, cast or channel under way, or a queued action; running is not busy.
function ____exports.Busy(bot)
    if __TS__ArrayIncludes(
        BUSY,
        bot:GetAnimActivity()
    ) then
        return true
    end
    return bot:NumQueuedActions() > 0
end
--- Whether `bot` is running (the attack-move is re-sent only to a hero that stopped).
function ____exports.Running(bot)
    return bot:GetAnimActivity() == ACTIVITY_RUN
end
local nextMove = {}
--- The hero's own movement timer (stock's PushThink shares one across its team).
function ____exports.NextMove(bot)
    return nextMove[bot:GetPlayerID()] or 0
end
function ____exports.SetNextMove(bot, t)
    nextMove[bot:GetPlayerID()] = t
end
return ____exports
