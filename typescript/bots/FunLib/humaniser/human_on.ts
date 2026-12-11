/**
 * Who is a human, read one way for all our code, and whether a human teammate is on a creep. A human is a player `IsPlayerBot` says
 * is not a bot: in a bots-only game a non-illusion unit near Sniper answered `unit:IsBot()` false (sanity2_smoke2, 11:08), and in
 * every lobby game `IsPlayerBot` named the human (ev=player human=1). A bot's check of itself (`bot.IsBot()`) is not this question.
 */
import { Unit } from "bots/ts_libs/dota";

/** A teammate this close to a creep is on it (judgement: a melee core's step-in and swing). */
export const REACH = 800;

export function IsHumanPid(this: void, pid: number): boolean {
    return pid >= 0 && !IsPlayerBot(pid);
}

/** A hero a human controls (its illusions are not). */
export function IsHuman(this: void, u: Unit): boolean {
    return !u.IsIllusion() && IsHumanPid(u.GetPlayerID());
}

/**
 * A human teammate is on a creep: it is attacking it, or it is alive within `REACH` of it. A human writes neither our claims nor
 * Valve's laning claim, so this is the only way a bot reads that the creep is the human's. Read by the creep row (`FreeFor`) and the
 * hands-off row.
 */
export function HumanOn(this: void, m: Unit, creep: Unit | undefined): boolean {
    if (!IsHuman(m) || !m.IsAlive() || creep === undefined || !creep.IsAlive()) return false;
    return m.GetAttackTarget() === creep || GetUnitToUnitDistance(m, creep) <= REACH;
}
