/**
 * The tower hit (slice oha-tower-hit, definition in its first commit): from 10:00 a hero near an attackable enemy tower that has one of our lane
 * creeps inside its range walks to it, clears their lane creeps (and summons) at it, and hits it; while the tower targets the hero it steps out of
 * the tower's range until the tower turns. A decider row for every hero (`ROW`, switch `Ours.TowerHit`), the same for every position. The facts
 * are the tower read's (`Reads.tower`, tower_read.ts); the verb is `JobVerbs.towerHit`.
 *
 * One slot is a run of our creeps at a tower (`since`): one `ev=choice kind=tower_hit` line per hero and run, written when the task starts, or as a
 * shadow with the switch off. The hold is soft in both phases (Valve's attack, item, evasive and defend-ally modes and stock's retreat can take the
 * hero; the task rides a cut of up to `RideCut` s). Danger is the decider's (`guard`, `watch`).
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as Config from "bots/FunLib/humaniser/config";
import * as Decider from "bots/FunLib/humaniser/decider";
import * as HDebug from "bots/FunLib/humaniser/debug";
import type * as JobVerbs from "bots/FunLib/humaniser/job_verbs";
import { READS } from "bots/FunLib/humaniser/reads";
import type { Reads } from "bots/FunLib/humaniser/reads";
import type { TowerAt } from "bots/FunLib/humaniser/tower_read";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

const NAME = "tower_hit";

export const SETTINGS = {
    /** judgement: the game second from which the row is asked (the farm loop's start). Read on `Config.Now()`, so a rig can fake it with ClockOffset. */
    From: 600,
    /** judgement: the nearest tower within this of the hero is offered. */
    Reach: 2000,
    /** judgement: seconds the decider asks the danger at the tower for (the offer's `secs`). */
    Secs: 20,
    /** judgement: seconds between the decider's danger re-asks while the task runs. */
    Watch: 1,
    /** judgement: seconds with none of our creeps in the tower's range before the task ends `wave`: one creep dying before the next arrives does not end it. */
    WaveGone: 2,
    /** judgement: the backstop (a logged end): seconds held before the task ends `late`. */
    Late: 60,
    /** judgement: past the tower's attack range the hero stands while the tower targets it. */
    BackOff: 250,
    /** judgement: their creeps (and summons) within this of the tower are attacked before it. */
    FoeNear: 900,
    /** judgement: ... and within the hero's attack range plus this of the hero. */
    FoeReach: 300,
    /** judgement: a mode cut shorter than this leaves the task running; a longer one ends it `cut`. */
    RideCut: 5,
};

export type Hold = "hard" | "soft";

/** The task's phases and the hold of each (ARCHITECTURE rule 8): the walk and the hit, both soft. */
export const PHASES: Record<string, Hold> = { go: "soft", hit: "soft" };

function holdOf(phase: string | undefined): Hold {
    return (phase !== undefined ? PHASES[phase] : undefined) ?? "hard";
}

interface Plan {
    team: number;
    id: number;
}

interface Running {
    aid?: number;
    tgt: string;
    plan: Plan;
    phase?: string;
    label?: string;
}

const running: Record<number, Running | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(running)) running[k as number] = undefined;
}

/** The mode the decider hosts its rows in: the engine steps the task under it. */
const HOST = BotMode.Farm;

function dist2(a: { x: number; y: number }, b: { x: number; y: number }): number {
    return math.sqrt((a.x - b.x) ** 2 + (a.y - b.y) ** 2);
}

function tgtOf(team: number, id: number): string {
    return `tower:${team}:${id}`;
}

function tatOf(t: TowerAt): string {
    if (t.on === undefined) return "none";
    return t.on.IsHero() ? "hero" : "creep";
}

/** The slot's line: every input of the gate, so banked logs replay it. */
function lineOf(bot: Unit, t: TowerAt, d: number): Decider.Line {
    const since = t.since ?? DotaTime();
    return {
        kind: NAME,
        key: `${t.id}:${math.floor(since)}`,
        slot: since,
        want: true,
        fields: [
            ["twid", t.id],
            ["twtier", t.tier],
            ["twd", math.floor(d + 0.5)],
            ["twnc", t.creeps],
            ["twat", tatOf(t)],
            ["twmode", HDebug.ModeName(bot.GetActiveMode())],
        ],
    };
}

/**
 * The row's `wants`, with no side effects: the target while the task runs; else, from 10:00, the nearest tower within `Reach` that is open and has
 * our creeps in its range, as a start (a shadow: its line alone). Outside that situation, nothing, and no line.
 */
function rowWants(bot: Unit, reads: Reads, shadow?: boolean): Decider.Offer | undefined {
    const cur = running[bot.GetPlayerID()];
    if (cur !== undefined) return { tgt: cur.tgt };
    if (!bot.IsAlive() || Config.Now() < SETTINGS.From) return undefined;
    const me = bot.GetLocation();
    let best: TowerAt | undefined;
    let bestD = math.huge;
    for (const t of reads.tower.Of(bot.GetTeam())) {
        if (!t.open || t.creeps <= 0 || t.since === undefined) continue;
        const d = dist2(me, t.at);
        if (d <= SETTINGS.Reach && d < bestD) {
            best = t;
            bestD = d;
        }
    }
    if (best === undefined) return undefined;
    const line = lineOf(bot, best, bestD);
    if (shadow === true) return { line };
    if (Tasks.Jobs() === undefined) return undefined;
    const plan: Plan = { team: bot.GetTeam(), id: best.id };
    return { tgt: tgtOf(plan.team, plan.id), at: best.at, secs: SETTINGS.Secs, guard: true, watch: SETTINGS.Watch, line, data: plan };
}

function jobLine(bot: Unit, r: Running, phase: string, why: string, cut?: string): void {
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", NAME],
        ["aid", r.aid],
        ["phase", phase],
        ["tgt", phase === "start" ? r.tgt : undefined],
        ["why", why],
        ["host", HOST],
        ["cut", cut],
        ["hp", cut === "retreat" ? math.floor((bot.GetHealth() / math.max(1, bot.GetMaxHealth())) * 100 + 0.5) / 100 : undefined],
    ]);
}

/** Writes the phase line when the task enters a phase (`ev=job job=tower_hit phase=<name> hold=soft`). */
function notePhase(bot: Unit, r: Running): void {
    if (r.label === undefined || r.label === r.phase) return;
    r.phase = r.label;
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", NAME],
        ["aid", r.aid],
        ["phase", r.label],
        ["hold", holdOf(r.label)],
    ]);
}

/** What took the hero from a task the engine ended because the host mode lost it: `retreat` (the decider let go, or the retreat mode holds it), else the mode that does. */
function cutBy(bot: Unit, e: Lib.Result): string | undefined {
    if (e.success || e.reason !== "preempted") return undefined;
    if (Decider.LetGo(bot) || bot.GetActiveMode() === BotMode.Retreat) return "retreat";
    return HDebug.ModeName(bot.GetActiveMode());
}

/** The task's end from a closed set: `fallen`, `shielded`, `wave`, `dead`, `late`, `cut`, `danger:<why>`; anything else as the engine names it. */
export function EndOf(e: Lib.Result): string {
    if (e.success) return e.message ?? "ok";
    if (e.reason === "timeout") return "late";
    if (e.reason === "dead") return "dead";
    if (e.reason === "preempted") return "cut";
    if (e.reason === "cancelled" && e.message !== undefined && string.sub(e.message, 1, 7) === "danger:") return e.message;
    return `${e.reason}${e.message !== undefined ? ":" + e.message : ""}`;
}

function finish(bot: Unit, r: Running, e: Lib.Result): void {
    running[bot.GetPlayerID()] = undefined;
    jobLine(bot, r, "end", EndOf(e), cutBy(bot, e));
}

/** Their creeps and summons (not neutrals) the hero attacks before the tower: within `FoeNear` of it and within the hero's attack range plus `FoeReach`. */
function foesOf(bot: Unit, tw: JobVerbs.TowerView): Lib.TaskCreep[] {
    const out: Lib.TaskCreep[] = [];
    const enemy = bot.GetTeam() === 2 ? 3 : 2;
    for (const c of bot.GetNearbyCreeps(bot.GetAttackRange() + SETTINGS.FoeReach, true) ?? []) {
        if (c.IsNull() || !c.IsAlive() || c.GetTeam() !== enemy) continue;
        // A unit GetNearbyCreeps returned can have no location (smoke2: a tower hit threw here, its unit not logged).
        const l = c.GetLocation();
        if (l === undefined || dist2(l, tw.at) > SETTINGS.FoeNear) continue;
        out.push(c as unknown as Lib.TaskCreep);
    }
    return out;
}

function viewOf(t: TowerAt | undefined): JobVerbs.TowerView | undefined {
    if (t === undefined) return undefined;
    return { unit: t.unit as unknown as Lib.TaskCreep, at: t.at as unknown as Lib.Vec, range: t.range, open: t.open, creeps: t.creeps, on: t.on };
}

/** The row's `begin`: starts the task its offer carries; the decider writes the slot's line, with the attempt id set here. */
function rowBegin(bot: Unit, offer: Decider.Offer): boolean {
    const pid = bot.GetPlayerID();
    const plan = offer.data as Plan | undefined;
    const jobs = Tasks.Jobs();
    if (plan === undefined || jobs === undefined) return false;
    const r: Running = { tgt: tgtOf(plan.team, plan.id), plan };
    const deadline = DotaTime() + SETTINGS.Late;
    const ok = Tasks.Start(
        bot,
        { name: NAME, host: HOST, preemptAfter: SETTINGS.RideCut, stallAfter: SETTINGS.RideCut + 2, onEnd: (e) => finish(bot, r, e) },
        (ctx: Lib.Ctx) =>
            jobs.towerHit(
                bot as unknown as Lib.TaskUnit,
                {
                    read: () => viewOf(READS.tower.ById(plan.team, plan.id)),
                    foes: (tw) => foesOf(bot, tw),
                    deadline,
                    waveGone: SETTINGS.WaveGone,
                    backOff: SETTINGS.BackOff,
                },
                {
                    label: (l) => {
                        ctx.label(l);
                        r.label = l;
                        // A telemetry error here must not end the task.
                        pcall(notePhase, bot, r);
                    },
                    urgent: ctx.urgent,
                }
            )
    );
    if (!ok) return false;
    r.aid = Telemetry.NextAid(pid);
    offer.aid = r.aid;
    running[pid] = r;
    jobLine(bot, r, "start", "trigger");
    return true;
}

/** The runner's tick (a preempted or stalled task ends here), only with the switch on. */
function rowTick(bot: Unit, _reads: Reads, on: boolean): void {
    if (on) Tasks.Tick(bot);
}

/** The row's verb: one frame of the task; true once it has ended. */
function rowStep(bot: Unit): boolean {
    Tasks.Step(bot, HOST);
    return running[bot.GetPlayerID()] === undefined;
}

/** The hold of the phase the running task is in (`PHASES`), asked each decider round; hard with none running. */
function rowSoft(bot: Unit): boolean {
    const r = running[bot.GetPlayerID()];
    return r !== undefined && holdOf(r.phase ?? "go") === "soft";
}

/** The decider's row (registered in index.ts after the creep row, above the harass row). */
export const ROW: Decider.Row = { name: NAME, switch: "TowerHit", tick: rowTick, wants: rowWants, begin: rowBegin, step: rowStep, soft: rowSoft };

/** A task runs for this hero. */
export function Running(bot: Unit): boolean {
    return running[bot.GetPlayerID()] !== undefined;
}
