/**
 * The stack row (`ROW`, switch Ours.SupportPull, the pull's): the lane's puller stacks its pull camp with the `stack` job verb
 * and ends at the walk-off; the outcome is read while a box is in sight from where the hero goes next (`readOutcome`). One
 * `ev=stack` line per started attempt.
 */
import * as GameRules from "bots/FunLib/humaniser/game_rules";
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit, Vector } from "bots/ts_libs/dota";
// eslint-disable-next-line @typescript-eslint/no-var-requires
import * as Camps from "bots/FunLib/humaniser/camps";
import * as JobVerbs from "bots/FunLib/humaniser/job_verbs";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as Decider from "bots/FunLib/humaniser/decider";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import type { Reads } from "bots/FunLib/humaniser/reads";
import * as SafeGather from "bots/FunLib/humaniser/safe_gather";
import * as Sight from "bots/FunLib/humaniser/sight";
import * as Stacking from "bots/FunLib/humaniser/stacking";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Walk from "bots/FunLib/humaniser/walk";

// All judgement.
export const SETTINGS = {
    /** Second of the minute from which the row looks at its camp (a far camp starts early). */
    LookFrom: 15,
    /** Seconds of slack on the straight-line walk to the stand point. 5 (probe 4: the path ran ~6 s over) was not enough for
     *  omniknight from the Dire safe lane to evil_1: started at x:40-x:46, it never reached the stand (no `arr` in 9 of 10
     *  attempts), swung on the way in from 70-180 inside the camp and stacked 0 of 10 (s4solo3). Witch doctor on good_2
     *  reached its stand ~4 s early. 9 gives the long walks time to arrive and wait. */
    Lead: 9,
    /** A start held back by the gate goes ahead only with this much slack left: starts at 0 s slack reached the stand point at
     *  :54 and missed the window (probe s4p5, 5:5x on good_1 and evil_1). */
    MinSlack: 3,
    /** Seconds before the hit the job steps in towards an unseen camp. */
    ApproachLead: 6,
    /** Distance from the camp origin the job steps in to when it sees nothing from the stand point. */
    ApproachDist: 250,
    /** Seconds without a step before the job counts as stalled. The host skips the step while the bot cannot act; the
     *  engine's default 2 ended 3 good_2 attempts after the hit (`preempted:stalled`, s4solo5; the camp's centaur khan
     *  stuns). */
    StallAfter: 4,
    /** Seconds in another mode before the job counts as preempted. */
    PreemptAfter: 1,
    /** Stand and walk off on the camp's lane side, not away from the lane (user replay review, 30/10/2026: these camps pull
     *  more easily towards the lane). Away from the lane, every evil_1 hit by lich and omniknight came from 80-185 inside the
     *  camp, unseen from the stand point (s4solo4, s4solo4a: 0 of 15). */
    ExitTowardLane: true,
    /** The job ends at the walk-off (user 09/11/2026: the watch that walked back to the camp to read the outcome cost 4-7 s
     *  off lane a stack and fed nothing in play). The outcome is read only while a box happens to be in sight from wherever
     *  the hero went next, until this long after :00; the `ev=stack` line waits for it. Ground truth is the replay
     *  (`tools/hlog/stacktruth.js`, games with `--record`). */
    ReadUntil: 5,
    /** The stack row's start: the hero's HP at least this share of its max (the chooser's MinHpFraction, the stack job's
     *  low-health skip: pullchain1's one missed stack in each arm). */
    RowMinHp: 0.5,
    /** Ours.StackLate: seconds of slack on Walk.Eta to the stand (Lead's place). Walk.Eta ran over by more than 2 s on 1% of
     *  972 banked stack walks (90th percentile +0.4 s); the hit order goes out about a second before the hit. `judgement`. */
    LateLead: 3,
    /** Ours.StackLate: a start held back past this much slack on Walk.Eta is `late` (MinSlack's place). `judgement`. */
    LateSlack: 1,
    /** Ours.StackSight: an exit whose end is within this of a seer is covered (a hero's attack range plus a step, and most lane
     *  spells' cast range; `judgement`). */
    SeerReach: 700,
};

/** The walk-off's exit turns tried with seers about, in degrees from today's exit: 135 and 180 would cross the box. */
const SEER_TURNS = [0, 45, -45, 90, -90];

export interface Attempt {
    /** The attempt id (Telemetry.NextAid), shared by the row's go choice line, the job lines and the `ev=stack` line. */
    aid?: number;
    /** The phase last logged (`PHASES`): the verb's label. */
    phase?: string;
    minute: number;
    campIdx: number;
    type: string;
    startedAt: number;
    before?: number;
    aggro?: number;
    after?: number;
    /** At the end: visible neutrals within `NeutralSearch` of the bot, those inside the box, and the bot's distance to the origin. */
    near?: number;
    inbox?: number;
    dist?: number;
    vis?: number;
    /** Sampled once at the spawn check (:59.5): visible neutrals still in the box, neutrals near the bot outside it
     *  (the pulled camp), the bot inside the box (1/0), the origin visible (1/0), the bot's distance to the exit point. */
    box59?: number;
    pulled59?: number;
    bot59?: number;
    vis59?: number;
    exit59?: number;
    /** The neutral the hit landed on (not logged), the bot's distance to the origin at the hit, the neutral's distance to
     *  the origin 2 s after the hit and at :59.5 ("?" when unseen or dead), and visible neutrals in the bare box at :59.5
     *  (Valve's spawn check has no margin). */
    target?: Unit;
    hitd?: number;
    tgt2?: number;
    tgt59?: number;
    strict59?: number;
    /** Seconds of the minute the verb reached the stand point (`wait`), gave the hit order (`aggro`) and walked off
     *  (`exit`); the bot's HP % at the hit order, the walk-off and :59.5 (user replay, s4solo1: the bots stood and tanked
     *  before walking off). */
    arr?: number;
    hit0?: number;
    /** The neutral the hit order went to and its HP then; the second it first lost HP (the hit landed) and the second a camp
     *  neutral first targeted the bot (the camp turned): s4 A_on_1's two `no-aggro` misses could not tell a hit that never
     *  landed from a camp slow to react. */
    aim?: Unit;
    aimHp?: number;
    dmg?: number;
    react?: number;
    exitAt?: number;
    hpa?: number;
    hpe?: number;
    /** Walk.Eta to the stand at the start (s), both arms. */
    eta?: number;
    /** Ours.StackSight's read at the walk-off: seers, the exit turn taken (or that would be), 1 when every exit was covered,
     *  1 when the read acted (off: a shadow). */
    see?: number;
    xt?: number;
    xcov?: number;
    xon?: number;
    hp59?: number;
    /** Spells the bot cast while the job ran, "name@second" (user replay, s4solo1: witch doctor's cask stunned the camp at
     *  3:5x and 4:5x and the large neutral walked back into the box; nothing in the log showed it). */
    casts?: string[];
    lastCast?: string;
    /** The camp's neutrals at the hit, and each one 2 s after the hit and at :59.5 as name:dist:in|out:a|- (distance to
     *  the origin, inside the bare box, attacking the bot); "name:?" unseen, "name:dead". */
    campUnits?: Unit[];
    /** Every neutral the bot saw from the start of the job until the :00 spawn check, and the most neutrals in the box after
     *  it that are not among them: the spawn. Counting the box alone graded returning neutrals as a stack (s4solo3 11:0x and
     *  12:0x: `after` rose by one with four neutrals inside the bare box at :59.5). */
    seen?: Set<Unit>;
    fresh?: number;
    /** The second of the minute the box was first in sight at or after :00 + StackOutcomeAt; undefined: never read. */
    chk?: number;
    /** Set as the job ends: its result reason, seconds away and whether the hero died, for the line written after the read. */
    why?: string;
    away?: number;
    death?: number;
    n2?: string;
    n59?: string;
    /** Each pulled neutral from the hit to :59.5 (user replay review of shsolo4b, 31/10/2026: the easy camp's priest gave up
     *  the chase early and walked back, and the hard camp blocked itself in its box; the log showed neither). */
    trk?: Map<Unit, NTrack>;
    /** The most lane creeps (either team) within LANE_NEAR of the camp's origin from the hit to the job's end: the
     *  walk-off dragged a wave into the camp, a partial pull (user watching s4solo7ab: evil_1's north-west route pulled the
     *  top lane twice; nothing in the log showed it). */
    lane?: number;
    /** Idle relocations the chooser's idle hook held while the stack ran (`NoteIdleHeld`). */
    idle?: number;
    /** Hero damage landed during the job (`NoteHit`): `hit` on the end line. */
    hit?: boolean;
    /** The mode hosting the job, for the `ev=job` lines. */
    host?: number;
}

/** One pulled neutral while seen: the furthest it got from its origin, whether it targeted the bot, and the first second
 *  after that it stopped (gave up the chase). */
interface NTrack {
    max: number;
    aggro: boolean;
    drop?: number;
}

const exits: Record<number, Vector[]> = {};

/**
 * Walk-off directions set by hand for camps the user described (30/10/2026, watching s4solo5): the safe-lane easy camps run
 * along the lane towards the corner where it turns, not into it. good_1 (Radiant, origin 3978,-5027): east; evil_2 (Dire,
 * -3911,4829): west, the mirror. evil_1 (Dire hard, -4824,3915): north; its derived lane-side stand lay south-west
 * behind trees, ~350 from the origin with the camp never seen (s4solo6a/6c, 13 of 13 `mistake:no-camp`; user 30/10/2026:
 * stand north or north-west). North-west sees the camp (15 of 22 stacked, s4solo7) but drags the top lane's wave into it,
 * a partial pull (user watching s4solo7ab); that route waits for the stack route choice row. evil_13 (Dire shrine pair's
 * easy camp, 8430,1263): south, back towards the offlane and the secret shop; the derived lane-side walk-off ran north-west
 * towards mid, the harder of its two routes (user replay review of dsolo4b, 31/10/2026; both go to the route choice row).
 * Vision probe (visprobe1, 01/11/2026; user: pick a waiting spot that sees the camp instead of walking in): five camps'
 * derived stand points saw none of their neutrals, and the sweep missed them (`mistake:no-camp`, or a late close hit after
 * the approach): good_5 (camp 3, stand north; seen from south-west to south-east), good_9 (camp 6; seen east to north),
 * evil_11 (camp 24; seen north-east to north-west), evil_4 (camp 20, seen north-west to south), evil_5 (camp 22, seen
 * north-east to north-west). Each walks off, so stands, on a side that saw all its neutrals; evil_5 north-east, not north,
 * which runs into evil_4's box. Matched by spawner origin; other camps derive their walk-off. evil_11 moved on 7.42
 * (19/11/2026): its probed north-east entry was for the old spot and is gone, and its side is unprobed at (-4229, 8140).
 */
const EXIT_DIRS: { x: number; y: number; dx: number; dy: number; sx?: number; sy?: number }[] = [
    { x: 3978, y: -5027, dx: 1, dy: 0 },
    { x: -3911, y: 4829, dx: -1, dy: 0 },
    { x: -4824, y: 3915, dx: 0, dy: 1 },
    // evil_13: south-west, not south: its south stand never saw the camp (visprobe1/2: seen west and south-west only) and
    // the hit came from 161-162, 0 of 2 (sweepfar2a/2c); south-west keeps the user's southward route as near as it sees.
    { x: 8430, y: 1263, dx: -0.71, dy: -0.71 },
    { x: -8313, y: -553, dx: 0.71, dy: 0.71 }, // good_13: north-east, on to the west shrine (-7948,768)
    // evil_7: stands north-east, on the side that sees the camp (visprobe1/2: seen east and north-east), and walks off north,
    // to about 7928,990, west of evil_13's box (x0 8192): a north-east walk-off ran into the map edge at x 8480 and the bot
    // stood there, 2 of 4 (fresh9c, replay).
    // From the south-east stand (blind) the pos4 hit from 97-328 and stacked 5 of 12 fresh (fresh4c-6c); from an east stand
    // the south-east walk-off was blocked: the bot stood at 8480,-224 at :59.9 with the neutrals on it at the box edge,
    // 2 of 8 (fresh7c, fresh8c, replay).
    { x: 7928, y: -120, dx: 0, dy: 1, sx: 0.71, sy: 0.71 },
    { x: -1454, y: -3356, dx: 0, dy: -1 }, // good_5: south
    { x: -1983, y: -4815, dx: 1, dy: 0 }, // good_9: east
    { x: 1224, y: 4176, dx: -1, dy: 0 }, // evil_4: west
    { x: 1064, y: 2580, dx: 0.71, dy: 0.71 }, // evil_5: north-east
    // evil_9 walks off south-east towards the secret shop, the easier route (user replay review of dsv2B/C, 02/11/2026); the
    // derived walk-off runs north-west towards mid. It stands on its north-east side (sx, sy).
    { x: 3392, y: -1408, dx: 0.71, dy: -0.71, sx: 0.55, sy: 0.83 },
];

function setDir(sp: Camps.Spawner): { dx: number; dy: number; sx?: number; sy?: number } | undefined {
    for (const e of EXIT_DIRS) {
        if (math.abs(sp.location.x - e.x) <= 200 && math.abs(sp.location.y - e.y) <= 200) return e;
    }
    return undefined;
}

/** The box edge point `StackExit` out from the box centre in direction (dx, dy). */
function edgeToward(sp: Camps.Spawner, dx: number, dy: number): Vector {
    const away = LaneConfig.Settings().Radii.StackExit;
    const c = Camps.BoxCenter(sp);
    const target = Vector(c.x + dx * away, c.y + dy * away, c.z);
    return Camps.BoxEdgePoint(sp, target, away) ?? target;
}

function setExit(sp: Camps.Spawner): Vector[] | undefined {
    const e = setDir(sp);
    return e !== undefined ? [edgeToward(sp, e.dx, e.dy)] : undefined;
}

/** The walk-off after the hit: a hand-set direction (EXIT_DIRS), else the camp data's path, or one derived towards the
 *  lane (ExitTowardLane). */
export function ExitPath(sp: Camps.Spawner, data: Camps.CampJobData): Vector[] {
    const set = setExit(sp);
    if (set !== undefined) return set;
    if (exits[sp.idx] !== undefined) return exits[sp.idx];
    if (SETTINGS.ExitTowardLane) exits[sp.idx] = Camps.DeriveStackExit(sp, sp.team, true);
    else return data.stack!.exitPath;
    return exits[sp.idx];
}

export interface ExitPick {
    path: Vector[];
    /** Seers at the read. */
    seers: number;
    /** Degrees from today's exit (0 with no seers). */
    turn: number;
    /** The best exit still ends within SeerReach of a seer. */
    covered: boolean;
}

/** The walk-off with seers about (Sight.Seers): today's exit, or it turned (SEER_TURNS, walkable from the box edge), whose
 *  end is farthest from the nearest seer. Each turn is scored at the same radius (edgeToward, StackExit past the edge), so
 *  turn 0 is judged by direction, not by today's end; turn 0 still walks today's path. No seers: today's exit. */
export function PickExit(bot: Unit, sp: Camps.Spawner, data: Camps.CampJobData): ExitPick {
    const base = ExitPath(sp, data);
    const ss = Sight.Seers(bot);
    if (ss.length === 0) return { path: base, seers: 0, turn: 0, covered: false };
    const c = Camps.BoxCenter(sp);
    const end0 = base[base.length - 1];
    const len = math.max(1, math.sqrt((end0.x - c.x) ** 2 + (end0.y - c.y) ** 2));
    const ux = (end0.x - c.x) / len;
    const uy = (end0.y - c.y) / len;
    const clear = (p: Vector) => {
        let m = math.huge;
        for (const e of ss) m = math.min(m, GetUnitToLocationDistance(e, p));
        return m;
    };
    let best: { path: Vector[]; turn: number; d: number } | undefined;
    for (const turn of SEER_TURNS) {
        const r = (turn * math.pi) / 180;
        const end = edgeToward(sp, ux * math.cos(r) - uy * math.sin(r), ux * math.sin(r) + uy * math.cos(r));
        if (turn !== 0 && !Camps.Walkable(Camps.BoxEdgePoint(sp, end, 0) ?? c, end)) continue;
        const path = turn === 0 ? base : [end];
        const d = clear(end);
        if (best === undefined || d > best.d) best = { path, turn, d };
    }
    return { path: best!.path, seers: ss.length, turn: best!.turn, covered: best!.d < SETTINGS.SeerReach };
}

/** Single-stack hits this much earlier than Valve's window middle (`Stacking.AggroSec`), by spawner origin. good_15
 *  (window 56-57) missed 2 of 2 in the sweep (sweep5a, sweep5c, 01/11/2026; replay-graded) with its neutrals first 400 out
 *  at :58 or later and its stand point in sight of the camp (visprobe1), then stacked 2 of 2 1 s earlier (sweep6a, sweep6c).
 *  evil_4, evil_5 and good_9 had the same 1 s for misses that the vision probe put down to stand points out of sight
 *  (EXIT_DIRS): back to the window middle. `judgement`, 1 s. */
const SINGLE_EARLIER: { x: number; y: number; s: number }[] = [
    { x: 1922, y: -3975, s: 1 }, // good_15
    // good_13 0.5 s (dsvA, 02/11/2026; replay, runs 88-116): its satyr camps missed 2 of 9, both hit at :55.3-:55.5 and first
    // 400 out at :58 or later (`late`); every good_13 hit by :55.1 stacked, other types up to :55.8.
    { x: -8313, y: -553, s: 0.5 }, // good_13
];

/** A single stack's hit second in the minute: Valve's window middle, less SINGLE_EARLIER at the camps it names. */
export function SingleSec(data: Camps.CampJobData): number {
    const sp = Camps.SpawnerByIdx(data.campIdx);
    let sec = Stacking.AggroSec(data);
    for (const e of SINGLE_EARLIER) if (sp !== undefined && near(sp.location, e.x, e.y)) sec -= e.s;
    return sec;
}

function near(v: Vector, x: number, y: number): boolean {
    return math.abs(v.x - x) <= 200 && math.abs(v.y - y) <= 200;
}

/** Where the bot waits for the hit: StandOffset past the box edge, on the walk-off side unless a hand-set entry names its own. */
export function Stand(sp: Camps.Spawner, data: Camps.CampJobData): Vector {
    const e = setDir(sp);
    const side = e !== undefined && e.sx !== undefined ? edgeToward(sp, e.sx, e.sy!) : ExitPath(sp, data)[0];
    // Ours.StackLate: no StandReach cap, so the stand is StandOffset outside the box (good_1's capped stand sat 15 inside it;
    // the sight model has its camp seen from 600 east, day and night).
    if (Ours.On("StackLate")) return Camps.StandPoint(sp, side, LaneConfig.Settings().Radii.StandOffset, math.huge);
    return Camps.StandPoint(sp, side, LaneConfig.Settings().Radii.StandOffset);
}
/** The stack row's minutes decided (by player, then minute) and why its start is held this minute. */
const rowMinutes: Record<number, Record<number, boolean>> = {};
const rowGate: Record<number, string | undefined> = {};
const running: Record<number, Attempt | undefined> = {};

type Hold = "hard" | "soft";

/**
 * The stack's phases and each one's hold (offers proposal s6 and s9 step 3f, ARCHITECTURE rule 8), read by the row's `soft`
 * each decider round. They are the verb's labels (job_verbs.ts `aggroCamp`, `stack`): `travel` the walk to the stand point,
 * `wait` the stand and, mostly, the step in towards an unseen camp (ApproachLead s before the hit; none with Ours.StackLate; under `travel` only when
 * the hero arrives already inside it), `aggro` the hit to its confirmation, `exit` the walk-off along the exit path and the
 * stay out until :00 + StackExitUntil. A soft `wait` would cover that step in: name it in the merge that softens it. All hard as built
 * (slice oha-stack-phases: the same answers); softening a phase is a behaviour merge (rule 10 then names the commit point).
 * A label not listed holds hard.
 */
export const PHASES: Record<string, Hold> = { travel: "hard", wait: "hard", aggro: "hard", exit: "hard" };

function holdOf(phase: string | undefined): Hold {
    return phase !== undefined && PHASES[phase] === "soft" ? "soft" : "hard";
}

/** Writes the phase line when the stack enters a phase (`ev=job job=stack phase=<name> hold=<hard|soft>`). */
function notePhase(bot: Unit, a: Attempt, l: string): void {
    if (l === a.phase) return;
    a.phase = l;
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", "stack"],
        ["aid", a.aid],
        ["phase", l],
        ["hold", holdOf(l)],
    ]);
}
/** A stack the row's `wants` decided to start this round, for its `begin`. */
const rowPending: Record<number, { slot: RowSlot; known: CampRead.CampKnown; a: Attempt; plan: JobVerbs.StackPlan } | undefined> = {};
export function ResetCache(): void {
    for (const k in running) delete running[k];
    for (const k in settling) delete settling[k];
    for (const k in exits) delete exits[k];
    for (const k in rowMinutes) delete rowMinutes[k];
    for (const k in rowGate) delete rowGate[k];
    for (const k in rowPending) delete rowPending[k];
}

/** Own-side, not ancient, with a Valve stack window: the camps this job may stack. */
export function Candidates(team: number): Camps.CampJobData[] {
    const out: Camps.CampJobData[] = [];
    for (const s of Camps.Spawners()) {
        if (s.team !== team || s.type === "ancient" || Stacking.Window(s.idx)[0] === undefined) continue;
        const data = Camps.ByIdx(s.idx, team);
        if (data !== undefined && data.stack !== undefined) out.push(data);
    }
    return out;
}

/** The verb's camp for `sp`, waiting at `stand`. */
function campFor(bot: Unit, sp: Camps.Spawner, stand: Vector): JobVerbs.Camp {
    const r = LaneConfig.Settings().Radii;
    // Seen nothing from the stand point (trees, high ground, night): step in to ApproachDist from the origin. Not camp_jobs'
    // StandApproach (150): hit from 84-124 the neutral had moved 57-72 two seconds later and stayed in the box; hits from
    // 389-450 drew it 300-600 out (probe s4p4). Lich saw evil_1 from 274 (probe 4). 250, not 300: witch doctor's evil_2
    // stand point is 383 from the origin, so 300 lay inside the arrive radius and the bot never stepped in (probe s4p5).
    const o = sp.location;
    const d = math.max(1, ((stand.x - o.x) ** 2 + (stand.y - o.y) ** 2) ** 0.5);
    const close = math.min(d, SETTINGS.ApproachDist);
    const approach = Vector(o.x + ((stand.x - o.x) * close) / d, o.y + ((stand.y - o.y) * close) / d, o.z);
    return {
        stand: stand as unknown as Lib.Vec,
        box: { min: sp.min as unknown as Lib.Vec, max: sp.max as unknown as Lib.Vec },
        origin: sp.location as unknown as Lib.Vec,
        margin: r.BoxMargin,
        search: r.NeutralSearch,
        confirmed: () => Stacking.NeutralTargets(bot),
        // Ours.StackLate: no step-in (from the stands the camp was in sight by then 97-100%, day and night; the step-in fired
        // in 76 of 1,174 hit orders, the camp empty in about 70% of them).
        approach: Ours.On("StackLate") ? undefined : (approach as unknown as Lib.Vec),
    };
}

export function Plan(bot: Unit, data: Camps.CampJobData, stand: Vector, minute: number, a: Attempt): JobVerbs.StackPlan {
    const sp = Camps.SpawnerByIdx(data.campIdx)!;
    const r = LaneConfig.Settings().Radii;
    const t = LaneConfig.Settings().Timing;
    const start = minute * 60;
    return {
        camp: campFor(bot, sp, stand),
        // 6 s, not camp_jobs' StandApproachLead (3): from the stand the camp was first seen at :55, so the hit landed at
        // :55.8-57.7 with the camp back in its box at :59.5 (probe s4p2, lich on evil_1 and evil_2).
        approachLead: SETTINGS.ApproachLead,
        aggroAt: start + SingleSec(data),
        exitPath: ExitPath(sp, data) as unknown as Lib.Vec[],
        exitUntil: start + 60 + t.StackExitUntil,
        exitPick: () => {
            const on = Ours.On("StackSight");
            // A read error must not end the stack (as the label hook): today's exit, the fields left out.
            const [okRead, pick] = pcall(PickExit, bot, sp, data);
            if (!okRead) return ExitPath(sp, data) as unknown as Lib.Vec[];
            a.see = pick.seers;
            a.xt = pick.turn;
            a.xcov = pick.covered ? 1 : 0;
            a.xon = on ? 1 : 0;
            if (!on) return ExitPath(sp, data) as unknown as Lib.Vec[];
            return pick.covered ? undefined : (pick.path as unknown as Lib.Vec[]);
        },
        arrive: r.JobArrive,
        onTarget: n => {
            const u = n as unknown as Unit;
            if (a.aim === u) return;
            a.aim = u;
            a.aimHp = u.GetHealth();
        },
        onAggro: info => {
            a.target = info.target as unknown as Unit | undefined;
            a.campUnits = campNeutrals(bot, data.campIdx, a.target);
            a.before = Stacking.NeutralsInBox(bot, data.campIdx);
            a.aggro = info.confirmedAt - start;
            a.hitd = math.floor(GetUnitToLocationDistance(bot, sp.location));
        },
    };
}

/** Seconds to walk from the bot to `p`. */
function travel(bot: Unit, p: Vector): number {
    return GetUnitToLocationDistance(bot, p) / math.max(1, bot.GetCurrentMovementSpeed());
}

function* body(bot: Unit, plan: JobVerbs.StackPlan, a: Attempt, ctx: Lib.Ctx): Lib.TaskBody {
    const label = (l: string) => {
        ctx.label(l);
        phase(bot, a, l);
        // Telemetry only: an error here must not end the stack (as the pull's label hook).
        pcall(notePhase, bot, a, l);
    };
    return yield* Tasks.Jobs()!.stack(bot as unknown as Lib.TaskUnit, plan, { label, urgent: ctx.urgent });
}

/** Attempts whose job has ended and whose outcome is still being read (`readOutcome`), by player. */
const settling: Record<number, Attempt | undefined> = {};

/**
 * Every frame from Wants, after the job ended: counts each box while it is in sight from where the hero is, never moving
 * it, and writes the line once every landed camp shows a spawn, the hero dies, or at :00 + ReadUntil.
 */
function readOutcome(bot: Unit): void {
    const pid = bot.GetPlayerID();
    const a = settling[pid];
    if (a === undefined) return;
    const now = DotaTime();
    if (bot.IsAlive()) {
        if (now >= a.minute * 60 + 60 + LaneConfig.Settings().Timing.StackOutcomeAt) {
            if (Stacking.BoxInSight(bot, a.campIdx)) {
                a.chk = a.chk ?? sec(a);
                a.after = math.max(a.after ?? 0, Stacking.NeutralsInBox(bot, a.campIdx));
                a.fresh = math.max(a.fresh ?? 0, freshInBox(bot, a, a.campIdx));
            }
        }
    }
    const read = (a.fresh ?? 0) > 0;
    const until = a.minute * 60 + 60 + SETTINGS.ReadUntil;
    if (!read && bot.IsAlive() && now < until) return;
    settling[pid] = undefined;
    report(bot, a);
}

function sec(a: Attempt): number {
    return math.floor((DotaTime() - a.minute * 60) * 10) / 10;
}

function hpPct(bot: Unit): number {
    return math.floor((100 * bot.GetHealth()) / math.max(1, bot.GetMaxHealth()));
}

/** The verb's phase labels as seconds of the minute, with the HP at the hit order and at the walk-off. */
function phase(bot: Unit, a: Attempt, l: string): void {
    if (l === "wait" && a.arr === undefined) a.arr = sec(a);
    if (l === "aggro") {
        a.hit0 = sec(a);
        a.hpa = hpPct(bot);
    }
    if (l === "exit") {
        a.exitAt = sec(a);
        a.hpe = hpPct(bot);
    }
}

/** Every frame of a running job, from Wants: the host does not step the job while the bot casts. */
function track(bot: Unit, a: Attempt): void {
    const ab = bot.GetCurrentActiveAbility();
    const name = ab !== null && ab !== undefined ? ab.GetName() : undefined;
    if (name !== undefined && name !== a.lastCast) {
        a.casts = a.casts ?? [];
        a.casts.push(`${name}@${sec(a)}`);
    }
    a.lastCast = name;
    if (DotaTime() < a.minute * 60 + 60) {
        a.seen = a.seen ?? new Set<Unit>();
        for (const c of bot.GetNearbyNeutralCreeps(SEEN_SCAN, false) ?? []) {
            if (c !== null && c !== undefined && c.IsAlive()) a.seen.add(c);
        }
    }
    sample59(bot, a);
    if (a.hit0 !== undefined) {
        const n = a.aim;
        if (a.dmg === undefined && n !== undefined && !n.IsNull() && (!n.IsAlive() || n.GetHealth() < (a.aimHp ?? 0))) a.dmg = sec(a);
        if (a.react === undefined && campTargets(bot)) a.react = sec(a);
    }
    if (a.aggro !== undefined) a.lane = math.max(a.lane ?? 0, laneNear(bot, a));
    if (DotaTime() < a.minute * 60 + 59.5) {
        if (a.aggro !== undefined) a.trk = follow(bot, a, a.trk, a.campUnits, a.campIdx);
    }
}

function follow(bot: Unit, a: Attempt, trk: Map<Unit, NTrack> | undefined, units: Unit[] | undefined, campIdx: number): Map<Unit, NTrack> {
    const out = trk ?? new Map<Unit, NTrack>();
    const sp = Camps.SpawnerByIdx(campIdx);
    if (sp === undefined) return out;
    for (const n of units ?? []) {
        if (n.IsNull() || !n.IsAlive() || !n.CanBeSeen()) continue;
        const t = out.get(n) ?? { max: 0, aggro: false };
        t.max = math.max(t.max, math.floor(GetUnitToLocationDistance(n, sp.location)));
        if (n.GetAttackTarget() === bot) t.aggro = true;
        else if (t.aggro && t.drop === undefined) t.drop = sec(a);
        out.set(n, t);
    }
    return out;
}

/** name:max:drop per pulled neutral (`-` never gave up, `n` never targeted the bot, `?` never seen). */
function trkField(units: Unit[] | undefined, trk: Map<Unit, NTrack> | undefined): string {
    const parts: string[] = [];
    for (const n of units ?? []) {
        const name = n.IsNull() ? "gone" : string.gsub(n.GetUnitName(), "npc_dota_neutral_", "")[0];
        const t = trk?.get(n);
        parts.push(t === undefined ? `${name}:?` : `${name}:${t.max}:${!t.aggro ? "n" : t.drop ?? "-"}`);
    }
    return parts.length > 0 ? parts.join(",") : "?";
}

/** Lane creeps this close to a camp's origin are in it: the 7.41 lane-side camps are ~1500+ from their lane. */
const LANE_NEAR = 900;

function laneNear(bot: Unit, a: Attempt): number {
    const sp = Camps.SpawnerByIdx(a.campIdx);
    if (sp === undefined) return 0;
    let n = 0;
    for (const enemy of [false, true]) {
        for (const c of bot.GetNearbyLaneCreeps(SEEN_SCAN, enemy) ?? []) {
            if (c !== null && c !== undefined && c.IsAlive() && GetUnitToLocationDistance(c, sp.location) <= LANE_NEAR) n++;
        }
    }
    return n;
}

/** Neutral scan radius for the seen set (the API's maximum). */
const SEEN_SCAN = 1600;

/** Visible neutrals in camp `campIdx`'s box (with margin) the bot had not seen before the :00 spawn check. */
function freshInBox(bot: Unit, a: Attempt, campIdx: number): number {
    const margin = LaneConfig.Settings().Radii.BoxMargin;
    let n = 0;
    for (const c of bot.GetNearbyNeutralCreeps(LaneConfig.Settings().Radii.StackCountScan, false) ?? []) {
        if (c !== null && c !== undefined && c.IsAlive() && c.CanBeSeen() && Camps.InBox(campIdx, c.GetLocation(), margin) && !(a.seen?.has(c) ?? false)) n++;
    }
    return n;
}

/** A visible neutral of the attempt's camp is attacking the bot. */
function campTargets(bot: Unit): boolean {
    for (const n of bot.GetNearbyNeutralCreeps(LaneConfig.Settings().Radii.NeutralSearch, false) ?? []) {
        if (n !== null && n !== undefined && n.IsAlive() && n.CanBeSeen() && n.GetAttackTarget() === bot) return true;
    }
    return false;
}

/** Visible neutrals in camp `campIdx`'s box (with margin) and the hit one: the units to pull. */
function campNeutrals(bot: Unit, campIdx: number, target: Unit | undefined): Unit[] {
    const out: Unit[] = [];
    const margin = LaneConfig.Settings().Radii.BoxMargin;
    for (const c of bot.GetNearbyNeutralCreeps(LaneConfig.Settings().Radii.StackCountScan, false) ?? []) {
        if (c !== null && c !== undefined && c.IsAlive() && c.CanBeSeen() && (c === target || Camps.InBox(campIdx, c.GetLocation(), margin))) out.push(c);
    }
    if (target !== undefined && !out.includes(target)) out.push(target);
    return out;
}

/** Each camp neutral now: name:dist:in|out:a|-. */
function describe(bot: Unit, units: Unit[] | undefined, campIdx: number): string {
    const sp = Camps.SpawnerByIdx(campIdx);
    const parts: string[] = [];
    for (const n of units ?? []) {
        if (n.IsNull() || !n.IsAlive()) {
            parts.push("dead");
            continue;
        }
        const name = string.gsub(n.GetUnitName(), "npc_dota_neutral_", "")[0];
        if (sp === undefined || !n.CanBeSeen()) {
            parts.push(`${name}:?`);
            continue;
        }
        const d = math.floor(GetUnitToLocationDistance(n, sp.location));
        const inBox = Camps.InBox(campIdx, n.GetLocation(), 0) ? "in" : "out";
        parts.push(`${name}:${d}:${inBox}:${n.GetAttackTarget() === bot ? "a" : "-"}`);
    }
    return parts.join(",");
}

function log(bot: Unit, minute: number, fields: Telemetry.Fields<"stack">): void {
    Telemetry.Event("stack", [["pid", bot.GetPlayerID()], ["min", minute], ...fields]);
}

/** What the bot sees of the camp as the attempt ends, so a `no_target` reads as an empty camp or a wrong box from the log. */
function look(bot: Unit, a: Attempt): void {
    const sp = Camps.SpawnerByIdx(a.campIdx);
    if (sp === undefined || !bot.IsAlive()) return;
    let near = 0;
    for (const c of bot.GetNearbyNeutralCreeps(LaneConfig.Settings().Radii.NeutralSearch, false) ?? []) {
        if (c !== null && c !== undefined && c.IsAlive() && c.CanBeSeen()) near++;
    }
    a.near = near;
    a.inbox = Stacking.NeutralsInBox(bot, a.campIdx);
    a.dist = math.floor(GetUnitToLocationDistance(bot, sp.location));
    a.vis = IsLocationVisible(sp.location) ? 1 : 0;
}

/** One `ev=job` line at each end of a started attempt; `why` on the end line is the `ev=stack` line's. */
function jobLine(bot: Unit, a: Attempt, phase: string, why: string): void {
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", "stack"],
        ["aid", a.aid],
        ["tgt", phase === "start" ? `camp:${a.campIdx}` : undefined],
        ["phase", phase],
        ["why", why],
        ["host", a.host],
        ...(phase === "end" ? ([["hit", a.hit === true ? 1 : 0]] as Telemetry.Fields<"job">) : []),
    ]);
}

function finish(bot: Unit, a: Attempt, result: Lib.Result): void {
    const pid = bot.GetPlayerID();
    running[pid] = undefined;
    a.why = result.success ? "ok" : `${result.reason}${result.message !== undefined ? ":" + result.message : ""}`;
    a.away = math.floor((DotaTime() - a.startedAt) * 10) / 10;
    a.death = result.reason === "dead" || !bot.IsAlive() ? 1 : 0;
    jobLine(bot, a, "end", a.why);
    look(bot, a);
    // A landed hit's outcome is read after the job, from wherever the hero goes (readOutcome); a failed one has none.
    if (a.aggro !== undefined && a.death === 0) {
        settling[pid] = a;
        readOutcome(bot);
    } else {
        report(bot, a);
    }
}

/**
 * A landed hit puts the stack on `Stacking`'s record: read (`stacked`) or assumed (`unseen`: the API lists no neutral in
 * fog, so a stack out of sight is known only from the landed hit). `not_stacked` and `failed` leave an earlier record.
 */
function recordOutcome(campIdx: number, minute: number, res: string): void {
    if (res === "stacked" || res === "unseen") Stacking.NoteStackOutcome(campIdx, minute, true);
}

/** The start gates (`Wants`' `blocked`) an end can name: `cancelled:hit`, `interrupted:threat`, `interrupted:hp`... */
const START_GATES: Record<string, boolean | undefined> = { hit: true, threat: true, hp: true, "low-hp": true, "enemy-near": true };

/**
 * Slice trade-count: whether the end's reason already held at the start. The job starts only when `blocked` says nothing, so an end that
 * names one of its gates (the last `:` part of `why`) came after the start: 0. Any other end (a missed hit, a preemption, a death) is a
 * change in the game no start gate asks: undefined.
 */
function atOpen(why: string | undefined): number | undefined {
    if (why === undefined) return undefined;
    const tail = why.split(":").pop();
    return tail !== undefined && START_GATES[tail] === true ? 0 : undefined;
}

function report(bot: Unit, a: Attempt): void {
    const sp = Camps.SpawnerByIdx(a.campIdx);
    // After a landed hit the box decides the result (`unseen`: never in sight after :00); before it, the attempt failed.
    const landed = a.aggro !== undefined;
    const res = !landed ? "failed" : (a.fresh ?? 0) > 0 ? "stacked" : a.chk === undefined ? "unseen" : "not_stacked";
    // Before the line, so `scount` is what the core camp's price and the camp cap read from now on.
    recordOutcome(a.campIdx, a.minute, res);
    if (sp !== undefined) {
        // The row's stack tells the puller's record what the camp holds now: the set it pulled out, and the spawn read or assumed.
        if (landed) CampRead.NoteStack(sp, a.campUnits ?? [], res === "stacked" ? a.fresh : res === "not_stacked" ? 0 : undefined);
        else CampRead.Hold(sp, 0);
    }
    log(bot, a.minute, [
        ["aid", a.aid],
        ["res", res],
        ["scount", Stacking.StackCount(a.campIdx)],
        ["why", a.why ?? "?"],
        ["ato", atOpen(a.why)],
        ["camp", a.campIdx],
        ["type", a.type],
        ["start", math.floor(a.startedAt * 10) / 10],
        ["aggro", a.aggro !== undefined ? math.floor(a.aggro * 10) / 10 : "?"],
        ["before", a.before ?? "?"],
        ["after", a.after ?? "?"],
        ["fresh", a.fresh ?? "?"],
        ["chk", a.chk ?? "?"],
        ["away", a.away ?? 0],
        ["death", a.death ?? 0],
        ["cx", sp !== undefined ? math.floor(sp.location.x) : "?"],
        ["cy", sp !== undefined ? math.floor(sp.location.y) : "?"],
        ["dist", a.dist ?? "?"],
        ["near", a.near ?? "?"],
        ["inbox", a.inbox ?? "?"],
        ["vis", a.vis ?? "?"],
        ["box59", a.box59 ?? "?"],
        ["pulled59", a.pulled59 ?? "?"],
        ["bot59", a.bot59 ?? "?"],
        ["vis59", a.vis59 ?? "?"],
        ["exit59", a.exit59 ?? "?"],
        ["hitd", a.hitd ?? "?"],
        ["tgt2", a.tgt2 === undefined || a.tgt2 < 0 ? "?" : a.tgt2],
        ["tgt59", a.tgt59 === undefined || a.tgt59 < 0 ? "?" : a.tgt59],
        ["strict59", a.strict59 ?? "?"],
        ["arr", a.arr ?? "?"],
        ["hit0", a.hit0 ?? "?"],
        ["dmg", a.dmg ?? "?"],
        ["react", a.react ?? "?"],
        ["exit", a.exitAt ?? "?"],
        ["hpa", a.hpa ?? "?"],
        ["hpe", a.hpe ?? "?"],
        ["eta", a.eta],
        ["see", a.see],
        ["xt", a.xt],
        ["xcov", a.xcov],
        ["xon", a.xon],
        ["hp59", a.hp59 ?? "?"],
        ["casts", a.casts !== undefined ? a.casts.join(",") : "-"],
        ["n2", a.n2 ?? "?"],
        ["n59", a.n59 ?? "?"],
        ["trk", a.aggro !== undefined ? trkField(a.campUnits, a.trk) : "?"],
        ["lane", a.aggro !== undefined ? a.lane ?? 0 : "?"],
        ["idle", a.idle ?? 0],
        ["win", winField(a.campIdx)],
        ["woff", a.aggro !== undefined ? winOff(a.campIdx, a.aggro) : "?"],
    ]);
}

/** Valve's stack window of the camp as `w0-w1`, or `?`. */
function winField(campIdx: number): string {
    const [w0, w1] = Stacking.Window(campIdx);
    return w0 !== undefined && w1 !== undefined ? `${w0}-${w1}` : "?";
}

/** How far the confirmed hit second fell outside Valve's window: negative early, positive late, 0 inside (user 02/11/2026:
 *  the Dire triangle's ancient hit planned before its window was never flagged). */
function winOff(campIdx: number, at: number): number | string {
    const [w0, w1] = Stacking.Window(campIdx);
    if (w0 === undefined || w1 === undefined) return "?";
    const off = at < w0 ? at - w0 : at > w1 ? at - w1 : 0;
    return math.floor(off * 10 + 0.5) / 10;
}

/** At :59.5 of the attempt's minute: the state Valve's spawn check sees, so a `not_stacked` names its cause in the log. */
/** The hit neutral's distance to the camp origin, or undefined when it is gone or unseen. */
function targetDist(a: Attempt): number | undefined {
    const t = a.target;
    const sp = Camps.SpawnerByIdx(a.campIdx);
    if (t === undefined || sp === undefined || t.IsNull() || !t.IsAlive() || !t.CanBeSeen()) return undefined;
    return math.floor(GetUnitToLocationDistance(t, sp.location));
}

function sample59(bot: Unit, a: Attempt): void {
    if (a.tgt2 === undefined && a.aggro !== undefined && DotaTime() >= a.minute * 60 + a.aggro + 2) {
        a.tgt2 = targetDist(a) ?? -1;
        a.n2 = describe(bot, a.campUnits, a.campIdx);
    }
    if (a.box59 !== undefined || a.aggro === undefined || DotaTime() < a.minute * 60 + 59.5) return;
    const sp = Camps.SpawnerByIdx(a.campIdx);
    const data = Camps.ByIdx(a.campIdx);
    if (sp === undefined) return;
    const margin = LaneConfig.Settings().Radii.BoxMargin;
    let pulled = 0;
    for (const c of bot.GetNearbyNeutralCreeps(LaneConfig.Settings().Radii.NeutralSearch, false) ?? []) {
        if (c !== null && c !== undefined && c.IsAlive() && c.CanBeSeen() && !Camps.InBox(a.campIdx, c.GetLocation(), margin)) pulled++;
    }
    a.box59 = Stacking.NeutralsInBox(bot, a.campIdx);
    a.tgt59 = targetDist(a) ?? -1;
    let strict = 0;
    for (const c of bot.GetNearbyNeutralCreeps(LaneConfig.Settings().Radii.StackCountScan, false) ?? []) {
        if (c !== null && c !== undefined && c.IsAlive() && c.CanBeSeen() && Camps.InBox(a.campIdx, c.GetLocation(), 0)) strict++;
    }
    a.strict59 = strict;
    a.n59 = describe(bot, a.campUnits, a.campIdx);
    a.hp59 = hpPct(bot);
    a.pulled59 = pulled;
    a.bot59 = Camps.InBox(a.campIdx, bot.GetLocation(), 0) ? 1 : 0;
    a.vis59 = IsLocationVisible(sp.location) ? 1 : 0;
    const path = data !== undefined && data.stack !== undefined ? ExitPath(sp, data) : undefined;
    a.exit59 = path !== undefined && path.length > 0 ? math.floor(GetUnitToLocationDistance(bot, path[path.length - 1])) : undefined;
}

/** The row's stack runs for this hero. */
export function Running(bot: Unit): boolean {
    return running[bot.GetPlayerID()] !== undefined;
}

/** Steps the row's running stack in farm's Think when the decider does not (`Chooser.FarmThink`); false when none runs. */
export function Step(bot: Unit): boolean {
    return running[bot.GetPlayerID()] !== undefined && Tasks.Step(bot, ROW_HOST);
}

/** Ends a running job; its line reports `cancelled:<why>`. */
export function End(bot: Unit, why: string): void {
    if (running[bot.GetPlayerID()] !== undefined) Tasks.Cancel(bot, "cancelled", why);
}

/** Counts an idle relocation the chooser's idle hook held while the stack ran (`idle` on the line). */
export function NoteIdleHeld(bot: Unit): void {
    const a = running[bot.GetPlayerID()];
    if (a !== undefined) a.idle = (a.idle ?? 0) + 1;
}

/**
 * The stack row (families proposal s5, lanecamp's stack-then-pull group; switch Ours.SupportPull, the pull's: one group, one switch):
 * the lane's puller stacks its pull camp whenever its record of the camp (CampRead Known) is under the pull's bar, so the
 * pull, which starts only into a strong camp, takes the wave. One `ev=choice kind=stack` line per minute from the first spawn's, at the leave time (want: the camp holds neutrals, under the bar).
 */
function rowOn(bot: Unit, camp: Camp): boolean {
    return Ours.On("SupportPull") && camp.IsPuller(bot) && !Drill.Held(bot);
}

const ROW_HOST = BotMode.Farm;

type Camp = Reads["camp"];

interface RowSlot {
    minute: number;
    data: Camps.CampJobData;
    sp: Camps.Spawner;
    stand: Vector;
    aggroAt: number;
    walk: number;
}

/** This minute's stack of the lane's pull camp, once the leave time is reached; undefined before it or once decided. */
function rowSlot(bot: Unit, now: number, camp: Camp): RowSlot | undefined {
    const minute = math.floor(now / GameRules.NEUTRAL_EVERY);
    // Before the first spawn's minute the camp holds nothing to stack (pullstackrow1: pregame lines at minutes -2 and -1).
    if (minute * GameRules.NEUTRAL_EVERY < GameRules.NEUTRAL_FIRST) return undefined;
    if (rowMinutes[bot.GetPlayerID()]?.[minute] === true || now < minute * GameRules.NEUTRAL_EVERY + SETTINGS.LookFrom) return undefined;
    const sp = camp.SpawnerFor(bot);
    const data = sp !== undefined ? Candidates(bot.GetTeam()).find((d) => d.campIdx === sp.idx) : undefined;
    if (sp === undefined || data === undefined) return undefined;
    const stand = Stand(sp, data);
    const aggroAt = minute * 60 + SingleSec(data);
    const late = Ours.On("StackLate");
    const walk = late ? Walk.Eta(bot, stand) : travel(bot, stand);
    if (now < aggroAt - walk - (late ? SETTINGS.LateLead : SETTINGS.Lead)) return undefined;
    return { minute, data, sp, stand, aggroAt, walk };
}

function rowLine(bot: Unit, slot: RowSlot, go: boolean, want: boolean, why: string | undefined, known: CampRead.CampKnown, src = "own", aid?: number): void {
    (rowMinutes[bot.GetPlayerID()] ??= {})[slot.minute] = true;
    rowGate[bot.GetPlayerID()] = undefined;
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "stack"],
        ["aid", aid],
        ["go", go ? 1 : 0],
        ["want", want ? 1 : 0],
        ["why", why],
        ["src", src],
        ["lane", bot.GetAssignedLane()],
        ["slot", math.floor(slot.aggroAt * 10) / 10],
        ["rn", known.n],
        ["rsrc", known.src],
        ["rage", known.age],
        ["rh", known.held],
    ]);
}

/** Why the row may not start now: the shared danger read, a hero Valve's attack or a retreat holds, low HP, a cast, channel or queued action. */
function rowBlock(bot: Unit): string | undefined {
    if (SafeGather.At(bot, bot.GetLocation(), { who: "stack_start" }).level === "deadly") return "enemy-near";
    // Ours.BusyFirst: the decider refuses a start in retreat or over the hero's own action; off, the row's own check as before (deleted
    // with the flag once judged). Attack stays the row's while Ours.FightFirst, which refuses it in the decider, is off.
    const own = !Ours.On("BusyFirst");
    const mode = bot.GetActiveMode();
    if ((own || !Ours.On("FightFirst")) && mode === BotMode.Attack) return "busy";
    if (own && mode === BotMode.Retreat) return "busy";
    if (bot.GetHealth() < bot.GetMaxHealth() * SETTINGS.RowMinHp) return "low-hp";
    if (own && Decider.Acting(bot)) return "acting";
    return undefined;
}

/** A stack is wanted while the camp holds neutrals to pull out and fewer than the pull's bar; an empty camp fills at the mark. */
function rowWants(k: CampRead.CampKnown, camp: Camp): boolean {
    return k.n > 0 && k.n < camp.SETTINGS.StrongAt;
}

/** Plan s5's denominator where the row is off: the same minute's read at the same leave time, `go=0 why=off src=shadow`. */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() || !CampRead.IsPuller(bot) || rowOn(bot, CampRead) || Drill.Held(bot)) return;
    if (!LaneConfig.InLaningPhase() || !bot.IsAlive()) return;
    const slot = rowSlot(bot, DotaTime(), CampRead);
    if (slot === undefined) return;
    const known = CampRead.Known(slot.sp);
    rowLine(bot, slot, false, rowWants(known, CampRead), "off", known, "shadow");
}

/** The row's `wants`: an offer while a stack runs for the hero, or when this minute's stack should start now. */
function rowOffer(bot: Unit, reads: Reads): Decider.Offer | undefined {
    const pid = bot.GetPlayerID();
    rowPending[pid] = undefined;
    // Last round's offer refused by the decider (`fight`, Ours.FightFirst; `retreat`, `acting`, Ours.BusyFirst): the minute's reason
    // until another holds it back, so a minute that runs out ends `late` with that why.
    const refused = Decider.Refusal(bot, "stack");
    if (refused !== undefined) rowGate[pid] = refused;
    const camp = reads.camp;
    if (!rowOn(bot, camp)) return undefined;
    readOutcome(bot);
    Tasks.Tick(bot);
    const cur = running[pid];
    if (cur !== undefined) {
        if (bot.WasRecentlyDamagedByAnyHero(3)) cur.hit = true;
        track(bot, cur);
        return { tgt: `camp:${cur.campIdx}` };
    }
    if (Tasks.Jobs() === undefined || !LaneConfig.InLaningPhase() || !bot.IsAlive()) return undefined;
    const now = DotaTime();
    const slot = rowSlot(bot, now, camp);
    if (slot === undefined) return undefined;
    const known = camp.Known(slot.sp);
    if (!rowWants(known, camp)) {
        rowLine(bot, slot, false, false, known.n > 0 ? "strong" : "empty", known);
        return undefined;
    }
    const why = rowBlock(bot);
    const by = slot.aggroAt - slot.walk - (Ours.On("StackLate") ? SETTINGS.LateSlack : SETTINGS.MinSlack);
    if (now > by) {
        rowLine(bot, slot, false, true, rowGate[pid] ?? why ?? "late", known);
        return undefined;
    }
    if (why !== undefined) {
        rowGate[pid] = why;
        return undefined;
    }
    if (settling[pid] !== undefined) {
        report(bot, settling[pid]!);
        settling[pid] = undefined;
    }
    const a: Attempt = { minute: slot.minute, campIdx: slot.data.campIdx, type: slot.data.type, startedAt: now, host: ROW_HOST, eta: math.floor(Walk.Eta(bot, slot.stand) * 10) / 10 };
    const plan = Plan(bot, slot.data, slot.stand, slot.minute, a);
    rowPending[pid] = { slot, known, a, plan };
    // Held from the go to the aggro, then the walk back (about the walk out): the seconds the danger at the stand is asked for.
    return { tgt: `camp:${slot.data.campIdx}`, by, at: slot.stand, secs: slot.aggroAt - now + slot.walk };
}

/** The row's `begin`: starts the stack `rowOffer` decided this round. */
function rowBegin(bot: Unit): boolean {
    const pid = bot.GetPlayerID();
    const pd = rowPending[pid];
    rowPending[pid] = undefined;
    if (pd === undefined) return false;
    const { slot, known, a, plan } = pd;
    const ok = Tasks.Start(bot, { name: "stack", host: ROW_HOST, preemptAfter: SETTINGS.PreemptAfter, stallAfter: SETTINGS.StallAfter, onEnd: (result) => finish(bot, a, result) }, (ctx: Lib.Ctx) =>
        body(bot, plan, a, ctx)
    );
    if (!ok) {
        rowLine(bot, slot, false, true, "refused", known);
        return false;
    }
    // Until the outcome read ends: the pulled set stands outside the box, so no look may count the camp.
    CampRead.Hold(slot.sp, (slot.minute + 1) * 60 + SETTINGS.ReadUntil + 1);
    a.aid = Telemetry.NextAid(pid);
    rowLine(bot, slot, true, true, undefined, known, "own", a.aid);
    running[pid] = a;
    jobLine(bot, a, "start", "trigger");
    return true;
}

function rowStep(bot: Unit): boolean {
    Tasks.Step(bot, ROW_HOST);
    return running[bot.GetPlayerID()] === undefined;
}

/** The hold of the phase the row's running stack is in (`PHASES`), asked each decider round; hard with none running. */
function rowSoft(bot: Unit): boolean {
    const a = running[bot.GetPlayerID()];
    return a !== undefined && holdOf(a.phase) === "soft";
}

/** The decider's row (registered in index.ts after the pull's). */
export const ROW: Decider.Row = { name: "stack", wants: rowOffer, begin: rowBegin, step: rowStep, soft: rowSoft };
