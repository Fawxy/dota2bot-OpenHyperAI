/**
 * The lane's creeps for a hero whose laning Think is ours (`Ours.LaneThink`; master proposal 2026-12-09-route-a-laning-think.md
 * s6, rows 1 and 2): every enemy lane creep of any kind, under our tower or not, and the deny, by the engine's `lastHit` and
 * `deny` on the creep the engine's `laneTargets` offers. One attempt is one engine task hosted in laning mode, chosen and begun
 * in the same frame and stepped on every laning frame. No hold: another mode takes the hero on any frame and the runner ends
 * the attempt after a second away. Before the swing is ordered the attempt is dropped for a creep that comes due sooner, or
 * when its own creep is no longer on offer; once the swing is ordered it is finished.
 * Who may take a creep is the adapter's rule (humaniser/tasks `lastHitFilter`: a hero outside positions 1 and 2 leaves a
 * creep to a core that can take it), so the farm host's creep switches stay off with this one on.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as LaneOffers from "bots/FunLib/humaniser/lane_offers";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

type Target = Lib.Verbs.LaneTarget;

export const SETTINGS = {
    /** Seconds ahead of its walk a creep may come due for the hero to set off (the engine's `laneTargets` `within`; its default). */
    Within: 1,
    /** Seconds past a creep's eta the attempt waits for it (the engine's `laneFarm` uses the same). */
    WaitSlack: 1.5,
    /** Seconds between looks at the offers while an attempt waits (the engine's `laneFarm` scan). */
    ScanEvery: 0.1,
    /** A last hit that comes due this much sooner than the one waited on takes its place. `judgement`. */
    Sooner: 0.3,
};

const NAME = "lane_creep";
const HOST = BotMode.Laning;

/**
 * Which offered creep to go for: a last hit before a deny, within a kind the soonest eta, their ranged creep on a tie; only
 * creeps the hero reaches in time (LaneOffers.Reachable). With `current` (the creep an attempt waits on, still offered): keep
 * it unless a last hit comes due `Sooner` before it, or it is a deny and a last hit is on offer.
 */
export function Pick(this: void, targets: Target[], current?: Target): Target | undefined {
    let best: Target | undefined;
    for (const t of targets) {
        if (t.kind === "prehit" || (t !== current && !LaneOffers.Reachable(t))) continue;
        if (best === undefined) best = t;
        else if (t.kind !== best.kind) {
            if (t.kind === "lasthit") best = t;
        } else if (t.eta < best.eta || (t.eta === best.eta && t.ranged && !best.ranged)) best = t;
    }
    if (current === undefined || best === undefined || best === current) return best;
    if (best.kind === "lasthit" && (current.kind === "deny" || best.eta + SETTINGS.Sooner < current.eta)) return best;
    return current;
}

interface Attempt {
    creep: Lib.TaskCreep;
    kind: "lasthit" | "deny";
    cid: number;
    t0: number;
    eta: number;
    walk: number;
    scanAt: number;
    swinging: boolean;
    /** A swing was ordered at some point of the attempt (`sw`); `swinging` falls back when the verb waits again. */
    swung: boolean;
    /** Why the attempt's own rule ended it: `sooner` (another creep took its place), `lost` (its creep left the offers). */
    cut?: string;
}
const attempts: Record<number, Attempt | undefined> = {};

export function Reset(): void {
    for (const k in attempts) attempts[k] = undefined;
}

function offers(bot: Unit): Target[] {
    return Tasks.Verbs()!.laneTargets(bot as unknown as Lib.TaskUnit, { within: SETTINGS.Within });
}

/** The attempt's interrupt, asked every frame it waits: true when its creep should be left. Never once the swing is ordered. */
function leave(bot: Unit, a: Attempt): boolean {
    if (a.swinging) return false;
    const now = DotaTime();
    if (now - a.scanAt < SETTINGS.ScanEvery) return false;
    a.scanAt = now;
    const offered = offers(bot);
    let still: Target | undefined;
    for (const o of offered) if (o.creep === a.creep && o.kind === a.kind) still = o;
    const next = Pick(offered, still);
    if (still !== undefined && next === still) return false;
    a.cut = still === undefined ? "lost" : "sooner";
    return true;
}

function finish(bot: Unit, r: Lib.Result): void {
    const pid = bot.GetPlayerID();
    const a = attempts[pid];
    attempts[pid] = undefined;
    if (a === undefined) return;
    Telemetry.Event("lane_creep", [
        ["pid", pid],
        ["cid", a.cid],
        ["k", a.kind === "deny" ? "dn" : "lh"],
        ["eta", math.floor(a.eta * 100) / 100],
        ["walk", math.floor(a.walk * 100) / 100],
        ["dur", math.floor((DotaTime() - a.t0) * 100) / 100],
        ["sw", a.swung ? 1 : 0],
        ["res", r.success ? "ok" : r.reason],
        ["cut", r.reason === "interrupted" ? a.cut : r.reason === "preempted" ? r.message : undefined],
    ]);
}

function begin(bot: Unit, t: Target): boolean {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const a: Attempt = {
        creep: t.creep,
        kind: t.kind === "deny" ? "deny" : "lasthit",
        cid: Telemetry.CreepId(t.creep as unknown as Unit),
        t0: now,
        eta: t.eta,
        walk: t.walk,
        scanAt: now,
        swinging: false,
        swung: false,
    };
    const ok = Tasks.Start(bot, { name: NAME, host: HOST, preemptAfter: 1, stallAfter: 4, onEnd: (r) => finish(bot, r) }, (ctx: Lib.Ctx) => {
        const opts = {
            target: t.creep,
            maxWait: t.eta + SETTINGS.WaitSlack,
            interruptIf: () => leave(bot, a),
            onPhase: (p: Lib.Verbs.LastHitPhase) => {
                a.swinging = p === "swing";
                if (a.swinging) a.swung = true;
            },
        };
        if (a.kind === "deny") return ctx.deny(opts);
        return ctx.lastHit(opts);
    });
    if (ok) attempts[pid] = a;
    return ok;
}

/**
 * The laning frame's order for the lane's creeps: steps the attempt under way, or begins one on the creep `Pick` chooses and
 * steps it. False when no creep is worth going for now (the frame is the next row's) or another job's task has the hero.
 */
export function Step(bot: Unit): boolean {
    const run = Tasks.Running(bot);
    if (run !== undefined && run.name !== NAME) return false;
    if (run === undefined) {
        if (bot.IsChanneling() || bot.IsUsingAbility() || bot.IsCastingAbility()) return false;
        const t = Pick(offers(bot));
        if (t === undefined || !begin(bot, t)) return false;
    }
    Tasks.Step(bot, HOST);
    return true;
}
