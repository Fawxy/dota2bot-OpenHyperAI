/**
 * The core's approach to its next last hit as a shadow (slice oha-creep-approach-shadow, doctrine D11; the later behaviour slice walks the
 * hero towards a named creep a few seconds ahead, then hands over to the creep row's hard walk-in): for each core (the lowest `creep` cell)
 * in the laning stage, the soonest of their lane creeps of any kind that comes due within `ApproachHorizon` and whose walk-in now would fail
 * the creep row's on-time check (`CreepRow.OnTime`), not claimed by a teammate. One `ev=choice kind=approach src=shadow` line per hero
 * when the creep, `go` or `why` changes. The shadow starts no task, takes no claim and orders nothing, whatever `Ours.CreepApproach` says.
 *
 * Ownership is read the same whatever the switches (`KindOf` is not asked), so the reference arm logs it too. The live row's candidates are
 * the offer's (`CreepOffer.Within`): this asks the engine's `laneTargets` again with its own `within`.
 *
 * The go. The row's on-time check compares the creep's `due` with the hero's `Need`, and both fall one second a second as the hero stands
 * still or walks, so a creep that fails it now fails it for as long as the gap holds. What closes the gap is the creep itself walking
 * at the hero: the hero's walk and the creep's closing speed both shorten `Need`. `Hold` steps the walk from now and returns the first
 * second at which the row's own tests (`OnTime`, `Due`) would pass; that is the go, and the seconds from now to it are what the approach
 * would hold the hero. No go within the horizon, or after the creep dies: `far`.
 *
 * Live (slice oha-creep-approach, `Ours.CreepApproach` on): the creep row asks the same rule at its own read, through `Hook` (set by index.ts, since
 * this file imports the row): `Go` for the creep a new approach walks towards, `Again` for the one an approach is on. Danger refuses nothing there
 * (`Danger.At` is logged on the begin line by the decider); the shadow's `why=danger` stays on its line, and a go reads `why=on` with the switch on.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { Unit, Vector as Vec } from "bots/ts_libs/dota";
import * as Claims from "bots/FunLib/humaniser/claims";
import * as CreepOffer from "bots/FunLib/humaniser/creep_offer";
import * as CreepRow from "bots/FunLib/humaniser/creep_row";
import * as Danger from "bots/FunLib/humaniser/danger";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as LaneHits from "bots/FunLib/humaniser/lane_hits";
import * as LaneRead from "bots/FunLib/humaniser/lane_read";
import * as Offer from "bots/FunLib/humaniser/offer";
import * as Ours from "bots/FunLib/humaniser/ours";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as TripTable from "bots/FunLib/humaniser/states/trip_table";

export const SETTINGS = {
    /** judgement: a creep is a candidate when it comes due within this many seconds (the approach is a few seconds ahead, never a hold of its own). */
    ApproachHorizon: 4,
    /** Seconds between a hero's reads: the creep offer's (the shadow is read at its cadence, the heroes offset by player id). */
    Every: CreepOffer.SETTINGS.Every,
    /** The step (s) `Hold` walks the approach in. */
    Step: 0.1,
    /** judgement: an enemy hero's attack range covers the walk for at least this many seconds (`Danger.At`'s `exp`), or a tower covers the place. */
    DangerExp: 0,
};

/** One of their lane creeps as the rule reads it. */
export interface Cand {
    /** Identity within one read (the creep's place in laneTargets' list), not the log's id: `Telemetry.CreepId` is asked only for the creep a line is written for. */
    cid: number;
    /** The creep row's `Need`: seconds to walk into attack reach. */
    need: number;
    /** laneTargets' `due` and `dies` (s). */
    due: number;
    dies: number;
    /** The creep's speed towards the hero (units/s; negative: away). */
    closing: number;
    /** Another hero of ours holds a claim on it. */
    claimed: boolean;
    /** This hero holds the claim: the row is on it already. */
    own: boolean;
}

export interface Verdict {
    /** The creep the line is about; undefined for `none`. */
    c: Cand | undefined;
    go: boolean;
    /** `off` when it would go (the switch reads nothing), else `none`, `claimed`, `far`, `danger`. */
    why: string;
    /** Seconds from now to the go; undefined unless the creep has one. */
    hold: number | undefined;
    /** Creeps that failed the on-time check and come due within the horizon (claimed ones too). */
    n: number;
}

/** A walk-in now would not be on time: the creep comes due before the hero can be in the verb's range. */
export function Failing(this: void, need: number, due: number): boolean {
    return !CreepRow.OnTime(need, due);
}

/**
 * The first second (a multiple of `Step`) at which the hero walking at the creep, the creep walking at it at `closing`, satisfies the row's
 * `OnTime` and `Due`; undefined when none comes inside the horizon or before the creep dies.
 */
export function Hold(this: void, c: Cand, speed: number, lead: number, s: typeof SETTINGS = SETTINGS): number | undefined {
    const shrink = 1 + c.closing / math.max(speed, 1);
    const steps = math.floor(s.ApproachHorizon / s.Step + 1e-6);
    for (let i = 0; i <= steps; i++) {
        const t = i * s.Step;
        if (t > c.dies) return undefined;
        const need = math.max(0, c.need - t * shrink);
        const due = math.max(0, c.due - t);
        if (CreepRow.OnTime(need, due) && CreepRow.Due(need, due, lead)) return t;
    }
    return undefined;
}

/** The danger the walk is refused for: a tower covers the place, or an enemy hero's range covers the walk. */
export function DangerOf(this: void, p: { tower: boolean; reach: { exp: number }[] }, s: typeof SETTINGS = SETTINGS): boolean {
    if (p.tower) return true;
    for (const r of p.reach) if (r.exp > s.DangerExp) return true;
    return false;
}

/** The rule: the soonest creep due within the horizon that fails the on-time check, and why it would or would not be walked to. `dangerous` is asked only of a creep that would go. */
export function Decide(this: void, cs: Cand[], speed: number, lead: number, dangerous: (c: Cand, hold: number) => boolean, s: typeof SETTINGS = SETTINGS): Verdict {
    let soonest: Cand | undefined;
    let soonestFree: Cand | undefined;
    let n = 0;
    for (const c of cs) {
        if (c.own || c.due > s.ApproachHorizon || !Failing(c.need, c.due)) continue;
        n++;
        if (soonest === undefined || c.due < soonest.due) soonest = c;
        if (!c.claimed && (soonestFree === undefined || c.due < soonestFree.due)) soonestFree = c;
    }
    if (soonest === undefined) return { c: undefined, go: false, why: "none", hold: undefined, n };
    if (soonestFree === undefined) return { c: soonest, go: false, why: "claimed", hold: undefined, n };
    const hold = Hold(soonestFree, speed, lead, s);
    if (hold === undefined) return { c: soonestFree, go: false, why: "far", hold, n };
    if (dangerous(soonestFree, hold)) return { c: soonestFree, go: false, why: "danger", hold, n };
    return { c: soonestFree, go: true, why: "off", hold, n };
}

/** A lowest-cell hero's: the cores. */
export function Reads(this: void, pos: number | undefined): boolean {
    return pos !== undefined && TripTable.Does("creep", pos) && !TripTable.Outranked("creep", pos);
}

interface Parts {
    targets: (this: void, bot: Lib.TaskUnit) => Lib.Verbs.LaneTarget[];
    danger: (this: void, bot: Unit, place: Vec, secs: number) => Danger.Parts;
}
/** Made on first use: the perf probe's clock is chosen at the first PerfStep. `CA:` rows. */
let parts: Parts | undefined;

function partsOf(): Parts {
    if (parts !== undefined) return parts;
    parts = {
        targets: Telemetry.PerfStep("CA:targets", (bot: Lib.TaskUnit) => Tasks.Verbs()!.laneTargets(bot, { radius: LaneHits.READER_RADIUS, within: SETTINGS.ApproachHorizon })),
        danger: Telemetry.PerfStep("CA:danger", (bot: Unit, place: Vec, secs: number) => Danger.At(bot, place, secs)),
    };
    return parts;
}

/** By pid: the creep and `go|why` of the last line written; by pid: the next read's interval. */
const last: Record<number, string | undefined> = {};
const lastCreep: Record<number, Unit | undefined> = {};
const readAt: Record<number, number | undefined> = {};

export function ResetCache(): void {
    for (const t of [last, lastCreep, readAt] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
    parts = undefined;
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

const NONE = "-|0|none";

/** What the hero's attack target is: `creep` (a lane creep), `hero`, `other` (a tower, neutral or the like), `none`. */
function attackKind(bot: Unit): string {
    const t = bot.GetAttackTarget();
    if (t === null || t === undefined) return "none";
    if (t.IsHero()) return "hero";
    return t.IsCreep() ? "creep" : "other";
}

interface Spot {
    x: number;
    y: number;
    ck: string;
    due: number;
    dies: number;
}

/**
 * One of their lane creeps as the rule reads it, and the walk-in's stand spot (the spot the shadow logs and the live approach walks to). `real` is the creep's
 * log id when it has one (a hero's claim on it is found by it); `askOwn` false treats this hero's own claim as no claim: the approach asked about the creep
 * it is on.
 */
function candOf(bot: Unit, creep: Unit, t: Lib.Verbs.LaneTarget, real: number | undefined, cid: number, askOwn: boolean): { cand: Cand; spot: Spot } | undefined {
    const at = creep.GetLocation();
    if (at === null || at === undefined) return undefined;
    const me = bot.GetLocation();
    const pid = bot.GetPlayerID();
    let claimed = false;
    let own = false;
    for (const k of real === undefined ? [] : Claims.ClaimsOn(Claims.CreepTarget(real))) {
        if (k.pid === pid) own = true;
        else claimed = true;
    }
    const ex = (creep as Unit & { GetExtrapolatedLocation?(t: number): Vec | undefined }).GetExtrapolatedLocation?.(1);
    const gx = me.x - at.x;
    const gy = me.y - at.y;
    const gap = math.max(1, math.sqrt(gx * gx + gy * gy));
    const closing = ex === undefined || ex === null ? 0 : ((ex.x - at.x) * gx + (ex.y - at.y) * gy) / gap;
    const spot = Offer.StandSpot(me, at, CreepOffer.Reach(bot, creep));
    return {
        cand: { cid, need: CreepRow.Need(bot, creep), due: t.due, dies: t.dies, closing, claimed, own: own && askOwn },
        spot: { x: spot.x, y: spot.y, ck: LaneRead.CreepKind(creep.GetUnitName()), due: t.due, dies: t.dies },
    };
}

function line(bot: Unit, v: Verdict, creep: Unit | undefined, spot: Spot | undefined, dangerParts: Danger.Parts | undefined, now: number): void {
    const c = v.c;
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "approach"],
        ["go", v.go ? 1 : 0],
        ["want", v.go ? 1 : 0],
        ["why", v.why],
        ["src", "shadow"],
        ["lane", bot.GetAssignedLane()],
        ["slot", r1(now)],
        ["cid", creep !== undefined ? Telemetry.CreepId(creep) : undefined],
        ["ck", spot?.ck],
        ["mode", HDebug.ModeName(bot.GetActiveMode())],
        ["hpp", r2(bot.GetHealth() / math.max(bot.GetMaxHealth(), 1))],
        ["appn", v.n],
        ["appatk", attackKind(bot)],
        ["appx", spot !== undefined ? math.floor(spot.x + 0.5) : undefined],
        ["appy", spot !== undefined ? math.floor(spot.y + 0.5) : undefined],
        ["appdue", spot !== undefined ? r1(now + spot.due) : undefined],
        ["appdies", spot !== undefined ? (spot.dies === math.huge ? -1 : r1(now + spot.dies)) : undefined],
        ["appwalk", c !== undefined ? r2(c.need) : undefined],
        ["appgo", v.hold !== undefined ? r1(v.hold) : undefined],
        ["appcl", c !== undefined ? math.floor(c.closing + 0.5) : undefined],
        ...(dangerParts !== undefined ? Danger.Fields(dangerParts) : []),
    ]);
}

/** One read for a core: the soonest approach priced, a line when its creep, `go` or `why` changed. Reads and logs; nothing is ordered. */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() || !bot.IsBot() || !Reads(LaneConfig.PositionOf(bot))) return;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    if (!due(pid, now)) return;
    if (!bot.IsAlive() || Drill.Held(bot) || !LaneConfig.InLaningPhase()) {
        if (last[pid] !== undefined && last[pid] !== NONE) line(bot, { c: undefined, go: false, why: "none", hold: undefined, n: 0 }, undefined, undefined, undefined, now);
        last[pid] = undefined;
        lastCreep[pid] = undefined;
        return;
    }
    if (Tasks.Verbs() === undefined) return;
    const P = partsOf();
    const targets = P.targets(bot as unknown as Lib.TaskUnit);
    const me = bot.GetLocation();
    const speed = math.max(100, bot.GetCurrentMovementSpeed());
    const cands: Cand[] = [];
    const spots = new LuaTable<number, Spot>();
    const units = new LuaTable<number, Unit>();
    for (const t of targets) {
        if (t.kind !== "lasthit" || t.due > SETTINGS.ApproachHorizon) continue;
        const creep = t.creep as unknown as Unit;
        // A creep with no id has never been logged or claimed, so it has no claim to find.
        const built = candOf(bot, creep, t, Telemetry.PeekCreepId(creep), cands.length, true);
        if (built === undefined) continue;
        cands.push(built.cand);
        units.set(built.cand.cid, creep);
        spots.set(built.cand.cid, built.spot);
    }
    let dangerParts: Danger.Parts | undefined;
    const v = Decide(cands, speed, CreepRow.Lead(bot), (c) => {
        const s = spots.get(c.cid)!;
        dangerParts = P.danger(bot, Vector(s.x, s.y, me.z), math.max(c.need, 0.5));
        return DangerOf(dangerParts);
    });
    // With the switch on the approach goes where the rule does, danger or not: the line reads `on` for a go.
    if (v.go && Ours.On("CreepApproach")) v.why = "on";
    const creep = v.c === undefined ? undefined : units.get(v.c.cid);
    const sig = v.c === undefined ? NONE : `${v.go ? 1 : 0}|${v.why}`;
    if (sig === (last[pid] ?? NONE) && creep === lastCreep[pid]) return;
    last[pid] = sig;
    lastCreep[pid] = creep;
    line(bot, v, creep, v.c === undefined ? undefined : spots.get(v.c.cid), dangerParts, now);
}

const FAR = { go: false, why: "far" };

/**
 * The creep row's live approach (slice oha-creep-approach): the soonest creep the row owns (`owned`: the row's kind, no tower on it, its own refusals) the rule goes for,
 * with the seconds to its go. Danger refuses nothing. Undefined when the rule goes for none.
 */
export function Go(this: void, bot: Unit, cands: CreepOffer.Candidate[], owned: (this: void, c: CreepOffer.Candidate) => boolean): CreepRow.ApproachGo | undefined {
    const cs: Cand[] = [];
    const by = new LuaTable<number, CreepOffer.Candidate>();
    for (const c of cands) {
        if (c.t.kind !== "lasthit" || c.t.due > SETTINGS.ApproachHorizon || !owned(c)) continue;
        const built = candOf(bot, c.creep, c.t, c.cid, cs.length, true);
        if (built === undefined) continue;
        by.set(built.cand.cid, c);
        cs.push(built.cand);
    }
    const v = Decide(cs, math.max(100, bot.GetCurrentMovementSpeed()), CreepRow.Lead(bot), () => false);
    if (!v.go || v.c === undefined || v.hold === undefined) return undefined;
    return { c: by.get(v.c.cid)!, hold: v.hold };
}

/** The rule asked again on the creep an approach is on: `go`, else `why` (`far`: no second inside the horizon, or none before it dies; `claimed`: a teammate holds it). */
export function Again(this: void, bot: Unit, c: CreepOffer.Candidate): { go: boolean; why: string } {
    const built = candOf(bot, c.creep, c.t, c.cid, 0, false);
    if (built === undefined) return FAR;
    const v = Decide([built.cand], math.max(100, bot.GetCurrentMovementSpeed()), CreepRow.Lead(bot), () => false);
    if (v.go) return { go: true, why: "on" };
    return { go: false, why: v.why === "claimed" ? "claimed" : "far" };
}

/** index.ts hands this to the creep row (`CreepRow.SetApproach`). */
export const Hook: CreepRow.ApproachHook = { horizon: SETTINGS.ApproachHorizon, go: Go, again: Again };
