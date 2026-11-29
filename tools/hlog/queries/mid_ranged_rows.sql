-- One row per enemy ranged mid-lane creep that died before 10:00 outside the reach (860) of the mid's own tier-1 tower, the mid's last hits included (`--p rows=1` of @mid_ranged; filter by game and pid).
-- Definitions in mid_ranged.sql and fragments/mr_rows.sql. Columns: game, arm, pid, hero, ranged (the mid's), ehero, eranged, td, minute, uid, who, out (lh, or @mid_missed's link), cause, detail, clean (the death second is a clean
-- 1v1 second), clean5 (the same at s5), then at s5 (T-5) and s2 (T-2): d, def (reach deficit), cbf (creep behind its own front), cpm (creep past the mid's front), own_f, en_f, ec500, ne_d, emd, ehit, hp, ehp (suffix _5, _2);
-- def_l, mid_adv, cr_adv, close; draw, ordk, draw_dt (s before T), draw_n, intr_n, ao_n, ord_n, canc_n, draw_nc (enemy creeps in the aggro radius at the draw), draw_swung, draw_cd (the mid's distance to this creep at the draw), draw_tdef, draw_cn (s from order to cancel), draw_tp, cr_resp;
-- inf_n, inf, inf_dt (inferred draw); kinf (the inflictor of the mid's killing hit, '' an attack), cr_pre; price dmg_in3, dmg_out3, creep3, deaths3, ld10, eld10. Params: like, arm, game, pid, chance, clean, aggro, spell, still.
WITH
-- include: replay_heroes
-- include: mid_window
mm_scope AS (SELECT 'ranged' AS ctype, 0 AS reach),
-- include: mm_rows
-- include: mr_rows
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = r.game_id) AS game, r.arm, r.pid, r.hero, r.ranged, r.ehero, r.eranged, round(r.td, 2) AS td, r.minute, r.uid, r.who, r.out, r.cause, r.detail, r.clean, r.clean5,
    round(r.d_5) AS d_5, round(r.def_5) AS def_5, round(r.cbf_5) AS cbf_5, round(r.cpm_5) AS cpm_5, r.own_f_5, r.en_f_5, r.ec500_5, r.ne_d_5, round(r.emd_5) AS emd_5, r.ehit_5, round(r.hp_5, 2) AS hp_5, round(r.ehp_5, 2) AS ehp_5,
    round(r.d_2) AS d_2, round(r.def_2) AS def_2, round(r.cbf_2) AS cbf_2, round(r.cpm_2) AS cpm_2, r.own_f_2, r.en_f_2, r.ec500_2, r.ne_d_2, round(r.emd_2) AS emd_2, r.ehit_2, round(r.hp_2, 2) AS hp_2, round(r.ehp_2, 2) AS ehp_2,
    round(r.def_l) AS def_l, round(r.mid_adv) AS mid_adv, round(r.cr_adv) AS cr_adv, r.close,
    r.draw, r.ordk, round(r.draw_dt, 2) AS draw_dt, r.draw_n, r.intr_n, r.ao_n, r.ord_n, r.canc_n, r.draw_nc, r.draw_swung, round(r.draw_cd) AS draw_cd, round(r.draw_tdef) AS draw_tdef, round(r.draw_cn, 2) AS draw_cn, r.draw_tp, round(r.cr_resp) AS cr_resp,
    r.inf_n, r.inf, r.inf_dt, r.kinf, round(r.cr_pre) AS cr_pre, round(r.cr_resp5) AS cr_resp5, r.w_in, r.w_pull, r.dw_in, r.dw_pull, r.dmg_in3, r.dmg_out3, r.creep3, r.deaths3, r.ld10, r.eld10
FROM mr r WHERE (:spell IS NULL OR coalesce(r.kinf <> '', 0) = :spell) AND (:still IS NULL OR coalesce(r.cr_pre < 100, 0) = :still) ORDER BY r.game_id, r.td, r.pid
