-- One row per moment of @mid_deny_contest (`--p rows=1`; filter by game and pid): an own mid-lane creep at deny HP, the enemy mid in range, in a clean 1v1 second before 10:00.
-- Definitions in mid_deny_contest.sql and fragments/dc_rows.sql. Columns: game (label), arm, pid, hero, ehero, s, td, strict, uid, choice (from what happened), choice_ord (pro: from orders),
-- cancel, standing, fate, deny_got, e_got, lh_enemy, hit_h, cast_h, swing times (m_cr_t, m_hr_t, e_cr_t, e_hr_t), order times (o_deny, o_hero, o_creep, e_ord), amb_sw, other_sw, the state and the price.
-- Params: like, arm, game, pid, win (seconds; NULL: to the creep's death), mindur (seconds: moments at least that long, start to death), strict, edge, comp, esw. dur: start to death (s). deny_other_sw: swings that hit another own creep.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: dc_rows
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = p.game_id) AS game, p.arm, p.pid, p.hero, p.ehero, p.s, round(p.td, 2) AS td, round(p.dur, 1) AS dur, p.strict, p.uid, p.choice, p.choice_ord, p.cancel, p.standing,
    p.fate, p.deny_got, p.e_got, p.lh_enemy, p.hit_h, p.cast_h, p.spell_h, round(p.m_cr_t, 2) AS m_cr_t, round(p.m_hr_t, 2) AS m_hr_t, round(p.e_cr_t, 2) AS e_cr_t, round(p.e_hr_t, 2) AS e_hr_t,
    p.o_deny, p.o_hero, p.o_creep, p.e_ord, p.amb_sw, p.other_sw, p.deny_other_sw, p.edge, round(p.hp_m, 2) AS hp_m, round(p.hp_e, 2) AS hp_e, round(p.mana_m, 2) AS mana_m, round(p.mana_e, 2) AS mana_e,
    round(p.d_mm) AS d_mm, round(p.d_cm) AS d_cm, p.ec500, p.ac500, p.chp, round(p.hits_left, 2) AS hits_left, p.one_hit, p.comp_n, p.esw, p.esw_at,
    round(p.aggro_ord_s, 2) AS aggro_ord_s, round(p.aggro_hit_s, 2) AS aggro_hit_s,
    p.m5_dealt, p.m5_taken, p.m5_creep, p.m5_lh, p.m5_dn, p.m5_gold, p.m5_xp, p.m30_dealt, p.m30_taken, p.m30_creep, p.m30_lh, p.m30_dn, p.m30_gold, p.m30_xp,
    p.e5_dealt, p.e5_taken, p.e5_creep, p.e5_lh, p.e5_dn, p.e5_gold, p.e5_xp, p.e30_dealt, p.e30_taken, p.e30_creep, p.e30_lh, p.e30_dn, p.e30_gold, p.e30_xp
FROM dp p WHERE (:strict IS NULL OR p.strict = :strict) AND (:edge IS NULL OR p.edge_band = :edge) AND (:comp IS NULL OR p.comp = :comp) AND (:esw IS NULL OR p.esw = :esw) AND (:mindur IS NULL OR p.dur >= :mindur)
ORDER BY p.game_id, p.s, p.pid
