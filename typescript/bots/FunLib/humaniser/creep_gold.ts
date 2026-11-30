/**
 * Gold of a lane creep by kind, the one home for every row that prices a lane creep (creep_row's cast value rule, camp_take's
 * missed creeps; ARCHITECTURE rules 1 and 3). Data only.
 */

/** A lane creep's gold by kind when the API gives no bounty (`m` melee, `f` flag, `r` ranged, `s` siege): the pro read's mean face gold. */
export const CreepGold: Record<string, number> = { m: 37, f: 37, r: 47, s: 65 };

/** lane_push's creep kinds (`melee`, `flag`, `ranged`, `siege`) as the keys of `CreepGold`. */
export const KindKey: Record<string, string> = { melee: "m", flag: "f", ranged: "r", siege: "s" };
