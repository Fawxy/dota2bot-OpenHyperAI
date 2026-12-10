/**
 * Stock push mode's two faults, fixed under `Ours.Push` (slice oha-push-fix); off, every answer here is stock's.
 * - The lane (`aba_push` GetPushDesireHelper's hook): before 30:00 stock gives a core the same push desire on all three lanes,
 *   so Valve's tie-break picks one (push_top in most of the seconds). `LaneFor` names the lane: the one whose wave is nearest the
 *   lane's attackable enemy tower, plus this hero's own distance to that wave, among the lanes where visible enemy heroes do not
 *   outnumber ours near the wave. The lane named takes stock's desire and the other two lanes 0: no push desire is raised
 *   against any other mode. No lane qualifies: stock's own choice.
 * - The at-tower Think (`aba_push` PushThink reads `On` and `Busy`, `NextMove`).
 */
import { BotScriptEnums, Lane, Tower, Unit, Vector } from "bots/ts_libs/dota";
import * as FR from "bots/FunLib/humaniser/fight_readings";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

export const SETTINGS = {
    /** Seconds between a hero's lane reads. */
    Every: 1,
    /** The lane kept unless another scores better by this much (judgement). */
    Stick: 1000,
    /** The radius around our wave where visible enemy heroes and ours are counted (judgement). */
    Safe: 1600,
};

export function On(): boolean {
    return Ours.On("Push");
}

const LANES: [Lane, string, Tower[]][] = [
    [Lane.Top, "top", [Tower.Top1, Tower.Top2, Tower.Top3]],
    [Lane.Mid, "mid", [Tower.Mid1, Tower.Mid2, Tower.Mid3]],
    [Lane.Bot, "bot", [Tower.Bot1, Tower.Bot2, Tower.Bot3]],
];

/** The lane's first standing enemy tower that can be hit (T2 and T3 are invulnerable while the tier below stands). */
function towerOf(towers: Tower[]): Unit | undefined {
    const enemy = GetOpposingTeam();
    for (const id of towers) {
        const t = GetTower(enemy, id);
        if (t === null || t === undefined || !t.IsAlive()) continue;
        return t.IsInvulnerable() ? undefined : t;
    }
    return undefined;
}

export type LaneRead = { lane: Lane; name: string; wave?: number; hero?: number; foes: number; ours: number; score?: number };

/** Each lane's read for `bot`: its wave's distance to the tower, the hero's to the wave, the heroes there; `score` absent when the
 *  lane has no tower to hit or its enemies outnumber ours there. */
export function Reads(bot: Unit): LaneRead[] {
    const team = GetTeam();
    const out: LaneRead[] = [];
    for (const [lane, name, towers] of LANES) {
        const tw = towerOf(towers);
        const front: Vector = GetLaneFrontLocation(team, lane, 0);
        const foes = FR.EnemiesNear(front, SETTINGS.Safe).filter((e) => e.CanBeSeen()).length;
        const ours = FR.AlliesNear(front, SETTINGS.Safe, [bot]).length;
        const r: LaneRead = { lane, name, foes, ours };
        if (tw !== undefined) {
            r.wave = FR.Dist(front, tw.GetLocation());
            r.hero = GetUnitToLocationDistance(bot, front);
            if (foes <= ours) r.score = r.wave + r.hero;
        }
        out.push(r);
    }
    return out;
}

/** The pick from `reads`: the best score, the current lane kept while it scores within `Stick` of it. */
export function Pick(reads: LaneRead[], cur: Lane | undefined): { lane?: Lane; why: string } {
    let best: LaneRead | undefined;
    for (const r of reads) if (r.score !== undefined && (best === undefined || r.score < best.score!)) best = r;
    if (best === undefined) return { why: "none" };
    const kept = reads.find((r) => r.lane === cur);
    if (kept !== undefined && kept.score !== undefined && kept.score <= best.score! + SETTINGS.Stick) return { lane: kept.lane, why: kept.lane === best.lane ? "best" : "stick" };
    return { lane: best.lane, why: "best" };
}

type Memo = { at: number; lane?: Lane; logged?: string };
const memos: Record<number, Memo> = {};

function fieldOf(reads: LaneRead[]): string {
    const n = (v: number | undefined) => (v === undefined ? "-" : `${math.floor(v + 0.5)}`);
    return reads.map((r) => `${r.name}:${n(r.wave)}/${n(r.hero)}/${r.foes}/${r.ours}`).join(";");
}

/**
 * The lane `bot`'s push goes to, or undefined for stock's own (the hook in aba_push GetPushDesireHelper, asked once per lane each
 * frame it gets that far). Read once a `Every`; each change of the pick writes `ev=choice kind=push_lane`, as a shadow
 * (`src=shadow go=0 why=off`) with the switch off and telemetry on, so both arms log the same picks.
 */
export function LaneFor(bot: Unit): Lane | undefined {
    const on = On();
    if (!on && !Telemetry.IsEnabled()) return undefined;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    let m = memos[pid];
    if (m === undefined) {
        m = { at: -math.huge };
        memos[pid] = m;
    }
    if (now - m.at >= SETTINGS.Every) {
        m.at = now;
        const reads = Reads(bot);
        const { lane, why } = Pick(reads, m.lane);
        m.lane = lane;
        const key = `${lane ?? 0}`;
        if (key !== m.logged) {
            m.logged = key;
            Telemetry.Event("choice", [
                ["pid", pid],
                ["kind", "push_lane"],
                ["want", lane !== undefined ? 1 : 0],
                ["go", on && lane !== undefined ? 1 : 0],
                ["why", on ? why : "off"],
                ["src", on ? "own" : "shadow"],
                ["lane", lane ?? 0],
                ["slot", math.floor(now * 10 + 0.5) / 10],
                ["pls", fieldOf(reads)],
            ]);
        }
    }
    return on ? m.lane : undefined;
}

/** Stock's busy activities (utils `IsBotThinkingMeaningfulAction`) without running: a hero on the way is asked again. */
const BUSY = [
    BotScriptEnums.ACTIVITY_ATTACK,
    BotScriptEnums.ACTIVITY_ATTACK2,
    BotScriptEnums.ACTIVITY_ATTACK_EVENT,
    BotScriptEnums.ACTIVITY_CAST_ABILITY_1,
    BotScriptEnums.ACTIVITY_CAST_ABILITY_2,
    BotScriptEnums.ACTIVITY_CAST_ABILITY_3,
    BotScriptEnums.ACTIVITY_CAST_ABILITY_4,
    BotScriptEnums.ACTIVITY_CAST_ABILITY_5,
    BotScriptEnums.ACTIVITY_CAST_ABILITY_6,
    BotScriptEnums.ACTIVITY_CHANNEL_ABILITY_1,
    BotScriptEnums.ACTIVITY_CHANNEL_ABILITY_2,
    BotScriptEnums.ACTIVITY_CHANNEL_ABILITY_3,
    BotScriptEnums.ACTIVITY_CHANNEL_ABILITY_4,
    BotScriptEnums.ACTIVITY_CHANNEL_ABILITY_5,
    BotScriptEnums.ACTIVITY_CHANNEL_ABILITY_6,
];

/** PushThink's busy gate under the switch: an attack, cast or channel under way, or a queued action; running is not busy. */
export function Busy(bot: Unit): boolean {
    if (BUSY.includes(bot.GetAnimActivity())) return true;
    return bot.NumQueuedActions() > 0;
}

/** Whether `bot` is running (the attack-move is re-sent only to a hero that stopped). */
export function Running(bot: Unit): boolean {
    return bot.GetAnimActivity() === BotScriptEnums.ACTIVITY_RUN;
}

const nextMove: Record<number, number> = {};

/** The hero's own movement timer (stock's PushThink shares one across its team). */
export function NextMove(bot: Unit): number {
    return nextMove[bot.GetPlayerID()] ?? 0;
}
export function SetNextMove(bot: Unit, t: number): void {
    nextMove[bot.GetPlayerID()] = t;
}
