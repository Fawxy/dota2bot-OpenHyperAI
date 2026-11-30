/**
 * Gold a neutral creep pays its killer, by the camp's type. Required, not a fallback: a camp in fog returns no neutrals, so the
 * rule that prices a take has nothing live to read.
 *
 * Source: the replay store (~/.dotactl/replays/replays.sqlite), 50 professional games, neutrals killed by a hero before 10:00
 * with a camp idx, camp type from tools/hlog/camp_boxes.json. A neutral's gold is the `hero_gain` row of reason 14 (gold,
 * `hlog.js schema reasons`) for the killing pid within 0.12 s of the neutral's `rp_unit.t1`; neutrals with two such rows at
 * once are left out (which row is whose is not known). Mean of the rest, n a type: small 847, medium 739, large 862, ancient 96.
 * Over every kill including the ambiguous ones the means are 16.7, 20.1, 30.9 and 37.0 (n 1,487, 2,543, 1,579, 492).
 * Pro players against pros, so not what our heroes get from the lane's side camps; the shadow logs the gold it used.
 */
import type { CampType } from "bots/FunLib/humaniser/camps";

export const NeutralGold: Record<CampType, number> = { small: 17.5, medium: 21.6, large: 36.5, ancient: 46.8 };
