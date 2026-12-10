/**
 * Stock push mode's hook (`aba_push` GetPushDesireHelper): the lane a hero's push goes to. Before 30:00 stock gives a core the
 * same push desire on all three lanes, so Valve's tie-break picks one (push_top in most of the seconds); a lane named here takes
 * stock's desire and the other two lanes 0, which resolves that tie and raises no push desire against any other mode.
 * Undefined is stock's own choice (`WhichLaneToPush`), and is all it answers until a switch fills it.
 */
import { Lane, Unit } from "bots/ts_libs/dota";

export function LaneFor(_bot: Unit): Lane | undefined {
    return undefined;
}
