/**
 * The camp-clear rig's driver (drill `camp-clear`, drill.ts; proposal 2026-12-01-core-takes-the-stack.md s5 steps 1 and 2): a measurement of
 * the clear model (camp_clear.ts) against real clears. A cast hero, released at ready, right-clicks its safe lane's pull camp with the
 * `clearCamp` verb; the model's two paths are logged at release and the clear's own numbers at its end (`ev=camp_clear`).
 * Nothing here runs outside that drill, and nothing is stored in the model: `PlanPaths` reads only. Under drill `camp-price` (slice
 * oha-camp-price) the clear is also priced as the farm loop prices it (camp_price.ts), the hero's factors learned from each clear, and the
 * the farm loop's guard ends a clear whose rest it projects under the farm loop's `LeaveHP` (`end=guard`).
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { Ability, BotMode, Unit, Vector } from "bots/ts_libs/dota";
import * as CampClear from "bots/FunLib/humaniser/camp_clear";
import * as CampPrice from "bots/FunLib/humaniser/camp_price";
import { SETTINGS as TAKE } from "bots/FunLib/humaniser/farm_loop";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import * as Camps from "bots/FunLib/humaniser/camps";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Overrides from "bots/FunLib/humaniser/overrides";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Tasks from "bots/FunLib/humaniser/tasks";
import type { ClearPlan } from "bots/FunLib/humaniser/job_verbs";

export const SETTINGS = {
    /** The hero stands this far from the box centre (the brief; the camp in sight at the day's vision). */
    StandOff: 600,
    /** No lane creep within this of the cast at ready. */
    QuietRange: 1500,
    /** The clear ends when the hero's HP share falls to this (`end=hp`). */
    HPFloor: 0.15,
    /** Seconds from release the clear may take (`end=timeout`). */
    Timeout: 90,
    /** Neutrals this far from the box centre are the camp's, as the model counts them. */
    CampRadius: CampClear.SETTINGS.CampRadius,
    /** The kind `n3k` steps away between attacks (the verb's `step`); `n3w` has the hero's own lane creeps set beside the camp. */
    StepKind: "n3k",
    WaveKind: "n3w",
    /** Own lane creeps within this of the box centre count for `wv0` and `wv1`. */
    WaveRange: 700,
    /** Ability slots read for levels and casts (the hero's four spells, talents and the rest are not). */
    Slots: 6,
    /** The drill that prices, learns and guards each clear as the farm loop does. */
    PriceDrill: "camp-price",
};

type Attacker = Unit & { GetSecondsPerAttack?(): number; GetArmor?(): number };

interface Run {
    rep: number;
    kind: string;
    released: number;
    spawner: Camps.Spawner;
    units: Unit[];
    n0: number;
    paths: CampClear.PlanPaths;
    stacks: number;
    lvl0: number;
    atk: number;
    spa: number;
    arm: number;
    hpMax: number;
    regen: number;
    /** The cast's last GetLastAttackTime (GameTime clock), and when (DotaTime) and at what HP share the first attack of the clear fired. */
    lastAtk: number;
    firstAt?: number;
    hp0?: number;
    hpMin: number;
    hpNow: number;
    /** HP share at the last tick, and the sum of its downward steps since the first attack (regen not netted out). */
    hpPrev: number;
    hpGross: number;
    /** The cast's mana share at release and at the last tick. */
    mp0: number;
    mpNow: number;
    /** Summed HP and max HP of the start set at release, and the ability levels then (`abl`). */
    nhp: number;
    nmx: number;
    abl: string;
    abn: string;
    /** Per ability slot: whether its cooldown was running at the last tick, and its name; casts per slot (a rising cooldown is a cast). */
    cdOn: Record<number, boolean>;
    slotName: Record<number, string>;
    casts: Record<number, number>;
    /** The most neutrals at the camp at once, and the most lane creeps within QuietRange at any frame. */
    maxN: number;
    lanes: number;
    /** The most lane creeps within QuietRange at any frame that the kind did not set: any for n3, n3k and n3s; for n3w the enemy's and its own outside WaveRange of the box centre. */
    strays: number;
    endAt?: number;
    /** From the first attack to the last neutral's death: the hero's HP drops (a neutral hit each), the whole seconds of the clear that held one, the distance it moved, its attacks fired and steps away ordered. */
    hits: number;
    hitSecs: Record<number, boolean>;
    moved: number;
    pos: Vector;
    attacks: number;
    steps: number;
    lh0: number;
    /** Own lane creeps near the camp when the first attack fired (n3w). */
    wv0: number;
    /** DotaTime at which every neutral of the start set was dead: the last one's death, which `secs` ends at when the clear is `cleared`. */
    deadAt?: number;
    end?: string;
    logged: boolean;
    /** Drill camp-price: the farm loop's price at release, the model's answer for the neutrals then, mana at the last frame, the engage's neutrals
     *  alive at the last frame, and the guard's projection when it ended the clear. */
    price?: CampPrice.PlanUsed;
    model?: CampClear.Model;
    mana0: number;
    /** The sum of the mana's drops between frames since release. */
    mpSpent: number;
    aliveN: number;
    guardOut?: number;
}

const runs: Record<number, Run | undefined> = {};

function r1(v: number): number {
    return math.floor(v * 10 + 0.5) / 10;
}

function r2(v: number): number {
    return math.floor(v * 100 + 0.5) / 100;
}

function abilityAt(bot: Unit, slot: number): Ability | undefined {
    const a = bot.GetAbilityInSlot(slot);
    return a === null || a === undefined || a.IsNull() ? undefined : a;
}

/** The ability slots the hero has and shows (`slot:level` pairs: whether a passive is skilled is read here). */
function levels(bot: Unit, names: boolean): string {
    const out: string[] = [];
    for (let i = 0; i < SETTINGS.Slots; i++) {
        const a = abilityAt(bot, i);
        if (a !== undefined && !a.IsHidden()) out.push(`${i}:${names ? a.GetName() : a.GetLevel()}`);
    }
    return out.join(",");
}

function sumHp(units: Unit[], max: boolean): number {
    let t = 0;
    for (const u of units) if (!u.IsNull() && (max || u.IsAlive())) t += max ? u.GetMaxHealth() : u.GetHealth();
    return t;
}

function share(bot: Unit): number {
    return bot.GetHealth() / math.max(bot.GetMaxHealth(), 1);
}

function laneCreeps(bot: Unit): number {
    let n = 0;
    for (const enemy of [true, false]) for (const c of bot.GetNearbyLaneCreeps(SETTINGS.QuietRange, enemy) ?? []) if (c.IsAlive()) n++;
    return n;
}

function strayCreeps(bot: Unit, run: Run): number {
    const c = Camps.BoxCenter(run.spawner);
    let n = 0;
    for (const enemy of [true, false]) {
        for (const u of bot.GetNearbyLaneCreeps(SETTINGS.QuietRange, enemy) ?? []) {
            if (!u.IsAlive()) continue;
            if (!enemy && run.kind === SETTINGS.WaveKind && GetUnitToLocationDistance(u, c) <= SETTINGS.WaveRange) continue;
            n++;
        }
    }
    return n;
}

/** The hero's own lane creeps alive within WaveRange of the camp's box centre. */
function waveAlive(bot: Unit, sp: Camps.Spawner): number {
    const c = Camps.BoxCenter(sp);
    let n = 0;
    for (const u of bot.GetNearbyLaneCreeps(1600, false) ?? []) {
        if (u.IsAlive() && GetUnitToLocationDistance(u, c) <= SETTINGS.WaveRange) n++;
    }
    return n;
}

/** The neutrals counted at the cast's camp, for the wait and ready lines. */
export function Count(bot: Unit): number | undefined {
    const sp = CampRead.SpawnerFor(bot);
    return sp === undefined ? undefined : CampClear.SeenAt(sp);
}

/** The ready check `camp`: the cast's camp shows `n` or `n + 1` neutrals in sight (Radiant's small camp can spawn four) and no lane creep is near the cast. */
export function Ready(bot: Unit, n: number): string | undefined {
    const sp = CampRead.SpawnerFor(bot);
    if (sp === undefined) return "nocamp";
    const seen = CampClear.SeenAt(sp);
    if (seen < n || seen > n + 1) return "camp";
    if (laneCreeps(bot) > 0) return "lane";
    return undefined;
}

/**
 * The side of the box the cast stands on, east for Radiant's camp and west for Dire's: the open side by `tools/map/map.js seen` (a tree
 * line hides the camp from the fountain side: the first run saw none from there, cn 0 in every rep).
 */
const OPEN_SIDE: Record<number, number> = { 2: 1, 3: -1 };

/** `dist` from the camp's box centre on its open side. */
function standOf(sp: Camps.Spawner, team: number, dist: number): Vector | undefined {
    const c = Camps.BoxCenter(sp);
    return Drill.PassableNear(Vector(c.x + (OPEN_SIDE[team] ?? 1) * dist, c.y, c.z));
}

/** Where the cast stands for the rep: `dist` (default StandOff) from the camp's box centre on its open side. */
export function Stand(bot: Unit, dist: number = SETTINGS.StandOff): Vector | undefined {
    const sp = CampRead.SpawnerFor(bot);
    return sp === undefined ? undefined : standOf(sp, bot.GetTeam(), dist);
}

/** The row's own question, asked of the hero's reach: the nearest camp of its side within `MaxDist` that holds one or more on the stored record or in sight. */
function rowCamp(bot: Unit): { idx: number; n: number; vis: boolean } | undefined {
    for (const c of CampRead.InReach(bot.GetLocation(), TAKE.MaxDist)) {
        if (c.spawner.team !== bot.GetTeam()) continue;
        const seen = CampClear.SeenAt(c.spawner);
        const n = math.max(seen, CampRead.Peek(c.spawner).n);
        if (n >= 1) return { idx: c.spawner.idx, n, vis: seen > 0 || CampRead.CampStateOf(c.spawner).vis };
    }
    return undefined;
}

/**
 * Drill farm-loop's ready checks for the cast: it stands `dist` [min, max] from its safe lane's small camp's box centre, has no attack target, no lane
 * creep is within the row's quiet range, and the row's own question holds (`rowCamp`). `fog`: that small camp is also out of sight.
 */
export function FarmReady(bot: Unit, mode: "any" | "fog", dist: [number, number]): string | undefined {
    const sp = CampRead.SpawnerFor(bot);
    if (sp === undefined) return "nocamp";
    const d = GetUnitToLocationDistance(bot, Camps.BoxCenter(sp));
    if (d < dist[0] || d > dist[1]) return "dist";
    if (bot.GetAttackTarget() !== null && bot.GetAttackTarget() !== undefined) return "target";
    for (const enemy of [true, false]) for (const c of bot.GetNearbyLaneCreeps(TAKE.QuietRange, enemy) ?? []) if (c.IsAlive()) return "lane";
    if (rowCamp(bot) === undefined) return "camp";
    if (mode === "fog" && (CampClear.SeenAt(sp) > 0 || CampRead.CampStateOf(sp).vis)) return "insight";
    return undefined;
}

/** The facts drill farm-loop logs on the cast's ready line: the placement, the record of its small camp, the row's `From` and its switch, the row's camp, the level and the items held. */
export function Facts(bot: Unit): { cd?: number; cr?: number; fr: number; sw: number; rci?: number; rcn?: number; rcv?: number; rlv: number; riw: number } {
    const sp = CampRead.SpawnerFor(bot);
    const from = Overrides.Get("FarmFrom");
    const rc = rowCamp(bot);
    return {
        cd: sp !== undefined ? math.floor(GetUnitToLocationDistance(bot, Camps.BoxCenter(sp)) + 0.5) : undefined,
        cr: sp !== undefined ? CampRead.Peek(sp).n : undefined,
        fr: typeof from === "number" ? from : TAKE.From,
        sw: Ours.On("FarmLoop") ? 1 : 0,
        rci: rc?.idx,
        rcn: rc?.n,
        rcv: rc !== undefined ? (rc.vis ? 1 : 0) : undefined,
        rlv: bot.GetLevel(),
        riw: bot.GetNetWorth() - bot.GetGold(),
    };
}

function endOf(r: Lib.Result): string {
    if (r.success) return r.message ?? "ok";
    if (r.reason === "interrupted") return r.message ?? "interrupted";
    if (r.reason === "timeout") return "timeout";
    return r.message !== undefined ? `${r.reason}:${r.message}` : r.reason;
}

function model(run: Run): [string, number | undefined][] {
    const l = run.paths.live;
    return [
        ["mls", l !== undefined ? r1(l.secs) : undefined],
        ["mlh", l !== undefined ? r2(l.hp) : undefined],
        ["mln", run.paths.seen],
        ["mts", r1(run.paths.table.secs)],
        ["mth", r2(run.paths.table.hp)],
        ["stk", run.stacks],
    ];
}

function priceFields(run: Run): [string, string | number | undefined][] {
    const p = run.price;
    const m = run.model;
    if (p === undefined || m === undefined) return [];
    return [
        ["ppsecs", r1(p.secs)],
        ["pphp", r2(p.hp)],
        ["pmsecs", r1(m.secs)],
        ["pmhp", r2(m.hp)],
        ["pmgross", r2(m.gross)],
        ["pfs", r2(p.f.fs)],
        ["pfh", p.f.fh !== undefined ? r2(p.f.fh) : undefined],
        ["pfn", p.f.n],
        ["pfnh", p.f.nh],
        ["pcset", p.f.set],
        ["pbase", p.base],
    ];
}

/** Drill camp-price: what the clear taught the hero's factors, on the result line. */
function learnFields(bot: Unit, run: Run, secs: number | undefined): [string, string | number | undefined][] {
    const m = run.model;
    if (m === undefined || secs === undefined || run.hp0 === undefined || m.pool <= 0) return [];
    const share = (m.pool - CampClear.PoolOf(run.units)) / m.pool;
    const gross = math.max(0, run.hp0 - run.hpNow) + (bot.GetHealthRegen() * secs) / math.max(run.hpMax, 1);
    const spend = run.mpSpent;
    const ended = run.end === "cleared" || run.end === "guard" || run.end === "hp" || run.end === "timeout";
    const taught = ended && run.maxN <= m.n;
    const l = taught ? CampPrice.Learn(bot.GetPlayerID(), { type: run.spawner.type, msecs: m.secs, mgross: m.gross, secs, gross, share, spend }) : undefined;
    return [
        ["kshare", r2(share)],
        ["gross", r2(gross)],
        ["spend", math.floor(spend + 0.5)],
        ["cfs", l !== undefined ? r2(l.fs) : undefined],
        ["cfh", l !== undefined ? r2(l.fh) : undefined],
        ["gproj", run.guardOut !== undefined ? r2(run.guardOut) : undefined],
    ];
}

/** Drill camp-price: the farm loop's guard at a death among the release's neutrals (farm_loop.ts `guardAtDeath`). */
function guardAtDeath(bot: Unit, run: Run, hp: number): void {
    if (run.model === undefined || run.hp0 === undefined) return;
    let alive = 0;
    for (const u of run.units) if (!u.IsNull() && u.IsAlive()) alive++;
    const died = alive < run.aliveN;
    run.aliveN = alive;
    if (!died || alive === 0) return;
    const left = CampClear.PoolOf(run.units);
    const rest = CampPrice.RestCost(run.hp0 - hp, run.model.pool - left, left);
    if (rest === undefined || hp - rest >= TAKE.LeaveHP) return;
    run.guardOut = rest;
    finish(run, "guard");
    Tasks.Cancel(bot, "cancelled", "guard");
}

function line(bot: Unit, run: Run, ph: string, extra: [string, string | number | undefined][]): void {
    // Untyped: the fields are spread from `model` and the caller; every key is declared under `camp_clear` in events.ts.
    Telemetry.EventUntyped("camp_clear", [
        ["ph", ph],
        ["pid", bot.GetPlayerID()],
        ["team", bot.GetTeam()],
        ["hero", string.gsub(bot.GetUnitName(), "^npc_dota_hero_", "")[0]],
        ["rep", run.rep],
        ["kind", run.kind],
        ["lvl", run.lvl0],
        ["cidx", run.spawner.idx],
        ["ctype", run.spawner.type],
        ["n0", run.n0],
        ...model(run),
        ["atk", r1(run.atk)],
        ["spa", r2(run.spa)],
        ["arm", r1(run.arm)],
        ["mhp", math.floor(run.hpMax + 0.5)],
        ["regen", r2(run.regen)],
        ["nhp", math.floor(run.nhp + 0.5)],
        ["nmx", math.floor(run.nmx + 0.5)],
        ["abl", run.abl],
        ["abn", run.abn],
        ["mp0", r2(run.mp0)],
        ...(ph === "start" ? priceFields(run) : []),
        ...extra,
    ]);
}

function noteDead(run: Run): void {
    if (run.deadAt !== undefined) return;
    for (const u of run.units) if (!u.IsNull() && u.IsAlive()) return;
    run.deadAt = DotaTime();
}

function finish(run: Run, end: string): void {
    if (run.end !== undefined) return;
    run.end = end;
    run.endAt = DotaTime();
}

function countKeys(t: Record<number, boolean>): number {
    let n = 0;
    for (const _ in t) n++;
    return n;
}

function result(bot: Unit, run: Run): void {
    run.logged = true;
    let killed = 0;
    for (const u of run.units) if (u.IsNull() || !u.IsAlive()) killed++;
    noteDead(run);
    const stop = run.end === "cleared" && run.deadAt !== undefined ? run.deadAt : run.endAt!;
    const secs = run.firstAt !== undefined ? stop - run.firstAt : undefined;
    let casts = 0;
    const names: string[] = [];
    for (let i = 0; i < SETTINGS.Slots; i++) {
        const n = run.casts[i];
        if (n === undefined) continue;
        casts += n;
        names.push(`${run.slotName[i] ?? i}:${n}`);
    }
    line(bot, run, "result", [
        ["end", run.end],
        ["secs", secs !== undefined ? r1(secs) : undefined],
        ["lead", run.firstAt !== undefined ? r1(run.firstAt - run.released) : undefined],
        ["hpl", run.hp0 !== undefined ? r2(math.max(0, run.hp0 - run.hpNow)) : undefined],
        ["hp0", run.hp0 !== undefined ? r2(run.hp0) : undefined],
        ["hpmin", r2(run.hpMin)],
        ["killed", killed],
        ["maxn", run.maxN],
        ["lanes", run.lanes],
        ["strays", run.strays],
        ["lvl1", bot.GetLevel()],
        ["tdead", run.deadAt !== undefined ? r1(run.deadAt - run.released) : undefined],
        ["tend", r1(run.endAt! - run.released)],
        ["nhp1", math.floor(sumHp(run.units, false) + 0.5)],
        ["hpg", run.hp0 !== undefined ? r2(run.hpGross) : undefined],
        ["mp1", r2(run.mpNow)],
        ["casts", casts],
        ["cl", names.join(",")],
        ["wv0", run.kind === SETTINGS.WaveKind ? run.wv0 : undefined],
        ["nh", run.firstAt !== undefined ? run.hits : undefined],
        ["hsec", run.firstAt !== undefined ? countKeys(run.hitSecs) : undefined],
        ["hshare", run.firstAt !== undefined && secs !== undefined ? r2(countKeys(run.hitSecs) / math.max(1, math.ceil(secs))) : undefined],
        ["mov", run.firstAt !== undefined ? math.floor(run.moved + 0.5) : undefined],
        ["na", run.firstAt !== undefined ? run.attacks : undefined],
        ["stp", run.steps],
        ["lh", bot.GetLastHits() - run.lh0],
        ["wv1", run.kind === SETTINGS.WaveKind ? waveAlive(bot, run.spawner) : undefined],
        ...learnFields(bot, run, secs),
    ]);
}

function* body(bot: Unit, spawner: Camps.Spawner, run: Run): Lib.TaskBody {
    const plan: ClearPlan = {
        at: Camps.BoxCenter(spawner),
        deadline: DotaTime() + SETTINGS.Timeout,
        step: run.kind === SETTINGS.StepKind,
        onStep: () => run.steps++,
    };
    return yield* Tasks.Jobs()!.clearCamp(bot as unknown as Lib.TaskUnit, plan);
}

/** Ready passed: the model for this hero and camp, then the clear. */
export function Release(bot: Unit, rep: number, kind: string): void {
    const sp = CampRead.SpawnerFor(bot);
    if (sp === undefined) return;
    const units = CampClear.UnitsAt(sp);
    const sets = CampRead.SETTINGS.SetSize[sp.type];
    const stacks = math.max(0, units.length / sets - 1);
    const a = bot as Attacker;
    const hp = share(bot);
    const run: Run = {
        rep,
        kind,
        released: DotaTime(),
        spawner: sp,
        units,
        n0: units.length,
        paths: CampClear.PlanPaths(bot, sp, stacks),
        stacks,
        lvl0: bot.GetLevel(),
        atk: bot.GetAttackDamage(),
        spa: a.GetSecondsPerAttack?.() ?? 0,
        arm: a.GetArmor?.() ?? 0,
        hpMax: bot.GetMaxHealth(),
        regen: bot.GetHealthRegen(),
        lastAtk: bot.GetLastAttackTime(),
        hpMin: hp,
        hpNow: hp,
        hpPrev: hp,
        hpGross: 0,
        mp0: Drill.MpShare(bot),
        mpNow: Drill.MpShare(bot),
        nhp: sumHp(units, false),
        nmx: sumHp(units, true),
        abl: levels(bot, false),
        abn: levels(bot, true),
        cdOn: {},
        slotName: {},
        casts: {},
        maxN: units.length,
        lanes: laneCreeps(bot),
        strays: 0,
        hits: 0,
        hitSecs: {},
        moved: 0,
        pos: bot.GetLocation(),
        attacks: 0,
        steps: 0,
        lh0: bot.GetLastHits(),
        wv0: 0,
        logged: false,
        mana0: bot.GetMana(),
        mpSpent: 0,
        aliveN: units.length,
    };
    if (Drill.Name() === SETTINGS.PriceDrill) {
        run.model = CampClear.EngageRead(bot, sp).model;
        run.price = CampPrice.PlanFor(bot, sp, units.length, stacks);
    }
    // A cooldown already running at release is not a cast of the clear.
    for (let i = 0; i < SETTINGS.Slots; i++) run.cdOn[i] = (abilityAt(bot, i)?.GetCooldownTimeRemaining() ?? 0) > 0;
    runs[bot.GetPlayerID()] = run;
    line(bot, run, "start", [["hp", r2(hp)]]);
    const ok = Tasks.Start(
        bot,
        {
            name: "campclear",
            host: BotMode.Farm,
            // The cast's only mode is farm (the idle hold): nothing else may take the task off it, and a stalled frame is the game's.
            preemptAfter: 5,
            stallAfter: 5,
            // Under drill camp-price the floor is the farm loop's own `hp` end.
            guard: () => (share(bot) <= (run.model !== undefined ? TAKE.LeaveHP : SETTINGS.HPFloor) ? "hp" : undefined),
            onEnd: (r) => finish(run, endOf(r)),
        },
        () => body(bot, sp, run)
    );
    if (!ok) finish(run, "refused");
}

/** A cooldown that starts running between two frames is one cast of that slot (abilities without a cooldown are not seen). */
function noteCasts(bot: Unit, run: Run): void {
    for (let i = 0; i < SETTINGS.Slots; i++) {
        const a = abilityAt(bot, i);
        const on = a !== undefined && a.GetCooldownTimeRemaining() > 0;
        if (on && run.cdOn[i] !== true) {
            run.casts[i] = (run.casts[i] ?? 0) + 1;
            run.slotName[i] = a!.GetName();
        }
        run.cdOn[i] = on;
    }
}

/** Every frame: the run's tracking, and its end when its rep does (the verb cancelled, the result logged once). */
export function Tick(bot: Unit, rep: number): void {
    const run = runs[bot.GetPlayerID()];
    if (run === undefined || run.logged) return;
    if (run.end === undefined) noteDead(run);
    if (run.end === undefined) {
        // The label is set first: the cancel's own onEnd would log `cancelled:<why>`, and `finish` keeps the first.
        const why = rep !== run.rep ? "rep_end" : !bot.IsAlive() ? "dead" : undefined;
        if (why !== undefined) {
            finish(run, why);
            Tasks.Cancel(bot, "cancelled", why);
        }
    }
    if (run.end === undefined) {
        const hp = share(bot);
        run.hpNow = hp;
        run.hpMin = math.min(run.hpMin, hp);
        run.mpNow = Drill.MpShare(bot);
        const mana = bot.GetMana();
        run.mpSpent += math.max(0, run.mana0 - mana);
        run.mana0 = mana;
        const at = bot.GetLastAttackTime();
        const here = bot.GetLocation();
        if (run.firstAt !== undefined) guardAtDeath(bot, run, hp);
        if (run.end !== undefined) return;
        if (run.firstAt === undefined && at > run.lastAtk) {
            run.firstAt = DotaTime();
            run.hp0 = hp;
            // The wave is set when the hero's attack order is given (rig_wave_arm): counted at the first attack's fire.
            run.wv0 = waveAlive(bot, run.spawner);
        } else if (run.firstAt !== undefined) {
            run.hpGross += math.max(0, run.hpPrev - hp);
            if (run.deadAt === undefined) {
                run.moved += math.sqrt((here.x - run.pos.x) ** 2 + (here.y - run.pos.y) ** 2);
                // A drop of more than half a hit-point between frames is a neutral's hit: regen only raises HP.
                if ((run.hpPrev - hp) * run.hpMax > 0.5) {
                    run.hits++;
                    run.hitSecs[math.floor(DotaTime() - run.firstAt)] = true;
                }
            }
        }
        if (run.firstAt !== undefined && at > run.lastAtk) {
            run.attacks++;
            Telemetry.EventUntyped("camp_clear", [
                ["ph", "atk"],
                ["pid", bot.GetPlayerID()],
                ["rep", run.rep],
                ["kind", run.kind],
                ["rt", r2(DotaTime() - run.released)],
                ["px", math.floor(here.x)],
                ["py", math.floor(here.y)],
                ["hp", r2(hp)],
            ]);
        }
        run.pos = here;
        run.hpPrev = hp;
        noteCasts(bot, run);
        run.lastAtk = at;
        run.maxN = math.max(run.maxN, CampClear.UnitsAt(run.spawner).length);
        run.lanes = math.max(run.lanes, laneCreeps(bot));
        run.strays = math.max(run.strays, strayCreeps(bot, run));
        return;
    }
    result(bot, run);
}

/** The host's Think: the verb's step while it runs, then the walk to the fountain (the measurement is over; nothing retreats during it). False for no run this rep. */
export function Step(bot: Unit, rep: number): boolean {
    const run = runs[bot.GetPlayerID()];
    if (run === undefined || run.rep !== rep) return false;
    if (run.end === undefined) {
        Tasks.Step(bot, BotMode.Farm);
        return true;
    }
    const [x, y, z] = Drill.FOUNTAIN[bot.GetTeam()];
    bot.Action_MoveToLocation(Vector(x, y, z));
    return true;
}
