/**
 * OHA sanity, bundle 2 (master BACKLOG [D3]): two OHA bug fixes in case 2 of the escape teleport (ability_item_usage_generic.lua
 * `item_tpscroll`), each writing one `ev=sanity` line per run of holds (asks less than `Gap` apart), at its first ask.
 *
 * A human ally hero fighting nearby holds it (`kind=tp_ally`): OHA counts only allies in attack mode, which a human never is.
 * Huskar, and Slark from level 6, are exempt as case 1 exempts them (`kind=tp_exempt`).
 */
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as HeroHit from "bots/FunLib/humaniser/hero_hit";

export const SETTINGS = {
    /** Asks further apart than this start a new run, and so a new line. */
    Gap: 1,
    /** How near a human ally hero holds case 2: OHA's own reach for an attacking ally. */
    AllyRange: 1500,
    /** How recently an enemy hero hit the human ally for it to count as fighting (judgement). */
    AllyHit: 3,
    /** Case 1's Slark rule: from this level Shadow Dance, not a teleport, is his escape. */
    SlarkLevel: 6,
};

const runs: Record<string, number | undefined> = {};

export function ResetCache(): void {
    for (const k in runs) delete runs[k];
}

/** True at a run's first ask. */
function startsRun(pid: number, kind: string): boolean {
    const key = `${pid}:${kind}`;
    const now = DotaTime();
    const last = runs[key];
    runs[key] = now;
    return last === undefined || now - last > SETTINGS.Gap;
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

/** Asked last in case 2 of the escape teleport (every other condition passed): true holds it. */
export function HoldsCase2(bot: Unit): boolean {
    const name = bot.GetUnitName();
    const exempt = name === "npc_dota_hero_huskar" || (name === "npc_dota_hero_slark" && bot.GetLevel() >= SETTINGS.SlarkLevel);
    const human = exempt ? undefined : humanFighting(bot);
    if (!exempt && human === undefined) return false;
    const kind = exempt ? "tp_exempt" : "tp_ally";
    if (startsRun(bot.GetPlayerID(), kind)) {
        Telemetry.Event("sanity", [
            ["pid", bot.GetPlayerID()],
            ["kind", kind],
            ["why", exempt ? name : "human"],
            ["hp", math.floor((100 * bot.GetHealth()) / bot.GetMaxHealth())],
            ["ap", human],
        ]);
    }
    return true;
}
