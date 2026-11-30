/**
 * Gold a neutral creep pays its killer, by the camp's type. Required, not a fallback: a camp in fog returns no neutrals, so the
 * rule that prices a take has nothing live to read.
 *
 * Source: the replay store (~/.dotactl/replays/replays.sqlite), `games` whose label is `pro_%` or `pub_%` (`_` escaped: 50 games, all `pro_`; an
 * unescaped `pro_%` also matches 54 `prob...` games, which are not pro replays and are not used). A neutral is an `rp_unit` row with kind `neutral`, end
 * `death`, by_kind `hero`, `t1` under 600 and a camp idx; its camp type is `tools/hlog/camp_boxes.json`'s by that idx. Its gold is the
 * `hero_gain` row (kind `gold`, reason 14, `hlog.js schema reasons`) for the killing pid (`by_pid`) within 0.12 s of `t1`; a neutral
 * with two such rows is left out (which is whose is not known). The number is the mean of the rest, n a type: small 847, medium 739,
 * large 862, ancient 96. Without the one-row rule the means are 16.7, 20.1, 30.9 and 37.0 (n 1,487, 2,543, 1,579, 492).
 * Pro players against pros, so not what our heroes get from the lane's side camps; the shadow logs the gold it used.
 */
import type { CampType } from "bots/FunLib/humaniser/camps";

export const NeutralGold: Record<CampType, number> = { small: 17.5, medium: 21.6, large: 36.5, ancient: 46.8 };
