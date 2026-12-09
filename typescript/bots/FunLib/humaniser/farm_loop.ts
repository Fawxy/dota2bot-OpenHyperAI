/**
 * The farming loop's camp target (doctrine D14; slice oha-farm-loop, definition in its first commit): from 10:00 a hero with nothing to hit
 * walks to a neutral camp on its side of the map that is expected alive, clears it, and is stock's again. A decider row (`ROW`, switch
 * `Ours.FarmLoop`) for the trip table's cores. Each half-minute is one slot with one `ev=choice kind=farm_loop` line: the row prices every
 * camp within `MaxDist` (`Rule`, pure) about once a second in its `tick`, keeps the slot's best answer, and `wants` offers the camp with
 * the best net. The clear is the verb `clearCamp`; OHA's spell and item use stay free during it. One `ev=camp_trip` line per started trip.
 * The wave nobody is on joins this row in the next slice.
 *
 * The hold is soft: Valve's attack, item, evasive and defend-ally modes and stock's retreat can take the hero, and the task rides a cut
 * of up to `RideCut` seconds. The clear's price is the hero's measured one (camp_price.ts), and a guard at each neutral's death ends a
 * clear whose rest would take the hero under `LeaveHP`.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Lane, Unit, Vector } from "bots/ts_libs/dota";
import * as CampClear from "bots/FunLib/humaniser/camp_clear";
import * as CampPrice from "bots/FunLib/humaniser/camp_price";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import * as Camps from "bots/FunLib/humaniser/camps";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as HeroHit from "bots/FunLib/humaniser/hero_hit";
import * as Decider from "bots/FunLib/humaniser/decider";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as GameRules from "bots/FunLib/humaniser/game_rules";
import type * as JobVerbs from "bots/FunLib/humaniser/job_verbs";
import * as LanePush from "bots/FunLib/humaniser/lane_push";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import { NeutralGold } from "bots/FunLib/humaniser/neutral_gold";
import * as Overrides from "bots/FunLib/humaniser/overrides";
import type { Reads } from "bots/FunLib/humaniser/reads";
import * as TripTable from "bots/FunLib/humaniser/states/trip_table";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Walk from "bots/FunLib/humaniser/walk";
import * as FR from "bots/FunLib/humaniser/fight_readings";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

const NAME = "farm_loop";

// Each is `code` (a bar stock itself uses), `fitted` (oha-camp-chain's fits) or `judgement`.
export const SETTINGS = {
    /** judgement: game second from which the row is asked. */
    From: 600,
    /** judgement: camps within this of the hero are priced. */
    MaxDist: 2000,
    /** code: stock's bar for a hero with something to hit; no enemy lane creep alive within this of the hero. */
    QuietRange: 1600,
    /** code: ConsiderHelpAlly's radius (mode_team_roam_generic). An allied hero within it that is fighting a hero keeps ours out. */
    AllyRange: 3500,
    /** judgement: an ally counts as fighting when it was damaged by a hero within this many seconds. */
    AllyHit: 2,
    /** code: a defend-tower, Roshan or assemble desire at this or more (stock's bar) is a call to the team. */
    YieldAt: 0.75,
    /** judgement: a hero within this of a lane's front is of that lane (`orig=lane`), else `off`. */
    LaneNear: 1600,
    /** judgement: a lane-origin trip is refused when an enemy hero is visible within this of that lane's front. */
    ContestRange: 1600,
    /** judgement: a mode cut shorter than this leaves the trip running (counted on its line); a longer one ends it `cut`. */
    RideCut: 8,
    /** judgement: a camp holding fewer neutrals than this is not taken (`why=empty`). */
    MinN: 1,
    /** fitted (oha-camp-chain): the hero's HP share less the clear's share lost must stay at this or more, and the clear may not cost more than `MaxLoss` of max HP. */
    StartHP: 0.4,
    MaxLoss: 0.3,
    /** judgement: a clear that would still hold the camp's box this many seconds before the minute mark is not begun: neutrals or a hero in the box
     *  at the mark stop the spawn (cycsmoke: a clear ended at 7:00.3 and the camp stayed empty to 8:00). */
    MarkMargin: 3,
    /** fitted: under this HP share a running trip ends (`hp`), and a clear whose rest is projected to end under it is left (`guard`). */
    LeaveHP: 0.35,
    /** fitted: gold a hit point is worth (a salve's or a tango set's price over what it heals). */
    HPGold: 0.25,
    /** judgement: the hero's regeneration over this many seconds is free: HP it has back before it is needed costs nothing. */
    FreeRegen: 60,
    /** fitted: net gold (the camp's gold less the HP price) the take must clear to go. */
    MinNet: 15,
    /** judgement: gold the camp pays for each second of the trip. */
    MinRate: 2,
    /** code: one slot, one line: the lane's waves are this far apart. */
    Slot: GameRules.WAVE_EVERY,
    /** judgement: seconds between a hero's reads. */
    Every: 1,
    /** judgement: a read older than this is not offered. */
    Stale: 2.5,
    /** judgement: on the walk in, the camp's origin in sight with no neutral in its box for this long ends the trip (`empty`). */
    EmptyFor: 0.6,
    /** judgement: within this of the camp's centre the hero's look is the camp's record. */
    Near: 600,
    /** A trip that has not engaged ends `moved` when the hero stands this much farther from the camp than the trip began (a teleport or a displacement, not a walk: a path's detour is shorter). `judgement`. */
    Moved: 800,
    /** judgement: the backstop: the clear may take this many times its plan, and at least `LateMin` s more than it, before the trip ends `late`. */
    LateMul: 2,
    LateMin: 12,
};

/** The defend-tower modes' names to `Chooser.Gate` (`defend` end and gate), and Roshan's and assemble's (`team`). */
const DEFEND_MODES = ["defend_tower_top", "defend_tower_mid", "defend_tower_bot"];
const TEAM_MODES = ["roshan", "assemble"];

const LANES = [Lane.Top, Lane.Mid, Lane.Bot];

/** What the hero's own situation says before any camp is priced. */
export interface HeroIn {
    /** Game second. */
    now: number;
    /** Enemy lane creeps alive within `QuietRange`. */
    creeps: number;
    /** The hero has an attack target. */
    target: boolean;
    /** Allied heroes within `AllyRange` that are fighting a hero (`AlliesFighting`). */
    ally: number;
    /** The highest raw desire of a defend-tower mode, and of Roshan or assemble, as the gated mode files last returned it (0 when none is fresh). */
    defend: number;
    team: number;
    /** `lane` (within `LaneNear` of a lane's front) or `off`. */
    orig: string;
    /** Visible enemy heroes within `ContestRange` of that front (`lane` only). */
    foes: number;
    /** Seconds until the origin lane's next two waves are in contact, by the forecast; undefined when it gave none. */
    meet?: number;
}

export interface Inputs extends HeroIn {
    /** The camp is on our side of the map. */
    mine: boolean;
    /** Another hero of ours holds a claim on it. */
    claimed: boolean;
    /** Neutrals the camp holds, by the record or the look. */
    n: number;
    /** Straight line from the hero to the camp's box centre, and from there to the front of the origin lane (0 for `off`). */
    dist: number;
    back: number;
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
    /** The hero left this camp on the guard or the HP bar and its HP is not yet back to its share at that trip's start. */
    left: boolean;
}

export interface Verdict {
    /** `ok`, else the first failing part (the closed set on the slot's line): `creeps`, `target`, `ally`, `defend`, `team`, `none`, `side`, `claim`, `empty`, `left`, `hp`, `cheap`, `contest`, `own`, `mark`. */
    why: string;
    /** Every part but the wait passes: the trip is wanted, and waits only for the minute mark (`mark`). */
    want: boolean;
    go: boolean;
    walk: number;
    away: number;
    pay: number;
    hpGold: number;
    /** Pay less the HP term. Camps that pass are ranked by it. */
    net: number;
    /** Pay over the seconds away. */
    rate: number;
}

/** Seconds away: the walk there, the clear, the walk to the lane's front (`back` 0 for an `off` origin). */
export function Away(dist: number, back: number, moveSpeed: number, planSecs: number): number {
    return Walk.Secs(dist + back, moveSpeed) + planSecs;
}

export function HPGoldOf(planHP: number, maxHP: number, regen: number, s: typeof SETTINGS = SETTINGS): number {
    return s.HPGold * math.max(0, planHP * maxHP - regen * s.FreeRegen);
}

/** The first of the hero's own gates that fails, the same for every camp; undefined when the hero may be offered one. */
export function HeroWhy(h: HeroIn, s: typeof SETTINGS = SETTINGS): string | undefined {
    if (h.creeps > 0) return "creeps";
    if (h.target) return "target";
    if (h.ally > 0) return "ally";
    if (h.defend >= s.YieldAt) return "defend";
    if (h.team >= s.YieldAt) return "team";
    return undefined;
}

/** The rule for one camp: the hero's gates, then the camp's. A `lane` origin goes only when no enemy hero holds its front and the trip ends before the lane's waves meet. */
export function Rule(i: Inputs, s: typeof SETTINGS = SETTINGS): Verdict {
    const walk = Walk.Secs(i.dist, i.moveSpeed);
    const away = Away(i.dist, i.back, i.moveSpeed, i.planSecs);
    const pay = i.n * i.gold;
    const hpGold = HPGoldOf(i.planHP, i.maxHP, i.regen, s);
    const net = pay - hpGold;
    const rate = pay / math.max(away, 1);
    // The hero arrives before the mark and the box would not be free of it and the neutrals by the mark.
    const overMark = walk < i.toMark && walk + i.planSecs + s.MarkMargin > i.toMark;
    const hero = HeroWhy(i, s);
    let why = "ok";
    if (hero !== undefined) why = hero;
    else if (!i.mine) why = "side";
    else if (i.claimed) why = "claim";
    else if (i.n < s.MinN) why = "empty";
    else if (i.left) why = "left";
    else if (i.planHP > s.MaxLoss || i.hpShare - i.planHP < s.StartHP) why = "hp";
    else if (net < s.MinNet || rate < s.MinRate) why = "cheap";
    else if (i.orig === "lane" && i.foes > 0) why = "contest";
    else if (i.orig === "lane" && (i.meet === undefined || i.meet <= away)) why = "own";
    else if (overMark) why = "mark";
    return { why, want: why === "ok" || why === "mark", go: why === "ok", walk, away, pay, hpGold, net, rate };
}

/** How near a verdict came to a go: a slot keeps its highest, and among camps the highest is the one logged. */
const REACHED: Record<string, number> = {
    creeps: 1, target: 2, ally: 3, defend: 4, team: 5, none: 6, side: 7, claim: 8, empty: 9, left: 9.5, hp: 10, cheap: 11, contest: 12, own: 13, mark: 14, ok: 15,
};
const ORDER = ["creeps", "target", "ally", "defend", "team", "none", "side", "claim", "empty", "left", "hp", "cheap", "contest", "own", "mark", "ok"];

/** Whether verdict `a` is the better answer than `b`: the one that came nearer a go, then the higher net. */
export function Better(a: Verdict, b: Verdict): boolean {
    const ra = REACHED[a.why];
    const rb = REACHED[b.why];
    return ra !== rb ? ra > rb : a.net > b.net;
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

type PlanUsed = CampPrice.PlanUsed;

/** One camp priced at a read. */
interface Priced {
    c: CampRead.CampAt;
    known: CampRead.CampKnown;
    n: number;
    plan: PlanUsed;
    i: Inputs;
    v: Verdict;
}

/** One answer: the hero's gates and the best camp at a read (none: no camp in reach), with everything its line carries. */
interface Read {
    at: number;
    key: string;
    slot: number;
    h: HeroIn;
    best?: Priced;
    v: Verdict;
    /** Camps priced at the read. */
    camps: number;
    mode: number;
    lvl: number;
    hp: number;
    /** The hero's mana at the read (the factors' casts-on or casts-off set is chosen by it). */
    mp: number;
    /** The lane whose front is nearest the hero and the straight line to it. */
    fl: number;
    fd: number;
    /** The lane forecast gave an answer. */
    fc: boolean;
    x: number;
    y: number;
}

/** A hero's reads: the latest, the open slot's best and counts of the answers so far, and the last slot's until its line is written. */
interface Memo {
    readAt: number;
    key?: string;
    cur?: Read;
    best?: Read;
    tally: Record<string, number>;
    prev?: Read;
    prevTally?: Record<string, number>;
    /** The slot a trip began in: no second trip in it, and its line is the go line. */
    blockKey?: string;
    /** Camps the hero left on the guard or the HP bar, by spawner index: not offered until its HP share is back to this. */
    left: Record<number, number | undefined>;
    /** Camps the hero found empty on a partial look, by spawner index: the DotaTime of the next minute mark, when the record's rules take over again. */
    gone: Record<number, number | undefined>;
}

interface Trip {
    aid?: number;
    r: Read;
    p: Priced;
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
    /** Mode cuts the task rode out (`RideCut`): how many, their seconds, and the start of the one under way. */
    cuts: number;
    cutsec: number;
    cutAt?: number;
}

const memos: Record<number, Memo | undefined> = {};
const running: Record<number, Trip | undefined> = {};

export function ResetCache(): void {
    for (const t of [memos, running] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
    CampPrice.ResetCache();
}

function memoOf(pid: number): Memo {
    let m = memos[pid];
    if (m === undefined) {
        m = { readAt: -math.huge, tally: {}, left: {}, gone: {} };
        memos[pid] = m;
    }
    return m;
}

export type Hold = "hard" | "soft";

/** The trip's phases and the hold of each (ARCHITECTURE rule 8): the walk and the clear, both soft. */
export const PHASES: Record<string, Hold> = { go: "soft", farm: "soft" };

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

function dist2(a: { x: number; y: number }, b: { x: number; y: number }): number {
    return math.sqrt((a.x - b.x) ** 2 + (a.y - b.y) ** 2);
}

/**
 * Allied heroes within `AllyRange` of the hero that are fighting a hero: their attack target is an enemy hero, or a hero damaged them
 * within `AllyHit` s. CANDIDATE(ally-fighting): one consumer (this row), as assist_offer's `attackers` is another's.
 */
function alliesFighting(bot: Unit): number {
    const team = bot.GetTeam();
    const me = bot.GetLocation();
    let n = 0;
    for (let k = 1; k <= 5; k++) {
        const a = GetTeamMember(k);
        if (a === undefined || a === null || a.IsNull() || !a.IsAlive() || a.GetPlayerID() === bot.GetPlayerID()) continue;
        if (dist2(me, a.GetLocation()) > SETTINGS.AllyRange) continue;
        const tg = a.GetAttackTarget();
        const onHero = tg !== undefined && tg !== null && !tg.IsNull() && tg.IsHero() && tg.GetTeam() !== team;
        if (onHero || HeroHit.Recent(a, SETTINGS.AllyHit)) n++;
    }
    return n;
}

/** The highest raw desire the gated mode files of `modes` last returned for the hero (0 when none is fresh). */
function rawOf(bot: Unit, modes: string[]): number {
    let top = 0;
    for (const mode of modes) top = math.max(top, Decider.Raw(bot, mode) ?? 0);
    return top;
}

/** Visible enemy heroes within `ContestRange` of `front` (the shared read: fight_readings `EnemiesNear`). */
function foesAt(front: Vector): number {
    return FR.EnemiesNear(front, SETTINGS.ContestRange).filter((e) => e.CanBeSeen()).length;
}

/** The clear's plan for `n` neutrals (CampPrice.PlanFor). */
function planFor(bot: Unit, spawner: Camps.Spawner, n: number): PlanUsed {
    return CampPrice.PlanFor(bot, spawner, n, math.max(0, n / CampRead.SETTINGS.SetSize[spawner.type] - 1));
}

/** `SETTINGS.From`, or the drill's `Overrides.FarmFrom` (drill farm-loop reps run before 10:00; logged as `fr` on its ready line). */
function fromOf(): number {
    const f = Overrides.Get("FarmFrom");
    return typeof f === "number" ? f : SETTINGS.From;
}

/**
 * One read for a hero: its own gates, and every camp within `MaxDist` priced, the best answer kept. Undefined before `From` (not an opportunity, in either arm), when the hero is in no
 * state to be asked (dead, held by a drill), or when no camp is in reach and the hero's gates fail anyway (no opportunity, so no
 * line). An idle hero with no camp in reach is `none`. The record is peeked, never written here (`noteNear` and `sight`
 * write it); an untouched camp in sight is kept as its make-up for the later prices in fog (CampClear.NoteMakeUp), which is all `read` writes.
 */
function read(bot: Unit, reads: Reads, now: number, m: Memo): Read | undefined {
    if (!bot.IsAlive() || Drill.Held(bot) || now < fromOf()) return undefined;
    const at = bot.GetLocation();
    const camps = reads.camp.InReach(at, SETTINGS.MaxDist);
    const pid = bot.GetPlayerID();
    const team = bot.GetTeam();
    let fl: number = Lane.None;
    let front = at;
    let fd = math.huge;
    for (const lane of LANES) {
        const f = GetLaneFrontLocation(team, lane, 0);
        const d = dist2(at, f);
        if (d < fd) {
            fd = d;
            fl = lane;
            front = f;
        }
    }
    const lane = fd <= SETTINGS.LaneNear;
    let creeps = 0;
    for (const c of bot.GetNearbyLaneCreeps(SETTINGS.QuietRange, true) ?? []) if (c.IsAlive()) creeps++;
    const tg = bot.GetAttackTarget();
    const h: HeroIn = {
        now,
        creeps,
        target: tg !== undefined && tg !== null && !tg.IsNull(),
        ally: alliesFighting(bot),
        defend: rawOf(bot, DEFEND_MODES),
        team: rawOf(bot, TEAM_MODES),
        orig: lane ? "lane" : "off",
        foes: lane ? foesAt(front) : 0,
    };
    const hero = HeroWhy(h);
    const hp = hpShare(bot);
    const mode = bot.GetActiveMode();
    const base = { at: now, key: `${slotOf(now)}`, slot: slotOf(now), h, camps: camps.length, mode, lvl: bot.GetLevel(), hp, mp: bot.GetMana(), fl, fd, fc: false, x: at.x, y: at.y };
    if (camps.length === 0) {
        if (hero !== undefined) return undefined;
        return { ...base, v: { why: "none", want: false, go: false, walk: 0, away: 0, pay: 0, hpGold: 0, net: 0, rate: 0 } };
    }
    const maxHP = bot.GetMaxHealth();
    const speed = bot.GetCurrentMovementSpeed();
    const raw: { c: CampRead.CampAt; known: CampRead.CampKnown; n: number; plan: PlanUsed; claimed: boolean; back: number }[] = [];
    let widest = 0;
    for (const c of camps) {
        const leftAt = m.left[c.spawner.idx];
        if (leftAt !== undefined && hp >= leftAt) m.left[c.spawner.idx] = undefined;
        let claimed = false;
        for (const cl of reads.claims.ClaimsOn(`camp:${c.spawner.idx}`)) if (cl.pid !== pid) claimed = true;
        const known = reads.camp.Peek(c.spawner);
        const look = reads.camp.CampStateOf(c.spawner);
        CampClear.NoteMakeUp(team, c.spawner);
        // The camp's origin in sight and nothing in its box: empty now, whatever the record's rules added.
        const goneAt = m.gone[c.spawner.idx];
        if (goneAt !== undefined && now >= goneAt) m.gone[c.spawner.idx] = undefined;
        const n = (look.vis && look.n === 0) || (goneAt !== undefined && now < goneAt) ? 0 : math.max(known.n, look.n);
        const plan = planFor(bot, c.spawner, n);
        const back = lane ? dist2(Camps.BoxCenter(c.spawner), front) : 0;
        widest = math.max(widest, Away(c.dist, back, speed, plan.secs));
        raw.push({ c, known, n, plan, claimed, back });
    }
    let fc = false;
    if (lane && hero === undefined) {
        const [samples] = LanePush.Forecast(team, fl, widest + GameRules.WAVE_EVERY + 5);
        if (samples !== undefined) {
            fc = true;
            h.meet = WaveMeet(samples, 0);
        }
    }
    let best: Priced | undefined;
    for (const p of raw) {
        const i: Inputs = {
            ...h,
            mine: p.c.spawner.team === team,
            claimed: p.claimed,
            n: p.n,
            dist: p.c.dist,
            back: p.back,
            toMark: GameRules.NEUTRAL_EVERY - (now % GameRules.NEUTRAL_EVERY),
            hpShare: hp,
            maxHP,
            regen: bot.GetHealthRegen(),
            moveSpeed: speed,
            planSecs: p.plan.secs,
            planHP: p.plan.hp,
            gold: NeutralGold[p.c.spawner.type],
            left: m.left[p.c.spawner.idx] !== undefined,
        };
        const v = Rule(i);
        if (best === undefined || Better(v, best.v)) best = { c: p.c, known: p.known, n: p.n, plan: p.plan, i, v };
    }
    return { ...base, fc, best, v: best!.v };
}

/** A tally's counts as `why:n` pairs, the answers in the rule's order. */
function countsOf(t: Record<string, number>): string {
    const parts: string[] = [];
    for (const why of ORDER) if (t[why] !== undefined) parts.push(`${why}:${t[why]}`);
    return parts.join(",");
}

/** The slot's decision line for the decider to write (`Decider.Line`), with the slot's tally so far. `close`, `late`, `hold`: as the decider reads them. */
function lineOf(r: Read, t: Record<string, number> | undefined, close?: string, late?: boolean, hold?: string): Decider.Line {
    const h = r.h;
    const fields: Telemetry.Fields<"choice"> = [
        ["ctwhy", r.v.why],
        ["ctreads", t !== undefined ? countsOf(t) : undefined],
        ["ctcamps", r.camps],
        ["ctat", r1(r.at)],
        ["ctmode", HDebug.ModeName(r.mode)],
        ["ctlvl", r.lvl],
        ["cthp", r2(r.hp)],
        ["ctq", h.creeps],
        ["cttgt", h.target ? 1 : 0],
        ["ctally", h.ally],
        ["ctdef", r2(h.defend)],
        ["cttmd", r2(h.team)],
        ["ctorig", h.orig],
        ["ctfl", r.fl],
        ["ctfd", math.floor(r.fd + 0.5)],
        ["ctfoe", h.foes],
        ["ctfc", r.fc ? 1 : 0],
        ["ctwm", h.meet !== undefined ? r1(h.meet) : undefined],
        ["ctmp", math.floor(r.mp + 0.5)],
        ["ctx", math.floor(r.x + 0.5)],
        ["cty", math.floor(r.y + 0.5)],
    ];
    const b = r.best;
    if (b !== undefined) {
        const { c, i, v, plan, known } = b;
        const f = plan.f;
        fields.push(
            ["ctidx", c.spawner.idx],
            ["cttype", c.spawner.type],
            ["ctteam", c.spawner.team],
            ["ctside", i.mine ? 1 : 0],
            ["ctdist", math.floor(c.dist + 0.5)],
            ["ctback", math.floor(i.back + 0.5)],
            ["ctn", b.n],
            ["ctsrc", known.src],
            ["ctage", known.age],
            ["cttom", r1(i.toMark)],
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
            ["ctspend", f.spend !== undefined ? math.floor(f.spend + 0.5) : undefined],
            ["ctwalk", r1(v.walk)],
            ["ctaway", r1(v.away)],
            ["ctgold", i.gold],
            ["ctpay", math.floor(v.pay + 0.5)],
            ["cthpg", math.floor(v.hpGold + 0.5)],
            ["ctnet", math.floor(v.net + 0.5)],
            ["ctrate", r2(v.rate)]
        );
    }
    return { kind: NAME, key: r.key, slot: r.slot, want: r.v.want, close, late, hold, fields };
}

function jobLine(bot: Unit, t: Trip, phase: string, why: string, cut?: string): void {
    Telemetry.Event("job", [
        ["pid", bot.GetPlayerID()],
        ["job", NAME],
        ["aid", t.aid],
        ["phase", phase],
        ["tgt", phase === "start" ? `camp:${t.p.c.spawner.idx}` : undefined],
        ["why", why],
        ["host", t.host],
        ["cut", cut],
        ["hp", cut === "retreat" ? r2(hpShare(bot)) : undefined],
    ]);
}

/** Writes the phase line when the trip enters a phase (`ev=job job=farm_loop phase=<name> hold=<hard|soft>`). */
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

/** The cancels the row itself raises while a trip runs, named by their message. */
const CANCELS: Record<string, boolean> = { empty: true, moved: true, hp: true, late: true, ally: true, defend: true, team: true };

/** The trip's end from a closed set: `cleared`, `empty`, `moved`, `hp`, `guard`, `late`, `cut`, `dead`, `ally`, `defend`, `team`, `danger:<why>`; anything else as the engine names it. */
export function EndOf(r: Lib.Result): string {
    if (r.success) return r.message ?? "ok";
    if (r.reason === "interrupted" && (r.message === "hp" || r.message === "guard")) return r.message;
    if (r.reason === "timeout") return "late";
    if (r.reason === "cancelled" && r.message !== undefined && (CANCELS[r.message] === true || string.sub(r.message, 1, 7) === "danger:")) return r.message;
    if (r.reason === "preempted") return "cut";
    if (r.reason === "dead") return "dead";
    return `${r.reason}${r.message !== undefined ? ":" + r.message : ""}`;
}

/**
 * The camp as the hero standing at it sees it becomes its record. `final`: the look at the end of a trip that fought the camp to its end, which is a full
 * look at the camp whatever the hero's distance from a large box's centre: an empty box then replaces the record (otherwise the rules' set stays on it and the
 * camp is offered again the same minute). A trip that ended `empty` on a partial look leaves the shared record alone (`Memo.gone` closes the camp for this hero).
 */
function sight(bot: Unit, t: Trip, final?: boolean): CampRead.CampState {
    const sp = t.p.c.spawner;
    const look = CampRead.CampStateOf(sp);
    t.maxN = math.max(t.maxN, look.n);
    CampRead.NoteSighting(sp, look, bot.IsAlive() && (final === true || GetUnitToLocationDistance(bot, Camps.BoxCenter(sp)) <= SETTINGS.Near));
    return look;
}

/** The ends a clear is measured on: the hero fought the camp to the end or left it on its own HP read. */
const LEARNS: Record<string, boolean> = { cleared: true, hp: true, guard: true, late: true };

function finish(bot: Unit, t: Trip, end: Lib.Result): void {
    const pid = bot.GetPlayerID();
    running[pid] = undefined;
    const kills = bot.GetLastHits() - t.lh0;
    // The hero's own cast can kill the camp from range on the walk in, before the verb has it in reach: the box is then empty, and the trip is a clear
    // (rig7 aid 28, rig5 aid 32: every neutral seen was last hit by the hero, logged `empty`).
    const cast = EndOf(end) === "empty" && t.maxN >= 1 && kills >= t.maxN;
    const why = cast ? "cleared" : EndOf(end);
    const now = DotaTime();
    jobLine(bot, t, "end", why, cutBy(bot, end));
    pcall(sight, bot, t, why === "cleared");
    if (why === "empty") memoOf(pid).gone[t.p.c.spawner.idx] = (math.floor(now / GameRules.NEUTRAL_EVERY) + 1) * GameRules.NEUTRAL_EVERY;
    if (why === "guard" || why === "hp") memoOf(pid).left[t.p.c.spawner.idx] = t.hp0;
    const clear = t.engagedAt !== undefined ? now - t.engagedAt : undefined;
    const hpNow = hpShare(bot);
    const maxHP = math.max(bot.GetMaxHealth(), 1);
    const eng = t.eng;
    let share: number | undefined;
    let gross: number | undefined;
    let spend: number | undefined;
    let learned: { fs: number; fh: number; casts: boolean } | undefined;
    if (eng !== undefined && clear !== undefined && t.hpE !== undefined && t.mpLast !== undefined && eng.model.pool > 0) {
        // The verb ends `cleared` when it finds no neutral at the camp, which after a long cut can be with some alive elsewhere.
        const left = CampClear.PoolOf(eng.units);
        share = (eng.model.pool - left) / eng.model.pool;
        gross = math.max(0, t.hpE - hpNow) + (bot.GetHealthRegen() * clear) / maxHP;
        spend = t.mpSpent + math.max(0, t.mpLast - bot.GetMana());
        // A neutral out of the engage's sight (fog, a tree line) fought later: the clear is not of the neutrals the model priced.
        const whole = math.max(t.maxN, kills) <= eng.model.n;
        if (LEARNS[why] === true && whole) {
            learned = CampPrice.Learn(pid, { type: t.p.c.spawner.type, msecs: eng.model.secs, mgross: eng.model.gross, secs: clear, gross, share, spend });
        }
    }
    const { p } = t;
    const f = p.plan.f;
    const [bsec, wv] = waveReturn(bot);
    Telemetry.Event("camp_trip", [
        ["pid", pid],
        ["aid", t.aid],
        ["pos", LaneConfig.PositionOf(bot)],
        ["lane", bot.GetAssignedLane()],
        ["orig", t.r.h.orig],
        ["camp", p.c.spawner.idx],
        ["type", p.c.spawner.type],
        ["res", end.success || cast ? "ok" : "fail"],
        ["why", why],
        ["n0", t.maxN],
        ["kills", kills],
        ["left", r1(t.left)],
        ["walk", t.engagedAt !== undefined ? r1(t.engagedAt - t.left) : undefined],
        ["clear", clear !== undefined ? r1(clear) : undefined],
        ["away", r1(now - t.left)],
        ["cuts", t.cuts],
        ["cutsec", r1(t.cutsec)],
        ["hp0", r2(t.hp0)],
        ["hpe", t.hpE !== undefined ? r2(t.hpE) : undefined],
        ["hp1", r2(hpNow)],
        ["hpmin", r2(t.hpMin)],
        ["mp0", r2(t.mp0)],
        ["mp1", r2(manaShare(bot))],
        ["lvl", bot.GetLevel()],
        ["psecs", r1(p.plan.secs)],
        ["pphp", r2(p.plan.hp)],
        ["ppath", p.plan.path],
        ["paway", r1(p.v.away)],
        ["pnet", math.floor(p.v.net + 0.5)],
        ["pmsecs", r1(p.plan.msecs)],
        ["pmhp", r2(p.plan.mhp)],
        ["pbase", p.plan.base],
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
        ["x0", math.floor(t.r.x + 0.5)],
        ["y0", math.floor(t.r.y + 0.5)],
        ["bsec", bsec !== undefined ? r1(bsec) : undefined],
        ["wv", wv !== undefined ? r1(wv) : undefined],
    ]);
}

/** Seconds the walk from here to the lane's front takes, and the lane forecast's `WaveMeet` from the hero's arrival there. */
function waveReturn(bot: Unit): LuaMultiReturn<[number | undefined, number | undefined]> {
    if (!bot.IsAlive()) return $multi(undefined, undefined);
    const lane = bot.GetAssignedLane();
    const front = GetLaneFrontLocation(bot.GetTeam(), lane, 0);
    const back = Walk.Eta(bot, front);
    const [samples] = LanePush.Forecast(bot.GetTeam(), lane, back + GameRules.WAVE_EVERY + 5);
    return $multi(back, samples !== undefined ? WaveMeet(samples, back) : undefined);
}

function* body(bot: Unit, t: Trip, ctx: Lib.Ctx): Lib.TaskBody {
    const sp = t.p.c.spawner;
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

/** Counts a mode cut the task has ridden out once the host has the hero again; the cut that ends the trip is not counted (`Tick` ends it first). */
function noteCut(bot: Unit, t: Trip, now: number): boolean {
    const cur = Tasks.Running(bot);
    if (cur === undefined || cur.steps === 0) return false;
    if (bot.GetActiveMode() !== HOST) {
        t.cutAt ??= now;
        return false;
    }
    if (t.cutAt === undefined) return false;
    t.cuts++;
    t.cutsec += now - t.cutAt;
    t.cutAt = undefined;
    return true;
}

/**
 * The go rule's bounds asked again when a ridden cut ends and the trip would resume, with the trip's facts now: `hp` when the hero's HP share less the rest
 * of the clear (the plan's HP for the share of the camp's pool still alive) is under `StartHP` or the rest alone over `MaxLoss`; `late` when the rest of the
 * walk and clear would hold the camp's box inside `MarkMargin` of the next minute mark, or, for a `lane` origin, would not be back before the waves meet
 * (the forecast's contact from the start's read, aged by the time since). Undefined: the trip resumes.
 */
function resumeWhy(bot: Unit, t: Trip, now: number): string | undefined {
    const i = t.p.i;
    const rem = t.eng !== undefined && t.eng.model.pool > 0 ? CampClear.PoolOf(t.eng.units) / t.eng.model.pool : 1;
    const planHP = i.planHP * rem;
    if (planHP > SETTINGS.MaxLoss || hpShare(bot) - planHP < SETTINGS.StartHP) return "hp";
    const speed = bot.GetCurrentMovementSpeed();
    const walk = t.engagedAt !== undefined ? 0 : Walk.Secs(GetUnitToLocationDistance(bot, Camps.BoxCenter(t.p.c.spawner)), speed);
    const secs = i.planSecs * rem;
    const toMark = GameRules.NEUTRAL_EVERY - (now % GameRules.NEUTRAL_EVERY);
    if (walk < toMark && walk + secs + SETTINGS.MarkMargin > toMark) return "late";
    if (t.r.h.orig === "lane") {
        const meet = t.r.h.meet === undefined ? undefined : t.r.h.meet - (now - t.r.at);
        if (meet === undefined || meet <= walk + secs + Walk.Secs(i.back, speed)) return "late";
    }
    return undefined;
}

/** The situation's ends, by the same reads as the start: an ally fighting, a call to defend, Roshan or assemble. */
function endWhy(bot: Unit): string | undefined {
    if (alliesFighting(bot) > 0) return "ally";
    if (rawOf(bot, DEFEND_MODES) >= SETTINGS.YieldAt) return "defend";
    if (rawOf(bot, TEAM_MODES) >= SETTINGS.YieldAt) return "team";
    return undefined;
}

/** The running trip's upkeep: its lowest HP, the mana it spends, the cuts it rides, the situation's ends, the guard, its look at the camp, and on the walk in the end of a trip to a camp seen empty. */
function track(bot: Unit, t: Trip): void {
    const now = DotaTime();
    t.hpMin = math.min(t.hpMin, hpShare(bot));
    if (t.mpLast !== undefined) {
        const mp = bot.GetMana();
        t.mpSpent += math.max(0, t.mpLast - mp);
        t.mpLast = mp;
    }
    if (noteCut(bot, t, now)) {
        const again = resumeWhy(bot, t, now);
        if (again !== undefined) return Tasks.Cancel(bot, "cancelled", again);
    }
    const end = endWhy(bot);
    if (end !== undefined) return Tasks.Cancel(bot, "cancelled", end);
    guardAtDeath(bot, t);
    if (t.engagedAt === undefined && t.cutAt === undefined && GetUnitToLocationDistance(bot, Camps.BoxCenter(t.p.c.spawner)) > t.p.c.dist + SETTINGS.Moved) return Tasks.Cancel(bot, "cancelled", "moved");
    const look = sight(bot, t);
    if (t.engagedAt !== undefined || !look.vis || look.n > 0) {
        t.emptySince = undefined;
        return;
    }
    t.emptySince ??= now;
    if (now - t.emptySince >= SETTINGS.EmptyFor) Tasks.Cancel(bot, "cancelled", "empty");
}

function rowWho(bot: Unit): boolean {
    return bot.IsBot() && TripTable.Does("farm_loop", LaneConfig.PositionOf(bot));
}

/**
 * With the switch on and no trip running, the look of each camp the hero stands within `Near` of becomes its record, so a camp it killed under stock's
 * farm mode is not offered again until its next spawn. Never with the switch off (the off arm stays stock; the pull and stack rows read this record).
 */
function noteNear(bot: Unit, reads: Reads): void {
    if (!bot.IsAlive()) return;
    for (const c of reads.camp.InReach(bot.GetLocation(), SETTINGS.Near)) reads.camp.NoteSighting(c.spawner, reads.camp.CampStateOf(c.spawner), true);
}

/**
 * The row's upkeep each decider round, before `wants`: the runner's tick and the running trip's track; else, every `Every` s, the read
 * (`read`) into the hero's memo, which `wants` answers from. Switched off, the read alone, and only with telemetry on (the shadow's line).
 */
function rowTick(bot: Unit, reads: Reads, on: boolean): void {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    if (on) {
        Tasks.Tick(bot);
        const cur = running[pid];
        if (cur !== undefined) return track(bot, cur);
    } else if (!Telemetry.IsEnabled()) return;
    const m = memoOf(pid);
    if (now - m.readAt < SETTINGS.Every) return;
    m.readAt = now;
    const key = `${slotOf(now)}`;
    if (m.key !== key) {
        // The slot that ended without a line gets one (`wants`), from its best answer.
        m.prev = m.best !== undefined && !Decider.Closed(bot, NAME, m.best.key) ? m.best : undefined;
        m.prevTally = m.tally;
        m.key = key;
        m.best = undefined;
        m.tally = {};
    }
    if (m.prev !== undefined && Decider.Closed(bot, NAME, m.prev.key)) m.prev = undefined;
    // Before the slot's block: a camp killed under stock's farm mode in the slot a trip began in was offered again in the next (rig7: 5 of 7).
    if (on) noteNear(bot, reads);
    if (key === m.blockKey) {
        m.cur = undefined;
        return;
    }
    const r = read(bot, reads, now, m);
    m.cur = r;
    if (r === undefined) return;
    if (m.best === undefined || !Better(m.best.v, r.v)) m.best = r;
    m.tally[r.v.why] = (m.tally[r.v.why] ?? 0) + 1;
}

/**
 * The row's `wants`, with no side effects (it answers from the memo `rowTick` keeps): the target while a trip runs; the line of a slot
 * that ended unstarted (`close`, with the reason its best answer stopped at; `late`, so a refusal by acceptance is logged in its place);
 * else the open slot's answer: a start when the rule says go, a `hold` while it only waits for the minute mark, nothing otherwise. As a
 * shadow: the ended slot's line, or the open slot's at the moment the row would leave.
 */
function rowWants(bot: Unit, _reads: Reads, shadow?: boolean): Decider.Offer | undefined {
    const pid = bot.GetPlayerID();
    const cur = running[pid];
    if (cur !== undefined) return { tgt: `camp:${cur.p.c.spawner.idx}` };
    const m = memos[pid];
    if (m === undefined) return undefined;
    if (m.prev !== undefined && !Decider.Closed(bot, NAME, m.prev.key)) {
        return { line: lineOf(m.prev, m.prevTally, m.prev.v.go ? "refused" : m.prev.v.why, true) };
    }
    const r = m.cur;
    if (r === undefined || r.key !== m.key || r.key === m.blockKey || DotaTime() - r.at > SETTINGS.Stale || Decider.Closed(bot, NAME, r.key)) return undefined;
    // A read from before a teleport landed prices camps from where the hero no longer is (rig7: two trips begun as stock's scroll landed ended `moved`).
    if (dist2(bot.GetLocation(), r) > SETTINGS.Moved) return undefined;
    if (!r.v.go) return shadow !== true && r.v.why === "mark" ? { line: lineOf(r, m.tally, undefined, undefined, r.v.why) } : undefined;
    if (shadow === true) return { line: lineOf(r, m.tally) };
    if (Tasks.Jobs() === undefined || r.best === undefined) return undefined;
    // Held for the whole trip; the danger at the camp is asked for those seconds at the start and once a second while it runs.
    return { tgt: `camp:${r.best.c.spawner.idx}`, at: Camps.BoxCenter(r.best.c.spawner), secs: r.v.away, guard: true, watch: 1, line: lineOf(r, m.tally), data: r };
}

/** The mode the decider hosts its rows in: the engine steps the trip's task under it. */
const HOST = BotMode.Farm;

/** The row's `begin`: starts the trip its offer carries; the decider writes the slot's line, with the attempt id set here. */
function rowBegin(bot: Unit, offer: Decider.Offer): boolean {
    const pid = bot.GetPlayerID();
    const r = offer.data as Read | undefined;
    if (r === undefined || r.best === undefined) return false;
    const p = r.best;
    const now = DotaTime();
    const hp = hpShare(bot);
    const t: Trip = {
        r,
        p,
        left: now,
        host: HOST,
        deadline: now + p.v.walk + math.max(p.plan.secs * SETTINGS.LateMul, p.plan.secs + SETTINGS.LateMin),
        hp0: hp,
        mp0: manaShare(bot),
        lh0: bot.GetLastHits(),
        hpMin: hp,
        maxN: 0,
        mpSpent: 0,
        cuts: 0,
        cutsec: 0,
    };
    // A stall limit under `RideCut` would end a ridden cut as `stalled` first.
    const ok = Tasks.Start(
        bot,
        {
            name: NAME,
            host: HOST,
            preemptAfter: SETTINGS.RideCut,
            stallAfter: SETTINGS.RideCut + 2,
            guard: () => (hpShare(bot) < SETTINGS.LeaveHP ? "hp" : t.guardOut !== undefined ? "guard" : undefined),
            onEnd: (res) => finish(bot, t, res),
        },
        (ctx: Lib.Ctx) => body(bot, t, ctx)
    );
    if (!ok) return false;
    t.aid = Telemetry.NextAid(pid);
    offer.aid = t.aid;
    // The slot's best is the read just begun: its line is the go line, never a second one at the slot's end.
    const m = memoOf(pid);
    m.best = undefined;
    m.prev = undefined;
    m.cur = undefined;
    m.blockKey = r.key;
    running[pid] = t;
    jobLine(bot, t, "start", "trigger");
    return true;
}

/** The row's verb: one frame of the trip; true once it has ended. */
function rowStep(bot: Unit): boolean {
    Tasks.Step(bot, HOST);
    return running[bot.GetPlayerID()] === undefined;
}

/** The hold of the phase the running trip is in (`PHASES`), asked each decider round; the walk's until the verb has labelled one, hard with none running. */
function rowSoft(bot: Unit): boolean {
    const t = running[bot.GetPlayerID()];
    return t !== undefined && holdOf(t.phase ?? "go") === "soft";
}

/** The decider's row (registered in index.ts below the creep row, as the trip table orders it). */
export const ROW: Decider.Row = { name: NAME, switch: "FarmLoop", who: rowWho, tick: rowTick, wants: rowWants, begin: rowBegin, step: rowStep, soft: rowSoft };

/** A trip runs for this hero: the camp's neutrals hitting it are the row's own doing (Chooser's hooks into stock's retreat, farm run and idle check). */
export function Running(bot: Unit): boolean {
    return running[bot.GetPlayerID()] !== undefined;
}
