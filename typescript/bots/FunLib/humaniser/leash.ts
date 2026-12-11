/**
 * The leash read (design 2026-12-11-leash-read.md s4, ARCHITECTURE rule 18): where to stand to act on a target, kept inside our own reach
 * on it and as far from every enemy's reach on us as the ground allows. Pure geometry over plain numbers: no HP, gold or damage enters
 * it, it orders nothing and it refuses nothing (when every candidate is inside someone's reach it returns the least-negative one).
 *
 * The spot is the nearest good-enough one: the shortest walk among the candidates that no enemy's reach covers, else the least covered.
 * Clearance `cl` is the least over the enemies of the distance to them less their reach: negative means inside someone's reach. A
 * seen enemy has `tss` 0; an unseen one is where it was last seen and its reach grows by its speed times `min(tss, UnseenCap)`, so a
 * fog-memory read later fills the same list.
 */

export const SETTINGS = {
    /** The spot keeps this far inside our reach on the target, so a target that starts to run can still be hit (judgement). */
    Depth: 75,
    /** Candidate rings around the target, `Ring` apart, `Angles` around each (PickSpot's, which reads these). */
    Ring: 100,
    Angles: 16,
    Rings: 3,
    /** An unseen enemy's reach grows for at most this many seconds unseen (judgement). */
    UnseenCap: 3,
    /** Clearances within this of each other are a tie, broken by the shorter walk (world units); walks within `TieWalk` seconds tie too. */
    Tie: 1,
    TieWalk: 0.005,
    /** The slowest speed a walk is divided by. */
    MinSpeed: 100,
    /** An enemy counts as coming at us only once it has done so this many seconds without a break (judgement: a step-in is not an approach). */
    CloseFor: 0.4,
};

export interface Vec {
    x: number;
    y: number;
}

export interface Foe extends Vec {
    pid: number;
    /** Seconds unseen; 0 for a seen enemy. */
    tss: number;
    speed: number;
    /** `EnemyReach.Of(...).total` on us, before the unseen growth. */
    reach: number;
    /** The binding source of `reach`: `attack` or a spell's name. */
    src: string;
    /** The longest counted spell's reach on us (our hull included) and the enemy's step; absent or 0 with no spell counted. */
    spell?: number;
    step?: number;
}

export interface In {
    hero: Vec;
    target: Vec;
    /** Our reach on the target (attack range and both hulls). */
    ourReach: number;
    /** Our movement speed and attack point (s). */
    speed: number;
    ap: number;
    /** Whether the target is an enemy hero (a band is read only then). */
    heroTarget: boolean;
    enemies: Foe[];
    /** The candidate checks (their creeps' draw, towers, walkable ground); absent passes every place. */
    ok?: (this: void, p: Vec) => boolean;
    /** Our own tower, nearer which a tie is broken. */
    home?: Vec;
    /** A creep's seconds until it is due: a candidate the hero cannot walk to by then is dropped (none left: the hero's own place). */
    due?: number;
}

export interface Out {
    spot: Vec;
    /** Clearance at the spot; math.huge with no enemy. */
    cl: number;
    bind?: number;
    bsrc?: string;
    /** The binding enemy's reach, unseen growth included. */
    brch?: number;
    /** Band width for a hero target (our reach less the binding enemy's, its step included) and the binding enemy's close while we swing (`MinBand`: its speed times our attack point; the step is already in `bw`). */
    bw?: number;
    mb?: number;
    /** The band against counted spells alone: our reach less the longest spell reach and step among the enemies; absent for an attack-only enemy set or a non-hero target. */
    bws?: number;
    walk: number;
}

function dist(a: Vec, b: Vec): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

/** An enemy's reach as the read counts it: the unseen grow by their speed over the seconds unseen, capped. */
export function ReachOf(this: void, e: Foe): number {
    return e.reach + (e.tss > 0 ? e.speed * math.min(e.tss, SETTINGS.UnseenCap) : 0);
}

/** The longest counted spell reach plus step among the enemies; undefined when none has a spell counted. */
export function SpellReachOf(this: void, enemies: Foe[]): number | undefined {
    let best: number | undefined;
    for (const e of enemies) {
        if ((e.spell ?? 0) <= 0) continue;
        const r = (e.spell ?? 0) + (e.step ?? 0);
        if (best === undefined || r > best) best = r;
    }
    return best;
}

/** Whether `p` is inside some enemy's counted spell reach (step included). */
export function InSpell(this: void, p: Vec, enemies: Foe[]): boolean {
    for (const e of enemies) if ((e.spell ?? 0) > 0 && dist(p, e) < (e.spell ?? 0) + (e.step ?? 0)) return true;
    return false;
}

export interface Clearance {
    cl: number;
    bind?: Foe;
}

/** Clearance at `p`: the least over the enemies of the distance to them less their reach. */
export function ClearanceAt(this: void, p: Vec, enemies: Foe[]): Clearance {
    let cl = math.huge;
    let bind: Foe | undefined;
    for (const e of enemies) {
        const c = dist(p, e) - ReachOf(e);
        if (c < cl) {
            cl = c;
            bind = e;
        }
    }
    return { cl, bind };
}

export interface Break {
    /** A step-back would fire (`BreakAt`). */
    sbk: boolean;
    cl: number;
    bind?: Foe;
    /** Units a second the binding enemy itself moves towards `p` (positive: coming at us; our own movement is excluded); undefined with no reading. */
    ecl?: number;
    /** Seconds the binding enemy has been coming at us without a break; 0 when it is not. */
    cdur: number;
    /** The binding enemy is inside its own reach on `p` without its step. */
    ein: boolean;
    /** The binding enemy is coming for one of our creeps (the lure read); read only where `cl` is under 0. */
    lure: boolean;
}

export interface Closing {
    ecl: number;
    cdur: number;
}

/**
 * The step-back condition at `p`: the one definition the shadow's `sbk` and the harass exit and its re-entry guard (Ours.HarassExit) share.
 * Under someone's reach (`cl` under 0), and the binding enemy either inside its reach without the step (`ein`), or coming at us (`ecl` over 0)
 * for at least `CloseFor` seconds without a break and not coming for one of our creeps (`lure`). `closing` and `lure` answer per enemy pid.
 */
export function BreakAt(this: void, p: Vec, enemies: Foe[], closing: (this: void, pid: number) => Closing | undefined, lure: (this: void, pid: number) => boolean): Break {
    const c = ClearanceAt(p, enemies);
    const bind = c.bind;
    const cs = bind !== undefined ? closing(bind.pid) : undefined;
    const ein = bind !== undefined && dist(p, bind) < ReachOf(bind) - (bind.step ?? 0);
    const lured = bind !== undefined && c.cl < 0 ? lure(bind.pid) : false;
    const coming = cs !== undefined && cs.ecl > 0 && cs.cdur >= SETTINGS.CloseFor;
    return { sbk: c.cl < 0 && (ein || (coming && !lured)), cl: c.cl, bind, ecl: cs?.ecl, cdur: cs?.cdur ?? 0, ein, lure: lured };
}

/** The leash spot for `i`: the nearest candidate with clearance of at least 0, then the one nearer our tower; with none clear, the highest clearance. */
export function Spot(this: void, i: In): Out {
    const speed = math.max(i.speed, SETTINGS.MinSpeed);
    let best: Vec | undefined;
    let bestCl = -math.huge;
    let bestWalk = math.huge;
    let bestHome = math.huge;
    for (let k = 0; k < SETTINGS.Rings; k++) {
        const r = math.max(0, i.ourReach - SETTINGS.Depth - k * SETTINGS.Ring);
        for (let a = 0; a < SETTINGS.Angles; a++) {
            const p = { x: i.target.x + math.cos((2 * math.pi * a) / SETTINGS.Angles) * r, y: i.target.y + math.sin((2 * math.pi * a) / SETTINGS.Angles) * r };
            const walk = dist(i.hero, p) / speed;
            if (i.due !== undefined && walk > i.due) continue;
            const cl = ClearanceAt(p, i.enemies).cl;
            const home = i.home !== undefined ? dist(p, i.home) : 0;
            if (best !== undefined) {
                // A clear spot beats any covered one; among clear spots the nearest wins, among covered ones the highest clearance.
                const clear = cl >= 0;
                const bestClear = bestCl >= 0;
                if (clear !== bestClear) {
                    if (!clear) continue;
                } else if (clear) {
                    if (walk > bestWalk + SETTINGS.TieWalk) continue;
                    if (walk >= bestWalk - SETTINGS.TieWalk && home >= bestHome) continue;
                } else {
                    if (cl < bestCl - SETTINGS.Tie) continue;
                    if (cl <= bestCl + SETTINGS.Tie) {
                        if (walk > bestWalk) continue;
                        if (walk === bestWalk && home >= bestHome) continue;
                    }
                }
            }
            // The place checks last: the walkable-ground test is an engine call.
            if (i.ok !== undefined && !i.ok(p)) continue;
            best = p;
            bestCl = cl;
            bestWalk = walk;
            bestHome = home;
        }
    }
    const spot = best ?? { x: i.hero.x, y: i.hero.y };
    const c = ClearanceAt(spot, i.enemies);
    const out: Out = { spot, cl: c.cl, walk: dist(i.hero, spot) / speed };
    if (c.bind !== undefined) {
        out.bind = c.bind.pid;
        out.bsrc = c.bind.src;
        out.brch = ReachOf(c.bind);
        out.mb = c.bind.speed * i.ap;
        if (i.heroTarget) out.bw = i.ourReach - ReachOf(c.bind);
    }
    const sp = SpellReachOf(i.enemies);
    if (i.heroTarget && sp !== undefined) out.bws = i.ourReach - sp;
    return out;
}

let frameAt = -1;
const frame: Record<string, Out | undefined> = {};

/** One answer per hero, target, use and due time per frame (`DotaTime()`); `make` builds the input only on the first ask. */
export function Ask(this: void, pid: number, tgt: string, use: string, due: number | undefined, make: () => In): Out {
    const now = DotaTime();
    if (now !== frameAt) {
        frameAt = now;
        for (const [k] of pairs(frame)) frame[k as string] = undefined;
    }
    const key = `${pid}|${tgt}|${use}|${due ?? "-"}`;
    let o = frame[key];
    if (o === undefined) {
        o = Spot(make());
        frame[key] = o;
    }
    return o;
}

export function ResetCache(): void {
    frameAt = -1;
    for (const [k] of pairs(frame)) frame[k as string] = undefined;
}
