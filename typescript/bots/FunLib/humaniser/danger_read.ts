/**
 * The danger read, a shadow (design: the grading plan for danger at a place and a window): for each living bot hero, at its own
 * place, what the enemy heroes that can reach it within `Window` seconds would do to it, what the enemy creeps and towers on it
 * would add, how long it is from cover, and how the fight would trade. Logged once a second as `ev=danger`; nothing reads the
 * answer and no decision depends on it. It is graded later against deaths (tools/hlog danger_grade.js).
 *
 * It extends the safe-here pieces rather than repeating them: the hero damage is `SpellReady.DamageOn`, our towers' reach
 * `WorldFacts.TowerReach`, an enemy tower's damage `SafeGather.TowersOn`, the damage already landing `SafeGather.Steady`, where
 * each enemy hero stands `FogMemory.Enemies`, and how far a hero reaches another `EnemyReach.Of` (both hulls, every spell and
 * no-damage disable it can cast now at any reach: the scan already bounds who is read). An enemy hero out of sight for at most
 * `FogMemory.SETTINGS.RunFor` is read where it was last seen, its reach on this hero as last read in sight grown by its run since
 * (`FogMemory.Run`), with the damage last estimated on this hero while it was in sight, as it was made (none if there was none);
 * both are used only when read within `EstimateKept`. Its stun counts in `stn`/`stm` and its arrival in `eta` and `mg`, so one
 * near a hero away from cover reads `zone`.
 *
 * The damage the class reads (`tot`) is the enemy heroes' in reach, seen and unseen, plus the creeps attacking the hero and the
 * enemy towers holding it; or the damage already landing in both halves of the landing window, when that is more (a floor, so
 * a hit is never counted twice). A ready enemy stun widens the margin to cover (`mg`); a slow, and a disable already on the
 * hero, are logged or not read (an open gap).
 *
 * The team frame (ARCHITECTURE rule 18) is scanned once per team per `DotaTime()` and shared by the team's heroes; the per-hero
 * part, `Assess`, is a pure function over plain numbers.
 *
 * `otw` is a raw field: an allied tower holding the hero discounts nothing in `cls`.
 */
import { Shop, Team, Tower, Unit, UnitType, Vector } from "bots/ts_libs/dota";
import * as EnemyReach from "bots/FunLib/humaniser/enemy_reach";
import * as FogMemory from "bots/FunLib/humaniser/fog_memory";
import * as SafeGather from "bots/FunLib/humaniser/safe_gather";
import * as SpellReady from "bots/FunLib/humaniser/spell_ready";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Threat from "bots/FunLib/humaniser/threat";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";

export const SETTINGS = {
    /** The window the enemies' damage and arrival are read over (s). judgement. */
    Window: 3,
    /** Seconds between lines for one hero. */
    Every: 1,
    /** Game time after which nothing is logged. */
    Until: 1200,
    /** Within this of our fountain a hero is covered (the fountain's own attack and the base's towers). judgement. */
    FountainReach: 1200,
    /** Cap on a time to kill (s). */
    TtkCap: 30,
    /** Enemies are read this far from the hero. */
    Scan: 1600,
    /** An unseen enemy hero last seen within this long ago (s) is counted in `fog`. */
    SeenWithin: 5,
    /**
     * An unseen foe's damage estimate and reach on the hero, as last read in sight, are used only if read within this long ago (s): older,
     * it counts at its attack reach with no damage (judgement; a hero dead or away reads none while the foe was in sight).
     */
    EstimateKept: 6,
    /** An unseen enemy's run since its sighting: speed, and the cap on the distance (fog count). */
    FogSpeed: 350,
    FogRunCap: 1200,
    /** Smallest move speed a walk or an arrival is divided by. */
    MinSpeed: 100,
    /** The shortest damage window asked of DamageOn, and the step windows round up to, so a frame shares estimates. */
    MinWindow: 0.5,
};

const TOWER_IDS: [number, number][] = [
    [Tower.Top1, 1],
    [Tower.Top2, 2],
    [Tower.Top3, 3],
    [Tower.Mid1, 1],
    [Tower.Mid2, 2],
    [Tower.Mid3, 3],
    [Tower.Bot1, 1],
    [Tower.Bot2, 2],
    [Tower.Bot3, 3],
    [Tower.Base1, 4],
    [Tower.Base2, 4],
];

// ------------------------------------------------------------------------------------------------------ the pure read

export interface FoeIn {
    x: number;
    y: number;
    /** Its reach on the hero, both hulls included (`EnemyReach.Of`); an unseen one's grown by its run since. */
    reach: number;
    speed: number;
    hp: number;
    stun: number;
    slow: number;
    /** Out of sight (read from its last sighting): its damage counts in `fdmg`, it is left out of `vis`, `ne` and the trade. */
    unseen: boolean;
    /** Its estimated damage on the hero over `w` seconds; asked only for a foe in reach. */
    dmgOnMe(this: void, w: number): number;
}
export interface MateIn {
    x: number;
    y: number;
    /** Its reach on foe number `foe`, both hulls included; asked only for a foe in reach of the hero (reading a hero's spells is the dear part). */
    reach(this: void, foe: number): number;
    speed: number;
    /** This is the hero being read. */
    self: boolean;
    /** Its estimated damage on foe number `foe` (an index into `foes`) over `w` seconds. */
    dmgOn(this: void, foe: number, w: number): number;
}
export interface TowerIn {
    x: number;
    y: number;
    reach: number;
    tier: number;
}
export interface FogIn {
    x: number;
    y: number;
    seenAgo: number;
}
export interface AssessIn {
    x: number;
    y: number;
    hp: number;
    hpMax: number;
    hull: number;
    speed: number;
    /** Enemy heroes in sight in the frame, any distance (the read keeps those within `Scan`), and the unseen ones within `FogMemory.SETTINGS.RunFor`. */
    foes: FoeIn[];
    mates: MateIn[];
    ours: TowerIn[];
    theirs: TowerIn[];
    fog: FogIn[];
    fountain: { x: number; y: number };
    /** Enemy creeps (lane and neutral) attacking the hero now: how many, and their damage on it over `Window`. */
    ncr: number;
    creepDmg: number;
    /** The enemy towers' damage on the hero over `Window` from when each would be on it (`SafeGather.TowersOn`). */
    towerDmg: number;
    /** HP a second the hero is losing to damage that repeats (`SafeGather.Steady`). */
    steady: number;
}
export interface Danger {
    hp: number;
    hpp: number;
    dmg: number;
    stn: number;
    stm: number;
    slw: number;
    ne: number;
    vis: number;
    fog: number;
    fne: number;
    fdmg: number;
    ncr: number;
    cdmg: number;
    tdmg: number;
    sus: number;
    tot: number;
    eta?: number;
    wt?: number;
    wf: number;
    wc: number;
    mg?: number;
    otw: number;
    etw: number;
    na: number;
    ottk?: number;
    tttk?: number;
    cls: "lethal" | "zone" | "chip" | "safe";
}

function d2(ax: number, ay: number, bx: number, by: number): number {
    return math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));
}

/** Seconds for a mover at `speed` to cover what is left of `gap`: the distance to the edge of a reach, 0 once inside. */
function secs(gap: number, speed: number): number {
    return math.max(0, gap) / math.max(SETTINGS.MinSpeed, speed);
}

/** A window rounded up to half a second and no shorter than `MinWindow`. */
function windowOf(eta: number): number {
    return math.max(SETTINGS.MinWindow, math.ceil((SETTINGS.Window - eta) * 2 - 1e-9) / 2);
}

/** Seconds until a mover at (`mx`, `my`) is in reach of a unit at (`fx`, `fy`): the gap beyond its reach (hulls included), at its speed. */
function arrival(mx: number, my: number, reach: number, speed: number, fx: number, fy: number): number {
    return secs(d2(mx, my, fx, fy) - reach, speed);
}

export function Assess(i: AssessIn): Danger {
    const T = SETTINGS.Window;
    const near: number[] = [];
    const etas: number[] = [];
    let eta: number | undefined;
    let vis = 0;
    for (let k = 0; k < i.foes.length; k++) {
        const f = i.foes[k];
        if (d2(i.x, i.y, f.x, f.y) > SETTINGS.Scan) continue;
        const e = arrival(f.x, f.y, f.reach, f.speed, i.x, i.y);
        near.push(k);
        if (!f.unseen) vis++;
        etas[k] = e;
        if (eta === undefined || e < eta) eta = e;
    }
    let dmg = 0;
    let fdmg = 0;
    let fne = 0;
    let stn = 0;
    let stm = 0;
    let slw = 0;
    const inReach: number[] = [];
    for (const k of near) {
        if (etas[k] > T) continue;
        const f = i.foes[k];
        const d = f.dmgOnMe(windowOf(etas[k]));
        if (f.unseen) {
            fne++;
            fdmg += d;
        } else {
            inReach.push(k);
            dmg += d;
        }
        stn += f.stun;
        stm = math.max(stm, f.stun);
        slw += f.slow;
    }
    let wt: number | undefined;
    let otw = 0;
    for (const t of i.ours) {
        const d = d2(i.x, i.y, t.x, t.y);
        const gap = d - (t.reach + i.hull);
        const w = secs(gap, i.speed);
        if (wt === undefined || w < wt) wt = w;
        if (gap <= 0 && (otw === 0 || t.tier < otw)) otw = t.tier;
    }
    const wf = secs(d2(i.x, i.y, i.fountain.x, i.fountain.y) - SETTINGS.FountainReach, i.speed);
    const wc = wt !== undefined ? math.min(wt, wf) : wf;
    let etw = 0;
    for (const t of i.theirs) if (d2(i.x, i.y, t.x, t.y) <= t.reach + i.hull) etw = 1;
    let mg: number | undefined;
    if (eta !== undefined) mg = eta >= wc ? eta - wc : eta - wc - stm;

    let ottk: number | undefined;
    let na = 0;
    const helping: Record<number, boolean> = {};
    for (const k of inReach) {
        const f = i.foes[k];
        let sum = 0;
        for (let m = 0; m < i.mates.length; m++) {
            const a = i.mates[m];
            const e = arrival(a.x, a.y, a.reach(k), a.speed, f.x, f.y);
            if (e > T) continue;
            if (!a.self && helping[m] !== true) {
                helping[m] = true;
                na++;
            }
            sum += a.dmgOn(k, windowOf(e));
        }
        const ttk = sum > 0 ? math.min(SETTINGS.TtkCap, (f.hp * T) / sum) : SETTINGS.TtkCap;
        if (ottk === undefined || ttk < ottk) ottk = ttk;
    }
    const sus = i.steady * T;
    const tot = math.max(dmg + fdmg + i.creepDmg + i.towerDmg, sus);
    const tttk = tot > 0 ? math.min(SETTINGS.TtkCap, (i.hp * T) / tot) : undefined;

    let fog = 0;
    for (const p of i.fog) {
        const run = math.min(SETTINGS.FogSpeed * p.seenAgo, SETTINGS.FogRunCap);
        if (d2(i.x, i.y, p.x, p.y) <= SETTINGS.Scan + run) fog++;
    }
    let cls: Danger["cls"];
    if (tot >= i.hp) cls = "lethal";
    else if (mg !== undefined && mg < 0) cls = "zone";
    else if (inReach.length > 0 || fne > 0 || tot > 0) cls = "chip";
    else cls = "safe";
    return {
        hp: i.hp,
        hpp: math.floor((i.hp / math.max(1, i.hpMax)) * 100 + 0.5),
        dmg,
        stn,
        stm,
        slw,
        ne: inReach.length,
        vis,
        fog,
        fne,
        fdmg,
        ncr: i.ncr,
        cdmg: i.creepDmg,
        tdmg: i.towerDmg,
        sus,
        tot,
        eta,
        wt,
        wf,
        wc,
        mg,
        otw,
        etw,
        na,
        ottk,
        tttk,
        cls,
    };
}

// ------------------------------------------------------------------------------------------------------ the team frame

interface Body {
    unit: Unit;
    pid: number;
    x: number;
    y: number;
    hull: number;
    speed: number;
    hp: number;
}
interface Foe extends Body {
    stun: number;
    slow: number;
}
/** An enemy hero out of sight for at most `FogMemory.SETTINGS.RunFor`: its last place and what was last read of it in sight. */
interface Ghost {
    pid: number;
    x: number;
    y: number;
    tss: number;
    /** Its attack range and hull as the fog read last saw them, for a hero that never read its reach in sight. */
    range?: number;
    hull?: number;
    speed: number;
    hp: number;
    stun: number;
    slow: number;
}
/** What was last read of an enemy hero in sight, per team and pid (outlives a frame). */
interface Kept {
    stun: number;
    slow: number;
    hp: number;
}
interface CreepOn {
    target: Unit;
    dmg: number;
    spa: number;
}
interface Frame {
    t: number;
    team: number;
    foes: Foe[];
    ghosts: Ghost[];
    /** Enemy creeps attacking some hero. */
    creeps: CreepOn[];
    mates: Body[];
    ours: TowerIn[];
    theirs: TowerIn[];
    fog: FogIn[];
    fountain: { x: number; y: number };
    /** `EnemyReach.Of` by the reaching hero's pid and the reached one's, read when first asked. */
    reaches: Record<string, number>;
    /** DamageOn by attacker, target and window: one estimate a frame. */
    damage: Record<string, number>;
    /** Times this frame was built, for the test that a team's heroes share one. */
    scans: number;
}

let frames: Record<number, Frame | undefined> = {};
let scans = 0;
const lastAt: Record<number, number | undefined> = {};
let kept: Record<number, Record<number, Kept>> = {};
/** By our hero's pid and the enemy's: its last damage estimate on that hero and when. */
let estimates: Record<number, Record<number, { d: number; t: number }>> = {};
/** By our hero's pid and the enemy's: its reach on that hero, as last read in sight. */
let reachSeen: Record<number, Record<number, { r: number; t: number }>> = {};

/** Clears the frames, cadence and what was kept of enemies in sight. Called by tests; hooked nowhere in the bot, as AssistOffer's and HarassOffer's are not (a frame is keyed by `DotaTime()` and goes stale on its own). */
export function ResetCache(): void {
    frames = {};
    scans = 0;
    kept = {};
    estimates = {};
    reachSeen = {};
    for (const [k] of pairs(lastAt)) lastAt[k as number] = undefined;
}

/** How many team frames were scanned since the last ResetCache. */
export function Scans(): number {
    return scans;
}

function sane(u: Unit | null | undefined): u is Unit {
    return u !== null && u !== undefined && !u.IsNull() && u.IsAlive();
}

/** How the read asks `EnemyReach.Of`: every spell and no-damage disable castable now at any reach (`Scan` bounds who is read), no step (`eta` times the walk). */
const REACH: EnemyReach.Opts = { spells: true, disables: true, spellCap: math.huge };

function bodyOf(u: Unit, at: Vector): Body {
    return { unit: u, pid: u.GetPlayerID(), x: at.x, y: at.y, hull: u.GetBoundingRadius(), speed: u.GetCurrentMovementSpeed(), hp: u.GetHealth() };
}

/**
 * A team's standing towers. An enemy tower may be in the fog, where it answers with a wrong attack range and TowerReach would cache
 * that for the whole game for every reader (Threat, retreat, sustain): so an enemy tower takes the game's reach, read from a tower the
 * team sees (WorldFacts.Reach), and TowerReach is asked of our own towers only.
 */
function towersOf(team: number, enemy: boolean): TowerIn[] {
    const out: TowerIn[] = [];
    const shared = enemy ? WorldFacts.Reach(Threat.SETTINGS.TowerReach) : 0;
    for (const [id, tier] of TOWER_IDS) {
        const t = GetTower(team, id);
        if (!sane(t)) continue;
        const at = t.GetLocation();
        if (at === null || at === undefined) continue;
        out.push({ x: at.x, y: at.y, reach: enemy ? shared : WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach), tier });
    }
    return out;
}

function frameOf(team: number, now: number): Frame {
    const known = frames[team];
    if (known !== undefined && known.t === now) return known;
    scans++;
    const enemy = team === Team.Radiant ? Team.Dire : Team.Radiant;
    const foes: Foe[] = [];
    const ghosts: Ghost[] = [];
    const fog: FogIn[] = [];
    const keep = kept[team] ?? {};
    kept[team] = keep;
    for (const e of FogMemory.Enemies(team)) {
        if (!e.alive) continue;
        if (e.seen && e.unit !== undefined) {
            const b = bodyOf(e.unit, e.at);
            const foe: Foe = { ...b, stun: e.unit.GetStunDuration(true), slow: e.unit.GetSlowDuration(true) };
            foes.push(foe);
            keep[e.pid] = { stun: foe.stun, slow: foe.slow, hp: foe.hp };
            continue;
        }
        if (e.tss > SETTINGS.SeenWithin) continue;
        fog.push({ x: e.at.x, y: e.at.y, seenAgo: e.tss });
        if (e.tss > FogMemory.SETTINGS.RunFor) continue;
        const k = keep[e.pid];
        ghosts.push({
            pid: e.pid,
            x: e.at.x,
            y: e.at.y,
            tss: e.tss,
            range: e.range,
            hull: e.hull,
            speed: e.speed ?? Threat.SETTINGS.MissingSpeed,
            hp: k?.hp ?? 0,
            stun: k?.stun ?? 0,
            slow: k?.slow ?? 0,
        });
    }
    const creeps: CreepOn[] = [];
    for (const kind of [UnitType.EnemyCreeps, UnitType.NeutralCreeps]) {
        for (const c of GetUnitList(kind) ?? []) {
            if (!sane(c) || c.GetTeam() === team) continue;
            const tgt = c.GetAttackTarget();
            if (tgt === null || tgt === undefined || !tgt.IsHero()) continue;
            const spa = (c as Unit & { GetSecondsPerAttack?(): number }).GetSecondsPerAttack?.();
            creeps.push({ target: tgt, dmg: c.GetAttackDamage(), spa: spa !== undefined && spa > 0 ? spa : 1 });
        }
    }
    // The team's five by seat, humans and every mode included: they are in the balance of a fight.
    const mates: Body[] = [];
    for (let i = 1; i <= 5; i++) {
        const m = GetTeamMember(i);
        if (!sane(m)) continue;
        const at = m.GetLocation();
        if (at === null || at === undefined) continue;
        mates.push(bodyOf(m, at));
    }
    const home = GetShopLocation(team, Shop.Home);
    const f: Frame = {
        t: now,
        team,
        foes,
        ghosts,
        creeps,
        mates,
        ours: towersOf(team, false),
        theirs: towersOf(enemy, true),
        fog,
        fountain: { x: home.x, y: home.y },
        reaches: {},
        damage: {},
        scans: 1,
    };
    frames[team] = f;
    return f;
}

function reachMemo(f: Frame, from: Body, to: Body): number {
    const key = `${from.pid}:${to.pid}`;
    const known = f.reaches[key];
    if (known !== undefined) return known;
    const r = EnemyReach.Of(from.unit, to.unit, REACH).total;
    f.reaches[key] = r;
    return r;
}

/** An unseen foe's reach on `me`: as last read in sight, else its attack reach from what the fog read kept, grown by its run since. */
function ghostReach(me: Body, g: Ghost, now: number): number {
    const seen = reachSeen[me.pid]?.[g.pid];
    const known = seen !== undefined && now - seen.t <= SETTINGS.EstimateKept ? seen.r : undefined;
    const base = known ?? (g.range !== undefined ? EnemyReach.Reach(g.range, g.hull ?? 0, me.hull) : 0);
    return base + FogMemory.Run(g.speed, g.tss);
}

function damageOf(f: Frame, from: Body, to: Body, w: number): number {
    const key = `${from.pid}:${to.pid}:${w}`;
    const known = f.damage[key];
    if (known !== undefined) return known;
    const d = SpellReady.DamageOn(from.unit, to.unit, w);
    f.damage[key] = d;
    return d;
}

/** The last estimate of `foe` on `me` as it was made, when made within `EstimateKept`; else 0. Not scaled to another window: DamageOn includes ready nukes, so it is no rate. */
function keptDamage(me: number, foe: number, now: number): number {
    const e = estimates[me]?.[foe];
    if (e === undefined || now - e.t > SETTINGS.EstimateKept) return 0;
    return e.d;
}

function inputOf(f: Frame, bot: Unit, at: Vector): AssessIn {
    const me: Body = { unit: bot, pid: bot.GetPlayerID(), x: at.x, y: at.y, hull: bot.GetBoundingRadius(), speed: bot.GetCurrentMovementSpeed(), hp: bot.GetHealth() };
    const mine = estimates[me.pid] ?? {};
    estimates[me.pid] = mine;
    let phys: number | undefined;
    let ncr = 0;
    let creepDmg = 0;
    for (const c of f.creeps) {
        if (c.target !== bot) continue;
        phys = phys ?? SafeGather.PhysFactor(bot, f.t);
        ncr++;
        creepDmg += ((c.dmg * phys) / math.max(c.spa, 0.1)) * SETTINGS.Window;
    }
    let towerDmg = 0;
    for (const r of SafeGather.TowersOn(bot, f.t, at, SETTINGS.Window)) towerDmg += r.dmg;
    const sawReach = reachSeen[me.pid] ?? {};
    reachSeen[me.pid] = sawReach;
    const seen: FoeIn[] = f.foes.map(e => {
        const reach = reachMemo(f, e, me);
        sawReach[e.pid] = { r: reach, t: f.t };
        return {
            x: e.x,
            y: e.y,
            reach,
            speed: e.speed,
            hp: e.hp,
            stun: e.stun,
            slow: e.slow,
            unseen: false,
            dmgOnMe: (w: number) => {
                const d = damageOf(f, e, me, w);
                mine[e.pid] = { d, t: f.t };
                return d;
            },
        };
    });
    for (const g of f.ghosts)
        seen.push({
            x: g.x,
            y: g.y,
            reach: ghostReach(me, g, f.t),
            speed: g.speed,
            hp: g.hp,
            stun: g.stun,
            slow: g.slow,
            unseen: true,
            dmgOnMe: () => keptDamage(me.pid, g.pid, f.t),
        });
    return {
        x: at.x,
        y: at.y,
        hp: me.hp,
        hpMax: bot.GetMaxHealth(),
        hull: me.hull,
        speed: me.speed,
        foes: seen,
        mates: f.mates.map(a => {
            const self = a.unit === bot;
            const body = self ? me : a;
            return {
                x: body.x,
                y: body.y,
                reach: (foe: number) => reachMemo(f, body, f.foes[foe]),
                speed: body.speed,
                self,
                dmgOn: (foe: number, w: number) => damageOf(f, body, f.foes[foe], w),
            };
        }),
        // Shared with the frame, not copied: Assess only reads these lists (rule 18's copy guards a reader that writes), and they are rebuilt each frame.
        ours: f.ours,
        theirs: f.theirs,
        fog: f.fog,
        fountain: f.fountain,
        ncr,
        creepDmg,
        towerDmg,
        steady: SafeGather.Steady(bot, f.t),
    };
}

/**
 * The read for this hero standing at `place` instead of where it is (the fight join's spot beside its target), from the same team
 * frame as the logged line. Runs with telemetry off; nothing is logged.
 */
export function At(bot: Unit, place: Vector): Danger {
    return Assess(inputOf(frameOf(bot.GetTeam(), DotaTime()), bot, place));
}

// -------------------------------------------------------------------------------------------------------------- the step

const r1 = (x: number): number => math.floor(x * 10 + 0.5) / 10;
const whole = (x: number): number => math.floor(x + 0.5);
const one = (x: number | undefined): number | undefined => (x === undefined ? undefined : r1(x));

function line(bot: Unit, now: number): void {
    const at = bot.GetLocation();
    if (at === null || at === undefined) return;
    const d = Assess(inputOf(frameOf(bot.GetTeam(), now), bot, at));
    Telemetry.Event("danger", [
        ["pid", bot.GetPlayerID()],
        ["hp", whole(d.hp)],
        ["hpp", d.hpp],
        ["dmg", whole(d.dmg)],
        ["stn", r1(d.stn)],
        ["stm", r1(d.stm)],
        ["slw", r1(d.slw)],
        ["ne", d.ne],
        ["vis", d.vis],
        ["fog", d.fog],
        ["fne", d.fne],
        ["fdmg", whole(d.fdmg)],
        ["ncr", d.ncr],
        ["cdmg", whole(d.cdmg)],
        ["tdmg", whole(d.tdmg)],
        ["sus", whole(d.sus)],
        ["tot", whole(d.tot)],
        ["eta", one(d.eta)],
        ["wt", one(d.wt)],
        ["wf", r1(d.wf)],
        ["wc", r1(d.wc)],
        ["mg", one(d.mg)],
        ["otw", d.otw],
        ["etw", d.etw],
        ["na", d.na],
        ["ottk", one(d.ottk)],
        ["tttk", one(d.tttk)],
        ["cls", d.cls],
    ]);
}

/** The step: one line per living bot hero per `Every` seconds up to `Until`. Reads and logs; nothing is ordered, and a fault is reported and swallowed. */
export function Tick(bot: Unit): void {
    if (!Telemetry.IsEnabled() || Telemetry.Get().Danger !== true) return;
    const now = DotaTime();
    if (now < 0 || now > SETTINGS.Until) return;
    if (!bot.IsBot() || !bot.IsHero() || bot.IsIllusion() || !bot.IsAlive()) return;
    const pid = bot.GetPlayerID();
    const last = lastAt[pid];
    if (last !== undefined && now - last < SETTINGS.Every - 1e-6) return;
    lastAt[pid] = now;
    const [ok, err] = pcall(line, bot, now);
    if (!ok) Telemetry.Failed("DangerRead.Tick", err);
}
