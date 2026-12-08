--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local Config = require(GetScriptDirectory().."/FunLib/humaniser/config")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local LaneTable = require(GetScriptDirectory().."/FunLib/humaniser/states/lane_table")
local RuneJob = require(GetScriptDirectory().."/FunLib/humaniser/rune_job")
--- `Ours.LaneThink`: the Lua Think runs at stock's laning desire, so mode_laning_generic leaves out its 0.9 last-hit lift.
function ____exports.StockDesire()
    return Ours.On("LaneThink")
end
function ____exports.IsEnabled()
    return Config.IsEnabled()
end
--- Whether this bot runs mode_laning_generic's Lua Think where OHA itself would leave Valve's laning: an ally of a human
-- in a drill game or with `Ours.Sustain` on (the lane-only hold and sustain's walk are rows of that Think), or any hero
-- of a team with `Ours.LaneThink` on. Decided once, at the file's load. Otherwise the answer is OHA's own.
function ____exports.MayOwn(bot)
    if not ____exports.IsEnabled() then
        return false
    end
    return ____exports.StockDesire() or LaneConfig.IsAllyOfHuman(bot) and (Ours.On("Sustain") or Drill.Active() ~= nil)
end
--- mode_rune_generic: OHA's own wisdom logic stands aside while the rune job holds the shrine for this bot.
function ____exports.WisdomOwned(bot)
    return RuneJob.ShrineHeld(bot)
end
local laneCtx = {}
--- mode_laning_generic's Think for a bot that owns it: the name of the lane table row that acted (states/lane_table).
function ____exports.LaneStep(bot, cb)
    local pid = bot:GetPlayerID()
    local c = laneCtx[pid]
    if c == nil or c.cb ~= cb then
        c = {cb = cb, ctx = {
            enabled = ____exports.IsEnabled,
            ohaLastHit = cb.ohaLastHit,
            ohaDeny = cb.ohaDeny,
            ohaLocal = cb.ohaLocal,
            ohaPosition = cb.ohaPosition
        }}
        laneCtx[pid] = c
    end
    return LaneTable.Walk(bot, c.ctx)
end
return ____exports
