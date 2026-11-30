/**
 * CANDIDATE(spell-secure): whether a castable spell could take a lane creep, and at what price (slice oha-creep-spell-shadow;
 * no-creep-unpaid proposal s6, "a ranged ability as a second verb"). Pure answers on facts passed in, so the tests need no game:
 * creep_offer.ts reads the facts (SpellReady.CreepSpellsOf, the engine's forecast and turn time) and logs the best answer on
 * the creep offer's line; the creep row casts on `CastPick` of the same answers (Ours.CreepSpells).
 */
import type { CreepSpell } from "bots/FunLib/humaniser/spell_ready";
import * as SpellAim from "bots/FunLib/humaniser/spell_aim";

export interface Place {
    x: number;
    y: number;
}

export interface Foe extends Place {
    hull: number;
}

/** A unit with its velocity (units a second), to place it when a cast lands. */
export interface Moving extends Foe {
    vx: number;
    vy: number;
}

export const SETTINGS = {
    /**
     * judgement: the least closing speed of a homing flight, as a share of the projectile's, so a unit walking off as fast as
     * it reads a long flight rather than none (a lane creep walking straight off from Death Pulse reads 80, not 75).
     */
    ChaseFloor: 0.2,
    /** judgement: how far inside a spell's edge a stand chosen to hit two units keeps both (units), so a step by either does not lose it. */
    StandMargin: 25,
    /** judgement: the nearest a stand on a line through two units comes to the first of them (units). */
    StandOff: 150,
};

function dist(a: Place, b: Place): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

export interface Timing {
    /**
     * `TimingOf` (`u`): centre distance less the cast range, below 0 inside it. `Aimed` (`p`, `n`): the aim's walk, floored at 0 (for a
     * ring it may be away from the creep). With the answer's `stand`, the distance to it. Above 0 the hero must walk first.
     */
    gap: number;
    walk: number;
    /** Seconds from now until the damage lands: the walk, the turn (not for `n`), the cast point and the flight at `speed`. */
    land: number;
}

/**
 * When the spell's damage lands on a creep `d` away, the hero walking straight into range at `heroSpeed` and turning for `turn` s.
 * The flight is from where the hero casts (no farther than the cast range). The cast range is read centre to centre: whether
 * Valve adds hulls is not checked, so `gap` near 0 is uncertain by a hull (about 16 to 24).
 */
export function TimingOf(this: void, s: CreepSpell, d: number, heroSpeed: number, turn: number): Timing {
    const gap = d - s.range;
    const walk = math.max(0, gap) / math.max(100, heroSpeed);
    if (s.shape === "n") return { gap, walk, land: walk + s.cp };
    const flight = s.speed > 0 ? math.min(d, s.range) / s.speed : 0;
    return { gap, walk, land: walk + turn + s.cp + flight };
}

/** The spell kills the creep: it is alive when the damage lands (`hp` the forecast HP then) and the damage after resistance covers it. */
export function Kills(this: void, hp: number, taken: number): boolean {
    return hp > 0 && hp <= taken;
}

/**
 * Mana left after the cast over the reserve (user 27/11/2026: after the cast the hero can still cast its disable): the dearest of
 * the hero's other learned key spells, castable now or not. 0 or more meets the reserve.
 */
export function OverReserve(this: void, mana: number, s: CreepSpell, keys: Record<string, number>): number {
    let reserve = 0;
    for (const [name, cost] of pairs(keys)) if (name !== s.name && cost > reserve) reserve = cost;
    return mana - s.mana - reserve;
}

/**
 * Enemy heroes the cast aimed at the creep would also hit. A line (`half` over 0, not `n`): from the hero through the creep to the
 * farther of the cast range and the creep, within `half` plus the foe's hull of it. Otherwise an area (`radius` over 0) around the
 * creep, or around the hero for `n`. Else none. A bounce (Arc Lightning's jump radius) reads as an area around the creep.
 */
export function AlsoHit(this: void, s: CreepSpell, hero: Place, creep: Place, foes: Foe[]): number {
    let n = 0;
    if (s.half > 0 && s.shape !== "n") {
        const d = dist(hero, creep);
        if (d <= 0) return 0;
        const ux = (creep.x - hero.x) / d;
        const uy = (creep.y - hero.y) / d;
        const len = math.max(s.range, d);
        for (const f of foes) {
            const px = f.x - hero.x;
            const py = f.y - hero.y;
            const along = px * ux + py * uy;
            if (along < 0 || along > len) continue;
            if (math.abs(px * uy - py * ux) <= s.half + f.hull) n++;
        }
        return n;
    }
    if (s.radius <= 0) return 0;
    const centre = s.shape === "n" ? hero : creep;
    for (const f of foes) if (dist(f, centre) <= s.radius + f.hull) n++;
    return n;
}

/**
 * Where a point or no-target spell lands (slice oha-spell-aim): SPELL_SHAPE's kind, else for a spell with no row the read before it
 * (a line when it has a width, else an area at the point; a no-target spell around the hero).
 */
export function GeomOf(this: void, s: CreepSpell): SpellAim.Geom {
    const k = s.geom ?? (s.shape === "n" ? "s" : s.half > 0 ? "l" : "a");
    return { k, range: s.range, radius: k === "s" && s.radius <= 0 ? s.range : s.radius, half: s.half, length: k === "l" ? math.max(s.length, s.range) : 0, offset: s.offset };
}

function movedBy(u: Moving, t: number): Moving {
    return { x: u.x + u.vx * t, y: u.y + u.vy * t, hull: u.hull, vx: u.vx, vy: u.vy };
}

/**
 * A `p` or `n` spell's landing on an aim: the walk, the turn (not for a spell around the hero), the cast point, the flight from
 * where it casts, the delay. `flight` is returned apart: an `s` spell with a speed (Death Pulse) picks its units at the cast and
 * homes on them, so they are placed `flight` before the landing, and its flight is a chase: the creep's speed away from where it
 * casts slows the closing (a lane creep's 325 is 0.81 of Death Pulse's 400).
 */
function aimedTiming(s: CreepSpell, g: SpellAim.Geom, aim: SpellAim.Aim, creep: Moving, heroSpeed: number, turn: number): { timing: Timing; flight: number } {
    const walk = aim.gap / math.max(100, heroSpeed);
    let flight = 0;
    if (s.speed > 0 && g.k === "s") {
        const d = dist(aim.from, creep);
        const away = d > 0 ? ((creep.x - aim.from.x) * creep.vx + (creep.y - aim.from.y) * creep.vy) / d : 0;
        flight = d / math.max(s.speed * SETTINGS.ChaseFloor, s.speed - away);
    } else if (s.speed > 0) flight = dist(aim.from, g.k === "l" ? creep : aim.at) / s.speed;
    return { timing: { gap: aim.gap, walk, land: walk + (g.k === "s" ? 0 : turn) + s.cp + flight + s.delay }, flight };
}

/** Seconds from now until the spell's units are placed: at the landing, or at the cast for a homing `s` spell. */
function placedAt(g: SpellAim.Geom, t: { timing: Timing; flight: number }): number {
    return g.k === "s" ? t.timing.land - t.flight : t.timing.land;
}

/**
 * A `p` or `n` spell aimed at the creep (spell_aim.ts): aimed at the creep and the foes where they are, then again where their
 * velocities put them when that cast lands, and timed on the second aim. `others` (their other creeps) are counted where they are.
 * `turn` is the turn to face the creep: a line or ring aimed off it to catch a hero turns at most its arc further (a hundredth
 * of a second or two). `centre`: the foes the same cast hits aimed straight at the creep, for the line to show what the aim added.
 */
export function Aimed(this: void, s: CreepSpell, hero: Place, heroSpeed: number, turn: number, creep: Moving, foes: Moving[], others: Foe[]): { aim: SpellAim.Aim; timing: Timing; centre: number } {
    const g = GeomOf(s);
    const first = SpellAim.AimAt(g, hero, creep, foes, others);
    const t = placedAt(g, aimedTiming(s, g, first, creep, heroSpeed, turn));
    const c2 = movedBy(creep, t);
    const f2: Moving[] = [];
    for (const f of foes) f2.push(movedBy(f, t));
    const aim = SpellAim.AimAt(g, hero, c2, f2, others);
    // Aimed with nobody wanted, the cast goes straight at the creep; the foes passed as `others` are then those it hits anyway.
    const centre = SpellAim.AimAt(g, hero, c2, [], f2).others;
    return { aim, timing: aimedTiming(s, g, aim, c2, heroSpeed, turn).timing, centre };
}

function toward(p: Place, to: Place, by: number): Place {
    const d = dist(p, to);
    if (d <= 0 || by === 0) return { x: p.x, y: p.y };
    return { x: p.x + ((to.x - p.x) * by) / d, y: p.y + ((to.y - p.y) * by) / d };
}

/** A point within `r` of `creep` and `r` plus the foe's hull of `foe`, each less StandMargin; undefined when they stand too far apart. */
function lensMid(creep: Place, foe: Foe, r: number): Place | undefined {
    const rc = r - SETTINGS.StandMargin;
    const rf = r + foe.hull - SETTINGS.StandMargin;
    const d = dist(creep, foe);
    if (rc <= 0 || d > rc + rf) return undefined;
    return toward(creep, foe, (math.max(0, d - rf) + math.min(rc, d)) / 2);
}

function inLens(p: Place, creep: Place, foe: Foe, r: number): boolean {
    return dist(p, creep) <= r - SETTINGS.StandMargin && dist(p, foe) <= r + foe.hull - SETTINGS.StandMargin;
}

/** The point of the stretch from `mid` (inside) to `hero` nearest the hero that is still `inside`. */
function nearestIn(hero: Place, mid: Place, inside: (p: Place) => boolean): Place {
    if (inside(hero)) return { x: hero.x, y: hero.y };
    let lo = 0;
    let hi = 1;
    for (let i = 0; i < 8; i++) {
        const m = (lo + hi) / 2;
        if (inside({ x: mid.x + (hero.x - mid.x) * m, y: mid.y + (hero.y - mid.y) * m })) lo = m;
        else hi = m;
    }
    return { x: mid.x + (hero.x - mid.x) * lo, y: mid.y + (hero.y - mid.y) * lo };
}

/**
 * The point nearest `hero` on the line through `b` and `a`, beyond `a` (the order is the point, `a`, `b`), from StandOff of `a` out to
 * where `b` is still within `len` less StandMargin; undefined when `b` is too far behind `a` for any.
 */
function onAxis(hero: Place, a: Place, b: Place, len: number): Place | undefined {
    const d = dist(a, b);
    const room = len - SETTINGS.StandMargin - d;
    if (d <= 0 || room < SETTINGS.StandOff) return undefined;
    const ux = (a.x - b.x) / d;
    const uy = (a.y - b.y) / d;
    const t = math.max(SETTINGS.StandOff, math.min(room, (hero.x - a.x) * ux + (hero.y - a.y) * uy));
    return { x: a.x + ux * t, y: a.y + uy * t };
}

/**
 * Places the hero could cast `s` from so that it hits the creep and one of `foes` (slice oha-cast-walk), one or two a foe; `CastFrom`
 * says what a cast from each hits. A line: on the line through the two, behind either. A circle around the hero: the nearest point
 * that has both inside. A circle in front of the hero: its offset from a centre that has both. An area at a point: within cast range
 * of such a centre. A unit-target spell that hits only around the creep has none: where the hero stands does not change it.
 */
export function Stands(this: void, s: CreepSpell, hero: Place, creep: Place, foes: Foe[]): Place[] {
    const out: Place[] = [];
    const line = s.shape === "u" ? s.half > 0 : GeomOf(s).k === "l";
    if (s.shape === "u" && !line) return out;
    const g = GeomOf(s);
    for (const f of foes) {
        if (line) {
            const len = s.shape === "u" ? s.range : g.length;
            const a = onAxis(hero, creep, f, len);
            if (a !== undefined) out.push(a);
            const b = onAxis(hero, f, creep, len);
            if (b !== undefined) out.push(b);
            continue;
        }
        const mid = lensMid(creep, f, g.radius);
        if (mid === undefined) continue;
        if (g.k === "s") out.push(nearestIn(hero, mid, (p) => inLens(p, creep, f, g.radius)));
        else if (g.k === "r") out.push(dist(hero, mid) > 0 ? toward(mid, hero, g.offset) : { x: mid.x + g.offset, y: mid.y });
        else out.push(toward(hero, mid, math.max(0, dist(hero, mid) - g.range + SETTINGS.StandMargin)));
    }
    return out;
}

export interface Cast {
    timing: Timing;
    also: number;
    aim?: SpellAim.Aim;
}

/**
 * The cast of `s` on the creep from the place `at`, the hero walking there first: the timing (`gap` the distance to `at`), the enemy
 * heroes it also hits and for a point or no-target spell the aim. Undefined when the spell does not reach the creep from there.
 */
export function CastFrom(this: void, s: CreepSpell, hero: Place, heroSpeed: number, turn: number, at: Place, creep: Moving, foes: Moving[], others: Foe[]): Cast | undefined {
    const gap = dist(hero, at);
    const walk = gap / math.max(100, heroSpeed);
    if (s.shape === "u") {
        const d = dist(at, creep);
        if (d > s.range) return undefined;
        return { timing: { gap, walk, land: walk + turn + s.cp + (s.speed > 0 ? d / s.speed : 0) }, also: AlsoHit(s, at, creep, foes) };
    }
    const g = GeomOf(s);
    const aim = SpellAim.AimAt(g, at, creep, foes, others);
    if (aim.gap > 1) return undefined;
    return { timing: { gap, walk, land: walk + aimedTiming(s, g, aim, creep, heroSpeed, turn).timing.land }, also: aim.also, aim };
}

/**
 * The stand from which `s` hits the creep and an enemy hero and lands soonest, the units placed `lead` seconds on (the landing of the
 * same spell cast at the creep alone); undefined when no stand hits both.
 */
export function Both(this: void, s: CreepSpell, hero: Place, heroSpeed: number, turn: number, creep: Moving, foes: Moving[], others: Foe[], lead: number): (Cast & { stand: Place }) | undefined {
    if (foes.length === 0) return undefined;
    const c2 = movedBy(creep, lead);
    const f2: Moving[] = [];
    for (const f of foes) f2.push(movedBy(f, lead));
    let best: (Cast & { stand: Place }) | undefined;
    for (const at of Stands(s, hero, c2, f2)) {
        const r = CastFrom(s, hero, heroSpeed, turn, at, c2, f2, others);
        if (r === undefined || r.also <= 0) continue;
        if (best === undefined || r.timing.land < best.timing.land) best = { stand: at, timing: r.timing, also: r.also, aim: r.aim };
    }
    return best;
}

/** Where the hero casts a unit-target spell from when the creep is `gap` out of its range: straight towards the creep. */
export function StandTowards(this: void, hero: Place, creep: Place, gap: number): Place {
    return toward(hero, creep, gap);
}

/** One spell's answer on one creep at one read. */
export interface Answer {
    spell: CreepSpell;
    timing: Timing;
    /** Damage after the creep's resistance; the forecast HP when it lands. */
    taken: number;
    hp: number;
    kill: boolean;
    over: number;
    /** Enemy heroes also hit: for `u` AlsoHit, for `p` and `n` the aim's. */
    also: number;
    /** `p` and `n`: the aim, and AlsoHit's count for the same spell aimed at the creep's centre (the read before the aim). */
    aim?: SpellAim.Aim;
    centre?: number;
    /** With `timing.gap` above 0: where the hero walks to before the cast (slice oha-cast-walk). `both`: a stand chosen so the cast also hits an enemy hero. */
    stand?: Place;
    both?: boolean;
}

/** HP still to lose before the spell would kill. */
function short(a: Answer): number {
    return a.hp - a.taken;
}

/**
 * The best of a read's answers (the line's, nothing decides on it; a stand chosen for a hero hit, `both`, is not one of them): a kill before none, then the reserve met, then no walk, then the cheaper. With no kill: the creep alive when it
 * lands before dead by then, then the one with the least HP still to lose.
 */
export function Best(this: void, as: Answer[]): Answer | undefined {
    let best: Answer | undefined;
    for (const a of as) {
        if (a.both === true) continue;
        if (best === undefined) {
            best = a;
            continue;
        }
        if (a.kill !== best.kill) {
            if (a.kill) best = a;
            continue;
        }
        if (a.kill) {
            if (a.over >= 0 !== best.over >= 0) {
                if (a.over >= 0) best = a;
            } else if (a.timing.gap <= 0 !== best.timing.gap <= 0) {
                // Slice oha-spell-aim: three razes cost the same, and the cheaper-first order kept Raze 1 where Raze 2 hits from the spot.
                if (a.timing.gap <= 0) best = a;
            } else if (a.spell.mana < best.spell.mana) best = a;
        } else if (a.hp > 0 !== best.hp > 0) {
            if (a.hp > 0) best = a;
        } else if (short(a) < short(best)) best = a;
    }
    return best;
}

/**
 * Whether the cast lands where the hero faces, so the hero turns before it (slice oha-aimed-cast): a no-target line or circle in front
 * of the hero. A point spell turns the hero to its point in the game's own order; a spell around the hero needs no facing.
 */
export function Turns(this: void, s: CreepSpell): boolean {
    if (s.shape !== "n") return false;
    const k = GeomOf(s).k;
    return k === "l" || k === "r";
}

/** The facing (radians) an aimed line or ring casts at (the aim's `th`); undefined for any other answer. */
export function FacingOf(this: void, a: Answer): number | undefined {
    return a.aim?.th;
}

/**
 * Why an answer is not a cast the creep row may order, in the order asked; undefined when it is (`CastPick`). `aim`: a cast that turns
 * the hero whose aim has less slack than the pick's `slack`. `aimoff`: a point or no-target cast that passes every gate while
 * Ours.AimedCasts is off (the shadow of that widening).
 */
export type CastWhy = "shape" | "nokill" | "walk" | WalkWhy | "reserve" | "key" | "aim" | "aimoff";

/**
 * Why the row refuses an answer's walk (`PickOpts.walk`, slice oha-cast-walk): `wtower` the stand is inside their tower's reach, `wcov`
 * a walk past the near cell to a stand an enemy hero's range covers, `wgiven` another target comes due where the hero stands before it
 * is back, `wfar` a walk past the longest allowed.
 */
export type WalkWhy = "wtower" | "wcov" | "wgiven" | "wfar";

const CAST_STAGES: CastWhy[] = ["shape", "nokill", "walk", "wfar", "wgiven", "wcov", "wtower", "reserve", "key", "aim", "aimoff"];

export interface PickOpts {
    /** Ours.AimedCasts: point and no-target answers may be cast. */
    aimed: boolean;
    /** The least slack (radians) a cast that turns the hero needs. */
    slack: number;
    /** Ours.CastWalk: the row's rule for an answer that needs a walk; undefined when it may walk. Absent: no answer may. */
    walk?: (this: void, a: Answer) => WalkWhy | undefined;
}

function castWhyOf(a: Answer, o: PickOpts): CastWhy | undefined {
    if (a.spell.shape !== "u" && a.aim === undefined) return "shape";
    if (!a.kill) return "nokill";
    if (a.timing.gap > 0) {
        if (o.walk === undefined || a.stand === undefined) return "walk";
        const w = o.walk(a);
        if (w !== undefined) return w;
    }
    if (a.over < 0) return "reserve";
    // User 27/11/2026: a disable secures a creep only when the same cast also hits an enemy hero.
    if (a.spell.key && a.also <= 0) return "key";
    if (a.spell.shape === "u") return undefined;
    if (Turns(a.spell) && (a.aim!.slack ?? 0) < o.slack) return "aim";
    return o.aimed ? undefined : "aimoff";
}

/**
 * Whether `a` is the better of two casts that both pass: a damage spell before a key spell, a unit-target one before an aimed one, then
 * the cheaper. With `walks` (Ours.CastWalk), after the first: one that also hits an enemy hero before one that does not (user
 * 01/12/2026), then the shorter walk. The row takes a pick that walks only when no cast passes from where the hero stands.
 */
function castBefore(a: Answer, b: Answer, walks: boolean): boolean {
    if (a.spell.key !== b.spell.key) return !a.spell.key;
    if (walks) {
        if (a.also > 0 !== b.also > 0) return a.also > 0;
        const aw = math.max(0, a.timing.gap);
        const bw = math.max(0, b.timing.gap);
        if (aw !== bw) return aw < bw;
    }
    const au = a.spell.shape === "u";
    if (au !== (b.spell.shape === "u")) return au;
    return a.spell.mana < b.spell.mana;
}

const UNIT_ONLY: PickOpts = { aimed: false, slack: 0 };

/**
 * The cast the creep row may order (slices oha-creep-spells, oha-aimed-cast, oha-cast-walk): a spell that kills now, needs no walk or one `o.walk` allows, meets the reserve,
 * and is a damage spell or also hits an enemy hero; a point or no-target one only aimed, with `o.aimed`, and with the slack to turn to
 * when it turns the hero. Of those `castBefore`'s order. With none, `why` is the furthest any answer got (`CAST_STAGES`' order), so the
 * line says what came closest.
 */
export function CastPick(this: void, as: Answer[], o: PickOpts = UNIT_ONLY): { pick?: Answer; why?: CastWhy } {
    let pick: Answer | undefined;
    let far = -1;
    for (const a of as) {
        // A stand chosen for a hero hit exists only for the walk: without it the pick and its reason read as before the slice.
        if (a.both === true && o.walk === undefined) continue;
        const why = castWhyOf(a, o);
        if (why === undefined) {
            if (pick === undefined || castBefore(a, pick, o.walk !== undefined)) pick = a;
            continue;
        }
        const at = CAST_STAGES.indexOf(why);
        if (at > far) far = at;
    }
    if (pick !== undefined) return { pick };
    return { why: far >= 0 ? CAST_STAGES[far] : undefined };
}
