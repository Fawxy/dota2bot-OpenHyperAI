/**
 * OHA sanity, bundle 2 (Track B; master BACKLOG [D3], [D11]): OHA decisions that look like a dummy to a person, each refused
 * behind its switch. Off, OHA's answer stands and the same line is written as the shadow (`on=0`). One `ev=sanity` line per
 * run of refusals (asks less than `Gap` apart), at its first ask.
 *
 * `Ours.RoamGrab` (mode_team_roam_generic.lua, jmz_func.lua `J.IsGoingOnSomeone`): team roam's last-hit grab sets no target,
 * so `GetTarget` keeps a hero an earlier mode set, and `IsGoingOnSomeone` counting team roam sends every hero's engage
 * branch at that hero. During the grab it is false (`kind=grab_cast`); team roam's Think attacks only the creep its latest
 * desire call picked (`kind=grab_creep`: a creep from an earlier call survives the early returns).
 *
 * `Ours.EscapeTp` (ability_item_usage_generic.lua `item_tpscroll`): case 2 of the escape teleport is held by a human ally
 * hero fighting nearby (`kind=tp_ally`; OHA counts only allies in attack mode, which a human never is) and exempts Huskar,
 * and Slark from level 6, as case 1 does (`kind=tp_exempt`); no teleport starts while an enemy hero is hitting the hero
 * (`kind=tp_hit`): the 3 s channel stands it still in reach. Every teleport it lets through writes `kind=tp_go`.
 */
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as HeroHit from "bots/FunLib/humaniser/hero_hit";

export const SETTINGS = {
    /** Asks further apart than this start a new run, and so a new line. */
    Gap: 1,
    /** A cast this soon after `IsGoingOnSomeone` answered under the grab is tagged as the grab's (ev=cast `trg`): the order's
     *  cast point and turn come before the callback (judgement). */
    CastWindow: 1,
    /** How near a human ally hero holds case 2: OHA's own reach for an attacking ally. */
    AllyRange: 1500,
    /** How recently an enemy hero hit the human ally for it to count as fighting (judgement). */
    AllyHit: 3,
    /** How recently an enemy hero hit the hero for a teleport to wait (fitted, rc1: teleports started 1 s or less after a hit
     *  were cancelled 22%, 1 to 2 s 15%, 2 to 3 s 4%, none in 6 s 1%; at 1 s the smoke sanity2_smoke2 refusals only waited 0.5 s). */
    HitWindow: 2,
    /** An enemy hero within this keeps the teleport waiting: an attack range and about a second of its walk (judgement). */
    HitReach: 1200,
    /** Case 1's Slark rule: from this level Shadow Dance, not a teleport, is his escape. */
    SlarkLevel: 6,
};

interface Grab {
    on: boolean;
    asked: number;
}

const grabs: Record<number, Grab | undefined> = {};
const runs: Record<string, number | undefined> = {};
const refusedCreep: Record<number, Unit | undefined> = {};

export function ResetCache(): void {
    for (const k in grabs) delete grabs[k as unknown as number];
    for (const k in runs) delete runs[k];
    for (const k in refusedCreep) delete refusedCreep[k as unknown as number];
}

function hpPct(bot: Unit): number {
    return math.floor((100 * bot.GetHealth()) / bot.GetMaxHealth());
}

/** True at a run's first ask. */
function startsRun(pid: number, kind: string): boolean {
    const key = `${pid}:${kind}`;
    const now = DotaTime();
    const last = runs[key];
    runs[key] = now;
    return last === undefined || now - last > SETTINGS.Gap;
}

function line(bot: Unit, kind: string, on: boolean, why: string, th?: number, ne?: number, ap?: number): void {
    Telemetry.Event("sanity", [
        ["pid", bot.GetPlayerID()],
        ["kind", kind],
        ["on", on ? 1 : 0],
        ["why", why],
        ["hp", hpPct(bot)],
        ["th", th],
        ["ne", ne],
        ["ap", ap],
    ]);
}

/** Team roam's GetDesireHelper, at each answer: whether it was the last-hit grab. */
export function NoteGrab(bot: Unit, grab: boolean): void {
    const pid = bot.GetPlayerID();
    const g = grabs[pid];
    if (g === undefined) grabs[pid] = { on: grab, asked: -90 };
    else g.on = grab;
}

/** `J.IsGoingOnSomeone` for a hero in team roam: false during the grab with the switch on. */
export function Engaged(bot: Unit): boolean {
    const g = grabs[bot.GetPlayerID()];
    if (g === undefined || !g.on) return true;
    g.asked = DotaTime();
    const on = Ours.On("RoamGrab");
    if (startsRun(bot.GetPlayerID(), "grab_cast")) {
        const t = bot.GetTarget();
        line(bot, "grab_cast", on, "grab", t !== undefined && t !== null && !t.IsNull() && t.IsHero() ? 1 : 0);
    }
    return !on;
}

/** 1 when a cast at `at` followed an `IsGoingOnSomeone` answered under the grab (ev=cast `trg`). */
export function GrabCast(pid: number, at: number): number | undefined {
    const g = grabs[pid];
    if (g === undefined) return undefined;
    return at - g.asked >= 0 && at - g.asked <= SETTINGS.CastWindow ? 1 : undefined;
}

/** Team roam's Think, before it attacks `creep`: false for a creep the latest desire call did not pick, switch on. */
export function GrabCreep(bot: Unit, creep: Unit): boolean {
    const pid = bot.GetPlayerID();
    if (grabs[pid]?.on === true) return true;
    const on = Ours.On("RoamGrab");
    if (refusedCreep[pid] !== creep) {
        refusedCreep[pid] = creep;
        line(bot, "grab_creep", on, "stale");
    }
    return !on;
}

/** The pid of a human ally hero fighting nearby, if any. A human is a player `IsPlayerBot` says is not a bot, as
 *  `LaneConfig.IsAllyOfHuman` reads it: in a bots-only smoke game (sanity2_smoke2, 11:08) a unit near Sniper answered
 *  `IsBot()` false. */
function humanFighting(bot: Unit): number | undefined {
    for (const a of bot.GetNearbyHeroes(SETTINGS.AllyRange, false, BotMode.None) ?? []) {
        if (a.IsNull() || !a.IsAlive() || a.IsIllusion()) continue;
        const pid = a.GetPlayerID();
        if (pid === bot.GetPlayerID() || pid < 0 || IsPlayerBot(pid)) continue;
        const t = a.GetAttackTarget();
        if ((t !== null && t !== undefined && !t.IsNull() && t.IsHero() && t.GetTeam() !== bot.GetTeam()) || HeroHit.Recent(a, SETTINGS.AllyHit)) {
            return pid;
        }
    }
    return undefined;
}

/** Asked last in case 2 of the escape teleport (every other condition passed): true holds it, switch on. */
export function HoldsCase2(bot: Unit): boolean {
    const name = bot.GetUnitName();
    const exempt = name === "npc_dota_hero_huskar" || (name === "npc_dota_hero_slark" && bot.GetLevel() >= SETTINGS.SlarkLevel);
    const human = exempt ? undefined : humanFighting(bot);
    if (!exempt && human === undefined) return false;
    const kind = exempt ? "tp_exempt" : "tp_ally";
    const on = Ours.On("EscapeTp");
    if (startsRun(bot.GetPlayerID(), kind)) line(bot, kind, on, exempt ? name : "human", undefined, undefined, human);
    return on;
}

/** OHA's teleport motive, as a log word (its own strings are Chinese). */
function motiveWord(m: string | undefined): string {
    if (m === undefined) return "none";
    if (m.includes("撤退")) return `escape${m.slice(-1)}`;
    if (m.includes("守塔")) return "defend";
    if (m.includes("遗迹")) return "ancient";
    if (m.includes("支援")) return "help";
    if (m.includes("回复状态")) return "heal";
    return "other";
}

/**
 * After OHA chose to teleport: true refuses it while an enemy hero in reach has just hit the hero, switch on. A teleport let
 * through writes `kind=tp_go` (its motive, the hit read and enemies in reach), once per run, so an `ev=tp` with no `tp_go`
 * before it was cast by Valve's C++, not OHA's Lua.
 */
export function HoldsChannel(bot: Unit, motive: string | undefined): boolean {
    const hit = HeroHit.By(bot, SETTINGS.HitWindow);
    const near = bot.GetNearbyHeroes(SETTINGS.HitReach, true, BotMode.None) ?? [];
    if (hit === 0 || near.length === 0) {
        if (startsRun(bot.GetPlayerID(), "tp_go")) line(bot, "tp_go", Ours.On("EscapeTp"), motiveWord(motive), hit, near.length);
        return false;
    }
    const on = Ours.On("EscapeTp");
    if (startsRun(bot.GetPlayerID(), "tp_hit")) line(bot, "tp_hit", on, motiveWord(motive), hit, near.length);
    return on;
}
