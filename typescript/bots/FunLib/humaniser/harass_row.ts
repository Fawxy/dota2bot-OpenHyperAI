/**
 * The primed harass (doctrine D18; docs/reference/theory/creep-aggro.md), a decider row below the creep row, switch Ours.LaneHarass. A hero the
 * trip table lets act on a `harass` row (mid and the supports), with no own last hit or deny due soon and the nearest enemy hero it sees
 * within reach of a spot clear of their creeps' draw, steps to that spot, gives the attack order on the enemy hero there (the order primes
 * the per-hero draw cooldown, `HarassOffer.SETTINGS.Cooldown`: further attack orders inside it draw nothing), hits it inside the cooldown
 * and steps back out of its reach. The read is harass_offer's (`ReadNow`, the go rule's first bound; `Recheck`, the second, at the spot).
 *
 * Phases and holds (ARCHITECTURE rules 8 to 10):
 * 1. `walk`, soft: to the spot (at most the read's `Step`). Valve's attack, item, evasive, defend-ally and retreat may take the hero; the
 *    runner then ends the task `preempted` and a later round asks the go rule afresh. At the spot the go rule's second bound is asked
 *    again (`Recheck`) and, rule 9, an action of the hero's under way is not ordered over.
 * 2. `hit`, hard from the prime (the commit point; `phase=order` on the job line): `Action_AttackUnit(enemy)`, re-given only when the hero
 *    is not attacking the enemy and at most every `Reorder`, the last order by `Free` after the prime, so every order falls inside the
 *    cooldown. With `Ours.HarassExit`, at a swing where the leash's step-back condition holds it ends `closing` and hands the hero back
 *    with no order. It ends at `Free`, or early when the enemy is dead or unseen (`gone`) or beyond our reach plus `Flee` (`fled`).
 * 3. `back`, soft: a walk to `Back` outside the enemy's reach on the line from it through the hero, for at most `BackFor`; then the
 *    next row down (stock's laning, the creep row).
 * The creep row sits above: a creep of ours coming due takes the hero at its own read (`Decider.Offer`), replacing this task.
 *
 * Lines: `ev=choice kind=harass src=own go=1` with the attempt's `aid` at the begin (stage 1's facts, as the shadow's line); `ev=job
 * job=harass` start, order and end. The end carries the attacks begun after the prime (`xat`), the enemy's HP lost over the hit phase
 * (`xdh`, any source), the most of their lane creeps naming the hero as their attack target at one step from the prime to the end
 * (`xag`: the draw this row must not take) and the HP the hero lost.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as Decider from "bots/FunLib/humaniser/decider";
import type { Reads } from "bots/FunLib/humaniser/reads";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as HarassOffer from "bots/FunLib/humaniser/harass_offer";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as LeashShadow from "bots/FunLib/humaniser/leash_shadow";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as Ours from "bots/FunLib/humaniser/ours";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

export const SETTINGS = {
    /** The last attack order goes this long after the prime: the cooldown less a margin for the order's queue (judgement). */
    Free: HarassOffer.SETTINGS.Cooldown - 0.3,
    /** Seconds between attack orders when the hero is not attacking the enemy (judgement). */
    Reorder: 0.3,
    /** The enemy beyond our reach plus this ends the hit phase (`fled`; judgement: a second's chase). */
    Flee: 300,
    /** The back walk's spot: this far outside the enemy's reach on us (as the read's `Safe`), and its cap in seconds (judgement). */
    Back: 100,
    BackFor: 1.0,
    /** The walk-in's tolerance (world units) and its slack past the read's walk (s). */
    Tolerance: 50,
    WalkSlack: 0.5,
    /** Seconds the row yields after an attempt ends before a new one may start. */
    Rest: 0.5,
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
    /** The off arm's exit shadow line was written for this attempt. */
    xshadow?: boolean;
    /** The step-back detail at the exit, for the job's end line. */
    xdetail?: Telemetry.Fields<"choice">;
    /** Diagnosis (smoke1: their creeps named the hero in 27 of 84 primed attempts): seconds from the prime to the first, its phase, the orders given by then. */
    drawAt?: number;
    drawPhase?: string;
    drawOrders?: number;
}

const running: Record<number, Attempt | undefined> = {};
const endedAt: Record<number, number | undefined> = {};
const pending: Record<number, HarassOffer.Plan | undefined> = {};

export function ResetCache(): void {
    for (const t of [running, endedAt, pending] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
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

/**
 * The exit (Ours.HarassExit): at a swing in the hit phase, true when the leash's step-back condition holds for the binding enemy, so the
 * window ends and the hero is handed back (no order of ours). With the switch off the same moment writes one shadow line per attempt.
 */
function exitNow(bot: Unit, a: Attempt): boolean {
    const on = Ours.On("HarassExit");
    if (!on && (a.xshadow || !Telemetry.IsEnabled())) return false;
    const brk = LeashShadow.Check(bot);
    if (!brk.sbk) return false;
    if (!on) a.xshadow = true;
    const detail = LeashShadow.Detail(bot, brk);
    if (on) a.xdetail = detail;
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "harass_exit"],
        ["aid", a.aid],
        ["go", on ? 1 : 0],
        ["want", 1],
        ["why", on ? "closing" : "off"],
        ["src", on ? "own" : "shadow"],
        ["hep", a.plan.epid],
        ["hcl", math.floor(brk.cl + 0.5)],
        ["hecl", brk.ecl !== undefined ? math.floor(brk.ecl + 0.5) : undefined],
        ["hbd", brk.bind?.pid],
        ["hsw", a.attacks],
        ...detail,
    ]);
    return on;
}

/** One step's reads in the hit and back phases: the attacks the hero began since the prime and the draw on it. True when the hit phase should end `closing`. */
function watch(bot: Unit, a: Attempt): boolean {
    // Every frame, so `ecl` has two samples within a second at a swing.
    if (HarassOffer.ExitReadOn()) LeashShadow.Check(bot);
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
        HarassOffer.LeashLine(bot, a.plan.enemy, "swing", "act", a.aid);
        return a.phase === "hit" && exitNow(bot, a);
    }
    return false;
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
        if (watch(bot, a)) {
            a.ehp1 = e.GetHealth();
            return ctx.fail("cancelled", "closing");
        }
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
    HarassOffer.LeashLine(bot, p.enemy, "harass", "act", a.aid);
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
    const closed = res.reason === "cancelled" && res.message === "closing";
    const cut = replaced ? "replaced" : res.reason === "preempted" ? (Decider.LetGo(bot) ? "retreat" : HDebug.ModeName(bot.GetActiveMode())) : undefined;
    jobLine(bot, a, "end", res.success ? "ok" : closed ? "closing" : res.reason, [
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
        ...(closed && a.xdetail !== undefined ? (a.xdetail as unknown as Telemetry.Fields<"job">) : []),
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
    ]);
}

function target(p: HarassOffer.Plan): string {
    return `hero:${p.epid}`;
}

/** The row's `wants`: an offer while an attempt runs, or when a fresh read passes the go rule's first bound now. */
function rowWants(bot: Unit, _reads: Reads): Decider.Offer | undefined {
    const pid = bot.GetPlayerID();
    pending[pid] = undefined;
    if (!On(bot)) return undefined;
    Tasks.Tick(bot);
    const a = running[pid];
    if (a !== undefined) return { tgt: target(a.plan) };
    if (Tasks.Jobs() === undefined || !bot.IsAlive()) return undefined;
    const ended = endedAt[pid];
    if (ended !== undefined && DotaTime() - ended < SETTINGS.Rest) return undefined;
    // ReadNow asks the modes a cycle starts from, no task of ours running and no attack on a hero under way.
    const p = HarassOffer.ReadNow(bot);
    if (p === undefined) return undefined;
    // The opening's window, by the shadow's rule (a stage-1 pass with none open), whether or not the attempt is begun.
    HarassOffer.OpenWindow(bot, p, "own");
    if (HarassOffer.Refuse(bot, p, "own")) return undefined;
    pending[pid] = p;
    const loc = bot.GetLocation();
    // The spot, held for the walk, the hit phase and the back walk.
    return { tgt: target(p), at: Vector(p.spot.x, p.spot.y, loc.z), secs: p.walk + SETTINGS.Free + SETTINGS.BackFor };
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
    HarassOffer.LeashLine(bot, p.enemy, "harass", "offer", a.aid, p.spot);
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

/** The decider's row (registered in index.ts, below the creep row, so the decider imports no row). */
export const ROW: Decider.Row = { name: "harass", wants: rowWants, begin: rowBegin, step: rowStep, soft: rowSoft };
