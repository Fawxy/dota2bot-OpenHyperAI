/**
 * The primed harass cycle, read and logged as a shadow (slice oha-harass-shadow; doctrine D18, docs/reference/theory/creep-aggro.md):
 * no row acts on it. An attack order on an enemy hero draws their lane creeps near the attacker and starts a per-hero cooldown
 * (`AggroOffer.SETTINGS.Cooldown`, 3 s) in which further attack orders draw nothing; given from a spot their creeps would not answer,
 * the order primes the cooldown, and the hero walks in and hits for free until it ends. The question the shadow answers: does the bot,
 * at its own think rate and with its own sight, see such a window before the fact?
 *
 * Every bot hero of both teams, in the laning phase, from laning, farm or idle with no task of ours running and no attack on a hero
 * under way, with no last hit or deny of its own due within `Quiet`:
 * 1. Stage 1 (`PickSpot`): the nearest enemy hero it sees, and the nearest spot within `Step` of the hero clear of their creeps' draw
 *    (`Clear`), outside the enemy hero's reach by `Safe`, within our reach plus `WalkIn` of it, within `OwnNear` of a creep of ours and
 *    outside every enemy tower's reach by `TowerMargin`; the danger read there is not deadly.
 * 2. Stage 2: when a hero walking there at its speed would arrive, the spot is asked again (clear, the enemy seen and within our reach
 *    plus `WalkIn`): the prime would go.
 * 3. The free window: a virtual hero leaves the spot at the prime and chases the enemy at the hero's speed (`Chase`) until the
 *    cooldown ends, swinging once per attack cycle while within reach.
 * One `ev=choice kind=harass src=shadow go=0 why=off want=1` line per cycle, at its end, with stage 1's facts, stage 2's and the free
 * window's, and the fate (`hft`): `ok` (a swing), `noreach` (none), `filled` (their creeps at the spot at the prime), `left` (the
 * enemy beyond reach at the prime), `gone` (the enemy dead or out of sight), `dead`, `retreat` (the real hero died or went to retreat), `ended` (the laning phase ended or a drill took the hero).
 * The real hero's attacks on heroes and mode over the cycle are logged beside it, so its own play can be compared. Orders nothing.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, DamageType, Unit, UnitType } from "bots/ts_libs/dota";
import * as AggroOffer from "bots/FunLib/humaniser/aggro_offer";
import { AttackCycle } from "bots/FunLib/humaniser/creep_offer";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as LaneHits from "bots/FunLib/humaniser/lane_hits";
import * as LaneOffers from "bots/FunLib/humaniser/lane_offers";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as SafeGather from "bots/FunLib/humaniser/safe_gather";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Threat from "bots/FunLib/humaniser/threat";
import * as TripTable from "bots/FunLib/humaniser/states/trip_table";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";

export const SETTINGS = {
    /** Seconds between stage-1 reads per hero, offset by player id (judgement: as the draw's offer). */
    Every: 0.2,
    /** The longest step to the spot (world units; judgement: one second's walk). */
    Step: 300,
    /** Rings of candidate spots, `Ring` apart, `Angles` around each (judgement). */
    Ring: 100,
    Angles: 16,
    /** The walk from the spot towards the enemy the free window may need (world units; judgement: one second's walk). */
    WalkIn: 300,
    /** The spot is this far outside the enemy hero's reach on us (judgement). */
    Safe: 100,
    /** A creep of ours within this of the spot (judgement: the hero stays with its wave). */
    OwnNear: 800,
    /** The spot is this far outside an enemy tower's reach (as the draw's `TowerMargin`). */
    TowerMargin: 100,
    /**
     * Their fighting creeps beyond the draw's `Drawn` plus this of the spot are not drawn. The draw's rig (oha-lane-aggro r1: nearest
     * at 250 or less drew 36 of 37, 250 to 350 7 of 50) measured a draw meant to take creeps; an attack on a hero the hero then walks in
     * on draws farther (harass smoke2, seed 8, the nearest fighting creep at the prime: 350 to 450 drew 11 of 17, 450 to 550 10 of 19,
     * 550 to 700 2 of 27, beyond 700 0 of 10), so 550. Idle ones: beyond the draw's `DrawnIdle`.
     */
    FightMargin: 300,
    /**
     * Stage 1's spot clears both bars by this more than the recheck at the spot asks (rule 5: worth starting is stricter than still
     * possible). Rig harass r1 (seed 25): 27 of 88 attempts were called off at the spot as filled, most after a 0.3 to 0.4 s step, the spot
     * read with its nearest fighting creep at 551 to 577 or idle at 502 to 530 (the picker takes the nearest passing spot, on the
     * bar); judgement: the creeps' drift over such a walk. Round 2, the enemy's bound too (the spot within our reach plus `WalkIn` less
     * this): rig harass r3, the Dire pos5's two ready reps out of three called off as `left` 0.1 s after the read.
     */
    Arrive: 50,
    /** No last hit or deny of the hero's own due within this (s; judgement: the creep row's work comes first). */
    Quiet: 3,
    /** Their hero is "coming for" our creep under `LureHp` of its HP within its reach plus this (judgement). */
    Lure: 300,
    LureHp: 0.5,
    /** Enemy heroes and creeps are read this far from the hero. */
    Radius: 1600,
    /**
     * The meet (the punish, the user 30/11/2026): our first swing is planned to land this long before their hero's wind-up on our creep
     * begins (their attack point before the creep falls into its one hit), our own wind-up counted (judgement: the forecast's error;
     * rig harass r8: planned from the one hit itself, 2 of 4 meets reached the spot after the creep died).
     */
    Lead: 0.2,
    /** The meet is booked (reserved) only once its start is this near (s; judgement: late start, the forecast firms with time). */
    Book: 1.0,
    /** The meet waits at the spot for its prime at most this long past its planned time (s; judgement). */
    Wait: 0.6,
    /**
     * A meet whose start passed this long ago still goes, at once (s): their hero stands at the creep for its turn and attack point
     * after the creep comes into its one hit. Meet probe (rig harass, seed 25, to 3:30): of the reads that found a spot, 60 of 88 had
     * the start passed; judgement, lowered from 0.5 with the plan moved to their wind-up (r8).
     */
    Late: 0.3,
};

/** The modes a cycle may start from (as the draw's row): laning, farm or idle. */
const FROM: Record<number, boolean> = { [BotMode.None]: true, [BotMode.Laning]: true, [BotMode.Farm]: true };

export interface Vec {
    x: number;
    y: number;
}

/** One of their lane creeps as the clearance reads it: its place and whether it is attacking a unit of ours. */
export interface Creep {
    x: number;
    y: number;
    fight: boolean;
}

/** A tower's reach on the hero: centre and reach (attack range, its hull and ours). */
export interface Tower {
    x: number;
    y: number;
    reach: number;
}

function dist(a: Vec, b: Vec): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

/** The nearest fighting and idle creep of theirs to `p` (math.huge for none). */
export function Nearest(this: void, p: Vec, creeps: Creep[]): { fight: number; idle: number } {
    let f = math.huge;
    let i = math.huge;
    for (const c of creeps) {
        const d = dist(p, c);
        if (c.fight) {
            if (d < f) f = d;
        } else if (d < i) i = d;
    }
    return { fight: f, idle: i };
}

/** Whether an attack order on a hero given at `p` draws none of their creeps, each bar raised by `margin` (default 0). */
export function Clear(this: void, p: Vec, creeps: Creep[], margin?: number): boolean {
    const n = Nearest(p, creeps);
    const m = margin ?? 0;
    return n.fight > AggroOffer.SETTINGS.Drawn + SETTINGS.FightMargin + m && n.idle > AggroOffer.SETTINGS.DrawnIdle + m;
}

export interface SpotIn {
    hero: Vec;
    enemy: Vec;
    /** Our reach on the enemy hero, and its reach on us (attack range and both hulls). */
    reach: number;
    theirReach: number;
    creeps: Creep[];
    own: Vec[];
    towers: Tower[];
    /** Whether a candidate is walkable ground (the game's IsLocationPassable in play; absent in tests: every place is). */
    passable?: (this: void, p: Vec) => boolean;
}

export interface Spot extends Vec {
    /** The step to it from the hero, and its distance to the enemy hero. */
    step: number;
    d: number;
}

/** Stage 1's spot: the nearest candidate within `Step` that passes every place check, then the one nearest the enemy; undefined for none. */
export function PickSpot(this: void, s: SpotIn): Spot | undefined {
    let best: Spot | undefined;
    for (let r = 0; r <= SETTINGS.Step; r += SETTINGS.Ring) {
        const n = r === 0 ? 1 : SETTINGS.Angles;
        for (let a = 0; a < n; a++) {
            const x = s.hero.x + math.cos((2 * math.pi * a) / n) * r;
            const y = s.hero.y + math.sin((2 * math.pi * a) / n) * r;
            const p = { x, y };
            const d = dist(p, s.enemy);
            if (d > s.reach + SETTINGS.WalkIn - SETTINGS.Arrive || d < s.theirReach + SETTINGS.Safe) continue;
            if (!Clear(p, s.creeps, SETTINGS.Arrive)) continue;
            let own = false;
            for (const c of s.own) if (dist(p, c) <= SETTINGS.OwnNear) own = true;
            if (!own) continue;
            let tower = false;
            for (const t of s.towers) if (dist(p, t) < t.reach + SETTINGS.TowerMargin) tower = true;
            if (tower) continue;
            // Last, as the only engine call (rig harass r0: a spot in the trees by the Dire top T1 timed out on its walk).
            if (s.passable !== undefined && !s.passable(p)) continue;
            if (best === undefined || r < best.step || (r === best.step && d < best.d)) best = { x, y, step: r, d };
        }
        if (best !== undefined) return best;
    }
    return best;
}

/** One step of the virtual hero's chase: `move` world units from `h` towards `e`, stopping at `reach` from it. */
export function Chase(this: void, h: Vec, e: Vec, reach: number, move: number): Vec {
    const d = dist(h, e);
    if (d <= reach || d === 0) return h;
    const m = math.min(move, d - reach);
    return { x: h.x + ((e.x - h.x) / d) * m, y: h.y + ((e.y - h.y) / d) * m };
}

/** Their hero's last-hit place on our creep: where it stands now when already within its reach of it, else on the line from the creep to it at that reach. */
export function LastHitPlace(this: void, creep: Vec, enemy: Vec, reach: number): Vec {
    const d = dist(creep, enemy);
    if (d <= reach || d === 0) return { x: enemy.x, y: enemy.y };
    return { x: creep.x + ((enemy.x - creep.x) / d) * reach, y: creep.y + ((enemy.y - creep.y) / d) * reach };
}

/**
 * The meet's times, seconds from now: the prime, so our first swing lands `lead` before their last hit after the walk in from the spot
 * (`walkIn`), and the start, the walk to the spot (`walkSpot`) before it (the late start). A start passed by at most `late` goes now;
 * undefined when it passed longer ago.
 */
export function MeetTimes(this: void, lastHit: number, lead: number, walkSpot: number, walkIn: number, late?: number): { prime: number; start: number } | undefined {
    const prime = lastHit - lead - walkIn;
    const start = prime - walkSpot;
    if (start < -(late ?? 0)) return undefined;
    // Late by at most `late`: it starts now, the prime a walk to the spot from now.
    if (start < 0) return { prime: walkSpot, start: 0 };
    return { prime, start };
}

/** The meet's plan (the punish): our creep their hero is coming for, its last-hit place and the booked times (game seconds). */
export interface Meet {
    creep: Unit;
    place: Vec;
    lastHitAt: number;
    primeAt: number;
    startAt: number;
}

/** One cycle, from stage 1 to its line. */
interface Cycle {
    t0: number;
    lane: number;
    spot: Spot;
    enemy: Unit;
    epid: number;
    reach: number;
    theirReach: number;
    walk: number;
    speed: number;
    cycle: number;
    near0: { fight: number; idle: number };
    lure: boolean;
    due?: number;
    mode: string;
    hp: number;
    tw?: number;
    danger: string;
    from: Vec;
    primeAt?: number;
    near1?: { fight: number; idle: number };
    pe?: number;
    h?: Vec;
    last?: number;
    inAt?: number;
    inSecs: number;
    hits: number;
    nextSwing: number;
    realHit: boolean;
    meet?: Meet;
}

const open: Record<number, Cycle | undefined> = {};
const readAt: Record<number, number | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(open)) open[k as number] = undefined;
    for (const [k] of pairs(readAt)) readAt[k as number] = undefined;
}

function due(pid: number, now: number): boolean {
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

function whole(x: number | undefined): number | undefined {
    return x === undefined || x === math.huge ? undefined : math.floor(x + 0.5);
}

function reachOn(a: Unit, b: Unit): number {
    return Tasks.Verbs()!.attackReach(a as unknown as Lib.TaskUnit, b as unknown as Lib.TaskCreep);
}

/** Whether the hero is attacking an enemy hero now (its own play's harass, or the cooldown already running). */
function onHero(bot: Unit): boolean {
    const tg = bot.GetAttackTarget();
    return tg !== null && tg !== undefined && tg.IsHero() && tg.GetTeam() !== bot.GetTeam();
}

function seen(e: Unit): boolean {
    return !e.IsNull() && e.IsAlive() && e.CanBeSeen();
}

/** Their lane creeps near the hero as the clearance reads them. */
function theirCreeps(bot: Unit): Creep[] {
    const team = bot.GetTeam();
    const out: Creep[] = [];
    for (const c of bot.GetNearbyLaneCreeps(SETTINGS.Radius, true) ?? []) {
        if (!c.IsAlive()) continue;
        const at = c.GetLocation();
        if (at === null || at === undefined) continue;
        const tg = c.GetAttackTarget();
        out.push({ x: at.x, y: at.y, fight: tg !== null && tg !== undefined && tg.GetTeam() === team });
    }
    return out;
}

function line(bot: Unit, c: Cycle, fate: string): void {
    const now = DotaTime();
    const me = bot.GetLocation();
    const task = Tasks.Running(bot);
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "harass"],
        ["go", 0],
        ["want", 1],
        ["why", "off"],
        ["src", "shadow"],
        ["lane", c.lane],
        ["slot", r1(c.t0)],
        ["hep", c.epid],
        ["hft", fate],
        ["hst", c.spot.step],
        ["walk", r2(c.walk)],
        ["hed", whole(c.spot.d)],
        ["hrc", whole(c.reach)],
        ["hre", whole(c.theirReach)],
        ["hcf", whole(c.near0.fight)],
        ["hci", whole(c.near0.idle)],
        ["hlu", c.lure ? 1 : 0],
        ["hdue", c.due !== undefined ? r1(c.due) : undefined],
        ["mode", c.mode],
        ["hhp", r2(c.hp)],
        ["htw", whole(c.tw)],
        ["hdl", c.danger],
        ["hpt", c.primeAt !== undefined ? r1(c.primeAt - c.t0) : undefined],
        ["hpf", c.near1 !== undefined ? whole(c.near1.fight) : undefined],
        ["hpi", c.near1 !== undefined ? whole(c.near1.idle) : undefined],
        ["hpe", whole(c.pe)],
        ["hin", c.inAt !== undefined && c.primeAt !== undefined ? r1(c.inAt - c.primeAt) : undefined],
        ["hir", c.primeAt !== undefined ? r1(c.inSecs) : undefined],
        ["hhit", c.primeAt !== undefined ? c.hits : undefined],
        ["hrh", c.realHit ? 1 : 0],
        ["hrm", HDebug.ModeName(bot.GetActiveMode())],
        ["hrt", task !== undefined ? task.name : undefined],
        ["hmv", me !== null && me !== undefined ? whole(dist(me, c.from)) : undefined],
        ["hlen", r1(now - c.t0)],
    ]);
}

function close(bot: Unit, pid: number, fate: string): void {
    const c = open[pid];
    if (c === undefined) return;
    open[pid] = undefined;
    line(bot, c, fate);
}

/** A cycle's plan as stage 1 reads it (the shadow's open cycle carries the rest). */
export type Plan = Cycle;

/**
 * Stage 1, the go rule's first bound (worth starting): the hero's situation, the nearest enemy hero it sees and a spot pass, else
 * undefined. The shadow's cycle and the harass row's offer both start from it.
 */
export function ReadNow(bot: Unit): Plan | undefined {
    return start(bot, DotaTime());
}

/**
 * Stage 2, the go rule's second bound (still possible), asked again at the hero's place when it reaches the spot: undefined when
 * the prime may go, else the first failed check: `gone` (the enemy dead or unseen), `filled` (their creeps would be drawn), `left`
 * (the enemy beyond our reach plus the walk-in), `danger` (deadly there). A meet asks the reach on their last-hit place while our
 * creep lives; once it has died (their hit landed) the enemy's own place, as the general read's, to catch the walk back (rig r8).
 */
export function Recheck(bot: Unit, p: Plan): string | undefined {
    if (!seen(p.enemy)) return "gone";
    const loc = bot.GetLocation();
    const here = { x: loc.x, y: loc.y };
    if (!Clear(here, theirCreeps(bot))) return "filled";
    const alive = p.meet !== undefined && !p.meet.creep.IsNull() && p.meet.creep.IsAlive();
    if (p.meet !== undefined && alive) {
        // The meet aims at their last-hit place: the enemy short of it by its own walk in is still coming.
        if (dist(here, p.meet.place) > p.reach + SETTINGS.WalkIn || dist(p.enemy.GetLocation(), p.meet.place) > SETTINGS.Lure) return "left";
    } else if (dist(here, p.enemy.GetLocation()) > p.reach + SETTINGS.WalkIn) return "left";
    if (SafeGather.At(bot, loc, { remember: false, passive: true }).level === "deadly") return "danger";
    return undefined;
}

/** The nearest fighting and idle creep of theirs to the hero's place (math.huge for none). */
export function NearestTo(bot: Unit): { fight: number; idle: number } {
    const loc = bot.GetLocation();
    return Nearest({ x: loc.x, y: loc.y }, theirCreeps(bot));
}

/** Whether the hero is attacking an enemy hero now. */
export function OnHero(bot: Unit): boolean {
    return onHero(bot);
}

/** Whether the unit is alive and seen. */
export function Seen(u: Unit): boolean {
    return seen(u);
}

/** The harass row is on for this hero's team (Ours.Team scopes it). */
export function RowOn(): boolean {
    return Ours.On("LaneHarass");
}

/** A hero the row may act for: a bot whose position the trip table lets act on a `harass` row. */
export function MayOffer(bot: Unit): boolean {
    return bot.IsBot() && TripTable.Does("harass", LaneConfig.PositionOf(bot));
}

/** Stage 1: a fresh cycle when the hero's situation and a spot pass, else undefined. */
function start(bot: Unit, now: number): Cycle | undefined {
    if (!FROM[bot.GetActiveMode()] || Tasks.Running(bot) !== undefined || onHero(bot)) return undefined;
    if (bot.IsChanneling() || bot.IsUsingAbility() || bot.IsCastingAbility()) return undefined;
    const loc = bot.GetLocation();
    const hero = { x: loc.x, y: loc.y };
    let enemy: Unit | undefined;
    let ed = math.huge;
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!seen(e) || e.IsIllusion() || e.GetTeam() === bot.GetTeam()) continue;
        const d = dist(hero, e.GetLocation());
        if (d < ed) {
            ed = d;
            enemy = e;
        }
    }
    if (enemy === undefined) return undefined;
    const reach = reachOn(bot, enemy);
    const theirReach = reachOn(enemy, bot);
    if (ed > reach + SETTINGS.WalkIn + SETTINGS.Step) return undefined;
    const eAt = enemy.GetLocation();
    const creeps = theirCreeps(bot);
    const own: Vec[] = [];
    const mine = bot.GetNearbyLaneCreeps(SETTINGS.Radius, false) ?? [];
    let lure = false;
    for (const c of mine) {
        if (!c.IsAlive()) continue;
        const at = c.GetLocation();
        if (at === null || at === undefined) continue;
        own.push({ x: at.x, y: at.y });
        if (c.GetHealth() < SETTINGS.LureHp * c.GetMaxHealth() && dist(at, eAt) <= reachOn(enemy, c) + SETTINGS.Lure) lure = true;
    }
    const towers = towersNear(bot);
    const passable = (p: Vec): boolean => IsLocationPassable(Vector(p.x, p.y, loc.z));
    const spot = PickSpot({ hero, enemy: { x: eAt.x, y: eAt.y }, reach, theirReach, creeps, own, towers, passable });
    if (spot === undefined) return undefined;
    // The hero's own last hits and denies come first (the creep row sits above any harass row).
    const soon = ownDue(bot, SETTINGS.Quiet);
    if (soon !== undefined && soon < SETTINGS.Quiet) return undefined;
    const danger = SafeGather.At(bot, Vector(spot.x, spot.y, loc.z), { remember: false, passive: true }).level;
    if (danger === "deadly") return undefined;
    const speed = math.max(100, bot.GetCurrentMovementSpeed());
    return {
        t0: now,
        lane: bot.GetAssignedLane(),
        spot,
        enemy,
        epid: enemy.GetPlayerID(),
        reach,
        theirReach,
        walk: spot.step / speed,
        speed,
        cycle: AttackCycle(bot),
        near0: Nearest(spot, creeps),
        lure,
        due: soon,
        mode: HDebug.ModeName(bot.GetActiveMode()),
        hp: bot.GetHealth() / math.max(1, bot.GetMaxHealth()),
        tw: towerGap(spot, towers),
        danger,
        from: hero,
        inSecs: 0,
        hits: 0,
        nextSwing: 0,
        realHit: false,
    };
}

/** A unit's wind-up (s): its attack point times its seconds per attack. */
function windup(u: Unit): number {
    const w = u as Unit & { GetAttackPoint?(): number; GetSecondsPerAttack?(): number };
    if (w.GetAttackPoint === undefined || w.GetSecondsPerAttack === undefined) return 0.3;
    return w.GetAttackPoint() * w.GetSecondsPerAttack();
}

/** Enemy towers near the hero, each reach widened by the hero's hull. */
function towersNear(bot: Unit): Tower[] {
    const hull = bot.GetBoundingRadius();
    const towers: Tower[] = [];
    for (const t of bot.GetNearbyTowers(AggroOffer.SETTINGS.TowerRadius, true) ?? []) {
        const at = t.GetLocation();
        if (at === null || at === undefined) continue;
        towers.push({ x: at.x, y: at.y, reach: WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) + hull });
    }
    return towers;
}

/** The spot's gap to the nearest tower's reach (undefined for none). */
function towerGap(p: Vec, towers: Tower[]): number | undefined {
    let tw: number | undefined;
    for (const t of towers) {
        const g = dist(p, t) - t.reach;
        if (tw === undefined || g < tw) tw = g;
    }
    return tw;
}

/**
 * The hero's soonest own last hit or deny due within `within` s (undefined for none): only what the creep row would take, a deny while
 * `Ours.CreepDeny` is on and a last hit while `Ours.LaneCreeps` is (the user 30/11/2026: the rig forces the meet's fact with the deny off).
 */
function ownDue(bot: Unit, within: number): number | undefined {
    let soon: number | undefined;
    const denies = Ours.On("CreepDeny");
    const hits = Ours.On("LaneCreeps");
    const offers = Tasks.Verbs()!.laneTargets(bot as unknown as Lib.TaskUnit, { radius: LaneHits.READER_RADIUS, within });
    for (const t of offers) {
        if (t.kind === "prehit" || !LaneOffers.Reachable(t)) continue;
        if ((t.kind === "deny" && !denies) || (t.kind === "lasthit" && !hits)) continue;
        if (soon === undefined || t.due < soon) soon = t.due;
    }
    return soon;
}

/**
 * The meet's stage 1 (the punish, the user 30/11/2026): our lane creep, the forecast moment it falls into the one hit of their
 * hero nearest it (`LaneHits`, within its horizon), that hero able to walk into its reach of it by then (so taken to come), their last-hit place, a spot read
 * as stage 1's against that place, and the times (`MeetTimes`). The creep whose start comes first; none of the hero's own last hits
 * or denies due until the cooldown after the prime ends. Undefined when no creep gives one.
 */
/** Diagnosis (rig harass r5: one meet in 23 ready reps): per hero, the furthest step each meet read reached, logged every `ProbeEvery`. */
const MEET_STEPS = ["gate", "enemy", "rows", "lh", "coming", "spot", "late", "own", "danger", "ok"];
const ProbeEvery = 30;
const probe: Record<number, { at: number; n: Record<string, number> } | undefined> = {};

function reached(bot: Unit, step: string): void {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    let p = probe[pid];
    if (p === undefined) {
        p = { at: now, n: {} };
        probe[pid] = p;
    }
    p.n[step] = (p.n[step] ?? 0) + 1;
    if (now - p.at < ProbeEvery) return;
    const fields: Telemetry.Fields<"meet_probe"> = [["pid", pid]];
    for (const k of MEET_STEPS) fields.push([k as any, p.n[k] ?? 0]);
    Telemetry.Event("meet_probe", fields);
    probe[pid] = undefined;
}

function readMeet(bot: Unit, now: number): Cycle | undefined {
    const c = readMeetSteps(bot, now);
    if (Telemetry.IsEnabled()) reached(bot, c.step);
    return c.plan;
}

function readMeetSteps(bot: Unit, now: number): { step: string; plan?: Cycle } {
    const rank: Record<string, number> = {};
    for (let i = 0; i < MEET_STEPS.length; i++) rank[MEET_STEPS[i]] = i;
    let far = "gate";
    const at = (s: string): void => {
        if (rank[s] > rank[far]) far = s;
    };
    if (!FROM[bot.GetActiveMode()] || Tasks.Running(bot) !== undefined || onHero(bot)) return { step: far };
    if (bot.IsChanneling() || bot.IsUsingAbility() || bot.IsCastingAbility()) return { step: far };
    const verbs = Tasks.Verbs();
    if (verbs === undefined) return { step: far };
    const loc = bot.GetLocation();
    const hero = { x: loc.x, y: loc.y };
    const enemies: Unit[] = [];
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (seen(e) && !e.IsIllusion() && e.GetTeam() !== bot.GetTeam() && dist(hero, e.GetLocation()) <= SETTINGS.Radius) enemies.push(e);
    }
    if (enemies.length === 0) return { step: far };
    at("enemy");
    const speed = math.max(100, bot.GetCurrentMovementSpeed());
    const creeps = theirCreeps(bot);
    const towers = towersNear(bot);
    const passable = (p: Vec): boolean => IsLocationPassable(Vector(p.x, p.y, loc.z));
    let best: Cycle | undefined;
    for (const r of LaneHits.Read(bot.GetTeam(), bot.GetAssignedLane())) {
        if (!r.own || !r.creep.IsAlive()) continue;
        const cAt = r.creep.GetLocation();
        if (dist(hero, cAt) > SETTINGS.Radius) continue;
        at("rows");
        // Their hero nearest the creep, coming for it.
        let enemy: Unit | undefined;
        let ed = math.huge;
        for (const e of enemies) {
            const d = dist(cAt, e.GetLocation());
            if (d < ed) {
                ed = d;
                enemy = e;
            }
        }
        if (enemy === undefined) continue;
        const eReach = reachOn(enemy, r.creep);
        const hit = r.creep.GetActualIncomingDamage(enemy.GetAttackDamage(), DamageType.Physical);
        let lh: number | undefined;
        if (verbs.forecastHp(r.forecast, 0) <= hit) lh = 0;
        else for (const h of r.forecast.hits) if (lh === undefined && verbs.forecastHp(r.forecast, h.t) <= hit) lh = h.t;
        if (lh === undefined) continue;
        at("lh");
        // From the forecast alone (the user 30/11/2026, fix 2): their hero is taken to come for it when it can walk into its reach of
        // the creep by the time the creep falls into its one hit (meet probe r6: "within reach plus Lure" read true too late).
        const eSpeed = math.max(100, enemy.GetCurrentMovementSpeed());
        if (math.max(0, ed - eReach) / eSpeed > lh + SETTINGS.Late) continue;
        at("coming");
        const eAt = enemy.GetLocation();
        const place = LastHitPlace({ x: cAt.x, y: cAt.y }, { x: eAt.x, y: eAt.y }, eReach);
        const reach = reachOn(bot, enemy);
        const theirReach = reachOn(enemy, bot);
        const own: Vec[] = [{ x: cAt.x, y: cAt.y }];
        const spot = PickSpot({ hero, enemy: place, reach, theirReach, creeps, own, towers, passable });
        if (spot === undefined) continue;
        at("spot");
        const walk = spot.step / speed;
        const walkIn = math.max(0, dist(spot, place) - reach) / speed;
        // Their wind-up on the creep begins its attack point before the one hit; our swing lands our own attack point after we are in reach.
        const lead = windup(enemy) + SETTINGS.Lead + windup(bot);
        const tm = MeetTimes(lh, lead, walk, walkIn, SETTINGS.Late);
        if (tm === undefined) continue;
        at("late");
        if (best !== undefined && best.meet!.startAt <= now + tm.start) continue;
        best = {
            t0: now,
            lane: bot.GetAssignedLane(),
            spot,
            enemy,
            epid: enemy.GetPlayerID(),
            reach,
            theirReach,
            walk,
            speed,
            cycle: AttackCycle(bot),
            near0: Nearest(spot, creeps),
            lure: true,
            mode: HDebug.ModeName(bot.GetActiveMode()),
            hp: bot.GetHealth() / math.max(1, bot.GetMaxHealth()),
            tw: towerGap(spot, towers),
            danger: "",
            from: hero,
            inSecs: 0,
            hits: 0,
            nextSwing: 0,
            realHit: false,
            meet: { creep: r.creep, place, lastHitAt: now + lh, primeAt: now + tm.prime, startAt: now + tm.start },
        };
    }
    if (best === undefined) return { step: far };
    // The hero's own last hits and denies come first, until the cooldown after the prime ends.
    const window = best.meet!.primeAt - now + AggroOffer.SETTINGS.Cooldown;
    const soon = ownDue(bot, window);
    if (soon !== undefined && soon < window) return { step: far };
    at("own");
    best.due = soon;
    const danger = SafeGather.At(bot, Vector(best.spot.x, best.spot.y, loc.z), { remember: false, passive: true }).level;
    if (danger === "deadly") return { step: far };
    at("danger");
    best.danger = danger;
    at("ok");
    return { step: far, plan: best };
}

/** The meet's stage 1 now (the punish's first read), else undefined. */
export function ReadMeet(bot: Unit): Plan | undefined {
    return readMeet(bot, DotaTime());
}

/** Stages 2 and 3 for an open cycle, each frame the shadow runs; closes it with its fate. */
function advance(bot: Unit, pid: number, c: Cycle, now: number): void {
    if (onHero(bot)) c.realHit = true;
    if (!bot.IsAlive()) return close(bot, pid, "dead");
    if (bot.GetActiveMode() === BotMode.Retreat) return close(bot, pid, "retreat");
    if (!seen(c.enemy)) return close(bot, pid, "gone");
    const eAt = c.enemy.GetLocation();
    const e = { x: eAt.x, y: eAt.y };
    if (c.primeAt === undefined) {
        if (now < c.t0 + c.walk) return;
        const creeps = theirCreeps(bot);
        c.near1 = Nearest(c.spot, creeps);
        c.pe = dist(c.spot, e);
        if (!Clear(c.spot, creeps)) return close(bot, pid, "filled");
        if (c.pe > c.reach + SETTINGS.WalkIn) return close(bot, pid, "left");
        c.primeAt = now;
        c.h = { x: c.spot.x, y: c.spot.y };
        c.last = now;
        return;
    }
    const dt = now - c.last!;
    c.last = now;
    c.h = Chase(c.h!, e, c.reach, c.speed * dt);
    if (dist(c.h, e) <= c.reach + 1) {
        if (c.inAt === undefined) c.inAt = now;
        c.inSecs += dt;
        // A swing begun inside the cooldown draws nothing; the first one goes as the hero comes into reach.
        if (now >= c.nextSwing) {
            c.hits++;
            c.nextSwing = now + c.cycle;
        }
    }
    if (now >= c.primeAt + AggroOffer.SETTINGS.Cooldown) close(bot, pid, c.hits > 0 ? "ok" : "noreach");
}

/** The shadow's step: every frame for an open cycle, every `Every` for a new one. Reads and logs; nothing is ordered. */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() || !bot.IsBot()) return;
    // Where the row acts, its own line stands in for the shadow's (bot-structure s2).
    if (RowOn() && MayOffer(bot)) return;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const c = open[pid];
    if (c !== undefined) {
        if (Drill.Held(bot) || !LaneConfig.InLaningPhase() || Tasks.Verbs() === undefined) return close(bot, pid, "ended");
        advance(bot, pid, c, now);
        return;
    }
    if (!due(pid, now) || !bot.IsAlive() || Drill.Held(bot) || !LaneConfig.InLaningPhase() || Tasks.Verbs() === undefined) return;
    const n = start(bot, now);
    if (n !== undefined) open[pid] = n;
}
