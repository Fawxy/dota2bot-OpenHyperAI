/**
 * Whether a human teammate is on a creep: it is attacking it, or it is alive within `REACH` of it. A human writes neither our claims
 * nor Valve's laning claim, so this is the only way a bot reads that the creep is the human's. Read by the creep row (`FreeFor`,
 * `mateGoing`) and the hands-off row; `REACH` is also the hands-off row's reach for a bot teammate.
 */
import { Unit } from "bots/ts_libs/dota";

/** A teammate this close to a creep is on it (judgement: a melee core's step-in and swing). */
export const REACH = 800;

export function HumanOn(this: void, m: Unit, creep: Unit | undefined): boolean {
    if (m.IsBot() || !m.IsAlive() || creep === undefined || !creep.IsAlive()) return false;
    return m.GetAttackTarget() === creep || GetUnitToUnitDistance(m, creep) <= REACH;
}
