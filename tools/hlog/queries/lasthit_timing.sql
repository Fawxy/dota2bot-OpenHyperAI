-- How the mid times last hits in three situations where our mid loses creeps, in @mid_creeps' mids, clean 1v1 windows and outcome classes (before 10:00),
-- over the replay store with creep HP traces and tower shots (creep_hp, tower_shot) and the heroes' attack times (hero_pos.lat). Summary cells (this query;
-- `rows=1` gives Part A's rows, `rows=b` Part B's, `rows=c` Part C's, queries/lasthit_timing_rows*.sql).
-- Columns: arm (pro, ours, oha), cell, n (the cell's denominator, in its own unit), value. Params: like, arm, game, as @mid_creeps.
-- Mids, clean seconds, outcome classes (lh, denied, other_hero, creep_or_tower, unknown) and the creep's `way`: as @mid_creeps (fragments mid_window and
-- mid_creep_opps). Only creeps of the mid lane (rp_unit.lane) in Parts A and B.
-- A. Under our own tower (fragment lt_hits): an enemy lane creep that took at least one shot from the mid's own team's tower (tower_shot: the shots that
--    landed; see replay.js), died in a clean second before 10:00, with the mid alive and within 1500 of it at its first shot. Outcome: lh (the mid), tower
--    (a tower killed it), denied (the enemy mid), other. The mid's hits on it are its attack hits matched to the creep's HP trace. Cells: a_creeps (n games;
--    value creeps), a_share_<outcome> (n creeps; also `melee` and `ranged` cuts, rp_unit.type), a_hits_per_creep (n creeps), a_no_hit_share,
--    a_first_hit_lead_<q1|median|q3> (s before the death of the mid's first hit; n creeps hit), a_first_hit_before_shot_<1|2|3|later> (share of creeps hit
--    whose first hit came before the creep's 1st, 2nd, 3rd, or a later tower shot), a_hp_tower_<q1|median|q3> (the creep's HP just before the mid's last hit
--    that did not kill it, in the tower's damage on it after armour; n creeps with such a hit). The hit's time against the next shot, and its HP in the
--    mid's own hits, are in the rows.
-- B. Deny race (fragment lt_race): an enemy lane creep of the mid's lane where, at floor(td) - 1 and floor(td), both mids stood within their base attack
--    range + 300 of it. The arm is the mid that could last-hit it. Outcome: lh, denied, other. A mid's swing start is read from lat and the act flag (header
--    of lt_race.sql). Cells: b_creeps (n games), b_share_<outcome> (n creeps), b_both_swings (share of creeps with both mids' swing starts found), b_won_lh
--    (share lh of those lh or denied), b_lead_<q1|median|q3> (s the winner's swing started before the loser's, over creeps lh or denied with both found; n
--    those), b_hp_winner_<q1|median|q3> (the creep's HP at the winner's swing start in the winner's median hits; n found).
-- C. Position and chain (fragment lt_race): each mid last hit by attack. Cells: c_lh (n games; value hits), c_<reach_lead|face_err|chain_gap|next_ready>_<q1|
--    median|q3> (n the hits with the value), c_reach_cap (share of last hits where the mid was in reach for the whole 10 s read), c_next_ready_share.
-- Quartiles are the nearest rank.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_creep_opps
-- include: lt_hits
-- include: lt_race
lga AS (SELECT arm, count(DISTINCT game_id) AS games FROM mp WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) GROUP BY arm),
av(arm, what, v) AS (
    SELECT t.arm, 'a_hp_tower', a.hp_tw FROM ta t JOIN ta2 a ON a.game_id = t.game_id AND a.uid = t.uid WHERE a.hp_tw IS NOT NULL
    UNION ALL SELECT t.arm, 'a_first_hit_lead', a.lead FROM ta t JOIN ta2 a ON a.game_id = t.game_id AND a.uid = t.uid WHERE a.hits > 0
    UNION ALL SELECT arm, 'b_lead', CASE o WHEN 'lh' THEN e_sw - m_sw ELSE m_sw - e_sw END FROM tb WHERE o IN ('lh', 'denied') AND m_sw IS NOT NULL AND e_sw IS NOT NULL
    UNION ALL SELECT arm, 'b_hp_winner', CASE o WHEN 'lh' THEN m_hp_x ELSE e_hp_x END FROM tb WHERE o IN ('lh', 'denied') AND CASE o WHEN 'lh' THEN m_hp_x ELSE e_hp_x END IS NOT NULL
    UNION ALL SELECT arm, 'c_reach_lead', reach_lead FROM tc WHERE reach_lead IS NOT NULL
    UNION ALL SELECT arm, 'c_face_err', face_err FROM tc WHERE face_err IS NOT NULL
    UNION ALL SELECT arm, 'c_chain_gap', chain_gap FROM tc WHERE chain_gap IS NOT NULL
    UNION ALL SELECT arm, 'c_next_ready', next_ready FROM tc WHERE next_ready IS NOT NULL
),
q AS (SELECT arm, what, v, row_number() OVER (PARTITION BY arm, what ORDER BY v) AS rn, count(*) OVER (PARTITION BY arm, what) AS n FROM av),
pct(label, p) AS (VALUES ('q1', 0.25), ('median', 0.5), ('q3', 0.75)),
outs_a(o) AS (VALUES ('lh'), ('tower'), ('denied'), ('other')),
outs_b(o) AS (VALUES ('lh'), ('denied'), ('other')),
acut AS (SELECT arm, o, 'all' AS k FROM ta UNION ALL SELECT arm, o, CASE WHEN type = 'melee' THEN 'melee' ELSE 'ranged' END FROM ta WHERE type IN ('melee', 'ranged')),
ac AS (SELECT arm, k, count(*) AS n FROM acut GROUP BY 1, 2),
ao AS (SELECT arm, k, o, count(*) AS c FROM acut GROUP BY 1, 2, 3),
a2 AS (SELECT t.arm, count(*) AS n, sum(a.hits) AS hits, sum(a.hits = 0) AS nohit, sum(a.hits > 0) AS hit,
    sum(a.hits > 0 AND a.shots_before = 0) AS s1, sum(a.hits > 0 AND a.shots_before = 1) AS s2, sum(a.hits > 0 AND a.shots_before = 2) AS s3, sum(a.hits > 0 AND a.shots_before >= 3) AS s4
    FROM ta t JOIN ta2 a ON a.game_id = t.game_id AND a.uid = t.uid GROUP BY t.arm),
bc AS (SELECT arm, count(*) AS n, sum(m_sw IS NOT NULL AND e_sw IS NOT NULL) AS both_sw, sum(o IN ('lh', 'denied') AND m_sw IS NOT NULL AND e_sw IS NOT NULL) AS dec,
    sum(o = 'lh' AND m_sw IS NOT NULL AND e_sw IS NOT NULL) AS won FROM tb GROUP BY arm),
bo AS (SELECT arm, o, count(*) AS c FROM tb GROUP BY 1, 2),
cc AS (SELECT arm, count(*) AS n, sum(reach_cap) AS cap, count(reach_lead) AS nr FROM tc GROUP BY arm)
SELECT arm, cell, n, round(value, 4) AS value FROM (
    SELECT l.arm, 'a_creeps' AS cell, l.games AS n, a.n AS value FROM lga l JOIN ac a ON a.arm = l.arm AND a.k = 'all'
    UNION ALL SELECT a.arm, 'a_share_' || o.o || CASE WHEN a.k = 'all' THEN '' ELSE ' ' || a.k END, a.n, 1.0 * coalesce(x.c, 0) / a.n FROM ac a CROSS JOIN outs_a o LEFT JOIN ao x ON x.arm = a.arm AND x.k = a.k AND x.o = o.o
    UNION ALL SELECT arm, 'a_hits_per_creep', n, 1.0 * hits / n FROM a2
    UNION ALL SELECT arm, 'a_no_hit_share', n, 1.0 * nohit / n FROM a2
    UNION ALL SELECT arm, 'a_first_hit_before_shot_1', hit, 1.0 * s1 / hit FROM a2 WHERE hit > 0
    UNION ALL SELECT arm, 'a_first_hit_before_shot_2', hit, 1.0 * s2 / hit FROM a2 WHERE hit > 0
    UNION ALL SELECT arm, 'a_first_hit_before_shot_3', hit, 1.0 * s3 / hit FROM a2 WHERE hit > 0
    UNION ALL SELECT arm, 'a_first_hit_before_shot_later', hit, 1.0 * s4 / hit FROM a2 WHERE hit > 0
    UNION ALL SELECT l.arm, 'b_creeps', l.games, b.n FROM lga l JOIN bc b ON b.arm = l.arm
    UNION ALL SELECT b.arm, 'b_share_' || o.o, b.n, 1.0 * coalesce(x.c, 0) / b.n FROM bc b CROSS JOIN outs_b o LEFT JOIN bo x ON x.arm = b.arm AND x.o = o.o
    UNION ALL SELECT arm, 'b_both_swings', n, 1.0 * both_sw / n FROM bc
    UNION ALL SELECT arm, 'b_won_lh', dec, 1.0 * won / dec FROM bc WHERE dec > 0
    UNION ALL SELECT l.arm, 'c_lh', l.games, c.n FROM lga l JOIN cc c ON c.arm = l.arm
    UNION ALL SELECT arm, 'c_reach_cap', n, 1.0 * cap / nr FROM cc WHERE nr > 0
    UNION ALL SELECT q.arm, q.what || '_' || p.label, q.n, q.v FROM q JOIN pct p ON q.rn = CAST(q.n * p.p + 0.999999 AS INT)
    UNION ALL SELECT arm, 'c_next_ready_share', count(*), avg(v) FROM av WHERE what = 'c_next_ready' GROUP BY arm
) WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) ORDER BY arm, cell
