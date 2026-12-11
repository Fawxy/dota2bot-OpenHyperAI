/**
 * The danger read, a shadow (design: the grading plan for danger at a place and a window): for each living bot hero, at its own
 * place, what the enemy heroes that can reach it within `Window` seconds would do to it, how long it is from cover, and how the
 * fight would trade. Logged once a second as `ev=danger`; nothing reads the answer and no decision depends on it. It is graded
 * later against deaths (tools/hlog danger_grade.js).
 *
 * It extends the safe-here pieces rather than repeating them: the damage is `SpellReady.DamageOn`, the tower reach
 * `WorldFacts.TowerReach`. Where each enemy stands comes from a positions provider (`SetPositions`), so a later read that
 * remembers the fog can feed it; the default is every enemy hero in sight and the ones last seen within `SeenWithin`.
 *
 * The team frame (ARCHITECTURE rule 18) is scanned once per team per `DotaTime()` and shared by the team's heroes; the per-hero
 * part, `Assess`, is a pure function over plain numbers.
 *
 * `otw` is a raw field: an allied tower holding the hero discounts nothing in `cls`.
 */
import { Shop, Team, Tower, Unit, UnitType, Vector } from "bots/ts_libs/dota";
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
    /** The largest cast range that counts toward an enemy's reach. judgement. */
    CastCap: 1200,
    /** Within this of our fountain a hero is covered (the fountain's own attack and the base's towers). judgement. */
    FountainReach: 1200,
    /** Cap on a time to kill (s). */
    TtkCap: 30,
    /** Enemies are read this far from the hero. */
    Scan: 1600,
    /** The default positions provider keeps an unseen enemy hero last seen within this long ago (s). */
    SeenWithin: 5,
    /** An unseen enemy's run since its sighting: speed, and the cap on the distance (fog count). */
    FogSpeed: 350,
    FogRunCap: 1200,
    /** Smallest move speed a walk or an arrival is divided by. */
    MinSpeed: 100,
    /** The shortest damage window asked of DamageOn, and the step windows round up to, so a frame shares estimates. */
    MinWindow: 0.5,
};

export interface EnemyPos {
    pid: number;
    at: Vector;
    unit?: Unit;
    seenAgo: number;
}
export type Positions = (this: void, team: number) => EnemyPos[];

const MAX_PLAYER_ID = 23;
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
    hull: number;
    reach: number;
    speed: number;
    hp: number;
    stun: number;
    slow: number;
    /** Its estimated damage on the hero over `w` seconds; asked only for a foe in reach. */
    dmgOnMe(this: void, w: number): number;
}
export interface MateIn {
    x: number;
    y: number;
    hull: number;
    /** Asked only for a mate when some enemy is in reach of the hero (reading a hero's spells is the dear part). */
    reach(this: void): number;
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
    /** Visible enemy hero in the frame, any distance (the read keeps those within `Scan`). */
    foes: FoeIn[];
    mates: MateIn[];
    ours: TowerIn[];
    theirs: TowerIn[];
    fog: FogIn[];
    fountain: { x: number; y: number };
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

/** Seconds until `mover` is in reach of `foe`: the gap beyond its reach and both hulls, at its speed. */
function arrival(mx: number, my: number, mHull: number, mReach: number, mSpeed: number, fx: number, fy: number, fHull: number): number {
    return secs(d2(mx, my, fx, fy) - mReach - mHull - fHull, mSpeed);
}

export function Assess(i: AssessIn): Danger {
    const T = SETTINGS.Window;
    const near: number[] = [];
    const etas: number[] = [];
    let eta: number | undefined;
    for (let k = 0; k < i.foes.length; k++) {
        const f = i.foes[k];
        if (d2(i.x, i.y, f.x, f.y) > SETTINGS.Scan) continue;
        const e = arrival(f.x, f.y, f.hull, f.reach, f.speed, i.x, i.y, i.hull);
        near.push(k);
        etas[k] = e;
        if (eta === undefined || e < eta) eta = e;
    }
    let dmg = 0;
    let stn = 0;
    let stm = 0;
    let slw = 0;
    const inReach: number[] = [];
    for (const k of near) {
        if (etas[k] > T) continue;
        const f = i.foes[k];
        inReach.push(k);
        dmg += f.dmgOnMe(windowOf(etas[k]));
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
            const e = arrival(a.x, a.y, a.hull, a.reach(), a.speed, f.x, f.y, f.hull);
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
    const tttk = dmg > 0 ? math.min(SETTINGS.TtkCap, (i.hp * T) / dmg) : undefined;

    let fog = 0;
    for (const p of i.fog) {
        const run = math.min(SETTINGS.FogSpeed * p.seenAgo, SETTINGS.FogRunCap);
        if (d2(i.x, i.y, p.x, p.y) <= SETTINGS.Scan + run) fog++;
    }
    let cls: Danger["cls"];
    if (dmg >= i.hp) cls = "lethal";
    else if (mg !== undefined && mg < 0) cls = "zone";
    else if (inReach.length > 0) cls = "chip";
    else cls = "safe";
    return {
        hp: i.hp,
        hpp: math.floor((i.hp / math.max(1, i.hpMax)) * 100 + 0.5),
        dmg,
        stn,
        stm,
        slw,
        ne: inReach.length,
        vis: near.length,
        fog,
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
    reach: number;
    stun: number;
    slow: number;
}
interface Frame {
    t: number;
    team: number;
    foes: Foe[];
    mates: Body[];
    ours: TowerIn[];
    theirs: TowerIn[];
    fog: FogIn[];
    fountain: { x: number; y: number };
    /** A mate's reach by pid, read when first asked. */
    reaches: Record<number, number>;
    /** DamageOn by attacker, target and window: one estimate a frame. */
    damage: Record<string, number>;
    /** Times this frame was built, for the test that a team's heroes share one. */
    scans: number;
}

let frames: Record<number, Frame | undefined> = {};
let scans = 0;
const lastAt: Record<number, number | undefined> = {};
let positions: Positions | undefined;

/** Clears the frames and cadence. Called by tests; hooked nowhere in the bot, as AssistOffer's and HarassOffer's are not (a frame is keyed by `DotaTime()` and goes stale on its own). */
export function ResetCache(): void {
    frames = {};
    scans = 0;
    for (const [k] of pairs(lastAt)) lastAt[k as number] = undefined;
}

/** How many team frames were scanned since the last ResetCache. */
export function Scans(): number {
    return scans;
}

/** Replaces where the enemies are taken to be (a later fog memory read); undefined restores the default. */
export function SetPositions(fn: Positions | undefined): void {
    positions = fn;
}

function sane(u: Unit | null | undefined): u is Unit {
    return u !== null && u !== undefined && !u.IsNull() && u.IsAlive();
}

/** Every enemy hero alive and in sight now, plus each alive one out of sight that was last seen within `SeenWithin`. */
function defaultPositions(team: number): EnemyPos[] {
    const out: EnemyPos[] = [];
    const seen: Record<number, boolean> = {};
    for (const u of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!sane(u) || u.IsIllusion() || !u.CanBeSeen() || u.GetTeam() === team) continue;
        const at = u.GetLocation();
        if (at === null || at === undefined) continue;
        seen[u.GetPlayerID()] = true;
        out.push({ pid: u.GetPlayerID(), at, unit: u, seenAgo: 0 });
    }
    const enemy = team === Team.Radiant ? Team.Dire : Team.Radiant;
    for (let pid = 0; pid <= MAX_PLAYER_ID; pid++) {
        if (seen[pid] === true || GetTeamForPlayer(pid) !== enemy || !IsHeroAlive(pid)) continue;
        const info = GetHeroLastSeenInfo(pid)[0];
        if (info === undefined || info.time_since_seen > SETTINGS.SeenWithin) continue;
        out.push({ pid, at: info.location, seenAgo: info.time_since_seen });
    }
    return out;
}

/** The farthest this unit's spells or attack reach: its attack range, or the longest cast range of a spell it can cast now (within `CastCap`). */
function reachOf(u: Unit): number {
    let reach = u.GetAttackRange();
    for (let slot = 0; slot < 6; slot++) {
        const a = u.GetAbilityInSlot(slot);
        if (a === undefined || a === null || a.IsNull() || a.IsHidden() || a.IsPassive() || !a.IsFullyCastable()) continue;
        const r = a.GetCastRange();
        if (type(r) === "number" && r >= 1 && r <= SETTINGS.CastCap && r > reach) reach = r;
    }
    return reach;
}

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
    const fog: FogIn[] = [];
    for (const p of (positions ?? defaultPositions)(team)) {
        if (p.unit === undefined) {
            fog.push({ x: p.at.x, y: p.at.y, seenAgo: p.seenAgo });
            continue;
        }
        const b = bodyOf(p.unit, p.at);
        foes.push({ ...b, reach: reachOf(p.unit), stun: p.unit.GetStunDuration(true), slow: p.unit.GetSlowDuration(true) });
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

function reachMemo(f: Frame, b: Body): number {
    const known = f.reaches[b.pid];
    if (known !== undefined) return known;
    const r = reachOf(b.unit);
    f.reaches[b.pid] = r;
    return r;
}

function damageOf(f: Frame, from: Body, to: Body, w: number): number {
    const key = `${from.pid}:${to.pid}:${w}`;
    const known = f.damage[key];
    if (known !== undefined) return known;
    const d = SpellReady.DamageOn(from.unit, to.unit, w);
    f.damage[key] = d;
    return d;
}

function inputOf(f: Frame, bot: Unit, at: Vector): AssessIn {
    const me: Body = { unit: bot, pid: bot.GetPlayerID(), x: at.x, y: at.y, hull: bot.GetBoundingRadius(), speed: bot.GetCurrentMovementSpeed(), hp: bot.GetHealth() };
    return {
        x: at.x,
        y: at.y,
        hp: me.hp,
        hpMax: bot.GetMaxHealth(),
        hull: me.hull,
        speed: me.speed,
        foes: f.foes.map((e) => ({
            x: e.x,
            y: e.y,
            hull: e.hull,
            reach: e.reach,
            speed: e.speed,
            hp: e.hp,
            stun: e.stun,
            slow: e.slow,
            dmgOnMe: (w: number) => damageOf(f, e, me, w),
        })),
        mates: f.mates.map((a) => {
            const self = a.unit === bot;
            const body = self ? me : a;
            return {
                x: body.x,
                y: body.y,
                hull: body.hull,
                reach: () => reachMemo(f, body),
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
