/**
 * The primed harass (doctrine D18; docs/reference/theory/creep-aggro.md), a decider row below the draw, switch Ours.LaneHarass. A hero the
 * trip table lets act on a `harass` row (mid and the supports), with no own last hit or deny due soon and the nearest enemy hero it sees
 * within reach of a spot clear of their creeps' draw, steps to that spot, gives the attack order on the enemy hero there (the order primes
 * the per-hero draw cooldown, `AggroOffer.SETTINGS.Cooldown`: further attack orders inside it draw nothing), hits it inside the cooldown
 * and steps back out of its reach. The read is harass_offer's (`ReadNow`, the go rule's first bound; `Recheck`, the second, at the spot).
 *
 * Phases and holds (ARCHITECTURE rules 8 to 10):
 * 1. `walk`, soft: to the spot (at most the read's `Step`). Valve's attack, item, evasive, defend-ally and retreat may take the hero; the
 *    runner then ends the task `preempted` and a later round asks the go rule afresh. At the spot the go rule's second bound is asked
 *    again (`Recheck`) and, rule 9, an action of the hero's under way is not ordered over.
 * 2. `hit`, hard from the prime (the commit point; `phase=order` on the job line): `Action_AttackUnit(enemy)`, re-given only when the hero
 *    is not attacking the enemy and at most every `Reorder`, the last order by `Free` after the prime, so every order falls inside the
 *    cooldown. It ends at `Free`, or early when the enemy is dead or unseen (`gone`) or beyond our reach plus `Flee` (`fled`).
 * 3. `back`, soft: a walk to `Back` outside the enemy's reach on the line from it through the hero, for at most `BackFor`; then the
 *    next row down (stock's laning, the creep row).
 * The creep row sits above: a creep of ours coming due takes the hero at its own read (`Decider.Offer`), replacing this task.
 *
 * The meet (the punish, the user 30/11/2026) comes first: their hero coming for our creep is met at its last-hit place
 * (`HarassOffer.ReadMeet`), primed so our first swing lands as it stands to hit. Late start, early release: the meet is booked
 * (`Decider.Reserve`, the hero left to Valve) once its start is within the read's `Book`, followed on the forecast every round, and
 * begun at the round its start falls inside; at the spot the hero waits for the planned prime; the hit phase ends as for any cycle.
 * With no meet, the general read (`ReadNow`) as above.
 *
 * Lines: `ev=choice kind=harass src=own go=1` with the attempt's `aid` at the begin (stage 1's facts, as the shadow's line); `ev=job
 * job=harass` start, order and end. The end carries the attacks begun after the prime (`xat`), the enemy's HP lost over the hit phase
 * (`xdh`, any source), the most of their lane creeps naming the hero as their attack target at one step from the prime to the end
 * (`xag`: the draw this row must not take) and the HP the hero lost.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as AggroOffer from "bots/FunLib/humaniser/aggro_offer";
import * as Decider from "bots/FunLib/humaniser/decider";
import type { Reads } from "bots/FunLib/humaniser/reads";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as HarassOffer from "bots/FunLib/humaniser/harass_offer";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

export const SETTINGS = {
    /** The last attack order goes this long after the prime: the cooldown less a margin for the order's queue (judgement). */
    Free: AggroOffer.SETTINGS.Cooldown - 0.3,
    /** Seconds between attack orders when the hero is not attacking the enemy (judgement: as the draw's OrderCap). */
    Reorder: 0.3,
    /** The enemy beyond our reach plus this ends the hit phase (`fled`; judgement: a second's chase). */
    Flee: 300,
    /** The back walk's spot: this far outside the enemy's reach on us (as the read's `Safe`), and its cap in seconds (judgement). */
    Back: 100,
    BackFor: 1.0,
    /** The walk-in's tolerance (world units) and its slack past the read's walk (s; as the draw's). */
    Tolerance: 50,
    WalkSlack: 0.5,
    /** Seconds the row yields after an attempt ends before a new one may start (as the draw's Rest). */
    Rest: 0.5,
    /** A decider round (s; as the creep row's `DeciderRound`): a booked meet is begun at the round its start falls inside. */
    Round: 0.32,
};

/** The task's host: the decider's (farm). */
const HOST = BotMode.Farm;

interface Attempt {
    aid: number;
    t0: number;
    plan: HarassOffer.Plan;
    phase: "walk" | "hit" | "back";
    primeAt?: number;
    attacks: number;
    lastAttack?: number;
    ehp0?: number;
    ehp1?: number;
    peak: number;
    hp0: number;
    orders: number;
    /** Diagnosis (smoke1: their creeps named the hero in 27 of 84 primed attempts): seconds from the prime to the first, its phase, the orders given by then. */
    drawAt?: number;
    drawPhase?: string;
    drawOrders?: number;
}

const running: Record<number, Attempt | undefined> = {};
const endedAt: Record<number, number | undefined> = {};
const pending: Record<number, HarassOffer.Plan | undefined> = {};
/** A meet booked (`Decider.Reserve`) and not yet begun: the late start's wait. */
const booked: Record<number, HarassOffer.Plan | undefined> = {};

export function ResetCache(): void {
    for (const t of [running, endedAt, pending, booked] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
}

export function On(bot: Unit): boolean {
    return HarassOffer.RowOn() && HarassOffer.MayOffer(bot) && !Drill.Held(bot) && LaneConfig.InLaningPhase();
}

function dist(a: { x: number; y: number }, b: { x: number; y: number }): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

function r1(x: number): number {
    return math.floor(x * 10 + 0.5) / 10;
}

type Timed = Unit & { GetLastAttackTime?(): number };

function jobLine(bot: Unit, a: Attempt, phase: string, why: string, extra: Telemetry.Fields<"job"> = []): void {
    const fields: Telemetry.Fields<"job"> = [
        ["pid", bot.GetPlayerID()],
        ["job", "harass"],
        ["aid", a.aid],
        ["phase", phase],
        ["why", why],
        ["host", HOST],
        ["tgt", `hero:${a.plan.epid}`],
    ];
    for (const f of extra) fields.push(f);
    Telemetry.Event("job", fields);
}

/** Their lane creeps naming the hero as their attack target now. */
function onMe(bot: Unit): number {
    let n = 0;
    for (const c of bot.GetNearbyLaneCreeps(HarassOffer.SETTINGS.Radius, true) ?? []) if (c.IsAlive() && c.GetAttackTarget() === bot) n++;
    return n;
}

/** Diagnosis at the prime: the nearest fighting and idle creep of theirs to the hero (absent none). */
function nearAt(bot: Unit): Telemetry.Fields<"job"> {
    const n = HarassOffer.NearestTo(bot);
    return [
        ["xcf", n.fight < math.huge ? math.floor(n.fight) : undefined],
        ["xci", n.idle < math.huge ? math.floor(n.idle) : undefined],
    ];
}

/** One step's reads in the hit and back phases: the attacks the hero began since the prime and the draw on it. */
function watch(bot: Unit, a: Attempt): void {
    const n = onMe(bot);
    if (n > a.peak) a.peak = n;
    if (n > 0 && a.drawAt === undefined && a.primeAt !== undefined) {
        a.drawAt = DotaTime() - a.primeAt;
        a.drawPhase = a.phase;
        a.drawOrders = a.orders;
    }
    const la = (bot as Timed).GetLastAttackTime?.();
    if (la !== undefined && a.primeAt !== undefined && la >= a.primeAt && la !== a.lastAttack) {
        a.attacks++;
        a.lastAttack = la;
    }
}

/** The back walk's spot: `Back` outside the enemy's reach on us, on the line from it through the hero. */
function backSpot(bot: Unit, a: Attempt): ReturnType<typeof Vector> | undefined {
    const e = a.plan.enemy;
    if (!HarassOffer.Seen(e)) return undefined;
    const me = bot.GetLocation();
    const at = e.GetLocation();
    const d = dist(me, at);
    const want = a.plan.theirReach + SETTINGS.Back;
    if (d >= want || d === 0) return undefined;
    return Vector(at.x + ((me.x - at.x) / d) * want, at.y + ((me.y - at.y) / d) * want, me.z);
}

function* back(ctx: Lib.Ctx, bot: Unit, a: Attempt): Lib.TaskBody {
    a.phase = "back";
    const until = ctx.now() + SETTINGS.BackFor;
    while (ctx.now() < until) {
        if (!bot.IsAlive()) return ctx.fail("dead");
        watch(bot, a);
        const p = backSpot(bot, a);
        if (p === undefined) break;
        bot.Action_MoveToLocation(p);
        yield;
    }
    return a.attacks > 0 ? ctx.ok() : ctx.fail("missed", "noreach");
}

/** The hit phase from the prime: attack orders inside the cooldown only, then the back walk. */
function* hit(ctx: Lib.Ctx, bot: Unit, a: Attempt): Lib.TaskBody {
    const e = a.plan.enemy;
    const primeAt = a.primeAt!;
    let orderAt = primeAt;
    let why: string | undefined;
    while (ctx.now() < primeAt + SETTINGS.Free) {
        if (!bot.IsAlive()) return ctx.fail("dead");
        if (!HarassOffer.Seen(e)) {
            why = "gone";
            break;
        }
        watch(bot, a);
        a.ehp1 = e.GetHealth();
        if (GetUnitToUnitDistance(bot, e) > a.plan.reach + SETTINGS.Flee) {
            why = "fled";
            break;
        }
        const now = ctx.now();
        if (bot.GetAttackTarget() !== e && now - orderAt >= SETTINGS.Reorder) {
            bot.Action_AttackUnit(e, false);
            orderAt = now;
            a.orders++;
        }
        yield;
    }
    if (why !== undefined && a.attacks === 0) return ctx.fail("missed", why);
    return yield* back(ctx, bot, a);
}

/** A fresh attempt: the soft walk to the spot, the go rule again, the prime (the commit point), the hits, the back walk. */
function* cycle(ctx: Lib.Ctx, bot: Unit, a: Attempt): Lib.TaskBody {
    const p = a.plan;
    const me = bot.GetLocation();
    if (dist(me, p.spot) > SETTINGS.Tolerance) {
        const r = yield* ctx.walkTo(Vector(p.spot.x, p.spot.y, me.z), { tolerance: SETTINGS.Tolerance, timeout: p.walk + SETTINGS.WalkSlack });
        if (!r.success) return r;
    }
    // The meet primes at its planned time: the hero waits at the spot, at most `Wait` past it.
    const m = p.meet;
    if (m !== undefined) {
        const until = math.min(m.primeAt, ctx.now() + HarassOffer.SETTINGS.Wait);
        while (ctx.now() < until) {
            if (!bot.IsAlive()) return ctx.fail("dead");
            yield;
        }
    }
    const fail = HarassOffer.Recheck(bot, p);
    if (fail !== undefined) return ctx.fail("cancelled", fail);
    // Rule 9: an action of the hero's already under way is not ordered over.
    if (bot.NumQueuedActions() > 0 || bot.IsChanneling() || bot.IsUsingAbility() || bot.IsCastingAbility()) return ctx.fail("cancelled", "acting");
    bot.Action_AttackUnit(p.enemy, false);
    a.primeAt = ctx.now();
    a.phase = "hit";
    a.orders = 1;
    a.ehp0 = p.enemy.GetHealth();
    a.ehp1 = a.ehp0;
    // The draw's cooldown clock is the hero's, read by the draw's go rule too.
    AggroOffer.NoteHeroHit(bot);
    jobLine(bot, a, "order", "go", [
        ["ot", r1(a.primeAt - a.t0)],
        ["td", math.floor(GetUnitToUnitDistance(bot, p.enemy))],
        ["an", onMe(bot)],
        ...nearAt(bot),
    ]);
    return yield* hit(ctx, bot, a);
}

function finish(bot: Unit, res: Lib.Result): void {
    const pid = bot.GetPlayerID();
    const a = running[pid];
    running[pid] = undefined;
    endedAt[pid] = DotaTime();
    if (a === undefined) return;
    const replaced = res.reason === "cancelled" && res.message === "replaced";
    const cut = replaced ? "replaced" : res.reason === "preempted" ? (Decider.LetGo(bot) ? "retreat" : HDebug.ModeName(bot.GetActiveMode())) : undefined;
    jobLine(bot, a, "end", res.success ? "ok" : res.reason, [
        ["msg", res.message],
        ["cut", cut],
        ["xph", a.phase],
        ["ot", a.primeAt !== undefined ? r1(a.primeAt - a.t0) : -1],
        ["xat", a.primeAt !== undefined ? a.attacks : undefined],
        ["xor", a.primeAt !== undefined ? a.orders : undefined],
        ["xdh", a.ehp0 !== undefined && a.ehp1 !== undefined ? math.floor(a.ehp0 - a.ehp1) : undefined],
        ["xag", a.primeAt !== undefined ? a.peak : undefined],
        ["xagt", a.drawAt !== undefined ? math.floor(a.drawAt * 100 + 0.5) / 100 : undefined],
        ["xagp", a.drawPhase],
        ["xago", a.drawOrders],
        ["hp0", a.hp0],
        ["hp1", math.floor(bot.GetHealth())],
        // Diagnosis (rig harass r0: a walk of 73 timed out with the hero 240 the other way): the walk's end state.
        ["xsd", math.floor(dist(bot.GetLocation(), a.plan.spot))],
        ["xmd", math.floor(dist(bot.GetLocation(), a.plan.from))],
        ["xact", (bot as unknown as { GetCurrentActionType(): number }).GetCurrentActionType()],
    ]);
}

/** The opportunity's line where the row acts: stage 1's facts at the begin (`src=own go=1`), the shadow's fields. */
function choiceLine(bot: Unit, a: Attempt): void {
    const p = a.plan;
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "harass"],
        ["aid", a.aid],
        ["go", 1],
        ["want", 1],
        ["src", "own"],
        ["lane", p.lane],
        ["slot", r1(p.t0)],
        ["hep", p.epid],
        ["hst", p.spot.step],
        ["walk", math.floor(p.walk * 100 + 0.5) / 100],
        ["hed", math.floor(p.spot.d + 0.5)],
        ["hrc", math.floor(p.reach + 0.5)],
        ["hre", math.floor(p.theirReach + 0.5)],
        ["hcf", p.near0.fight < math.huge ? math.floor(p.near0.fight + 0.5) : undefined],
        ["hci", p.near0.idle < math.huge ? math.floor(p.near0.idle + 0.5) : undefined],
        ["hlu", p.lure ? 1 : 0],
        ["hdue", p.due !== undefined ? r1(p.due) : undefined],
        ["mode", p.mode],
        ["hhp", math.floor(p.hp * 100 + 0.5) / 100],
        ["htw", p.tw !== undefined ? math.floor(p.tw + 0.5) : undefined],
        ["hdl", p.danger],
        ["hmt", p.meet !== undefined ? 1 : 0],
        ["hlt", p.meet !== undefined ? r1(p.meet.lastHitAt - p.t0) : undefined],
        ["hpw", p.meet !== undefined ? r1(p.meet.primeAt - p.t0) : undefined],
    ]);
}

function target(p: HarassOffer.Plan): string {
    return `hero:${p.epid}`;
}

function offerOf(bot: Unit, p: HarassOffer.Plan): Decider.Offer {
    const loc = bot.GetLocation();
    const wait = p.meet !== undefined ? math.max(0, p.meet.primeAt - p.meet.startAt - p.walk) : 0;
    // The spot, held for the walk, the meet's wait, the hit phase and the back walk.
    return { tgt: target(p), at: Vector(p.spot.x, p.spot.y, loc.z), secs: p.walk + wait + SETTINGS.Free + SETTINGS.BackFor };
}

/** The booked meet goes: its claim is released and the drop logged with why. */
function unbook(bot: Unit, why: string): void {
    const pid = bot.GetPlayerID();
    const b = booked[pid];
    if (b === undefined) return;
    booked[pid] = undefined;
    Decider.Unreserve(bot, ROW);
    Telemetry.Event("job", [
        ["pid", pid],
        ["job", "harass"],
        ["phase", "unreserve"],
        ["why", why],
        ["host", HOST],
        ["tgt", target(b)],
    ]);
}

/**
 * The meet (the punish): late start, early release. Booked (`Decider.Reserve`: the claim, the hero left to Valve) once its start is
 * within `Book`; re-read every round, its times following the forecast; begun at the round its start falls inside; dropped when the
 * read no longer gives it. Undefined while it waits or there is none; the offer when it is due.
 */
function meetWants(bot: Unit, p: HarassOffer.Plan | undefined): Decider.Offer | undefined {
    const pid = bot.GetPlayerID();
    const b = booked[pid];
    if (p === undefined || p.meet === undefined) {
        if (b !== undefined) unbook(bot, "lost");
        return undefined;
    }
    const lead = p.meet.startAt - DotaTime();
    if (lead > HarassOffer.SETTINGS.Book) {
        if (b !== undefined) unbook(bot, "later");
        return undefined;
    }
    if (lead <= SETTINGS.Round) {
        // Begun now: `begin` takes the reservation's claim with the hero.
        booked[pid] = undefined;
        pending[pid] = p;
        return offerOf(bot, p);
    }
    if (b === undefined) {
        if (!Decider.Reserve(bot, ROW, offerOf(bot, p))) return undefined;
        Telemetry.Event("job", [
            ["pid", pid],
            ["job", "harass"],
            ["phase", "reserve"],
            ["host", HOST],
            ["tgt", target(p)],
            ["gw", math.floor(lead * 100 + 0.5) / 100],
        ]);
    }
    booked[pid] = p;
    return undefined;
}

/**
 * The row's `wants`: an offer while an attempt runs; else the meet (the punish) when it is due, or nothing while it is booked; else
 * when the general read passes the go rule's first bound now.
 */
function rowWants(bot: Unit, _reads: Reads): Decider.Offer | undefined {
    const pid = bot.GetPlayerID();
    pending[pid] = undefined;
    if (!On(bot)) {
        unbook(bot, "off");
        return undefined;
    }
    Tasks.Tick(bot);
    const a = running[pid];
    if (a !== undefined) return { tgt: target(a.plan) };
    if (Tasks.Jobs() === undefined || !bot.IsAlive()) {
        unbook(bot, "dead");
        return undefined;
    }
    const ended = endedAt[pid];
    if (ended !== undefined && DotaTime() - ended < SETTINGS.Rest) return undefined;
    // Both reads ask the modes a cycle starts from, no task of ours running and no attack on a hero under way.
    const m = HarassOffer.ReadMeet(bot);
    const mo = meetWants(bot, m);
    if (mo !== undefined) return mo;
    if (booked[pid] !== undefined) return undefined;
    const p = HarassOffer.ReadNow(bot);
    if (p === undefined) return undefined;
    pending[pid] = p;
    return offerOf(bot, p);
}

/** The row's `begin`: starts the attempt `rowWants` decided. */
function rowBegin(bot: Unit): boolean {
    const pid = bot.GetPlayerID();
    const p = pending[pid];
    pending[pid] = undefined;
    if (p === undefined) return false;
    const a: Attempt = { aid: 0, t0: DotaTime(), plan: p, phase: "walk", attacks: 0, peak: 0, hp0: math.floor(bot.GetHealth()), orders: 0 };
    const opts = { name: "harass", host: HOST, preemptAfter: 1, stallAfter: 4, onEnd: (r: Lib.Result) => finish(bot, r) };
    const ok = Tasks.Start(bot, opts, (ctx: Lib.Ctx) => cycle(ctx, bot, a));
    if (!ok) return false;
    a.aid = Telemetry.NextAid(pid);
    running[pid] = a;
    choiceLine(bot, a);
    jobLine(bot, a, "start", "go", [["gw", r1(p.walk)]]);
    return true;
}

/** The row's verb: one frame of the attempt; true once it has ended. */
function rowStep(bot: Unit): boolean {
    Tasks.Step(bot, HOST);
    return running[bot.GetPlayerID()] === undefined;
}

/** Soft while walking to the spot and back out; hard from the prime to the end of the hit phase (the commit point). */
function rowSoft(bot: Unit): boolean {
    return running[bot.GetPlayerID()]?.phase !== "hit";
}

/** The decider's row (registered in index.ts, below the draw, so the decider imports no row). */
export const ROW: Decider.Row = { name: "harass", wants: rowWants, begin: rowBegin, step: rowStep, soft: rowSoft };
