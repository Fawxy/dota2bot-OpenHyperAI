/**
 * The whole-wave pull (doctrine D17, switch Ours.SupportPull), a row of the decider (plan s3): a pos4/pos5 takes our wave
 * into its lane's first pull camp when the pull's own forecast of the lane wants it, then the decider yields it back to
 * stock. This module reads the lane once per pull slot (`ev=choice kind=pull`), plans the pull from the camp data (`camps`,
 * `pull_timing`), walks it with the job verb `pull` and logs one `ev=pull_job` line per started pull. With the switch off
 * the same read is logged as a shadow and nothing else runs.
 */
import * as GameRules from "bots/FunLib/humaniser/game_rules";
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, DamageType, Lane, Team, Tower, Unit, UnitType, Vector } from "bots/ts_libs/dota";
import * as Decider from "bots/FunLib/humaniser/decider";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as Camps from "bots/FunLib/humaniser/camps";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import type { CampState } from "bots/FunLib/humaniser/camp_read";
import type { Reads } from "bots/FunLib/humaniser/reads";
import * as JobVerbs from "bots/FunLib/humaniser/job_verbs";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as LanePush from "bots/FunLib/humaniser/lane_push";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as PullTiming from "bots/FunLib/humaniser/pull_timing";
import * as Drill from "bots/FunLib/humaniser/drill";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as SafeGather from "bots/FunLib/humaniser/safe_gather";

/** Telemetry only (`hit` on the pull's lines): a hero damaged the puller within this many seconds. */
const HERO_HIT_WITHIN = 3;

type Camp = Reads["camp"];

// All `judgement` (slice file, Decisions), except where a source is named.
export const SETTINGS = {
    /** A camp read `one` or `empty` on the walk ends the pull only once it has held this long (`judgement`): a camp coming into
     *  sight shows its neutrals over a few frames, since the API returns no fogged ones (drill pull ldr6: 5 of 9 pulls
     *  cancelled `one` on the first sight of a freshly spawned full camp). A four-corner visibility rule was tried first
     *  and never read true (ldr11, ldr12: every pull walked into an empty camp). */
    CampLowHold: 1.5,
    /** ... and only once the puller is within this of its stand point, so its own vision covers the camp (`judgement`; ldr14:
     *  3 of 9 pulls on a fresh camp still cancelled `one` after the hold, 3-6 s into the walk). Both values leave about 2 s
     *  before the slot (ldr17: the empty-camp cancels fell 2.0 s before to 0.8 s after it); the hold never runs past the hit. */
    CampReadNear: 500,
    /** Leave this long before the walk alone would arrive, so the bot stands at the camp before the hit. */
    Early: 2,
    /** Walking paths run longer than the straight line (rune_job's PathFactor). */
    PathFactor: 1.2,
    /** A pull is wanted when, with the pulled wave gone, the clash ArriveAfter s after the slot (the current wave's fight
     *  resolved) is forecast more than WantPast beyond the lane's target point (LanePush TargetOf), and their creeps in lane
     *  have at most PowerRatio times our HP (slice support-lane, Decision 06/11/2026; ArriveAfter and PowerRatio
     *  `judgement`, scored offline on the banked slots before the change: the slice file). A lane coming in (IN) is no
     *  refusal: the pull keeps our next wave from dying under their tower. */
    WantPast: 150,
    ArriveAfter: 12,
    PowerRatio: 1.2,
    /** Our creeps within MeetWatch of the meet point or of the camp origin are watched; a creep attacking a neutral is
     *  diverted. Wave size: our creeps within WaveSize of either when the first one is seen diverted (camp_jobs' sample,
     *  LaneConfig Radii). */
    WatchEvery: 0.25,
    /** After a job that ended ok, keep sampling the wave this long past the later of the job end and the wave's due time:
     *  the job ends 3 s after the wave is due, while its later creeps are still reaching the neutrals (sp2: pulls logged at
     *  div 0.25 moved the lane back the most, `eq` -1.65 in 30 s, about 0.8 of the T1-T1 stretch). */
    TrailSec: 10,
    /** The start check (`why=camp-dmg`, also run on the walk): the camp's damage on the puller for HitSeconds must leave it
     *  StartReserve of its max HP. The window is a constant, not a share of the lead (user 06/11/2026: "when we're pulling
     *  the damage checks need to loosen. it's our creeps tanking that damage, not us, and we don't take much damage
     *  pulling"): on the banked `ok` pulls with no hero hit the puller lost 12% of its max HP on average whatever the camp
     *  (518 off-lane pulls of the hard camp with no hero hit, 2,142 safe-lane pulls of the small camp; p90 30%, 0 died; the
     *  numbers and query are in the slice file), about
     *  1.1 s of the hard camp's damage and 2.4 s of the small camp's; the old share of the lead (0.5 of 6.9 s) priced the
     *  hard camp at 38% of max HP and held 227 wanted off-lane slots at 63% HP. The camp's damage is what the API estimates
     *  for the neutrals it returns in the box, so a stacked camp still counts its stack (pw3_C_on_3 t=262.5: 8 neutrals,
     *  the one death; the off-lane walk met the hard camp stacked 5-12 deep on 250 of its 312 `cancelled:camp-dmg`); with
     *  none returned, one spawn at DefaultDps (`large` 80 is the API's own 53-89 for the seen hard camp). StartReserve is
     *  the bail reserve: a start that would leave less plans to bail. All `judgement`. */
    HitSeconds: 1.5,
    StartReserve: 0.25,
    DefaultDps: { small: 40, medium: 60, large: 80, ancient: 150 } as Record<Camps.CampType, number>,
    /** After the hit (lead and watch), the puller steps back towards our tower when neutrals hit it and its HP after
     *  BailGrace seconds of their damage is under BailReserve of its max; it keeps stepping back while they still hit it, at
     *  most BailFor seconds, then the job ends `interrupted:bail`. The horizon is short on purpose: a puller walking the lead
     *  takes a small part of the camp's damage, so projecting it to the wave's arrival bailed at full HP (pc1: 12 bails,
     *  all about 1 s after the hit, at 58-100% HP). `judgement`. */
    BailReserve: 0.25,
    BailGrace: 2,
    BailFor: 6,
    /** Neutrals within this of the puller are the ones that can be hitting it. */
    BailScan: 1200,
    /** With no tower of ours on the lane, step this far straight away from the neutrals. */
    BailStep: 700,
    /** The shed (user 06/11/2026: "get the neutrals onto your allied creeps and not tank asap after pull succeeds"): in the
     *  watch, once a lane creep of ours near the watch attacks a neutral while a neutral still attacks the puller, the
     *  puller walks to ShedMargin past the attacking neutrals' longest attack range from their centre, away from them and
     *  towards our tower's side, so their aggro passes to the creeps. It walks at most ShedFor seconds and then stays where
     *  the shed left it for the rest of the watch (no walk back into the neutrals). Not a bail: the job still ends `ok`.
     *  Bug-hunt 05/11/2026 mark 13 (WD pid 7, camp 26): held the watch point 322-330 s at 67% -> 44% HP while 1-4 creeps
     *  were on the neutrals from 324 and the neutrals stayed on it until 327. `judgement`. */
    ShedMargin: 300,
    ShedFor: 5,
    /** The pull ends (slice oha-pull-shed-end, user 01/12/2026: the watch's stand after the shed holds the hero for nothing) once,
     *  for FreeFor s, our lane creeps near the meet or the camp fight a neutral and no neutral within BailScan of the puller targets
     *  it, or reads no target and stands within its attack range plus ShedMargin or came nearer the puller since the last read (a
     *  chase out of attack range reads no target, so distance and its change stand in for it). The watch's timer is the backstop.
     *  568 banked ok pulls: free 5.6 s after the hit, released 10.4 s after it. `judgement`. */
    FreeFor: 0.5,
    /** A neutral with no target closing on the puller at least this fast (units a second) is chasing it: a chaser walks at
     *  about 300 at a standing puller; one that shuffles in its fight closes slower (smoke2 of the slice: a closing of any size
     *  held 4 of 6 pulls to the timer). `judgement`. */
    ChaseRate: 150,
    /** A neutral with no target within this of one of our lane creeps is in their fight, not chasing (`judgement`). */
    FightNear: 300,
    /** After a `free` end, the nearest live neutral to the puller and whether one targets it are logged this long after (`fn`,
     *  `ft`): the check that no neutral followed the released puller. */
    FreeCheckAfter: 2,
    /** The record's look at the lane's camp while no pull runs, at most this often (`judgement`). */
    RecordEvery: 0.5,
};

type Hold = "hard" | "soft";

/**
 * The pull's phases and each one's hold (offers proposal s6, ARCHITECTURE rule 8), read by the row's `soft` each decider round.
 * `travel`, `wait` and `aggro` are the verb's camp steps (the walk out, the wait at the stand, the hit to its confirmation);
 * `lead` walks the neutrals to the meet; `shed` is the watch's walk off the neutrals once our creeps are on them (SETTINGS
 * ShedMargin, at most ShedFor s); `watch` the stand at the meet before it, and after it the stand where the shed left the hero
 * (shedPoint returns that point once ShedFor has run); `bail` the step back. The shed's phase is read a frame after shedPoint starts
 * it (the verb sets `shs` inside its step), so a soft shed would hold soft a round late: name that when its cell changes. All hard as built (slice
 * oha-pull-phases: the same answers); softening a phase is a behaviour merge (rule 10 then names the commit point). A label not
 * listed holds hard.
 */
export const PHASES: Record<string, Hold> = { travel: "hard", wait: "hard", aggro: "hard", lead: "hard", shed: "hard", watch: "hard", bail: "hard" };

function holdOf(phase: string | undefined): Hold {
    return phase !== undefined && PHASES[phase] === "soft" ? "soft" : "hard";
}

interface Plan {
    camp: Camps.CampJobData;
    spawner: Camps.Spawner;
    stand: Vector;
    lead: Vector[];
    meet: Vector;
    timing: PullTiming.PullTiming;
    /** The planned hit second (no skill error): the slot the lane is read and decided for. */
    slot: number;
}

interface Pull {
    plan: Plan;
    left: number;
    /** The walk's camp read went `one` or `empty` (why, since when); cleared when it reads full again. */
    low?: { why: string; at: number };
    host: number;
    /** The attempt id (Telemetry.NextAid), shared by the go choice line, the job lines and the `pull_job` line. */
    aid?: number;
    label?: string;
    /** The phase last logged (`PHASES`): the verb's label, or `shed` inside the watch. */
    phase?: string;
    hit?: boolean;
    idle?: number;
    sampledAt?: number;
    wave: number;
    peak: number;
    near?: number;
    neutrals: number;
    /** The hit second as last read (the live wave up to the order), and the shift it had at the start. */
    hitAt: number;
    timer: PullTiming.CreepTimer;
    start: CampState;
    /** When the hit was confirmed (the lead began): `ht`. */
    hat?: number;
    /** The shed (SETTINGS ShedMargin): when it began, the puller's HP share then, and the point it last walked to. */
    shs?: number;
    shh?: number;
    shedTo?: Vector;
    /** When the free read (SETTINGS FreeFor) began to hold, and how the watch ended: `free`, or `timer` (the backstop). */
    freeAt?: number;
    we?: string;
    /** Each idle neutral's distance to the puller at the last free read: one that came nearer is chasing. */
    idleD?: Map<Unit, { d: number; t: number }>;
    /** What last held the release back: `creep` (none of ours on a neutral), `on` (a neutral targets the puller), `near` (one with no
     *  target in its attack range plus ShedMargin), `close` (one closing at ChaseRate). */
    wb?: string;
    /** When the job ended, and the free check after it (SETTINGS FreeCheckAfter): nearest neutral, one targeting the puller. */
    endAt?: number;
    fn?: number;
    ft?: number;
}

interface Decision {
    slot: number;
    want: boolean;
    reading?: LanePush.Reading;
    /** The lane with the pulled wave gone (Wanted's input). */
    gone?: LanePush.WaveGone;
    /** Which rule wanted the pull: `new` (Wanted) or `drill`. */
    rule?: string;
    /** A drill decided this wave (Drill.ForcedAt): a refusal is `drill`. */
    drill?: boolean;
}

interface Trail {
    pull: Pull;
    fields: Telemetry.Fields<"pull_job">;
    until: number;
}

const running: Record<number, Pull | undefined> = {};
const trailing: Record<number, Trail | undefined> = {};
const handled: Record<number, number | undefined> = {};
const decided: Record<number, Decision | undefined> = {};
const timers: Record<number, PullTiming.CreepTimer | undefined> = {};
const gateWhy: Record<number, string | undefined> = {};
const watchedAt: Record<number, number | undefined> = {};
/** A pull `rowWants` decided to start, for `rowBegin`. */
interface Pending {
    pull: Pull;
    aggroAt: number;
    d: Decision;
    camp: CampState;
}

const pending: Record<number, Pending | undefined> = {};

export function ResetCache(): void {
    for (const t of [running, trailing, handled, decided, gateWhy, timers, watchedAt, pending] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
}

/** The row is switched on for this lane's puller (Ours.Team scopes it, so the other team's puller is shadowed). A hero a drill
 *  benches or stands as a statue is the drill's: the chooser never asked its jobs, and the row is not asked either. */
function rowOn(bot: Unit, camp: Camp): boolean {
    return Ours.On("SupportPull") && camp.IsPuller(bot) && !Drill.Held(bot);
}

/** The next hit second at or after `from` among `seconds` of each minute (camp_jobs' NextAggroTime). */
export function NextSlot(from: number, seconds: number[], period: number): number {
    const base = math.floor(from / period) * period;
    let best = math.huge;
    for (const s of seconds) for (const t of [base + s, base + period + s]) if (t >= from && t < best) best = t;
    return best;
}

/** The next wave's pull: its hit second from the wave plan (pull_timing), stand, lead and meet point. */
function planFor(bot: Unit, now: number, read: Camp): Plan | undefined {
    const camp = read.CampFor(bot);
    const spawner = camp !== undefined ? Camps.SpawnerByIdx(camp.campIdx) : undefined;
    if (camp === undefined || camp.pull === undefined || spawner === undefined) return undefined;
    const t = LaneConfig.Settings().Timing;
    const timing = PullTiming.ForCamp(camp);
    if (timing.seconds.length === 0) return undefined;
    const slot = NextSlot(now - t.JobStartLate, timing.seconds, t.PullPeriod);
    // Camps hold neutrals for a whole minute only from their first spawn on (camp_jobs' CampsUp).
    if (math.floor(slot / t.PullPeriod) * t.PullPeriod < t.NeutralFirstSpawn) return undefined;
    const meet = camp.pull.meetPoint;
    const lead = PullTiming.LeadPath(camp.pull, meet);
    const stand = Camps.StandPoint(spawner, lead[0], LaneConfig.Settings().Radii.StandOffset);
    return { camp, spawner, stand, lead, meet, timing, slot };
}

function travel(bot: Unit, p: Plan): number {
    return (GetUnitToLocationDistance(bot, p.stand) * SETTINGS.PathFactor) / math.max(1, bot.GetCurrentMovementSpeed());
}

/** The camp's expected damage on `bot` over `seconds` of its hits (the pull's HitSeconds by default; DefaultDps unseen). */
export function CampDamage(bot: Unit, s: CampState, type: Camps.CampType, seconds?: number): number {
    const exposure = seconds ?? SETTINGS.HitSeconds;
    if (s.units.length === 0) return SETTINGS.DefaultDps[type] * exposure;
    let dmg = 0;
    for (const u of s.units) dmg += u.GetEstimatedDamageToTarget(true, bot, exposure, DamageType.All);
    return dmg;
}

/** The puller cannot take the camp: its expected damage would leave less than StartReserve of max HP. */
function campDmgGate(bot: Unit, dmg: number): string | undefined {
    return bot.GetHealth() - dmg < bot.GetMaxHealth() * SETTINGS.StartReserve ? "camp-dmg" : undefined;
}

/** Where the puller steps back to while neutrals are about to kill it (SETTINGS BailReserve), else undefined. */
function bailPoint(bot: Unit): Vector | undefined {
    if (!bot.IsAlive()) return undefined;
    const at = bot.GetLocation();
    let dps = 0;
    let cx = 0;
    let cy = 0;
    let k = 0;
    for (const u of GetUnitList(UnitType.NeutralCreeps)) {
        if (!u.IsAlive() || u.GetAttackTarget() !== bot || GetUnitToUnitDistance(u, bot) > SETTINGS.BailScan) continue;
        const l = u.GetLocation();
        if (l === undefined || l === null) continue;
        dps += u.GetEstimatedDamageToTarget(true, bot, 1, DamageType.All);
        cx += l.x;
        cy += l.y;
        k++;
    }
    if (k === 0) return undefined;
    if (bot.GetHealth() - dps * SETTINGS.BailGrace >=bot.GetMaxHealth() * SETTINGS.BailReserve) return undefined;
    const tower = ourTower(bot);
    if (tower !== undefined) return tower;
    const dx = at.x - cx / k;
    const dy = at.y - cy / k;
    const d = math.max(1, math.sqrt(dx * dx + dy * dy));
    return Vector(at.x + (dx * SETTINGS.BailStep) / d, at.y + (dy * SETTINGS.BailStep) / d, at.z);
}

/**
 * In the watch: where the puller walks to hand the neutrals to our creeps (SETTINGS ShedMargin), else undefined. Starts once
 * a lane creep of ours near the watch attacks a neutral while a neutral attacks the puller; once started it follows the
 * neutrals that still attack the puller for ShedFor seconds, and otherwise returns where it last walked to, so the watch
 * stays out of the fight.
 */
function shedPoint(bot: Unit, pull: Pull): Vector | undefined {
    if (!bot.IsAlive()) return undefined;
    const now = DotaTime();
    if (pull.shs !== undefined && now - pull.shs > SETTINGS.ShedFor) return pull.shedTo;
    const at = bot.GetLocation();
    let cx = 0;
    let cy = 0;
    let k = 0;
    let range = 0;
    for (const u of GetUnitList(UnitType.NeutralCreeps)) {
        if (!u.IsAlive() || u.GetAttackTarget() !== bot || GetUnitToUnitDistance(u, bot) > SETTINGS.BailScan) continue;
        const l = u.GetLocation();
        if (l === undefined || l === null) continue;
        cx += l.x;
        cy += l.y;
        k++;
        range = math.max(range, u.GetAttackRange());
    }
    if (k === 0) return pull.shedTo;
    if (pull.shs === undefined && !laneCreepsNear(pull.plan, LaneConfig.Settings().Radii.MeetWatch).some((c) => onNeutral(c))) return undefined;
    cx /= k;
    cy /= k;
    const unit = (x: number, y: number): [number, number, number] => {
        const l = math.sqrt(x * x + y * y);
        return l < 1 ? [0, 0, 0] : [x / l, y / l, l];
    };
    const [ax, ay, al] = unit(at.x - cx, at.y - cy);
    const tower = ourTower(bot);
    const [tx, ty, tl] = tower !== undefined ? unit(tower.x - at.x, tower.y - at.y) : [0, 0, 0];
    // Away from the neutrals, bent towards our tower; straight away when the tower lies behind them.
    let [dx, dy, dl] = unit(ax + tx, ay + ty);
    if (dl < 0.5) [dx, dy, dl] = al > 0 ? [ax, ay, 1] : [tx, ty, tl];
    if (dl === 0) return pull.shedTo;
    if (pull.shs === undefined) {
        pull.shs = now;
        pull.shh = bot.GetHealth() / math.max(1, bot.GetMaxHealth());
    }
    const r = range + SETTINGS.ShedMargin;
    pull.shedTo = Vector(cx + dx * r, cy + dy * r, at.z);
    return pull.shedTo;
}

/** The neutrals are off the puller and on our creeps (SETTINGS FreeFor): true once that has held FreeFor s. */
function freed(bot: Unit, pull: Pull): boolean {
    const now = DotaTime();
    const ours = laneCreepsNear(pull.plan, LaneConfig.Settings().Radii.MeetWatch);
    let why = !bot.IsAlive() || !ours.some((c) => onNeutral(c)) ? "creep" : undefined;
    const last = pull.idleD ?? new Map<Unit, { d: number; t: number }>();
    const idle = new Map<Unit, { d: number; t: number }>();
    for (const u of GetUnitList(UnitType.NeutralCreeps)) {
        if (!u.IsAlive()) continue;
        const d = GetUnitToUnitDistance(u, bot);
        if (d > SETTINGS.BailScan) continue;
        const t = u.GetAttackTarget();
        if (t === bot) why ??= "on";
        else if (t === undefined || t === null) {
            idle.set(u, { d, t: now });
            const was = last.get(u);
            const fighting = ours.some((c) => GetUnitToUnitDistance(c, u) <= SETTINGS.FightNear);
            if (d <= u.GetAttackRange() + SETTINGS.ShedMargin) why ??= "near";
            else if (!fighting && was !== undefined && now > was.t && (was.d - d) / (now - was.t) >= SETTINGS.ChaseRate) why ??= "close";
        }
    }
    pull.idleD = idle;
    if (why !== undefined) {
        pull.wb = why;
        pull.freeAt = undefined;
        return false;
    }
    pull.freeAt ??= now;
    if (now - pull.freeAt < SETTINGS.FreeFor) return false;
    pull.we = "free";
    return true;
}

/** Our first standing tower on the bot's lane, outermost first. */
function ourTower(bot: Unit): Vector | undefined {
    const ids = bot.GetAssignedLane() === Lane.Top ? [Tower.Top1, Tower.Top2, Tower.Top3] : [Tower.Bot1, Tower.Bot2, Tower.Bot3];
    for (const id of ids) {
        const t = GetTower(bot.GetTeam(), id);
        if (t !== null && t !== undefined && t.IsAlive()) return t.GetLocation();
    }
    return undefined;
}

/**
 * The reading wants a pull: the clash is forecast beyond the lane's target point (`target`, from our T1) and is not coming
 * in. Lane aggro feeds on the same target and the wave hold meets their wave at it, so all three aim at one meeting point.
 */
export function Wanted(g: LanePush.WaveGone | undefined, target: number): boolean {
    if (g === undefined || g.own === undefined) return false;
    return g.own > target + SETTINGS.WantPast && g.ep <= SETTINGS.PowerRatio * g.ap;
}

/**
 * Two slots pull the same wave. A slot is a float from the camp's timing, which is re-read at every timing read since the
 * neutral speed is (neutral-speed-at-order), so the same slot drifts by a fraction of a second between frames; comparing the
 * floats restarted a cancelled pull on its own slot (lctl9: 11 duplicate pull_job lines in 5 games, none in lctl4). Keyed by
 * the pulled wave instead.
 */
export function SameWave(a: number | undefined, b: number): boolean {
    return a !== undefined && PulledSpawn(a) === PulledSpawn(b);
}

/** The wave a slot pulls: ours spawned on the last 30 s at or before the slot (aggro comes after the spawn). */
export function PulledSpawn(slot: number): number {
    return math.floor((slot - 1) / GameRules.WAVE_EVERY) * GameRules.WAVE_EVERY;
}

/** The nearest enemy hero to the pull site (stand or meet point), logged as `se`: no gate reads it. */
function siteEnemy(p: Plan): number | undefined {
    let near: number | undefined;
    for (const e of GetUnitList(UnitType.EnemyHeroes)) {
        if (!e.IsAlive() || e.IsIllusion()) continue;
        const d = math.min(GetUnitToLocationDistance(e, p.stand), GetUnitToLocationDistance(e, p.meet));
        if (near === undefined || d < near) near = d;
    }
    return near;
}

function campFields(s: CampState): Telemetry.Fields<"choice" | "pull_job"> {
    const r0 = (x: number | undefined) => (x !== undefined ? math.floor(x + 0.5) : undefined);
    return [
        ["cn", s.n],
        ["cs", s.seen],
        ["chp", r0(s.hp)],
        ["cv", s.vis ? 1 : 0],
        ["cfv", s.full === undefined ? undefined : s.full ? 1 : 0],
        ["cdmg", r0(s.dmg)],
        ["php", r0(s.php)],
        ["se", r0(s.se)],
        ["rn", s.known?.n],
        ["rsrc", s.known?.src],
        ["rage", s.known?.age],
        ["rh", s.known?.held],
    ];
}

/** `slot` the plan's hit second, so the line joins its `pull_job` line. */
function choiceLine(bot: Unit, d: Decision, slot: number, go: boolean, why: string | undefined, camp: CampState, src = "own", aid?: number): void {
    const r = d.reading;
    const r1 = (x: number | undefined) => (x !== undefined ? math.floor(x + 0.5) : undefined);
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "pull"],
        ["aid", aid],
        ["go", go ? 1 : 0],
        ["want", d.want ? 1 : 0],
        ["why", why],
        ["src", src],
        ["lane", bot.GetAssignedLane()],
        ["slot", slot],
        ["st", r?.state],
        ["q", r !== undefined ? math.floor(r.q * 100 + 0.5) / 100 : undefined],
        ["mv", r1(r?.move)],
        ["own", r1(r?.own)],
        ["tgt", LanePush.TargetOf(bot.GetAssignedLane())],
        ["tw", r !== undefined ? (r.tower ? 1 : 0) : undefined],
        ["pa", r1(d.gone?.own)],
        ["ap", r1(d.gone?.ap)],
        ["ep", r1(d.gone?.ep)],
        ["pw", d.gone?.pw],
        ["rule", d.rule],
        ["ms", r?.ms],
        ...campFields(camp),
    ]);
}

function jobLine(bot: Unit, p: Pull, phase: string, why: string, cut?: string): void {
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", "pull"],
        ["aid", p.aid],
        ["phase", phase],
        ["tgt", phase === "start" ? `camp:${p.plan.camp.campIdx}` : undefined],
        ["why", why],
        ["host", p.host],
        ...(phase === "end" ? ([["hit", p.hit === true ? 1 : 0]] as Telemetry.Fields<"job">) : []),
        ["cut", cut],
        ["hp", cut === "retreat" ? math.floor((bot.GetHealth() / math.max(1, bot.GetMaxHealth())) * 100 + 0.5) / 100 : undefined],
    ]);
}

/**
 * Plan s4 step 8: the decider does not tell a row it was cut off, so a pull the engine ends because the host mode lost the
 * hero names what took it: `retreat` when the decider let go for stock's retreat or the retreat mode holds the hero (OHA's
 * latch outbids the hold), else the mode that does.
 */
function cutBy(bot: Unit, r: Lib.Result): string | undefined {
    if (r.success || r.reason !== "preempted") return undefined;
    if (Decider.LetGo(bot) || bot.GetActiveMode() === BotMode.Retreat) return "retreat";
    return HDebug.ModeName(bot.GetActiveMode());
}

/** The phase the pull is in (`PHASES`): the verb's label, except the watch's shed while it walks off the neutrals (shedPoint). */
function phaseNow(p: Pull): string | undefined {
    if (p.label === "watch" && p.shs !== undefined && DotaTime() - p.shs <= SETTINGS.ShedFor) return "shed";
    return p.label;
}

/** Writes the phase line when the pull enters a phase (`ev=job job=pull phase=<name> hold=<hard|soft>`). */
function notePhase(bot: Unit, p: Pull): void {
    const ph = phaseNow(p);
    if (ph === undefined || ph === p.phase) return;
    p.phase = ph;
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", "pull"],
        ["aid", p.aid],
        ["phase", ph],
        ["hold", holdOf(ph)],
    ]);
}

function finish(bot: Unit, p: Pull, end: Lib.Result, label: string | undefined): void {
    running[bot.GetPlayerID()] = undefined;
    const endWhy = end.success ? end.message ?? "ok" : `${end.reason}${end.message !== undefined ? ":" + end.message : ""}`;
    const r = end;
    const why = r.success ? "ok" : endWhy;
    const cut = cutBy(bot, end);
    jobLine(bot, p, "end", why, cut);
    const r1 = (x: number) => math.floor(x * 10) / 10;
    const fields: Telemetry.Fields<"pull_job"> = [
        ["pid", bot.GetPlayerID()],
        ["aid", p.aid],
        ["pos", LaneConfig.PositionOf(bot)],
        ["lane", bot.GetAssignedLane()],
        ["camp", p.plan.camp.campIdx],
        ["slot", p.plan.slot],
        ["res", r.success ? "ok" : "fail"],
        ["why", why],
        ["label", label ?? p.label],
        ["div", share(p)],
        ["n", p.wave],
        ["left", r1(p.left)],
        ["away", r1(DotaTime() - p.left)],
        ["died", bot.IsAlive() ? 0 : 1],
        ["hit", p.hit === true ? 1 : 0],
        ["idle", p.idle],
        ["wd", p.near !== undefined ? math.floor(p.near + 0.5) : undefined],
        ["nn", p.neutrals],
        ...campFields(p.start),
        ["sh", math.floor((p.hitAt - p.plan.slot) * 10 + 0.5) / 10],
        ["s0", p.timer.first !== undefined ? math.floor(p.timer.first * 10 + 0.5) / 10 : undefined],
        ["lv", p.timer.reads],
        ["nsp", p.timer.timing.neutralSpeed !== undefined ? math.floor(p.timer.timing.neutralSpeed + 0.5) : undefined],
        ["hr", p.timer.hit !== undefined ? "geo" : "plan"],
        ["hc", p.timer.n],
        ["hn", p.timer.next],
        ["hb", p.timer.back],
        ["ht", p.hat],
        ["shs", p.shs !== undefined ? math.floor(p.shs * 10 + 0.5) / 10 : undefined],
        ["shh", p.shh !== undefined ? math.floor(p.shh * 100 + 0.5) / 100 : undefined],
        ["we", r.success ? (r.message === "done" ? "free" : r.message === "timer" ? "timer" : undefined) : undefined],
    ];
    if (!r.success) {
        Telemetry.Event("pull_job", fields);
        return;
    }
    const now = DotaTime();
    p.endAt = now;
    trailing[bot.GetPlayerID()] = { pull: p, fields, until: math.max(now, PullTiming.WaveAt(p.timer) ?? now) + SETTINGS.TrailSec };
}

function share(p: Pull): number {
    return p.wave > 0 ? math.floor((p.peak / p.wave) * 100 + 0.5) / 100 : 0;
}

/** Samples a finished pull's wave until its trail ends, then writes its line with `dt`. A new pull's start writes it first. */
function trail(bot: Unit, flush: boolean): void {
    const pid = bot.GetPlayerID();
    const tr = trailing[pid];
    if (tr === undefined) return;
    if (!flush && DotaTime() < tr.until) {
        sampleWave(tr.pull);
        freeCheck(bot, tr.pull);
        return;
    }
    trailing[pid] = undefined;
    const p = tr.pull;
    Telemetry.Event("pull_job", [...tr.fields, ["dt", share(p)], ["fn", p.fn], ["ft", p.ft], ["wb", p.wb]]);
}

/** After a `free` end (SETTINGS FreeCheckAfter): the nearest live neutral to the puller and whether any targets it, once. */
function freeCheck(bot: Unit, p: Pull): void {
    if (p.we !== "free" || p.fn !== undefined || p.endAt === undefined || DotaTime() < p.endAt + SETTINGS.FreeCheckAfter || !bot.IsAlive()) return;
    let near = math.huge;
    let on = 0;
    for (const u of GetUnitList(UnitType.NeutralCreeps)) {
        if (!u.IsAlive()) continue;
        near = math.min(near, GetUnitToUnitDistance(u, bot));
        if (u.GetAttackTarget() === bot) on = 1;
    }
    p.fn = near === math.huge ? -1 : math.floor(near + 0.5);
    p.ft = on;
}

/** Our lane creeps within `radius` of the meet point or of the camp origin: a wave the neutrals walk back from follows them
 *  into the camp and fights there (pw1: the Radiant safe small camp sits about 1100 from its meet point, so a watch of the
 *  meet point alone logged those waves as never diverted). */
function laneCreepsNear(p: Plan, radius: number): Unit[] {
    const out: Unit[] = [];
    for (const c of GetUnitList(UnitType.AlliedCreeps)) {
        if (!c.IsAlive() || !LanePush.IsLaneCreep(c.GetUnitName())) continue;
        if (GetUnitToLocationDistance(c, p.meet) <= radius || GetUnitToLocationDistance(c, p.spawner.location) <= radius) out.push(c);
    }
    return out;
}

function onNeutral(c: Unit): boolean {
    const t = c.GetAttackTarget();
    return t !== undefined && t !== null && t.GetTeam() === Team.Neutral;
}

/** During lead and watch: our wave's largest diverted share (camp_jobs' sample: the wave is counted once the first of it
 *  is seen on a neutral). */
function sample(p: Pull): void {
    if (p.label !== "lead" && p.label !== "watch") return;
    const now = DotaTime();
    if (p.sampledAt !== undefined && now - p.sampledAt < SETTINGS.WatchEvery) return;
    p.sampledAt = now;
    const radii = LaneConfig.Settings().Radii;
    for (const c of GetUnitList(UnitType.AlliedCreeps)) {
        if (!c.IsAlive() || !LanePush.IsLaneCreep(c.GetUnitName())) continue;
        const d = GetUnitToLocationDistance(c, p.plan.meet);
        if (p.near === undefined || d < p.near) p.near = d;
    }
    let nn = 0;
    for (const u of GetUnitList(UnitType.NeutralCreeps)) if (u.IsAlive() && GetUnitToLocationDistance(u, p.plan.meet) <= radii.MeetWatch) nn++;
    p.neutrals = math.max(p.neutrals, nn);
    countDiverted(p);
}

function sampleWave(p: Pull): void {
    const now = DotaTime();
    if (p.sampledAt !== undefined && now - p.sampledAt < SETTINGS.WatchEvery) return;
    p.sampledAt = now;
    countDiverted(p);
}

function countDiverted(p: Pull): void {
    const radii = LaneConfig.Settings().Radii;
    let n = 0;
    for (const c of laneCreepsNear(p.plan, radii.MeetWatch)) if (onNeutral(c)) n++;
    if (n === 0) return;
    if (p.wave === 0) p.wave = math.max(1, laneCreepsNear(p.plan, radii.WaveSize).length);
    p.peak = math.max(p.peak, math.min(n, p.wave));
}

function verbCamp(p: Plan): JobVerbs.Camp {
    const radii = LaneConfig.Settings().Radii;
    const o = p.spawner.location;
    const d = math.sqrt((p.stand.x - o.x) ** 2 + (p.stand.y - o.y) ** 2);
    // states/camp_job's campOf: blind at the stand point, step in to StandApproach from the origin before the hit.
    const approach =
        d > radii.StandApproach + radii.JobArrive ? Vector(o.x + ((p.stand.x - o.x) * radii.StandApproach) / d, o.y + ((p.stand.y - o.y) * radii.StandApproach) / d, o.z) : undefined;
    return {
        stand: p.stand as unknown as Lib.Vec,
        approach: approach as unknown as Lib.Vec | undefined,
        box: { min: p.spawner.min as unknown as Lib.Vec, max: p.spawner.max as unknown as Lib.Vec },
        origin: o as unknown as Lib.Vec,
        margin: radii.BoxMargin,
        search: radii.NeutralSearch,
    };
}

function verbPlan(bot: Unit, pull: Pull, aggroAt: number): JobVerbs.PullPlan {
    const p = pull.plan;
    const s = LaneConfig.Settings();
    const camp = verbCamp(p);
    // The hit follows the wave until the order goes out (the verb reads `earlier` every frame of the wait).
    camp.earlier = () => {
        pull.hitAt = PullTiming.Read(pull.timer, DotaTime());
        return aggroAt - pull.hitAt;
    };
    return {
        bail: () => bailPoint(bot) as unknown as Lib.Vec | undefined,
        bailFor: SETTINGS.BailFor,
        camp,
        aggroAt,
        lead: p.lead as unknown as Lib.Vec[],
        watchAt: () => shedPoint(bot, pull) as unknown as Lib.Vec | undefined,
        watchDone: () => freed(bot, pull),
        watchSec: s.Timing.WatchSec,
        watchUntil: () => {
            const w = PullTiming.WaveAt(pull.timer);
            return w !== undefined ? w + s.PullTiming.WatchAfterWave : undefined;
        },
        leadDeadline: aggroAt + s.Timing.JobMaxAfterAggro,
        arrive: s.Radii.JobArrive,
        startLate: s.Timing.JobStartLate,
        approachLead: s.Timing.StandApproachLead,
        noCampAfter: s.Timing.NoCampAfter,
        confirmFor: s.Timing.AggroConfirm,
    };
}

function* body(bot: Unit, p: Pull, aggroAt: number, ctx: Lib.Ctx): Lib.TaskBody {
    const hooks: JobVerbs.JobHooks = {
        label: (l) => {
            ctx.label(l);
            p.label = l;
            // A telemetry error here must not end the pull.
            pcall(notePhase, bot, p);
            if (l === "lead" && p.hat === undefined) p.hat = DotaTime();
        },
        urgent: ctx.urgent,
    };
    return yield* Tasks.Jobs()!.pull(bot as unknown as Lib.TaskUnit, verbPlan(bot, p, aggroAt), hooks);
}

interface Due {
    p: Plan;
    timer: PullTiming.CreepTimer;
    hitAt: number;
    walk: number;
    d: Decision;
}

/**
 * The slot this puller would have to leave for now, with the lane's read of it: undefined before the leave time and once
 * the slot's wave is handled. The lane is read once per wave, on the first frame at or after the leave time.
 */
function dueSlot(bot: Unit, now: number, camp: Camp): Due | undefined {
    const pid = bot.GetPlayerID();
    const p = planFor(bot, now, camp);
    if (p === undefined || SameWave(handled[pid], p.slot)) return undefined;
    const walk = travel(bot, p);
    // Once our wave is out its creeps time the hit (pull_timing's CreepTimer); the leave time, the late check and the hit all
    // use that second (pw2: 12 starts planned against the slot failed `late` while still walking, the wave being early).
    let timer = timers[pid];
    if (timer === undefined || !SameWave(timer.slot, p.slot)) {
        timer = PullTiming.Timer(p.timing, p.slot, LaneConfig.Settings().PullTiming.FullPast);
        timers[pid] = timer;
    }
    const hitAt = PullTiming.Read(timer, now);
    if (now < hitAt - walk - SETTINGS.Early) return undefined;
    let d = decided[pid];
    if (d === undefined || !SameWave(d.slot, p.slot)) {
        const reading = LanePush.Read(bot.GetTeam(), bot.GetAssignedLane());
        const gone = LanePush.WaveGoneNow(bot.GetTeam(), bot.GetAssignedLane(), PulledSpawn(p.slot), p.slot + SETTINGS.ArriveAfter);
        const tgt = LanePush.TargetOf(bot.GetAssignedLane());
        // A drill that forces the pull (humaniser/drill.ts `pull`): the rep of the pulled wave decides, input on pulls (rule
        // `drill`), a control rep or a wave before the first rep does not (`why=drill`). The pull's own gates below still apply.
        const forced = Drill.ForcedAt("pull", PulledSpawn(p.slot));
        if (forced !== undefined) d = { slot: p.slot, want: forced === "on", reading, gone, rule: forced === "on" ? "drill" : undefined, drill: true };
        else {
            const byNew = Wanted(gone, tgt);
            d = { slot: p.slot, want: byNew, reading, gone, rule: byNew ? "new" : undefined };
        }
        decided[pid] = d;
        gateWhy[pid] = undefined;
    }
    return { p, timer, hitAt, walk, d };
}

/**
 * Plan s5's denominator in the arm that does not pull: for a lane's puller whose pull is switched off, the same read of each
 * slot at the same leave time, written as the line the row writes (`go=0 why=off src=shadow`). It reads and logs; nothing is
 * ordered or started. A shadowed slot is where a puller standing where stock left it would have had to leave; the on arm's
 * puller may stand elsewhere, so the two arms' slots match by wave, not by second.
 */
export function Shadow(bot: Unit): void {
    logSeeds();
    if (!Telemetry.IsEnabled() || !CampRead.IsPuller(bot) || rowOn(bot, CampRead) || Drill.Held(bot)) return;
    if (!LaneConfig.InLaningPhase() || !bot.IsAlive()) return;
    watch(bot, CampRead);
    const due = dueSlot(bot, DotaTime(), CampRead);
    if (due === undefined) return;
    handled[bot.GetPlayerID()] = due.p.slot;
    const camp = CampRead.CampStateOf(due.p.spawner);
    camp.known = CampRead.Known(due.p.spawner);
    choiceLine(bot, due.d, due.p.slot, false, "off", camp, "shadow");
}

/** The mode the decider hosts its rows in: the engine steps the pull's task under it. */
const HOST = BotMode.Farm;


/**
 * The record's look at the lane's camp while no pull of this hero runs (a running pull's walk looks in Step; after its hit
 * the neutrals are out of the box). Full when the hero stands within CampReadNear of the camp's origin. Both arms, so the
 * shadow line carries the same record.
 */
function watch(bot: Unit, read: Camp): void {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    if (running[pid] !== undefined || now - (watchedAt[pid] ?? -math.huge) < SETTINGS.RecordEvery) return;
    watchedAt[pid] = now;
    const sp = read.SpawnerFor(bot);
    if (sp === undefined) return;
    read.NoteSighting(sp, read.CampStateOf(sp), bot.IsAlive() && GetUnitToLocationDistance(bot, sp.location) <= SETTINGS.CampReadNear);
}

/**
 * Why a wanted pull may not start now. Danger is the shared read's answer where the hero stands; a hero Valve's attack or a
 * retreat holds is left to it. The camp's damage is the pull's own check, since the shared read prices no neutral damage.
 * The old job's HP floor, hero-hit check, enemy-site rule and partner check are gone: once started, stopping is the
 * decider's (it lets go when stock would retreat) and the verb's bail.
 */
function startBlock(bot: Unit, camp: CampState, now: number, hitAt: number, read: Camp): string | undefined {
    const gate = read.CampGate(camp, now, hitAt);
    if (gate !== undefined) return gate;
    if (SafeGather.At(bot, bot.GetLocation(), { who: "pull_start" }).level === "deadly") return "enemy-near";
    // Ours.BusyFirst: the decider refuses a start in retreat or over the hero's own action; off, the row's own check as before (deleted
    // with the flag once judged). Attack stays the row's while Ours.FightFirst, which refuses it in the decider, is off.
    const own = !Ours.On("BusyFirst");
    const mode = bot.GetActiveMode();
    if ((own || !Ours.On("FightFirst")) && mode === BotMode.Attack) return "busy";
    if (own && mode === BotMode.Retreat) return "busy";
    return campDmgGate(bot, camp.dmg!) ?? (own && Decider.Acting(bot) ? "acting" : undefined);
}

let seedsLogged = false;

/** Once a game, the seeded pull camps' resolution (`ev=pull_camp_seed`), once the spawner list is in. */
function logSeeds(): void {
    if (seedsLogged || !Telemetry.IsEnabled()) return;
    const reads = Camps.SeedReads();
    if (reads.length === 0) return;
    seedsLogged = true;
    for (const r of reads) Telemetry.Event("pull_camp_seed", [["key", r.key], ["idx", r.idx], ["td", r.td], ["ld", r.ld], ["ok", r.ok ? 1 : 0]]);
}

/** The decision line of a slot, which marks it handled. */
function decide(bot: Unit, d: Decision, slot: number, camp: CampState, go: boolean, why: string | undefined, aid?: number): void {
    const pid = bot.GetPlayerID();
    handled[pid] = slot;
    gateWhy[pid] = undefined;
    choiceLine(bot, d, slot, go, why, camp, "own", aid);
}

/**
 * The row's `wants`, asked every scoring round: an offer while a pull runs or when one should start now. The lane is read once
 * per slot at the leave time; a wanted pull then waits on `startBlock` until it could no longer reach the camp by the hit's late
 * limit. A pull the decider let go of (stock's retreat) or another mode took is ended by the engine once the host has been
 * without the hero for `preemptAfter`; its wave is handled, so it does not start again.
 */
function rowWants(bot: Unit, reads: Reads): Decider.Offer | undefined {
    logSeeds();
    const pid = bot.GetPlayerID();
    pending[pid] = undefined;
    // Last round's offer refused by the decider (`fight`, Ours.FightFirst; `retreat`, `acting`, Ours.BusyFirst): the slot's reason
    // until another holds it back, so a slot that runs out ends `late` with that why (a new slot forgets it, dueSlot).
    const refused = Decider.Refusal(bot, "pull");
    if (refused !== undefined) gateWhy[pid] = refused;
    const read = reads.camp;
    if (!rowOn(bot, read)) return undefined;
    Tasks.Tick(bot);
    const cur = running[pid];
    if (cur !== undefined) {
        if (bot.WasRecentlyDamagedByAnyHero(HERO_HIT_WITHIN)) cur.hit = true;
        return { tgt: `camp:${cur.plan.camp.campIdx}` };
    }
    trail(bot, false);
    if (Tasks.Jobs() === undefined || !LaneConfig.InLaningPhase() || !bot.IsAlive()) return undefined;
    watch(bot, read);
    const now = DotaTime();
    const due = dueSlot(bot, now, read);
    if (due === undefined) return undefined;
    const { p, timer, hitAt, walk, d } = due;
    const camp = read.CampStateOf(p.spawner);
    camp.known = read.Known(p.spawner);
    const done = (go: boolean, why: string | undefined) => decide(bot, d, p.slot, camp, go, why);
    if (!d.want) {
        done(false, d.drill === true ? "drill" : d.reading === undefined ? "no-read" : "lane");
        return undefined;
    }
    // Only a strong camp takes the wave (families proposal s5); under the bar the stack row builds it. A camp seen empty or
    // with one neutral says so (CampGate, in the start check).
    if (camp.known.n < read.SETTINGS.StrongAt && read.CampGate(camp, now, hitAt) === undefined) {
        done(false, "weak");
        return undefined;
    }
    camp.dmg = CampDamage(bot, camp, p.spawner.type);
    camp.php = bot.GetHealth();
    camp.se = siteEnemy(p);
    const why = startBlock(bot, camp, now, hitAt, read);
    const late = hitAt + LaneConfig.Settings().Timing.JobStartLate;
    if (now + walk > late) {
        done(false, gateWhy[pid] ?? why ?? "late");
        return undefined;
    }
    if (why !== undefined) {
        gateWhy[pid] = why;
        return undefined;
    }
    trail(bot, true);
    const pull: Pull = { plan: p, left: now, host: HOST, wave: 0, peak: 0, neutrals: 0, hitAt, timer, start: camp };
    pending[pid] = { pull, aggroAt: hitAt, d, camp };
    // Held from the go to the aggro hit, then the walk back (about the walk out): the seconds the danger at the stand is asked for.
    return { tgt: `camp:${p.camp.campIdx}`, by: late - walk, at: p.stand, secs: hitAt - now + walk };
}

/** The row's `begin`: starts the pull `rowWants` decided this round. */
function rowBegin(bot: Unit): boolean {
    const pid = bot.GetPlayerID();
    const pd = pending[pid];
    pending[pid] = undefined;
    if (pd === undefined) return false;
    const { pull, aggroAt, d, camp } = pd;
    const ok = Tasks.Start(bot, { name: "pull", host: HOST, preemptAfter: 1, stallAfter: 4, onEnd: (r, info) => finish(bot, pull, r, info.label) }, (ctx: Lib.Ctx) =>
        body(bot, pull, aggroAt, ctx)
    );
    if (!ok) {
        decide(bot, d, pull.plan.slot, camp, false, "refused");
        return false;
    }
    pull.aid = Telemetry.NextAid(pid);
    decide(bot, d, pull.plan.slot, camp, true, undefined, pull.aid);
    running[pid] = pull;
    jobLine(bot, pull, "start", "trigger");
    return true;
}

/** The row's verb: one frame of the pull; true once it has ended. */
function rowStep(bot: Unit): boolean {
    Step(bot);
    return running[bot.GetPlayerID()] === undefined;
}

/** The decider's row (registered in index.ts, so the decider imports no row). */
/** The hold of the phase the running pull is in (`PHASES`), asked each decider round; hard with no pull running. */
function rowSoft(bot: Unit): boolean {
    const p = running[bot.GetPlayerID()];
    return p !== undefined && holdOf(p.phase) === "soft";
}

export const ROW: Decider.Row = { name: "pull", wants: rowWants, begin: rowBegin, step: rowStep, soft: rowSoft };

function Step(bot: Unit): boolean {
    const p = running[bot.GetPlayerID()];
    if (p === undefined) return false;
    // Before the hit the walk may bring the camp into sight: stop there rather than hit an empty camp or one it cannot take.
    if (p.label === undefined || p.label === "travel" || p.label === "wait") {
        const s = CampRead.CampStateOf(p.plan.spawner);
        s.dmg = CampDamage(bot, s, p.plan.spawner.type);
        s.php = bot.GetHealth();
        const now = DotaTime();
        const close = GetUnitToLocationDistance(bot, p.plan.stand) <= SETTINGS.CampReadNear;
        CampRead.NoteSighting(p.plan.spawner, s, close);
        // On arrival the puller's own look is the record (a full view): a camp under the bar is not pulled.
        const gate = CampRead.CampGate(s, now, p.hitAt) ?? (CampRead.ReadsHit(s, now, p.hitAt) && CampRead.Known(p.plan.spawner).n < CampRead.SETTINGS.StrongAt ? "weak" : undefined);
        // `one`/`empty`/`weak` count only near the stand (CampReadNear) and must hold CampLowHold s (the camp fills in as it
        // comes into sight); camp damage ends it at once.
        if (gate === undefined || !close) p.low = undefined;
        else if (p.low === undefined || p.low.why !== gate) p.low = { why: gate, at: now };
        // The hold shrinks to the time left before the hit: a puller reaching the ring late still reads the camp before it
        // hits (review 2026-11-08-lane-drills M3: ldr17's cancels fell 2 s before to 0.8 s after the slot).
        const hold = math.min(SETTINGS.CampLowHold, p.hitAt - now);
        const why = (p.low !== undefined && now - p.low.at >= hold ? p.low.why : undefined) ?? campDmgGate(bot, s.dmg);
        if (why !== undefined) {
            // The pull_job line then carries the camp that cancelled it, not the one at the start.
            p.start = s;
            End(bot, why);
            return false;
        }
    }
    // The shed begins and ends inside the watch's frames (shedPoint), so its line is written here, a frame after.
    notePhase(bot, p);
    sample(p);
    return Tasks.Step(bot, HOST);
}

export function Running(bot: Unit): boolean {
    return running[bot.GetPlayerID()] !== undefined;
}

function End(bot: Unit, why: string): void {
    if (running[bot.GetPlayerID()] !== undefined) Tasks.Cancel(bot, "cancelled", why);
}

export function NoteIdleHeld(bot: Unit): void {
    const p = running[bot.GetPlayerID()];
    if (p !== undefined) p.idle = (p.idle ?? 0) + 1;
}
