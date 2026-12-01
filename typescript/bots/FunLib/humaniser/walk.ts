/**
 * How long a hero's walk takes, for the rows that time a trip (the pull, the rune trip and plan, the stack's start). One
 * estimate, so a better one (Valve's path query, rune_job PathVia) replaces it in one place: today the straight line, or
 * the legs through `via`, times PathFactor at the hero's current move speed. The engine has no path-time read; its
 * lane-hit walk has no factor.
 */
import { Unit, Vector } from "bots/ts_libs/dota";
import * as FR from "bots/FunLib/humaniser/fight_readings";

export const SETTINGS = {
    /** Walking paths run longer than the straight line (`judgement`; the creep row's straight walk was late by a median
     *  0.3 s on lane walks, master offers proposal s9). */
    PathFactor: 1.2,
};

/** Seconds for `u` to walk to `to`: through `via` in order when given (each leg a straight line), else straight there. */
export function Eta(u: Unit, to: Vector, via?: Vector[]): number {
    let d: number;
    if (via === undefined) d = GetUnitToLocationDistance(u, to);
    else {
        d = 0;
        let from = u.GetLocation();
        for (const p of [...via, to]) [d, from] = [d + FR.Dist(from, p), p];
    }
    return (d * SETTINGS.PathFactor) / math.max(1, u.GetCurrentMovementSpeed());
}
