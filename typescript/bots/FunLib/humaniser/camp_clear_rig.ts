/**
 * The camp-clear rig's driver (drill `camp-clear`, drill.ts; proposal 2026-12-01-core-takes-the-stack.md s5 steps 1 and 2): a measurement of
 * the clear model (camp_clear.ts) against real clears. A cast hero, released at ready, right-clicks its safe lane's pull camp with the
 * `clearCamp` verb; the model's two paths are logged at release and the clear's own numbers at its end (`ev=camp_clear`).
 * Nothing here runs outside that drill, and nothing is stored in the model: `PlanPaths` reads only.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit, UnitType, Vector } from "bots/ts_libs/dota";
import * as CampClear from "bots/FunLib/humaniser/camp_clear";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import * as Camps from "bots/FunLib/humaniser/camps";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Tasks from "bots/FunLib/humaniser/tasks";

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
};

const FOUNTAIN: Record<number, [number, number, number]> = { 2: [-6619, -6336, 384], 3: [6624, 6368, 392] };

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
    /** The most neutrals at the camp at once, and the most lane creeps within QuietRange at any frame. */
    maxN: number;
    lanes: number;
    endAt?: number;
    end?: string;
    logged: boolean;
}

const runs: Record<number, Run | undefined> = {};

function r1(v: number): number {
    return math.floor(v * 10 + 0.5) / 10;
}

function r2(v: number): number {
    return math.floor(v * 100 + 0.5) / 100;
}

function share(bot: Unit): number {
    return bot.GetHealth() / math.max(bot.GetMaxHealth(), 1);
}

function laneCreeps(bot: Unit): number {
    let n = 0;
    for (const enemy of [true, false]) for (const c of bot.GetNearbyLaneCreeps(SETTINGS.QuietRange, enemy) ?? []) if (c.IsAlive()) n++;
    return n;
}

function aliveAt(spawner: Camps.Spawner): Unit[] {
    const centre = Camps.BoxCenter(spawner);
    const out: Unit[] = [];
    for (const u of GetUnitList(UnitType.NeutralCreeps) ?? []) {
        if (u === null || u === undefined || u.IsNull() || !u.IsAlive()) continue;
        const at = u.GetLocation();
        if (at === null || at === undefined) continue;
        if (math.sqrt((at.x - centre.x) ** 2 + (at.y - centre.y) ** 2) <= SETTINGS.CampRadius) out.push(u);
    }
    return out;
}

/** The neutrals counted at the cast's camp, for the wait and ready lines. */
export function Count(bot: Unit): number | undefined {
    const sp = CampRead.SpawnerFor(bot);
    return sp === undefined ? undefined : CampClear.SeenAt(sp);
}

/** The ready check `camp`: the cast's camp shows `n` neutrals in sight and no lane creep is near the cast. */
export function Ready(bot: Unit, n: number): string | undefined {
    const sp = CampRead.SpawnerFor(bot);
    if (sp === undefined) return "nocamp";
    if (CampClear.SeenAt(sp) !== n) return "camp";
    if (laneCreeps(bot) > 0) return "lane";
    return undefined;
}

/**
 * The side of the box the cast stands on, east for Radiant's camp and west for Dire's: the open side by `tools/map/map.js seen` (a tree
 * line hides the camp from the fountain side: the first run saw none from there, cn 0 in every rep).
 */
const OPEN_SIDE: Record<number, number> = { 2: 1, 3: -1 };

/** Where the cast stands for the rep: StandOff from the camp's box centre on its open side. */
export function Stand(bot: Unit): Vector | undefined {
    const sp = CampRead.SpawnerFor(bot);
    if (sp === undefined) return undefined;
    const c = Camps.BoxCenter(sp);
    return Drill.PassableNear(Vector(c.x + (OPEN_SIDE[bot.GetTeam()] ?? 1) * SETTINGS.StandOff, c.y, c.z));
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
        ...extra,
    ]);
}

function finish(run: Run, end: string): void {
    if (run.end !== undefined) return;
    run.end = end;
    run.endAt = DotaTime();
}

function result(bot: Unit, run: Run): void {
    run.logged = true;
    let killed = 0;
    for (const u of run.units) if (u.IsNull() || !u.IsAlive()) killed++;
    const secs = run.firstAt !== undefined ? run.endAt! - run.firstAt : undefined;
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
        ["lvl1", bot.GetLevel()],
    ]);
}

function* body(bot: Unit, spawner: Camps.Spawner): Lib.TaskBody {
    const plan = { at: Camps.BoxCenter(spawner), deadline: DotaTime() + SETTINGS.Timeout };
    return yield* Tasks.Jobs()!.clearCamp(bot as unknown as Lib.TaskUnit, plan);
}

/** Ready passed: the model for this hero and camp, then the clear. */
export function Release(bot: Unit, rep: number, kind: string, _end: number): void {
    const sp = CampRead.SpawnerFor(bot);
    if (sp === undefined) return;
    const units = aliveAt(sp);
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
        maxN: units.length,
        lanes: laneCreeps(bot),
        logged: false,
    };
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
            guard: () => (share(bot) <= SETTINGS.HPFloor ? "hp" : undefined),
            onEnd: (r) => finish(run, endOf(r)),
        },
        () => body(bot, sp)
    );
    if (!ok) finish(run, "refused");
}

/** Every frame: the run's tracking, and its end when its rep does (the verb cancelled, the result logged once). */
export function Tick(bot: Unit, rep: number): void {
    const run = runs[bot.GetPlayerID()];
    if (run === undefined || run.logged) return;
    if (run.end === undefined) {
        if (rep !== run.rep) {
            Tasks.Cancel(bot, "cancelled", "rep_end");
            finish(run, "rep_end");
        } else if (!bot.IsAlive()) {
            Tasks.Cancel(bot, "cancelled", "dead");
            finish(run, "dead");
        }
    }
    if (run.end === undefined) {
        const hp = share(bot);
        run.hpNow = hp;
        run.hpMin = math.min(run.hpMin, hp);
        const at = bot.GetLastAttackTime();
        if (run.firstAt === undefined && at > run.lastAtk) {
            run.firstAt = DotaTime();
            run.hp0 = hp;
        }
        run.lastAtk = at;
        run.maxN = math.max(run.maxN, aliveAt(run.spawner).length);
        run.lanes = math.max(run.lanes, laneCreeps(bot));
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
    const [x, y, z] = FOUNTAIN[bot.GetTeam()];
    bot.Action_MoveToLocation(Vector(x, y, z));
    return true;
}
