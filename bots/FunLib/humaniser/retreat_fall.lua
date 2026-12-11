--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
--- The laning-stage drop's size in `mode_retreat_generic.lua` (`nDesire - 0.75`): a negative value with the drop that this
-- brings back to zero or more was taken below zero by the drop alone.
local LANING_DROP = 0.75
local episodes = {}
--- Drops the open episodes (tests).
function ____exports.ResetCache()
    for k in pairs(episodes) do
        episodes[k] = nil
    end
end
local function round2(v)
    return math.floor(v * 100 + 0.5) / 100
end
--- One `GetDesire` result of OHA's retreat. `drop`: the laning-stage drop was applied on this call; `unseen`: OHA's own count of
-- enemy heroes last seen within 3,200 in the last 5 s (`unseenCount`, undefined when the formula returned before it); `visible`:
-- its enemy heroes within 1,600 in sight (`#nEnemyHeroes`).
local function note(bot, d, drop, unseen, visible)
    if not Telemetry.IsEnabled() or type(d) ~= "number" then
        return
    end
    local v = d
    local pid = bot:GetPlayerID()
    local ep = episodes[pid]
    local pushed = drop and v + LANING_DROP >= 0
    if v < 0 then
        if ep ~= nil then
            ep.calls = ep.calls + 1
            if v < ep.min then
                ep.min = v
            end
            if pushed then
                ep.pushed = ep.pushed + 1
            end
            return
        end
        episodes[pid] = {
            t = DotaTime(),
            min = v,
            calls = 1,
            pushed = pushed and 1 or 0
        }
        Telemetry.Event(
            "retreat_fall",
            {
                {"pid", pid},
                {"ph", "start"},
                {
                    "d",
                    round2(v)
                },
                {"drop", drop and 1 or 0},
                {"push", pushed and 1 or 0},
                {"un", unseen},
                {"ne", visible},
                {
                    "hp",
                    math.floor(bot:GetHealth() / bot:GetMaxHealth() * 100 + 0.5)
                },
                {
                    "am",
                    HDebug.ModeName(bot:GetActiveMode())
                },
                {
                    "ad",
                    round2(bot:GetActiveModeDesire())
                }
            }
        )
        return
    end
    if ep == nil then
        return
    end
    episodes[pid] = nil
    Telemetry.Event(
        "retreat_fall",
        {
            {"pid", pid},
            {"ph", "end"},
            {
                "d",
                round2(v)
            },
            {
                "secs",
                round2(DotaTime() - ep.t)
            },
            {
                "dmin",
                round2(ep.min)
            },
            {"calls", ep.calls},
            {"npush", ep.pushed},
            {"un", unseen},
            {"ne", visible},
            {
                "hp",
                math.floor(bot:GetHealth() / bot:GetMaxHealth() * 100 + 0.5)
            },
            {
                "am",
                HDebug.ModeName(bot:GetActiveMode())
            },
            {
                "ad",
                round2(bot:GetActiveModeDesire())
            }
        }
    )
end
--- `note`, guarded: called from inside OHA's retreat `GetDesire`, so a fault here is logged (ev=lua_error) and never reaches it.
____exports.Note = Telemetry.Guard(
    "RetreatFall.Note",
    note,
    function() return nil end
)
return ____exports
