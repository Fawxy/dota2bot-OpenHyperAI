/**
 * How long a hero's trip takes, for the rows that time a leave (the pull, the rune trip and plan; the stack's start is
 * next). One estimate, so a better one (Valve's path query, rune_job PathVia) replaces it in one place: today the straight
 * line, or the legs through `via`, times PathFactor at the hero's current move speed. Walks without the factor stay
 * apart on purpose where a race or a short step is timed (RunePlan.WalkSecs, the stand-to-spot leg in RunePlan.LeaveAt,
 * JobVerbs.aggroLead). The engine has no path-time read; its lane-hit walk has no factor.
 */
import { Unit, Vector } from "bots/ts_libs/dota";
import * as FR from "bots/FunLib/humaniser/fight_readings";

export const SETTINGS = {
    /** Walking paths run longer than the straight line (`judgement`; the creep row's straight walk was late by a median
     *  0.3 s on lane walks, master offers proposal s9). */
    PathFactor: 1.2,
};

/** Seconds to walk `dist` at `speed`, the same estimate as `Eta` for callers with a distance and no unit (a rule's inputs). */
export function Secs(dist: number, speed: number): number {
    return (dist * SETTINGS.PathFactor) / math.max(1, speed);
}

/** Seconds for `u` to walk to `to`: through `via` in order when given (each leg a straight line), else straight there. */
export function Eta(u: Unit, to: Vector, via?: Vector[]): number {
    let d: number;
    if (via === undefined) d = GetUnitToLocationDistance(u, to);
    else {
        d = 0;
        let from = u.GetLocation();
        for (const p of [...via, to]) [d, from] = [d + FR.Dist(from, p), p];
    }
    return Secs(d, u.GetCurrentMovementSpeed());
}
