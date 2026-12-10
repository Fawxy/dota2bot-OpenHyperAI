/**
 * Hands off (slice oha-hands-off, Track B; doctrine D17's support part), a decider row below the harass row, switch Ours.HandsOff.
 *
 * Valve's last-hitter skips only a creep a teammate's own Valve laning has claimed. Neither a human nor a core held by our creep row
 * writes that claim, so a support in Valve's laning right-clicks their creeps: it takes the core's last hit, or pushes the wave the
 * core is holding. This row: a hero in Valve's laning attacking an enemy lane creep that a teammate of a lower `creep` cell (trip
 * table) is on keeps off that creep. "On" is our creep row's last-hit claim on it, or the teammate alive, not in stock's retreat and
 * within `REACH` of it (human_on.ts).
 *
 * Order (doctrine order, index.ts): the creep row's deny and the harass row stand above, so a deny or a harass they offer takes the
 * hero first; this row only answers when neither does.
 *
 * One phase, `step`, soft (Valve's attack, item, evasive, defend-ally and retreat take the hero; the runner then ends the task
 * `preempted`): the hero holds a spot `Step` to one side of the lane, level with where it stood (the engine's holdAt re-gives the move
 * every frame, so the engine's idle acquire never picks the creep up again). The creep is fixed at the begin: our own step clears
 * the hero's attack target, so that target is not read again. The hold ends when the creep dies, the teammate dies, retreats or is
 * no longer on it, or after `Backstop` s (logged). A creep held once is not offered again.
 *
 * Lines: `ev=choice kind=handsoff` one per creep (the decider's, from the offer's line; a shadow with the switch off), `ev=job
 * job=handsoff` start and end (`hofw` why it ended, `hofl` the seconds held).
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit, Vector as Vec } from "bots/ts_libs/dota";
import * as Claims from "bots/FunLib/humaniser/claims";
import * as Decider from "bots/FunLib/humaniser/decider";
import * as Drill from "bots/FunLib/humaniser/drill";
import { HumanOn, REACH } from "bots/FunLib/humaniser/human_on";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import type { Reads } from "bots/FunLib/humaniser/reads";
import * as TripTable from "bots/FunLib/humaniser/states/trip_table";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";

export const SETTINGS = {
    /** The sideways step (judgement). */
    Step: 200,
    /** A step spot inside an enemy tower's reach plus this is refused (judgement). */
    TowerMargin: 200,
    /** The hold's logged backstop (judgement). */
    Backstop: 3,
    /** Within this of the spot the hero holds (the engine's holdAt tolerance). */
    Tolerance: 50,
    /** Enemy heroes and towers looked for around the hero when picking the side. */
    Look: 1600,
    /** Lane amount either side of the hero's own, for the lane's direction there. */
    Along: 0.02,
};

const NAME = "handsoff";
/** The task's host: the decider's (farm). */
const HOST = BotMode.Farm;

type Kind = "row" | "human" | "bot";
type Side = "l" | "r" | "back" | "none";

interface Mate {
    unit: Unit;
    pid: number;
    kind: Kind;
    d: number;
}

interface Plan {
    cid: number;
    creep: Unit;
    mate: Mate;
    spot?: Vec;
    side: Side;
    slot: number;
    lane: number;
}

interface Hold {
    aid: number;
    plan: Plan;
    t0: number;
    hp0: number;
    end?: string;
}

const running: Record<number, Hold | undefined> = {};
/** Per hero: the creeps already held once, and the second each was first seen (the slot). */
const done: Record<number, Record<number, boolean> | undefined> = {};
const seen: Record<number, Record<number, number> | undefined> = {};

export function ResetCache(): void {
    for (const t of [running, done, seen] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
}

function dist(a: { x: number; y: number }, b: { x: number; y: number }): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

const r2 = (x: number): number => math.floor(x * 100 + 0.5) / 100;

function rankOf(u: Unit): number | undefined {
    return TripTable.RankOf("creep", LaneConfig.PositionOf(u));
}

/** A hero with a teammate who can rank under it on a creep: whom the row is for. */
function rowWho(bot: Unit): boolean {
    return bot.IsBot() && TripTable.Outranked("creep", LaneConfig.PositionOf(bot));
}

/** The enemy lane creep the hero is attacking, if any. */
function creepTarget(bot: Unit): Unit | undefined {
    const t = bot.GetAttackTarget();
    if (t === undefined || t === null || !t.IsAlive() || t.GetTeam() === bot.GetTeam()) return undefined;
    return LaneConfig.IsLaneCreepName(t.GetUnitName()) ? t : undefined;
}

/**
 * The teammate of a lower `creep` cell on the creep: our creep row's last-hit claim on it first (a core it holds), else the nearest
 * alive and on it: a human by `HumanOn`, a bot not in stock's retreat and within `REACH`.
 */
function mateOn(bot: Unit, creep: Unit, cid: number, reads: Reads): Mate | undefined {
    const mine = rankOf(bot);
    if (mine === undefined) return undefined;
    const claimed: Record<number, boolean> = {};
    for (const c of reads.claims.ClaimsOn(reads.claims.CreepTarget(cid))) if (c.k === "lh" && c.rank !== undefined && c.rank < mine) claimed[c.pid] = true;
    const pid = bot.GetPlayerID();
    let best: Mate | undefined;
    for (let i = 1; i <= 5; i++) {
        const m = GetTeamMember(i);
        if (m === null || m === undefined || m.GetPlayerID() === pid || !m.IsAlive()) continue;
        const rank = rankOf(m);
        if (rank === undefined || rank >= mine) continue;
        const mpid = m.GetPlayerID();
        const d = GetUnitToUnitDistance(m, creep);
        if (claimed[mpid] === true) return { unit: m, pid: mpid, kind: "row", d };
        if (!m.IsBot() ? !HumanOn(m, creep) : m.GetActiveMode() === BotMode.Retreat || d > REACH) continue;
        if (best === undefined || d < best.d) best = { unit: m, pid: mpid, kind: m.IsBot() ? "bot" : "human", d };
    }
    return best;
}

/** True when the spot is inside a live enemy tower's reach plus the margin. */
function underTheirTower(bot: Unit, p: { x: number; y: number }): boolean {
    for (const t of bot.GetNearbyTowers(SETTINGS.Look, true) ?? []) {
        if (t.IsAlive() && dist(t.GetLocation(), p) <= WorldFacts.TowerReach(t, 868) + SETTINGS.TowerMargin) return true;
    }
    return false;
}

/**
 * The spot: `Step` across the lane's direction at the hero, on the side farther from the nearest enemy hero it sees; a side inside an
 * enemy tower's reach is refused; with both refused, `Step` towards our nearest tower. No lane read: no spot (the hero stands).
 */
function spotOf(bot: Unit): { spot?: Vec; side: Side } {
    const me = bot.GetLocation();
    const lane = bot.GetAssignedLane();
    const at = GetAmountAlongLane(lane, me);
    if (at === undefined || at.amount === undefined) return { side: "none" };
    const a = GetLocationAlongLane(lane, math.max(0, at.amount - SETTINGS.Along));
    const b = GetLocationAlongLane(lane, math.min(1, at.amount + SETTINGS.Along));
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const len = math.sqrt(dx * dx + dy * dy);
    if (len < 1) return { side: "none" };
    const nx = -dy / len;
    const ny = dx / len;
    const l = Vector(me.x + nx * SETTINGS.Step, me.y + ny * SETTINGS.Step, me.z);
    const r = Vector(me.x - nx * SETTINGS.Step, me.y - ny * SETTINGS.Step, me.z);
    let enemy: Vec | undefined;
    let ed = math.huge;
    for (const e of bot.GetNearbyHeroes(SETTINGS.Look, true, BotMode.None) ?? []) {
        if (e === undefined || e === null || !e.IsAlive()) continue;
        const d = dist(me, e.GetLocation());
        if (d < ed) {
            ed = d;
            enemy = e.GetLocation();
        }
    }
    const order: [Vec, Side][] = enemy !== undefined && dist(r, enemy) > dist(l, enemy) ? [[r, "r"], [l, "l"]] : [[l, "l"], [r, "r"]];
    for (const [p, side] of order) if (!underTheirTower(bot, p)) return { spot: p, side };
    const own = (bot.GetNearbyTowers(SETTINGS.Look * 2, false) ?? [])[0];
    if (own === undefined) return { spot: order[0][0], side: order[0][1] };
    const t = own.GetLocation();
    const d = dist(me, t);
    if (d < 1) return { side: "none" };
    return { spot: Vector(me.x + ((t.x - me.x) / d) * SETTINGS.Step, me.y + ((t.y - me.y) / d) * SETTINGS.Step, me.z), side: "back" };
}

function lineOf(p: Plan): Decider.Line {
    return {
        kind: NAME,
        key: `${p.cid}`,
        slot: p.slot,
        want: true,
        fields: [
            ["lane", p.lane],
            ["hofc", p.cid],
            ["hofh", r2(p.creep.GetHealth() / math.max(1, p.creep.GetMaxHealth()))],
            ["hofp", p.mate.pid],
            ["hofk", p.mate.kind],
            ["hofd", math.floor(p.mate.d + 0.5)],
            ["hofs", p.side],
        ],
    };
}

/** Why the hold ends now, if it does: the creep's death, or the teammate no longer on it. */
function endWhy(h: Hold): string | undefined {
    const p = h.plan;
    if (!p.creep.IsAlive()) return "died";
    const m = p.mate.unit;
    if (!m.IsAlive()) return "mate";
    if (p.mate.kind === "row") {
        for (const c of Claims.ClaimsOn(Claims.CreepTarget(p.cid))) if (c.pid === p.mate.pid && c.k === "lh") return undefined;
    }
    if (!m.IsBot()) return HumanOn(m, p.creep) ? undefined : "mate";
    if (m.GetActiveMode() === BotMode.Retreat || GetUnitToUnitDistance(m, p.creep) > REACH) return "mate";
    return undefined;
}

function jobLine(bot: Unit, h: Hold, phase: string, why: string, extra: Telemetry.Fields<"job"> = []): void {
    const fields: Telemetry.Fields<"job"> = [
        ["pid", bot.GetPlayerID()],
        ["job", NAME],
        ["aid", h.aid],
        ["phase", phase],
        ["why", why],
        ["host", HOST],
        ["tgt", `creep:${h.plan.cid}`],
    ];
    for (const f of extra) fields.push(f);
    Telemetry.Event("job", fields);
}

function* body(ctx: Lib.Ctx, h: Hold): Lib.TaskBody {
    const spot = h.plan.spot;
    const r = yield* ctx.holdAt(() => spot, {
        tolerance: SETTINGS.Tolerance,
        scatter: 0,
        deadline: h.t0 + SETTINGS.Backstop,
        interruptIf: () => {
            h.end = endWhy(h);
            return h.end !== undefined;
        },
    });
    if (r.reason === "timeout") h.end = "backstop";
    return h.end === "died" || h.end === "mate" ? ctx.ok() : r;
}

function finish(bot: Unit, res: Lib.Result): void {
    const pid = bot.GetPlayerID();
    const h = running[pid];
    running[pid] = undefined;
    if (h === undefined) return;
    const cut = res.reason === "preempted" ? (Decider.LetGo(bot) ? "retreat" : undefined) : res.reason === "cancelled" ? res.message : undefined;
    jobLine(bot, h, "end", res.success ? "ok" : res.reason, [
        ["cut", cut],
        ["hofw", h.end],
        ["hofl", r2(DotaTime() - h.t0)],
        ["hp0", h.hp0],
        ["hp1", math.floor(bot.GetHealth())],
    ]);
}

/** The slot of a creep: the second this hero first saw the situation on it. */
function slotOf(pid: number, cid: number, now: number): number {
    let s = seen[pid];
    if (s === undefined) {
        s = {};
        seen[pid] = s;
    }
    s[cid] ??= now;
    return s[cid];
}

/**
 * The row's `wants`: the target while a hold runs; else, for a hero in Valve's laning attacking an enemy lane creep a lower-cell
 * teammate is on and not yet held, a start (as a shadow, the line alone). A memo of the slot's first second is its only state.
 */
function rowWants(bot: Unit, reads: Reads, shadow?: boolean): Decider.Offer | undefined {
    const pid = bot.GetPlayerID();
    const h = running[pid];
    if (h !== undefined) return { tgt: `handsoff:${h.plan.cid}` };
    if (!bot.IsAlive() || Drill.Held(bot) || bot.GetActiveMode() !== BotMode.Laning) return undefined;
    const creep = creepTarget(bot);
    if (creep === undefined) return undefined;
    const cid = Telemetry.CreepId(creep);
    if (done[pid]?.[cid] === true || Decider.Closed(bot, NAME, `${cid}`)) return undefined;
    const mate = mateOn(bot, creep, cid, reads);
    if (mate === undefined) return undefined;
    const { spot, side } = spotOf(bot);
    const p: Plan = { cid, creep, mate, spot, side, slot: slotOf(pid, cid, DotaTime()), lane: bot.GetAssignedLane() };
    const line = lineOf(p);
    if (shadow === true) return { line };
    if (Tasks.Jobs() === undefined) return undefined;
    // The claim key is the row's own: a `creep:<cid>` claim would hold the creep against our core's creep row.
    return { tgt: `handsoff:${cid}`, at: spot, secs: SETTINGS.Backstop, line, data: p };
}

/** The row's `begin`: starts the hold its offer carries. */
function rowBegin(bot: Unit, offer: Decider.Offer): boolean {
    const pid = bot.GetPlayerID();
    const p = offer.data as Plan | undefined;
    if (p === undefined) return false;
    const h: Hold = { aid: 0, plan: p, t0: DotaTime(), hp0: math.floor(bot.GetHealth()) };
    const ok = Tasks.Start(
        bot,
        { name: NAME, host: HOST, preemptAfter: 0.5, stallAfter: SETTINGS.Backstop + 2, onEnd: (res: Lib.Result) => finish(bot, res) },
        (ctx: Lib.Ctx) => body(ctx, h)
    );
    if (!ok) return false;
    h.aid = Telemetry.NextAid(pid);
    offer.aid = h.aid;
    let d = done[pid];
    if (d === undefined) {
        d = {};
        done[pid] = d;
    }
    d[p.cid] = true;
    running[pid] = h;
    jobLine(bot, h, "start", "go");
    jobLine(bot, h, "step", "go", [["hold", "soft"]]);
    return true;
}

/** The row's verb: one frame of the hold; true once it has ended. */
function rowStep(bot: Unit): boolean {
    Tasks.Step(bot, HOST);
    return running[bot.GetPlayerID()] === undefined;
}

function rowTick(bot: Unit, _reads: Reads, on: boolean): void {
    if (on) Tasks.Tick(bot);
}

/** The decider's row (registered in index.ts below the harass row, so a deny or harass the rows above offer comes first). */
export const ROW: Decider.Row = { name: NAME, switch: "HandsOff", who: rowWho, tick: rowTick, wants: rowWants, begin: rowBegin, step: rowStep, soft: true };
