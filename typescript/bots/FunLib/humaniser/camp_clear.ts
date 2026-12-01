/**
 * Whether a core could clear a neutral camp by right-clicks and keep ArriveHP: the clear model of the deleted core camp trip
 * (core_camp.ts, bot repo tag pre-lane-body-cut), kept for its one live reader, the stack job's pos5 double gate
 * (StackJob DoubleNeedsCarry). The trip's learned pace and HP rate are gone with it: no trip runs, so they stayed at their
 * start (1) and the price is the model's own.
 */
import { DamageType, Unit, UnitType, Vector } from "bots/ts_libs/dota";
import * as Camps from "bots/FunLib/humaniser/camps";

export const SETTINGS = {
    /** Neutrals this far from the box centre are the camp's. */
    CampRadius: 700,
    /** The clear's HP cost as a fraction of max HP at HPRefLevel, times HPLevelStep per level above it (within HPLevelScale),
     *  plus StackedClearMul per stack: the price of a camp never seen. Fitted on the trip's banked clears (core_camp.ts). */
    ClearHP: { small: 0.12, medium: 0.2, large: 0.35, ancient: 0.6 } as Record<string, number>,
    HPRefLevel: 6,
    HPLevelStep: 0.8,
    HPLevelScale: [0.6, 3.2] as [number, number],
    StackedClearMul: 0.8,
    /** Seconds a camp never seen takes to clear by type, before the stacks' multiplier (`judgement`: the pro clear's median 6.5 to 12.4 s by the stack's summed HP, pro-replays s12). */
    ClearSecs: { small: 7, medium: 10, large: 14, ancient: 20 } as Record<string, number>,
    ArriveHP: 0.4,
    /** Seconds between kills (retarget and walk), and the seconds per attack assumed when the API gives none (`judgement`). */
    SwitchSec: 0.6,
    DefaultSPA: 1.7,
};

type Attacker = Unit & { GetSecondsPerAttack?(): number };

/** One neutral: HP, the share of a physical hit it takes after armour, its attack damage and seconds per attack. */
interface Neutral {
    hp: number;
    take: number;
    dmg: number;
    spa: number;
    /** At full HP when read. */
    full: boolean;
}

/** Each camp's neutrals as last seen untouched, by team then camp. */
const lastSeen: Record<number, Record<number, Neutral[]>> = {};

export function ResetCache(): void {
    for (const [k] of pairs(lastSeen)) delete lastSeen[k as number];
}

function clamp(v: number, r: number[]): number {
    return math.max(r[0], math.min(r[1], v));
}

function dist(a: Vector, b: Vector): number {
    return math.sqrt((a.x - b.x) ** 2 + (a.y - b.y) ** 2);
}

function spaOf(u: Unit): number {
    const spa = (u as Attacker).GetSecondsPerAttack?.();
    return spa !== undefined && spa > 0 ? spa : SETTINGS.DefaultSPA;
}

function priorClearHP(type: Camps.CampType, level: number, stacks: number): number {
    const s = SETTINGS;
    const scale = clamp(s.HPLevelStep ** (level - s.HPRefLevel), s.HPLevelScale);
    return (s.ClearHP[type] ?? s.ClearHP.medium) * scale * (1 + s.StackedClearMul * stacks);
}

/** What a clear costs: seconds from the first hit to the last kill, and the share of max HP lost. */
export interface Plan {
    secs: number;
    hp: number;
}

/**
 * What `bot` spends clearing `camp`. The neutrals die one at a time in the order that loses the least HP
 * (most damage a second per second of kill time first); each hits until it dies; SwitchSec between kills; the core's regen
 * offsets the loss. Spells and cleave are not in it.
 */
function clearOf(bot: Unit, camp: Neutral[]): Plan {
    const hit = bot.GetAttackDamage() / spaOf(bot);
    const foes: { kill: number; dps: number }[] = [];
    for (const n of camp) {
        foes.push({
            kill: n.hp / math.max(hit * n.take, 1) + SETTINGS.SwitchSec,
            dps: bot.GetActualIncomingDamage(n.dmg, DamageType.Physical) / math.max(n.spa, 0.1),
        });
    }
    foes.sort((a, b) => b.dps / b.kill - a.dps / a.kill);
    let t = 0;
    let taken = 0;
    for (const f of foes) {
        t += f.kill;
        taken += f.dps * t;
    }
    return { secs: t, hp: math.max(0, taken - bot.GetHealthRegen() * t) / math.max(bot.GetMaxHealth(), 1) };
}

/** The camp's live neutrals (the API returns none in fog), and whether every one is at full HP. Reads only. */
function scanNeutrals(center: Vector): { live: Neutral[]; untouched: boolean; units: Unit[] } {
    const live: Neutral[] = [];
    const units: Unit[] = [];
    let untouched = true;
    for (const u of GetUnitList(UnitType.NeutralCreeps) ?? []) {
        if (u === null || u === undefined || !u.IsAlive()) continue;
        const at = u.GetLocation();
        if (at === null || at === undefined || dist(at, center) > SETTINGS.CampRadius) continue;
        const full = u.GetHealth() >= u.GetMaxHealth();
        units.push(u);
        live.push({ hp: u.GetHealth(), take: u.GetActualIncomingDamage(100, DamageType.Physical) / 100, dmg: u.GetAttackDamage(), spa: spaOf(u), full });
        if (!full) untouched = false;
    }
    return { live, untouched, units };
}

/**
 * The camp's live neutrals. Kept as its make-up only when untouched (every one at full HP), and never replaced by fewer: a read of a
 * half-cleared or half-seen camp would price it at what is left.
 */
function liveNeutrals(team: number, idx: number, center: Vector): Neutral[] {
    const { live, untouched } = scanNeutrals(center);
    const old = lastSeen[team]?.[idx];
    if (live.length > 0 && untouched && (old === undefined || live.length >= old.length)) {
        lastSeen[team] = lastSeen[team] ?? {};
        lastSeen[team][idx] = live;
    }
    return live;
}

/** The type's table: seconds and the share of max HP for a camp of `spawner`'s type holding `stacks` stacks, whatever is in sight. */
function tablePlan(bot: Unit, spawner: Camps.Spawner, stacks: number): Plan {
    return { secs: (SETTINGS.ClearSecs[spawner.type] ?? SETTINGS.ClearSecs.medium) * (1 + SETTINGS.StackedClearMul * stacks), hp: priorClearHP(spawner.type, bot.GetLevel(), stacks) };
}

/** The clear's plan: from the live neutrals, else the last untouched sighting scaled by `stacks`, else the type's table. */
export function Plan(bot: Unit, spawner: Camps.Spawner, stacks: number): Plan {
    const live = liveNeutrals(bot.GetTeam(), spawner.idx, Camps.BoxCenter(spawner));
    const seen = lastSeen[bot.GetTeam()]?.[spawner.idx];
    // Fewer neutrals than its untouched make-up, all at full HP, is a half-seen camp, not a smaller one.
    const partial = seen !== undefined && live.length < seen.length && live.every((n) => n.full);
    if (live.length > 0 && !partial) return clearOf(bot, live);
    const mul = 1 + SETTINGS.StackedClearMul * stacks;
    if (seen !== undefined) {
        const p = clearOf(bot, seen);
        return { secs: p.secs * mul, hp: p.hp * mul };
    }
    return tablePlan(bot, spawner, stacks);
}

/** `list` priced as a camp of `n`: its neutrals repeated in order up to `n`, so the model's own count scaling applies. */
function sized(list: Neutral[], n: number): Neutral[] {
    const out = [...list];
    for (let i = 0; out.length < n && list.length > 0; i++) out.push(list[i % list.length]);
    return out;
}

/** `PlanRead`'s answer and how it came: `live` the neutrals in sight, as many as the record holds or more; `live+` a part of the camp in sight, repeated up to the record's count; `seen` the stored sighting, repeated the same way; `table` the type's table (nothing in sight or stored). `count` the neutrals priced. */
export interface PlanFrom extends Plan {
    path: "live" | "live+" | "seen" | "table";
    count: number;
}

/**
 * The plan for a camp holding `n` neutrals on the record, writing nothing (the shadow's read: `Plan` stores the sighting `CanClear` later
 * reads in fog). Fewer neutrals in sight than the record's, all at full HP, are a part of the camp, not a smaller one: they are priced as
 * `n` of that make-up, which `Plan` cannot do without a stored sighting. A stored sighting is sized the same way; the table path takes
 * `stacks` as `Plan` does.
 */
export function PlanRead(bot: Unit, spawner: Camps.Spawner, n: number, stacks: number): PlanFrom {
    const { live } = scanNeutrals(Camps.BoxCenter(spawner));
    const seen = lastSeen[bot.GetTeam()]?.[spawner.idx];
    const partial = seen !== undefined && live.length < seen.length && live.every((u) => u.full);
    if (live.length > 0 && !partial) {
        if (live.length < n && live.every((u) => u.full)) return { ...clearOf(bot, sized(live, n)), path: "live+", count: n };
        return { ...clearOf(bot, live), path: "live", count: live.length };
    }
    if (seen !== undefined) return { ...clearOf(bot, sized(seen, n)), path: "seen", count: math.max(n, seen.length) };
    return { ...tablePlan(bot, spawner, stacks), path: "table", count: n };
}

/** Whether `core` could clear camp `idx` holding `stacks` stacks and keep ArriveHP of its max HP from full. */
export function CanClear(core: Unit, idx: number, stacks: number): boolean {
    const spawner = Camps.SpawnerByIdx(idx);
    if (spawner === undefined) return false;
    return 1 - Plan(core, spawner, stacks).hp >= SETTINGS.ArriveHP;
}

/** The model's two paths for one camp, side by side: the live path over every neutral in sight (none: undefined) and the table path at `stacks`. Writes nothing (the camp-clear rig's model line). */
export interface PlanPaths {
    live?: Plan;
    /** Neutrals in sight at the camp. */
    seen: number;
    table: Plan;
}

export function PlanPaths(bot: Unit, spawner: Camps.Spawner, stacks: number): PlanPaths {
    const { live } = scanNeutrals(Camps.BoxCenter(spawner));
    return { live: live.length > 0 ? clearOf(bot, live) : undefined, seen: live.length, table: tablePlan(bot, spawner, stacks) };
}

/** The camp's live neutrals in sight, as the model counts them (`scanNeutrals`); reads only. */
export function UnitsAt(spawner: Camps.Spawner): Unit[] {
    return scanNeutrals(Camps.BoxCenter(spawner)).units;
}

/** How many neutrals of the camp are in sight (the rig's ready check). */
export function SeenAt(spawner: Camps.Spawner): number {
    return scanNeutrals(Camps.BoxCenter(spawner)).units.length;
}
