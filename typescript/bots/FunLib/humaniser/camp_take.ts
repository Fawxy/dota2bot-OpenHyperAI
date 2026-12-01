/**
 * The camp take as a shadow (master docs/proposals/2026-12-01-core-takes-the-stack.md s4 and s5 step 1, slice
 * oha-camp-take-shadow, doctrine D14): for a core (trip table `camp_take`) in the laning phase (`LaneConfig.InLaningPhase`, a clock read: `LaningHeld` writes `ev=arb`), the rule "walk to a neutral camp
 * beside the lane, clear it and return" priced for every camp within `MaxDist`, and one `ev=choice kind=camptake src=shadow` line
 * per hero and camp each time the answer, its `why`, the stack-free answer (`ctgo1`, `ctwhy1`) or the wave answer (`ctgow`, `ctwhyw`: the same
 * price with our own lane creeps at the camp, slice oha-camp-take-wave) changes. It starts no task, reserves nothing, is no decider row and writes
 * nothing: not the camp's record (`CampRead.Peek`, not `Known`) and not the clear model's sightings (`CampClear.PlanRead`, not `Plan`). The rule is `Rule`, pure, so its fixtures need no world.
 */
import * as CampClear from "bots/FunLib/humaniser/camp_clear";
import * as CampRead from "bots/FunLib/humaniser/camp_read";
import * as Claims from "bots/FunLib/humaniser/claims";
import { CreepGold } from "bots/FunLib/humaniser/creep_gold";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as LanePush from "bots/FunLib/humaniser/lane_push";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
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
    /** The wave answer applies when at least this many of our lane creeps stand at the camp (`CampRead.WaveAt`). */
    WaveMin: 2,
    /**
     * The three numbers that make the wave answer, all fitted on drill camp-clear (team-bots 7a1a75f0, 01/12/2026: three small neutrals, level 6 to 8,
     * the hero's own wave beside the camp against none; Luna 9.3 s for 0.14 against 14.0 s for 0.26, Dragon Knight 11.6 s for 0.08 against 23.0 s for 0.19).
     * The hero's share of the camp's gold: it took about 1.7 of 3 last hits.
     */
    WaveShare: 0.6,
    /** The clear's seconds against the plain plan's. */
    WaveSecs: 0.6,
    /** The share of max HP lost against the plain plan's. */
    WaveHP: 0.5,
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
    /** Our lane creeps at the camp (`CampRead.WaveAt`); absent counts as none. */
    wv?: number;
}

export interface Verdict {
    go: boolean;
    /** The first failing part: `stack`, `weak`, `far`, `quiet`, `hp`, `price`; `off` when it would go. */
    why: string;
    /** The same rule with the stack bar set aside (a record of `MinN` is enough): whether it would go, and its first failing part (`ok` when it would). */
    go1: boolean;
    why1: string;
    walk: number;
    away: number;
    missed: Missed;
    pay: number;
    hpGold: number;
    net: number;
    /**
     * The same rule with our wave at the camp (`WaveMin`): the stack bar set aside as for `go1`, the pay the hero's `WaveShare` of the camp's gold, the
     * clear `WaveSecs` of the plan's seconds and `WaveHP` of its HP share, the forecast asked again at the shorter away. `whyw` is `nowave` when fewer
     * than `WaveMin` of our lane creeps are there, else `stack`, `far`, `quiet`, `hp`, `price` or `ok`. `payw` and `hpgw` the wave pay and its HP term.
     */
    gow: boolean;
    whyw: string;
    awayw: number;
    /** Their lane creeps' gold the forecast has dying within `awayw` (the plain `missed` when no wave is there). */
    mgw: number;
    payw: number;
    hpgw: number;
    netw: number;
}

/** Seconds away: the walk there and back and the clear. */
export function Away(dist: number, moveSpeed: number, planSecs: number, s: typeof SETTINGS = SETTINGS): number {
    return (2 * dist * s.WalkFactor) / math.max(moveSpeed, 1) + planSecs;
}

/** The rule. `missedIn(away)` is the forecast's creeps dying in the hero's lane within `away` seconds. */
export function Rule(i: Inputs, missedIn: (away: number) => Missed, s: typeof SETTINGS = SETTINGS): Verdict {
    const walk = (i.dist / math.max(i.moveSpeed, 1)) * s.WalkFactor;
    const away = Away(i.dist, i.moveSpeed, i.planSecs, s);
    const missed = missedIn(away);
    const pay = i.n * i.gold;
    const hpGold = s.HPGold * i.planHP * i.maxHP;
    const net = pay - s.Share * missed.gold - hpGold;
    let rest = "ok";
    if (i.dist > s.GoDist) rest = "far";
    else if (i.creeps > 0) rest = "quiet";
    else if (i.hpShare - i.planHP < s.StartHP) rest = "hp";
    else if (net < s.MinNet) rest = "price";
    const why1 = i.n < s.MinN ? "stack" : rest;
    const why = i.n < s.MinN ? "stack" : i.n < i.strongAt ? "weak" : rest === "ok" ? "off" : rest;
    const planHPw = i.planHP * s.WaveHP;
    const awayw = Away(i.dist, i.moveSpeed, i.planSecs * s.WaveSecs, s);
    const missedw = (i.wv ?? 0) >= s.WaveMin ? missedIn(awayw) : missed;
    const payw = s.WaveShare * i.n * i.gold;
    const hpgw = s.HPGold * planHPw * i.maxHP;
    const netw = payw - s.Share * missedw.gold - hpgw;
    let whyw = "ok";
    if ((i.wv ?? 0) < s.WaveMin) whyw = "nowave";
    else if (i.n < s.MinN) whyw = "stack";
    else if (i.dist > s.GoDist) whyw = "far";
    else if (i.creeps > 0) whyw = "quiet";
    else if (i.hpShare - planHPw < s.StartHP) whyw = "hp";
    else if (netw < s.MinNet) whyw = "price";
    return { go: why === "off", why, go1: why1 === "ok", why1, walk, away, missed, pay, hpGold, net, gow: whyw === "ok", whyw, awayw, mgw: missedw.gold, payw, hpgw, netw };
}

/** By pid then camp idx: the last `go|why` written; by pid: the next read's second. */
const last: Record<number, Record<number, string | undefined> | undefined> = {};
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

/** The creeps `samples` (one run of the lane's forecast) has dying within `away`, read at the last second it holds that fits. */
function missedIn(samples: LanePush.Sample[] | undefined, team: number, away: number): Missed {
    const hz = math.min(away, SETTINGS.Horizon);
    if (samples === undefined || samples.length === 0) return { n: 0, gold: 0, fc: false, hz };
    let pick = samples[0];
    for (const smp of samples) {
        if (smp.t - samples[0].t > hz) break;
        pick = smp;
    }
    const n = pick.dead[team === 2 ? 3 : 2] ?? 0;
    return { n, gold: n * WAVE_GOLD, fc: true, hz };
}

/**
 * The row of ours that holds a claim on the camp (`pull`, `stack`), or undefined. The decider writes the row's name on the claim it takes at a begin (and
 * releases it when the task ends), so this reads no row's file. The pull's phase is not on the claim: it is on the pull's own `ev=job phase=` lines.
 */
function rowOn(idx: number): string | undefined {
    for (const c of Claims.ClaimsOn(`camp:${idx}`)) if (c.row === "pull" || c.row === "stack") return c.row;
    return undefined;
}

function line(bot: Unit, c: CampRead.CampAt, known: CampRead.CampKnown, plan: CampClear.PlanFrom, i: Inputs, v: Verdict, wave: CampRead.WaveCount, now: number): void {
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
        ["ctgo1", v.go1 ? 1 : 0],
        ["ctpath", plan.path],
        ["ctpn", plan.count],
        ["ctwhy1", v.why1],
        ["ctwv", wave.own],
        ["ctwe", wave.foe],
        ["ctpull", rowOn(c.spawner.idx)],
        ["ctgow", v.gow ? 1 : 0],
        ["ctwhyw", v.whyw],
        ["ctnetw", math.floor(v.netw + 0.5)],
        ["ctpayw", math.floor(v.payw + 0.5)],
        ["cthpgw", math.floor(v.hpgw + 0.5)],
        ["ctawayw", r1(v.awayw)],
        ["ctmgw", math.floor(v.mgw + 0.5)],
    ]);
}

/** Forgets what a hero last logged, so the next read in reach writes a line again. */
function forget(pid: number): void {
    last[pid] = undefined;
}

/** One read for a core: every camp within `MaxDist` priced, a line for each whose answer or `why` changed. Reads and logs; nothing is ordered. */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() || !bot.IsBot() || !TripTable.Does("camp_take", LaneConfig.PositionOf(bot))) return;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    if (!due(pid, now)) return;
    if (!bot.IsAlive() || Drill.Held(bot) || !LaneConfig.InLaningPhase()) return forget(pid);
    const at = bot.GetLocation();
    const maxHP = bot.GetMaxHealth();
    let creeps = 0;
    for (const c of bot.GetNearbyLaneCreeps(SETTINGS.QuietRange, true) ?? []) if (c.IsAlive()) creeps++;
    const sets = CampRead.SETTINGS.SetSize;
    const speed = bot.GetCurrentMovementSpeed();
    const priced: { c: CampRead.CampAt; known: CampRead.CampKnown; plan: CampClear.PlanFrom; i: Inputs; wave: CampRead.WaveCount }[] = [];
    let widest = 0;
    for (const c of CampRead.InReach(at, SETTINGS.MaxDist)) {
        const known = CampRead.Peek(c.spawner);
        const plan = CampClear.PlanRead(bot, c.spawner, known.n, math.max(0, known.n / sets[c.spawner.type] - 1));
        const wave = CampRead.WaveAt(c.spawner);
        const i: Inputs = {
            n: known.n,
            strongAt: CampRead.SETTINGS.StrongAt,
            dist: c.dist,
            creeps,
            hpShare: bot.GetHealth() / math.max(maxHP, 1),
            maxHP,
            moveSpeed: speed,
            planSecs: plan.secs,
            planHP: plan.hp,
            gold: NeutralGold[c.spawner.type],
            wv: wave.own,
        };
        widest = math.max(widest, Away(c.dist, speed, plan.secs));
        priced.push({ c, known, plan, i, wave });
    }
    const mine = last[pid] ?? {};
    last[pid] = mine;
    const inReach: Record<number, boolean> = {};
    for (const p of priced) inReach[p.c.spawner.idx] = true;
    for (const [idx] of pairs(mine)) if (!inReach[idx as number]) mine[idx as number] = undefined;
    if (priced.length === 0) return;
    const team = bot.GetTeam();
    // One run at the widest away; each camp reads its own second of it.
    const [samples] = LanePush.Forecast(team, bot.GetAssignedLane(), math.min(widest, SETTINGS.Horizon));
    for (const { c, known, plan, i, wave } of priced) {
        const v = Rule(i, (away) => missedIn(samples, team, away));
        // `whyw` is `nowave` below `WaveMin`, so it carries both the wave answer and which side of `WaveMin` the count is on, and not the count itself.
        const sig = `${v.go ? 1 : 0}|${v.why}|${v.go1 ? 1 : 0}|${v.why1}|${v.gow ? 1 : 0}|${v.whyw}`;
        if (mine[c.spawner.idx] === sig) continue;
        mine[c.spawner.idx] = sig;
        line(bot, c, known, plan, i, v, wave, now);
    }
}
