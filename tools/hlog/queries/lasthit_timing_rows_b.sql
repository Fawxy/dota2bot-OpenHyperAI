-- Part B's rows of @lasthit_timing (`--p rows=b`): one per enemy lane creep of the mid lane that died in a clean second before 10:00 with both mids within base
-- attack range + 300 of it in its last 2 s (lasthit_timing.sql, fragments/lt_race.sql). Columns: game (label), arm and pid, hero (the mid that could
-- last-hit it), epid (the mid that could deny it), uid, td (s), outcome (lh, denied, other), m_sw, e_sw (each one's swing start minus td, s; null: no swing
-- found), m_land, e_land (1: the swing landed at its `lat`, 0: mid-swing when the creep died), m_d, e_d (distance to the creep's death spot at the death),
-- m_hp_x, e_hp_x (the creep's HP at the swing start in that mid's median hits), lead (s the winner's swing started before the loser's; outcome lh or denied
-- with both swings found).
-- Params: like, arm, game, as @mid_creeps.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_creep_opps
-- include: lt_hits
-- include: lt_race
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = b.game_id) AS game, b.arm, b.pid, b.hero, b.epid, b.uid, round(b.td, 2) AS td, b.o AS outcome,
    round(b.m_sw, 2) AS m_sw, round(b.e_sw, 2) AS e_sw, b.m_land, b.e_land, round(b.m_d) AS m_d, round(b.e_d) AS e_d, round(b.m_hp_x, 2) AS m_hp_x, round(b.e_hp_x, 2) AS e_hp_x,
    CASE WHEN b.m_sw IS NULL OR b.e_sw IS NULL THEN NULL WHEN b.o = 'lh' THEN round(b.e_sw - b.m_sw, 2) WHEN b.o = 'denied' THEN round(b.m_sw - b.e_sw, 2) END AS lead
FROM tb b ORDER BY b.game_id, b.td
