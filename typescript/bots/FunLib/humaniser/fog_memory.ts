/**
 * The fog memory read (anti-dummy sprint 1, ticket 3; ARCHITECTURE rule 18): where each enemy hero is, or was last seen, as
 * the team knows it. Perception only: no reach, threat or damage is worked out here (the danger and threat reads do that).
 *
 * The sightings are `threat.ts`'s (`Threat.SightingOf`, the API's GetHeroLastSeenInfo); an enemy in sight now is read from the
 * enemy hero list. One VM serves a team, so the list is read once per team and `DotaTime()` and every asker gets its own copy.
 *
 * Stored (outlives a frame): the movement speed each enemy hero had the last time this read saw it, kept per team. It is
 * written only when the read is asked while the hero is in sight, so it is the speed at the last ask in sight, not at the last
 * frame in sight. `threat.ts` keeps its own (`Threat.SeenSpeed`, written by its non-passive reads): two homes for one quantity
 * until the threat and danger reads move onto this one (BACKLOG).
 */
import { Unit, UnitType, Vector } from "bots/ts_libs/dota";
import * as Threat from "bots/FunLib/humaniser/threat";

export const SETTINGS = {
    /**
     * An unseen enemy's run since its sighting is credited for at most this many seconds (judgement): the leash's reach growth and
     * the danger read's unseen chaser both stop here, so a chaser that dipped into the fog counts and a hero long gone does not.
     */
    RunFor: 3,
};

/** How far an unseen enemy may have run since its sighting: its speed over the seconds unseen, capped at `RunFor`. */
export function Run(this: void, speed: number, tss: number): number {
    return speed * math.min(math.max(tss, 0), SETTINGS.RunFor);
}

/** One enemy hero as the team knows it. */
export interface Enemy {
    pid: number;
    /** Where it is now (in sight) or was last seen. */
    at: Vector;
    /** Seconds since the team last saw it: 0 in sight. */
    tss: number;
    alive: boolean;
    /** In sight now (`unit` set). */
    seen: boolean;
    /** Its movement speed now (in sight), else the last one this read saw (stored); undefined when never seen by this read. */
    speed?: number;
    /** Its attack range and hull radius now (in sight), else the last ones this read saw; undefined when never seen by this read. */
    range?: number;
    hull?: number;
    /** The hero's handle, in sight only. */
    unit?: Unit;
}

interface Frame {
    t: number;
    list: Enemy[];
}

let frames: Record<number, Frame | undefined> = {};
let speeds: Record<number, Record<number, number>> = {};
let bodies: Record<number, Record<number, [number, number]>> = {};
let scans = 0;

/** Drops the frames and the stored speeds (tests; a new game). */
export function ResetCache(): void {
    frames = {};
    speeds = {};
    bodies = {};
    scans = 0;
}

/** How many team frames were read since the last ResetCache. */
export function Scans(): number {
    return scans;
}

function valid(u: Unit | undefined | null): u is Unit {
    return u !== null && u !== undefined && !u.IsNull() && u.IsAlive() && !u.IsIllusion() && u.CanBeSeen();
}

function frameOf(team: number, now: number): Frame {
    const known = frames[team];
    if (known !== undefined && known.t === now) return known;
    scans++;
    const store = speeds[team] ?? {};
    speeds[team] = store;
    const body = bodies[team] ?? {};
    bodies[team] = body;
    const inSight: Record<number, Unit> = {};
    for (const u of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!valid(u) || u.GetTeam() === team) continue;
        inSight[u.GetPlayerID()] = u;
    }
    const list: Enemy[] = [];
    for (const p of Threat.EnemyPlayers(team)) {
        const u = p.alive ? inSight[p.pid] : undefined;
        const loc = u !== undefined ? u.GetLocation() : undefined;
        if (u !== undefined && loc !== null && loc !== undefined) {
            const sp = u.GetCurrentMovementSpeed();
            if (sp !== undefined && sp > 0) store[p.pid] = sp;
            const rg = u.GetAttackRange();
            const hl = u.GetBoundingRadius();
            if (rg !== undefined && hl !== undefined) body[p.pid] = [rg, hl];
            list.push({ pid: p.pid, at: loc, tss: 0, alive: true, seen: true, speed: sp, range: rg, hull: hl, unit: u });
            continue;
        }
        const s = Threat.SightingOf(team, p.pid);
        if (s === undefined) continue;
        list.push({ pid: p.pid, at: s.location, tss: s.time_since_seen, alive: p.alive, seen: false, speed: store[p.pid], range: body[p.pid]?.[0], hull: body[p.pid]?.[1] });
    }
    const f: Frame = { t: now, list };
    frames[team] = f;
    return f;
}

/**
 * Every enemy hero `team` can place, in player id order: in sight now, or with a sighting (alive or dead). A hero
 * never seen is left out. A fresh copy for each asker; the vectors and handles are shared.
 */
export function Enemies(team: number): Enemy[] {
    return frameOf(team, DotaTime()).list.map((e) => ({ ...e }));
}

/** The alive enemy heroes out of sight whose last-seen place is within `radius` of `at`, nearest first. */
export function UnseenNear(team: number, at: Vector, radius: number): (Enemy & { dist: number })[] {
    const out: (Enemy & { dist: number })[] = [];
    for (const e of frameOf(team, DotaTime()).list) {
        if (e.seen || !e.alive) continue;
        const d = math.sqrt((e.at.x - at.x) ** 2 + (e.at.y - at.y) ** 2);
        if (d <= radius) out.push({ ...e, dist: d });
    }
    out.sort((a, b) => a.dist - b.dist);
    return out;
}

/** The alive enemy heroes in sight within `radius` of `at`: pid and place only, no copy of the entry. */
export function SeenPlaces(team: number, at: Vector, radius: number): { pid: number; x: number; y: number }[] {
    const out: { pid: number; x: number; y: number }[] = [];
    for (const e of frameOf(team, DotaTime()).list) {
        if (!e.seen) continue;
        const dx = e.at.x - at.x;
        const dy = e.at.y - at.y;
        if (dx * dx + dy * dy <= radius * radius) out.push({ pid: e.pid, x: e.at.x, y: e.at.y });
    }
    return out;
}

/** The nearest alive enemy hero in sight within `radius` of `at` and its distance, or undefined. */
export function NearestSeen(team: number, at: Vector, radius: number): { pid: number; dist: number } | undefined {
    let best: { pid: number; dist: number } | undefined;
    for (const e of frameOf(team, DotaTime()).list) {
        if (!e.seen) continue;
        const d = math.sqrt((e.at.x - at.x) ** 2 + (e.at.y - at.y) ** 2);
        if (d <= radius && (best === undefined || d < best.dist)) best = { pid: e.pid, dist: d };
    }
    return best;
}

/** The radius the snapshot's `vd` and `fog` look within (judgement: a chase's length, near OHA retreat's 3,200 last-seen radius). */
export const SNAP_RADIUS = 3000;

/** The snapshot's two fields for `bot` (events.ts `vd`, `fog`): the nearest enemy hero in sight, and those out of sight nearby. */
export function SnapOf(bot: Unit): { vd?: number; fog?: string } {
    const team = bot.GetTeam();
    const at = bot.GetLocation();
    const near = NearestSeen(team, at, SNAP_RADIUS);
    const parts: string[] = [];
    for (const e of UnseenNear(team, at, SNAP_RADIUS)) parts.push(`${e.pid}:${math.floor(e.dist)}:${math.floor(e.tss * 10 + 0.5) / 10}`);
    return { vd: near !== undefined ? math.floor(near.dist) : undefined, fog: parts.length > 0 ? parts.join(";") : undefined };
}
