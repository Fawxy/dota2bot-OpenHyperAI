--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local ____dota = require(GetScriptDirectory().."/ts_libs/dota/index")
local BotMode = ____dota.BotMode
local Config = require(GetScriptDirectory().."/FunLib/humaniser/config")
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local ____reads = require(GetScriptDirectory().."/FunLib/humaniser/reads")
local READS = ____reads.READS
local ____tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local Tasks = ____tasks.ForOurs
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local NAME = "tower_hit"
____exports.SETTINGS = {
    From = 600,
    Reach = 2000,
    Secs = 20,
    Watch = 1,
    WaveGone = 2,
    Late = 60,
    BackOff = 250,
    FoeNear = 900,
    FoeReach = 300,
    RideCut = 5
}
--- The task's phases and the hold of each (ARCHITECTURE rule 8): the walk and the hit, both soft.
____exports.PHASES = {go = "soft", hit = "soft"}
local function holdOf(phase)
    return phase ~= nil and ____exports.PHASES[phase] or nil or "hard"
end
local running = {}
function ____exports.ResetCache()
    for k in pairs(running) do
        running[k] = nil
    end
end
--- The mode the decider hosts its rows in: the engine steps the task under it.
local HOST = BotMode.Farm
local function dist2(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
local function tgtOf(team, id)
    return (("tower:" .. tostring(team)) .. ":") .. tostring(id)
end
local function tatOf(t)
    if t.on == nil then
        return "none"
    end
    return t.on:IsHero() and "hero" or "creep"
end
--- The slot's line: every input of the gate, so banked logs replay it.
local function lineOf(bot, t, d)
    local since = t.since or DotaTime()
    return {
        kind = NAME,
        key = (tostring(t.id) .. ":") .. tostring(math.floor(since)),
        slot = since,
        want = true,
        fields = {
            {"twid", t.id},
            {"twtier", t.tier},
            {
                "twd",
                math.floor(d + 0.5)
            },
            {"twnc", t.creeps},
            {
                "twat",
                tatOf(t)
            },
            {
                "twmode",
                HDebug.ModeName(bot:GetActiveMode())
            }
        }
    }
end
--- The row's `wants`, with no side effects: the target while the task runs; else, from 10:00, the nearest tower within `Reach` that is open and has
-- our creeps in its range, as a start (a shadow: its line alone). Outside that situation, nothing, and no line.
local function rowWants(bot, reads, shadow)
    local cur = running[bot:GetPlayerID()]
    if cur ~= nil then
        return {tgt = cur.tgt}
    end
    if not bot:IsAlive() or Config.Now() < ____exports.SETTINGS.From then
        return nil
    end
    local me = bot:GetLocation()
    local best
    local bestD = math.huge
    for ____, t in ipairs(reads.tower.Of(bot:GetTeam())) do
        do
            local __continue13
            repeat
                if not t.open or t.creeps <= 0 or t.since == nil then
                    __continue13 = true
                    break
                end
                local d = dist2(me, t.at)
                if d <= ____exports.SETTINGS.Reach and d < bestD then
                    best = t
                    bestD = d
                end
                __continue13 = true
            until true
            if not __continue13 then
                break
            end
        end
    end
    if best == nil then
        return nil
    end
    local line = lineOf(bot, best, bestD)
    if shadow == true then
        return {line = line}
    end
    if Tasks.Jobs() == nil then
        return nil
    end
    local plan = {
        team = bot:GetTeam(),
        id = best.id
    }
    return {
        tgt = tgtOf(plan.team, plan.id),
        at = best.at,
        secs = ____exports.SETTINGS.Secs,
        guard = true,
        watch = ____exports.SETTINGS.Watch,
        line = line,
        data = plan
    }
end
local function jobLine(bot, r, phase, why, cut)
    Telemetry.Event(
        "job",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"job", NAME},
            {"aid", r.aid},
            {"phase", phase},
            {"tgt", phase == "start" and r.tgt or nil},
            {"why", why},
            {"host", HOST},
            {"cut", cut},
            {
                "hp",
                cut == "retreat" and math.floor(bot:GetHealth() / math.max(
                    1,
                    bot:GetMaxHealth()
                ) * 100 + 0.5) / 100 or nil
            }
        }
    )
end
--- Writes the phase line when the task enters a phase (`ev=job job=tower_hit phase=<name> hold=soft`).
local function notePhase(bot, r)
    if r.label == nil or r.label == r.phase then
        return
    end
    r.phase = r.label
    Telemetry.Event(
        "job",
        {
            {
                "pid",
                bot:GetPlayerID()
            },
            {"job", NAME},
            {"aid", r.aid},
            {"phase", r.label},
            {
                "hold",
                holdOf(r.label)
            }
        }
    )
end
--- What took the hero from a task the engine ended because the host mode lost it: `retreat` (the decider let go, or the retreat mode holds it), else the mode that does.
local function cutBy(bot, e)
    if e.success or e.reason ~= "preempted" then
        return nil
    end
    if Decider.LetGo(bot) or bot:GetActiveMode() == BotMode.Retreat then
        return "retreat"
    end
    return HDebug.ModeName(bot:GetActiveMode())
end
--- The task's end from a closed set: `fallen`, `shielded`, `wave`, `dead`, `late`, `cut`, `danger:<why>`; anything else as the engine names it.
function ____exports.EndOf(e)
    if e.success then
        return e.message or "ok"
    end
    if e.reason == "timeout" then
        return "late"
    end
    if e.reason == "dead" then
        return "dead"
    end
    if e.reason == "preempted" then
        return "cut"
    end
    if e.reason == "cancelled" and e.message ~= nil and string.sub(e.message, 1, 7) == "danger:" then
        return e.message
    end
    return e.reason .. (e.message ~= nil and ":" .. e.message or "")
end
local function finish(bot, r, e)
    running[bot:GetPlayerID()] = nil
    jobLine(
        bot,
        r,
        "end",
        ____exports.EndOf(e),
        cutBy(bot, e)
    )
end
--- Their creeps and summons (not neutrals) the hero attacks before the tower: within `FoeNear` of it and within the hero's attack range plus `FoeReach`.
local function foesOf(bot, tw)
    local out = {}
    local enemy = bot:GetTeam() == 2 and 3 or 2
    for ____, c in ipairs(bot:GetNearbyCreeps(
        bot:GetAttackRange() + ____exports.SETTINGS.FoeReach,
        true
    ) or ({})) do
        do
            local __continue34
            repeat
                if c:IsNull() or not c:IsAlive() or c:GetTeam() ~= enemy then
                    __continue34 = true
                    break
                end
                if dist2(
                    c:GetLocation(),
                    tw.at
                ) > ____exports.SETTINGS.FoeNear then
                    __continue34 = true
                    break
                end
                out[#out + 1] = c
                __continue34 = true
            until true
            if not __continue34 then
                break
            end
        end
    end
    return out
end
local function viewOf(t)
    if t == nil then
        return nil
    end
    return {
        unit = t.unit,
        at = t.at,
        range = t.range,
        open = t.open,
        creeps = t.creeps,
        on = t.on
    }
end
--- The row's `begin`: starts the task its offer carries; the decider writes the slot's line, with the attempt id set here.
local function rowBegin(bot, offer)
    local pid = bot:GetPlayerID()
    local plan = offer.data
    local jobs = Tasks.Jobs()
    if plan == nil or jobs == nil then
        return false
    end
    local r = {
        tgt = tgtOf(plan.team, plan.id),
        plan = plan
    }
    local deadline = DotaTime() + ____exports.SETTINGS.Late
    local ok = Tasks.Start(
        bot,
        {
            name = NAME,
            host = HOST,
            preemptAfter = ____exports.SETTINGS.RideCut,
            stallAfter = ____exports.SETTINGS.RideCut + 2,
            onEnd = function(e) return finish(bot, r, e) end
        },
        function(ctx) return jobs.towerHit(
            bot,
            {
                read = function() return viewOf(READS.tower.ById(plan.team, plan.id)) end,
                foes = function(tw) return foesOf(bot, tw) end,
                deadline = deadline,
                waveGone = ____exports.SETTINGS.WaveGone,
                backOff = ____exports.SETTINGS.BackOff
            },
            {
                label = function(l)
                    ctx.label(l)
                    r.label = l
                    pcall(notePhase, bot, r)
                end,
                urgent = ctx.urgent
            }
        ) end
    )
    if not ok then
        return false
    end
    r.aid = Telemetry.NextAid(pid)
    offer.aid = r.aid
    running[pid] = r
    jobLine(bot, r, "start", "trigger")
    return true
end
--- The runner's tick (a preempted or stalled task ends here), only with the switch on.
local function rowTick(bot, _reads, on)
    if on then
        Tasks.Tick(bot)
    end
end
--- The row's verb: one frame of the task; true once it has ended.
local function rowStep(bot)
    Tasks.Step(bot, HOST)
    return running[bot:GetPlayerID()] == nil
end
--- The hold of the phase the running task is in (`PHASES`), asked each decider round; hard with none running.
local function rowSoft(bot)
    local r = running[bot:GetPlayerID()]
    return r ~= nil and holdOf(r.phase or "go") == "soft"
end
--- The decider's row (registered in index.ts after the creep row, above the harass row).
____exports.ROW = {
    name = NAME,
    switch = "TowerHit",
    tick = rowTick,
    wants = rowWants,
    begin = rowBegin,
    step = rowStep,
    soft = rowSoft
}
--- A task runs for this hero.
function ____exports.Running(bot)
    return running[bot:GetPlayerID()] ~= nil
end
return ____exports
