/**
 * Machine-readable telemetry: one "[HEV] t=<DotaTime> ev=<name> k=v ..." line per event, for tools/hlog.
 *
 * Independent of Debug (no overlay needed) and never changes behaviour. Values without spaces are bare,
 * anything else is double-quoted with inner quotes turned into single quotes.
 * State is keyed by player ID so this works whether or not modules are shared between a team's bots.
 * Events emitted from a team-wide context (order posts, pings, commands) repeat once per module instance;
 * tools/hlog de-duplicates them.
 */
import { Barracks, BotMode, GameState, Lane, Rune, Team, Tower, Unit, UnitType, Vector } from "bots/ts_libs/dota";
import * as Camps from "bots/FunLib/humaniser/camps";
import * as Config from "bots/FunLib/humaniser/config";
import * as Chat from "bots/FunLib/humaniser/chat";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as HeroHit from "bots/FunLib/humaniser/hero_hit";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as LaneOffers from "bots/FunLib/humaniser/lane_offers";
import * as LaneRead from "bots/FunLib/humaniser/lane_read";
import * as Utils from "bots/FunLib/utils";
import type { BOT, EVENTS, EventName, UNIT } from "bots/FunLib/humaniser/events";
import * as Runes from "bots/FunLib/humaniser/game_rules";
import * as SpellReady from "bots/FunLib/humaniser/spell_ready";
import { IsHumanPid } from "bots/FunLib/humaniser/human_on";

export const SCHEMA = 2;

// Written by typescript/post-process/build-info.js at build time (git sha, "+dirty" for local changes); a log names the
// build it ran, since the Dota bots symlink can point at any worktree.
const BUILD: string = (() => {
    const [ok, info] = pcall(require, GetScriptDirectory() + "/FunLib/humaniser/build_info");
    return ok && type(info) === "table" && type((info as any).build) === "string" ? (info as any).build : "unknown";
})();

export function Build(): string {
    return BUILD;
}

export const DEFAULTS = {
    Enable: false,
    SnapshotInterval: 1.0,
    MarkAck: true,
    // Runs the humaniser entry points under xpcall and reports errors as ev=lua_error (read once, at load).
    LuaErrors: true,
    // A repeating (where, msg) error is reported again at most this often, with its running count.
    LuaErrorRepeat: 10,
    // ev=creep_death (BACKLOG 1.12, WO-025): enemy lane creep deaths near own heroes are logged until this game time.
    CreepDeathUntil: 720,
    // Perf probe: CPU time per OHA entry point, in our guarded calls and in event printing (ev=perf, ev=perf_top).
    Perf: false,
    PerfInterval: 10,
    // With Perf: every exported function of every humaniser module is timed too (kind `fn`, inclusive, so rows overlap;
    // the timers themselves cost time, so read it for ranking and call counts, not for totals). Rows per window: PerfTop.
    PerfDeep: false,
    PerfTop: 25,
    // ev=cut: a decision's API inputs beside it, so banked moments replay as fixtures (cut.ts; rework step 8).
    Cut: true,
    // The shadow danger read (danger_read.ts, ev=danger): off skips the step.
    Danger: true,
    // The leash shadow's ev=leash lines (leash_shadow.ts): off skips them.
    Leash: true,
};

export type TelemetryConfig = typeof DEFAULTS;

/** What index.ts knows about a bot that this module cannot import without a require cycle. */
export interface BotContext {
    by?: string;
    order?: string;
    competing?: string;
    /** The snapshot's `vd` and `fog` (fog_memory.ts, through index.ts: telemetry cannot import the read, which imports threat). */
    vd?: number;
    fog?: string;
}
export type ContextProvider = (this: void, bot: Unit) => BotContext;

interface StatsUnit {
    GetLastHits(): number;
    GetDenies(): number;
    GetCurrentActionType(): number;
    GetXPNeededToLevel(): number;
}

interface BotState {
    mode?: number;
    modeSince: number;
    snapAt: number;
    lastHits: number;
    denies: number;
    prevTarget?: Unit;
    // Read while the target was live (BACKLOG 0.14): by the frame that sees the last hit it may be a removed entity.
    prevTargetName?: string;
    profileKey?: string;
    markCursor: Record<number, number>;
    ended: boolean;
    // Hero events (BACKLOG 0.6): last frame's modifier and item edges.
    smoked: boolean;
    aegis: boolean;
    // Last logged item layout (`inventorySignature`); undefined until the first snapshot logs one.
    invSig?: string;
    tpFrom?: [number, number, number];
    tpEndAt?: number;
    // mode_laning_generic: whether the bot runs its Lua Think (false: Valve's C++ laning), its last step and when.
    laneThink?: boolean;
    laneStep?: string;
    laneStepAt: number;
    // aba_push PushThink: its exits since the last snapshot, counted per exit.
    pushExits?: Record<string, number>;
}

interface MarkRecord {
    by: number;
    text: string;
    t: number;
    n: number;
}

function merge(defaults: any, overrides: any): any {
    if (overrides === undefined || overrides === null || type(overrides) !== "table") return defaults;
    const result: any = {};
    for (const [k, v] of pairs(defaults)) result[k] = v;
    for (const [k, v] of pairs(overrides)) result[k] = v;
    return result;
}

let cached: TelemetryConfig | undefined;
export function Get(): TelemetryConfig {
    if (cached === undefined) cached = merge(DEFAULTS, (Config.Get() as any).Telemetry) as TelemetryConfig;
    return cached;
}

/** Independent of the humaniser master switch, so an A/B game with the humaniser off still reports. */
export function IsEnabled(): boolean {
    return Get().Enable === true;
}

function formatValue(v: any): string {
    if (type(v) === "number") {
        if (v === math.floor(v) && math.abs(v) < 1e9) return string.format("%d", v);
        return string.format("%.3f", v);
    }
    if (type(v) === "boolean") return v ? "1" : "0";
    const s = tostring(v);
    if (string.find(s, '[%s="]')[0] === undefined && s !== "") return s;
    return `"${string.gsub(string.gsub(s, '"', "'")[0], "[\r\n]", " ")[0]}"`;
}

/** The exact line Event() prints, without printing it. Field order is the caller's. */
export function FormatLine(ev: string, fields: [string, any][]): string {
    const parts: string[] = ["[HEV]", `t=${formatValue(DotaTime())}`, `ev=${ev}`];
    for (const [k, v] of fields) {
        if (v !== undefined && v !== null) parts.push(`${k}=${formatValue(v)}`);
    }
    return parts.join(" ");
}

let sink: ((this: void, line: string) => void) | undefined;
/** Tests capture lines here instead of printing them. */
export function SetSink(fn: ((this: void, line: string) => void) | undefined): void {
    sink = fn;
}

type Kinds = { num: number; str: string; numstr: string; bool: boolean; mixed: number | string };
type Events = typeof EVENTS;
/** One [key, value] pair of event K: only declared keys, each with its declared value type (undefined and null are skipped on print). */
type PairOf<G> = { [F in keyof G]: [F, Kinds[G[F] & keyof Kinds] | undefined | null] }[keyof G];
export type Pair<K extends EventName> = PairOf<Events[K]>;
type UnitPair = PairOf<typeof UNIT>;
type BotPair = PairOf<typeof BOT>;
type LanePair = Extract<UnitPair, ["ln" | "s" | "ld", any]>;
export type Fields<K extends EventName> = Pair<K>[];

interface PerfStat {
    kind: string;
    n: number;
    s: number;
    max: number;
}
let perfClock: ((this: void) => number) | undefined;
let perfProbed = false;
let perfStats: Record<string, PerfStat> = {};
const perfTotal = { entry: 0, ours: 0, log: 0, logN: 0 };
const perfWindow = { at: undefined as number | undefined, clock: 0, real: 0 };
let perfOursDepth = 0;
let perfOuter = "";
const PERF_VM = string.gsub(tostring(perfTotal), "table: ", "")[0];

// Set only inside printAlways: the few lines a release prints with telemetry off.
let forced = false;

/** A lua_error and a !mark's lines print with telemetry off: rare, and what a tester's bug report needs. */
function printAlways<K extends EventName>(ev: K, fields: Fields<K>): void {
    forced = true;
    try {
        Event(ev, fields);
    } finally {
        forced = false;
    }
}

/** For names built at run time (farm_pattern trips, the engine adapter); listed as untyped in tools/hlog/EVENTS.md. */
export function EventUntyped(ev: string, fields: [string, any][]): void {
    if (!IsEnabled() && !forced) return;
    const t0 = perfClock !== undefined ? perfClock() : 0;
    const line = FormatLine(ev, fields);
    if (sink !== undefined) {
        sink(line);
    } else {
        const rawPrint: ((s: string) => void) | undefined = (Utils as any).RawPrint;
        (rawPrint ?? print)(line);
    }
    if (perfClock !== undefined) {
        perfTotal.log += perfClock() - t0;
        perfTotal.logN++;
    }
}

// Perf probe (Telemetry.Perf). Three overlapping totals: `entry` is every OHA entry point (all script time, ours
// included), `ours` the outermost Guard()ed call (nested guards are not timed twice), `log` event formatting and printing.
/**
 * Picks the clock once, at the first Entry(): os.clock when the bot VM has it, else RealTime when it advances inside
 * one call. Logs what it found either way, so one game answers whether script time can be measured at all.
 */
function perfProbe(): void {
    if (perfProbed) return;
    perfProbed = true;
    if (!IsEnabled() || Get().Perf !== true) return;
    const osClock: ((this: void) => number) | undefined = type(os) === "table" && type(os.clock) === "function" ? os.clock : undefined;
    const real: ((this: void) => number) | undefined = type((_G as any).RealTime) === "function" ? (_G as any).RealTime : undefined;
    const r0 = real !== undefined ? real() : 0;
    const c0 = osClock !== undefined ? osClock() : 0;
    let res = 0;
    let spins = 0;
    for (let i = 0; i < 3000000; i++) {
        spins = i;
        if (osClock !== undefined) {
            const d = osClock() - c0;
            if (d > 0 && res === 0) res = d;
            if (d > 0.005) break;
        }
    }
    const realMoved = real !== undefined ? real() - r0 : 0;
    perfClock = osClock ?? (realMoved > 0 ? real : undefined);
    Event("perf_probe", [
        ["vm", PERF_VM],
        ["os_clock", osClock !== undefined ? 1 : 0],
        ["real_time", real !== undefined ? 1 : 0],
        ["res_us", res * 1e6],
        ["spins", spins],
        ["spin_cpu_ms", osClock !== undefined ? (osClock() - c0) * 1000 : undefined],
        ["spin_real_ms", realMoved * 1000],
        ["src", perfClock === undefined ? "none" : osClock !== undefined ? "os.clock" : "RealTime"],
    ]);
}

function perfAdd(kind: "entry" | "ours" | "sub" | "step" | "fn", where: string, t0: number): void {
    const d = perfClock!() - t0;
    let st = perfStats[where];
    if (st === undefined) {
        st = { kind, n: 0, s: 0, max: 0 };
        perfStats[where] = st;
    }
    st.n++;
    st.s += d;
    if (d > st.max) st.max = d;
    if (kind === "entry" || kind === "ours") perfTotal[kind] += d;
}

function perfFlush(): void {
    const now = DotaTime();
    const real: ((this: void) => number) | undefined = (_G as any).RealTime;
    const w = perfWindow;
    if (w.at !== undefined && now - w.at < Get().PerfInterval) return;
    if (w.at !== undefined) {
        const [okPid, pid] = pcall(currentPID);
        Event("perf", [
            ["pid", okPid ? pid : undefined],
            ["vm", PERF_VM],
            ["dt", now - w.at],
            ["cpu_ms", (perfClock!() - w.clock) * 1000],
            ["real_ms", real !== undefined ? (real() - w.real) * 1000 : undefined],
            ["entry_ms", perfTotal.entry * 1000],
            ["ours_ms", perfTotal.ours * 1000],
            ["log_ms", perfTotal.log * 1000],
            ["log_n", perfTotal.logN],
        ]);
        const rows: [string, PerfStat][] = [];
        for (const [where, st] of pairs(perfStats)) rows.push([where, st]);
        table.sort(rows, (a, b) => a[1].s > b[1].s);
        for (let i = 0; i < math.min(rows.length, Get().PerfTop); i++) {
            const [where, st] = rows[i];
            Event("perf_top", [
                ["vm", PERF_VM],
                ["kind", st.kind],
                ["where", where],
                ["n", st.n],
                ["ms", st.s * 1000],
                ["max_ms", st.max * 1000],
            ]);
        }
    }
    perfStats = {};
    perfTotal.entry = 0;
    perfTotal.ours = 0;
    perfTotal.log = 0;
    perfTotal.logN = 0;
    w.at = now;
    w.clock = perfClock!();
    w.real = real !== undefined ? real() : 0;
}

function perfTimedOurs<F extends AnyFn>(where: string, g: F): F {
    if (perfClock === undefined) return g;
    const enter = (): number => {
        perfOursDepth = 1;
        perfOuter = where;
        return perfClock!();
    };
    // Guarded calls made directly from the outermost one, keyed by their caller (kind `sub`, inclusive).
    const subKeys: Record<string, string | undefined> = {};
    const enterSub = (): number => {
        perfOursDepth = 2;
        return perfClock!();
    };
    const doneSub = (t0: number, ...res: any[]): any => {
        perfOursDepth = 1;
        let key = subKeys[perfOuter];
        if (key === undefined) {
            key = `${perfOuter}>${where}`;
            subKeys[perfOuter] = key;
        }
        perfAdd("sub", key, t0);
        return $multi(...res);
    };
    const done = (t0: number, ...res: any[]): any => {
        perfOursDepth = 0;
        perfAdd("ours", where, t0);
        return $multi(...res);
    };
    return ((b1: any, b2: any, b3: any, b4: any, b5: any, b6: any) => {
        if (perfOursDepth === 0) return done(enter(), g(b1, b2, b3, b4, b5, b6));
        if (perfOursDepth === 1) return doneSub(enterSub(), g(b1, b2, b3, b4, b5, b6));
        return g(b1, b2, b3, b4, b5, b6);
    }) as unknown as F;
}

/**
 * Times an unguarded step inside a guarded call when the perf probe is on (kind `step`, inclusive; it overlaps the
 * `ours` and `sub` rows around it). Returns fn unchanged with the probe off. Wrap after the first Guard() or Entry().
 */
export function PerfStep<F extends AnyFn>(where: string, fn: F): F {
    perfProbe();
    if (perfClock === undefined) return fn;
    const done = (t0: number, ...res: any[]): any => {
        perfAdd("step", where, t0);
        return $multi(...res);
    };
    return ((b1: any, b2: any, b3: any, b4: any, b5: any, b6: any) => done(perfClock!(), fn(b1, b2, b3, b4, b5, b6))) as unknown as F;
}

/**
 * Telemetry.PerfDeep: wraps every function a loaded humaniser module exports with a timer (kind `fn`). Callers resolve exports
 * at call time, so calls inside a module are timed too; a function captured by value before this ran is not.
 */
export function PerfDeepInstall(): void {
    if (!GuardsEnabled()) return;
    perfProbe();
    if (perfClock === undefined || Get().PerfDeep !== true) return;
    const done = (where: string, t0: number, ...res: any[]): any => {
        perfAdd("fn", where, t0);
        return $multi(...res);
    };
    for (const [name, mod] of pairs((_G as any).package.loaded as Record<string, any>)) {
        if (type(name) !== "string" || type(mod) !== "table" || string.find(name, "humaniser", 1, true)[0] === undefined) continue;
        const [short] = string.match(name, "([%w_]+)$");
        if (short === "telemetry" || short === "index") continue;
        for (const [k, v] of pairs(mod as Record<string, any>)) {
            if (type(v) !== "function") continue;
            const where = `${short}.${k}`;
            const fn = v as AnyFn;
            mod[k] = (...args: any[]) => done(where, perfClock!(), fn(...args));
        }
    }
}

let deepOn: boolean | undefined;

/**
 * Telemetry.PerfDeep: the clock now, to time a span inside a function (no closure per call, so it fits hot loops); undefined
 * with PerfDeep off. Pair with DeepAdd(where, t0), which adds the span as a `fn` row named `<module>.<fn>:<part>`.
 */
export function DeepT0(): number | undefined {
    if (deepOn === undefined) {
        perfProbe();
        deepOn = perfClock !== undefined && Get().PerfDeep === true && GuardsEnabled();
    }
    return deepOn ? perfClock!() : undefined;
}

export function DeepAdd(where: string, t0: number): void {
    perfAdd("fn", where, t0);
}

/** Typed event: the name and every key must be declared in events.ts. The printed line is exactly what EventUntyped prints. */
export function Event<K extends EventName>(ev: K, fields: Fields<K>): void {
    EventUntyped(ev, fields as [string, any][]);
}

type AnyFn = (this: void, ...args: any[]) => any;

/** Whether index.ts should install Guard() around the humaniser entry points: with telemetry off too, so an error falls back the same way. */
export function GuardsEnabled(): boolean {
    return Get().LuaErrors === true;
}

interface ErrorStat {
    n: number;
    at: number;
}
const MAX_ERROR_KEYS = 64;
const errorStats: Record<string, ErrorStat> = {};
let errorKeys = 0;

function shortTrace(this: void): string | undefined {
    if (type(debug) !== "table" || type(debug.traceback) !== "function") return undefined;
    const frames: string[] = [];
    for (const [line] of string.gmatch(debug.traceback("", 1), "[^\n]+")) {
        const [loc] = string.match(line, "([%w_]+%.lua:%d+)");
        if (loc !== undefined && string.find(loc, "^telemetry%.lua")[0] === undefined) {
            const [fname] = string.match(line, "function '([^']+)'");
            frames.push(fname !== undefined ? `${loc}(${fname})` : loc);
            if (frames.length >= 6) break;
        }
    }
    return frames.length > 0 ? frames.join(" < ") : undefined;
}

function describeError(this: void, err: any): string {
    if (type(err) === "string") return err;
    const [ok, s] = pcall(tostring, err);
    return ok && type(s) === "string" ? (s as string) : `<${type(err)}>`;
}

function currentPID(this: void): number {
    return GetBot().GetPlayerID();
}

function reportError(this: void, where: string, err: any, tb: string | undefined): void {
    let msg = describeError(err);
    if (msg.length > 200) msg = string.sub(msg, 1, 200);
    let key = `${where}|${msg}`;
    if (errorStats[key] === undefined && errorKeys >= MAX_ERROR_KEYS) key = `${where}|*`;
    const now = GameTime();
    let stat = errorStats[key];
    if (stat === undefined) {
        errorKeys++;
        stat = { n: 0, at: -math.huge };
        errorStats[key] = stat;
    }
    stat.n++;
    if (now - stat.at < Get().LuaErrorRepeat) return;
    stat.at = now;
    const [okPid, pid] = pcall(currentPID);
    printAlways("lua_error", [
        ["pid", okPid ? pid : undefined],
        ["where", where],
        ["n", stat.n],
        ["msg", msg],
        ["tb", tb],
    ]);
}

/** A module that runs its own pcall (a shadow that must never change its caller) reports the error here: the same rate-limited ev=lua_error as a guarded call. */
export function Failed(this: void, where: string, err: any): void {
    pcall(reportError, where, err, undefined);
}

/**
 * fn under xpcall. An error is reported (rate-limited per where+msg) and swallowed: the caller gets
 * fallback(...args), which should be what the hook returns with its feature off. Reporting happens after
 * xpcall returns, so a stack overflow (handler cannot run: "error in error handling") is still reported.
 * Up to six arguments, no allocation per call; multiple return values pass through.
 */
export function Guard<F extends AnyFn>(where: string, fn: F, fallback?: AnyFn): F {
    let a1: any, a2: any, a3: any, a4: any, a5: any, a6: any;
    let tb: string | undefined;
    const thunk = (): any => fn(a1, a2, a3, a4, a5, a6);
    const handler = (err: any): any => {
        const [ok, t] = pcall(shortTrace);
        tb = ok ? t : undefined;
        return err;
    };
    const fail = (b1: any, b2: any, b3: any, b4: any, b5: any, b6: any, err: any): any => {
        const trace = tb;
        tb = undefined;
        pcall(reportError, where, err, trace);
        if (fallback !== undefined) return fallback(b1, b2, b3, b4, b5, b6);
        return undefined;
    };
    // res is only spread, so TSTL passes it as Lua varargs without building a table.
    const finish = (b1: any, b2: any, b3: any, b4: any, b5: any, b6: any, ok: boolean, ...res: any[]): any => {
        if (ok) return $multi(...res);
        return fail(b1, b2, b3, b4, b5, b6, ...(res as [any]));
    };
    perfProbe();
    return perfTimedOurs(where, ((b1: any, b2: any, b3: any, b4: any, b5: any, b6: any) => {
        a1 = b1;
        a2 = b2;
        a3 = b3;
        a4 = b4;
        a5 = b5;
        a6 = b6;
        tb = undefined;
        return finish(b1, b2, b3, b4, b5, b6, ...(xpcall(thunk, handler) as unknown as [boolean, any]));
    }) as unknown as F);
}

/**
 * An OHA entry point (mode GetDesire/Think/OnStart/OnEnd, item and ability thinks) under pcall, for H.1. An error is
 * reported as ev=lua_error where=oha.<where> (rate-limited like Guard) and raised again unchanged, so OHA behaves as
 * before. pcall, not xpcall: with no handler a stack overflow keeps its own message ("<file>:<line>: stack overflow")
 * instead of Dota's "error in error handling". Returns fn unchanged when it is nil or guards are off.
 */
export function Entry<F extends AnyFn>(where: string, fn: F | undefined): F | undefined {
    if (fn === undefined || !GuardsEnabled()) return fn;
    const name = `oha.${where}`;
    const fail = (err: any): never => {
        pcall(reportError, name, err, undefined);
        return error(err, 0);
    };
    const finish = (ok: boolean, ...res: any[]): any => {
        if (ok) return $multi(...res);
        return fail(...(res as [any]));
    };
    perfProbe();
    if (perfClock === undefined) return ((...args: any[]) => finish(...(pcall(fn, ...args) as unknown as [boolean, any]))) as unknown as F;
    const timed = (t0: number, ok: boolean, ...res: any[]): any => {
        perfAdd("entry", name, t0);
        perfOursDepth = 0;
        pcall(perfFlush);
        if (ok) return $multi(...res);
        return fail(...(res as [any]));
    };
    return ((...args: any[]) => timed(perfClock!(), ...(pcall(fn, ...args) as unknown as [boolean, any]))) as unknown as F;
}

/** Replaces each named export of a module table with a Guard()ed one. Lua callers resolve exports at call time. */
export function GuardModule(name: string, mod: any, fallbacks: Record<string, AnyFn>): void {
    for (const [k, fallback] of pairs(fallbacks)) {
        if (type(mod[k]) === "function") mod[k] = Guard(`${name}.${k}`, mod[k], fallback);
    }
}

function weakKeys<K extends AnyNotNil, V>(): LuaTable<K, V> {
    return setmetatable(new LuaTable<K, V>(), { __mode: "k" });
}

const states: Record<number, BotState> = {};
function stateFor(pid: number): BotState {
    let s = states[pid];
    if (s === undefined) {
        s = { modeSince: 0, snapAt: -math.huge, lastHits: -1, denies: -1, markCursor: {}, ended: false, smoked: false, aegis: false, laneStepAt: -math.huge };
        states[pid] = s;
    }
    return s;
}

function heroName(unit: Unit): string {
    return string.gsub(unit.GetUnitName(), "npc_dota_hero_", "")[0];
}

/** Called from jmz_func CheckBotIdleState as it would relocate an idle bot; held when our job kept it (both arms). */
export function NoteOhaIdle(bot: Unit, held: boolean): void {
    if (!IsEnabled()) return;
    const front = GetLaneFrontLocation(bot.GetTeam(), bot.GetAssignedLane(), 0);
    Event("oha_idle", [
        ["pid", bot.GetPlayerID()],
        ["mode", bot.GetActiveMode()],
        ["held", held ? 1 : 0],
        ["d", math.floor(GetUnitToLocationDistance(bot, front))],
    ]);
}

/** Once at mode_laning_generic's load: false when the bot's laning is Valve's C++ one (the file defines no Think). */
export function NoteLaneThink(bot: Unit, owned: boolean): void {
    stateFor(bot.GetPlayerID()).laneThink = owned;
}

/** Every frame mode_laning_generic's Think runs: the name of the step that ended it (ev=snap `step`). */
export function NoteLaneStep(bot: Unit, step: string): void {
    const s = stateFor(bot.GetPlayerID());
    s.laneStep = step;
    s.laneStepAt = DotaTime();
}

/** Every PushThink (aba_push): the exit it took (ev=snap `pb`). */
export function NotePushExit(bot: Unit, exit: string): void {
    const s = stateFor(bot.GetPlayerID());
    const n = s.pushExits ?? {};
    n[exit] = (n[exit] ?? 0) + 1;
    s.pushExits = n;
}

/** `pb`: the push exits counted since the previous snapshot, most first; read once, then cleared. */
function pushExitField(bot: Unit): string | undefined {
    const s = stateFor(bot.GetPlayerID());
    const n = s.pushExits;
    if (n === undefined) return undefined;
    s.pushExits = undefined;
    const parts: [string, number][] = [];
    for (const [k, v] of Object.entries(n)) parts.push([k, v]);
    parts.sort((a, b) => (b[1] !== a[1] ? b[1] - a[1] : a[0] < b[0] ? -1 : 1));
    return parts.map(([k, v]) => `${k}:${v}`).join(";");
}

const guardedPushExits = Guard("Telemetry.PushExits", pushExitField, () => undefined);

/** The snapshot's `step`: the last one after `since` (the previous snapshot), `none` if the Think did not run, `valve` if it has none. */
function laneStepField(bot: Unit, since: number): string {
    const s = stateFor(bot.GetPlayerID());
    if (s.laneThink === false) return "valve";
    return s.laneStep !== undefined && s.laneStepAt > since ? s.laneStep : "none";
}

const guardedLaneStep = Guard("Telemetry.LaneStep", laneStepField, () => undefined);

// Marks queued by the chat handler per team; each bot reports its own state for every mark it has not seen.
const marksByTeam: Record<number, MarkRecord[]> = {};
const markCount: Record<number, number> = {};
const subscribedTeams: Record<number, boolean> = {};

/** From Humaniser.Tick once the chat hub is installed, telemetry on or off: !mark and !botlog are read either way. */
export function SubscribeChat(team: number): void {
    if (subscribedTeams[team] === true) return;
    subscribedTeams[team] = true;
    Chat.Subscribe(`telemetry:${team}`, (msg: Chat.ChatMessage) => HandleChat(team, msg));
}

/** Chat hub subscriber for one team. Exported for tests. */
export function HandleChat(team: number, msg: Chat.ChatMessage): void {
    if (!IsHumanPid(msg.pid)) return;
    // A tester's opt-in: this team's VM logs in full from here on (the other team's VM only if it heard the message).
    if (string.find(string.lower(msg.text), "^%s*!botlog%s*$")[0] !== undefined) {
        Get().Enable = true;
        return;
    }
    const [, , rest] = string.find(string.lower(msg.text), "^%s*!mark(.*)$");
    if (rest === undefined || (rest !== "" && string.find(rest as string, "^%s")[0] === undefined)) return;
    const [, , note] = string.find(msg.text, "^%s*!%a+%s*(.-)%s*$");
    const n = (markCount[team] ?? 0) + 1;
    markCount[team] = n;
    if (marksByTeam[team] === undefined) marksByTeam[team] = [];
    marksByTeam[team].push({ by: msg.pid, text: note as string, t: DotaTime(), n });
}

function lowestBotPID(team: number): number | undefined {
    let best: number | undefined;
    for (const pid of GetTeamPlayers(team)) {
        if (IsPlayerBot(pid) && (best === undefined || pid < best)) best = pid;
    }
    return best;
}

function pct(v: number, max: number): number {
    return max > 0 ? math.floor((100 * v) / max + 0.5) : 0;
}

// Lane-front fields (slice 2b, old request H4). Engine lane amounts are in the calling script's team frame (console.9055745679,
// LaneState refresh), so the log carries absolute amounts, 0 at Radiant's ancient, whichever team's script wrote the line.
const LANES: [Lane, "top" | "mid" | "bot"][] = [[Lane.Top, "top"], [Lane.Mid, "mid"], [Lane.Bot, "bot"]];

function absAlong(lane: Lane, loc: Vector): { amount: number; distance: number } {
    const r = GetAmountAlongLane(lane, loc);
    return { amount: Camps.ToTeamAmount(Team.Radiant, r.amount), distance: r.distance };
}

/** The name of the lane nearest a place: `top`, `mid` or `bot`. */
function nearestLane(loc: Vector): string {
    let name = "";
    let best = math.huge;
    for (const [lane, n] of LANES) {
        const dist = GetAmountAlongLane(lane, loc).distance;
        if (dist < best) {
            best = dist;
            name = n;
        }
    }
    return name;
}

/** ln (nearest lane), s (absolute amount along it) and ld (distance from it) for one hero. */
function laneFields(loc: Vector): LanePair[] {
    let best: { amount: number; distance: number } | undefined;
    let name = "";
    for (const [lane, n] of LANES) {
        const r = absAlong(lane, loc);
        if (best === undefined || r.distance < best.distance) {
            best = r;
            name = n;
        }
    }
    return [
        ["ln", name],
        ["s", best!.amount],
        ["ld", math.floor(best!.distance)],
    ];
}

/** One ev=front per team: the team's wave front per lane, absolute amount and map position. */
function trackFront(team: number): void {
    const fields: Fields<"front"> = [["team", team]];
    for (const [lane, n] of LANES) {
        const loc = GetLaneFrontLocation(team, lane, 0);
        fields.push([n, absAlong(lane, loc).amount]);
        fields.push([`${n}x` as const, math.floor(loc.x)]);
        fields.push([`${n}y` as const, math.floor(loc.y)]);
    }
    Event("front", fields);
}

/** The laning stage the lane read serves is over by 12:00; past it the event would only grow the log. */
const LANE_READ_UNTIL = 720;

function r3(v: number | undefined): number | undefined {
    return v === undefined ? undefined : math.floor(v * 1000 + 0.5) / 1000;
}

/** Slice lane-read: one ev=lane_read per lane for the calling script's team, to LANE_READ_UNTIL. */
function trackLaneRead(team: number, now: number): void {
    if (now < 0 || now > LANE_READ_UNTIL) return;
    for (const r of LaneRead.Read(team, now)) {
        Event("lane_read", [
            ["team", team],
            ["lane", r.lane],
            ["adv", r3(r.adv)],
            ["eq", r3(r.eq)],
            ["a", r.near.count],
            ["e", r.enemyNear.count],
            ["ap", math.floor(r.near.power)],
            ["ep", math.floor(r.enemyNear.power)],
            ["of", r3(r.ourFront)],
            ["ef", r3(r.enemyFront)],
            ["ot", r3(r.ourTower)],
            ["et", r3(r.theirTower)],
            ["cyc", math.floor(r.cycleSec * 10) / 10],
            ["cn", r.census.count],
            ["chp", r.census.hp],
            ["cpw", math.floor(r.census.power)],
            ["cl", r3(r.census.lead)],
            ["clx", r.census.leadLoc !== undefined ? math.floor(r.census.leadLoc.x) : undefined],
            ["cly", r.census.leadLoc !== undefined ? math.floor(r.census.leadLoc.y) : undefined],
            ["cnn", r.censusAtEnemy.count],
            ["cnp", math.floor(r.censusAtEnemy.power)],
            ["fx", math.floor(r.frontLoc.x)],
            ["fy", math.floor(r.frontLoc.y)],
            ["dead", r.dead],
            ["ee", LaneRead.FormatEnemies(r.enemies)],
            ["ag", LaneRead.FormatAggro(r.aggro)],
            ["cc", LaneRead.FormatCreeps(r.creeps)],
            ["tw", r.towerTier],
            ["twh", r.towerHp !== undefined ? math.floor(r.towerHp) : undefined],
            ["ec", LaneRead.FormatCreeps(r.enemyCreeps)],
            ["ed", LaneRead.FormatEnemyDistances(r.enemies)],
            ["ns", r.neverSeen.join(";")],
        ]);
    }
}

// Own guards, so a failure reads as where=Telemetry.Lane|Telemetry.Front and drops only these fields or this event.
const guardedLaneFields = Guard("Telemetry.Lane", laneFields, () => []);
const guardedFront = Guard("Telemetry.Front", trackFront);
const guardedLaneRead = Guard("Telemetry.LaneRead", trackLaneRead);

/** `h<pid>` for a real hero, else `u<n>` from `CreepId` (the id an `ev=creep_death` carries as `cid`; towers, neutrals and illusions, whose `GetPlayerID` is their owner's, share the numbering). */
function targetId(target: Unit, name: string): string {
    if (string.find(name, "npc_dota_hero_", 1, true)[0] !== undefined && !target.IsIllusion()) return `h${target.GetPlayerID()}`;
    return `u${CreepId(target)}`;
}

function unitFields(unit: Unit): UnitPair[] {
    const loc = unit.GetLocation();
    const stats = unit as unknown as StatsUnit;
    const target = unit.GetAttackTarget();
    const targetName = target !== null && target !== undefined ? target.GetUnitName() : undefined;
    const fields: UnitPair[] = [
        ["x", math.floor(loc.x)],
        ["y", math.floor(loc.y)],
        ["alive", unit.IsAlive()],
        ["hp", pct(unit.GetHealth(), unit.GetMaxHealth())],
        ["mp", pct(unit.GetMana(), unit.GetMaxMana())],
        ["hpm", math.floor(unit.GetMaxHealth())],
        ["mpm", math.floor(unit.GetMaxMana())],
        ["lvl", unit.GetLevel()],
        ["lh", stats.GetLastHits()],
        ["dn", stats.GetDenies()],
        // Snapshots stop while a bot is dead, so deaths come from the scoreboard, not from alive=0.
        ["kills", GetHeroKills !== undefined ? GetHeroKills(unit.GetPlayerID()) : undefined],
        ["deaths", GetHeroDeaths !== undefined ? GetHeroDeaths(unit.GetPlayerID()) : undefined],
        ["as", GetHeroAssists !== undefined ? GetHeroAssists(unit.GetPlayerID()) : undefined],
        ["tgt", targetName],
        ["tid", target !== null && target !== undefined && targetName !== undefined ? targetId(target, targetName) : undefined],
    ];
    for (const f of guardedLaneFields(loc)) fields.push(f);
    return fields;
}

/** Options are logged up to here: past the laning stage they would only grow the log. */
const OPTIONS_UNTIL = 720;
const ENEMY_RADIUS = 1200;

/**
 * What the bot could do this second, whoever plays its laning: `ol`/`od` offers, attack range, nearest enemy hero.
 * With the snapshot's mode and `tgt` it says what the bot chose against what it had. Reads facts only.
 */
function optionFields(bot: Unit): BotPair[] {
    if (DotaTime() > OPTIONS_UNTIL || !bot.IsAlive()) return [];
    const [ol, od] = LaneOffers.Options(bot as unknown as Parameters<typeof LaneOffers.Options>[0]);
    let nearest: number | undefined;
    for (const h of bot.GetNearbyHeroes(ENEMY_RADIUS, true, BotMode.None) ?? []) {
        if (h.IsAlive()) {
            const d = GetUnitToUnitDistance(bot, h);
            if (nearest === undefined || d < nearest) nearest = d;
        }
    }
    return [
        ["ol", ol],
        ["od", od],
        ["ar", bot.GetAttackRange()],
        ["ed", nearest !== undefined ? math.floor(nearest) : undefined],
    ];
}

const guardedOptionFields = Guard("Telemetry.Options", optionFields, () => []);

/** The API's largest unit search; every attacker that can reach the bot stands inside it. */
const ATTACKER_RADIUS = 1600;

function targeting(bot: Unit, units: Unit[] | undefined): number {
    let n = 0;
    for (const u of units ?? []) {
        if (u.IsAlive() && u.GetAttackTarget() === bot) n++;
    }
    return n;
}

/**
 * Protective aggro: an attack order or attack on an enemy hero draws that hero's lane creeps within 500 of the attacker,
 * whatever the target's distance (docs/reference/specifics/creep-aggro-numbers.md).
 */
const CREEP_AGGRO_RADIUS = 500;
/** Centre-to-centre slack on attack range for two hulls, as the step 3 read's hero-in-range test. */
const RANGE_SLACK = 48;

/**
 * Where the bot stands against the lane creeps, to 12:00 (slice snap-creeps): enemy lane creeps within the aggro radius and
 * within attack range, own lane creeps within the aggro radius, and the distance to the nearest of each side within 1,600
 * (absent if none). `enemy` is the list `damageFields` already fetched. Reads facts only.
 */
function creepFields(bot: Unit, enemy: Unit[] | undefined): BotPair[] {
    if (DotaTime() > OPTIONS_UNTIL) return [];
    const reach = bot.GetAttackRange() + RANGE_SLACK;
    let ce = 0;
    let cr = 0;
    let ced: number | undefined;
    for (const c of enemy ?? []) {
        if (!c.IsAlive()) continue;
        const d = GetUnitToUnitDistance(bot, c);
        if (d <= CREEP_AGGRO_RADIUS) ce++;
        if (d <= reach) cr++;
        if (ced === undefined || d < ced) ced = d;
    }
    let co = 0;
    let cod: number | undefined;
    for (const c of bot.GetNearbyLaneCreeps(ATTACKER_RADIUS, false) ?? []) {
        if (!c.IsAlive()) continue;
        const d = GetUnitToUnitDistance(bot, c);
        if (d <= CREEP_AGGRO_RADIUS) co++;
        if (cod === undefined || d < cod) cod = d;
    }
    return [
        ["ce", ce],
        ["cr", cr],
        ["co", co],
        ["ced", ced !== undefined ? math.floor(ced) : undefined],
        ["cod", cod !== undefined ? math.floor(cod) : undefined],
    ];
}

const guardedCreepFields = Guard("Telemetry.CreepsNear", creepFields, () => []);

/**
 * Who is hurting the bot this second, all game (view `hp_loss`): raw HP, the API's damaged-in-the-last-second flags by source
 * and the units whose attack target is the bot, by kind. Reads facts only.
 */
function damageFields(bot: Unit): BotPair[] {
    if (!bot.IsAlive()) return [];
    const enemyCreeps = bot.GetNearbyLaneCreeps(ATTACKER_RADIUS, true);
    const fields: BotPair[] = [
        ["hv", math.floor(bot.GetHealth())],
        ["hit", bot.WasRecentlyDamagedByAnyHero(1)],
        ["hite", HeroHit.By(bot, 1)],
        ["hc", bot.WasRecentlyDamagedByCreep(1)],
        ["ht", bot.WasRecentlyDamagedByTower(1)],
        ["ah", targeting(bot, bot.GetNearbyHeroes(ATTACKER_RADIUS, true, BotMode.None))],
        ["ac", targeting(bot, enemyCreeps)],
        ["an", targeting(bot, bot.GetNearbyNeutralCreeps(ATTACKER_RADIUS, true))],
        ["at", targeting(bot, bot.GetNearbyTowers(ATTACKER_RADIUS, true))],
    ];
    for (const f of guardedCreepFields(bot, enemyCreeps)) fields.push(f);
    return fields;
}

SpellReady.SetAddedLogger((pid, ab, st, key, val, lvl, own) => {
    Event("burst_add", [["pid", pid], ["ab", ab], ["st", st], ["key", key], ["val", val], ["lvl", lvl], ["own", own]]);
});

const guardedDamageFields = Guard("Telemetry.Damage", damageFields, () => []);
// Slice cast-read: the cast read's "ready and unused" (ev=snap rdy).
const guardedReady = Guard("Telemetry.Ready", SpellReady.ReadyList, () => undefined);

function botFields(bot: Unit, ctx: BotContext | undefined, since: number): BotPair[] {
    const fields: BotPair[] = unitFields(bot);
    fields.push(["mode", HDebug.ModeName(bot.GetActiveMode())]);
    fields.push(["d", bot.GetActiveModeDesire()]);
    fields.push(["act", (bot as unknown as StatsUnit).GetCurrentActionType()]);
    fields.push(["gold", bot.GetGold()]);
    fields.push(["nw", bot.GetNetWorth()]);
    fields.push(["xpn", (bot as unknown as StatsUnit).GetXPNeededToLevel()]);
    for (const f of guardedOptionFields(bot)) fields.push(f);
    for (const f of guardedDamageFields(bot)) fields.push(f);
    fields.push(["rdy", guardedReady(bot)]);
    fields.push(["step", guardedLaneStep(bot, since)]);
    fields.push(["pb", guardedPushExits(bot)]);
    if (ctx !== undefined) {
        fields.push(["by", ctx.by]);
        fields.push(["order", ctx.order]);
        fields.push(["vd", ctx.vd]);
        fields.push(["fog", ctx.fog]);
    }
    return fields;
}

/** Slots from the Valve API (docs/BOT_API_REFERENCE.md `GetItemInSlot`): 0-5 main, 6-8 backpack, 9-14 stash, 15 TP, 16 neutral. */
const ITEM_SLOTS = 17;

/** `s<slot>=<name>[:<charges>]` per filled slot, charges only when above 0; empty slots omitted. */
function inventorySignature(bot: Unit): string {
    const parts: string[] = [];
    for (let slot = 0; slot < ITEM_SLOTS; slot++) {
        const item = bot.GetItemInSlot(slot);
        if (item === null || item === undefined) continue;
        const name = string.gsub(item.GetName(), "^item_", "")[0];
        const charges = item.GetCurrentCharges();
        parts.push(charges > 0 ? `s${slot}=${name}:${charges}` : `s${slot}=${name}`);
    }
    return parts.join(" ");
}

/** One `ev=inv` line at the first snapshot and whenever the layout (slot, item or charge count) differs from the last logged. */
function trackInventory(bot: Unit, s: BotState): void {
    const sig = inventorySignature(bot);
    if (sig === s.invSig) return;
    s.invSig = sig;
    Event("inv", [
        ["pid", bot.GetPlayerID()],
        ["items", sig],
    ]);
}

const guardedInventory = Guard("Telemetry.Inventory", trackInventory);

function maybeProfile(bot: Unit, s: BotState): void {
    // pos is the key: positions settle after the first tick (role assignment).
    const key = tostring(LaneConfig.PositionOf(bot));
    if (key === s.profileKey) return;
    s.profileKey = key;
    Event("bot", [
        ["pid", bot.GetPlayerID()],
        ["hero", heroName(bot)],
        ["team", bot.GetTeam()],
        ["schema", SCHEMA],
        ["humaniser", Config.IsEnabled() ? undefined : false],
        ["ally", LaneConfig.IsAllyOfHuman(bot)],
        ["build", BUILD],
        ["pos", LaneConfig.PositionOf(bot)],
        ["ours", Ours.Describe()],
    ]);
}

function trackCounters(unit: Unit, s: BotState, human: boolean): void {
    const stats = unit as unknown as StatsUnit;
    const lh = stats.GetLastHits();
    const dn = stats.GetDenies();
    if (s.lastHits >= 0 && lh > s.lastHits) {
        const current = unit.GetAttackTarget() ?? undefined;
        // Never call into prevTarget here: the engine may have removed the killed creep already.
        const creepName = s.prevTarget !== undefined ? s.prevTargetName : current?.GetUnitName();
        Event("lasthit", [
            ["pid", unit.GetPlayerID()],
            ["human", human],
            ["n", lh - s.lastHits],
            ["creep", creepName],
        ]);
    }
    if (s.denies >= 0 && dn > s.denies)
        Event("deny", [
            ["pid", unit.GetPlayerID()],
            ["human", human],
            ["n", dn - s.denies],
        ]);
    s.lastHits = lh;
    s.denies = dn;
    const target = unit.GetAttackTarget();
    s.prevTarget = target !== null && target !== undefined ? target : undefined;
    s.prevTargetName = s.prevTarget?.GetUnitName();
}

function trackMode(bot: Unit, s: BotState, now: number, provider: ContextProvider | undefined): void {
    const mode = bot.GetActiveMode();
    if (mode === s.mode) return;
    const from = s.mode;
    s.mode = mode;
    const dwell = now - s.modeSince;
    s.modeSince = now;
    if (from === undefined) return;
    const ctx = provider !== undefined ? provider(bot) : undefined;
    Event("mode", [
        ["pid", bot.GetPlayerID()],
        ["from", HDebug.ModeName(from)],
        ["to", HDebug.ModeName(mode)],
        ["d", bot.GetActiveModeDesire()],
        ["dwell", dwell],
        ["by", ctx?.by],
    ]);
}

function reportMarks(bot: Unit, s: BotState, provider: ContextProvider | undefined): void {
    const team = bot.GetTeam();
    const marks = marksByTeam[team];
    if (marks === undefined) return;
    const pid = bot.GetPlayerID();
    const seen = s.markCursor[team] ?? 0;
    for (let i = seen; i < marks.length; i++) {
        const m = marks[i];
        if (pid === lowestBotPID(team)) {
            printAlways("mark", [
                ["n", m.n],
                ["by", m.by],
                ["team", team],
                ["text", m.text],
                ["at", m.t],
            ]);
            if (Get().MarkAck) bot.ActionImmediate_Chat(`mark ${m.n} saved`, false);
        }
        const ctx = provider !== undefined ? provider(bot) : undefined;
        const fields: Fields<"mark_state"> = [
            ["n", m.n],
            ["pid", pid],
            ["hero", heroName(bot)],
        ];
        for (const f of botFields(bot, ctx, s.snapAt)) fields.push(f);
        fields.push(["competing", ctx?.competing]);
        printAlways("mark_state", fields);
    }
    s.markCursor[team] = marks.length;
}

function ancientDown(team: Team): boolean {
    const ancient = GetAncient(team);
    return ancient === undefined || ancient === null || !ancient.IsAlive() || ancient.GetHealth() <= 0;
}

// World and hero events (BACKLOG 0.6, slice 23). The first bot of a team to tick in a frame reports its own team's rune
// pickups, wards and building losses, so a ten-bot game logs each event once per team. Reads only, never an action.
declare function GetRuneStatus(this: void, rune: number): number;
declare function GetRuneSpawnLocation(this: void, rune: number): Vector;
declare function GetRoshanKillTime(this: void): number;
declare const RUNE_STATUS_AVAILABLE: number;

const RUNES = [Rune.Power1, Rune.Power2, Rune.Bounty1, Rune.Bounty2, Rune.Bounty3, Rune.Bounty4];
const TOWER_TIERS: [number, number][] = [
    [Tower.Top1, 1], [Tower.Mid1, 1], [Tower.Bot1, 1],
    [Tower.Top2, 2], [Tower.Mid2, 2], [Tower.Bot2, 2],
    [Tower.Top3, 3], [Tower.Mid3, 3], [Tower.Bot3, 3],
    [Tower.Base1, 4], [Tower.Base2, 4],
];
const BARRACKS = [Barracks.TopMelee, Barracks.TopRanged, Barracks.MidMelee, Barracks.MidRanged, Barracks.BotMelee, Barracks.BotRanged];
/** RUNE_RULES power.first (transitions/runes): power spots hold water runes before it. */
const POWER_FROM = Runes.RUNE_RULES.power.first;
/** judgement: the own hero nearest a rune when it vanishes took it if within pickup range plus a tick of movement. */
const RUNE_TAKER_R = 400;
/**
 * A power spot's unpicked rune despawns on the next 2-minute spawn tick, which read as a pickup by the hero waiting there
 * (rspchk2: every 6:00 "pickup" at t=360.067 was a 4:00 water rune left on the spot). judgement: under the 0.27 s of the
 * fastest real pickup seen after a spawn (rspchk2 game 1).
 */
const RUNE_EXPIRE_FOR = 0.15;
const RUNE_RESPAWN = Runes.RUNE_RULES.power.every;
/** judgement: ward cast range 500 plus movement since the cast. */
const WARD_OWNER_R = 800;
/** Rune status is stale across 0:00 (b23 gate logs: every spot "taken" at t = 0.2), so tracking starts after this. */
const RUNES_FROM = 1;
/** A teleport's landing spot is read this long after its modifier ends. */
const TP_SETTLE = 0.1;

interface RuneSeen {
    up: boolean;
    loc: Vector;
}

interface WorldState {
    runes: Record<number, RuneSeen>;
    wards: LuaTable<Unit, boolean>;
    buildings: Record<string, boolean>;
    // Each own tower's HP at its last tower_hp line.
    towerHp: Record<number, number>;
    roshanAt?: number;
    slowAt: number;
}
const worlds: Record<number, WorldState> = {};

// Last frame each per-team job ran. Dota runs no script for a dead bot, so a fixed logger (lowest PID) would hold the team's
// events until it respawns (review 2026-10-28 finding 1); a team's bots share this module (lane_eq: once per team and cycle).
const teamJobAt: Record<string, number> = {};
function firstThisFrame(job: string, team: number, now: number): boolean {
    const key = `${job}${team}`;
    if (teamJobAt[key] === now) return false;
    teamJobAt[key] = now;
    return true;
}

// The calling bot's team (GetTeamMember is per script team), members 1..5: GetTeamPlayers is empty for a bot-only team
// in practice mode, and bounding the loop by it logged no ev=creep_death or rune pickup there (debt getteamplayers-bound).
function teamHeroes(): Unit[] {
    const heroes: Unit[] = [];
    for (let i = 1; i <= 5; i++) {
        const m = GetTeamMember(i);
        if (m !== null && m !== undefined && m.IsAlive()) heroes.push(m);
    }
    return heroes;
}

function nearest(units: Unit[], loc: Vector): LuaMultiReturn<[Unit | undefined, number]> {
    let best: Unit | undefined;
    let bestD = math.huge;
    for (const u of units) {
        const d = GetUnitToLocationDistance(u, loc);
        if (d < bestD) {
            best = u;
            bestD = d;
        }
    }
    return $multi(best, bestD);
}

function trackRunes(team: number, w: WorldState, now: number): void {
    if (now < RUNES_FROM) return;
    for (const r of RUNES) {
        const seen = w.runes[r];
        if (GetRuneStatus(r) === RUNE_STATUS_AVAILABLE) {
            if (seen === undefined || !seen.up) w.runes[r] = { up: true, loc: GetRuneSpawnLocation(r) };
            continue;
        }
        if (seen === undefined || !seen.up) continue;
        // Gone or out of sight. Without an own hero next to it, either the enemy took it (their logger reports it) or fog.
        seen.up = false;
        if ((r === Rune.Power1 || r === Rune.Power2) && now >= RUNE_RESPAWN && now % RUNE_RESPAWN < RUNE_EXPIRE_FOR) continue;
        const [taker, d] = nearest(teamHeroes(), seen.loc);
        if (taker === undefined || d > RUNE_TAKER_R) continue;
        const [, enemyD] = nearest(GetUnitList(UnitType.EnemyHeroes), seen.loc);
        if (enemyD < d) continue;
        const power = r === Rune.Power1 || r === Rune.Power2;
        Event("rune_pickup", [
            ["pid", taker.GetPlayerID()],
            ["team", team],
            ["rune", r],
            ["kind", power ? (now < POWER_FROM ? "water" : "power") : "bounty"],
            ["x", math.floor(seen.loc.x)],
            ["y", math.floor(seen.loc.y)],
        ]);
    }
}

function trackWards(team: number, w: WorldState): void {
    for (const ward of GetUnitList(UnitType.AlliedWards)) {
        if (w.wards.get(ward) === true) continue;
        w.wards.set(ward, true);
        const name = ward.GetUnitName();
        const kind = string.find(name, "observer")[0] !== undefined ? "obs" : string.find(name, "sentry")[0] !== undefined ? "sentry" : undefined;
        // Hero summons in the ward list (serpent wards and the like) answer no KR.
        if (kind === undefined) continue;
        const loc = ward.GetLocation();
        const [owner, d] = nearest(teamHeroes(), loc);
        Event("ward_place", [
            ["pid", owner !== undefined && d <= WARD_OWNER_R ? owner.GetPlayerID() : undefined],
            ["team", team],
            ["kind", kind],
            ["x", math.floor(loc.x)],
            ["y", math.floor(loc.y)],
        ]);
    }
}

function trackBuilding(team: number, w: WorldState, kind: string, id: number, u: Unit | null, tier?: number): void {
    const key = `${kind}${id}`;
    const alive = u !== null && u !== undefined && u.IsAlive();
    const known = w.buildings[key];
    w.buildings[key] = alive;
    if (known === true && !alive)
        Event("building_fall", [
            ["team", team],
            ["kind", kind],
            ["id", id],
            ["tier", tier],
        ]);
}

/** One tower_hp line for an own tower at its first read (the baseline) and whenever its HP changes; 0 once when it falls. */
function trackTowerHp(team: number, w: WorldState, id: number, u: Unit | null): void {
    const alive = u !== null && u !== undefined && u.IsAlive();
    const hp = alive ? u!.GetHealth() : 0;
    const last = w.towerHp[id];
    if (last === hp || (last === undefined && !alive)) return;
    w.towerHp[id] = hp;
    Event("tower_hp", [["team", team], ["id", id], ["hp", hp], ["mx", alive ? u!.GetMaxHealth() : undefined]]);
}

const worldFactSeen: Record<string, boolean> = {};
/** Slice world-facts probe: each fact's live value beside the constant, once per fact and team per game; the first fallback of a fact is logged too. */
function trackWorldFacts(this: void, team: number, bot: Unit): void {
    const lc = LaneConfig.Settings();
    const rows = WorldFacts.Probe(bot, {
        tower: lc.Thresholds.EnemyTowerRange,
        towerRange: 700,
        hero: lc.Thresholds.HeroRadius,
        laneCreep: lc.PullTiming.CreepSpeed,
        neutral: lc.PullTiming.NeutralSpeed.medium,
        neutralSeeds: lc.PullTiming.NeutralSpeed as Record<string, number>,
    });
    const fell = WorldFacts.Fallbacks();
    for (const r of rows) {
        const key = `${team}:${r.fact}`;
        if (worldFactSeen[key]) continue;
        worldFactSeen[key] = true;
        Event("world_fact", [
            ["team", team],
            ["fact", r.fact],
            ["live", r.live],
            ["constant", r.constant],
            ["fell", fell[r.fact] ?? 0],
        ]);
    }
    // A fallback of a fact the probe has no row for (a caller's own read, WorldFacts.Fallback): its first use, once per game.
    for (const f of WorldFacts.UnprobedFallbacks()) {
        const key = `${team}:fell:${f.fact}`;
        if (worldFactSeen[key]) continue;
        worldFactSeen[key] = true;
        Event("world_fact", [
            ["team", team],
            ["fact", f.fact],
            ["live", -1],
            ["constant", f.value],
            ["fell", f.n],
        ]);
    }
}
const guardedWorldFacts = Guard("Telemetry.WorldFacts", trackWorldFacts);

function trackWorld(this: void, bot: Unit, now: number): void {
    const team = bot.GetTeam();
    if (!firstThisFrame("world", team, now)) return;
    let w = worlds[team];
    if (w === undefined) {
        w = { runes: {}, wards: weakKeys(), buildings: {}, towerHp: {}, slowAt: -math.huge };
        worlds[team] = w;
    }
    // Every frame: a rune's taker walks out of range within a second.
    trackRunes(team, w, now);
    if (now - w.slowAt < Get().SnapshotInterval) return;
    w.slowAt = now;
    trackWards(team, w);
    for (const [id, tier] of TOWER_TIERS) {
        const tower = GetTower(team, id);
        trackBuilding(team, w, "tower", id, tower, tier);
        trackTowerHp(team, w, id, tower);
    }
    for (const id of BARRACKS) trackBuilding(team, w, "rax", id, GetBarracks(team, id));
    const killedAt = GetRoshanKillTime();
    if (w.roshanAt !== undefined && killedAt > w.roshanAt)
        Event("roshan_kill", [
            ["team", team],
            ["at", killedAt],
        ]);
    w.roshanAt = killedAt;
    guardedFront(team);
    guardedLaneRead(team, now);
    guardedWorldFacts(team, bot);
}

/** Smoke, teleport and aegis edges for one hero (bot or human). */
function trackHero(this: void, unit: Unit, s: BotState, now: number, slow: boolean): void {
    const smoked = unit.HasModifier("modifier_smoke_of_deceit");
    if (smoked && !s.smoked) {
        const loc = unit.GetLocation();
        Event("smoke_use", [
            ["pid", unit.GetPlayerID()],
            ["team", unit.GetTeam()],
            ["x", math.floor(loc.x)],
            ["y", math.floor(loc.y)],
        ]);
    }
    s.smoked = smoked;
    const teleporting = unit.HasModifier("modifier_teleporting");
    if (teleporting) {
        if (s.tpFrom === undefined) {
            const loc = unit.GetLocation();
            s.tpFrom = [loc.x, loc.y, now];
        }
        s.tpEndAt = undefined;
    } else if (s.tpFrom !== undefined) {
        if (s.tpEndAt === undefined) s.tpEndAt = now;
        else if (now - s.tpEndAt >= TP_SETTLE) {
            const [fx, fy, at] = s.tpFrom;
            const loc = unit.GetLocation();
            Event("tp", [
                ["pid", unit.GetPlayerID()],
                ["team", unit.GetTeam()],
                ["fx", math.floor(fx)],
                ["fy", math.floor(fy)],
                ["x", math.floor(loc.x)],
                ["y", math.floor(loc.y)],
                ["dur", s.tpEndAt - at],
                ["dist", math.floor(math.sqrt((loc.x - fx) ** 2 + (loc.y - fy) ** 2))],
            ]);
            s.tpFrom = undefined;
            s.tpEndAt = undefined;
        }
    }
    if (!slow) return;
    const aegis = unit.FindItemSlot("item_aegis") >= 0;
    if (aegis && !s.aegis)
        Event("aegis", [
            ["pid", unit.GetPlayerID()],
            ["team", unit.GetTeam()],
        ]);
    s.aegis = aegis;
}

/** A creep's id in this log: one number per unit handle, first come first numbered (slice lane-control 2b: an idle swing
 *  joins its creep's death by it, review 2026-11-06-idle-swing-014bae7 F2). Both teams' lines share the numbering only where
 *  they share a Lua state. */
const creepIds = new LuaTable<Unit, number>();
let nextCreepId = 0;
export function CreepId(u: Unit): number {
    let id = creepIds.get(u);
    if (id === undefined) {
        nextCreepId++;
        id = nextCreepId;
        creepIds.set(u, id);
    }
    return id;
}

/** The next attempt id of a hero: one counter per player id, so an id is unique per hero within a game. Allocated once when a decision goes (or a job starts with no decision line of its own) and carried on that attempt's lines as `aid`. */
const attemptIds = new LuaTable<number, number>();
export function NextAid(pid: number): number {
    const id = (attemptIds.get(pid) ?? 0) + 1;
    attemptIds.set(pid, id);
    return id;
}

// Lane creep deaths (BACKLOG 1.12, WO-025): who got each enemy lane creep that died near the team, and what each own core
// was doing. Read from what was seen last frame, never through a dead creep's handle (BACKLOG 0.14).
interface CreepSeen {
    kind: string;
    x: number;
    y: number;
    hp: number;
    /** A neutral that left the unit list alive (out of vision): held until it is listed again or found dead. */
    hidden?: boolean;
}
interface CreepDeath {
    creep: Unit;
    seen: CreepSeen;
    by?: string;
}
interface CreepTrack {
    creeps: LuaTable<Unit, CreepSeen>;
    // Own lane creeps seen last frame: one leaving the list is its ev=unit_gone.
    own: LuaTable<Unit, CreepSeen>;
    /** Each own lane creep's lane when first seen, stamped once (its ev=unit_seen). */
    born: LuaTable<Unit, Born>;
    ownDenies: Record<number, number>;
    // Handles logged as deaths: one seen alive again was a creep that left vision (ev=creep_revive, the WO-025 G2 gate).
    dead: LuaTable<Unit, CreepSeen>;
    lastHits: Record<number, number>;
    denies: Record<number, number>;
    // Per core pid: last frame's attack target. Per hero pid: the target when its last attack started (attackAt on the
    // GameTime clock, as GetLastAttackTime is) and the bot's mode then (none for a human).
    target: Record<number, Unit | undefined>;
    attackAt: Record<number, number>;
    attackOn: Record<number, Unit | undefined>;
    attackMode: Record<number, number | undefined>;
    /** Enemy creeps one of our towers was attacking last frame (`tw` on ev=creep_death). */
    towerOn: LuaTable<Unit, boolean>;
    /** Neutral creeps seen last frame: one that left the list within reach of an own hero at low HP is a neutral death (the claim pool, creep_revive). */
    neutrals: LuaTable<Unit, CreepSeen>;
    /** Neutrals logged as deaths: one seen alive again left vision (ev=creep_revive, kind neutral or ancient). */
    deadNeutrals: LuaTable<Unit, CreepSeen>;
    /** Every neutral with a `unit_seen` and no `unit_gone` yet (ev=unit_seen/unit_gone: kept while out of vision). */
    lives: LuaTable<Unit, CreepSeen>;
    /** Units that are not neutral creeps (map fixtures), classified once. */
    fixtures: LuaTable<Unit, boolean>;
    /** Units that have had a `unit_gone`: never a second `unit_seen` for the same (team, cid). */
    ended: LuaTable<Unit, boolean>;
    /** When the out-of-vision neutrals in `lives` were last checked for death. */
    livesCheckedAt: number;
}
interface Born {
    lane: string;
}
const creepTracks: Record<number, CreepTrack> = {};
/** A creep that vanishes above this health share left vision; it did not die. */
const DEATH_MAX_HP = 0.5;
/** Deaths are logged only this close to an own hero (vision), and cores are described only this close to the death. */
const DEATH_NEAR = 1500;
/** A hero whose last hits (or an enemy whose denies) rose takes the nearest death within this distance. */
const KILLER_NEAR = 1200;

/** A neutral first listed this far from every camp's box centre has no `camp` on its unit_seen (it was led away, or is a summon). `judgement`. */
const NEUTRAL_CAMP_NEAR = 1200;

/** "ancient" for ancient-camp neutrals, else "neutral": the camp's own type is the `camp` index's. */
function neutralKind(u: Unit): string {
    return u.IsAncientCreep() ? "ancient" : "neutral";
}

function creepKind(name: string): string | undefined {
    const lane = string.find(name, "creep_goodguys", 1, true)[0] !== undefined || string.find(name, "creep_badguys", 1, true)[0] !== undefined;
    if (string.find(name, "siege", 1, true)[0] !== undefined) return "siege";
    if (!lane) return undefined;
    return string.find(name, "ranged", 1, true)[0] !== undefined ? "ranged" : "melee";
}

/** This frame's state of a live unit, written into the record it already has: its kind does not change while it is listed,
 *  and a record is dropped from its table the frame its unit is gone, so a death's `seen` is never written again. The unit
 *  is read before a record is made, so a read that errors leaves none behind. */
function see(into: LuaTable<Unit, CreepSeen>, u: Unit, kindOf: (this: void, u: Unit) => string | undefined): void {
    let rec = into.get(u);
    const kind = rec !== undefined ? rec.kind : kindOf(u);
    if (kind === undefined) return;
    const loc = u.GetLocation();
    const x = loc.x;
    const y = loc.y;
    const hp = u.GetHealth() / math.max(1, u.GetMaxHealth());
    if (rec === undefined) {
        rec = { kind, x, y, hp };
        into.set(u, rec);
        return;
    }
    rec.x = x;
    rec.y = y;
    rec.hp = hp;
}

const laneKindOf = (u: Unit): string | undefined => creepKind(u.GetUnitName());

function deathDistance(u: Unit, d: CreepDeath): number {
    const loc = u.GetLocation();
    return math.sqrt((loc.x - d.seen.x) ** 2 + (loc.y - d.seen.y) ** 2);
}

/** Gives each counter rise the nearest unclaimed death. */
function claimDeaths(deaths: CreepDeath[], unit: Unit, n: number, by: string): void {
    for (let k = 0; k < n; k++) {
        let best: CreepDeath | undefined;
        let bestD = KILLER_NEAR;
        for (const d of deaths) {
            const dist = deathDistance(unit, d);
            if (d.by === undefined && dist <= bestD) {
                best = d;
                bestD = dist;
            }
        }
        if (best === undefined) return;
        best.by = by;
    }
}

function rise(counts: Record<number, number>, pid: number, value: number): number {
    const prev = counts[pid];
    counts[pid] = value;
    return prev !== undefined && value > prev ? value - prev : 0;
}

const UNIT_NAME_PREFIX = "npc_dota_";
/** A neutral is out of the unit list: dead only when its handle is invalid or says so; out of vision it is still alive. */
const LIVES_RECHECK = 0.5;

interface NeutralGone {
    d: CreepDeath;
    hid: boolean;
}

/** A neutral list also holds the map's fixed units (`xp_fountain`, `unit_twin_gate`, `lotus_pool`); only creeps get a life. */
const isNeutralCreep = (name: string): boolean => string.find(name, "^" + UNIT_NAME_PREFIX + "neutral_")[0] !== undefined;

/** The tracked neutrals found dead this frame (their `unit_gone` waits for the claim pass, which gives each its taker). One
 *  that left the list alive is out of vision and stays tracked, never a death. Runs before `registerNeutrals`, so a unit's record
 *  is last frame's. */
function neutralsGone(c: CreepTrack, listed: Unit[], now: number): NeutralGone[] {
    const inList = new LuaTable<Unit, boolean>();
    for (const u of listed) inList.set(u, true);
    const due = now - c.livesCheckedAt >= LIVES_RECHECK;
    if (due) c.livesCheckedAt = now;
    const out: NeutralGone[] = [];
    for (const [u, rec] of c.lives) {
        if (inList.get(u) === true) continue;
        if (rec.hidden === true && !due) continue;
        const [ok, alive] = pcall(() => !u.IsNull() && u.IsAlive());
        if (ok && alive === true) {
            rec.hidden = true;
            continue;
        }
        c.lives.delete(u);
        c.ended.set(u, true);
        out.push({ d: { creep: u, seen: rec }, hid: rec.hidden === true });
    }
    return out;
}

/** `ev=unit_seen` for each neutral first listed, and this frame's state for the next frame's `neutralsGone`. Reads the records the
 *  neutral tracker (`c.neutrals`) just wrote, so a known neutral or fixture costs no engine call here; a unit's name is read once, the
 *  frame it is first met. */
function registerNeutrals(c: CreepTrack, team: number, listed: Unit[]): void {
    for (const u of listed) {
        const seen = c.neutrals.get(u);
        if (seen === undefined) continue;
        const rec = c.lives.get(u);
        if (rec !== undefined) {
            rec.x = seen.x;
            rec.y = seen.y;
            rec.hp = seen.hp;
            rec.hidden = false;
            continue;
        }
        if (c.fixtures.get(u) === true || c.ended.get(u) === true) continue;
        const name = u.GetUnitName();
        if (!isNeutralCreep(name)) {
            c.fixtures.set(u, true);
            continue;
        }
        let campIdx: number | undefined;
        pcall(() => {
            const [camp, campD] = Camps.NearestSpawner(Vector(seen.x, seen.y, 0));
            if (camp !== undefined && campD <= NEUTRAL_CAMP_NEAR) campIdx = camp.idx;
        });
        c.lives.set(u, { kind: seen.kind, x: seen.x, y: seen.y, hp: seen.hp });
        const fields: Fields<"unit_seen"> = [
            ["team", team],
            ["cid", CreepId(u)],
            ["kind", "neutral"],
            ["type", string.gsub(name, "^" + UNIT_NAME_PREFIX, "")[0]],
            ["x", math.floor(seen.x)],
            ["y", math.floor(seen.y)],
        ];
        if (campIdx !== undefined) fields.push(["camp", campIdx]);
        Event("unit_seen", fields);
    }
}

function trackCreepDeaths(this: void, bot: Unit, now: number): void {
    if (now < 0 || now > Get().CreepDeathUntil) return;
    const team = bot.GetTeam();
    if (!firstThisFrame("creeps", team, now)) return;
    let c = creepTracks[team];
    if (c === undefined) {
        c = { creeps: new LuaTable(), own: new LuaTable(), born: new LuaTable(), ownDenies: {}, dead: new LuaTable(), lastHits: {}, denies: {}, target: {}, attackAt: {}, attackOn: {}, attackMode: {}, towerOn: new LuaTable(), neutrals: new LuaTable(), deadNeutrals: new LuaTable(), lives: new LuaTable(), fixtures: new LuaTable(), ended: new LuaTable(), livesCheckedAt: 0 };
        creepTracks[team] = c;
    }
    const heroes = teamHeroes();
    const gameNow = GameTime();
    const alive: Unit[] = [];
    const live = new LuaTable<Unit, boolean>();
    for (const u of GetUnitList(UnitType.EnemyCreeps) ?? []) {
        if (u === null || u === undefined || !u.IsAlive()) continue;
        alive.push(u);
        live.set(u, true);
        const back = c.dead.get(u);
        if (back !== undefined) {
            c.dead.delete(u);
            Event("creep_revive", [
                ["team", team],
                ["kind", back.kind],
                ["hp", back.hp],
                ["cid", CreepId(u)],
            ]);
        }
    }
    const deaths: CreepDeath[] = [];
    for (const [creep, seen] of c.creeps) {
        if (live.get(creep) === true) continue;
        c.creeps.delete(creep);
        if (seen.hp > DEATH_MAX_HP) continue;
        const d: CreepDeath = { creep, seen };
        for (const h of heroes) {
            if (deathDistance(h, d) <= DEATH_NEAR) {
                deaths.push(d);
                break;
            }
        }
    }
    // A neutral kill raises GetLastHits too, so neutral deaths share the claim pool: a rise is never given to a lane creep
    // that died beside the neutral the hero killed.
    // Its own pcall: an error reading neutrals must not drop this frame's creep_death lines or leave their state stale.
    const neutralList: Unit[] = [];
    const neutralDeaths: CreepDeath[] = [];
    const [neutralsOk, neutralsErr] = pcall(() => {
        const neutralAlive = new LuaTable<Unit, boolean>();
        for (const u of GetUnitList(UnitType.NeutralCreeps) ?? []) {
            if (u === null || u === undefined || !u.IsAlive()) continue;
            neutralList.push(u);
            neutralAlive.set(u, true);
            const back = c!.deadNeutrals.get(u);
            if (back !== undefined) {
                c!.deadNeutrals.delete(u);
                Event("creep_revive", [
                    ["team", team],
                    ["kind", back.kind],
                    ["hp", back.hp],
                    ["cid", CreepId(u)],
                ]);
            }
        }
        for (const [creep, seen] of c!.neutrals) {
            if (neutralAlive.get(creep) === true) continue;
            c!.neutrals.delete(creep);
            if (seen.hp > DEATH_MAX_HP) continue;
            const d: CreepDeath = { creep, seen };
            for (const h of heroes) {
                if (deathDistance(h, d) <= DEATH_NEAR) {
                    neutralDeaths.push(d);
                    break;
                }
            }
        }
    });
    if (!neutralsOk) {
        neutralList.length = 0;
        neutralDeaths.length = 0;
        HDebug.Log("Telemetry.Neutrals: " + tostring(neutralsErr));
    }
    let neutralGone: NeutralGone[] = [];
    const [livesOk, livesRes] = pcall(neutralsGone, c, neutralList, now);
    if (livesOk) neutralGone = livesRes as NeutralGone[];
    else HDebug.Log("Telemetry.Lives: " + tostring(livesRes));
    // The claim pool is [creep deaths, near neutral deaths] only, as when the old own/wave/neutral death events were written: a neutral's
    // unit_gone takes its by from its neutralDeaths object after the claim.
    const pool: CreepDeath[] = [...deaths, ...neutralDeaths];
    for (const h of heroes) {
        const n = rise(c.lastHits, h.GetPlayerID(), (h as unknown as StatsUnit).GetLastHits());
        if (n > 0) claimDeaths(pool, h, n, tostring(h.GetPlayerID()));
    }
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (e === null || e === undefined || !e.IsAlive() || e.IsIllusion()) continue;
        const [ok, dn] = pcall(() => (e as unknown as StatsUnit).GetDenies());
        const n = ok && type(dn) === "number" ? rise(c.denies, e.GetPlayerID(), dn as number) : 0;
        if (n > 0) claimDeaths(deaths, e, n, "deny");
    }
    const cores: [Unit, 1 | 2 | 3][] = [];
    for (const h of heroes) {
        const pos = LaneConfig.PositionOf(h);
        if (pos !== undefined && pos >= 1 && pos <= 3) cores.push([h, pos as 1 | 2 | 3]);
    }
    for (const d of deaths) {
        const fields: Fields<"creep_death"> = [
            ["team", team],
            ["kind", d.seen.kind],
            ["x", math.floor(d.seen.x)],
            ["y", math.floor(d.seen.y)],
            ["hp", d.seen.hp],
            ["by", d.by ?? "none"],
            ["tw", c.towerOn.get(d.creep) === true],
            ["cid", CreepId(d.creep)],
        ];
        // The killer's mode when it started the swing that killed (slice 3: a mode switch between swing and death
        // otherwise leaves the snapshot mode wrong).
        const killer = d.by !== undefined ? tonumber(d.by) : undefined;
        if (killer !== undefined && c.attackOn[killer] === d.creep) {
            const mode = c.attackMode[killer];
            if (mode !== undefined) fields.push(["bm", HDebug.ModeName(mode)]);
            fields.push(["bs", gameNow - c.attackAt[killer]]);
        }
        for (const [core, pos] of cores) {
            const dist = deathDistance(core, d);
            if (dist > DEATH_NEAR) continue;
            const pid = core.GetPlayerID();
            fields.push([`p${pos}d` as const, math.floor(dist)]);
            fields.push([`p${pos}r` as const, core.GetAttackRange()]);
            fields.push([`p${pos}t` as const, c.target[pid] === d.creep]);
            if (c.attackOn[pid] === d.creep) fields.push([`p${pos}a` as const, gameNow - c.attackAt[pid]]);
        }
        Event("creep_death", fields);
        c.dead.set(d.creep, d.seen);
    }
    for (const d of neutralDeaths) c.deadNeutrals.set(d.creep, d.seen);
    for (const g of neutralGone) {
        // A neutral found dead after it left the list has a stale spot and a late time: no taker is named for it.
        let by: string | undefined;
        if (!g.hid) for (const d of neutralDeaths) if (d.creep === g.d.creep) by = d.by;
        Event("unit_gone", [
            ["team", team],
            ["cid", CreepId(g.d.creep)],
            ["x", math.floor(g.d.seen.x)],
            ["y", math.floor(g.d.seen.y)],
            ["hp", g.d.seen.hp],
            ["by", by ?? "none"],
            ["hid", g.hid],
        ]);
    }
    for (const u of neutralList) {
        // A neutral removed this frame can still be listed with no location (cnghar2_B_harness_5, t=624.0; phchk1 t=271).
        const loc = u.GetLocation();
        if (loc !== null && loc !== undefined) see(c.neutrals, u, neutralKind);
    }
    const [registered, registerErr] = pcall(registerNeutrals, c, team, neutralList);
    if (!registered) HDebug.Log("Telemetry.Lives: " + tostring(registerErr));
    // This frame's state, read for next frame's deaths.
    c.towerOn = new LuaTable();
    for (let id = 0; id <= 10; id++) {
        const tower = GetTower(team, id);
        if (tower === null || tower === undefined || !tower.IsAlive()) continue;
        const target = tower.GetAttackTarget();
        if (target !== null && target !== undefined) c.towerOn.set(target, true);
    }
    for (const [core] of cores) c.target[core.GetPlayerID()] = core.GetAttackTarget() ?? undefined;
    for (const h of heroes) {
        const pid = h.GetPlayerID();
        const at = h.GetLastAttackTime();
        if (c.attackAt[pid] === undefined || at > c.attackAt[pid]) {
            c.attackAt[pid] = at;
            c.attackOn[pid] = h.GetAttackTarget() ?? undefined;
            // Read now, not from the mode tracker: that samples less often than this runs.
            c.attackMode[pid] = IsHumanPid(pid) ? undefined : h.GetActiveMode();
        }
    }
    for (const u of alive) see(c.creeps, u, laneKindOf);
    // After the enemy-creep state above, so an error here cannot leave creep_death with stale state. Own lane creeps that left the
    // list, wherever they were: an own hero's deny rise names the denier on its unit_gone; no rise means an enemy last hit, a
    // tower or creep kill, or not attributable (`none`). An enemy hero's GetDenies reads 0 from here, so hlog `unit_life` pairs the
    // other team's `creep_death` for an enemy taker.
    // With no list this frame every tracked creep would read as gone at full health (unit_gone has no health gate).
    const allied = GetUnitList(UnitType.AlliedCreeps);
    if (allied === null || allied === undefined) return;
    const ownAlive = new LuaTable<Unit, boolean>();
    const ownList: Unit[] = [];
    for (const u of allied) {
        if (u === null || u === undefined || !u.IsAlive()) continue;
        ownList.push(u);
        ownAlive.set(u, true);
    }
    // A team sees its own creeps everywhere, so a listed one that is gone died (or changed owner): `gone` has every one.
    const gone: CreepDeath[] = [];
    const goneLow: CreepDeath[] = [];
    // A creep listed again after it left (a change of owner) keeps its one unit_seen and one unit_gone.
    const repeated = new LuaTable<CreepDeath, boolean>();
    for (const [creep, seen] of c.own) {
        if (ownAlive.get(creep) === true) continue;
        c.own.delete(creep);
        const d: CreepDeath = { creep, seen };
        if (c.ended.get(creep) === true) repeated.set(d, true);
        c.ended.set(creep, true);
        gone.push(d);
        if (seen.hp <= DEATH_MAX_HP) goneLow.push(d);
    }
    for (const h of heroes) {
        const [ok, dn] = pcall(() => (h as unknown as StatsUnit).GetDenies());
        const n = ok && type(dn) === "number" ? rise(c.ownDenies, h.GetPlayerID(), dn as number) : 0;
        if (n > 0) claimDeaths(goneLow, h, n, tostring(h.GetPlayerID()));
    }
    for (const d of gone) {
        c.born.delete(d.creep);
        const goneFields: Fields<"unit_gone"> = [
            ["team", team],
            ["cid", CreepId(d.creep)],
            ["x", math.floor(d.seen.x)],
            ["y", math.floor(d.seen.y)],
            ["hp", d.seen.hp],
            ["by", d.by ?? "none"],
        ];
        if (repeated.get(d) !== true) Event("unit_gone", goneFields);
    }
    for (const u of ownList) {
        see(c.own, u, laneKindOf);
        if (c.born.get(u) === undefined && c.own.get(u) !== undefined) {
            const lane = nearestLane(u.GetLocation());
            c.born.set(u, { lane });
            const rec = c.own.get(u)!;
            if (c.ended.get(u) !== true) {
                Event("unit_seen", [
                    ["team", team],
                    ["cid", CreepId(u)],
                    ["kind", "lane"],
                    ["type", string.gsub(u.GetUnitName(), "^" + UNIT_NAME_PREFIX, "")[0]],
                    ["lane", lane],
                    ["x", math.floor(rec.x)],
                    ["y", math.floor(rec.y)],
                ]);
            }
        }
    }
}

const guardedWorld = Guard("Telemetry.World", trackWorld);
const guardedCreeps = Guard("Telemetry.Creeps", trackCreepDeaths);
const guardedHero = Guard("Telemetry.Hero", trackHero);

function snapHumans(bot: Unit, now: number): void {
    const team = bot.GetTeam();
    if (!firstThisFrame("humans", team, now)) return;
    const players = GetTeamPlayers(team);
    for (let i = 1; i <= players.length; i++) {
        if (!IsHumanPid(players[i - 1])) continue;
        const member = GetTeamMember(i);
        if (member === null || member === undefined) continue;
        const hs = stateFor(member.GetPlayerID());
        // -math.huge: never seen (game time itself is negative before the horn).
        if (hs.snapAt === -math.huge) {
            hs.snapAt = now;
            Event("player", [
                ["pid", member.GetPlayerID()],
                ["hero", heroName(member)],
                ["team", team],
                ["human", true],
            ]);
        }
        trackCounters(member, hs, true);
        const slow = now - hs.snapAt >= Get().SnapshotInterval;
        guardedHero(member, hs, now, slow);
        if (slow) {
            hs.snapAt = now;
            const fields: Fields<"snap"> = [
                ["pid", member.GetPlayerID()],
                ["human", true],
            ];
            for (const f of unitFields(member)) fields.push(f);
            Event("snap", fields);
        }
    }
}

/**
 * From Humaniser.Tick per bot, whether or not the humaniser is enabled. `frameOnly` runs just the creep-death tracker, the
 * one part that needs every frame: a creep that dies between two samples further apart is dropped as "left vision" when
 * its last seen health was high, and the swing fields read the attack target on the frame the attack lands.
 */
export function Tick(bot: Unit, provider?: ContextProvider, frameOnly?: boolean): void {
    if (!IsEnabled()) {
        // Telemetry off: only a !mark is reported; one table read a tick until the first mark.
        if (frameOnly !== true && marksByTeam[bot.GetTeam()] !== undefined) reportMarks(bot, stateFor(bot.GetPlayerID()), provider);
        return;
    }
    const state = GetGameState();
    if (state !== GameState.GameInProgress && state !== GameState.PreGame && state !== GameState.PostGame) return;
    const s = stateFor(bot.GetPlayerID());
    const now = DotaTime();
    if (s.ended) return;
    if (frameOnly === true) {
        guardedCreeps(bot, now);
        return;
    }
    maybeProfile(bot, s);
    trackMode(bot, s, now, provider);
    trackCounters(bot, s, false);
    reportMarks(bot, s, provider);
    const slow = now - s.snapAt >= Get().SnapshotInterval;
    guardedHero(bot, s, now, slow);
    guardedWorld(bot, now);
    guardedCreeps(bot, now);
    if (slow) {
        const since = s.snapAt;
        s.snapAt = now;
        const fields: Fields<"snap"> = [["pid", bot.GetPlayerID()]];
        for (const f of botFields(bot, provider !== undefined ? provider(bot) : undefined, since)) fields.push(f);
        Event("snap", fields);
        guardedInventory(bot, s);
    }
    snapHumans(bot, now);
    if (state === GameState.PostGame || ancientDown(Team.Radiant) || ancientDown(Team.Dire)) {
        s.ended = true;
        Event("game_end", [
            ["pid", bot.GetPlayerID()],
            ["radiantAncient", !ancientDown(Team.Radiant)],
            ["direAncient", !ancientDown(Team.Dire)],
        ]);
    }
}
