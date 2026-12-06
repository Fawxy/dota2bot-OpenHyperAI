/**
 * The camp take (doctrine D14, slice oha-camp-cycle; the rule's first form is master docs/proposals/2026-12-01-core-takes-the-stack.md s4): a core
 * whose lane's wave is dead walks to a neutral camp beside the lane, clears it and goes back. A decider row (`ROW`, switch `Ours.CampTake`)
 * for every core (trip table `camp_take`). Each half-minute is one slot with one `ev=choice kind=camptake` line: the row prices every camp
 * of the hero's side within `Reach` and of the other within `MaxDist` (`Rule`, pure) about once a second in its `tick`, keeps the slot's best answer, and `wants` offers the camp paying most per
 * second away. The clear is the verb `clearCamp`; OHA's spell and item use stay free during it (the row is not one of `Chooser.Running`'s).
 * One `ev=camp_trip` line per started trip. The clear's price is the hero's measured one (camp_price.ts, slice oha-camp-price), and a guard
 * at each neutral's death ends a clear whose rest would take the hero under `LeaveHP`.
 *
 * The chain (slice oha-camp-chain): the lane's side of the price is the hero's own lane rate (`LaneRate`) times the seconds a camp keeps it
 * away beyond going back now. At a leg's cleared or empty end the row is asked again at once from where the hero stands (a continuation,
 * its own line, no camp the chain has taken); the chain is that question answered yes again. Refused, the hero is stock's, whose
 * laning walks it back.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit, Vector } from "bots/ts_libs/dota";
import * as CampClear from "bots/FunLib/humaniser/camp_clear";
import * as CampPrice from "bots/FunLib/humaniser/camp_price";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import * as Camps from "bots/FunLib/humaniser/camps";
import { CreepGold } from "bots/FunLib/humaniser/creep_gold";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as Decider from "bots/FunLib/humaniser/decider";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as GameRules from "bots/FunLib/humaniser/game_rules";
import type * as JobVerbs from "bots/FunLib/humaniser/job_verbs";
import * as LanePush from "bots/FunLib/humaniser/lane_push";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import { NeutralGold } from "bots/FunLib/humaniser/neutral_gold";
import * as Ours from "bots/FunLib/humaniser/ours";
import type { Reads } from "bots/FunLib/humaniser/reads";
import * as TripTable from "bots/FunLib/humaniser/states/trip_table";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

const NAME = "camptake";

// All `judgement` except where a source is named.
export const SETTINGS = {
    /** Camps of the other side are priced within this of the hero, at a first leg and a continuation: the danger read (the decider's, on
     *  each start) has not been tested deep in the enemy's jungle (the pro read: a position 1's short trip walks a median 1,900). */
    MaxDist: 2400,
    /** Camps of the hero's own side are priced within this: a backstop, the lane charge prices the walk (the pro read: a position 1's long
     *  trip walks 2,900 to its first medium camp, then 2,100 camp to camp). */
    Reach: 4500,
    /** A camp holding fewer neutrals than this is not taken (`why=empty`). */
    MinN: 1,
    /** No enemy lane creep within this of the hero: the wave is dead (the pro read: 82 to 85% of trips leave a dead wave). */
    QuietRange: 1200,
    /** The hero's HP share less the clear's share lost must stay at this or more, and the clear may not cost more than `MaxLoss` of max HP. */
    StartHP: 0.4,
    MaxLoss: 0.3,
    /** A clear that would still hold the camp's box this many seconds before the minute mark is not begun: neutrals or a hero in the box
     *  at the mark stop the spawn (cycsmoke: a clear ended at 7:00.3 and the camp stayed empty to 8:00). */
    MarkMargin: 3,
    /** Under this HP share a running trip ends (`hp`), and a clear whose rest is projected to end under it is left (`guard`). */
    LeaveHP: 0.35,
    /**
     * fitted (oha-camp-chain, scratch chain/lanefit.js over prc1 and prc1d's draws by hero-game): the hero loses this share of its lane rate
     * for each second a camp keeps it away beyond going back now. On prc1 the charge on drawn goes averages 1.02 lane last hits against 1.02
     * lost over 60 s (1.09 against 1.18 over 120 s); on prc1d 0.61 against -0.12 (60 s; too few draws to resolve). A re-entry lag and a
     * smaller share inside the wave gap (no forecast creep dying while away) fitted worse. The draws' absences were under about 35 s: the
     * share holds for the absence's first `LaneLong` seconds, counted from when the hero left its lane.
     */
    LaneShare: 0.4,
    /** Prior, not fitted (oha-camp-chain round 1): past one wave gap from leaving its lane the hero loses `LaneShareLong` of its lane rate. */
    LaneLong: 30,
    LaneShareLong: 1.0,
    /** Seconds of the hero's lane time its lane rate is over (the fit's window). */
    LaneWindow: 120,
    /** Under this many seconds of lane time the rate is not read and the lane charge is 0. */
    LaneMin: 10,
    /** A gap between the hero's lane samples longer than this (dead, or the row not asked) adds no lane time. */
    LaneGap: 10,
    /** Gold a hit point is worth (a salve's or a tango set's price over what it heals). */
    HPGold: 0.25,
    /** The hero's regeneration over this many seconds is free: HP it has back before it is needed costs nothing. */
    FreeRegen: 60,
    /** Net gold the take must clear to go. */
    MinNet: 15,
    /** The walk's seconds over the straight line's (cycsmoke: seven walks to the first neutral in range took 0.8 to 1.05 of it; the way back is not measured). */
    WalkFactor: 1.1,
    /** The forecast is asked at most this far ahead (s); it is logged beside the price, which no longer reads it. */
    Horizon: 60,
    /** A backstop on the whole chain (from the hero leaving its lane to this leg's walk back to the lane's front, a four-camp chain fits):
     *  the lane charge prices the seconds (`why=far`). */
    MaxAway: 120,
    /** One slot, one line: the lane's waves are this far apart. */
    Slot: 30,
    /** Seconds between a hero's reads. */
    Every: 1,
    /** A read older than this is not offered. */
    Stale: 2.5,
    /** On the walk in, the camp's origin in sight with no neutral in its box for this long ends the trip (`empty`). */
    EmptyFor: 0.6,
    /** Within this of the camp's centre the hero's look is the camp's record. */
    Near: 600,
    /** The backstop: the clear may take this many times its plan, and at least `LateMin` s more than it, before the trip ends `late`. */
    LateMul: 2,
    LateMin: 12,
    /** `Ours.CampDraw` (test only): the share of slots the row would go in that it goes (the rest are skipped). */
    DrawGo: 0.5,
};

/** The modes a trip starts from: the hero is at its lane or farming, and nothing else has it. */
const START_MODES: Record<number, boolean> = {
    [BotMode.Laning]: true,
    [BotMode.Farm]: true,
    [BotMode.PushTowerTop]: true,
    [BotMode.PushTowerMid]: true,
    [BotMode.PushTowerBot]: true,
};

/** One lane wave is 3 melee and a ranged creep (lane_push WaveAt): the gold of a creep the forecast has dying, whose kind it does not give. */
const WAVE_GOLD = (3 * CreepGold.m + CreepGold.r) / 4;

export interface Missed {
    /** Their lane creeps the forecast has dying within the horizon. */
    n: number;
    gold: number;
    /** The forecast gave an answer. */
    fc: boolean;
    /** The horizon asked for. */
    hz: number;
}

export interface Inputs {
    /** Neutrals the camp holds, by the record or the look. */
    n: number;
    /** Straight line from the hero to the camp's box centre, and from there to the lane's front. */
    dist: number;
    back: number;
    /** Enemy lane creeps within `QuietRange` of the hero. */
    creeps: number;
    /** The hero's mode is one a trip starts from (`START_MODES`). */
    modeOk: boolean;
    /** Seconds to the next minute mark (the neutral spawn). */
    toMark: number;
    hpShare: number;
    maxHP: number;
    /** HP a second. */
    regen: number;
    moveSpeed: number;
    planSecs: number;
    planHP: number;
    /** Gold of one neutral of the camp's type. */
    gold: number;
    /** The hero's lane last hits a second of lane time (`LaneRate`), and the straight line from it to its lane's front now. */
    laneRate: number;
    backNow: number;
    /** The hero left this camp on the guard or the HP bar and its HP is not yet back to its share at that leg's start. */
    left: boolean;
    /** Seconds since the chain left its lane (0 at a first leg). */
    gone: number;
}

export interface Verdict {
    /** `ok`, else the first failing part: `mode`, `empty`, `left`, `far`, `hp`, `price`, `mark`, `quiet`. */
    why: string;
    /** Every part but the wait passes: the trip is wanted, and waits only for the minute mark (`mark`) or for the wave to die (`quiet`). */
    want: boolean;
    go: boolean;
    walk: number;
    away: number;
    /** Seconds the camp keeps the hero from its lane beyond going back now, and the lane gold charged for them: `chA` within `LaneLong` of
     *  leaving its lane, `chB` past it. */
    absent: number;
    charge: number;
    chA: number;
    chB: number;
    /** The forecast's creeps dying in the lane within `away` (logged; not in the price). */
    missed: Missed;
    pay: number;
    hpGold: number;
    /** Pay less the lane charge less the HP term: the camp against going back now. Camps are ranked by it. */
    net: number;
}

/** Seconds away: the walk there, the clear, the walk to the lane's front. */
export function Away(dist: number, back: number, moveSpeed: number, planSecs: number, s: typeof SETTINGS = SETTINGS): number {
    return ((dist + back) * s.WalkFactor) / math.max(moveSpeed, 1) + planSecs;
}

/**
 * Lane gold charged for an absence from `from` to `to` seconds after the hero left its lane: `LaneShare` of the lane rate up to `LaneLong`,
 * `LaneShareLong` after it.
 */
export function LaneCharge(rate: number, from: number, to: number, s: typeof SETTINGS = SETTINGS): LuaMultiReturn<[number, number]> {
    const cut = s.LaneLong;
    const early = math.max(0, math.min(to, cut) - math.min(from, cut));
    const late = math.max(0, to - math.max(from, cut));
    return $multi(rate * s.LaneShare * early * WAVE_GOLD, rate * s.LaneShareLong * late * WAVE_GOLD);
}

/**
 * The rule for one camp, the same for a first leg and a continuation: the camp's pay less the HP price less the lane gold the hero misses in
 * the seconds the camp keeps it away beyond walking back now. `missedIn(away)` is the forecast's creeps dying in the hero's lane within
 * `away` seconds, logged beside the price.
 */
export function Rule(i: Inputs, missedIn: (away: number) => Missed, s: typeof SETTINGS = SETTINGS): Verdict {
    const speed = math.max(i.moveSpeed, 1);
    const walk = (i.dist * s.WalkFactor) / speed;
    const away = Away(i.dist, i.back, i.moveSpeed, i.planSecs, s);
    const backWalk = (i.backNow * s.WalkFactor) / speed;
    const absent = math.max(0, away - backWalk);
    const [chA, chB] = LaneCharge(i.laneRate, i.gone + backWalk, i.gone + backWalk + absent, s);
    const charge = chA + chB;
    const missed = missedIn(away);
    const pay = i.n * i.gold;
    const hpGold = s.HPGold * math.max(0, i.planHP * i.maxHP - i.regen * s.FreeRegen);
    const net = pay - charge - hpGold;
    // The hero arrives before the mark and the box would not be free of it and the neutrals by the mark.
    const overMark = walk < i.toMark && walk + i.planSecs + s.MarkMargin > i.toMark;
    let why = "ok";
    if (!i.modeOk) why = "mode";
    else if (i.n < s.MinN) why = "empty";
    else if (i.left) why = "left";
    else if (i.gone + away > s.MaxAway) why = "far";
    else if (i.planHP > s.MaxLoss || i.hpShare - i.planHP < s.StartHP) why = "hp";
    else if (net < s.MinNet) why = "price";
    else if (overMark) why = "mark";
    else if (i.creeps > 0) why = "quiet";
    return { why, want: WAITS[why] === true || why === "ok", go: why === "ok", walk, away, absent, charge, chA, chB, missed, pay, hpGold, net };
}

/** The answers of a trip that is wanted and only waits. */
const WAITS: Record<string, boolean> = { mark: true, quiet: true };

/** How near a verdict came to a go: a slot keeps its highest, and among camps the highest is the one logged. */
const REACHED: Record<string, number> = { mode: 0, empty: 2, left: 2.5, far: 3, hp: 4, price: 5, mark: 6, quiet: 7, ok: 8 };

/** Whether verdict `a` is the better answer than `b`: the one that came nearer a go, then the higher net. */
export function Better(a: Verdict, b: Verdict): boolean {
    const ra = REACHED[a.why];
    const rb = REACHED[b.why];
    return ra !== rb ? ra > rb : a.net > b.net;
}

/** One camp of a two-camp shadow: its pay less its HP price, its clear's seconds and HP share, and its box centre. */
export interface Leg {
    idx: number;
    x: number;
    y: number;
    value: number;
    secs: number;
    hp: number;
}

export interface Pair {
    a: number;
    b: number;
    absent: number;
    net: number;
}

/**
 * The two-camp shadow (logged; no part of the answer): camp `a` then camp `b`, priced as one absence against going back now. `dist` is the
 * hero to `a`, `back` `b` to the lane's front. Undefined when either clear breaks the rule's HP test, the second from
 * the HP the first leaves.
 */
export function PairNet(a: Leg, b: Leg, dist: number, back: number, i: Inputs, s: typeof SETTINGS = SETTINGS): Pair | undefined {
    if (a.hp > s.MaxLoss || b.hp > s.MaxLoss || i.hpShare - a.hp - b.hp < s.StartHP) return undefined;
    const speed = math.max(i.moveSpeed, 1);
    const ab = math.sqrt((a.x - b.x) ** 2 + (a.y - b.y) ** 2);
    const away = ((dist + ab + back) * s.WalkFactor) / speed + a.secs + b.secs;
    const backWalk = (i.backNow * s.WalkFactor) / speed;
    const absent = math.max(0, away - backWalk);
    const [chA, chB] = LaneCharge(i.laneRate, i.gone + backWalk, i.gone + backWalk + absent, s);
    return { a: a.idx, b: b.idx, absent, net: a.value + b.value - chA - chB };
}

/** Lead creeps this close along the path are in contact. */
const CONTACT = 250;

/**
 * Seconds from `after` (seconds past the run's first sample) until the two waves are in contact in `samples`: positive when the next
 * contact begins later, negative when they are already in contact then (back to that contact's first sample), undefined when the run
 * holds none from `after`.
 */
export function WaveMeet(samples: LanePush.Sample[], after: number): number | undefined {
    if (samples.length === 0) return undefined;
    const t0 = samples[0].t;
    let start: number | undefined;
    for (const smp of samples) {
        const a = smp.front[2];
        const b = smp.front[3];
        const on = a !== undefined && b !== undefined && math.abs(a - b) <= CONTACT;
        const rel = smp.t - t0;
        if (!on) {
            start = undefined;
            continue;
        }
        start ??= rel;
        if (rel >= after) return start - after;
    }
    return undefined;
}

/** A hero's lane record: lane time is seconds alive and on no trip of this row; lane last hits the last hits gained in it. */
interface LaneTrack {
    t: number;
    lhRaw: number;
    lt: number;
    lh: number;
    /** About one sample a lane second, the oldest `LaneWindow` lane seconds back. */
    ring: { lt: number; lh: number }[];
}

const lanes: Record<number, LaneTrack | undefined> = {};

/**
 * Each round the row is asked. A higher row holding the hero (the creep row's swing) skips rounds, so a gap's last hits count and its
 * seconds do too, up to `LaneGap`.
 */
function noteLane(bot: Unit, now: number, onTrip: boolean): void {
    if (now < 0) return;
    const pid = bot.GetPlayerID();
    const lhRaw = bot.GetLastHits();
    const k = lanes[pid];
    if (k === undefined) {
        lanes[pid] = { t: now, lhRaw, lt: 0, lh: 0, ring: [{ lt: 0, lh: 0 }] };
        return;
    }
    const dt = now - k.t;
    const dlh = lhRaw - k.lhRaw;
    k.t = now;
    k.lhRaw = lhRaw;
    if (onTrip || !bot.IsAlive()) return;
    if (dt > 0 && dt <= SETTINGS.LaneGap) k.lt += dt;
    k.lh += math.max(0, dlh);
    if (k.lt - k.ring[k.ring.length - 1].lt >= 1) {
        k.ring.push({ lt: k.lt, lh: k.lh });
        while (k.ring.length > 2 && k.lt - k.ring[1].lt >= SETTINGS.LaneWindow) k.ring.shift();
    }
}

/** The hero's lane last hits a second over its last `LaneWindow` seconds of lane time, and those seconds; 0 under `LaneMin`. */
export function LaneRate(pid: number): { rate: number; secs: number } {
    const k = lanes[pid];
    if (k === undefined) return { rate: 0, secs: 0 };
    const o = k.ring[0];
    const secs = k.lt - o.lt;
    return { rate: secs >= SETTINGS.LaneMin ? (k.lh - o.lh) / secs : 0, secs };
}

type PlanUsed = CampPrice.PlanUsed;

/** One answer: the best camp at a read, with everything its line carries. */
interface Read {
    at: number;
    key: string;
    slot: number;
    c: CampRead.CampAt;
    known: CampRead.CampKnown;
    n: number;
    plan: PlanUsed;
    i: Inputs;
    v: Verdict;
    /** Camps priced at the read. */
    camps: number;
    mode: number;
    lvl: number;
    /** The hero's mana at the read (the factors' casts-on or casts-off set is chosen by it). */
    mp: number;
    /** The leg this read would begin (1 a first leg) and, for a continuation, its chain's id (the first leg's attempt id). */
    leg: number;
    chain?: number;
    done?: number[];
    since?: number;
    /** The hero's lane rate's seconds of lane time, and where it stood. */
    lsec: number;
    x: number;
    y: number;
    /** The best two-camp shadow from where the hero stood (`PairNet`). */
    pair?: Pair;
}

/** A chain waiting on its next leg: the leg's end asked the row again from where the hero stands. */
interface Cont {
    key: string;
    chain: number;
    leg: number;
    /** The chain's camps so far: a camp whose leg ended `empty` can still look full to the record, and would be taken again. */
    done: number[];
    /** Game second the chain's first leg left. */
    since: number;
}

/** A slot's reads counted: how many gave each answer, how many found the wave dead, and of those the one nearest a go. */
interface Tally {
    counts: Record<string, number>;
    dead: number;
    deadBest?: Read;
}

/** A hero's reads: the latest, the open slot's best and tally, and the last slot's until its line is written. */
interface Memo {
    readAt: number;
    key?: string;
    cur?: Read;
    best?: Read;
    tally: Tally;
    prev?: Read;
    prevTally?: Tally;
    /** `Ours.CampDraw`: the slot drawn and its draw (`go` or `skip`), made once at the slot's first go. */
    drawKey?: string;
    draw?: string;
    /** The chain's next leg, asked once at the last leg's end (`contRead`, with its own draw); no lane slot is read meanwhile. */
    cont?: Cont;
    contRead?: Read;
    contDraw?: string;
    /** The lane slot a chain ended in: no first leg in it (the hero is on its way back). */
    blockKey?: string;
    /** Camps the hero left on the guard or the HP bar, by spawner index: not offered until its HP share is back to this. */
    left: Record<number, number | undefined>;
}

interface Trip {
    aid?: number;
    r: Read;
    left: number;
    host: number;
    deadline: number;
    label?: string;
    phase?: string;
    hp0: number;
    mp0: number;
    lh0: number;
    hpMin: number;
    /** The most neutrals seen in the camp's box. */
    maxN: number;
    engagedAt?: number;
    /** HP share at the engage, mana at the last look from it, and the camp's neutrals then with the model's answer for them. */
    hpE?: number;
    mpLast?: number;
    /** Mana spent since the engage: the sum of its drops between looks (regen at full mana is not a spend). */
    mpSpent: number;
    eng?: { units: Unit[]; model: CampClear.Model };
    /** The engage's neutrals alive at the last look: one fewer is a death, at which the guard is asked. */
    aliveN?: number;
    /** The guard's projected HP share for the rest of the clear when it left. */
    guardOut?: number;
    emptySince?: number;
    /** The chain's id (the first leg's attempt id) and this leg's number. */
    chain?: number;
    leg: number;
}

const memos: Record<number, Memo | undefined> = {};
const running: Record<number, Trip | undefined> = {};

export function ResetCache(): void {
    for (const t of [memos, running, lanes] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
    CampPrice.ResetCache();
}

function memoOf(pid: number): Memo {
    let m = memos[pid];
    if (m === undefined) {
        m = { readAt: -math.huge, tally: { counts: {}, dead: 0 }, left: {} };
        memos[pid] = m;
    }
    return m;
}

export type Hold = "hard" | "soft";

/** The trip's phases and the hold of each (ARCHITECTURE rule 8): the walk and the clear, both hard, so only stock's retreat takes the hero. */
export const PHASES: Record<string, Hold> = { go: "hard", farm: "hard" };

function holdOf(phase: string | undefined): Hold {
    return (phase !== undefined ? PHASES[phase] : undefined) ?? "hard";
}

function r1(x: number): number {
    return math.floor(x * 10 + 0.5) / 10;
}

function r2(x: number): number {
    return math.floor(x * 100 + 0.5) / 100;
}

function hpShare(bot: Unit): number {
    return bot.GetHealth() / math.max(bot.GetMaxHealth(), 1);
}

function manaShare(bot: Unit): number {
    return bot.GetMana() / math.max(bot.GetMaxMana(), 1);
}

function slotOf(now: number): number {
    return math.floor(now / SETTINGS.Slot) * SETTINGS.Slot;
}

/** The creeps `samples` (one run of the lane's forecast) has dying within `away`, read at the last second it holds that fits. */
function missedIn(samples: LanePush.Sample[] | undefined, team: number, away: number): Missed {
    const hz = math.min(away, SETTINGS.Horizon);
    if (samples === undefined || samples.length === 0) return { n: 0, gold: 0, fc: false, hz };
    let pick = samples[0];
    for (const smp of samples) {
        if (smp.t - samples[0].t > hz) break;
        pick = smp;
    }
    const n = pick.dead[team === 2 ? 3 : 2] ?? 0;
    return { n, gold: n * WAVE_GOLD, fc: true, hz };
}

/** The clear's plan for `n` neutrals (CampPrice.PlanFor). */
function planFor(bot: Unit, spawner: Camps.Spawner, n: number): PlanUsed {
    return CampPrice.PlanFor(bot, spawner, n, math.max(0, n / CampRead.SETTINGS.SetSize[spawner.type] - 1));
}

/**
 * One read for a core: every camp in reach (own side `Reach`, other side `MaxDist`) priced, the best answer kept. Undefined when the hero
 * is in no state to be asked (dead, held by a drill) or no camp is in reach: no opportunity, so no line. The record is peeked; an untouched camp in sight is kept as its
 * make-up for the take's later prices in fog (CampClear.NoteMakeUp), which is all it writes. A continuation (`cont`) prices no camp its
 * chain has taken.
 */
function read(bot: Unit, reads: Reads, now: number, m: Memo, cont?: Cont): Read | undefined {
    if (!bot.IsAlive() || Drill.Held(bot)) return undefined;
    const at = bot.GetLocation();
    const camps = reads.camp.InReach(at, SETTINGS.Reach);
    if (camps.length === 0) return undefined;
    const pid = bot.GetPlayerID();
    const team = bot.GetTeam();
    const lane = bot.GetAssignedLane();
    const front = GetLaneFrontLocation(team, lane, 0);
    const backNow = math.sqrt((at.x - front.x) ** 2 + (at.y - front.y) ** 2);
    const lr = LaneRate(pid);
    const maxHP = bot.GetMaxHealth();
    const hp = hpShare(bot);
    const speed = bot.GetCurrentMovementSpeed();
    const mode = bot.GetActiveMode();
    let creeps = 0;
    for (const c of bot.GetNearbyLaneCreeps(SETTINGS.QuietRange, true) ?? []) if (c.IsAlive()) creeps++;
    const priced: { c: CampRead.CampAt; known: CampRead.CampKnown; n: number; plan: PlanUsed; i: Inputs }[] = [];
    let widest = 0;
    for (const c of camps) {
        if (c.spawner.team !== team && c.dist > SETTINGS.MaxDist) continue;
        if (cont !== undefined && cont.done.includes(c.spawner.idx)) continue;
        const leftAt = m.left[c.spawner.idx];
        if (leftAt !== undefined && hp >= leftAt) m.left[c.spawner.idx] = undefined;
        // Another hero of ours is at this camp (a pull, a stack, a take).
        let taken = false;
        for (const cl of reads.claims.ClaimsOn(`camp:${c.spawner.idx}`)) if (cl.pid !== pid) taken = true;
        if (taken) continue;
        const known = reads.camp.Peek(c.spawner);
        const look = reads.camp.CampStateOf(c.spawner);
        CampClear.NoteMakeUp(team, c.spawner);
        // The camp's origin in sight and nothing in its box: empty now, whatever the record's rules added.
        const n = look.vis && look.n === 0 ? 0 : math.max(known.n, look.n);
        const plan = planFor(bot, c.spawner, n);
        const centre = Camps.BoxCenter(c.spawner);
        const i: Inputs = {
            n,
            dist: c.dist,
            back: math.sqrt((centre.x - front.x) ** 2 + (centre.y - front.y) ** 2),
            creeps,
            modeOk: START_MODES[mode] === true,
            toMark: 60 - (now % 60),
            hpShare: hp,
            maxHP,
            regen: bot.GetHealthRegen(),
            moveSpeed: speed,
            planSecs: plan.secs,
            planHP: plan.hp,
            gold: NeutralGold[c.spawner.type],
            laneRate: lr.rate,
            backNow,
            left: m.left[c.spawner.idx] !== undefined,
            gone: cont !== undefined ? now - cont.since : 0,
        };
        widest = math.max(widest, Away(i.dist, i.back, speed, plan.secs));
        priced.push({ c, known, n, plan, i });
    }
    if (priced.length === 0) return undefined;
    // One run at the widest away; each camp reads its own second of it.
    const [samples] = LanePush.Forecast(team, lane, math.min(widest, SETTINGS.Horizon));
    let best: Read | undefined;
    const key = cont !== undefined ? cont.key : `${slotOf(now)}`;
    const slot = cont !== undefined ? r1(now) : slotOf(now);
    for (const p of priced) {
        const v = Rule(p.i, (away) => missedIn(samples, team, away));
        if (best === undefined || Better(v, best.v)) {
            best = {
                at: now,
                key,
                slot,
                c: p.c,
                known: p.known,
                n: p.n,
                plan: p.plan,
                i: p.i,
                v,
                camps: priced.length,
                mode,
                lvl: bot.GetLevel(),
                mp: bot.GetMana(),
                leg: cont !== undefined ? cont.leg : 1,
                chain: cont?.chain,
                done: cont?.done,
                since: cont?.since,
                lsec: lr.secs,
                x: at.x,
                y: at.y,
            };
        }
    }
    if (best !== undefined) best.pair = bestPair(bot, reads, priced, team, front, best.i);
    return best;
}

function hpGoldOf(planHP: number, i: Inputs): number {
    return SETTINGS.HPGold * math.max(0, planHP * i.maxHP - i.regen * SETTINGS.FreeRegen);
}

/**
 * The best pair over the read's camps as first camps and, as second, any camp in reach of the first as a continuation would see it (the
 * hero's side within `Reach`, the other within `MaxDist`). `i` is the read's best camp's inputs, for the hero's own terms.
 */
function bestPair(bot: Unit, reads: Reads, priced: { c: CampRead.CampAt; n: number; plan: PlanUsed; i: Inputs }[], team: number, front: Vector, i: Inputs): Pair | undefined {
    const pid = bot.GetPlayerID();
    const legs: Record<number, Leg | false> = {};
    const legOf = (sp: Camps.Spawner, n: number, plan: PlanUsed, left: boolean): Leg | false => {
        if (n < SETTINGS.MinN || left) return false;
        const c = Camps.BoxCenter(sp);
        return { idx: sp.idx, x: c.x, y: c.y, value: n * NeutralGold[sp.type] - hpGoldOf(plan.hp, i), secs: plan.secs, hp: plan.hp };
    };
    for (const p of priced) legs[p.c.spawner.idx] = legOf(p.c.spawner, p.n, p.plan, p.i.left);
    let best: Pair | undefined;
    for (const p of priced) {
        const a = legs[p.c.spawner.idx];
        if (a === false || a === undefined) continue;
        const centre = Camps.BoxCenter(p.c.spawner);
        for (const q of reads.camp.InReach(centre, SETTINGS.Reach)) {
            const sp = q.spawner;
            if (sp.idx === a.idx || (sp.team !== team && q.dist > SETTINGS.MaxDist)) continue;
            let b = legs[sp.idx];
            if (b === undefined) {
                let taken = false;
                for (const cl of reads.claims.ClaimsOn(`camp:${sp.idx}`)) if (cl.pid !== pid) taken = true;
                const look = reads.camp.CampStateOf(sp);
                const n = taken ? 0 : look.vis && look.n === 0 ? 0 : math.max(reads.camp.Peek(sp).n, look.n);
                b = n > 0 ? legOf(sp, n, planFor(bot, sp, n), memoOf(pid).left[sp.idx] !== undefined) : false;
                legs[sp.idx] = b;
            }
            if (b === false) continue;
            const back = math.sqrt((b.x - front.x) ** 2 + (b.y - front.y) ** 2);
            const pr = PairNet(a, b, p.c.dist, back, i);
            if (pr !== undefined && (best === undefined || pr.net > best.net)) best = pr;
        }
    }
    return best;
}

/** A tally's counts as `why:n` pairs, the answers in the rule's order. */
function countsOf(t: Tally): string {
    const parts: string[] = [];
    for (const why of ["mode", "empty", "left", "far", "hp", "price", "mark", "quiet", "ok"]) if (t.counts[why] !== undefined) parts.push(`${why}:${t.counts[why]}`);
    return parts.join(",");
}

/** The slot's decision line for the decider to write (`Decider.Line`), with the slot's tally so far and its draw. `close`, `late`, `hold`: as the decider reads them. */
function lineOf(r: Read, t: Tally | undefined, draw: string | undefined, close?: string, late?: boolean, hold?: string): Decider.Line {
    const { c, i, v, plan, known } = r;
    const d = t?.deadBest;
    const f = plan.f;
    return { kind: NAME, key: r.key, slot: r.slot, want: v.want, close, late, hold, fields: [
        ["ctwhy", v.why],
        ["ctreads", t !== undefined ? countsOf(t) : undefined],
        ["ctdead", t?.dead],
        ["ctdwhy", d?.v.why],
        ["ctdnet", d !== undefined ? math.floor(d.v.net + 0.5) : undefined],
        ["ctdmn", d?.v.missed.n],
        ["ctidx", c.spawner.idx],
        ["cttype", c.spawner.type],
        ["ctteam", c.spawner.team],
        ["ctcamps", r.camps],
        ["ctdist", math.floor(c.dist + 0.5)],
        ["ctback", math.floor(i.back + 0.5)],
        ["ctn", r.n],
        ["ctsrc", known.src],
        ["ctage", known.age],
        ["ctsecs", r1(plan.secs)],
        ["ctphp", r2(plan.hp)],
        ["ctpath", plan.path],
        ["ctpn", plan.count],
        ["ctmsecs", r1(plan.msecs)],
        ["ctmhp", r2(plan.mhp)],
        ["ctbase", plan.base],
        ["ctfs", r2(f.fs)],
        ["ctfh", f.fh !== undefined ? r2(f.fh) : undefined],
        ["ctfn", f.n],
        ["ctfnh", f.nh],
        ["ctcset", f.set],
        ["ctmp", math.floor(r.mp + 0.5)],
        ["ctspend", f.spend !== undefined ? math.floor(f.spend + 0.5) : undefined],
        ["ctdraw", draw],
        ["ctwalk", r1(v.walk)],
        ["ctaway", r1(v.away)],
        ["ctgold", i.gold],
        ["ctpay", math.floor(v.pay + 0.5)],
        ["ctmn", v.missed.n],
        ["ctmg", math.floor(v.missed.gold + 0.5)],
        ["ctfc", v.missed.fc ? 1 : 0],
        ["cthz", r1(v.missed.hz)],
        ["cthpg", math.floor(v.hpGold + 0.5)],
        ["ctnet", math.floor(v.net + 0.5)],
        ["cthp", r2(i.hpShare)],
        ["ctq", i.creeps],
        ["ctmode", HDebug.ModeName(r.mode)],
        ["ctlvl", r.lvl],
        ["ctat", r1(r.at)],
        ["ctleg", r.leg],
        ["ctchain", r.chain],
        ["ctlr", r2(i.laneRate * 60)],
        ["ctlsec", math.floor(r.lsec + 0.5)],
        ["ctbn", math.floor(i.backNow + 0.5)],
        ["ctabs", r1(v.absent)],
        ["ctlc", math.floor(v.charge + 0.5)],
        ["ctlca", math.floor(v.chA + 0.5)],
        ["ctlcb", math.floor(v.chB + 0.5)],
        ["ctgone", r1(i.gone)],
        ["ctx", math.floor(r.x + 0.5)],
        ["cty", math.floor(r.y + 0.5)],
        ["ct2net", r.pair !== undefined ? math.floor(r.pair.net + 0.5) : undefined],
        ["ct2a", r.pair?.a],
        ["ct2b", r.pair?.b],
        ["ct2abs", r.pair !== undefined ? r1(r.pair.absent) : undefined],
        ["ct2x", pairSays(r)],
    ] };
}

/** `pair` when the best pair clears `MinNet` and the one-camp best does not, `one` the reverse, else nothing. */
function pairSays(r: Read): string | undefined {
    const two = r.pair !== undefined && r.pair.net >= SETTINGS.MinNet;
    const one = r.v.net >= SETTINGS.MinNet;
    return two && !one ? "pair" : one && !two ? "one" : undefined;
}

function jobLine(bot: Unit, t: Trip, phase: string, why: string, cut?: string): void {
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", NAME],
        ["aid", t.aid],
        ["phase", phase],
        ["tgt", phase === "start" ? `camp:${t.r.c.spawner.idx}` : undefined],
        ["why", why],
        ["host", t.host],
        ["cut", cut],
        ["hp", cut === "retreat" ? r2(hpShare(bot)) : undefined],
    ]);
}

/** Writes the phase line when the trip enters a phase (`ev=job job=camptake phase=<name> hold=<hard|soft>`). */
function notePhase(bot: Unit, t: Trip): void {
    if (t.label === undefined || t.label === t.phase) return;
    t.phase = t.label;
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", NAME],
        ["aid", t.aid],
        ["phase", t.label],
        ["hold", holdOf(t.label)],
    ]);
}

/** What took the hero from a trip the engine ended because the host mode lost it: `retreat` (the decider let go, or the retreat mode holds it), else the mode that does. */
function cutBy(bot: Unit, r: Lib.Result): string | undefined {
    if (r.success || r.reason !== "preempted") return undefined;
    if (Decider.LetGo(bot) || bot.GetActiveMode() === BotMode.Retreat) return "retreat";
    return HDebug.ModeName(bot.GetActiveMode());
}

/** The trip's end from a closed set: `cleared`, `empty`, `hp`, `guard`, `late`, `cut`, `dead`; anything else as the engine names it. */
export function EndOf(r: Lib.Result): string {
    if (r.success) return r.message ?? "ok";
    if (r.reason === "interrupted" && (r.message === "hp" || r.message === "guard")) return r.message;
    if (r.reason === "timeout") return "late";
    if (r.reason === "cancelled" && r.message === "empty") return "empty";
    if (r.reason === "preempted") return "cut";
    if (r.reason === "dead") return "dead";
    return `${r.reason}${r.message !== undefined ? ":" + r.message : ""}`;
}

/** The camp as the hero standing at it sees it becomes its record. */
function sight(bot: Unit, t: Trip): CampRead.CampState {
    const sp = t.r.c.spawner;
    const look = CampRead.CampStateOf(sp);
    t.maxN = math.max(t.maxN, look.n);
    CampRead.NoteSighting(sp, look, bot.IsAlive() && GetUnitToLocationDistance(bot, Camps.BoxCenter(sp)) <= SETTINGS.Near);
    return look;
}

/** The ends a clear is measured on: the hero fought the camp to the end or left it on its own HP read. */
const LEARNS: Record<string, boolean> = { cleared: true, hp: true, guard: true, late: true };

function finish(bot: Unit, t: Trip, end: Lib.Result): void {
    const pid = bot.GetPlayerID();
    running[pid] = undefined;
    const why = EndOf(end);
    const now = DotaTime();
    jobLine(bot, t, "end", why, cutBy(bot, end));
    pcall(sight, bot, t);
    const kills = bot.GetLastHits() - t.lh0;
    const clear = t.engagedAt !== undefined ? now - t.engagedAt : undefined;
    const hpNow = hpShare(bot);
    const maxHP = math.max(bot.GetMaxHealth(), 1);
    const eng = t.eng;
    let share: number | undefined;
    let gross: number | undefined;
    let spend: number | undefined;
    let learned: { fs: number; fh: number; casts: boolean } | undefined;
    if (eng !== undefined && clear !== undefined && t.hpE !== undefined && t.mpLast !== undefined && eng.model.pool > 0) {
        const left = why === "cleared" ? 0 : CampClear.PoolOf(eng.units);
        share = (eng.model.pool - left) / eng.model.pool;
        gross = math.max(0, t.hpE - hpNow) + (bot.GetHealthRegen() * clear) / maxHP;
        spend = t.mpSpent + math.max(0, t.mpLast - bot.GetMana());
        // A neutral out of the engage's sight (fog, a tree line) fought later: the clear is not of the neutrals the model priced.
        const whole = math.max(t.maxN, kills) <= eng.model.n;
        if (LEARNS[why] === true && whole) {
            learned = CampPrice.Learn(pid, { type: t.r.c.spawner.type, msecs: eng.model.secs, mgross: eng.model.gross, secs: clear, gross, share, spend });
        }
    }
    const { r } = t;
    const f = r.plan.f;
    const [bsec, wv] = waveReturn(bot);
    Telemetry.Event("camp_trip", [
        ["pid", pid],
        ["aid", t.aid],
        ["pos", LaneConfig.PositionOf(bot)],
        ["lane", bot.GetAssignedLane()],
        ["camp", r.c.spawner.idx],
        ["type", r.c.spawner.type],
        ["res", end.success ? "ok" : "fail"],
        ["why", why],
        ["n0", t.maxN],
        ["kills", kills],
        ["left", r1(t.left)],
        ["walk", t.engagedAt !== undefined ? r1(t.engagedAt - t.left) : undefined],
        ["clear", clear !== undefined ? r1(clear) : undefined],
        ["away", r1(now - t.left)],
        ["hp0", r2(t.hp0)],
        ["hpe", t.hpE !== undefined ? r2(t.hpE) : undefined],
        ["hp1", r2(hpNow)],
        ["hpmin", r2(t.hpMin)],
        ["mp0", r2(t.mp0)],
        ["mp1", r2(manaShare(bot))],
        ["lvl", bot.GetLevel()],
        ["psecs", r1(r.plan.secs)],
        ["pphp", r2(r.plan.hp)],
        ["ppath", r.plan.path],
        ["paway", r1(r.v.away)],
        ["pnet", math.floor(r.v.net + 0.5)],
        ["pmsecs", r1(r.plan.msecs)],
        ["pmhp", r2(r.plan.mhp)],
        ["pbase", r.plan.base],
        ["fs", r2(f.fs)],
        ["fh", f.fh !== undefined ? r2(f.fh) : undefined],
        ["fn", f.n],
        ["fnh", f.nh],
        ["cset", f.set],
        ["nm", eng?.model.n],
        ["pool", eng !== undefined ? math.floor(eng.model.pool + 0.5) : undefined],
        ["ndps", eng !== undefined ? r1(eng.model.dps) : undefined],
        ["msecs", eng !== undefined ? r1(eng.model.secs) : undefined],
        ["mhp", eng !== undefined ? r2(eng.model.hp) : undefined],
        ["mgross", eng !== undefined ? r2(eng.model.gross) : undefined],
        ["kshare", share !== undefined ? r2(share) : undefined],
        ["gross", gross !== undefined ? r2(gross) : undefined],
        ["spend", spend !== undefined ? math.floor(spend + 0.5) : undefined],
        ["cast", learned !== undefined ? (learned.casts ? 1 : 0) : undefined],
        ["cfs", learned !== undefined ? r2(learned.fs) : undefined],
        ["cfh", learned !== undefined ? r2(learned.fh) : undefined],
        ["gproj", t.guardOut !== undefined ? r2(t.guardOut) : undefined],
        ["chain", t.chain],
        ["leg", t.leg],
        ["lr", r2(r.i.laneRate * 60)],
        ["lsec", math.floor(r.lsec + 0.5)],
        ["lc", math.floor(r.v.charge + 0.5)],
        ["lca", math.floor(r.v.chA + 0.5)],
        ["lcb", math.floor(r.v.chB + 0.5)],
        ["gone", r1(r.i.gone)],
        ["abs", r1(r.v.absent)],
        ["bn", math.floor(r.i.backNow + 0.5)],
        ["x0", math.floor(r.x + 0.5)],
        ["y0", math.floor(r.y + 0.5)],
        ["bsec", bsec !== undefined ? r1(bsec) : undefined],
        ["wv", wv !== undefined ? r1(wv) : undefined],
    ]);
    chainOn(bot, t, why, now);
}

/** Seconds the walk from here to the lane's front takes, and the lane forecast's `WaveMeet` from the hero's arrival there. */
function waveReturn(bot: Unit): LuaMultiReturn<[number | undefined, number | undefined]> {
    if (!bot.IsAlive()) return $multi(undefined, undefined);
    const lane = bot.GetAssignedLane();
    const front = GetLaneFrontLocation(bot.GetTeam(), lane, 0);
    const back = (GetUnitToLocationDistance(bot, front) * SETTINGS.WalkFactor) / math.max(bot.GetCurrentMovementSpeed(), 1);
    const [samples] = LanePush.Forecast(bot.GetTeam(), lane, back + GameRules.WAVE_EVERY + 5);
    return $multi(back, samples !== undefined ? WaveMeet(samples, back) : undefined);
}

/** The ends after which the row is asked again at once from where the hero stands: the camp was cleared or found empty. */
const CONTINUES: Record<string, boolean> = { cleared: true, empty: true };

/**
 * After a leg: a cleared or empty end asks the row again at the next round (the continuation's read is the next `rowTick`), which takes
 * no camp the chain has taken; any other end closes the chain, and a guard or HP end keeps its camp from the hero until its HP is back to
 * the share it began the leg at.
 */
function chainOn(bot: Unit, t: Trip, why: string, now: number): void {
    const m = memoOf(bot.GetPlayerID());
    m.contRead = undefined;
    m.contDraw = undefined;
    if (why === "guard" || why === "hp") m.left[t.r.c.spawner.idx] = t.hp0;
    if (CONTINUES[why] === true && bot.IsAlive() && t.chain !== undefined) {
        m.cont = { key: `c${t.chain}.${t.leg + 1}`, chain: t.chain, leg: t.leg + 1, done: [...(t.r.done ?? []), t.r.c.spawner.idx], since: t.r.since ?? t.left };
        m.readAt = -math.huge;
        return;
    }
    m.cont = undefined;
    m.blockKey = `${slotOf(now)}`;
}

function* body(bot: Unit, t: Trip, ctx: Lib.Ctx): Lib.TaskBody {
    const sp = t.r.c.spawner;
    const plan: JobVerbs.ClearPlan = {
        at: Camps.BoxCenter(sp),
        deadline: t.deadline,
        onEngage: (now) => {
            t.engagedAt = now;
            t.hpE = hpShare(bot);
            t.mpLast = bot.GetMana();
            CampClear.NoteMakeUp(bot.GetTeam(), sp);
            const eng = CampClear.EngageRead(bot, sp);
            t.eng = eng;
            t.aliveN = eng.units.length;
        },
    };
    const hooks: JobVerbs.JobHooks = {
        label: (l) => {
            ctx.label(l);
            t.label = l;
            // A telemetry error here must not end the trip.
            pcall(notePhase, bot, t);
        },
        urgent: ctx.urgent,
    };
    return yield* Tasks.Jobs()!.clearCamp(bot as unknown as Lib.TaskUnit, plan, hooks);
}

/**
 * The guard, at a death among the engage's neutrals: the rest of the camp is projected to cost what this clear has cost so far per HP of
 * pool killed; a hero that would end under `LeaveHP` leaves, and the task's guard ends the trip `guard`.
 */
function guardAtDeath(bot: Unit, t: Trip): void {
    const eng = t.eng;
    if (eng === undefined || t.hpE === undefined || t.guardOut !== undefined) return;
    let alive = 0;
    for (const u of eng.units) if (!u.IsNull() && u.IsAlive()) alive++;
    const died = alive < (t.aliveN ?? alive);
    t.aliveN = alive;
    if (!died || alive === 0) return;
    const left = CampClear.PoolOf(eng.units);
    const hp = hpShare(bot);
    const rest = CampPrice.RestCost(t.hpE - hp, eng.model.pool - left, left);
    if (rest !== undefined && hp - rest < SETTINGS.LeaveHP) t.guardOut = rest;
}

/** The running trip's upkeep: its lowest HP, the mana it spends, the guard, its look at the camp, and on the walk in the end of a trip to a camp seen empty. */
function track(bot: Unit, t: Trip): void {
    t.hpMin = math.min(t.hpMin, hpShare(bot));
    if (t.mpLast !== undefined) {
        const mp = bot.GetMana();
        t.mpSpent += math.max(0, t.mpLast - mp);
        t.mpLast = mp;
    }
    guardAtDeath(bot, t);
    const look = sight(bot, t);
    if (t.engagedAt !== undefined || !look.vis || look.n > 0) {
        t.emptySince = undefined;
        return;
    }
    const now = DotaTime();
    t.emptySince ??= now;
    if (now - t.emptySince >= SETTINGS.EmptyFor) Tasks.Cancel(bot, "cancelled", "empty");
}

function rowWho(bot: Unit): boolean {
    return bot.IsBot() && TripTable.Does("camp_take", LaneConfig.PositionOf(bot));
}

/**
 * The row's upkeep each decider round, before `wants`: the runner's tick and the running trip's track; else, every `Every` s, the read
 * (`read`) into the hero's memo, which `wants` answers from. Switched off, the read alone, and only with telemetry on (the shadow's line).
 */
function rowTick(bot: Unit, reads: Reads, on: boolean): void {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    noteLane(bot, now, on && running[pid] !== undefined);
    if (on) {
        Tasks.Tick(bot);
        const cur = running[pid];
        if (cur !== undefined) return track(bot, cur);
    } else if (!Telemetry.IsEnabled()) return;
    const m = memoOf(pid);
    if (m.cont !== undefined) return contTick(bot, reads, now, m);
    if (now - m.readAt < SETTINGS.Every) return;
    m.readAt = now;
    const key = `${slotOf(now)}`;
    if (m.key !== key) {
        // The slot that ended without a line gets one (`wants`), from its best answer.
        m.prev = m.best !== undefined && !Decider.Closed(bot, NAME, m.best.key) ? m.best : undefined;
        m.prevTally = m.tally;
        m.key = key;
        m.best = undefined;
        m.tally = { counts: {}, dead: 0 };
    }
    if (m.prev !== undefined && Decider.Closed(bot, NAME, m.prev.key)) m.prev = undefined;
    if (key === m.blockKey) {
        m.cur = undefined;
        return;
    }
    const r = read(bot, reads, now, m);
    m.cur = r;
    if (r === undefined) return;
    if (m.best === undefined || !Better(m.best.v, r.v)) m.best = r;
    const t = m.tally;
    t.counts[r.v.why] = (t.counts[r.v.why] ?? 0) + 1;
    if (r.i.creeps === 0) {
        t.dead++;
        if (t.deadBest === undefined || !Better(t.deadBest.v, r.v)) t.deadBest = r;
    }
    // The judging draw (`Ours.CampDraw`, test only): once a slot, at the first read that would go.
    if (on && r.v.go && m.drawKey !== key && Ours.On("CampDraw")) {
        m.drawKey = key;
        m.draw = RandomFloat(0, 1) < SETTINGS.DrawGo ? "go" : "skip";
    }
}

/**
 * A chain's next leg: one read at the first round after the last leg's end, with its own draw (continue or go back, `Ours.CampDraw`);
 * once its line is written and no leg runs, the chain is over and the lane slot it ended in starts no first leg. No camp in reach ends it
 * with no line.
 */
function contTick(bot: Unit, reads: Reads, now: number, m: Memo): void {
    const cont = m.cont!;
    if (m.contRead === undefined) {
        const r = read(bot, reads, now, m, cont);
        if (r === undefined) {
            m.cont = undefined;
            m.blockKey = `${slotOf(now)}`;
            return;
        }
        m.contRead = r;
        if (r.v.go && Ours.On("CampDraw")) m.contDraw = RandomFloat(0, 1) < SETTINGS.DrawGo ? "go" : "skip";
        return;
    }
    if (Decider.Closed(bot, NAME, m.contRead.key)) {
        m.cont = undefined;
        m.contRead = undefined;
        m.contDraw = undefined;
        m.blockKey = `${slotOf(now)}`;
    }
}

/** The slot's draw, when one was made for `key`. */
function drawOf(m: Memo, key: string): string | undefined {
    return m.drawKey === key ? m.draw : undefined;
}

/**
 * The row's `wants`, with no side effects (it answers from the memo `rowTick` keeps): the target while a trip runs; the line of a slot
 * that ended unstarted (`close`, with the reason its best answer stopped at; `late`, so a refusal by acceptance is logged in its place);
 * else the open slot's answer: a start when the rule says go (a slot drawn `skip` closes instead), a `hold` while it only waits (the wave, the
 * minute mark), nothing otherwise. As a shadow: the ended slot's line, or the open slot's at the moment the row would leave.
 */
function rowWants(bot: Unit, _reads: Reads, shadow?: boolean): Decider.Offer | undefined {
    const pid = bot.GetPlayerID();
    const cur = running[pid];
    if (cur !== undefined) return { tgt: `camp:${cur.r.c.spawner.idx}` };
    const m = memos[pid];
    if (m === undefined) return undefined;
    if (m.cont !== undefined) return contWants(bot, m);
    if (m.prev !== undefined && !Decider.Closed(bot, NAME, m.prev.key)) {
        return { line: lineOf(m.prev, m.prevTally, drawOf(m, m.prev.key), m.prev.v.go ? "refused" : m.prev.v.why, true) };
    }
    const r = m.cur;
    if (r === undefined || r.key !== m.key || r.key === m.blockKey || DotaTime() - r.at > SETTINGS.Stale || Decider.Closed(bot, NAME, r.key)) return undefined;
    const draw = drawOf(m, r.key);
    if (!r.v.go) return shadow !== true && WAITS[r.v.why] === true ? { line: lineOf(r, m.tally, draw, undefined, undefined, r.v.why) } : undefined;
    if (shadow === true) return { line: lineOf(r, m.tally, undefined) };
    if (draw === "skip") return { line: lineOf(r, m.tally, draw, "skip") };
    if (Tasks.Jobs() === undefined) return undefined;
    // Held for the whole trip; the danger at the camp is asked for those seconds, and refuses the start.
    return { tgt: `camp:${r.c.spawner.idx}`, at: Camps.BoxCenter(r.c.spawner), secs: r.v.away, guard: true, line: lineOf(r, m.tally, draw), data: r };
}

/**
 * The continuation's answer: a start when the rule says go and the draw does not say go back; else its one line closes the chain with the
 * rule's reason (no wait: a camp that waits on the mark or a wave is not taken from the jungle), `skip`, or, when acceptance held the start
 * back past `Stale`, its refusal.
 */
function contWants(bot: Unit, m: Memo): Decider.Offer | undefined {
    const r = m.contRead;
    if (r === undefined || Decider.Closed(bot, NAME, r.key)) return undefined;
    const draw = m.contDraw;
    if (!r.v.go) return { line: lineOf(r, undefined, draw, r.v.why) };
    if (draw === "skip") return { line: lineOf(r, undefined, draw, "skip") };
    if (DotaTime() - r.at > SETTINGS.Stale) return { line: lineOf(r, undefined, draw, "refused", true) };
    if (Tasks.Jobs() === undefined) return undefined;
    return { tgt: `camp:${r.c.spawner.idx}`, at: Camps.BoxCenter(r.c.spawner), secs: r.v.away, guard: true, line: lineOf(r, undefined, draw), data: r };
}

/** The mode the decider hosts its rows in: the engine steps the trip's task under it. */
const HOST = BotMode.Farm;

/** The row's `begin`: starts the trip its offer carries; the decider writes the slot's line, with the attempt id set here. */
function rowBegin(bot: Unit, offer: Decider.Offer): boolean {
    const pid = bot.GetPlayerID();
    const r = offer.data as Read | undefined;
    if (r === undefined) return false;
    const now = DotaTime();
    const hp = hpShare(bot);
    const t: Trip = {
        r,
        left: now,
        host: HOST,
        deadline: now + r.v.walk + math.max(r.plan.secs * SETTINGS.LateMul, r.plan.secs + SETTINGS.LateMin),
        hp0: hp,
        mp0: manaShare(bot),
        lh0: bot.GetLastHits(),
        hpMin: hp,
        maxN: 0,
        mpSpent: 0,
        chain: r.chain,
        leg: r.leg,
    };
    const ok = Tasks.Start(
        bot,
        { name: NAME, host: HOST, preemptAfter: 1, stallAfter: 4, guard: () => (hpShare(bot) < SETTINGS.LeaveHP ? "hp" : t.guardOut !== undefined ? "guard" : undefined), onEnd: (res) => finish(bot, t, res) },
        (ctx: Lib.Ctx) => body(bot, t, ctx)
    );
    if (!ok) return false;
    t.aid = Telemetry.NextAid(pid);
    t.chain ??= t.aid;
    offer.aid = t.aid;
    // The slot's best is the read just begun: its line is the go line, never a second one at the slot's end. The decider keeps only the
    // last line's key closed, and a continuation's line follows, so a first leg's slot is held here too.
    const m = memoOf(pid);
    m.best = undefined;
    m.prev = undefined;
    m.cur = undefined;
    if (r.leg === 1) m.blockKey = r.key;
    running[pid] = t;
    jobLine(bot, t, "start", "trigger");
    return true;
}

/** The row's verb: one frame of the trip; true once it has ended. */
function rowStep(bot: Unit): boolean {
    Tasks.Step(bot, HOST);
    return running[bot.GetPlayerID()] === undefined;
}

/** The hold of the phase the running trip is in (`PHASES`), asked each decider round; hard with none running. */
function rowSoft(bot: Unit): boolean {
    const t = running[bot.GetPlayerID()];
    return t !== undefined && holdOf(t.phase) === "soft";
}

/** The decider's row (registered in index.ts below the creep row, as the trip table orders it). */
export const ROW: Decider.Row = { name: NAME, switch: "CampTake", who: rowWho, tick: rowTick, wants: rowWants, begin: rowBegin, step: rowStep, soft: rowSoft };

/** A trip runs for this hero: the camp's neutrals hitting it are the row's own doing (Chooser's hooks into stock's retreat, farm run and idle check). */
export function Running(bot: Unit): boolean {
    return running[bot.GetPlayerID()] !== undefined;
}
