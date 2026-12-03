/**
 * Throwaway measurement (switch Ours.WalkProbe, never merged; slice oha-walkin-probe): what stock does when a hero is walked up
 * to an enemy lane creep that is about to be last-hittable and then let go. Each opportunity is drawn `push` (a move order to the
 * swing point each frame until a release) or `none` (control), and both are sampled at 5 Hz with `[WALKPROBE]` lines (key=value).
 * Everything else is stock: no hold, no row.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, BotScriptEnums, Unit, UnitType } from "bots/ts_libs/dota";
import * as HarassOffer from "bots/FunLib/humaniser/harass_offer";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as LaneHits from "bots/FunLib/humaniser/lane_hits";
import * as Offer from "bots/FunLib/humaniser/offer";
import { On as OursOn } from "bots/FunLib/humaniser/ours";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Utils from "bots/FunLib/utils";

export const SETTINGS = {
    /** A creep due within this many seconds is an opportunity. */
    Lead: 2.5,
    /** The hero's gap to swing range must exceed this (units), so a walk is needed. */
    MinGap: 100,
    /** The walk into range at most this long (s). */
    MaxWalk: 2.5,
    /** No new opportunity for this long after one closes (s). */
    Rest: 1,
    MinHp: 0.4,
    /** The swing point must lie outside a seen enemy hero's attack range plus this (units). */
    EnemyMargin: 100,
    /** Laning phase ends here (s). */
    Until: 600,
    /** A push ends this long after its walk (s). */
    CapExtra: 1,
    /** Sampling period and window (s). */
    Sample: 0.2,
    Window: 8,
    TowerRadius: 2500,
};

export interface OppIn {
    alive: boolean;
    laning: boolean;
    hp: number;
    /** An opportunity of the hero's own is still open, or one closed less than `Rest` ago. */
    busy: boolean;
    due: number;
    gap: number;
    walk: number;
    /** The smallest margin of the swing point past a seen enemy hero's range plus `EnemyMargin` (negative: inside someone's range). */
    enemyMargin: number;
    towerClear: boolean;
}

/** Why no opportunity opens, or undefined when one does. */
export function Why(this: void, f: OppIn): string | undefined {
    if (!f.alive) return "dead";
    if (!f.laning) return "mode";
    if (f.hp < SETTINGS.MinHp) return "hp";
    if (f.busy) return "busy";
    if (f.due > SETTINGS.Lead) return "early";
    if (f.gap <= SETTINGS.MinGap) return "near";
    if (f.walk > SETTINGS.MaxWalk) return "far";
    if (f.enemyMargin <= 0) return "enemy";
    if (!f.towerClear) return "tower";
    return undefined;
}

export interface RelIn {
    push: boolean;
    /** The creep is dead or gone. */
    gone: boolean;
    gap: number;
    attacking: boolean;
    laning: boolean;
    elapsed: number;
    walk: number;
}

/** The reason an opportunity's release is logged, or undefined while it stands; a `none` draw has no `attack` or `mode` release. */
export function Release(this: void, f: RelIn): string | undefined {
    if (!f.gone && f.gap <= 0) return "reach";
    if (f.push && f.attacking) return "attack";
    if (f.push && !f.laning) return "mode";
    if (f.gone) return "gone";
    if (f.elapsed >= f.walk + SETTINGS.CapExtra) return "cap";
    return undefined;
}

interface Opp {
    oid: number;
    push: boolean;
    creep: Unit;
    cid: number;
    t0: number;
    walk: number;
    hp0: number;
    lh0: number;
    dn0: number;
    hpMin: number;
    swung: boolean;
    released: boolean;
    ordered: number;
    stock: number;
    lastOrdered: boolean;
    nextSample: number;
}

interface Hero {
    lane: number;
    n: number;
    cur?: Opp;
    closedAt: number;
}

const heroes: Record<number, Hero | undefined> = {};

type Probed = Unit & { GetCurrentActionType(): number; GetDenies(): number };

function r0(x: number): number {
    return math.floor(x + 0.5);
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

function line(fields: [string, string | number][]): void {
    const parts: string[] = ["[WALKPROBE]"];
    for (const [k, v] of fields) parts.push(`${k}=${v}`);
    const rawPrint: ((s: string) => void) | undefined = (Utils as any).RawPrint;
    (rawPrint ?? print)(parts.join(" "));
}

function nearestEnemy(me: { x: number; y: number }): number {
    let best = 9999;
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!e.IsAlive() || !HarassOffer.Seen(e)) continue;
        const d = dist(me, e.GetLocation());
        if (d < best) best = d;
    }
    return best;
}

function enemyMargin(spot: { x: number; y: number }): number {
    let best = 9999;
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!e.IsAlive() || !HarassOffer.Seen(e)) continue;
        const m = dist(spot, e.GetLocation()) - (e.GetAttackRange() + SETTINGS.EnemyMargin);
        if (m < best) best = m;
    }
    return best;
}

function towerClear(bot: Unit, spot: { x: number; y: number }): boolean {
    const hull = bot.GetBoundingRadius();
    for (const t of bot.GetNearbyTowers(SETTINGS.TowerRadius, true)) {
        const at = t.GetLocation();
        if (at === null || at === undefined) continue;
        if (dist(spot, at) <= t.GetAttackRange() + t.GetBoundingRadius() + hull) return false;
    }
    return true;
}

function front(bot: Unit, h: Hero): { x: number; y: number } {
    return GetLaneFrontLocation(bot.GetTeam(), h.lane as never, 0);
}

function heroOf(bot: Unit): Hero {
    const pid = bot.GetPlayerID();
    let h = heroes[pid];
    if (h === undefined) {
        h = { lane: bot.GetAssignedLane() as number, n: 0, closedAt: -999 };
        heroes[pid] = h;
        line([
            ["ph", "hero"],
            ["pid", pid],
            ["hero", bot.GetUnitName()],
            ["team", bot.GetTeam()],
            ["pos", LaneConfig.PositionOf(bot) ?? -1],
            ["lane", h.lane],
            ["range", bot.GetAttackRange()],
        ]);
    }
    return h;
}

function alive(u: Unit): boolean {
    return !u.IsNull() && u.IsAlive();
}

/** The hero's gap to swing range from the creep (0 inside it), and the creep's place. */
function gapTo(bot: Unit, creep: Unit, reach: number): number {
    return math.max(0, dist(bot.GetLocation(), creep.GetLocation()) - reach);
}

function reachOf(bot: Unit, creep: Unit): number {
    return Tasks.Verbs()!.attackReach(bot as unknown as Lib.TaskUnit, creep as unknown as Lib.TaskCreep);
}

/** The best opportunity on offer now: the soonest due creep that passes `Why`, with its facts. */
function find(bot: Unit, h: Hero, now: number): { t: Lib.Verbs.LaneTarget; creep: Unit; gap: number } | undefined {
    const verbs = Tasks.Verbs();
    if (verbs === undefined) return undefined;
    const busy = h.cur !== undefined || now - h.closedAt < SETTINGS.Rest;
    const assign = LaneConfig.Settings().Radii.LaneAssign;
    const hp = bot.GetHealth() / bot.GetMaxHealth();
    let best: { t: Lib.Verbs.LaneTarget; creep: Unit; gap: number } | undefined;
    for (const t of verbs.laneTargets(bot as unknown as Lib.TaskUnit, { radius: LaneHits.READER_RADIUS, within: SETTINGS.Lead, deny: false })) {
        if (t.kind !== "lasthit") continue;
        const creep = t.creep as unknown as Unit;
        const at = creep.GetLocation();
        if (at === null || at === undefined || GetAmountAlongLane(h.lane as never, at).distance > assign) continue;
        const reach = reachOf(bot, creep);
        const spot = Offer.StandSpot(bot.GetLocation(), at, reach);
        const why = Why({
            alive: true,
            laning: true,
            hp,
            busy,
            due: t.due,
            gap: gapTo(bot, creep, reach),
            walk: t.walk,
            enemyMargin: enemyMargin(spot),
            towerClear: towerClear(bot, spot),
        });
        if (why !== undefined) continue;
        if (best === undefined || t.due < best.t.due) best = { t, creep, gap: gapTo(bot, creep, reach) };
    }
    return best;
}

function begin(bot: Unit, h: Hero, now: number, found: { t: Lib.Verbs.LaneTarget; creep: Unit; gap: number }): void {
    h.n++;
    const pid = bot.GetPlayerID();
    const push = RandomInt(0, 1) === 1;
    const p = bot as Probed;
    const o: Opp = {
        oid: pid * 1000 + h.n,
        push,
        creep: found.creep,
        cid: Telemetry.CreepId(found.creep),
        t0: now,
        walk: found.t.walk,
        hp0: bot.GetHealth(),
        lh0: bot.GetLastHits(),
        dn0: p.GetDenies(),
        hpMin: bot.GetHealth(),
        swung: false,
        released: false,
        ordered: 0,
        stock: 0,
        lastOrdered: false,
        nextSample: now,
    };
    h.cur = o;
    const f = front(bot, h);
    line([
        ["ph", "opp"],
        ["t", r2(now)],
        ["pid", pid],
        ["oid", o.oid],
        ["kind", push ? "push" : "none"],
        ["cid", o.cid],
        ["ck", found.creep.GetUnitName()],
        ["chp", r0(found.creep.GetHealth())],
        ["due", r2(found.t.due)],
        ["gap", r0(found.gap)],
        ["walk", r2(found.t.walk)],
        ["hp", r0((bot.GetHealth() / bot.GetMaxHealth()) * 100)],
        ["e_d", r0(nearestEnemy(bot.GetLocation()))],
        ["front_d", r0(dist(bot.GetLocation(), f))],
        ["mode", bot.GetActiveMode()],
    ]);
}

function isAttack(act: number): boolean {
    return act === BotScriptEnums.BOT_ACTION_TYPE_ATTACK || act === BotScriptEnums.BOT_ACTION_TYPE_ATTACKMOVE;
}

/** Orders the push (one move order a frame) and ends it on a release; a `none` draw only watches for its release. */
function drive(bot: Unit, o: Opp, now: number): void {
    if (o.released) return;
    const p = bot as Probed;
    const act = p.GetCurrentActionType();
    const live = alive(o.creep);
    const gap = live ? gapTo(bot, o.creep, reachOf(bot, o.creep)) : -1;
    const mode = bot.GetActiveMode();
    // A frame after our own order where the action is not our move: stock's order won it.
    if (o.push && o.lastOrdered && act !== BotScriptEnums.BOT_ACTION_TYPE_MOVE_TO) o.stock++;
    o.lastOrdered = false;
    const why = Release({ push: o.push, gone: !live, gap, attacking: isAttack(act), laning: mode === BotMode.Laning, elapsed: now - o.t0, walk: o.walk });
    if (why !== undefined) {
        o.released = true;
        const f: [string, string | number][] = [
            ["ph", "rel"],
            ["t", r2(now)],
            ["pid", bot.GetPlayerID()],
            ["oid", o.oid],
            ["kind", o.push ? "push" : "none"],
            ["why", why],
            ["dt", r2(now - o.t0)],
        ];
        if (why === "mode") f.push(["mode", mode]);
        if (o.push) f.push(["ordered", o.ordered], ["stock", o.stock]);
        line(f);
        return;
    }
    if (!o.push || mode !== BotMode.Laning) return;
    const reach = reachOf(bot, o.creep);
    const spot = Offer.StandSpot(bot.GetLocation(), o.creep.GetLocation(), reach);
    bot.Action_MoveToLocation(Vector(spot.x, spot.y, 0));
    o.ordered++;
    o.lastOrdered = true;
}

function sample(bot: Unit, h: Hero, o: Opp, now: number): void {
    const p = bot as Probed;
    const live = alive(o.creep);
    const tg = bot.GetAttackTarget();
    const onCreep = live && tg !== undefined && tg !== null && tg === o.creep;
    if (onCreep) o.swung = true;
    if (bot.GetHealth() < o.hpMin) o.hpMin = bot.GetHealth();
    const me = bot.GetLocation();
    line([
        ["ph", "s"],
        ["t", r2(now)],
        ["pid", bot.GetPlayerID()],
        ["oid", o.oid],
        ["kind", o.push ? "push" : "none"],
        ["dt", r1(now - o.t0)],
        ["gap", live ? r0(gapTo(bot, o.creep, reachOf(bot, o.creep))) : -1],
        ["front_d", r0(dist(me, front(bot, h)))],
        ["mode", bot.GetActiveMode()],
        ["act", p.GetCurrentActionType()],
        ["tgt", onCreep ? 1 : 0],
        ["hp", r0(bot.GetHealth())],
        ["e_d", r0(nearestEnemy(me))],
        ["x", r0(me.x)],
        ["y", r0(me.y)],
    ]);
}

function close(bot: Unit, h: Hero, o: Opp, now: number, isAlive: boolean): void {
    const p = bot as Probed;
    line([
        ["ph", "end"],
        ["t", r2(now)],
        ["pid", bot.GetPlayerID()],
        ["oid", o.oid],
        ["kind", o.push ? "push" : "none"],
        ["swung", o.swung ? 1 : 0],
        ["lh", bot.GetLastHits() - o.lh0],
        ["dn", p.GetDenies() - o.dn0],
        ["hp0", r0(o.hp0)],
        ["hpmin", r0(o.hpMin)],
        ["alive", isAlive ? 1 : 0],
    ]);
    h.cur = undefined;
    h.closedAt = now;
}

/** Every frame, per hero of ours, from index.ts `tick`. */
export function Tick(bot: Unit): void {
    if (!OursOn("WalkProbe") || !bot.IsBot()) return;
    const now = DotaTime();
    if (now >= SETTINGS.Until) return;
    const h = heroOf(bot);
    const o = h.cur;
    if (o !== undefined) {
        if (!bot.IsAlive()) {
            close(bot, h, o, now, false);
            return;
        }
        drive(bot, o, now);
        if (now >= o.nextSample) {
            sample(bot, h, o, now);
            o.nextSample += SETTINGS.Sample;
            if (o.nextSample < now) o.nextSample = now + SETTINGS.Sample;
        }
        if (now - o.t0 >= SETTINGS.Window) close(bot, h, o, now, true);
        return;
    }
    if (!bot.IsAlive() || bot.GetActiveMode() !== BotMode.Laning || now - h.closedAt < SETTINGS.Rest) return;
    const found = find(bot, h, now);
    if (found !== undefined) begin(bot, h, now, found);
}
