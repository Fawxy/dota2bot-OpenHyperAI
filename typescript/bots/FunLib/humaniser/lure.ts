/**
 * The lure read (one home, ARCHITECTURE rule 1): one of our lane creeps under `LureHp` of its HP within an enemy hero's attack reach of it plus
 * `Lure`, so that hero is "coming for" the creep and not for the hero. The harass read (`harass_offer.ts`) and the leash's step-back condition
 * (`leash_shadow.ts`, `Leash.BreakAt`) both ask it. No imports of the rows.
 */
import { Unit } from "bots/ts_libs/dota";
import * as EnemyReach from "bots/FunLib/humaniser/enemy_reach";

export const SETTINGS = {
    /** Their hero is "coming for" our creep under `LureHp` of its HP within its reach plus this (judgement). */
    Lure: 300,
    LureHp: 0.5,
    /** Our lane creeps are read this far from the hero. */
    Radius: 1600,
};

/** Whether our lane creep `c` is the lure of `enemy`, standing at `at`. */
export function Near(c: Unit, enemy: Unit, at: { x: number; y: number }): boolean {
    const p = c.GetLocation();
    if (p === null || p === undefined) return false;
    const d = math.sqrt((p.x - at.x) * (p.x - at.x) + (p.y - at.y) * (p.y - at.y));
    return c.GetHealth() < SETTINGS.LureHp * c.GetMaxHealth() && d <= EnemyReach.Attack(enemy, c) + SETTINGS.Lure;
}

/** The first of our lane creeps near `bot` that is `enemy`'s lure, or undefined. */
export function Of(bot: Unit, enemy: Unit): Unit | undefined {
    const at = enemy.GetLocation();
    if (at === null || at === undefined) return undefined;
    for (const c of bot.GetNearbyLaneCreeps(SETTINGS.Radius, false) ?? []) if (c.IsAlive() && Near(c, enemy, at)) return c;
    return undefined;
}
