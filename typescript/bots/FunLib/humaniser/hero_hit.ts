/**
 * Whether an enemy hero damaged a unit lately. `WasRecentlyDamagedByAnyHero` alone is not that: it is also true for a hero's damage to
 * itself (farm-loop smoke, 10/12/2026: Pudge's Rot ended three of his camp trips `danger:hit` with no enemy hero within 3,000, and set
 * the flag in 16 of his 22 snapshots on a neutral against 0 or 1 for every other hero).
 * Consumers: the decider's danger check (`hit`), the farm loop's `ally` gate, the snapshot's `hite`. No imports of ours, so telemetry can read it.
 */
import { Team, Unit, UnitType } from "bots/ts_libs/dota";

/** Player ids asked (threat.ts walks the same range). */
const MAX_PLAYER_ID = 23;

/**
 * 0 when no enemy hero damaged `unit` within `window` seconds; 1 when an enemy player's units did (`WasRecentlyDamagedByPlayer`: needs no
 * handle, so a hero out of sight counts); 2 when only a listed enemy hero did (`WasRecentlyDamagedByHero`, the visible ones).
 */
export function By(unit: Unit, window: number): number {
    if (!unit.WasRecentlyDamagedByAnyHero(window)) return 0;
    const team = unit.GetTeam();
    for (let pid = 0; pid <= MAX_PLAYER_ID; pid++) {
        const t = GetTeamForPlayer(pid);
        if (t === team || (t !== Team.Radiant && t !== Team.Dire)) continue;
        if (unit.WasRecentlyDamagedByPlayer(pid, window)) return 1;
    }
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (unit.WasRecentlyDamagedByHero(e, window)) return 2;
    }
    return 0;
}

export function Recent(unit: Unit, window: number): boolean {
    return By(unit, window) > 0;
}
