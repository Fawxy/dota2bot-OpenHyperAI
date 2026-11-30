/**
 * The camp take as a shadow (master docs/proposals/2026-12-01-core-takes-the-stack.md s4 and s5 step 1, slice
 * oha-camp-take-shadow, doctrine D14): for a core (trip table `camp_take`) in its laning stage, the rule "walk to a neutral camp
 * beside the lane, clear it and return" priced for every camp within `MaxDist`, and one `ev=choice kind=camptake src=shadow` line
 * per hero and camp each time the answer or its `why` changes. It starts no task, reserves nothing, is no decider row and writes
 * nothing to the camp's record (`Known` only reads it). The rule is `Rule`, pure, so its fixtures need no world.
 */
import * as CampClear from "bots/FunLib/humaniser/camp_clear";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import { CreepGold } from "bots/FunLib/humaniser/creep_gold";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as LanePush from "bots/FunLib/humaniser/lane_push";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import { LaningHeld } from "bots/FunLib/humaniser/laning_held";
import { NeutralGold } from "bots/FunLib/humaniser/neutral_gold";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as TripTable from "bots/FunLib/humaniser/states/trip_table";
import { Unit } from "bots/ts_libs/dota";

// All `judgement` (proposal s4) except where a source is named.
export const SETTINGS = {
    /** Camps within this of the hero are priced and logged; wider than the go's bar, so the log holds the farther camps with their `why`. */
    MaxDist: 2400,
    /** The go's own distance bar (the pro read: straight-line, median 1,585 when taken). */
    GoDist: 1800,
    /** A camp holding fewer neutrals than this on the record is not priced as a stack at all (`why=stack`); the go needs `CampRead.SETTINGS.StrongAt`. */
    MinN: 1,
    /** No enemy lane creep within this of the hero. */
    QuietRange: 1200,
    /** The hero's HP share less the clear's share lost must stay at this or more. */
    StartHP: 0.4,
    /** The share of the missed lane creeps' gold the hero would have had; step 1's view measures it. */
    Share: 0.6,
    /** Gold a hit point is worth (a salve's or a tango set's price over what it heals). */
    HPGold: 0.25,
    /** Net gold the take must clear to go. */
    MinNet: 30,
    /** A straight line under-reads a walk (the stack job's walks by about 6 s). */
    WalkFactor: 1.5,
    /** The forecast is asked at most this far ahead (s). */
    Horizon: 60,
    /** Seconds between a hero's reads. A harass shadow reads every 0.2. */
    Every: 1,
};

/** One lane wave is 3 melee and a ranged creep (lane_push WaveAt): the gold of a creep the forecast has dying, whose kind it does not give. */
const WAVE_GOLD = (3 * CreepGold.m + CreepGold.r) / 4;

export interface Missed {
    /** Their lane creeps the forecast has dying within the horizon. */
    n: number;
    gold: number;
    /** The forecast gave an answer. */
    fc: boolean;
    /** The horizon asked for. */
    hz: number;
}

export interface Inputs {
    /** Neutrals on the camp's record, and the record's bar. */
    n: number;
    strongAt: number;
    /** Straight line to the camp's box centre. */
    dist: number;
    /** Enemy lane creeps within `QuietRange` of the hero. */
    creeps: number;
    hpShare: number;
    maxHP: number;
    moveSpeed: number;
    planSecs: number;
    planHP: number;
    /** Gold of one neutral of the camp's type. */
    gold: number;
}

export interface Verdict {
    go: boolean;
    /** The first failing part: `stack`, `weak`, `far`, `quiet`, `hp`, `price`; `off` when it would go. */
    why: string;
    walk: number;
    away: number;
    missed: Missed;
    pay: number;
    hpGold: number;
    net: number;
}

/** The rule. `missedIn(away)` is the forecast's creeps dying in the hero's lane within `away` seconds. */
export function Rule(i: Inputs, missedIn: (away: number) => Missed, s: typeof SETTINGS = SETTINGS): Verdict {
    const walk = (i.dist / math.max(i.moveSpeed, 1)) * s.WalkFactor;
    const away = 2 * walk + i.planSecs;
    const missed = missedIn(away);
    const pay = i.n * i.gold;
    const hpGold = s.HPGold * i.planHP * i.maxHP;
    const net = pay - s.Share * missed.gold - hpGold;
    let why = "off";
    if (i.n < s.MinN) why = "stack";
    else if (i.n < i.strongAt) why = "weak";
    else if (i.dist > s.GoDist) why = "far";
    else if (i.creeps > 0) why = "quiet";
    else if (i.hpShare - i.planHP < s.StartHP) why = "hp";
    else if (net < s.MinNet) why = "price";
    return { go: why === "off", why, walk, away, missed, pay, hpGold, net };
}

/** By pid * 100 + camp idx: the last `go|why` written; by pid: the next read's second. */
const last: Record<number, string | undefined> = {};
const readAt: Record<number, number | undefined> = {};

export function ResetCache(): void {
    for (const t of [last, readAt] as Record<number, unknown>[]) for (const [k] of pairs(t)) t[k as number] = undefined;
}

function due(pid: number, now: number): boolean {
    const n = math.floor((now + (pid % 2) * (SETTINGS.Every / 2)) / SETTINGS.Every + 1e-6);
    if (readAt[pid] === n) return false;
    readAt[pid] = n;
    return true;
}

function r1(x: number): number {
    return math.floor(x * 10 + 0.5) / 10;
}

function r2(x: number): number {
    return math.floor(x * 100 + 0.5) / 100;
}

function missedBy(bot: Unit): (away: number) => Missed {
    return (away) => {
        const hz = math.min(away, SETTINGS.Horizon);
        const team = bot.GetTeam();
        const [samples] = LanePush.Forecast(team, bot.GetAssignedLane(), hz);
        if (samples === undefined || samples.length === 0) return { n: 0, gold: 0, fc: false, hz };
        const n = samples[samples.length - 1].dead[team === 2 ? 3 : 2] ?? 0;
        return { n, gold: n * WAVE_GOLD, fc: true, hz };
    };
}

function line(bot: Unit, c: CampRead.CampAt, known: CampRead.CampKnown, plan: CampClear.Plan, i: Inputs, v: Verdict, now: number): void {
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "camptake"],
        ["go", v.go ? 1 : 0],
        ["want", v.go ? 1 : 0],
        ["why", v.why],
        ["src", "shadow"],
        ["lane", bot.GetAssignedLane()],
        ["slot", r1(now)],
        ["ctidx", c.spawner.idx],
        ["cttype", c.spawner.type],
        ["ctteam", c.spawner.team],
        ["ctdist", math.floor(c.dist + 0.5)],
        ["ctn", known.n],
        ["ctsrc", known.src],
        ["ctage", known.age],
        ["ctstrong", known.n >= i.strongAt ? 1 : 0],
        ["ctnear", c.dist <= SETTINGS.GoDist ? 1 : 0],
        ["ctsecs", r1(plan.secs)],
        ["ctphp", r2(plan.hp)],
        ["ctwalk", r1(v.walk)],
        ["ctaway", r1(v.away)],
        ["ctgold", i.gold],
        ["ctpay", math.floor(v.pay + 0.5)],
        ["ctmn", v.missed.n],
        ["ctmg", math.floor(v.missed.gold + 0.5)],
        ["ctfc", v.missed.fc ? 1 : 0],
        ["cthz", r1(v.missed.hz)],
        ["cthpg", math.floor(v.hpGold + 0.5)],
        ["ctnet", math.floor(v.net + 0.5)],
        ["cthp", r2(i.hpShare)],
        ["ctq", i.creeps],
    ]);
}

/** One read for a core: every camp within `MaxDist` priced, a line for each whose answer or `why` changed. Reads and logs; nothing is ordered. */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() || !bot.IsBot() || !TripTable.Does("camp_take", LaneConfig.PositionOf(bot))) return;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    if (!due(pid, now) || !bot.IsAlive() || Drill.Held(bot) || !LaningHeld(bot)) return;
    const at = bot.GetLocation();
    const maxHP = bot.GetMaxHealth();
    let creeps = 0;
    for (const c of bot.GetNearbyLaneCreeps(SETTINGS.QuietRange, true) ?? []) if (c.IsAlive()) creeps++;
    const missed = missedBy(bot);
    const sets = CampRead.SETTINGS.SetSize;
    for (const c of CampRead.InReach(at, SETTINGS.MaxDist)) {
        const known = CampRead.Known(c.spawner);
        const plan = CampClear.Plan(bot, c.spawner, math.max(0, known.n / sets[c.spawner.type] - 1));
        const i: Inputs = {
            n: known.n,
            strongAt: CampRead.SETTINGS.StrongAt,
            dist: c.dist,
            creeps,
            hpShare: bot.GetHealth() / math.max(maxHP, 1),
            maxHP,
            moveSpeed: bot.GetCurrentMovementSpeed(),
            planSecs: plan.secs,
            planHP: plan.hp,
            gold: NeutralGold[c.spawner.type],
        };
        const v = Rule(i, missed);
        const key = pid * 100 + c.spawner.idx;
        const sig = `${v.go ? 1 : 0}|${v.why}`;
        if (last[key] === sig) continue;
        last[key] = sig;
        line(bot, c, known, plan, i, v, now);
    }
}
