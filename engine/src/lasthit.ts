import { get } from "./adapter";
import * as Skill from "./skill";
import { Reason, Result, TaskAttacker, TaskBody, TaskCreep, TaskHero, TaskUnit, Vec } from "./types";

declare const DAMAGE_TYPE_PHYSICAL: number | undefined;

const ACTIVITY_ATTACK = 1503;
/** Heroes (and some units) alternate their attack animation with ATTACK2. */
const ACTIVITY_ATTACK2 = 1504;
/** Above this attack range a unit attacks with a projectile. */
const RANGED_ABOVE = 320;
/** Projectiles start this far in front of a ranged hero / creep. */
const HERO_LAUNCH_OFFSET = 39;
const CREEP_LAUNCH_OFFSET = 22;
/** Larger than any search radius we use; callers filter by distance so one query serves them all. */
const QUERY_RADIUS = 1600;
/** Skill above which, of several creeps killable now, the ranged/siege one is taken. */
const RANGED_PRIORITY_SKILL = 0.6;
/** Extra seconds a lapse delays the swing, on top of the normal timing error. */
const LAPSE_MIN = 0.15;
const LAPSE_MAX = 0.4;
/** Seconds a hit must land before ours to be relied on: one server tick at 30 fps. */
const MIN_MARGIN = 0.034;
/**
 * The frame margin: 1.2x the observed gap between the frames the verb is stepped at (MIN_MARGIN to MAX_MARGIN).
 * It only bounds how early in the attack cooldown an order may be given; the prediction horizon uses MIN_MARGIN.
 */
const MAX_MARGIN = 0.3;
/**
 * Seconds of the creep's HP history the observed damage rate is read over (at least one lane creep attack cycle, 1 s,
 * with room for the hits to be unevenly spaced), and the least history it needs (under one creep hit apart: shorter
 * and a single hit reads as a huge rate).
 */
const OBSERVE_WINDOW = 1.5;
const OBSERVE_MIN = 0.3;
/** Seconds ahead over which attacks are visible as wind-ups (a creep's attack point is 0.467 s). */
const SEEN_AHEAD = 0.45;
/** An attack order may be given this long before the cooldown ends: Dota queues it and the swing starts on time. */
const COOLDOWN_QUEUE = 0.25;
/** A stand spot this near is stood on; a new move order to a spot goes only when it has moved this far from the last one, or after STAND_REFRESH. */
const STAND_TOLERANCE = 30;
const STAND_MOVED = 50;
const STAND_REFRESH = 0.5;
/** Seconds after the predicted hit time before an unresolved swing counts as `missed`. */
const CONFIRM_SLACK = 0.5;
/**
 * A gap between the frames the verb is stepped at longer than this is a pause (the host stopped stepping the body, e.g.
 * its mode changed), not a slow frame: frame gaps run under MAX_MARGIN / 1.2. Message attribution only (`wb=paused`).
 */
const PAUSE_GAP = 0.5;

function ok(): Result {
    return { success: true, reason: "ok" };
}

function fail(reason: Reason): Result {
    return { success: false, reason };
}

function now(): number {
    return get()!.now();
}

function expired(deadline: number | undefined): boolean {
    return deadline !== undefined && now() >= deadline;
}

function dist(a: Vec, b: Vec): number {
    const dx = a.x - b.x;
    const dy = a.y - b.y;
    return Math.sqrt(dx * dx + dy * dy);
}

/**
 * Dead, released, or out of our sight: a handle of a unit in the fog stays valid and alive but reads no location,
 * so `dist` on it would error.
 */
function gone(u: TaskAttacker): boolean {
    return (u.IsNull?.() ?? false) || !u.IsAlive() || u.GetLocation() === undefined;
}

/** The bot's own facts, each read on first use and kept for the frame. */
interface Own {
    damage?: number;
    variance?: number;
    windup?: number;
    cooldown?: number;
    /** `false`: the unit reads no facing. */
    facing?: number | false;
    range?: number;
    shot?: number;
}

// Per-frame query cache, per bot: every lastHit/deny of a bot in one frame shares one set of queries and reads.
interface Nearby {
    t: number;
    /** Lane creeps within QUERY_RADIUS, queried once per frame on first use. */
    enemyCreeps?: TaskCreep[];
    allyCreeps?: TaskCreep[];
    /** Per unit: each bot of the player asking in one frame reads its own facts. */
    owns: LuaTable<object, Own>;
    /** Unit locations read this frame; `false` for a unit that reads none (fogged). */
    loc: LuaTable<object, Vec | false>;
    /** `gone` for the units the host listed this frame. */
    dead: LuaTable<object, boolean>;
    others?: TaskAttacker[];
    /** The enemy heroes and towers among `others`; the rest are the bot's side. */
    hostile?: LuaTable<TaskAttacker, boolean>;
    /** Enemy heroes within QUERY_RADIUS, queried once per frame on first use. */
    enemyHeroes?: TaskHero[];
    /** Attackers by their current target, built once per frame (one GetAttackTarget per unit). */
    byTarget?: LuaTable<TaskAttacker, TaskAttacker[]>;
    /** The towers and heroes among `others`, for the forecast's attacker kinds. */
    towers?: LuaTable<TaskAttacker, boolean>;
    heroes?: LuaTable<TaskAttacker, boolean>;
}
const nearbyCache: { [playerID: number]: Nearby } = {};

function nearby(bot: TaskUnit): Nearby {
    const id = bot.GetPlayerID();
    const t = now();
    const hit = nearbyCache[id];
    if (hit !== undefined && hit.t === t) return hit;
    const n: Nearby = {
        t,
        owns: new LuaTable<object, Own>(),
        loc: new LuaTable<object, Vec | false>(),
        dead: new LuaTable<object, boolean>(),
    };
    nearbyCache[id] = n;
    return n;
}

function locOf(n: Nearby, u: { GetLocation(): Vec }): Vec | undefined {
    let l = n.loc.get(u);
    if (l === undefined) {
        l = u.GetLocation() ?? false;
        n.loc.set(u, l);
    }
    return l === false ? undefined : l;
}

/** `gone` for a handle the host returned this frame, so it needs no `IsNull`; read once per frame. */
function listedGone(n: Nearby, u: TaskAttacker): boolean {
    let g = n.dead.get(u);
    if (g === undefined) {
        g = !u.IsAlive() || locOf(n, u) === undefined;
        n.dead.set(u, g);
    }
    return g;
}

function laneCreeps(bot: TaskUnit, n: Nearby, enemies: boolean): TaskCreep[] {
    if (enemies) {
        if (n.enemyCreeps === undefined) n.enemyCreeps = bot.GetNearbyLaneCreeps?.(QUERY_RADIUS, true) ?? [];
        return n.enemyCreeps;
    }
    if (n.allyCreeps === undefined) n.allyCreeps = bot.GetNearbyLaneCreeps?.(QUERY_RADIUS, false) ?? [];
    return n.allyCreeps;
}

function enemyHeroes(bot: TaskUnit, n: Nearby): TaskHero[] {
    if (n.enemyHeroes === undefined) n.enemyHeroes = bot.GetNearbyHeroes?.(QUERY_RADIUS, true, 0) ?? [];
    return n.enemyHeroes;
}

/** Heroes and towers of both teams, queried once per frame on first use. */
function others(bot: TaskUnit, n: Nearby): TaskAttacker[] {
    if (n.others !== undefined) return n.others;
    const out: TaskAttacker[] = [];
    const towers = new LuaTable<TaskAttacker, boolean>();
    const heroes = new LuaTable<TaskAttacker, boolean>();
    const hostile = new LuaTable<TaskAttacker, boolean>();
    for (const enemies of [true, false]) {
        for (const h of enemies ? enemyHeroes(bot, n) : bot.GetNearbyHeroes?.(QUERY_RADIUS, false, 0) ?? []) {
            if (h.GetLocation !== undefined && h.IsAlive !== undefined) {
                out.push(h as TaskHero as TaskAttacker);
                heroes.set(h as TaskHero as TaskAttacker, true);
                if (enemies) hostile.set(h as TaskHero as TaskAttacker, true);
            }
        }
        for (const t of bot.GetNearbyTowers?.(QUERY_RADIUS, enemies) ?? []) {
            out.push(t);
            towers.set(t, true);
            if (enemies) hostile.set(t, true);
        }
    }
    n.others = out;
    n.hostile = hostile;
    n.towers = towers;
    n.heroes = heroes;
    return out;
}

function physical(creep: TaskCreep, raw: number): number {
    if (creep.GetActualIncomingDamage === undefined) return raw;
    return creep.GetActualIncomingDamage(raw, DAMAGE_TYPE_PHYSICAL ?? 1);
}

/**
 * A tower's projectile leaves high above the ground and meets the creep above its feet, so it flies further than the ground
 * distance: on its first frame it read 260 above the creep's origin on 32 of 32 shots, and the shots landed a median 0.08 s
 * after the ground-distance flight time (rig tower-wave, 01/12/2026, 31 shots timed to the creep's HP drop). A drop of 150
 * fits them (median error 0.00 s, median absolute 0.03 s; 0.08 s with none), which puts the meeting point 110 above the
 * creep's origin (inferred from the fit, not read). Swings relying on a tower shot still winding up, with their own hit due
 * just after it, landed before the shot instead: 63% took the creep against 84-93% relying on a shot in flight (batch fstep2
 * and its game probe2; with the drop, 83%, batch fstep3). `flightsAt` takes the height off every attack projectile.
 * UNVERIFIED in-game: heroes' and lane creeps' projectiles; HIT_HEIGHT was fitted on tower shots only.
 */
const TOWER_DROP = 150;
const HIT_HEIGHT = 110;

/** Seconds a projectile flies over `ground` units along the ground and `drop` units down, at `speed`. */
function flightTime(ground: number, drop: number, speed: number): number {
    return Math.sqrt(ground * ground + drop * drop) / speed;
}

/** Seconds `a`'s projectile takes from its launch to the creep, 0 when it attacks without one. */
function launchFlight(a: TaskAttacker, creep: TaskCreep, n: Nearby, bot: TaskUnit, speed: number): number {
    if (speed <= 0) return 0;
    others(bot, n);
    const ground = math.max(0, dist(locOf(n, a)!, locOf(n, creep)!) - CREEP_LAUNCH_OFFSET);
    return flightTime(ground, n.towers!.get(a) === true ? TOWER_DROP : 0, speed);
}

/** The attacker's projectile speed if it attacks with a projectile, else 0. */
function projectileSpeed(u: TaskAttacker): number {
    if ((u.GetAttackRange?.() ?? 0) <= RANGED_ABOVE) return 0;
    const speed = u.GetAttackProjectileSpeed?.() ?? 0;
    return speed > 0 ? speed : 0;
}

/** A wind-up as the engine first read it: game time and anim cycle then, and the latest read. */
interface WindupSeen {
    t0: number;
    c0: number;
    t: number;
    c: number;
}
/**
 * Seconds between two reads of one attacker past which a wind-up is read as new (its first read starts again). Not
 * measured: a frame is 1/30 s and a wind-up 0.1-0.6 s, so a gap this long cannot sit inside one wind-up's reads safely.
 */
const WINDUP_GAP = 0.25;
const windups = setmetatable(new LuaTable<TaskAttacker, WindupSeen>(), { __mode: "k" });

/** A unit's wind-up in seconds from its readings: attack point / attack speed (probe swingprobe2-4, swingwc1; the attack point is base seconds). */
function windupOf(point: number | undefined, speed: number | undefined): number {
    return (point ?? 0) / math.max(0.01, speed ?? 1);
}

function windupSeconds(a: { GetAttackPoint?(): number; GetAttackSpeed?(): number }): number {
    return windupOf(a.GetAttackPoint?.(), a.GetAttackSpeed?.());
}

/**
 * Seconds until `a`'s attack point (after it, the attack can no longer be cancelled), or undefined when not winding up.
 * The wind-up is timed from the first frame the engine reads it: attack point / attack speed, less the time since that
 * read and the anim cycle read then over attack speed. GetAnimCycle runs at attack speed over a hero's own attack
 * animation length (0.9-1.32 s at attack speed 1 across 9 heroes, swingwc1), which the API does not give, so the cycle is
 * converted to time only at the first read, where it is 0 on 98-100% of wind-ups (swingprobe1-4). Measured against
 * the fire (GetLastAttackTime rising) on every frame of 307 hero wind-ups (swingwc1, seed 30): within one frame (1/30 s)
 * on 97.7% (melee) and 98.2% (ranged), within two on 99.1% and 98.4%; first read up to three frames late, within one frame
 * on 93-95% and within two on 97.6-99%. Our lane creeps and towers the same way (swingwc2, seed 25): within one frame on
 * 97.5-100% and 97.8%. A read more than WINDUP_GAP after the last, or a cycle lower than the last,
 * starts a new wind-up. Remembers each attacker's wind-up across frames (weak keys).
 */
function windupLeft(a: TaskAttacker): number | undefined {
    if (a.GetAnimActivity === undefined) return undefined;
    const act = a.GetAnimActivity();
    if (act !== ACTIVITY_ATTACK && act !== ACTIVITY_ATTACK2) {
        windups.delete(a);
        return undefined;
    }
    if (a.GetAnimCycle === undefined || a.GetAttackPoint === undefined) return undefined;
    const t = now();
    const cycle = a.GetAnimCycle();
    const reading = a.GetAttackSpeed?.();
    const speed = math.max(0.01, reading ?? 1);
    const point = a.GetAttackPoint();
    let w = windups.get(a);
    if (w === undefined || cycle < w.c || t < w.t || t - w.t > WINDUP_GAP) {
        w = { t0: t, c0: cycle, t, c: cycle };
        windups.set(a, w);
    } else {
        w.t = t;
        w.c = cycle;
    }
    const left = windupOf(point, reading) - (t - w.t0) - w.c0 / speed;
    return left > 0 ? left : undefined;
}

/**
 * Seconds until `a`'s current attack on `creep` lands, or undefined when it is not winding one up: `windupLeft`, plus
 * a ranged attacker's projectile flight (`launchFlight`: distance less the launch offset, and a tower's drop, over projectile speed).
 */
function windupLanding(bot: TaskUnit, a: TaskAttacker, creep: TaskCreep, n: Nearby, known?: number): number | undefined {
    const t = windupLeft(a);
    if (t === undefined) return undefined;
    return t + launchFlight(a, creep, n, bot, known !== undefined ? known : projectileSpeed(a));
}

/**
 * Damage (after armour) the creep takes from others within `horizon` seconds (cut to FORECAST_MAX): attack projectiles in
 * flight, every attacker of either team winding up an attack on it, and (since slice pre-hit, 05/11/2026) the repeats of a
 * tower's or lane creep's such hit one attack cycle apart within the horizon, its phase being known. Attacks of an attacker
 * whose phase is unknown are not counted; the prediction runs every frame, so they enter it once their wind-up begins or
 * their projectile flies.
 */
export function incomingDamage(bot: TaskUnit, creep: TaskCreep, horizon: number): number {
    return physical(creep, scanAttackers(bot, creep, horizon, nearby(bot)).raw);
}

/**
 * Damage per second (after armour) of the attackers targeting the creep: `dps` all of them, `between` only those whose
 * phase is unknown (no wind-up now and no attack projectile in flight: their next hit lands at an unknown time within one
 * attack cycle, so it is extrapolated; one winding up or with a projectile in flight is credited with that hit and its
 * repeats by `incomingDamage`; since slice pre-hit, 05/11/2026, before which only a wind-up counted as known).
 */
export function incomingDps(bot: TaskUnit, creep: TaskCreep): { dps: number; between: number } {
    const s = scanAttackers(bot, creep, 0, nearby(bot));
    return { dps: physical(creep, s.dps), between: physical(creep, s.between) };
}

function attackersByTarget(bot: TaskUnit, n: Nearby): LuaTable<TaskAttacker, TaskAttacker[]> {
    if (n.byTarget !== undefined) return n.byTarget;
    const by = new LuaTable<TaskAttacker, TaskAttacker[]>();
    const myTeam = bot.GetTeam?.();
    // The side is the list the unit came in. CanBeSeen is "visible to the enemy team": it says nothing about our own
    // units, so only enemies are dropped by it (a fogged enemy's attack target cannot be read). A neutral has no enemy
    // team to ask, so it is not read through CanBeSeen; one in the fog reads no location and is `gone`.
    const add = (a: TaskAttacker, enemy: boolean, neutral = false): void => {
        if (a === (bot as unknown) || listedGone(n, a)) return;
        if (!neutral && (myTeam === undefined || enemy) && !(a.CanBeSeen?.() ?? true)) return;
        const target = a.GetAttackTarget?.();
        if (target === undefined || target === null) return;
        let list = by.get(target as TaskAttacker);
        if (list === undefined) {
            list = [];
            by.set(target as TaskAttacker, list);
        }
        list.push(a);
    };
    for (const c of laneCreeps(bot, n, true)) add(c, true);
    for (const c of laneCreeps(bot, n, false)) add(c, false);
    // Neutral creeps: a camp's neutrals on a pulled wave (or on a creep that walks past the camp). Without them the
    // belief and the forecast saw no damage coming to a creep the neutrals were killing (pullchain2, 24/11/2026: 7 of 22
    // denies at a camp lost after the swing, each reading idps=0). They are periodic attackers like lane creeps: kind
    // `creep`, their repeats counted once phased. UNVERIFIED in-game: their wind-up reading, that a fogged one reads no
    // location, and how CanBeSeen reads for a neutral-team unit.
    for (const c of bot.GetNearbyNeutralCreeps?.(QUERY_RADIUS) ?? []) add(c, false, true);
    for (const o of others(bot, n)) add(o, n.hostile!.get(o) === true);
    n.byTarget = by;
    return by;
}

/** The longest horizon the belief and `hpForecast` list repeats over, in seconds (a larger one is cut to it: the repeat loops run to the horizon). */
const FORECAST_MAX = 10;

/** An attack projectile in flight at the creep: its caster, seconds to landing and raw damage. */
interface Flight {
    caster: TaskAttacker;
    t: number;
    damage: number;
}

/**
 * The attack projectiles in flight at the creep (the bot's own left out unless `withSelf`), whatever the horizon, and per
 * caster the latest landing among them: the phase of its attack cycle. The belief (`scanAttackers`) and the forecast
 * (`hpForecast`) read the phase from this one place, so both see the same attacker as phased (review
 * 2026-11-05-sdk-slice-prehit F2: two copies disagreed on a projectile landing past a short horizon).
 */
function flightsAt(bot: TaskUnit, creep: TaskCreep, withSelf: boolean, n: Nearby): { flights: Flight[]; latest: LuaTable<TaskAttacker, number> } {
    const flights: Flight[] = [];
    const latest = new LuaTable<TaskAttacker, number>();
    const here = locOf(n, creep)!;
    for (const p of creep.GetIncomingTrackingProjectiles?.() ?? []) {
        const c = p.caster;
        if (p.is_attack !== true || c === undefined || c === null || (c.IsNull?.() ?? false)) continue;
        if (!withSelf && c === (bot as unknown)) continue;
        const speed = c.GetAttackProjectileSpeed?.() ?? 0;
        if (speed <= 0) continue;
        const t = flightTime(dist(p.location, here), math.max(0, (p.location.z ?? 0) - (here.z ?? 0) - HIT_HEIGHT), speed);
        flights.push({ caster: c, t, damage: c.GetAttackDamage?.() ?? 0 });
        latest.set(c, math.max(latest.get(c) ?? -math.huge, t));
    }
    return { flights, latest };
}

/**
 * The wind-up read is the shot already in flight: on the frame an attacker fires, its projectile is in the air while its
 * wind-up still reads a hair left, and counting both took one tower shot twice (rig tower-wave, 01/12/2026: wind-up left
 * 0.01 s beside a projectile launched that frame on 12 of 12 swings that counted two tower hits inside one attack cycle; 11
 * swung early and lost the creep). Two hits of one attacker land an attack cycle apart, so a wind-up landing within half a
 * cycle of its latest projectile's is that projectile.
 */
function sameShot(land: number | undefined, flight: number | undefined, period: number): boolean {
    return land !== undefined && flight !== undefined && math.abs(land - flight) < period / 2;
}

/**
 * `a`'s phase on the creep: `land` its wind-up's landing unless that is its shot already in flight (`sameShot`), `last` the
 * hit its repeats count from (that landing, else its latest projectile's). The one rule for the belief, `hpForecast` and
 * `towerCount`.
 */
function phaseOf(bot: TaskUnit, a: TaskAttacker, creep: TaskCreep, n: Nearby, latest: LuaTable<TaskAttacker, number>, period: number, known?: number): { land?: number; last?: number } {
    const seen = windupLanding(bot, a, creep, n, known);
    const land = sameShot(seen, latest.get(a), period) ? undefined : seen;
    return { land, last: land ?? latest.get(a) };
}

/**
 * An attacker with a hit in flight or a wind-up seen has a known phase: its next hit comes one attack cycle after that one
 * (`raw` counts the repeats within the horizon of a tower or creep; a hero's next attack is a choice), and it is not among
 * the `between` attackers whose next hit is spread as a rate. Counting a tower both ways read a ranged core's belief 30-45 HP
 * heavy under its own tower (its 80 per 0.81 s smeared past SEEN_AHEAD on top of the projectile already in flight), so it
 * swung early (slice pre-hit, 05/11/2026). The repeats assume the attacker stays on the creep (UNVERIFIED in-game: a tower
 * re-targets on hero aggro or when the creep leaves its range, a lane creep on aggro, a neutral leashes back to its camp),
 * as `hpForecast`'s do.
 */
function scanAttackers(bot: TaskUnit, creep: TaskCreep, horizon: number, n: Nearby): { raw: number; dps: number; between: number } {
    horizon = math.min(horizon, FORECAST_MAX);
    let raw = 0;
    let dps = 0;
    let between = 0;
    const { flights, latest } = flightsAt(bot, creep, false, n);
    for (const f of flights) if (f.t <= horizon) raw += f.damage;
    for (const a of attackersByTarget(bot, n).get(creep as TaskAttacker) ?? []) {
        if (a === (creep as TaskAttacker)) continue;
        const damage = a.GetAttackDamage?.() ?? 0;
        const period = a.GetSecondsPerAttack?.() ?? 1;
        const { land, last } = phaseOf(bot, a, creep, n, latest, period);
        if (land !== undefined && land <= horizon) raw += damage;
        dps += damage / period;
        if (last === undefined) between += damage / period;
        else if (period > 0 && n.heroes?.get(a) !== true) for (let t = last + period; t <= horizon; t += period) raw += damage;
    }
    return { raw, dps, between };
}

/**
 * One hit the forecast expects: seconds from now until it lands, damage after armour, the attacker's kind and the attacker,
 * and `commit`, seconds until the attack is committed (its attack point, after which it can no longer be cancelled): 0 for
 * a projectile in flight, the wind-up left for one winding up, and for a tower's or lane creep's repeat its landing less
 * its flight.
 */
export interface ForecastHit {
    t: number;
    damage: number;
    by: "tower" | "creep" | "hero" | "self";
    attacker: TaskAttacker;
    commit: number;
}

export interface HpForecast {
    /** HP and regen now. */
    hp: number;
    regen: number;
    horizon: number;
    /**
     * Hits at known times, sorted by `t`: attack projectiles in flight (the bot's own included), wind-ups seen, and for towers
     * and lane creeps the repeats of their latest known hit every attack cycle while they keep attacking it.
     */
    hits: ForecastHit[];
    /**
     * DPS after armour of the attackers on the creep with no hit in flight or wind-up (their next hit time is unknown),
     * spread evenly from SEEN_AHEAD on, as `believe` extrapolates them.
     */
    unphased: number;
    /** A tower among those: its hits are the forecast's largest, so with one unphased the hit times are not known. */
    unphasedTower: boolean;
    /**
     * The same attackers one by one: damage after armour, attack cycle, `first` the earliest their next hit can land (a wind-up
     * from now, plus flight for a ranged one) and `last` the latest (one cycle from now, plus flight: no wind-up is seen, so the
     * attacker is in its backswing or cooldown and its last hit landed by now). The bracket assumes the attacker is in range and
     * its wind-up readable; one still walking to the creep can land later.
     */
    unphasedHits: { damage: number; period: number; first: number; last: number }[];
}

/**
 * How `forecastHp` places the hits of the attackers whose phase is unknown: `spread` evenly from SEEN_AHEAD on (as the last-hit
 * belief), `early` each one's next hit at its `first` and every cycle after, `late` at its `last` and every cycle after.
 */
export type ForecastSchedule = "spread" | "early" | "late";

/**
 * The creep's HP over the next `horizon` seconds from the hits the attacker index already sees: projectiles in flight
 * (arrival = distance / projectile speed), wind-ups (`windupLanding`), and for a tower or lane creep, its latest known hit
 * repeated every `GetSecondsPerAttack` while it attacks the creep now (UNVERIFIED in-game that it stays on it: a tower re-targets
 * on hero aggro or when the creep leaves its range, and a lane creep on aggro, which the repeats do not foresee). Heroes are not repeated: their next attacks are choices, not a cycle. Repeats assume the distance, and so the
 * flight time, stays as now. A fact for a caller that plans more than the one swing `lastHit` makes (the pre-hit under a
 * tower); `forecastHp` reads it.
 */
export function hpForecast(bot: TaskUnit, creep: TaskCreep, horizon: number): HpForecast {
    // Repeats are listed up to the horizon, so an unbounded one would never end; a forecast past a few attack cycles says nothing.
    horizon = math.min(horizon, FORECAST_MAX);
    const n = nearby(bot);
    others(bot, n);
    const towers = n.towers!;
    const heroes = n.heroes!;
    const kindOf = (a: TaskAttacker): ForecastHit["by"] =>
        a === (bot as unknown) ? "self" : towers.get(a) === true ? "tower" : heroes.get(a) === true ? "hero" : "creep";
    const hits: ForecastHit[] = [];
    // The phase comes from every projectile in flight, one landing past the horizon included (it still says when the next
    // hit comes); only the hits themselves are cut to the horizon.
    const { flights, latest } = flightsAt(bot, creep, true, n);
    for (const f of flights) {
        if (f.t <= horizon) hits.push({ t: f.t, damage: physical(creep, f.damage), by: kindOf(f.caster), attacker: f.caster, commit: 0 });
    }
    let unphased = 0;
    let unphasedTower = false;
    const unphasedHits: { damage: number; period: number; first: number; last: number }[] = [];
    for (const a of attackersByTarget(bot, n).get(creep as TaskAttacker) ?? []) {
        if (a === (creep as TaskAttacker)) continue;
        const kind = kindOf(a);
        const damage = physical(creep, a.GetAttackDamage?.() ?? 0);
        const period = a.GetSecondsPerAttack?.() ?? 1;
        const speed = projectileSpeed(a);
        const { land, last } = phaseOf(bot, a, creep, n, latest, period, speed);
        const flight = launchFlight(a, creep, n, bot, speed);
        if (land !== undefined && land <= horizon) hits.push({ t: land, damage, by: kind, attacker: a, commit: math.max(0, land - flight) });
        if (last === undefined) {
            unphased += damage / period;
            if (kind === "tower") unphasedTower = true;
            unphasedHits.push({ damage, period, first: windupSeconds(a) + flight, last: period + flight });
            continue;
        }
        if (kind === "hero" || period <= 0) continue;
        for (let t = last + period; t <= horizon; t += period) hits.push({ t, damage, by: kind, attacker: a, commit: math.max(0, t - flight) });
    }
    table.sort(hits, (x, y) => x.t < y.t);
    return { hp: creep.GetHealth(), regen: creep.GetHealthRegen?.() ?? 0, horizon, hits, unphased, unphasedTower, unphasedHits };
}

/** The forecast's HP `t` seconds from now (may go below 0: the creep is dead by then), the unknown-phase hits placed by `schedule`. */
export function forecastHp(f: HpForecast, t: number, schedule: ForecastSchedule = "spread"): number {
    let hp = f.hp + f.regen * t;
    if (schedule === "spread") hp -= f.unphased * math.max(0, t - SEEN_AHEAD);
    else {
        for (const u of f.unphasedHits) {
            const first = schedule === "early" ? u.first : u.last;
            if (t >= first && u.period > 0) hp -= u.damage * (math.floor((t - first) / u.period) + 1);
        }
    }
    for (const h of f.hits) {
        if (h.t > t) break;
        hp -= h.damage;
    }
    return hp;
}

/**
 * How the belief counted a tower attacking the creep within `horizon` (the swing's relied horizon), read as `scanAttackers`
 * reads it: `n` its hits counted, `q` its projectiles in flight landing inside the horizon and `f` the earliest of them (s; -1
 * none), `u` its wind-up left and `l` that wind-up's landing (s; -1 not winding up, `l` also when it is the shot in flight), `d` the flight time by its distance and
 * projectile speed (0: read as no projectile), `r` the repeats counted and `p` its attack cycle (s). Undefined with no tower on
 * the creep. Swing-message attribution only.
 */
function towerCount(bot: TaskUnit, creep: TaskCreep, horizon: number): string | undefined {
    horizon = math.min(horizon, FORECAST_MAX);
    const n = nearby(bot);
    others(bot, n);
    const towers = n.towers!;
    for (const a of attackersByTarget(bot, n).get(creep as TaskAttacker) ?? []) {
        if (towers.get(a) !== true) continue;
        let q = 0;
        let first = -1;
        const { flights, latest } = flightsAt(bot, creep, false, n);
        for (const f of flights) {
            if (f.caster !== a || f.t > horizon) continue;
            q++;
            if (first < 0 || f.t < first) first = f.t;
        }
        const left = windupLeft(a);
        const period = a.GetSecondsPerAttack?.() ?? 1;
        const { land, last } = phaseOf(bot, a, creep, n, latest, period);
        const speed = projectileSpeed(a);
        const flight = launchFlight(a, creep, n, bot, speed);
        let hits = q;
        if (land !== undefined && land <= horizon) hits++;
        let repeats = 0;
        if (last !== undefined && period > 0) for (let t = last + period; t <= horizon; t += period) repeats++;
        return string.format("tn=%d tq=%d tf=%.2f tu=%.2f tl=%.2f td=%.2f tr=%d tp=%.2f", hits + repeats, q, first, left ?? -1, land ?? -1, flight, repeats, period);
    }
    return undefined;
}

/** The tower attacking the creep, if any. Swing-message attribution only. */
function towerOn(bot: TaskUnit, creep: TaskCreep): TaskAttacker | undefined {
    const n = nearby(bot);
    others(bot, n);
    for (const a of attackersByTarget(bot, n).get(creep as TaskAttacker) ?? []) if (n.towers!.get(a) === true) return a;
    return undefined;
}

/** Seconds until the earliest attack projectile of `a` in flight at the creep lands, or undefined with none. Attribution only. */
function shotOf(bot: TaskUnit, creep: TaskCreep, a: TaskAttacker): number | undefined {
    let first: number | undefined;
    for (const f of flightsAt(bot, creep, false, nearby(bot)).flights) if (f.caster === a && (first === undefined || f.t < first)) first = f.t;
    return first;
}

/**
 * Enemy heroes in the attacker index on the creep whose wind-up lands within `horizon` (the hits `believe` credited
 * as certain): their count, raw damage, and the latest of their commit points (seconds until their attack point).
 * Swing-message attribution only.
 */
function enemyHeroWindups(bot: TaskUnit, creep: TaskCreep, horizon: number): { n: number; raw: number; commit: number } {
    const heroes = new LuaTable<TaskAttacker, boolean>();
    for (const h of enemyHeroes(bot, nearby(bot))) heroes.set(h as TaskHero as TaskAttacker, true);
    let n = 0;
    let raw = 0;
    let commit = 0;
    const frame = nearby(bot);
    for (const a of attackersByTarget(bot, frame).get(creep as TaskAttacker) ?? []) {
        if (heroes.get(a) !== true) continue;
        const land = windupLanding(bot, a, creep, frame);
        if (land === undefined || land > horizon) continue;
        n++;
        raw += a.GetAttackDamage?.() ?? 0;
        commit = math.max(commit, windupLeft(a) ?? 0);
    }
    return { n, raw, commit };
}

/**
 * In-game check of the wind-up reader on enemy heroes (`windupLeft`; verified on our own heroes by swingwc1): over the frames a verb watched one
 * creep, how many had an enemy hero attacking it (`frames`), how many of those read that hero as winding up
 * (`windup`), and the raw animation reading of the last such hero (of the last wind-up frame once one was seen) (`act`, `cycle`, `point`; message fields hf hwf ha hc hpt). Message attribution only.
 */
interface HeroWatch {
    frames: number;
    windup: number;
    act: number;
    cycle: number;
    point: number;
}

function watchHeroes(bot: TaskUnit, creep: TaskCreep, w: HeroWatch): void {
    let seen = false;
    let winding = false;
    for (const h of enemyHeroes(bot, nearby(bot))) {
        const a = h as TaskHero as TaskAttacker;
        if (a.GetAttackTarget?.() !== creep) continue;
        seen = true;
        const up = windupLeft(a) !== undefined;
        if (up) winding = true;
        // After a wind-up frame, keep its reading: the animation that follows the hit says nothing about the reader.
        if (!up && (winding || w.windup > 0)) continue;
        w.act = a.GetAnimActivity?.() ?? -1;
        w.cycle = a.GetAnimCycle?.() ?? -1;
        w.point = a.GetAttackPoint?.() ?? -1;
    }
    if (seen) w.frames++;
    if (winding) w.windup++;
}

/**
 * In-game check of the wind-up reader on the creep's other attackers that are not heroes (lane creeps, neutral creeps
 * since slice engine-neutrals, towers; slice lh-unphased): over the frames a verb watched one creep, attacker readings (`n`, one per attacker per frame), those read as
 * winding up (`windup`), and the raw animation of the last one read (`act`, `cycle`, `point`, `spa` GetSecondsPerAttack).
 * A lane creep winds up for its attack point of each attack cycle, so a working reader reads about that share of a creep
 * attacker's frames as a wind-up. Message fields cf cwf ca cc cpt cs. Message attribution only.
 */
interface CreepWatch {
    n: number;
    windup: number;
    act: number;
    cycle: number;
    point: number;
    spa: number;
}

function watchCreeps(bot: TaskUnit, creep: TaskCreep, w: CreepWatch): void {
    const n = nearby(bot);
    others(bot, n);
    for (const a of attackersByTarget(bot, n).get(creep as TaskAttacker) ?? []) {
        if (a === (creep as TaskAttacker) || n.heroes?.get(a) === true) continue;
        w.n++;
        if (windupLeft(a) !== undefined) w.windup++;
        w.act = a.GetAnimActivity?.() ?? -1;
        w.cycle = a.GetAnimCycle?.() ?? -1;
        w.point = a.GetAttackPoint?.() ?? -1;
        w.spa = a.GetSecondsPerAttack?.() ?? -1;
    }
}

function creepWatchText(w: CreepWatch): string {
    if (w.n === 0) return " cf=0 cwf=0";
    return string.format(" cf=%d cwf=%d ca=%d cc=%.2f cpt=%.2f cs=%.2f", w.n, w.windup, w.act, w.cycle, w.point, w.spa);
}

function heroWatchText(w: HeroWatch): string {
    if (w.frames === 0) return " hf=0 hwf=0";
    return string.format(" hf=%d hwf=%d ha=%d hc=%.2f hpt=%.2f", w.frames, w.windup, w.act, w.cycle, w.point);
}

function ownOf(n: Nearby, bot: TaskUnit): Own {
    let o = n.owns.get(bot);
    if (o === undefined) {
        o = {};
        n.owns.set(bot, o);
    }
    return o;
}

function ownWindup(bot: TaskUnit, n: Nearby): number {
    const o = ownOf(n, bot);
    if (o.windup === undefined) o.windup = windupSeconds(bot);
    return o.windup;
}

/**
 * The centre-to-centre distance within which `attacker` begins an attack on `target` without moving: its attack range plus
 * both hull radii (`GetBoundingRadius`, 0 for a handle without one). `range` is the attacker's attack range when the caller
 * has already read it. Source: banked games (commit 628bfdd0, docs/contracts/attackReach.md), 21,212 hero attacks on lane creeps begun
 * within 0.12 s of the creep's death in 1,394 games: they began up to range + 40 from a melee creep (hull 16) and range + 32
 * from a ranged creep (hull 8) for heroes of hull 24, and 28 of 21,212 began farther.
 */
export function attackReach(attacker: TaskUnit, target: TaskCreep, range?: number): number {
    return (range ?? attacker.GetAttackRange()) + (attacker.GetBoundingRadius?.() ?? 0) + (target.GetBoundingRadius?.() ?? 0);
}

function ownRange(bot: TaskUnit, n: Nearby): number {
    const o = ownOf(n, bot);
    if (o.range === undefined) o.range = bot.GetAttackRange();
    return o.range;
}

function cooldownAt(bot: TaskUnit, n: Nearby): number {
    const o = ownOf(n, bot);
    if (o.cooldown === undefined) {
        const a = get()!;
        let left = 0;
        if (a.attackClock !== undefined && bot.GetSecondsPerAttack !== undefined && bot.GetLastAttackTime !== undefined) {
            const idle = bot.GetSecondsPerAttack() - ownWindup(bot, n);
            // A hit landing this frame can read a hair after the clock; one reading clearly ahead of it is ignored.
            const since = a.attackClock() - bot.GetLastAttackTime() + 0.01;
            if (since >= -0.1) left = math.max(0, since) < idle ? idle - math.max(0, since) : 0;
        }
        o.cooldown = left;
    }
    return o.cooldown;
}

/** Seconds until the bot can start its next swing (0 without the adapter's `attackClock`). */
export function cooldownLeft(bot: TaskUnit): number {
    return cooldownAt(bot, nearby(bot));
}

// LuaJIT (Dota) has math.atan2; Lua 5.3 (fengari, tests) folds it into math.atan.
const atan2: (this: void, y: number, x: number) => number = (math as any).atan2 ?? (math as any).atan;

/** Hero turn rate (radians per 0.03 s; heroes 0.5-0.9) and the angle an attack can start within. */
const TURN_RATE = 0.6;
const TURN_SLACK = 0.2;

/** Seconds to turn to face the creep (0 without GetFacing). */
export function turnTime(bot: TaskUnit, creep: TaskCreep): number {
    return turnAt(bot, creep, nearby(bot));
}

function turnAt(bot: TaskUnit, creep: TaskCreep, n: Nearby): number {
    const o = ownOf(n, bot);
    if (o.facing === undefined) o.facing = bot.GetFacing?.() ?? false;
    const facing = o.facing;
    if (facing === false) return 0;
    const a = locOf(n, bot)!;
    const b = locOf(n, creep)!;
    const want = atan2(b.y - a.y, b.x - a.x);
    let d = math.abs(want - (facing * Math.PI) / 180) % (2 * Math.PI);
    if (d > Math.PI) d = 2 * Math.PI - d;
    return (0.03 * math.max(0, d - TURN_SLACK)) / TURN_RATE;
}

/** Seconds from an attack order now until the bot's attack point: wind-up, cooldown left and turn. */
function ownCommitTime(bot: TaskUnit, creep: TaskCreep, n: Nearby): number {
    return ownWindup(bot, n) + cooldownAt(bot, n) + turnAt(bot, creep, n);
}

/**
 * Seconds from an attack order now until the bot's hit lands: wind-up (attack point / attack speed), the
 * cooldown left from its last attack (only with the adapter's `attackClock`), and projectile travel for a
 * ranged bot, and the turn to face the creep (`turnTime`).
 */
export function ownHitTime(bot: TaskUnit, creep: TaskCreep): number {
    return ownHit(bot, creep, nearby(bot));
}

function ownHit(bot: TaskUnit, creep: TaskCreep, n: Nearby): number {
    let t = ownCommitTime(bot, creep, n);
    const o = ownOf(n, bot);
    if (o.shot === undefined) o.shot = bot.GetAttackProjectileSpeed?.() ?? 0;
    const speed = o.shot;
    const range = ownRange(bot, n);
    if (range > RANGED_ABOVE && speed > 0) {
        const d = dist(locOf(n, bot)!, locOf(n, creep)!) - HERO_LAUNCH_OFFSET;
        t += math.min(math.max(0, d), range) / speed;
    }
    return t;
}

/** Per bot and creep, the error rolled once and kept until the creep is gone, so retries do not re-roll it. */
interface Roll {
    /** In [-1, 1]; scales own damage by 1 + eps * width. Positive: swings early. */
    eps: number;
    /** Seconds added to the prediction horizon. Positive: swings early; negative (and lapses): late. */
    shift: number;
}
const rolls: { [playerID: number]: LuaTable<TaskCreep, Roll> } = {};

/**
 * Clears this module's state that outlives a frame: the wind-up records, the per-bot skill rolls and the nearby index. For a
 * test's setup, or a host starting a new game; play needs no call (the wind-up record restarts on its own guards, the
 * index on a new frame).
 */
export function resetLastHitState(): void {
    for (const [k] of windups) windups.delete(k);
    for (const [k] of pairs(rolls)) delete rolls[k as number];
    for (const [k] of pairs(nearbyCache)) delete nearbyCache[k as number];
}

function rollFor(bot: TaskUnit, creep: TaskCreep): Roll {
    const id = bot.GetPlayerID();
    let byCreep = rolls[id];
    if (byCreep === undefined) {
        byCreep = setmetatable(new LuaTable<TaskCreep, Roll>(), { __mode: "k" });
        rolls[id] = byCreep;
    }
    let r = byCreep.get(creep);
    if (r === undefined) {
        const width = Skill.lastHitError(bot);
        let shift = (2 * Skill.random() - 1) * width * Skill.TIMING_PER_ERROR;
        if (Skill.random() < Skill.lapseChance(bot)) shift -= Skill.lerp(LAPSE_MIN, LAPSE_MAX, Skill.random());
        r = { eps: 2 * Skill.random() - 1, shift };
        byCreep.set(creep, r);
    }
    return r;
}

/** True once the bot's error for this creep has been rolled (a peek: never rolls one, so it draws no random number). */
function hasRoll(bot: TaskUnit, creep: TaskCreep): boolean {
    return rolls[bot.GetPlayerID()]?.get(creep) !== undefined;
}

interface Belief {
    /** Seconds until our hit would land if ordered now. */
    tHit: number;
    /** True when nothing visible kills the creep before our hit lands (exact, no error). */
    survives: boolean;
    /** HP the bot believes the creep will have when its hit lands, before its own damage. */
    hpAtHit: number;
    /** Seconds of seen hits (wind-ups, projectiles) `hpAtHit` subtracted: shortened by a negative roll shift. */
    relied: number;
    /** Own damage as the bot believes it (error applied, after armour). */
    mine: number;
    /** `incomingDps`'s `dps`, from the same scan as the belief. */
    dps: number;
}

/**
 * What the bot believes about a swing ordered now. A negative timing shift shortens the horizon (late swing);
 * a positive one extends it with the attackers' DPS, i.e. counts hits that have not started yet (early swing):
 * the visible prediction alone cannot over-anticipate, so without that extrapolation early errors vanish.
 * `observedDps` is the creep's measured HP loss per second while the caller watched it (0 when unknown). The part
 * of it the attacker index does not account for (observed minus the indexed attackers' DPS) is damage from
 * attackers the index misses (fogged, untracked), extrapolated over the horizon; where the index sees every
 * attacker the belief is unchanged, so the seen wind-ups keep their phase information. In the lane-only
 * calibration games (llhscn1, 03/11/2026) the seen hits came to about half the damage that landed before our hit.
 */
function believe(bot: TaskUnit, creep: TaskCreep, withError: boolean, observedDps: number = 0, n: Nearby = nearby(bot), known?: CreepNow): Belief {
    const tHit = ownHit(bot, creep, n);
    const regen = known !== undefined ? known.regen : creep.GetHealthRegen?.() ?? 0;
    const hp = known !== undefined ? known.hp : creep.GetHealth();
    // Only hits landing at least one server tick before ours are relied on: one landing in the same tick may be
    // applied after ours, and the creep survives our swing. (The margin is not the host's think gap: a hit landing
    // 0.1 s before ours is applied before it however rarely the body is stepped; tying the two together made the
    // verb ignore every hit in the last 0.2 s before its own and swing late, llhscn1.)
    // Beyond SEEN_AHEAD, hits that land before ours have not started their wind-up yet: extrapolate the DPS of
    // the attackers between swings over that part of the horizon (without it, ranged swings with 0.6-1 s horizons
    // come late). An attacker already winding up is credited with that hit above and not extrapolated too: counting
    // both read a 0.6-1 s horizon 12-30 HP too heavy and swung early (llhscn2, half the swings past 0.6 s missed).
    const relied = math.max(0, tHit - MIN_MARGIN);
    // One scan gives `incomingDps` and `incomingDamage(relied)` both: the rates do not depend on the horizon.
    const s = scanAttackers(bot, creep, relied, n);
    const dps = physical(creep, s.dps);
    const between = physical(creep, s.between);
    // The observed loss already includes regen (a negative regen is a drain the model counts below).
    const unseen = math.max(0, observedDps + regen - dps);
    const certain = hp + regen * tHit - physical(creep, s.raw);
    const visible = certain - math.max(0, relied - SEEN_AHEAD) * between - unseen * relied;
    let believed = visible;
    let reliedUsed = relied;
    let width = 0;
    let eps = 0;
    if (withError) {
        const r = rollFor(bot, creep);
        width = Skill.lastHitError(bot);
        eps = r.eps;
        if (r.shift < 0) {
            const h = math.max(0, relied + r.shift);
            reliedUsed = h;
            believed = hp + regen * h - physical(creep, scanAttackers(bot, creep, h, n).raw) - math.max(0, h - SEEN_AHEAD) * between - unseen * h;
        } else if (r.shift > 0) {
            believed = visible + regen * r.shift - dps * r.shift;
        }
    }
    return {
        tHit,
        // Survival is judged on seen hits only; the extrapolated ones may never come.
        survives: certain > 0,
        hpAtHit: believed,
        relied: reliedUsed,
        // The lowest roll of the damage spread: a swing on the average roll fails about half the borderline creeps.
        mine: known !== undefined && !withError ? known.mine : lowestHit(bot, creep, n, 1 + eps * width),
        dps,
    };
}

/**
 * The bot's lowest damage roll on the creep after armour, scaled by `scale` before armour. `believe`'s own damage and
 * `cannotComeDue`'s bound must stay this one expression: the shortcut is exact only while they agree.
 */
function lowestHit(bot: TaskUnit, creep: TaskCreep, n: Nearby, scale: number = 1): number {
    const o = ownOf(n, bot);
    if (o.damage === undefined) {
        o.damage = bot.GetAttackDamage!();
        o.variance = bot.GetBaseDamageVariance?.() ?? 0;
    }
    return physical(creep, (o.damage - o.variance!) * scale);
}

/** A creep's HP and regen now, and the bot's lowest-roll hit on it without error: what `believe` reads first. */
interface CreepNow {
    hp: number;
    regen: number;
    mine: number;
}

/** Swing now: the creep survives everyone else until our hit lands, and (as believed) our hit then kills it. */
function due(b: Belief): boolean {
    return b.survives && b.hpAtHit <= b.mine;
}

/**
 * The kill window over an attempt's frames before its swing (message attribution only; it changes no decision): the window is
 * open on a frame when `due` holds for a swing ordered then, from wherever the bot stands. `at` seconds from the attempt's
 * start to the first open frame (-1 never), `by` what held the swing back on that frame (`swing` none: it swung; `paused` the
 * frame came after a gap longer than PAUSE_GAP; `range`, `cd`, `hp50` as `why`; `none` never open), `frames` the open frames,
 * `gap` the longest gap between the frames the verb was stepped at (s), swing and confirmation included.
 */
interface Window {
    at: number;
    by: string;
    frames: number;
    gap: number;
}

function windowText(w: Window): string {
    return string.format(" wo=%.2f wb=%s wn=%d wg=%.2f", w.at, w.by, w.frames, w.gap);
}

function isRangedCreep(c: TaskCreep): boolean {
    const name = c.GetUnitName?.();
    if (name === undefined) return false;
    return string.find(name, "ranged", 1, true)[0] !== undefined || string.find(name, "siege", 1, true)[0] !== undefined;
}

function deniable(c: TaskCreep): boolean {
    const max = c.GetMaxHealth?.();
    return max === undefined || c.GetHealth() < max / 2;
}

/**
 * Of `creeps`, the one closest to dying to our hit (exact prediction, no error), preferring a ranged or siege
 * creep already killable when the bot's skill is above RANGED_PRIORITY_SKILL.
 */
function choose(bot: TaskUnit, creeps: TaskCreep[]): TaskCreep | undefined {
    let best: TaskCreep | undefined;
    let bestMargin = Infinity;
    let ranged: TaskCreep | undefined;
    const preferRanged = Skill.of(bot) > RANGED_PRIORITY_SKILL;
    for (const c of creeps) {
        const b = believe(bot, c, false);
        const margin = b.hpAtHit - b.mine;
        if (margin < bestMargin) {
            bestMargin = margin;
            best = c;
        }
        if (preferRanged && ranged === undefined && b.survives && margin <= 0 && isRangedCreep(c)) ranged = c;
    }
    return ranged ?? best;
}

/**
 * Deny heuristic, UNVERIFIED in-game: assumes an enemy hero attacking the creep on its last live frame
 * landed the killing blow, and that Dota hands back the same handle for the same unit so `==` matches.
 */
function enemyTargeting(bot: TaskUnit, creep: TaskCreep): boolean {
    const heroes = bot.GetNearbyHeroes?.(1200, true, 0);
    if (heroes === undefined) return false;
    for (const h of heroes) {
        if (h.GetAttackTarget?.() === creep) return true;
    }
    return false;
}

export interface LaneTarget {
    creep: TaskCreep;
    /** `prehit`: never offered by laneTargets; a caller's pick that `laneFarm` carries out as one attack (see LaneFarmOpts.pick). */
    kind: "lasthit" | "deny" | "prehit";
    /** Seconds until a swing ordered then would be due (0: due now), or the walk into attack reach (`attackReach`) if longer. */
    eta: number;
    /** Seconds until a swing ordered then would be due (0: due now). */
    due: number;
    /** Seconds to walk into attack reach (`attackReach`) at the current speed (0: in reach). */
    walk: number;
    /** Seconds until the creep dies to the others' damage at their current DPS (exact, as `due`). */
    dies: number;
    /** A ranged or siege creep (more gold and XP than a melee one). */
    ranged: boolean;
}

export interface LaneTargetsOpts {
    /** Creeps farther than this are ignored. Default max(800, attack range + 400). */
    radius?: number;
    /**
     * Only creeps that become killable at most this many seconds after the bot could be in range are returned,
     * so a melee hero standing outside the creep rings sets off in time. Default 1.
     */
    within?: number;
    /** Consider allied creeps to deny. Default true. */
    deny?: boolean;
    /** Consider enemy creeps to last-hit. Default true. */
    lastHit?: boolean;
}

/**
 * True only where `etaOf`'s full belief answers undefined anyway, read without it: no attacker in the index on the creep
 * and no attack projectile of another's in flight at it (incoming DPS 0), no drain (regen >= 0: the believed HP at our
 * hit is then at least its HP now), and its HP above the bot's lowest-roll hit (the belief's `mine` without error), so
 * the margin is positive with nothing to close it. Reads nothing that holds state (no wind-up record, no roll).
 */
function cannotComeDue(bot: TaskUnit, c: TaskCreep, n: Nearby, cur: CreepNow): boolean {
    if (cur.regen < 0) return false;
    // The belief adds and subtracts regen terms; within float rounding of the hit, leave the answer to it.
    if (cur.hp - cur.mine <= 1e-6) return false;
    for (const a of attackersByTarget(bot, n).get(c as TaskAttacker) ?? []) {
        if (a !== (c as TaskAttacker)) return false;
    }
    return flightsAt(bot, c, false, n).flights.length === 0;
}

/**
 * Seconds until the creep is killable by a swing ordered then, the walk into attack reach (`attackReach`), and until it dies to the
 * others at their current DPS (hp at our hit over that DPS, plus our hit time; infinite with no one on it).
 */
function etaOf(bot: TaskUnit, c: TaskCreep, walkSpeed: number, n: Nearby): [number, number, number] | undefined {
    const cur: CreepNow = { hp: c.GetHealth(), regen: c.GetHealthRegen?.() ?? 0, mine: lowestHit(bot, c, n) };
    if (cannotComeDue(bot, c, n, cur)) return undefined;
    const b = believe(bot, c, false, 0, n, cur);
    if (!b.survives) return undefined;
    const walk = math.max(0, dist(locOf(n, bot)!, locOf(n, c)!) - attackReach(bot, c, ownRange(bot, n))) / walkSpeed;
    const margin = b.hpAtHit - b.mine;
    const dps = b.dps + math.max(0, -cur.regen);
    const dies = dps > 0 ? b.tHit + b.hpAtHit / dps : math.huge;
    if (margin <= 0) return [0, walk, dies];
    if (dps <= 0) return undefined;
    return [margin / dps, walk, dies];
}

/**
 * The lane creeps that become killable within `within` seconds of the bot reaching attack reach (`attackReach`), enemy creeps
 * first, then allied ones (a caller's tie-break may rely on that order; within each side, the host's creep order): enemy creeps to last-hit (the adapter's `lastHitFilter` applies) and allied creeps to deny. Facts only, with
 * exact prediction and no skill error (the verbs apply that when they swing): eta is when the creep becomes
 * killable by a swing ordered then (from incoming DPS), or the walk into attack reach if longer. Which one to go for is
 * the caller's choice.
 */
export function laneTargets(bot: TaskUnit, opts: LaneTargetsOpts = {}): LaneTarget[] {
    const out: LaneTarget[] = [];
    if (bot.GetAttackDamage === undefined || bot.GetAttackPoint === undefined || bot.GetNearbyLaneCreeps === undefined) {
        return out;
    }
    const adapter = get()!;
    const n = nearby(bot);
    const radius = opts.radius ?? math.max(800, ownRange(bot, n) + 400);
    const within = opts.within ?? 1;
    const speed = math.max(100, bot.GetCurrentMovementSpeed?.() ?? 300);
    const here = locOf(n, bot)!;
    const consider = (c: TaskCreep, kind: "lasthit" | "deny"): void => {
        if (listedGone(n, c) || dist(here, locOf(n, c)!) > radius) return;
        if (kind === "lasthit" && adapter.lastHitFilter !== undefined && !adapter.lastHitFilter(bot, c)) return;
        const e = etaOf(bot, c, speed, n);
        if (e === undefined || e[0] - e[1] > within) return;
        out.push({ creep: c, kind, eta: math.max(e[0], e[1]), due: e[0], walk: e[1], dies: e[2], ranged: isRangedCreep(c) });
    };
    if (opts.lastHit !== false) for (const c of laneCreeps(bot, n, true)) consider(c, "lasthit");
    if (opts.deny !== false && bot.GetDenies !== undefined) for (const c of laneCreeps(bot, n, false)) consider(c, "deny");
    return out;
}

export interface LastHitOpts {
    /** Seconds to wait for the creep to become due before failing `timeout`. Default 1.5. */
    maxWait?: number;
    deadline?: number;
    target?: TaskCreep;
    /** Default attack range + 300. */
    searchRadius?: number;
    /** Hold tag passed to the adapter's `hold` while standing in attack reach (`attackReach`) waiting. */
    hold?: string;
    interruptIf?: (this: void) => boolean;
    /**
     * Where to stand to hit the creep, re-read each frame (as `holdAt`'s point). A spot within `attackReach` of the creep replaces the
     * creep as the walk's destination, and in `wait` the bot steps to it when it is more than STAND_TOLERANCE away, no wind-up of its own is
     * under way and the walk ends before the creep could be due; a spot beyond reach, or none, leaves today's walk to the creep. Never
     * ordered once the swing is. The message carries `st` (move orders to the spot), `sd` (distance to it on the last frame it was
     * offered within reach) and `sk` (frames in `wait` it was not walked to because the walk would not fit).
     */
    standAt?: (this: void) => Vec | undefined;
    /**
     * Called once on each change of the verb's phase, with the time it was entered: `walk` (outside attack reach, moving in),
     * `wait` (in reach, no swing ordered yet), `swing` (the attack is ordered, not yet confirmed). Called on the frame of the change,
     * after the order of a `swing`. A verb that never reaches a phase never reports it.
     */
    onPhase?: (this: void, phase: LastHitPhase, t: number) => void;
}

export type LastHitPhase = "walk" | "wait" | "swing";

type Mode = "lasthit" | "deny";

function* strike(bot: TaskUnit, mode: Mode, opts: LastHitOpts): TaskBody {
    const adapter = get()!;
    if (bot.GetAttackDamage === undefined || bot.GetAttackPoint === undefined) return fail("unsupported");
    if (mode === "deny" && bot.GetDenies === undefined) return fail("unsupported");
    const start = now();
    const maxWait = opts.maxWait ?? 1.5;

    let creep = opts.target;
    if (creep === undefined) {
        if (bot.GetNearbyLaneCreeps === undefined) return fail("unsupported");
        const radius = opts.searchRadius ?? bot.GetAttackRange() + 300;
        const here = bot.GetLocation();
        const n = nearby(bot);
        let candidates = 0;
        const allowed: TaskCreep[] = [];
        for (const c of laneCreeps(bot, n, mode !== "deny")) {
            if (!gone(c) && dist(here, c.GetLocation()) <= radius) {
                candidates++;
                if (mode === "deny" || adapter.lastHitFilter === undefined || adapter.lastHitFilter(bot, c)) {
                    allowed.push(c);
                }
            }
        }
        creep = choose(bot, allowed);
        if (creep === undefined) return fail(candidates > 0 ? "etiquette" : "no_target");
    } else if (mode === "lasthit" && adapter.lastHitFilter !== undefined && !adapter.lastHitFilter(bot, creep)) {
        return fail("etiquette");
    }

    const counter = (): number => (mode === "deny" ? bot.GetDenies!() : bot.GetLastHits());
    const lostReason = (enemyOnIt: boolean): Reason => (mode === "lasthit" && enemyOnIt ? "denied" : "taken_by_other");
    const baseline = counter();
    let enemyOnIt = false;
    let tHit = 0;
    const heroes: HeroWatch = { frames: 0, windup: 0, act: -1, cycle: -1, point: -1 };
    const creeps: CreepWatch = { n: 0, windup: 0, act: -1, cycle: -1, point: -1, spa: -1 };
    let diag = "";
    // Before a swing, what held it back on the last frame (in-game attribution of a lost creep that was never swung at):
    // `range` walking in, `cd` attack cooldown, `hp50` a deny above half HP, `wait` the kill belief not yet due.
    let held = "start";
    let phase: LastHitPhase | undefined;
    const enter = (p: LastHitPhase): void => {
        if (p === phase) return;
        phase = p;
        if (opts.onPhase !== undefined) opts.onPhase(p, now());
    };
    const win: Window = { at: -1, by: "none", frames: 0, gap: 0 };
    let standOrders = 0;
    let standDist = -1;
    let standSkips = 0;
    let lastStand: Vec | undefined;
    let lastStandAt = 0;
    const standText = (): string => (standOrders > 0 || standDist >= 0 || standSkips > 0 ? string.format(" st=%d sd=%d sk=%d", standOrders, math.floor(standDist), standSkips) : "");
    // The stand spot for this frame: only one within the bot's attack reach of the creep counts.
    const standSpot = (): Vec | undefined => {
        if (opts.standAt === undefined) return undefined;
        const s = opts.standAt();
        if (s === undefined || dist(s, creep!.GetLocation()) > attackReach(bot, creep!)) return undefined;
        standDist = dist(bot.GetLocation(), s);
        return s;
    };
    // A move order to the spot only when it is new, has moved, or the last is old: an order the host replaced in between is renewed.
    const moveToStand = (s: Vec, t: number): void => {
        if (lastStand !== undefined && dist(lastStand, s) <= STAND_MOVED && t - lastStandAt < STAND_REFRESH) return;
        bot.Action_MoveToLocation(s);
        lastStand = s;
        lastStandAt = t;
        standOrders++;
    };
    // On a frame that does not judge the swing (walking, cooldown, deny above half HP), whether it would be due: the belief
    // with the bot's error once rolled, exact before (rolling here would draw a random number the decision would not have).
    const openNow = (): boolean => due(believe(bot, creep!, hasRoll(bot, creep!), observedDps));
    const opened = (t: number, gap: number, by: string): void => {
        if (win.frames === 0) {
            win.at = t - start;
            win.by = by !== "swing" && gap > PAUSE_GAP ? "paused" : by;
        }
        win.frames++;
    };
    const early = (r: Result): Result => {
        r.message = string.format("w=%.2f why=%s", now() - start, held) + standText() + windowText(win) + heroWatchText(heroes) + creepWatchText(creeps);
        return r;
    };
    let lastFrame: number | undefined;
    // The tower on the creep at the swing with no shot of its in flight then: its next shot is checked against the wind-up read.
    let tower: TaskAttacker | undefined;
    let margin = MIN_MARGIN;
    // In-game calibration: the mean gap between the frames this verb saw (how often the host steps the body).
    let gapSum = 0;
    let gapN = 0;
    // The damage actually landing on the creep, seen attackers or not: its HP as this verb saw it over the last
    // OBSERVE_WINDOW seconds, read as a lower bound on the rate (the loss over the window less one hit, the largest
    // single-frame drop seen). The window average over-reads by up to one hit whenever it does not divide the hit
    // period, and an over-read swings early while an under-read of the same size still lands (a swing's believed
    // HP at landing is at most one frame of damage under the kill, but the whole own damage above zero).
    const seen: { t: number; hp: number }[] = [];
    let observedDps = 0;
    // The count on the last frame the creep was alive: a rise after it, seen with the creep gone, is the hit that took it.
    let lastCount = baseline;
    while (true) {
        const t = now();
        let gap = 0;
        if (lastFrame !== undefined && t > lastFrame) {
            gap = t - lastFrame;
            margin = math.min(MAX_MARGIN, math.max(MIN_MARGIN, 1.2 * gap));
            gapSum += gap;
            gapN++;
            win.gap = math.max(win.gap, gap);
        }
        lastFrame = t;
        if (!gone(creep)) {
            lastCount = counter();
            const hp = creep.GetHealth();
            seen.push({ t, hp });
            while (seen.length > 1 && t - seen[1].t >= OBSERVE_WINDOW) table.remove(seen, 1);
            const span = t - seen[0].t;
            let biggest = 0;
            for (let i = 1; i < seen.length; i++) biggest = math.max(biggest, seen[i - 1].hp - seen[i].hp);
            observedDps = span >= OBSERVE_MIN ? math.max(0, (seen[0].hp - hp - biggest) / span) : 0;
        }
        if (!bot.IsAlive()) return early(fail("dead"));
        if (gone(creep)) {
            // A swing the bot's host ordered before this verb's (already in flight at the go) took the creep: the count rose with no
            // swing of this verb's, which the message says (`hit=other`) so the two can be told apart.
            if (counter() > lastCount) {
                const r = early(ok());
                r.message = "hit=other " + r.message;
                return r;
            }
            return early(fail(lostReason(enemyOnIt)));
        }
        if (opts.interruptIf !== undefined && opts.interruptIf()) return early(fail("interrupted"));
        if (now() - start > maxWait || expired(opts.deadline)) return early(fail("timeout"));
        if (mode === "lasthit") enemyOnIt = enemyTargeting(bot, creep);
        watchHeroes(bot, creep, heroes);
        watchCreeps(bot, creep, creeps);
        const away = dist(bot.GetLocation(), creep.GetLocation()) - attackReach(bot, creep);
        if (away > 0) {
            enter("walk");
            held = string.format("range d=%d", math.floor(away));
            if (openNow()) opened(t, gap, "range");
            const s = standSpot();
            if (s !== undefined) moveToStand(s, t);
            else {
                lastStand = undefined;
                bot.Action_MoveToLocation(creep.GetLocation());
            }
        } else {
            enter("wait");
            const s = standSpot();
            if (s !== undefined && standDist > STAND_TOLERANCE) {
                const n = nearby(bot);
                const e = etaOf(bot, creep, math.max(100, bot.GetCurrentMovementSpeed?.() ?? 300), n);
                const walk = standDist / math.max(100, bot.GetCurrentMovementSpeed?.() ?? 300);
                const a = get()!;
                const winding = a.attackClock === undefined || bot.GetLastAttackTime === undefined || a.attackClock() - bot.GetLastAttackTime() < ownWindup(bot, n);
                if (!winding && e !== undefined && e[0] > walk + margin) moveToStand(s, t);
                else standSkips++;
            }
            const cd = cooldownLeft(bot);
            held = mode === "deny" && !deniable(creep) ? "hp50" : string.format("cd c=%.2f", cd);
            // An order given during the attack cooldown starts the swing later than the prediction's horizon
            // covers (hits not yet wound up are unseen), so the decision waits until the swing can start.
            if ((mode === "lasthit" || deniable(creep)) && cooldownLeft(bot) <= math.max(margin, COOLDOWN_QUEUE)) {
                const b = believe(bot, creep, true, observedDps);
                held = string.format("wait hp=%d pred=%d mine=%d", math.floor(creep.GetHealth()), math.floor(b.hpAtHit), math.floor(b.mine));
                if (due(b)) {
                    opened(t, gap, "swing");
                    tHit = b.tHit;
                    // In-game calibration (docs/API.md "UNVERIFIED"): what the swing was based on.
                    diag = string.format("w=%.2f hp=%d pred=%d mine=%d t=%.2f m=%.2f obs=%d idps=%d", now() - start, math.floor(creep.GetHealth()), math.floor(b.hpAtHit), math.floor(b.mine), b.tHit, margin, math.floor(observedDps), math.floor(b.dps));
                    // Enemy hero wind-ups this swing counted as certain (a feint would break them): `ew` how many, `er` 1
                    // when the swing is due only because of them, `ec` the latest of their commit points and `oc` ours
                    // (seconds from now).
                    const ew = enemyHeroWindups(bot, creep, b.relied);
                    if (ew.n > 0) {
                        diag = string.format("%s ew=%d er=%d ec=%.2f oc=%.2f", diag, ew.n, b.hpAtHit + physical(creep, ew.raw) > b.mine ? 1 : 0, ew.commit, ownCommitTime(bot, creep, nearby(bot)));
                    }
                    const tc = towerCount(bot, creep, b.relied);
                    if (tc !== undefined) diag = diag + " " + tc;
                    tower = towerOn(bot, creep);
                    if (tower !== undefined && shotOf(bot, creep, tower) !== undefined) tower = undefined;
                    bot.Action_AttackUnit(creep, true);
                    enter("swing");
                    break;
                }
            } else if (openNow()) {
                opened(t, gap, mode === "deny" && !deniable(creep) ? "hp50" : "cd");
            }
            if (opts.hold !== undefined && adapter.hold !== undefined) adapter.hold(bot, opts.hold);
        }
        yield;
    }

    const swingAt = now();
    // GetLastAttackTime rises when the attack fires (a ranged hero's projectile leaves), not when it lands, so the
    // outcome is judged against the predicted landing time instead: a creep lost before it was taken by someone
    // else; one alive (or killed by someone else) after it was missed.
    const landBy = (): boolean => now() - swingAt >= tHit;
    // Calibration of the prediction against the game (docs/API.md "Message"): when the attack fired (`fa`, from
    // GetLastAttackTime rising; -1 never seen) and the creep's HP on the first frame at or past the predicted
    // landing (`lhp`; 0 gone, -1 never reached), beside the frame gap (`fg`).
    const atk0 = bot.GetLastAttackTime?.();
    let fireAt: number | undefined;
    let landHp: number | undefined;
    let shotAt: number | undefined;
    let shotLands = -1;
    let shotHeight = -1;
    let towerOnIt = 1;
    let towerHitAt: number | undefined;
    let towerGone = false;
    let hpBefore = gone(creep) ? 0 : creep.GetHealth();
    const towerHit = tower !== undefined ? physical(creep, tower.GetAttackDamage?.() ?? 0) : 0;
    const out = (r: Result): Result => {
        const hp = gone(creep) ? 0 : math.floor(creep.GetHealth());
        const shot = tower !== undefined ? string.format(" tk=%.2f tz=%.2f tg=%d ty=%d th=%.2f", shotAt ?? -1, shotLands, towerOnIt, shotHeight, towerHitAt ?? -1) : "";
        r.message = string.format("%s%s end=%d dt=%.2f fa=%.2f lhp=%d fg=%.3f", diag, shot, hp, now() - swingAt, fireAt ?? -1, landHp ?? -1, gapN > 0 ? gapSum / gapN : 0) + standText() + windowText(win) + heroWatchText(heroes) + creepWatchText(creeps);
        return r;
    };
    while (true) {
        yield;
        const t = now();
        if (t > lastFrame!) win.gap = math.max(win.gap, t - lastFrame!);
        lastFrame = t;
        if (fireAt === undefined && atk0 !== undefined && bot.GetLastAttackTime!() > atk0) fireAt = now() - swingAt;
        if (landHp === undefined && landBy()) landHp = gone(creep) ? 0 : math.floor(creep.GetHealth());
        if (tower !== undefined && !towerGone && gone(tower)) towerGone = true;
        if (tower !== undefined && towerHitAt === undefined) {
            const hp = gone(creep) ? 0 : creep.GetHealth();
            // Only once its shot was seen in flight: before that a drop this size is someone else's hit.
            if (shotAt !== undefined && hpBefore - hp >= 0.6 * towerHit) towerHitAt = t - swingAt;
            hpBefore = hp;
        }
        if (tower !== undefined && !towerGone && shotAt === undefined && !gone(creep)) {
            const lands = shotOf(bot, creep, tower);
            if (lands !== undefined) {
                shotAt = t - swingAt;
                shotLands = lands;
                for (const p of creep.GetIncomingTrackingProjectiles?.() ?? []) {
                    if (p.caster === tower) shotHeight = math.floor(((p.location as { z?: number }).z ?? 0) - ((creep.GetLocation() as { z?: number }).z ?? 0));
                }
            } else towerOnIt = tower.GetAttackTarget?.() === (creep as unknown) ? 1 : 0;
        }
        if (counter() > baseline) return out(ok());
        // Gone with no credit: a late swing (someone else's hit took it) unless ours had fired by the predicted
        // landing. A creep that dies during our wind-up cancels the attack, so "gone past the landing time" alone
        // said `missed` for swings that were late by a fraction of a frame (half of llhscn1's `missed`).
        // Gone after our landing with the attack fired, or still alive at the landing: our hit did not kill it (missed).
        // Gone before, or at the landing with no attack fired (killed in our wind-up): someone else took it.
        if (gone(creep)) return out(fail(landBy() && (fireAt !== undefined || (landHp ?? 0) > 0) ? "missed" : lostReason(enemyOnIt)));
        if (!bot.IsAlive()) return out(fail("dead"));
        if (now() - swingAt > tHit + CONFIRM_SLACK) return out(fail("missed"));
        if (mode === "lasthit") enemyOnIt = enemyTargeting(bot, creep);
        if (!gone(creep)) {
            watchHeroes(bot, creep, heroes);
            watchCreeps(bot, creep, creeps);
        }
    }
}

/**
 * Last-hits an enemy lane creep (`opts.target`, or the best one within `searchRadius` that the adapter's
 * `lastHitFilter` allows). Waits in attack reach (`attackReach`) until the bot believes its hit, ordered now, lands after
 * everyone else's incoming damage and kills: `creepHP + regen * t - incoming(t) <= ownDamage`, where t is the
 * own hit time (wind-up, cooldown, projectile travel) and incoming counts attack projectiles in flight and
 * wind-ups of creeps, heroes and towers targeting the creep. The belief carries a per-creep error from the
 * bot's skill (see docs/API.md): misses are early swings (`missed`) or late ones (`taken_by_other`/`denied`).
 * Ok once the bot's last-hit count rises.
 */
export function* lastHit(bot: TaskUnit, opts: LastHitOpts = {}): TaskBody {
    return yield* strike(bot, "lasthit", opts);
}

/**
 * Denies an allied lane creep: as `lastHit`, but only swings while the creep is below 50% HP (Dota refuses
 * the order above it), and confirms on the bot's deny count. `lastHitFilter` does not apply; whether a core
 * should deny rather than last-hit is the body's decision. Lost to an enemy last hit: `taken_by_other`.
 */
export function* deny(bot: TaskUnit, opts: LastHitOpts = {}): TaskBody {
    return yield* strike(bot, "deny", opts);
}
