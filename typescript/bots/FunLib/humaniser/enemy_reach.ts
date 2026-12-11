/**
 * One home for how far an enemy hero reaches us (ARCHITECTURE rule 1; design 2026-12-11-leash-read.md s3). `Attack` is attack range
 * plus both hulls, the engine's `attackReach` (engine/src/lasthit.ts) as a pure sum so it needs no loaded bundle, and `Reach` is the same
 * sum for a caller that has read the numbers already. `Of` adds, only when asked, the longest spell castable now and the enemy's step in
 * our reaction time. The attack reach is what harass, the creep read and the threat read have always used; spells are read by the
 * leash shadow (under `SpellCap`, with the step) and the danger read (any reach, its no-damage disables counted, no step: it times
 * the enemy's walk itself).
 */
import { Unit } from "bots/ts_libs/dota";
import * as SpellReady from "bots/FunLib/humaniser/spell_ready";

export const SETTINGS = {
    /** The enemy's step in our reaction time (s; judgement). */
    React: 0.3,
    /** A spell reaching beyond this is left out and named in `scap`, unless the caller passes its own `spellCap` (judgement: a global skillshot does not define where to stand). */
    SpellCap: 1000,
};

type Hulled = Unit & { GetBoundingRadius?(): number };

/** Attack range and both hull radii: where an attacker begins an attack without moving. */
export function Reach(this: void, range: number, hull: number, onHull: number): number {
    return range + hull + onHull;
}

/** `e`'s attack reach on `on` (`range` when the caller has already read `e`'s attack range). */
export function Attack(this: void, e: Unit, on: Unit, range?: number): number {
    return Reach(range ?? e.GetAttackRange(), (e as Hulled).GetBoundingRadius?.() ?? 0, (on as Hulled).GetBoundingRadius?.() ?? 0);
}

export interface Opts {
    /** Count the spells `e` can cast now. */
    spells?: boolean;
    /** Add `e`'s speed times `React`. */
    step?: boolean;
    /** With `spells`: a spell reaching past this is left out (default `SpellCap`; `math.huge` for none). */
    spellCap?: number;
    /** With `spells`: a ready hard disable with no damage counts toward `spell` like a damage spell (it is still named in `sdis`). */
    disables?: boolean;
}

export interface Answer {
    attack: number;
    /** The longest counted spell's (or, when asked, disable's) reach on `on` (its hull added); 0 for none or when not asked. */
    spell: number;
    spellName?: string;
    step: number;
    total: number;
    /** The binding source: `attack`, or the spell's name when it reaches farther. */
    src: string;
    /** Names of the ready spells left out for reaching past the cap (`spellCap`, else `SpellCap`), and of the ready disables with no damage, `,`-joined. */
    scap?: string;
    sdis?: string;
}

interface Scan {
    t: number;
    spells: SpellReady.ReadySpell[];
    disables: SpellReady.ReadySpell[];
}
const scans: Record<number, Scan | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(scans)) scans[k as number] = undefined;
}

/** One scan of `e`'s abilities per enemy and frame, whoever asks (the team's heroes share it). */
function scanOf(e: Unit): Scan {
    const pid = e.GetPlayerID();
    const now = DotaTime();
    const known = scans[pid];
    if (known !== undefined && known.t === now) return known;
    const r = SpellReady.ReadyScan(e);
    const s = { t: now, spells: r.spells, disables: r.disables };
    scans[pid] = s;
    return s;
}

/** `e`'s damage spells and no-damage hard disables castable now, with their areas: the frame's shared scan. */
export function Ready(this: void, e: Unit): { spells: SpellReady.ReadySpell[]; disables: SpellReady.ReadySpell[] } {
    return scanOf(e);
}

/** The distance from the caster a spell affects: cast range plus the area's radius, or the radius of a no-target spell. */
export function SpellReach(this: void, s: SpellReady.ReadySpell): number {
    const cast = s.cast ?? 0;
    const radius = s.radius ?? 0;
    return cast > 0 ? cast + radius : math.max(s.range, radius);
}

export function Of(this: void, e: Unit, on: Unit, opts?: Opts): Answer {
    const attack = Attack(e, on);
    let spell = 0;
    let spellName: string | undefined;
    let scap: string[] | undefined;
    let sdis: string | undefined;
    if (opts?.spells === true) {
        const s = scanOf(e);
        const hull = (on as Hulled).GetBoundingRadius?.() ?? 0;
        const cap = opts.spellCap ?? SETTINGS.SpellCap;
        const counted = opts.disables === true ? [...s.spells, ...s.disables] : s.spells;
        for (const sp of counted) {
            const r = SpellReach(sp);
            if (r > cap) {
                scap ??= [];
                scap.push(sp.name);
            } else if (r + hull > spell) {
                spell = r + hull;
                spellName = sp.name;
            }
        }
        if (s.disables.length > 0) sdis = s.disables.map((d) => d.name).join(",");
    }
    const step = opts?.step === true ? math.max(0, e.GetCurrentMovementSpeed()) * SETTINGS.React : 0;
    const beats = spell > attack;
    return {
        attack,
        spell,
        spellName,
        step,
        total: math.max(attack, spell) + step,
        src: beats ? spellName! : "attack",
        scap: scap !== undefined ? scap.join(",") : undefined,
        sdis,
    };
}
