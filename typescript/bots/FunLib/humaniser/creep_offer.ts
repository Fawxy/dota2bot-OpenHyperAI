/**
 * The lane creep offer (no-creep-unpaid proposal s4a; slice oha-creep-offer), the read behind the creep row. Orders nothing:
 * for each hero `states/trip_table` lets act on a `creep` row it keeps one opportunity per lane creep the engine's `laneTargets`
 * offers (last hits and denies, every kind), answers the offer's three questions on it (`offer.ts`) and writes one
 * `ev=choice kind=creep` line when the creep leaves the hero's nearby lane creep lists: `src=shadow go=0 why=off` unless the
 * row (`creep_row.ts`, handed in by index.ts through SetRow so this read imports no row) noted a decision on it, then
 * `src=own` with the row's `go` and `why`.
 *
 * The answers are kept as they stood when `Arrive` first said ok, else at the largest slack seen (`want` says which).
 * Everything the line needs is stored while the creep is listed: a handle that is not in this tick's lists is only a table
 * key here, never called (BACKLOG 0.14).
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { Lane, Unit, UnitType, Vector as Vec } from "bots/ts_libs/dota";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as LaneHits from "bots/FunLib/humaniser/lane_hits";
import * as LaneOffers from "bots/FunLib/humaniser/lane_offers";
import * as LaneRead from "bots/FunLib/humaniser/lane_read";
import * as Offer from "bots/FunLib/humaniser/offer";
import * as SpellReady from "bots/FunLib/humaniser/spell_ready";
import * as SpellSecure from "bots/FunLib/humaniser/spell_secure";
import type * as SpellAim from "bots/FunLib/humaniser/spell_aim";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

export const SETTINGS = {
    /**
     * Seconds between a hero's reads, the six cores offset by player id so they do not read on one frame (judgement: the step
     * cost 8.6 to 10.2% of script time at ten reads a second). What the lower rate loses: the window's edges and the close are
     * read to this interval, `atk` is sampled once an interval, and a creep offered and gone inside one interval is missed.
     * The offset is `pid % 2` (the tick gives an interval two slots), so two of a team's three cores read on the same frame.
     */
    Every: 0.2,
    /** A later read replaces the best-slack snapshot only by this much (s): the snapshot's reads cost more than a tick's (judgement). */
    SlackStep: 0.1,
    /** A slack above this reads as this in the line (the engine's `dies` is infinite for a creep nothing is hitting; judgement). */
    SlackCap: 99,
    /** Towers are read this far from the hero: the reader radius plus a tower's reach, rounded up (judgement). */
    TowerRadius: 2500,
    /**
     * The spell read forecasts the creep's HP only while its HP now is at most this many times a spell's damage after resistance;
     * above it the spell cannot kill within a landing's few seconds (judgement: the forecast is the read's dearest call).
     */
    SpellBand: 2,
};

type Timed = Unit & { GetSecondsPerAttack?(): number };

/**
 * Where the hero's attack on the creep starts without a move: the engine's `attackReach` (attack range and both hulls), the one
 * fact the engine's walk and last-hit verb, this read and the row all use (ARCHITECTURE.md rule 1).
 */
export function Reach(bot: Unit, creep: Unit): number {
    return Tasks.Verbs()!.attackReach(bot as unknown as Lib.TaskUnit, creep as unknown as Lib.TaskCreep);
}

/** The unit's attack cycle (s, `GetSecondsPerAttack`); 1 where the handle has none. */
export function AttackCycle(u: Unit): number {
    return (u as Timed).GetSecondsPerAttack?.() ?? 1;
}

/**
 * laneTargets' `within` for the hero: the engine's default 1 s, or one own attack cycle when longer, so a creep is offered by
 * the time the creep row may go on it (it goes once due within the walk plus one cycle, creep_row.ts `Due`). For a hero the row acts
 * on, also the row's own lead when that is longer (`SetRow`'s `lead`, creep_row.ts `EarlyLead`); a hero it is off for asks as before.
 */
export function Within(bot: Unit): number {
    return math.max(1, AttackCycle(bot), rowLead === undefined ? 0 : rowLead(bot));
}

/**
 * The read's parts, timed as `CO:<part>` rows when the perf probe is on (kind `step`; PerfStep returns the function itself with the
 * probe off). Made on first use: the probe's clock is chosen at the first PerfStep.
 */
interface Parts {
    targets: (this: void, bot: Lib.TaskUnit) => Lib.Verbs.LaneTarget[];
    lists: (this: void, bot: Unit) => { listed: LuaTable<Unit, boolean>; theirs: Unit[] };
    snapshot: (this: void, bot: Unit, f: Frame, t: Lib.Verbs.LaneTarget, slack: number, others: Offer.Other[]) => Snap;
    race: (this: void, bot: Unit, creep: Unit) => [string, number | undefined];
    spell: (this: void, bot: Unit, f: Frame, creep: Unit) => SpellSecure.Answer[];
}
let parts: Parts | undefined;

/** The answers and facts as they stood at one read of the creep. */
interface Snap {
    walk: number;
    due: number;
    dies: number;
    slk: number;
    hpp: number;
    mode: string;
    crhp: number;
    given: Offer.Given;
    path: Offer.PathCostAnswer;
    /** Whose hit the forecast says kills the creep: me, mate, foe, creep, tower, none; and when. */
    kb: string;
    kt?: number;
    md: number;
    /** The highest hit among visible enemy heroes within their own range of the creep, and how many are. */
    ed: number;
    ein: number;
    /** Enemy heroes whose hit is at least ours that can be in their own range of the creep before it comes due, and the soonest (s). */
    erc: number;
    ert?: number;
    /** The creep is inside one of our towers' attack range. */
    otw: boolean;
    /** `GetHeightLevel` of the hero, the stand spot and the creep (undefined when the API gives none), the hero's attack range, and each listed enemy's `pid:level` in `en`'s order. */
    hh?: number;
    sh?: number;
    ch?: number;
    ra: number;
    enh?: string;
}

/** The spell read's best answer on the creep at one read (SpellSecure.Best), as the line writes it. */
interface SpellSnap {
    name: string;
    shape: string;
    key: boolean;
    gap: number;
    land: number;
    taken: number;
    hp: number;
    over: number;
    also: number;
    mana: number;
    cd: number;
    /** The spells the read weighed. */
    n: number;
    /** `p` and `n` (slice oha-spell-aim): the geometry kind, the creep's distance from the aimed hit's centre, other creeps of theirs hit, heroes hit aimed straight at the creep. */
    geom?: string;
    off?: number;
    others?: number;
    centre?: number;
}

interface Opp {
    creep: Unit;
    lane: number;
    first: number;
    ck: string;
    who: string;
    okFrom?: number;
    okTo?: number;
    snap: Snap;
    atk: boolean;
    /** Set by the row (Candidate.note): it started an attempt on this creep, the seconds from `first` to that start, and the walk then. */
    go?: boolean;
    gat?: number;
    gw?: number;
    /** The attempt id the row allocated at the go (Telemetry.NextAid), on the go line. */
    aid?: number;
    /**
     * The row's reason for not going: the first it gave once the creep was about to come due (`early` is replaced by the next
     * reason; any other stays, so a creep refused for the race and later unreachable reads `race`, not `late`). Undefined
     * while the row has said nothing (the line then reads `off`).
     */
    why?: string;
    /** The row's latest reason for not going, as given at its last read of the creep (`early` and `kind` included); the line's `lw`. */
    last?: string;
    /**
     * Their creep only: the spell read's answer, kept from the first read at which a spell would kill it (`spFrom`, and `spTo` the
     * last such read), else from the read at which a spell came closest. Undefined while the hero held no creep spell at any read.
     */
    sp?: SpellSnap;
    spFrom?: number;
    spTo?: number;
    /**
     * Set by the row's cast pass (Candidate.noteCast, Ours.CreepSpells): it cast on this creep (`cgo`, with its attempt id `caid`),
     * else its latest reason for not casting while the attack could not take the creep (`cwhy`). Both undefined: never weighed.
     */
    cgo?: boolean;
    caid?: number;
    cwhy?: string;
    /** The value rule's shadow (Candidate.noteValue): kept from the first read at which it would cast (`vFrom`), else the latest read. */
    v?: ValueSnap;
    vFrom?: number;
    /** The cast with a walk (Candidate.noteWalk): kept from the first read at which one passed (`wFrom`), else the latest read. */
    w?: WalkSnap;
    wFrom?: number;
}

/** The cast with a walk on a creep at one read (creep_row.ts castPass, slice oha-cast-walk): a pick that walks, or why none passed. */
export interface WalkSnap {
    go: boolean;
    why?: string;
    secs?: number;
    also?: number;
    both?: boolean;
    spell?: string;
    cover?: number;
    /** A cast from where the hero stood passed too: the walk was taken for the hero hit. */
    over?: boolean;
}

/** What the row's walk rule reads about a stand (`Candidate.standFacts`): the walk's path cost and what the hero gives up where it stands. */
export interface StandFacts {
    path: Offer.PathCostAnswer;
    given: Offer.Given;
}

/** The value rule's read on a creep at one read (creep_row.ts `valueNote`, cast-on-marginal-gold proposal s5 step 1). */
export interface ValueSnap {
    /** The rule would cast; else `why`: its own `gain`, `floor`, `tower`, or the cast's gate that stopped it (cw's set). */
    go: boolean;
    why?: string;
    cell: string;
    gold: number;
    /** `a` the API's bounty, `t` the kind's table value. */
    gs: string;
    p: number;
    gain?: number;
    bar?: number;
    left?: number;
    tower: boolean;
    /** The attack could still take the creep at this read: a cast today's rule never weighs. */
    added: boolean;
    spell?: string;
    mana?: number;
}

/**
 * One creep offered to the hero at this read, handed to the row. `creep` is listed this read, so its handle may be called
 * now. `facts` reads the offer's answers afresh (once a read); `note` records the row's decision for the line.
 */
export interface Candidate {
    t: Lib.Verbs.LaneTarget;
    creep: Unit;
    cid: number;
    ck: string;
    arrive: Offer.Arrival;
    facts(this: void): Snap;
    note(this: void, go: boolean, why?: string, aid?: number): void;
    /** Their creep: every creep spell's answer at this read (computed once a read, shared with the shadow); a deny: none. */
    spells(this: void): SpellSecure.Answer[];
    /** The row's cast pass on this creep: it cast (`aid`), or why not. */
    noteCast(this: void, go: boolean, why?: string, aid?: number): void;
    /** The value rule's shadow on this creep at this read; `valued` true once a read said it would cast (later reads are not kept). */
    noteValue(this: void, v: ValueSnap): void;
    valued(this: void): boolean;
    /** The walk to `stand` taking `walk` seconds: its path cost (as the attack's stand spot's) and the targets given up over the walk there and back. */
    standFacts(this: void, stand: SpellSecure.Place, walk: number): StandFacts;
    /** The cast with a walk on this creep at this read (kept as `Opp.w` says). */
    noteWalk(this: void, w: WalkSnap): void;
}

export type RowHook = (this: void, bot: Unit, cands: Candidate[]) => void;
let rowHook: RowHook | undefined;
/** Whether the row wants the read for this hero with telemetry off (the read itself writes lines only with telemetry on). */
let rowWants: ((this: void, bot: Unit) => boolean) | undefined;

/** The seconds the row wants a creep offered ahead of (0: none), asked of a hero whose row is on; heroes it is off for keep `Within`'s own. */
let rowLead: ((this: void, bot: Unit) => number) | undefined;

/** index.ts: the row's decision, asked at every read with the hero's candidates, and how far ahead it wants creeps offered. */
export function SetRow(hook: RowHook | undefined, wants?: (this: void, bot: Unit) => boolean, lead?: (this: void, bot: Unit) => number): void {
    rowHook = hook;
    rowWants = wants;
    rowLead = lead;
}

/** pid -> the read interval the hero last read in. */
const readAt: Record<number, number | undefined> = {};

/** pid -> creep id -> its opportunity. */
const opps: Record<number, Record<number, Opp | undefined> | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(opps)) opps[k as number] = undefined;
    for (const [k] of pairs(readAt)) readAt[k as number] = undefined;
    parts = undefined;
}

/** Whether this hero's read is due: once per interval, the heroes' intervals offset by player id. */
function due(pid: number, now: number): boolean {
    // The epsilon keeps a clock a hair under a boundary (100.2 / 0.2) in the interval it belongs to.
    const n = math.floor((now + (pid % 2) * (SETTINGS.Every / 2)) / SETTINGS.Every + 1e-6);
    if (readAt[pid] === n) return false;
    readAt[pid] = n;
    return true;
}

function r1(x: number): number {
    return math.floor(x * 10 + 0.5) / 10;
}

function r2(x: number): number {
    return math.floor(x * 100 + 0.5) / 100;
}

function dist(a: { x: number; y: number }, b: { x: number; y: number }): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

/** A bot the read covers: any of the five positions. Whether the row lets the hero act is the trip table's and the row's own (`CreepRow.On`), not this. */
export function MayOffer(bot: Unit): boolean {
    if (!bot.IsBot()) return false;
    const pos = LaneConfig.PositionOf(bot);
    return pos !== undefined && pos >= 1 && pos <= 5;
}

function enemyFormat(es: Offer.EnemyCost[]): string {
    const out: string[] = [];
    for (const e of es) out.push(`${e.pid}:${math.floor(e.dist)}:${math.floor(e.range)}:${math.floor(e.dmg)}:${r2(e.spa)}:${r2(e.exp)}`);
    return out.join(";");
}

function line(bot: Unit, o: Opp): void {
    const s = o.snap;
    const want = o.okFrom !== undefined;
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "creep"],
        ["aid", o.go === true ? o.aid : o.cgo === true ? o.caid : undefined],
        ["go", o.go === true ? 1 : 0],
        ["want", want ? 1 : 0],
        ["why", o.go === true ? undefined : o.why ?? "off"],
        ["lw", o.go === true ? undefined : o.last],
        ["src", o.go === true || o.why !== undefined ? "own" : "shadow"],
        ["lane", o.lane],
        ["slot", o.first],
        ["cid", Telemetry.CreepId(o.creep)],
        ["ck", o.ck],
        ["who", o.who],
        ["wo", o.okFrom !== undefined ? r1(o.okFrom - o.first) : undefined],
        ["wl", o.okFrom !== undefined && o.okTo !== undefined ? r1(o.okTo - o.okFrom) : undefined],
        ["walk", r2(s.walk)],
        ["due", r2(s.due)],
        ["dies", s.dies === math.huge ? -1 : r2(s.dies)],
        ["slk", r2(math.min(s.slk, SETTINGS.SlackCap))],
        ["hpp", r2(s.hpp)],
        ["mode", s.mode],
        ["crhp", math.floor(s.crhp)],
        ["g2", s.given.due],
        ["g2r", s.given.ranged],
        ["pc", s.path.creeps],
        ["pd", math.floor(s.path.cdps + 0.5)],
        ["ptw", s.path.tower ? 1 : 0],
        ["eh", s.path.covering],
        ["exs", r2(s.path.exposure)],
        ["en", enemyFormat(s.path.enemies)],
        ["kb", s.kb],
        ["kt", s.kt !== undefined ? r2(s.kt) : undefined],
        ["md", math.floor(s.md)],
        ["ed", math.floor(s.ed)],
        ["ein", s.ein],
        ["atk", o.atk ? 1 : 0],
        ["erc", s.erc],
        ["ert", s.ert !== undefined ? r2(s.ert) : undefined],
        ["otw", s.otw ? 1 : 0],
        ["gat", o.gat !== undefined ? r1(o.gat) : undefined],
        ["gw", o.gw !== undefined ? r2(o.gw) : undefined],
        ["hh", s.hh],
        ["sh", s.sh],
        ["ch", s.ch],
        ["ra", math.floor(s.ra)],
        ["enh", s.enh],
        ...spellFields(o),
        ["cg", o.cgo === true ? 1 : o.cwhy !== undefined ? 0 : undefined],
        ["cw", o.cgo === true ? undefined : o.cwhy],
        ...valueFields(o),
        ...walkFields(o),
    ]);
}

function walkFields(o: Opp): Telemetry.Fields<"choice"> {
    const w = o.w;
    if (w === undefined) return [];
    return [
        ["wk", w.go ? 1 : 0],
        ["wf", o.wFrom !== undefined ? r1(o.wFrom - o.first) : undefined],
        ["ww", w.go ? undefined : w.why],
        ["wg", w.secs !== undefined ? r2(w.secs) : undefined],
        ["wz", w.also],
        ["wb", w.both === undefined ? undefined : w.both ? 1 : 0],
        ["wn", w.spell],
        ["wc", w.cover],
        ["wp", w.over === undefined ? undefined : w.over ? 1 : 0],
    ];
}

function valueFields(o: Opp): Telemetry.Fields<"choice"> {
    const v = o.v;
    if (v === undefined) return [];
    return [
        ["vk", v.go ? 1 : 0],
        ["va", o.vFrom !== undefined ? r1(o.vFrom - o.first) : undefined],
        ["vw", v.go ? undefined : v.why],
        ["vc", v.cell],
        ["vad", v.added ? 1 : 0],
        ["vgd", math.floor(v.gold + 0.5)],
        ["vgs", v.gs],
        ["vp", r2(v.p)],
        ["vv", v.gain !== undefined ? r1(v.gain) : undefined],
        ["vb", v.bar !== undefined ? r1(v.bar) : undefined],
        ["vm", v.left !== undefined ? r2(v.left) : undefined],
        ["vt", v.tower ? 1 : 0],
        ["vs", v.spell],
        ["vsm", v.mana !== undefined ? math.floor(v.mana + 0.5) : undefined],
    ];
}

function spellFields(o: Opp): Telemetry.Fields<"choice"> {
    const p = o.sp;
    if (p === undefined) return [];
    const kill = o.spFrom !== undefined;
    return [
        ["sp", p.name],
        ["sx", p.shape],
        ["sy", p.key ? "k" : "d"],
        ["sk", kill ? 1 : 0],
        ["sa", kill ? r1(o.spFrom! - o.first) : undefined],
        ["sw", kill && o.spTo !== undefined ? r1(o.spTo - o.spFrom!) : undefined],
        ["sg", math.floor(p.gap + 0.5)],
        ["sl", r2(p.land)],
        ["sd", math.floor(p.taken + 0.5)],
        ["sf", math.floor(p.hp + 0.5)],
        ["sm", math.floor(p.mana + 0.5)],
        ["sr", math.floor(p.over + 0.5)],
        ["sc", r1(p.cd)],
        ["sz", p.also],
        ["sn", p.n],
        ["sq", p.geom],
        ["sv", p.off !== undefined ? math.floor(p.off + 0.5) : undefined],
        ["so", p.others],
        ["su", p.centre],
    ];
}

function hasOpen(pid: number): boolean {
    const m = opps[pid];
    if (m === undefined) return false;
    for (const [] of pairs(m)) return true;
    return false;
}

function closeAll(bot: Unit, pid: number): void {
    const m = opps[pid];
    if (m === undefined) return;
    for (const [cid, o] of pairs(m)) {
        line(bot, o);
        m[cid] = undefined;
    }
}

const LANES: Lane[] = [Lane.Top, Lane.Mid, Lane.Bot];

/** The creep's lane row in the lane read, the hero's own lane tried first. */
function rowOf(bot: Unit, creep: Unit): LaneHits.CreepHits | undefined {
    const team = bot.GetTeam();
    const own = bot.GetAssignedLane();
    const first = LaneHits.Of(team, own, creep);
    if (first !== undefined) return first;
    for (const lane of LANES) {
        if (lane === own) continue;
        const r = LaneHits.Of(team, lane, creep);
        if (r !== undefined) return r;
    }
    return undefined;
}

/** What one call reads about the world, once, when a snapshot first needs it. */
interface Frame {
    hero: { x: number; y: number };
    speed: number;
    hull: number;
    enemyCreeps: Unit[];
    towers?: Offer.PathTower[];
    /** Our towers, `reach` their attack range plus the tower's hull (the creep's hull is added per creep). */
    ownTowers?: Offer.PathTower[];
    creeps?: Offer.PathCreep[];
    enemies?: Offer.PathEnemy[];
    /** `pid:level` of each entry of `enemies`, in its order. */
    enemyHeights?: string[];
    /** The hero's creep spells (SpellReady.CreepSpellsOf), read once a call when a creep of theirs is offered. */
    spells?: SpellReady.CreepSpells;
    /** Each creep's spell answers this call (`answersOf`), shared by the row's cast pass and the shadow. */
    answers?: LuaTable<Unit, SpellSecure.Answer[]>;
    foes?: SpellSecure.Foe[];
    /** The units behind `enemies`, in its order. */
    enemyUnits?: Unit[];
    /** Slice oha-spell-aim, read when a point or no-target spell is aimed: the seen enemy heroes with velocities, and their creeps' places. */
    movers?: SpellSecure.Moving[];
    others?: LuaTable<Unit, SpellSecure.Foe>;
}

/** The terrain height level at a place; undefined when the API is absent or gives no number. */
function heightAt(x: number, y: number): number | undefined {
    const [ok, h] = pcall(GetHeightLevel, Vector(x, y, 0));
    return ok && type(h) === "number" ? (h as number) : undefined;
}

function towersOf(bot: Unit, f: Frame): Offer.PathTower[] {
    if (f.towers !== undefined) return f.towers;
    const out: Offer.PathTower[] = [];
    for (const t of bot.GetNearbyTowers(SETTINGS.TowerRadius, true)) {
        const at = t.GetLocation();
        if (at === null || at === undefined) continue;
        out.push({ x: at.x, y: at.y, reach: t.GetAttackRange() + t.GetBoundingRadius() + f.hull });
    }
    f.towers = out;
    return out;
}

function ownTowersOf(bot: Unit, f: Frame): Offer.PathTower[] {
    if (f.ownTowers !== undefined) return f.ownTowers;
    const out: Offer.PathTower[] = [];
    for (const t of bot.GetNearbyTowers(SETTINGS.TowerRadius, false)) {
        const at = t.GetLocation();
        if (at === null || at === undefined) continue;
        out.push({ x: at.x, y: at.y, reach: t.GetAttackRange() + t.GetBoundingRadius() });
    }
    f.ownTowers = out;
    return out;
}

function creepsOf(f: Frame): Offer.PathCreep[] {
    if (f.creeps !== undefined) return f.creeps;
    const out: Offer.PathCreep[] = [];
    for (const c of f.enemyCreeps) {
        // The API has returned nil here in games; likely a fogged creep, still listed and alive but with no location (see `gone` in the engine's lasthit.ts).
        const at = c.GetLocation();
        if (at === null || at === undefined) continue;
        const spa = (c as Timed).GetSecondsPerAttack?.() ?? 1;
        out.push({ x: at.x, y: at.y, reach: c.GetAcquisitionRange() + c.GetBoundingRadius() + f.hull, dps: c.GetAttackDamage() / math.max(spa, 0.1) });
    }
    f.creeps = out;
    return out;
}

function enemiesOf(f: Frame): Offer.PathEnemy[] {
    if (f.enemies !== undefined) return f.enemies;
    const out: Offer.PathEnemy[] = [];
    const hs: string[] = [];
    const units: Unit[] = [];
    f.enemyUnits = units;
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!e.IsAlive() || e.IsIllusion() || !e.CanBeSeen()) continue;
        const at = e.GetLocation();
        if (at === null || at === undefined) continue;
        units.push(e);
        out.push({ x: at.x, y: at.y, pid: e.GetPlayerID(), range: e.GetAttackRange(), hull: e.GetBoundingRadius(), dmg: e.GetAttackDamage(), spa: (e as Timed).GetSecondsPerAttack?.() ?? 1, speed: e.GetCurrentMovementSpeed() });
        hs.push(`${e.GetPlayerID()}:${heightAt(at.x, at.y) ?? "-"}`);
    }
    f.enemies = out;
    f.enemyHeights = hs;
    return out;
}

/** Whose hit the forecast says kills the creep, and when. */
function race(bot: Unit, creep: Unit): [string, number | undefined] {
    const row = rowOf(bot, creep);
    if (row === undefined) return ["none", undefined];
    const k = LaneHits.KillingHit(row);
    if (k === undefined) return ["none", undefined];
    if (k.by === "tower") return ["tower", k.t];
    if (k.by === "creep") return ["creep", k.t];
    const a = k.attacker as unknown as Unit;
    if (a === bot) return ["me", k.t];
    return [a.GetTeam() === bot.GetTeam() ? "mate" : "foe", k.t];
}

function snapshot(bot: Unit, f: Frame, t: Lib.Verbs.LaneTarget, slack: number, others: Offer.Other[]): Snap {
    const creep = t.creep as unknown as Unit;
    const at = creep.GetLocation();
    const spot = Offer.StandSpot(f.hero, at, Reach(bot, creep));
    const path = Offer.PathCost({ from: f.hero, spot, speed: f.speed, hull: f.hull, creeps: creepsOf(f), towers: towersOf(bot, f), enemies: enemiesOf(f) });
    let ed = 0;
    let ein = 0;
    let erc = 0;
    let ert: number | undefined;
    const md = bot.GetAttackDamage();
    const hull = creep.GetBoundingRadius();
    for (const e of enemiesOf(f)) {
        const gap = dist(e, at) - (e.range + e.hull + hull);
        // The race: an enemy hero whose hit is at least ours and who can stand in its own range of the creep before it comes
        // due for us (the enemy walking straight at its speed).
        const reach = math.max(0, gap) / math.max(100, e.speed ?? 300);
        if (e.dmg >= md && reach <= t.due) {
            erc++;
            if (ert === undefined || reach < ert) ert = reach;
        }
        if (gap > 0) continue;
        ein++;
        if (e.dmg > ed) ed = e.dmg;
    }
    const [kb, kt] = parts!.race(bot, creep);
    let otw = false;
    for (const tw of ownTowersOf(bot, f)) {
        if (dist(tw, at) <= tw.reach + hull) {
            otw = true;
            break;
        }
    }
    const hs = f.enemyHeights ?? [];
    return {
        walk: t.walk,
        due: t.due,
        dies: t.dies,
        slk: slack,
        hpp: bot.GetHealth() / math.max(bot.GetMaxHealth(), 1),
        mode: HDebug.ModeName(bot.GetActiveMode()),
        crhp: creep.GetHealth(),
        given: Offer.GivenUp(others, 2 * t.walk + LaneOffers.ARRIVE_SLACK),
        path,
        kb,
        kt,
        md,
        ed,
        ein,
        erc,
        ert,
        otw,
        hh: heightAt(f.hero.x, f.hero.y),
        sh: heightAt(spot.x, spot.y),
        ch: heightAt(at.x, at.y),
        ra: bot.GetAttackRange(),
        enh: hs.length > 0 ? hs.join(";") : undefined,
    };
}

/**
 * Every creep spell's answer on their creep at this read (SpellSecure). The creep's HP is forecast (the engine's hpForecast, which
 * laneTargets also reads) only within `SpellBand`. `f.spells` is read first (`spellsOf`).
 */
function spellAnswers(bot: Unit, f: Frame, creep: Unit): SpellSecure.Answer[] {
    const cs = f.spells!;
    const answers: SpellSecure.Answer[] = [];
    if (cs.spells.length === 0) return answers;
    const verbs = Tasks.Verbs()!;
    const at = creep.GetLocation();
    const d = dist(f.hero, at);
    const turn = verbs.turnTime(bot as unknown as Lib.TaskUnit, creep as unknown as Lib.TaskCreep);
    const hpNow = creep.GetHealth();
    const mana = bot.GetMana();
    if (f.foes === undefined) {
        const foes: SpellSecure.Foe[] = [];
        for (const e of enemiesOf(f)) foes.push({ x: e.x, y: e.y, hull: e.hull });
        f.foes = foes;
    }
    const timings: SpellSecure.Timing[] = [];
    const takens: number[] = [];
    // Keyed by the spell's index: a Lua array cannot hold the gap a unit-target spell leaves (push(undefined) adds nothing, and every later aim shifts onto the wrong spell).
    const aims = new LuaTable<number, { aim: SpellAim.Aim; centre: number }>();
    // Slice oha-cast-walk: for a spell in band whose cast at the creep hits no enemy hero, the stand from which it hits both.
    const boths = new LuaTable<number, SpellSecure.Cast & { stand: SpellSecure.Place }>();
    let band = false;
    let horizon = 0;
    let moving: SpellSecure.Moving | undefined;
    for (let i = 0; i < cs.spells.length; i++) {
        const s = cs.spells[i];
        let timing: SpellSecure.Timing;
        if (s.shape === "u") timing = SpellSecure.TimingOf(s, d, f.speed, turn);
        else {
            moving ??= movingOf(creep, at);
            const r = SpellSecure.Aimed(s, f.hero, f.speed, turn, moving, moversOf(f), othersOf(f, creep));
            timing = r.timing;
            aims.set(i, r);
        }
        const taken = creep.GetActualIncomingDamage(s.dmg, s.dtype);
        timings.push(timing);
        takens.push(taken);
        if (hpNow <= taken * SETTINGS.SpellBand) {
            band = true;
            horizon = math.max(horizon, timing.land);
            const also = s.shape === "u" ? SpellSecure.AlsoHit(s, f.hero, at, f.foes!) : aims.get(i).aim.also;
            if (also <= 0 && f.foes!.length > 0) {
                moving ??= movingOf(creep, at);
                const b = SpellSecure.Both(s, f.hero, f.speed, turn, moving, moversOf(f), othersOf(f, creep), timing.land);
                if (b !== undefined && b.timing.gap > 0) {
                    boths.set(i, b);
                    horizon = math.max(horizon, b.timing.land);
                }
            }
        }
    }
    // One forecast to the latest landing among the spells in band (the engine caps its horizon at 10 s).
    const forecast = band ? verbs.hpForecast(bot as unknown as Lib.TaskUnit, creep as unknown as Lib.TaskCreep, horizon) : undefined;
    for (let i = 0; i < cs.spells.length; i++) {
        const s = cs.spells[i];
        const timing = timings[i];
        const taken = takens[i];
        const hp = forecast !== undefined && hpNow <= taken * SETTINGS.SpellBand ? verbs.forecastHp(forecast, timing.land) : hpNow;
        const kill = SpellSecure.Kills(hp, taken);
        const over = SpellSecure.OverReserve(mana, s, cs.keys);
        const aimed = aims.get(i);
        const walks = timing.gap > 0;
        if (aimed === undefined) {
            // A unit-target line is from where the hero casts: after a walk, from the stand.
            const stand = walks ? SpellSecure.StandTowards(f.hero, at, timing.gap) : undefined;
            answers.push({ spell: s, timing, taken, hp, kill, over, also: SpellSecure.AlsoHit(s, stand ?? f.hero, at, f.foes), stand });
        }
        else answers.push({ spell: s, timing, taken, hp, kill, over, also: aimed.aim.also, aim: aimed.aim, centre: aimed.centre, stand: walks ? aimed.aim.from : undefined });
        const b = boths.get(i);
        if (b === undefined) continue;
        const bhp = forecast !== undefined ? verbs.forecastHp(forecast, b.timing.land) : hpNow;
        answers.push({ spell: s, timing: b.timing, taken, hp: bhp, kill: SpellSecure.Kills(bhp, taken), over, also: b.also, aim: b.aim, stand: b.stand, both: true });
    }
    return answers;
}

/**
 * The spell read on one creep from where the hero stands now, outside the offer's own call (the creep row's walk to a cast asks it
 * every step, slice oha-cast-walk). The same answers as the read's, on a frame of its own, and `pathTo`: the path cost of the walk from
 * here to a stand, as `Candidate.standFacts` reads it (nothing given up is counted: the hero is already on its way).
 */
export function SpellAnswersNow(bot: Unit, creep: Unit): { answers: SpellSecure.Answer[]; speed: number; pathTo: (this: void, stand: SpellSecure.Place) => StandFacts } {
    const loc = bot.GetLocation();
    const f: Frame = { hero: { x: loc.x, y: loc.y }, speed: math.max(100, bot.GetCurrentMovementSpeed()), hull: bot.GetBoundingRadius(), enemyCreeps: bot.GetNearbyLaneCreeps(LaneHits.READER_RADIUS, true) };
    return {
        answers: answersOf(bot, f, creep),
        speed: f.speed,
        pathTo: (stand: SpellSecure.Place) => ({
            path: Offer.PathCost({ from: f.hero, spot: stand, speed: f.speed, hull: f.hull, creeps: creepsOf(f), towers: towersOf(bot, f), enemies: enemiesOf(f) }),
            given: { due: 0, ranged: 0 },
        }),
    };
}

/** A unit's velocity from the API's extrapolation one second on (0 where the API gives none, as in the unit tests' mocks). */
function velocityOf(u: Unit, at: Vec): [number, number] {
    const ex = (u as Unit & { GetExtrapolatedLocation?(t: number): Vec | undefined }).GetExtrapolatedLocation?.(1);
    if (ex === undefined || ex === null) return [0, 0];
    return [ex.x - at.x, ex.y - at.y];
}

function movingOf(u: Unit, at: Vec): SpellSecure.Moving {
    const [vx, vy] = velocityOf(u, at);
    return { x: at.x, y: at.y, hull: u.GetBoundingRadius(), vx, vy };
}

/** The seen enemy heroes (`enemiesOf`) with their velocities, read once a call when a point or no-target spell is aimed. */
function moversOf(f: Frame): SpellSecure.Moving[] {
    if (f.movers !== undefined) return f.movers;
    enemiesOf(f);
    const out: SpellSecure.Moving[] = [];
    for (const e of f.enemyUnits!) {
        const at = e.GetLocation();
        if (at !== null && at !== undefined) out.push(movingOf(e, at));
    }
    f.movers = out;
    return out;
}

/** Their lane creeps in the hero's list other than `creep`, where they stand: what an aimed cast also hits. */
function othersOf(f: Frame, creep: Unit): SpellSecure.Foe[] {
    if (f.others === undefined) {
        const all = new LuaTable<Unit, SpellSecure.Foe>();
        for (const c of f.enemyCreeps) {
            const at = c.GetLocation();
            if (at !== null && at !== undefined) all.set(c, { x: at.x, y: at.y, hull: c.GetBoundingRadius() });
        }
        f.others = all;
    }
    const out: SpellSecure.Foe[] = [];
    for (const [c, b] of f.others) if (c !== creep) out.push(b);
    return out;
}

/** The hero's creep spells, read once a call (`Frame.spells`). */
function spellsOf(bot: Unit, f: Frame): SpellReady.CreepSpells {
    f.spells ??= SpellReady.CreepSpellsOf(bot);
    return f.spells;
}

/** The read's answers on one creep, computed once a call whoever asks first (the row's cast pass or the shadow). */
function answersOf(bot: Unit, f: Frame, creep: Unit): SpellSecure.Answer[] {
    f.answers ??= new LuaTable<Unit, SpellSecure.Answer[]>();
    let as = f.answers.get(creep);
    if (as === undefined) {
        spellsOf(bot, f);
        as = partsOf().spell(bot, f, creep);
        f.answers.set(creep, as);
    }
    return as;
}

/** The best of the read's answers kept on the opportunity as `Opp.sp` says. */
function spellRecord(o: Opp, answers: SpellSecure.Answer[], n: number, now: number): void {
    const best = SpellSecure.Best(answers);
    if (best === undefined) return;
    if (o.spFrom !== undefined) {
        if (best.kill) o.spTo = now;
        return;
    }
    const closer = o.sp === undefined || (best.hp > 0 && (o.sp.hp <= 0 || best.hp - best.taken < o.sp.hp - o.sp.taken));
    if (!best.kill && !closer) return;
    o.sp = {
        name: best.spell.name,
        shape: best.spell.shape,
        key: best.spell.key,
        gap: best.timing.gap,
        land: best.timing.land,
        taken: best.taken,
        hp: best.hp,
        over: best.over,
        also: best.also,
        mana: best.spell.mana,
        cd: best.spell.cd,
        n,
        geom: best.aim !== undefined ? SpellSecure.GeomOf(best.spell).k : undefined,
        off: best.aim?.off,
        others: best.aim?.others,
        centre: best.centre,
    };
    if (best.kill) {
        o.spFrom = now;
        o.spTo = now;
    }
}

function partsOf(): Parts {
    if (parts !== undefined) return parts;
    parts = {
        targets: Telemetry.PerfStep("CO:targets", (bot: Lib.TaskUnit) => Tasks.Verbs()!.laneTargets(bot, { radius: LaneHits.READER_RADIUS, within: Within(bot as unknown as Unit) })),
        lists: Telemetry.PerfStep("CO:lists", (bot: Unit) => {
            const listed = new LuaTable<Unit, boolean>();
            const mine = bot.GetNearbyLaneCreeps(LaneHits.READER_RADIUS, false);
            const theirs = bot.GetNearbyLaneCreeps(LaneHits.READER_RADIUS, true);
            for (const c of mine) listed.set(c, true);
            for (const c of theirs) listed.set(c, true);
            return { listed, theirs };
        }),
        snapshot: Telemetry.PerfStep("CO:snapshot", snapshot),
        race: Telemetry.PerfStep("CO:race", race),
        spell: Telemetry.PerfStep("CO:spell", spellAnswers),
    };
    return parts;
}

/**
 * One call per hero (the tick's ten a second): opens, updates and closes the hero's opportunities. Reads and logs; nothing is
 * ordered.
 */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() && (rowWants === undefined || !rowWants(bot))) return;
    const pid = bot.GetPlayerID();
    if (!due(pid, DotaTime()) || !MayOffer(bot)) return;
    if (!bot.IsAlive() || Drill.Held(bot) || !LaneConfig.InLaningPhase()) {
        closeAll(bot, pid);
        if (rowHook !== undefined) rowHook(bot, []);
        return;
    }
    if (Tasks.Verbs() === undefined) return;
    const P = partsOf();
    const now = DotaTime();
    const targets = P.targets(bot as unknown as Lib.TaskUnit);
    // Nothing offered and nothing open: no creep to list or close.
    if (targets.length === 0 && !hasOpen(pid)) return;
    const { listed, theirs } = P.lists(bot);

    let m = opps[pid];
    if (m !== undefined) {
        for (const [cid, o] of pairs(m)) {
            if (listed.get(o.creep) === true) continue;
            line(bot, o);
            m[cid] = undefined;
        }
    }
    if (targets.length === 0) {
        if (rowHook !== undefined) rowHook(bot, []);
        return;
    }
    if (m === undefined) {
        m = {};
        opps[pid] = m;
    }

    const loc = bot.GetLocation();
    const f: Frame = { hero: { x: loc.x, y: loc.y }, speed: math.max(100, bot.GetCurrentMovementSpeed()), hull: bot.GetBoundingRadius(), enemyCreeps: theirs };
    const atkTarget = bot.GetAttackTarget();
    const slot = math.floor(now * 10) / 10;
    const cands: Candidate[] = [];
    const spellTargets: [Unit, Opp][] = [];

    for (const t of targets) {
        const creep = t.creep as unknown as Unit;
        // Defence only: the engine's laneTargets already leaves out a creep with no location.
        const here = creep.GetLocation();
        if (here === null || here === undefined) continue;
        const cid = Telemetry.CreepId(creep);
        const a = Offer.Arrive(t.walk, LaneOffers.ARRIVE_SLACK, t.dies);
        let o = m[cid];
        const others: Offer.Other[] = [];
        if (o === undefined || (o.okFrom === undefined && (a.ok || a.slack > o.snap.slk + SETTINGS.SlackStep))) {
            for (const x of targets) if (x !== t && x.walk <= 0) others.push({ due: x.due, ranged: x.ranged });
        }
        if (o === undefined) {
            o = {
                creep,
                lane: bot.GetAssignedLane(),
                first: slot,
                ck: LaneRead.CreepKind(creep.GetUnitName()),
                who: t.kind === "deny" ? "o" : "t",
                snap: P.snapshot(bot, f, t, a.slack, others),
                atk: false,
            };
            m[cid] = o;
        } else if (o.okFrom === undefined && (a.ok || a.slack > o.snap.slk + SETTINGS.SlackStep)) {
            o.snap = P.snapshot(bot, f, t, a.slack, others);
        }
        if (a.ok) {
            if (o.okFrom === undefined) o.okFrom = now;
            o.okTo = now;
        }
        if (atkTarget !== null && atkTarget !== undefined && atkTarget === creep) o.atk = true;
        if (t.kind === "lasthit") spellTargets.push([creep, o]);
        if (rowHook !== undefined) cands.push(candidate(bot, f, targets, t, creep, cid, o, a, now));
    }
    if (rowHook !== undefined) rowHook(bot, cands);
    // After the row: the best answer is kept for the line. The row's cast pass (creep_row castPass) may have asked the answers already
    // (`answersOf` keeps them for the call), so an error in the spell read can surface inside the row's hook too.
    if (spellTargets.length === 0) return;
    const cs = spellsOf(bot, f);
    if (cs.spells.length === 0) return;
    for (const [creep, o] of spellTargets) spellRecord(o, answersOf(bot, f, creep), cs.spells.length, now);
}

function candidate(bot: Unit, f: Frame, targets: Lib.Verbs.LaneTarget[], t: Lib.Verbs.LaneTarget, creep: Unit, cid: number, o: Opp, a: Offer.Arrival, now: number): Candidate {
    let fresh: Snap | undefined;
    return {
        t,
        creep,
        cid,
        ck: o.ck,
        arrive: a,
        facts: () => {
            if (fresh === undefined) {
                const others: Offer.Other[] = [];
                for (const x of targets) if (x !== t && x.walk <= 0) others.push({ due: x.due, ranged: x.ranged });
                fresh = partsOf().snapshot(bot, f, t, a.slack, others);
            }
            return fresh;
        },
        spells: () => (t.kind === "lasthit" ? answersOf(bot, f, creep) : []),
        noteCast: (go: boolean, why?: string, aid?: number) => {
            if (o.cgo === true) return;
            if (go) {
                o.cgo = true;
                o.caid = aid;
                o.cwhy = undefined;
            } else o.cwhy = why;
        },
        noteValue: (v: ValueSnap) => {
            if (o.vFrom !== undefined) return;
            o.v = v;
            if (v.go) o.vFrom = now;
        },
        valued: () => o.vFrom !== undefined,
        standFacts: (stand: SpellSecure.Place, walk: number) => {
            const others: Offer.Other[] = [];
            for (const x of targets) if (x !== t && x.walk <= 0) others.push({ due: x.due, ranged: x.ranged });
            return {
                path: Offer.PathCost({ from: f.hero, spot: stand, speed: f.speed, hull: f.hull, creeps: creepsOf(f), towers: towersOf(bot, f), enemies: enemiesOf(f) }),
                given: Offer.GivenUp(others, 2 * walk + LaneOffers.ARRIVE_SLACK),
            };
        },
        noteWalk: (w: WalkSnap) => {
            if (o.wFrom !== undefined) return;
            o.w = w;
            if (w.go) o.wFrom = now;
        },
        note: (go: boolean, why?: string, aid?: number) => {
            if (o.go === true) return;
            if (go) {
                o.go = true;
                o.aid = aid;
                o.gat = now - o.first;
                o.gw = t.walk;
                o.why = undefined;
            } else {
                if (o.why === undefined || o.why === "early") o.why = why;
                o.last = why;
            }
        },
    };
}
