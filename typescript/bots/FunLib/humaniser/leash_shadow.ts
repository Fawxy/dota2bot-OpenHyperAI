/**
 * The leash shadow (design 2026-12-11-leash-read.md s5): `ev=leash` lines that set where the leash read would stand a hero beside where its
 * row stands it. Called from the rows' and offers' existing paths (the creep read, the harass go and swings) and once a second for a
 * melee hero in Valve's laning; it reads, logs and orders nothing, and an error in it is reported and swallowed so a row never feels it.
 * Switch: `Telemetry.Leash`.
 */
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as FogMemory from "bots/FunLib/humaniser/fog_memory";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as EnemyReach from "bots/FunLib/humaniser/enemy_reach";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as LaneHits from "bots/FunLib/humaniser/lane_hits";
import * as Leash from "bots/FunLib/humaniser/leash";
import * as Lure from "bots/FunLib/humaniser/lure";
import * as Offer from "bots/FunLib/humaniser/offer";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Threat from "bots/FunLib/humaniser/threat";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";

export const SETTINGS = {
    /** Stand lines: seconds between a hero's lines, offset by player id. */
    StandEvery: 1,
    /** A melee hero for the stand lines: base attack range at most this. */
    MeleeRange: 300,
    /** An unseen enemy is counted for this many seconds after its sighting (judgement: the leash caps its growth at `FogMemory.SETTINGS.RunFor`). */
    UnseenWithin: 8,
    /** The attack reach of an unseen enemy the fog read has never seen (judgement: a ranged hero's); a hero it has seen gets its own range and hulls. */
    UnseenAttack: 600,
    /** The step-back the `sbk` fields assume (world units; the design's 150). */
    StepBack: 150,
    /** Our attack gate's slack past attack range (Valve's attack mode: s1 of the design's `sgt`). */
    GateSlack: 200,
    /** Seconds the stand lines look ahead for a creep's death. */
    StandWithin: 12,
    TowerRadius: 2500,
    /** Seen enemies farther than this from the hero get no closing sample. */
    SampleRadius: 1600,
    /** Seconds between the per-frame closing samples of a hero (a sample is also taken whenever `Check` runs). */
    SampleEvery: 0.2,
};

interface Vec {
    x: number;
    y: number;
}

interface Foes {
    t: number;
    foes: Leash.Foe[];
    attack: Leash.Foe[];
    units: Record<number, Unit>;
    nen: number;
    nun: number;
    scap?: string;
    sdis?: string;
}

const foesBy: Record<number, Foes | undefined> = {};
const standAt: Record<number, number | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(foesBy)) foesBy[k as number] = undefined;
    for (const [k] of pairs(standAt)) standAt[k as number] = undefined;
    for (const [k] of pairs(gaps)) gaps[k as string] = undefined;
    for (const [k] of pairs(breaks)) breaks[k as number] = undefined;
    for (const [k] of pairs(sampledAt)) sampledAt[k as number] = undefined;
    Leash.ResetCache();
}

/** Telemetry on with the leash key: the gate of every read here. */
export function On(): boolean {
    return Telemetry.IsEnabled() && Telemetry.Get().Leash === true;
}

function dist(a: Vec, b: Vec): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

function whole(x: number | undefined): number | undefined {
    return x === undefined || x === math.huge || x === -math.huge ? undefined : math.floor(x + 0.5);
}

function r2(x: number): number {
    return math.floor(x * 100 + 0.5) / 100;
}

function addName(list: string | undefined, name: string | undefined): string | undefined {
    if (name === undefined) return list;
    if (list === undefined) return name;
    for (const [n] of string.gmatch(list, "[^,]+")) if (n === name) return list;
    return `${list},${name}`;
}

/** The enemy heroes as the leash counts them for `bot`: those in sight with their reach on it, spells and step included, and the unseen ones from their last sighting. */
function foesOf(bot: Unit): Foes {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const known = foesBy[pid];
    if (known !== undefined && known.t === now) return known;
    const foes: Leash.Foe[] = [];
    const attack: Leash.Foe[] = [];
    const units: Record<number, Unit> = {};
    let scap: string | undefined;
    let sdis: string | undefined;
    let nun = 0;
    // One home for sightings: the team's fog memory read (seen heroes with `tss` 0, the unseen ones with their last place and seconds).
    for (const e of FogMemory.Enemies(bot.GetTeam())) {
        if (!e.alive) continue;
        if (e.seen && e.unit !== undefined) {
            const r = EnemyReach.Of(e.unit, bot, { spells: true, step: true });
            const speed = e.speed ?? e.unit.GetCurrentMovementSpeed();
            units[e.pid] = e.unit;
            foes.push({ pid: e.pid, x: e.at.x, y: e.at.y, tss: 0, speed, reach: r.total, src: r.src, spell: r.spell, step: r.step });
            attack.push({ pid: e.pid, x: e.at.x, y: e.at.y, tss: 0, speed, reach: r.attack, src: "attack" });
            for (const [n] of string.gmatch(r.scap ?? "", "[^,]+")) scap = addName(scap, n);
            for (const [n] of string.gmatch(r.sdis ?? "", "[^,]+")) sdis = addName(sdis, n);
        } else if (!e.seen && e.tss <= SETTINGS.UnseenWithin) {
            foes.push({ pid: e.pid, x: e.at.x, y: e.at.y, tss: math.max(e.tss, 0.01), speed: e.speed ?? Threat.SETTINGS.MissingSpeed, reach: e.range !== undefined && e.hull !== undefined ? EnemyReach.Reach(e.range, e.hull, bot.GetBoundingRadius()) : SETTINGS.UnseenAttack, src: "attack" });
            nun++;
        }
    }
    const f: Foes = { t: now, foes, attack, units, nen: attack.length, nun, scap, sdis };
    foesBy[pid] = f;
    return f;
}

/** The candidate check for a place beside an enemy tower: outside every visible enemy tower's reach, then on walkable ground. */
export function TowerOk(bot: Unit): (this: void, p: Vec) => boolean {
    const hull = bot.GetBoundingRadius();
    const towers: { x: number; y: number; reach: number }[] = [];
    for (const t of bot.GetNearbyTowers(SETTINGS.TowerRadius, true) ?? []) {
        const at = t.GetLocation();
        if (at === null || at === undefined) continue;
        towers.push({ x: at.x, y: at.y, reach: WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) + hull });
    }
    const z = bot.GetLocation().z;
    return (p: Vec): boolean => {
        for (const t of towers) if (dist(p, t) < t.reach) return false;
        return IsLocationPassable(Vector(p.x, p.y, z));
    };
}

/** Our nearest standing tower, or our ancient: the place a tie between spots is broken towards. */
function homeOf(bot: Unit): Vec | undefined {
    const me = bot.GetLocation();
    let best: Vec | undefined;
    let bd = math.huge;
    for (const t of bot.GetNearbyTowers(SETTINGS.TowerRadius, false) ?? []) {
        const at = t.GetLocation();
        if (at === null || at === undefined) continue;
        const d = dist(me, at);
        if (d < bd) {
            bd = d;
            best = { x: at.x, y: at.y };
        }
    }
    if (best !== undefined) return best;
    const a = GetAncient(bot.GetTeam());
    const at = a !== undefined && a !== null && !a.IsNull() ? a.GetLocation() : undefined;
    return at !== undefined && at !== null ? { x: at.x, y: at.y } : undefined;
}

export interface Req {
    use: "creep" | "harass" | "swing" | "stand";
    ph: "offer" | "act";
    bot: Unit;
    tgt: string;
    target: Vec;
    ourReach: number;
    heroTarget: boolean;
    /** The spot the row uses now (default the hero's place). */
    spot?: Vec;
    aid?: number;
    ok?: (this: void, p: Vec) => boolean;
    /** `creep`, `offer`: the row gives the verb the leash's spot (logged as `std`). */
    std?: boolean;
    /** `creep`: the seconds until the creep is due, which bounds the leash candidates by the walk; `stand`: seconds to the next creep's death, logged only. */
    due?: number;
}

/** The leash's answer for a request: one per hero, target, use and due time per frame (`Leash.Ask`). */
function askOf(r: Req, f: Foes): Leash.Out {
    const bot = r.bot;
    const me = bot.GetLocation();
    const dueFor = r.use === "creep" ? r.due : undefined;
    return Leash.Ask(bot.GetPlayerID(), r.tgt, r.use, dueFor, () => ({
        hero: { x: me.x, y: me.y },
        target: r.target,
        ourReach: r.ourReach,
        speed: math.max(bot.GetCurrentMovementSpeed(), Leash.SETTINGS.MinSpeed),
        ap: (bot as Timed).GetAttackPoint?.() ?? 0,
        heroTarget: r.heroTarget,
        enemies: f.foes,
        ok: r.ok,
        due: dueFor,
        home: homeOf(bot),
    }));
}

type Timed = Unit & { GetLastAttackTime?(): number; GetSecondsPerAttack?(): number; GetAttackPoint?(): number };

function write(r: Req): void {
    const bot = r.bot;
    const pid = bot.GetPlayerID();
    const me = bot.GetLocation();
    const hero = { x: me.x, y: me.y };
    const speed = math.max(bot.GetCurrentMovementSpeed(), Leash.SETTINGS.MinSpeed);
    const f = foesOf(bot);
    const out = askOf(r, f);
    const spot = r.spot ?? hero;
    const cl0 = Leash.ClearanceAt(spot, f.foes).cl;
    const cla = Leash.ClearanceAt(spot, f.attack).cl;
    const fields: Telemetry.Fields<"leash"> = [
        ["use", r.use],
        ["pid", pid],
        ["aid", r.aid],
        ["tgt", r.tgt],
        ["ph", r.ph],
        ["hx", whole(hero.x)],
        ["hy", whole(hero.y)],
        ["sx", whole(spot.x)],
        ["sy", whole(spot.y)],
        ["cl0", whole(cl0)],
        ["wk0", r2(dist(hero, spot) / speed)],
        ["bx", whole(out.spot.x)],
        ["by", whole(out.spot.y)],
        ["cl1", whole(out.cl)],
        ["wk1", r2(out.walk)],
        ["bind", out.bind],
        ["bsrc", out.bsrc],
        ["brch", whole(out.brch)],
        ["bw", whole(out.bw)],
        ["mb", whole(out.mb)],
        ["bws", whole(out.bws)],
        ["cla", whole(cla)],
        ["nen", f.nen],
        ["nun", f.nun],
        ["scap", f.scap],
        ["sdis", f.sdis],
    ];
    if (r.use === "swing") {
        const b = bot as Timed;
        const la = b.GetLastAttackTime?.();
        const next = la !== undefined ? la + (b.GetSecondsPerAttack?.() ?? 1) - GameTime() : undefined;
        const step = SETTINGS.StepBack / speed;
        const brk = Check(bot);
        fields.push(["ebd", cl0 < 0 ? 1 : 0]);
        fields.push(["ebs", Leash.InSpell(hero, f.foes) ? 1 : 0]);
        fields.push(["ecl", whole(brk.ecl)]);
        fields.push(["sbk", brk.sbk ? 1 : 0]);
        for (const f of Detail(bot, brk)) fields.push(f as unknown as Telemetry.Fields<"leash">[number]);
        if (next !== undefined) fields.push(["sdl", next <= step ? 1 : 0]);
        fields.push(["sgt", dist(hero, r.target) + SETTINGS.StepBack > bot.GetAttackRange() + SETTINGS.GateSlack ? 1 : 0]);
    }
    if (r.std !== undefined) fields.push(["std", r.std ? 1 : 0]);
    if (r.use === "stand") {
        fields.push(["due", r.due !== undefined ? r2(r.due) : undefined]);
        fields.push(["cov", out.cl < 0 ? 1 : 0]);
    }
    Telemetry.Event("leash", fields);
}

interface Seen {
    t: number;
    x: number;
    y: number;
    /** Units a second the enemy itself moved towards the hero since its previous sample (absent without one within a second). */
    ecl?: number;
    /** When its unbroken run of moving towards the hero began. */
    since?: number;
}
const gaps: Record<string, Seen | undefined> = {};
const breaks: Record<number, { t: number; v: Leash.Break } | undefined> = {};
const sampledAt: Record<number, number | undefined> = {};

/** Records each seen enemy's place once a frame per hero asking, and from the last two samples its own motion towards the hero and how long that has run unbroken. */
function sample(pid: number, hero: Vec, foes: { pid: number; x: number; y: number }[], now: number): void {
    for (const f of foes) {
        const key = `${pid}|${f.pid}`;
        const prev = gaps[key];
        if (prev !== undefined && prev.t === now) continue;
        const cur: Seen = { t: now, x: f.x, y: f.y };
        const d = dist(hero, f);
        if (prev !== undefined && now - prev.t > 0 && now - prev.t <= 1 && d > 0) {
            const along = ((f.x - prev.x) * (hero.x - f.x) + (f.y - prev.y) * (hero.y - f.y)) / d;
            cur.ecl = along / (now - prev.t);
            if (along > 0) cur.since = now - prev.t <= 2 * SETTINGS.SampleEvery ? (prev.since ?? prev.t) : now;
        }
        gaps[key] = cur;
    }
}

/** The enemy's own motion towards the hero and the seconds it has run without a break, from its last sample; undefined without a reading. */
function closing(pid: number, epid: number, now: number): Leash.Closing | undefined {
    const g = gaps[`${pid}|${epid}`];
    if (g === undefined || g.t !== now || g.ecl === undefined) return undefined;
    return { ecl: g.ecl, cdur: g.since !== undefined ? now - g.since : 0 };
}

/**
 * The cheap per-frame part of `Check`: each seen enemy within `SampleRadius` of the hero gets its place sampled, at most every `SampleEvery` seconds per hero (and at every `Check`), so the
 * closing of `Check` has two samples within a second at the moment a line is written. No reach, spell or lure read happens here.
 */
export function Sample(bot: Unit, force = false): void {
    if (!On()) return;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const last = sampledAt[pid];
    if (last === now || (!force && last !== undefined && now - last < SETTINGS.SampleEvery)) return;
    sampledAt[pid] = now;
    const me = bot.GetLocation();
    const hero = { x: me.x, y: me.y };
    sample(pid, hero, FogMemory.SeenPlaces(bot.GetTeam(), me, SETTINGS.SampleRadius), now);
}

/**
 * The step-back condition at the hero's place (`Leash.BreakAt`), the one read the shadow's `sbk`, the harass exit and its re-entry guard share.
 * One answer per hero per frame (`DotaTime()`, rule 18). The full read (reach, spells, lure) runs only here; `Sample` is the per-frame part, and `ecl` needs the hero sampled in
 * at least two frames within a second; telemetry need not be on.
 */
export function Check(bot: Unit): Leash.Break {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const known = breaks[pid];
    if (known !== undefined && known.t === now) return known.v;
    const me = bot.GetLocation();
    const hero = { x: me.x, y: me.y };
    Sample(bot, true);
    const f = foesOf(bot);
    const v = Leash.BreakAt(
        hero,
        f.foes,
        (e) => closing(pid, e, now),
        (e) => f.units[e] !== undefined && Lure.Of(bot, f.units[e]) !== undefined,
    );
    breaks[pid] = { t: now, v };
    return v;
}

/** What the enemy that binds is doing, for the lines that write a step-back (or a refusal): `cdur`, `lure`, `ldue`, `ein`, `epos`, `eat`. Logging only. */
export function Detail(bot: Unit, brk: Leash.Break): Telemetry.Fields<"choice"> {
    const out: Telemetry.Fields<"choice"> = [
        ["cdur", r2(brk.cdur)],
        ["ein", brk.ein ? 1 : 0],
    ];
    const e = brk.bind !== undefined ? foesOf(bot).units[brk.bind.pid] : undefined;
    if (e === undefined) return out;
    const creep = brk.cl < 0 ? Lure.Of(bot, e) : undefined;
    out.push(["lure", brk.cl < 0 ? (creep !== undefined ? 1 : 0) : undefined]);
    if (creep !== undefined) {
        const verbs = Tasks.Verbs();
        if (verbs !== undefined) {
            for (const t of verbs.laneTargets(bot as any, { radius: LaneHits.READER_RADIUS, within: SETTINGS.StandWithin })) {
                if ((t.creep as unknown) === creep) out.push(["ldue", r2(t.due)]);
            }
        }
    }
    // The enemy's lane position by OHA's own helper (`LaneConfig.PositionOf`), an estimate for an enemy hero.
    out.push(["epos", LaneConfig.PositionOf(e)]);
    const tg = e.GetAttackTarget();
    out.push(["eat", tg === null || tg === undefined || tg.IsNull() ? "none" : tg === bot ? "me" : tg.IsHero() ? "hero" : tg.IsCreep() ? "creep" : "other"]);
    return out;
}

/** One line; an error is reported and swallowed. */
export function Line(r: Req): void {
    if (!On()) return;
    const [ok, err] = pcall(write, r);
    if (!ok) Telemetry.Failed("LeashShadow.Line", err);
}

/** The creep read's line for `creep` at `ph`: the row's spot is the engine's stand spot at our reach. */
export function Creep(bot: Unit, creep: Unit, cid: number, ph: "offer" | "act", aid: number | undefined, due?: number, std?: boolean): void {
    if (!On()) return;
    const [ok, err] = pcall(() => {
        const at = creep.GetLocation();
        if (at === null || at === undefined) return;
        const me = bot.GetLocation();
        const reach = EnemyReach.Attack(bot, creep);
        write({
            use: "creep",
            ph,
            bot,
            tgt: `${cid}`,
            target: { x: at.x, y: at.y },
            ourReach: reach,
            heroTarget: false,
            spot: ph === "offer" ? Offer.StandSpot({ x: me.x, y: me.y }, { x: at.x, y: at.y }, reach) : undefined,
            aid,
            ok: TowerOk(bot),
            due: ph === "offer" ? due : undefined,
            std: ph === "offer" ? std === true : undefined,
        });
    });
    if (!ok) Telemetry.Failed("LeashShadow.Creep", err);
}

/**
 * The spot `Ours.CreepStand` gives the engine's last hit on `creep` (`standAt`): the leash's nearest clear spot the hero can walk to before the
 * creep is due (`due`, seconds from now), else the least covered one; the hero's own place when none is reachable in time, which the verb takes
 * as no spot. Works with telemetry off. Asked each frame, the read is cached for the frame (`Leash.Ask`).
 */
export function StandFor(bot: Unit, creep: Unit, cid: number, due: number): Vec | undefined {
    const at = creep.GetLocation();
    if (at === null || at === undefined || !creep.IsAlive()) return undefined;
    const f = foesOf(bot);
    const out = askOf(
        { use: "creep", ph: "act", bot, tgt: `${cid}`, target: { x: at.x, y: at.y }, ourReach: EnemyReach.Attack(bot, creep), heroTarget: false, ok: TowerOk(bot), due: math.max(0, due) },
        f
    );
    return out.spot;
}

/** Once a second for a melee hero in Valve's laning with no task of ours: the leash spot beside the hero's place, for the next creep to die. Both teams. */
export function Stand(bot: Unit): void {
    if (!On() || !bot.IsBot() || !bot.IsAlive()) return;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const n = math.floor((now + (pid % 2) * (SETTINGS.StandEvery / 2)) / SETTINGS.StandEvery + 1e-6);
    if (standAt[pid] === n) return;
    standAt[pid] = n;
    if (bot.GetActiveMode() !== BotMode.Laning || bot.GetAttackRange() > SETTINGS.MeleeRange || Tasks.Running(bot) !== undefined) return;
    if (!LaneConfig.InLaningPhase() || Drill.Held(bot)) return;
    const verbs = Tasks.Verbs();
    if (verbs === undefined) return;
    const [ok, err] = pcall(() => {
        let best: { creep: Unit; due: number } | undefined;
        for (const t of verbs.laneTargets(bot as any, { radius: LaneHits.READER_RADIUS, within: SETTINGS.StandWithin })) {
            if (t.kind !== "lasthit") continue;
            if (best === undefined || t.due < best.due) best = { creep: t.creep as unknown as Unit, due: t.due };
        }
        if (best === undefined) return;
        const at = best.creep.GetLocation();
        if (at === null || at === undefined) return;
        write({
            use: "stand",
            ph: "offer",
            bot,
            tgt: `${Telemetry.CreepId(best.creep)}`,
            target: { x: at.x, y: at.y },
            ourReach: EnemyReach.Attack(bot, best.creep),
            heroTarget: false,
            due: best.due,
            ok: TowerOk(bot),
        });
    });
    if (!ok) Telemetry.Failed("LeashShadow.Stand", err);
}
