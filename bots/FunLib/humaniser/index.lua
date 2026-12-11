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
local Config = require(GetScriptDirectory().."/FunLib/humaniser/config")
local HDebug = require(GetScriptDirectory().."/FunLib/humaniser/debug")
local Overlay = require(GetScriptDirectory().."/FunLib/humaniser/overlay")
local Camps = require(GetScriptDirectory().."/FunLib/humaniser/camps")
local Chat = require(GetScriptDirectory().."/FunLib/humaniser/chat")
local DesireLog = require(GetScriptDirectory().."/FunLib/humaniser/desire_log")
local LaneConfig = require(GetScriptDirectory().."/FunLib/humaniser/lane_config")
local Telemetry = require(GetScriptDirectory().."/FunLib/humaniser/telemetry")
local RegenObs = require(GetScriptDirectory().."/FunLib/humaniser/regen_obs")
local ApiProbe = require(GetScriptDirectory().."/FunLib/humaniser/api_probe")
local SwingProbe = require(GetScriptDirectory().."/FunLib/humaniser/swing_probe")
local LaneHitsProbe = require(GetScriptDirectory().."/FunLib/humaniser/lane_hits_probe")
local VisionMap = require(GetScriptDirectory().."/FunLib/humaniser/vision_map")
local Ours = require(GetScriptDirectory().."/FunLib/humaniser/ours")
local StackJob = require(GetScriptDirectory().."/FunLib/humaniser/stack_job")
local RuneJob = require(GetScriptDirectory().."/FunLib/humaniser/rune_job")
local RunePickup = require(GetScriptDirectory().."/FunLib/humaniser/rune_pickup")
local RunePlan = require(GetScriptDirectory().."/FunLib/humaniser/rune_plan")
local Plays = require(GetScriptDirectory().."/FunLib/humaniser/plays/plays")
local PullJob = require(GetScriptDirectory().."/FunLib/humaniser/pull_job")
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local CreepOffer = require(GetScriptDirectory().."/FunLib/humaniser/creep_offer")
local FarmLoop = require(GetScriptDirectory().."/FunLib/humaniser/farm_loop")
local HarassOffer = require(GetScriptDirectory().."/FunLib/humaniser/harass_offer")
local LeashShadow = require(GetScriptDirectory().."/FunLib/humaniser/leash_shadow")
local AssistOffer = require(GetScriptDirectory().."/FunLib/humaniser/assist_offer")
local CreepRow = require(GetScriptDirectory().."/FunLib/humaniser/creep_row")
local HarassRow = require(GetScriptDirectory().."/FunLib/humaniser/harass_row")
local HandsOff = require(GetScriptDirectory().."/FunLib/humaniser/hands_off")
local Chooser = require(GetScriptDirectory().."/FunLib/humaniser/chooser")
local Decider = require(GetScriptDirectory().."/FunLib/humaniser/decider")
local ChoiceShadow = require(GetScriptDirectory().."/FunLib/humaniser/choice_shadow")
local Overrides = require(GetScriptDirectory().."/FunLib/humaniser/overrides")
local Drill = require(GetScriptDirectory().."/FunLib/humaniser/drill")
local Tasks = require(GetScriptDirectory().."/FunLib/humaniser/tasks")
local States = require(GetScriptDirectory().."/FunLib/humaniser/states/index")
local Retreat = require(GetScriptDirectory().."/FunLib/humaniser/retreat")
local SustainGather = require(GetScriptDirectory().."/FunLib/humaniser/sustain_gather")
local SustainAct = require(GetScriptDirectory().."/FunLib/humaniser/sustain_act")
local SafeGather = require(GetScriptDirectory().."/FunLib/humaniser/safe_gather")
local RetreatClamp = require(GetScriptDirectory().."/FunLib/humaniser/retreat_clamp")
local HelpGate = require(GetScriptDirectory().."/FunLib/humaniser/help_gate")
local OhaSanity = require(GetScriptDirectory().."/FunLib/humaniser/oha_sanity")
local FightJoin = require(GetScriptDirectory().."/FunLib/humaniser/fight_join")
local DangerRead = require(GetScriptDirectory().."/FunLib/humaniser/danger_read")
local CastLog = require(GetScriptDirectory().."/FunLib/humaniser/cast_log")
local FogMemory = require(GetScriptDirectory().."/FunLib/humaniser/fog_memory")
local RetreatFall = require(GetScriptDirectory().."/FunLib/humaniser/retreat_fall")
local WorldFacts = require(GetScriptDirectory().."/FunLib/humaniser/world_facts")
____exports.Config = Config
____exports.HDebug = HDebug
____exports.Chat = Chat
____exports.LaneConfig = LaneConfig
____exports.Telemetry = Telemetry
____exports.Ours = Ours
____exports.StackJob = StackJob
____exports.RuneJob = RuneJob
____exports.RunePickup = RunePickup
____exports.RunePlan = RunePlan
____exports.Plays = Plays
____exports.PullJob = PullJob
____exports.CampRead = CampRead
____exports.CreepOffer = CreepOffer
____exports.CreepRow = CreepRow
____exports.Chooser = Chooser
____exports.Decider = Decider
____exports.Overrides = Overrides
____exports.Drill = Drill
____exports.ChoiceShadow = ChoiceShadow
____exports.Tasks = Tasks
____exports.States = States
____exports.Retreat = Retreat
____exports.SustainGather = SustainGather
____exports.SustainAct = SustainAct
____exports.SafeGather = SafeGather
____exports.RetreatClamp = RetreatClamp
____exports.HelpGate = HelpGate
____exports.OhaSanity = OhaSanity
____exports.FightJoin = FightJoin
____exports.RetreatFall = RetreatFall
function ____exports.IsEnabled()
    return Config.IsEnabled()
end
local fogSnap = Telemetry.Guard(
    "FogMemory.SnapOf",
    FogMemory.SnapOf,
    function() return {} end
)
local function telemetryContext(bot)
    local fog = fogSnap(bot)
    return {
        by = DesireLog.Explain(
            bot,
            bot:GetActiveMode()
        ),
        competing = DesireLog.Competing(bot),
        vd = fog.vd,
        fog = fog.fog
    }
end
local steps = {
    feed = function(bot)
        if not WorldFacts.FeedDue() then
            return
        end
        Camps.FeedNeutralSpeeds(bot)
        WorldFacts.FeedLaneCreepSpeed(bot)
    end,
    telemetry = Telemetry.Tick,
    regen = RegenObs.Tick,
    sustain = function(bot)
        if not SustainAct.Holds(bot) then
            SustainGather.Tick(bot)
        end
    end,
    landing = SafeGather.Tick,
    pullSeeds = function(_bot) return PullJob.LogSeeds() end,
    creepOfferShadow = CreepOffer.Shadow,
    harassShadow = HarassOffer.Shadow,
    assistShadow = AssistOffer.Shadow,
    fightJoinShadow = FightJoin.Shadow,
    dangerShadow = DangerRead.Tick,
    leashStand = LeashShadow.Stand,
    probe = ApiProbe.Tick,
    tasks = Tasks.Tick
}
local frameAt
local frameNo = 0
local allSteps = true
--- Whether this frame runs every step (each Config TickEvery-th frame) or only the frame steps.
local function stepsDue()
    local now = GameTime()
    if now ~= frameAt then
        frameAt = now
        frameNo = frameNo + 1
        local every = Config.Get().TickEvery
        allSteps = every <= 1 or frameNo % every == 0
    end
    return allSteps
end
--- The steps that run on the frames between: each names what a lower rate would lose. Every other step reads the world
-- ten times a second: the modes that act on them run 3 to 6 times a second, and a step that counts time in tenths
-- (a teleport's settle) may be read a tick late.
local function frameSteps(bot)
    if Drill.Active() ~= nil then
        Drill.Tick(bot)
    end
    steps.telemetry(bot, telemetryContext, true)
end
--- A `Think` in `_G` makes the engine skip mode selection and run that Think for all five heroes of the team for the rest
-- of the game (docs/team/VALVE-MODES-ENGINE.md, master). Nothing assigns one on purpose: a mode file's Think lives in that
-- file's own scope, so one in `_G` is a stray global from a required module (tests/humaniser/syntax_check.js fails on one
-- at load). Cleared and reported (ev=lua_error where=global_think, printed with telemetry on or off). Not known: whether the engine still
-- calls ItemUsageThink, and so this, once a global Think has taken over, and whether clearing it gives mode selection back.
local function clearGlobalThink()
    if rawget(_G, "Think") == nil then
        return
    end
    rawset(_G, "Think", nil)
    Telemetry.Failed("global_think", "a global Think was set; cleared")
end
local function tick(bot)
    clearGlobalThink()
    local all = stepsDue()
    if bot:IsHero() and not bot:IsIllusion() then
        SwingProbe.Tick(bot)
        LaneHitsProbe.Tick(bot)
        pcall(Overlay.Draw, bot)
    end
    if not Config.IsEnabled() then
        if Telemetry.IsEnabled() and bot:IsHero() and not bot:IsIllusion() then
            Telemetry.Tick(bot, nil, not all)
            if all then
                pcall(RegenObs.Tick, bot)
            end
        end
        return
    end
    if not bot:IsHero() or bot:IsIllusion() then
        return
    end
    if not all then
        frameSteps(bot)
        return
    end
    pcall(steps.feed, bot)
    Chat.EnsureInstalled(bot)
    Telemetry.SubscribeChat(bot:GetTeam())
    Chat.FlushDeferred(function(tag, line) return HDebug.Log(tag, line) end)
    Drill.Tick(bot)
    Retreat.Tick(bot)
    pcall(steps.landing, bot)
    steps.telemetry(bot, telemetryContext)
    pcall(CastLog.Tick, bot)
    pcall(steps.regen, bot)
    pcall(steps.sustain, bot)
    pcall(steps.pullSeeds, bot)
    pcall(steps.creepOfferShadow, bot)
    pcall(steps.harassShadow, bot)
    pcall(steps.assistShadow, bot)
    pcall(steps.fightJoinShadow, bot)
    pcall(steps.dangerShadow, bot)
    pcall(steps.leashStand, bot)
    pcall(steps.probe, bot)
    pcall(VisionMap.Tick, bot)
    steps.tasks(bot)
    HDebug.SharedStateProbe(bot)
end
local function none()
    return nil
end
local function no()
    return false
end
local function zero()
    return 0
end
if Telemetry.GuardsEnabled() then
    Telemetry.GuardModule("States", States, {WisdomOwned = no})
    Telemetry.GuardModule("StackJob", StackJob, {Step = no, End = none, Running = no, NoteIdleHeld = none})
    Telemetry.GuardModule(
        "Drill",
        Drill,
        {
            Tick = none,
            Held = no,
            Casts = no,
            Hold = no,
            LaneOnly = no,
            InLane = no,
            InLaneDenies = no,
            ForbidsItem = no,
            ForbidsCast = no,
            IdleStatue = no,
            Owns = no,
            ForcedJob = none,
            ForcedAt = none,
            RoleOf = function() return "play" end,
            Implied = none,
            RepTimes = none,
            RepAt = zero,
            Name = none,
            Active = none
        }
    )
    Telemetry.GuardModule("Chooser", Chooser, {
        RunningJobName = none,
        Decide = none,
        FarmThink = no,
        Abort = none,
        HoldsRun = no,
        PullsNeutrals = no,
        HoldsIdle = no,
        HoldsCasts = no,
        Benched = no,
        Bench = no
    })
    Telemetry.GuardModule("SustainGather", SustainGather, {Bought = none})
    Telemetry.GuardModule("SustainAct", SustainAct, {
        ItemThink = none,
        Holds = no,
        HoldsItem = no,
        HoldsBuy = no,
        OwnsCourier = no,
        Walking = no,
        Step = no,
        ResetCache = none
    })
    Telemetry.GuardModule(
        "RetreatClamp",
        RetreatClamp,
        {Apply = function(_bot, d) return d end}
    )
    Telemetry.GuardModule(
        "HelpGate",
        HelpGate,
        {
            Allow = function() return true end,
            ResetCache = none
        }
    )
    Telemetry.GuardModule("OhaSanity", OhaSanity, {HoldsCase2 = no, ResetCache = none})
    Telemetry.GuardModule("FightJoin", FightJoin, {
        Enabled = no,
        Desire = none,
        Joining = no,
        Think = none,
        Release = none
    })
    Telemetry.GuardModule("Retreat", Retreat, {
        Desire = none,
        Think = none,
        Tick = none,
        Running = no,
        Owns = no,
        On = no,
        Fountain = none,
        TowerOnUs = none,
        ResetCache = none
    })
end
if Telemetry.GuardsEnabled() then
    steps.creepOfferShadow = Telemetry.Guard("CreepOffer.Shadow", steps.creepOfferShadow)
    steps.harassShadow = Telemetry.Guard("HarassOffer.Shadow", steps.harassShadow)
    steps.assistShadow = Telemetry.Guard("AssistOffer.Shadow", steps.assistShadow)
    steps.fightJoinShadow = Telemetry.Guard("FightJoin.Shadow", steps.fightJoinShadow)
end
if Telemetry.GuardsEnabled() then
    for k, fn in pairs(steps) do
        steps[k] = Telemetry.PerfStep("Tick:" .. k, fn)
    end
end
Telemetry.PerfDeepInstall()
local rows = {
    {"PullRow", PullJob.ROW},
    {"StackRow", StackJob.ROW},
    {"CreepRow", CreepRow.ROW},
    {"FarmLoopRow", FarmLoop.ROW},
    {"HarassRow", HarassRow.ROW},
    {"HandsOff", HandsOff.ROW}
}
if __TS__ArrayIndexOf(Decider.ROWS, PullJob.ROW) < 0 then
    for ____, ____value in ipairs(rows) do
        local where = ____value[1]
        local row = ____value[2]
        if Telemetry.GuardsEnabled() then
            row.wants = Telemetry.Guard(where .. ".wants", row.wants, none)
            row.begin = Telemetry.Guard(where .. ".begin", row.begin, no)
            row.step = Telemetry.Guard(
                where .. ".step",
                row.step,
                function() return true end
            )
            if row.who ~= nil then
                row.who = Telemetry.Guard(where .. ".who", row.who, no)
            end
            if row.tick ~= nil then
                row.tick = Telemetry.Guard(where .. ".tick", row.tick, none)
            end
        end
        Decider.Add(row)
    end
    CreepOffer.SetRow(
        Telemetry.GuardsEnabled() and Telemetry.Guard("CreepRow.Consider", CreepRow.Consider) or CreepRow.Consider,
        CreepRow.On,
        CreepRow.OfferLead
    )
end
local guardedTick = Telemetry.GuardsEnabled() and Telemetry.Guard("Tick", tick) or tick
function ____exports.Tick(bot)
    guardedTick(bot)
end
return ____exports
