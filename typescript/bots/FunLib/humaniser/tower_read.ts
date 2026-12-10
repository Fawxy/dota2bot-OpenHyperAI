/**
 * The enemy lanes' towers as a row is passed them (`Reads.tower`, hum/reads.ts; ARCHITECTURE rules 3 and 18). For the asking team and each
 * enemy lane (top, mid, bot; base towers excluded): the lane's lowest standing enemy tower, whether it can be attacked, how many of our
 * lane creeps are inside its range, since when there have been any, and what it attacks. A scan is kept for its frame (keyed by
 * `DotaTime()`) and each asker gets its own copy; `since` is stored knowledge (named as such below) and decides nothing.
 */
import { Tower, Unit, UnitType, Vector } from "bots/ts_libs/dota";
import { IsLaneCreepName } from "bots/FunLib/humaniser/lane_read";

/** judgement: lane creeps count this far past the tower's attack range from it (hulls: a creep's edge is in range before its centre). */
export const HullSlack = 150;

/** judgement: a `since` memo not refreshed for this long (no hero of the team asked) is not trusted: the next sighting of creeps starts a new run. */
const Stale = 2;

/** The lane's towers, tier 1 to 3 (base towers are not a lane's). */
const LANES: number[][] = [
    [Tower.Top1, Tower.Top2, Tower.Top3],
    [Tower.Mid1, Tower.Mid2, Tower.Mid3],
    [Tower.Bot1, Tower.Bot2, Tower.Bot3],
];

export interface TowerAt {
    id: number;
    /** 1 to 3. */
    tier: number;
    unit: Unit;
    at: Vector;
    range: number;
    /** Not invulnerable and not under a glyph. */
    open: boolean;
    /** Our living lane creeps within `range` + `HullSlack` of it. */
    creeps: number;
    /** The game time `creeps` last went from 0 to above 0 for this tower; undefined while there are none. */
    since: number | undefined;
    /** The unit it attacks now. */
    on: Unit | undefined;
}

interface Seen {
    /** Last time this tower was read, and whether it had creeps then. */
    at: number;
    had: boolean;
    since: number | undefined;
}

interface Frame {
    t: number;
    list: TowerAt[];
}

/** Stored: per team and tower id, the run of creeps at the tower (`since`). */
const seen: Record<string, Seen | undefined> = {};
const frames: Record<number, Frame | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(seen)) seen[k as string] = undefined;
    for (const [k] of pairs(frames)) frames[k as number] = undefined;
}

function dist2(a: { x: number; y: number }, b: { x: number; y: number }): number {
    return math.sqrt((a.x - b.x) ** 2 + (a.y - b.y) ** 2);
}

function live(u: Unit | null | undefined): u is Unit {
    return u !== undefined && u !== null && !u.IsNull() && u.IsAlive();
}

/** The lane's lowest standing enemy tower, its id and tier (1 to 3). */
function lowestStanding(enemy: number, lane: number[]): [Unit, number, number] | undefined {
    for (let i = 0; i < lane.length; i++) {
        const u = GetTower(enemy, lane[i]);
        if (live(u)) return [u, lane[i], i + 1];
    }
    return undefined;
}

function readOf(team: number, u: Unit, id: number, tier: number, mine: Unit[], now: number): TowerAt {
    const at = u.GetLocation();
    const range = u.GetAttackRange();
    let creeps = 0;
    for (const c of mine) {
        const l = c.GetLocation();
        if (l !== undefined && dist2(l, at) <= range + HullSlack) creeps++;
    }
    const key = `${team}:${id}`;
    let m = seen[key];
    if (m === undefined) {
        m = { at: now, had: false, since: undefined };
        seen[key] = m;
    }
    // A run of creeps begins at a read with some after a read with none; after a gap nobody read through, the first read with some begins one.
    const prior = now - m.at <= Stale ? m.had : false;
    if (creeps > 0 && !prior) m.since = now;
    if (creeps === 0) m.since = undefined;
    m.had = creeps > 0;
    m.at = now;
    const tgt = u.GetAttackTarget();
    return {
        id,
        tier,
        unit: u,
        at,
        range,
        open: !u.IsInvulnerable() && !u.HasModifier("modifier_fountain_glyph"),
        creeps,
        since: m.since,
        on: tgt !== undefined && tgt !== null && !tgt.IsNull() ? tgt : undefined,
    };
}

function scan(team: number, now: number): TowerAt[] {
    const enemy = team === 2 ? 3 : 2;
    const mine: Unit[] = [];
    for (const c of GetUnitList(UnitType.AlliedCreeps) ?? []) if (c.IsAlive() && IsLaneCreepName(c.GetUnitName())) mine.push(c);
    const out: TowerAt[] = [];
    for (const lane of LANES) {
        const low = lowestStanding(enemy, lane);
        if (low !== undefined) out.push(readOf(team, low[0], low[1], low[2], mine, now));
    }
    return out;
}

/** The lowest standing enemy tower of each enemy lane of `team` (our side's view), one copy for each asker. */
export function Of(team: number): TowerAt[] {
    const now = DotaTime();
    let f = frames[team];
    if (f === undefined || f.t !== now) {
        f = { t: now, list: scan(team, now) };
        frames[team] = f;
    }
    return f.list.map((t) => ({ ...t }));
}

/** One tower by id as it reads now (the verb's each-frame re-read); undefined when it has fallen. */
export function ById(team: number, id: number): TowerAt | undefined {
    for (const t of Of(team)) if (t.id === id) return t;
    return undefined;
}
