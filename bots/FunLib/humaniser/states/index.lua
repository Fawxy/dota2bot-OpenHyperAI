--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local Config = require(GetScriptDirectory().."/FunLib/humaniser/config")
local LaneTable = require(GetScriptDirectory().."/FunLib/humaniser/states/lane_table")
local RuneJob = require(GetScriptDirectory().."/FunLib/humaniser/rune_job")
function ____exports.IsEnabled()
    return Config.IsEnabled()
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
