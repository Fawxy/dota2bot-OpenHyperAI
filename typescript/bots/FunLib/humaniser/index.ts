/**
 * Humaniser entry point, exposed as J.Humaniser.
 * Tick(bot) runs every frame per bot from ItemUsageThink, before that function's throttle.
 */
import { Unit } from "bots/ts_libs/dota";
import * as Config from "bots/FunLib/humaniser/config";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as Overlay from "bots/FunLib/humaniser/overlay";
import * as Camps from "bots/FunLib/humaniser/camps";
import * as Chat from "bots/FunLib/humaniser/chat";
import * as DesireLog from "bots/FunLib/humaniser/desire_log";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as RegenObs from "bots/FunLib/humaniser/regen_obs";
import * as ApiProbe from "bots/FunLib/humaniser/api_probe";
import * as SwingProbe from "bots/FunLib/humaniser/swing_probe";
import * as LaneHitsProbe from "bots/FunLib/humaniser/lane_hits_probe";
import * as VisionMap from "bots/FunLib/humaniser/vision_map";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as StackJob from "bots/FunLib/humaniser/stack_job";
import * as RuneJob from "bots/FunLib/humaniser/rune_job";
import * as RunePickup from "bots/FunLib/humaniser/rune_pickup";
import * as RunePlan from "bots/FunLib/humaniser/rune_plan";
import * as Plays from "bots/FunLib/humaniser/plays/plays";
import * as PullJob from "bots/FunLib/humaniser/pull_job";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import * as CreepOffer from "bots/FunLib/humaniser/creep_offer";
import * as FarmLoop from "bots/FunLib/humaniser/farm_loop";
import * as HarassOffer from "bots/FunLib/humaniser/harass_offer";
import * as LeashShadow from "bots/FunLib/humaniser/leash_shadow";
import * as AssistOffer from "bots/FunLib/humaniser/assist_offer";
import * as CreepRow from "bots/FunLib/humaniser/creep_row";
import * as HarassRow from "bots/FunLib/humaniser/harass_row";
import * as HandsOff from "bots/FunLib/humaniser/hands_off";
import * as Chooser from "bots/FunLib/humaniser/chooser";
import * as Decider from "bots/FunLib/humaniser/decider";
import * as ChoiceShadow from "bots/FunLib/humaniser/choice_shadow";
import * as Overrides from "bots/FunLib/humaniser/overrides";
import * as Drill from "bots/FunLib/humaniser/drill";

export { Config, HDebug, Chat, LaneConfig, Telemetry, Ours, StackJob, RuneJob, RunePickup, RunePlan, Plays, PullJob, CampRead, CreepOffer, CreepRow, Chooser, Decider, Overrides, Drill, ChoiceShadow };
// tasks: task runner spike
import * as Tasks from "bots/FunLib/humaniser/tasks";
// tasks: task runner spike
export { Tasks };
import * as States from "bots/FunLib/humaniser/states/index";
export { States };
import * as Retreat from "bots/FunLib/humaniser/retreat";
export { Retreat };
import * as SustainGather from "bots/FunLib/humaniser/sustain_gather";
export { SustainGather };
import * as SustainAct from "bots/FunLib/humaniser/sustain_act";
export { SustainAct };
import * as SafeGather from "bots/FunLib/humaniser/safe_gather";
export { SafeGather };
import * as RetreatClamp from "bots/FunLib/humaniser/retreat_clamp";
export { RetreatClamp };
import * as HelpGate from "bots/FunLib/humaniser/help_gate";
export { HelpGate };
import * as OhaSanity from "bots/FunLib/humaniser/oha_sanity";
export { OhaSanity };
import * as FightJoin from "bots/FunLib/humaniser/fight_join";
export { FightJoin };
import * as DangerRead from "bots/FunLib/humaniser/danger_read";
import * as CastLog from "bots/FunLib/humaniser/cast_log";
import * as FogMemory from "bots/FunLib/humaniser/fog_memory";
import * as RetreatFall from "bots/FunLib/humaniser/retreat_fall";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";
export { RetreatFall };

export function IsEnabled(): boolean {
    return Config.IsEnabled();
}

const fogSnap = Telemetry.Guard("FogMemory.SnapOf", FogMemory.SnapOf, () => ({}));

function telemetryContext(this: void, bot: Unit): Telemetry.BotContext {
    const fog = fogSnap(bot);
    return { by: DesireLog.Explain(bot, bot.GetActiveMode()), competing: DesireLog.Competing(bot), vd: fog.vd, fog: fog.fog };
}

// The unguarded steps of tick, so the perf probe can time each (Telemetry.PerfStep; installed below, after the guards).
// Copied here at load, before GuardModule runs: a step that gets a guard later must leave this table and be called by name.
const steps = {
    feed: (bot: Unit) => {
        if (!WorldFacts.FeedDue()) return;
        Camps.FeedNeutralSpeeds(bot);
        WorldFacts.FeedLaneCreepSpeed(bot);
    },
    telemetry: Telemetry.Tick,
    regen: RegenObs.Tick,
    // A hero sustain carries logs its own cut from ItemThink: the shadow skips it.
    sustain: (bot: Unit) => {
        if (!SustainAct.Holds(bot)) SustainGather.Tick(bot);
    },
    landing: SafeGather.Tick,
    pullSeeds: (_bot: Unit) => PullJob.LogSeeds(),
    creepOfferShadow: CreepOffer.Shadow,
    harassShadow: HarassOffer.Shadow,
    assistShadow: AssistOffer.Shadow,
    fightJoinShadow: FightJoin.Shadow,
    dangerShadow: DangerRead.Tick,
    leashStand: LeashShadow.Stand,
    probe: ApiProbe.Tick,
    tasks: Tasks.Tick,
};

// One Lua VM per team, so a team's bots share this clock and run their steps on the same frames: a "first caller this
// frame" step still runs once, and lane partners read each other's state from the same frame.
let frameAt: number | undefined;
let frameNo = 0;
let allSteps = true;

/** Whether this frame runs every step (each Config TickEvery-th frame) or only the frame steps. */
function stepsDue(): boolean {
    const now = GameTime();
    if (now !== frameAt) {
        frameAt = now;
        frameNo++;
        const every = Config.Get().TickEvery;
        allSteps = every <= 1 || frameNo % every === 0;
    }
    return allSteps;
}

/**
 * The steps that run on the frames between: each names what a lower rate would lose. Every other step reads the world
 * ten times a second: the modes that act on them run 3 to 6 times a second, and a step that counts time in tenths
 * (a teleport's settle) may be read a tick late.
 */
function frameSteps(this: void, bot: Unit): void {
    // A rig places and releases units to the frame; no drill, no step.
    if (Drill.Active() !== undefined) Drill.Tick(bot);
    steps.telemetry(bot, telemetryContext, true);
}

/**
 * A `Think` in `_G` makes the engine skip mode selection and run that Think for all five heroes of the team for the rest
 * of the game (docs/team/VALVE-MODES-ENGINE.md, master). Nothing assigns one on purpose: a mode file's Think lives in that
 * file's own scope, so one in `_G` is a stray global from a required module (tests/humaniser/syntax_check.js fails on one
 * at load). Cleared and reported (ev=lua_error where=global_think, printed with telemetry on or off). Not known: whether the engine still
 * calls ItemUsageThink, and so this, once a global Think has taken over, and whether clearing it gives mode selection back.
 */
function clearGlobalThink(this: void): void {
    if (rawget(_G as any, "Think") === undefined) return;
    rawset(_G as any, "Think", undefined);
    Telemetry.Failed("global_think", "a global Think was set; cleared");
}

function tick(this: void, bot: Unit): void {
    // Every frame and before the enable check (the switches-off arm too): one rawget, as early as the engine lets it run.
    clearGlobalThink();
    const all = stepsDue();
    // Probe games only (Overrides.SwingProbe): every frame, since a swing's fire and landing are timed to the frame; once
    // per team VM per frame. Before the enable check, so a switches-off game probes as well.
    if (bot.IsHero() && !bot.IsIllusion()) {
        SwingProbe.Tick(bot);
        // Probe games only (Overrides.LaneReadProbe): every frame, so a creep's last prediction is the frame before its death.
        LaneHitsProbe.Tick(bot);
        // Every frame (a draw lasts one), and before the enable check so a switches-off game shows its overlay too.
        pcall(Overlay.Draw, bot);
    }
    if (!Config.IsEnabled()) {
        // Telemetry only: an A/B game with the humaniser off still logs snapshots and mode changes.
        if (Telemetry.IsEnabled() && bot.IsHero() && !bot.IsIllusion()) {
            Telemetry.Tick(bot, undefined, !all);
            if (all) pcall(RegenObs.Tick, bot);
        }
        return;
    }
    if (!bot.IsHero() || bot.IsIllusion()) return;
    if (!all) {
        frameSteps(bot);
        return;
    }
    pcall(steps.feed, bot);
    Chat.EnsureInstalled(bot);
    Telemetry.SubscribeChat(bot.GetTeam());
    Chat.FlushDeferred((tag, line) => HDebug.Log(tag, line));
    Drill.Tick(bot);
    Retreat.Tick(bot);
    // The landing sampler (safe here's `landing`): once per hero per tick, with telemetry off too. See SafeGather.Tick.
    pcall(steps.landing, bot);
    steps.telemetry(bot, telemetryContext);
    // Slice chase-log: our casts (ev=cast), logged a tick after the callback queues them.
    pcall(CastLog.Tick, bot);
    // The observer only reads: an error in it must not skip the Tasks tick below.
    pcall(steps.regen, bot);
    // Sustain: the decision in shadow (ev=cut kind=sustain) for a hero sustain_act.ts does not carry; reads and logs, no order.
    pcall(steps.sustain, bot);
    // The pull's and the stack's shadows are the decider's (a row with `switch`, offers proposal s9). The seeded pull camps'
    // line, once a game, from any hero (ev=pull_camp_seed): reads and logs, no order.
    pcall(steps.pullSeeds, bot);
    // The lane creep offers of the cores (ev=choice kind=creep src=shadow): the offer's answers, one line a creep when it leaves the lists; reads and logs, no order.
    pcall(steps.creepOfferShadow, bot);
    // The primed harass cycle for every bot hero (ev=choice kind=harass src=shadow, slice oha-harass-shadow): reads and logs, no order.
    pcall(steps.harassShadow, bot);
    // The chance to add a spell to a partner's attack on an enemy hero (ev=choice kind=assist src=shadow, slice oha-assist-shadow): reads and logs, no order.
    pcall(steps.assistShadow, bot);
    // The fight join's situations with Ours.FightJoin off (ev=choice kind=join src=shadow): reads and logs, no order.
    pcall(steps.fightJoinShadow, bot);
    // The danger read for every bot hero (ev=danger, shadow): reads and logs, no order.
    pcall(steps.dangerShadow, bot);
    // The leash spot beside a melee hero's place in Valve's laning (ev=leash use=stand): reads and logs, no order.
    pcall(steps.leashStand, bot);
    pcall(steps.probe, bot);
    // Overrides.VisionMap only: the map dump for the sight model (reads and logs).
    pcall(VisionMap.Tick, bot);
    steps.tasks(bot);
    HDebug.SharedStateProbe(bot);
}

const none = (): undefined => undefined;
const no = (): boolean => false;
const zero = (): number => 0;

// Each fallback is what the hook returns with its feature off, so a humaniser error degrades to upstream behaviour.
if (Telemetry.GuardsEnabled()) {
    Telemetry.GuardModule("States", States, { WisdomOwned: no });
    // An error counts the hero as not stacking and ends nothing.
    Telemetry.GuardModule("StackJob", StackJob, { Step: no, End: none, Running: no, NoteIdleHeld: none });
    // A drill error plays the hero as in a normal game (no bench, no statue, not lane-only).
    Telemetry.GuardModule("Drill", Drill, { Tick: none, Held: no, Casts: no, Hold: no, LaneOnly: no, InLane: no, InLaneDenies: no, ForbidsItem: no, ForbidsCast: no, IdleStatue: no, Owns: no, ForcedJob: none, ForcedAt: none, RoleOf: () => "play", Implied: none, RepTimes: none, RepAt: zero, Name: none, Active: none });
    Telemetry.GuardModule("Chooser", Chooser, { RunningJobName: none, Decide: none, FarmThink: no, Abort: none, HoldsRun: no, PullsNeutrals: no, HoldsIdle: no, HoldsCasts: no, Benched: no, Bench: no });
    // An error hands the hero to OHA's retreat desire for that call (undefined) and a Think that issues nothing.
    // Telemetry only: an error drops the purchase's ev=sustain_buy line.
    Telemetry.GuardModule("SustainGather", SustainGather, { Bought: none });
    // An error in sustain's executor gives no order that frame and lets OHA's item loop have the items (HoldsItem false);
    // the lane row and the supply step take no frame.
    Telemetry.GuardModule("SustainAct", SustainAct, { ItemThink: none, Holds: no, HoldsItem: no, HoldsBuy: no, OwnsCourier: no, Walking: no, Step: no, ResetCache: none });
    // An error gives OHA's own retreat desire back for that call.
    Telemetry.GuardModule("RetreatClamp", RetreatClamp, { Apply: (_bot: unknown, d: number) => d });
    // An error lets team roam's help bid stand for that call (OHA's answer).
    Telemetry.GuardModule("HelpGate", HelpGate, { Allow: () => true, ResetCache: none });
    // An error gives OHA's own answer for that call: the teleport not held.
    Telemetry.GuardModule("OhaSanity", OhaSanity, { HoldsCase2: no, ResetCache: none });
    // An error hands the hero to Valve's attack for that call (no join) and a Think that orders nothing.
    Telemetry.GuardModule("FightJoin", FightJoin, { Enabled: no, Desire: none, Joining: no, Think: none, Release: none });
    Telemetry.GuardModule("Retreat", Retreat, { Desire: none, Think: none, Tick: none, Running: no, Owns: no, On: no, Fountain: none, TowerOnUs: none, ResetCache: none });
}
if (Telemetry.GuardsEnabled()) {
    // The creep offer shadow's own error is logged (ev=lua_error where=CreepOffer.Shadow) and the step does nothing that call.
    steps.creepOfferShadow = Telemetry.Guard("CreepOffer.Shadow", steps.creepOfferShadow);
    steps.harassShadow = Telemetry.Guard("HarassOffer.Shadow", steps.harassShadow);
    steps.assistShadow = Telemetry.Guard("AssistOffer.Shadow", steps.assistShadow);
    steps.fightJoinShadow = Telemetry.Guard("FightJoin.Shadow", steps.fightJoinShadow);
}
if (Telemetry.GuardsEnabled()) {
    for (const [k, fn] of pairs(steps as Record<string, (this: void, ...args: any[]) => any>)) (steps as any)[k] = Telemetry.PerfStep(`Tick:${k}`, fn);
}
Telemetry.PerfDeepInstall();
// The decider's rows, in doctrine order. A row's error yields the hero to stock for that call (no offer; not begun; finished).
const rows: [string, Decider.Row][] = [
    ["PullRow", PullJob.ROW],
    ["StackRow", StackJob.ROW],
    ["CreepRow", CreepRow.ROW],
    ["FarmLoopRow", FarmLoop.ROW],
    ["HarassRow", HarassRow.ROW],
    ["HandsOff", HandsOff.ROW],
];
if (Decider.ROWS.indexOf(PullJob.ROW) < 0) {
    for (const [where, row] of rows) {
        if (Telemetry.GuardsEnabled()) {
            row.wants = Telemetry.Guard(`${where}.wants`, row.wants, none);
            row.begin = Telemetry.Guard(`${where}.begin`, row.begin, no);
            row.step = Telemetry.Guard(`${where}.step`, row.step, () => true);
            // A `who` error leaves the row unasked for that call; a `tick` error skips that round's upkeep.
            if (row.who !== undefined) row.who = Telemetry.Guard(`${where}.who`, row.who, no);
            if (row.tick !== undefined) row.tick = Telemetry.Guard(`${where}.tick`, row.tick, none);
        }
        Decider.Add(row);
    }
    // The creep row decides at the creep offer read, on the candidates that read lists, and asks the decider to begin it there.
    // Its error is logged (ev=lua_error where=CreepRow.Consider) and that read begins nothing.
    CreepOffer.SetRow(Telemetry.GuardsEnabled() ? Telemetry.Guard("CreepRow.Consider", CreepRow.Consider) : CreepRow.Consider, CreepRow.On, CreepRow.OfferLead);
}
const guardedTick = Telemetry.GuardsEnabled() ? Telemetry.Guard("Tick", tick) : tick;

export function Tick(bot: Unit): void {
    guardedTick(bot);
}
