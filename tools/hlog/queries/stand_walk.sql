-- How late a laning hero walks in to the enemy lane creeps it gets and the ones it misses, and whether it takes the creep when it stands close, over the replay store (pro, ours, oha arms; `rows=1` gives one row per creep,
-- queries/stand_walk_rows.sql, filterable by game and pid).
-- Creeps: every enemy lane creep of the hero's lane that died from 63 s to 600 s with the hero alive, in its lane and within 1500 of it three seconds before (fragment stand_walk_rows, which holds the gap, the credit and every
-- other definition). Heroes: fragment stand_heroes: melee and ranged side-lane cores, mid, support (pos 4 and 5 in a side lane); `rg_max` (default 300) splits melee from ranged by base attack range.
-- Columns: arm, grp, cls (creep class: all, mf melee and flag, r ranged, s siege), tw (all, in: the creep's death spot within 860 of the hero's own tier-1 tower, out), cell, n (values), hg (hero-games), thin (hg under 30), mean (the
-- share for a 0/1 cell), q1, median, q3 (nearest rank), hg_sd (spread of the per-hero-game means). A hero-game is a hero in a game; its creeps are neighbours in time, so n overstates what a cell knows: read hg.
-- Cells: lh (the hero's credit: last hit by its attack, spell or unit), lh_att, lh_spell (the killing hit was its attack, its spell: the unit_hit row at the death); for each of five buckets of the gap 3 s before the death
--   b0 (0, in reach), b1 (up to 150), b2 (150 to 400), b3 (400 to 700), b4 (over 700): n_b<i> (n = the bucket's creeps; mean is 1), lh_b<i> and att_b<i> (the last-hit and attack-last-hit share of the bucket's creeps);
--   n_p<i> and lh_p<i> (the same five buckets of the proxy gap 2 s before the death to the creep's DEATH SPOT, `pg2` in the rows: what the bot logs can compute, for the twin of a log's rows);
--   gap<K>_lh and gap<K>_miss (K = 5, 4, 3, 2, 1, 0: the gap K s before the death, over the creeps the hero last hit and the ones it did not); d3 (distance 3 s before); reach_s (attack last hits: seconds before the death since
--   which the hero was in reach; n those with a value), reach_cap (share of them in reach for the whole 10 s read), ec_in_0, ec_in_1, ec_in_2 (attack last hits: share with 0, 1, 2 or more enemy heroes whose range + 98 covered
--   the hero when it came into reach); no_reach (attack last hits not in reach at the death's own sample: swing or position slack, not walk-in).
-- Params: like, arm, game, pid, rg_max. Gap: distance less the hero's base attack range less 98, floored at 0.
WITH
-- include: replay_heroes
-- include: side_window
-- include: stand_heroes
-- include: lane_t1
-- include: stand_walk_rows
cl(cls) AS (VALUES ('all'), ('mf'), ('r'), ('s')),
tv(tw) AS (VALUES ('all'), ('in'), ('out')),
sv AS MATERIALIZED (
    SELECT s.*, c.cls, t.tw, s.game_id * 16 + s.pid AS k,
        CASE WHEN s.g3 = 0 THEN 0 WHEN s.g3 <= 150 THEN 1 WHEN s.g3 <= 400 THEN 2 WHEN s.g3 <= 700 THEN 3 ELSE 4 END AS b,
        CASE WHEN s.pg2 IS NULL THEN NULL WHEN s.pg2 = 0 THEN 0 WHEN s.pg2 <= 150 THEN 1 WHEN s.pg2 <= 400 THEN 2 WHEN s.pg2 <= 700 THEN 3 ELSE 4 END AS pb
    FROM sw s JOIN cl c ON c.cls = 'all' OR c.cls = CASE WHEN s.ctype IN ('melee', 'flag') THEN 'mf' WHEN s.ctype = 'ranged' THEN 'r' ELSE 's' END
        JOIN tv t ON t.tw = 'all' OR t.tw = CASE WHEN s.in_tw THEN 'in' ELSE 'out' END
),
qv AS (
    SELECT arm, grp, cls AS d1, tw AS d2, 'lh' AS cell, k, lh AS v FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'lh_att', k, kill IS 'attack' FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'lh_spell', k, kill IS 'spell' FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'd3', k, d3 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'n_p' || pb, k, 1 FROM sv WHERE pb IS NOT NULL
    UNION ALL SELECT arm, grp, cls, tw, 'lh_p' || pb, k, lh FROM sv WHERE pb IS NOT NULL
    UNION ALL SELECT arm, grp, cls, tw, 'n_b' || b, k, 1 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'lh_b' || b, k, lh FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'att_b' || b, k, kill IS 'attack' FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'gap5_' || CASE WHEN lh = 1 THEN 'lh' ELSE 'miss' END, k, g5 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'gap4_' || CASE WHEN lh = 1 THEN 'lh' ELSE 'miss' END, k, g4 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'gap3_' || CASE WHEN lh = 1 THEN 'lh' ELSE 'miss' END, k, g3 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'gap2_' || CASE WHEN lh = 1 THEN 'lh' ELSE 'miss' END, k, g2 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'gap1_' || CASE WHEN lh = 1 THEN 'lh' ELSE 'miss' END, k, g1 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'gap0_' || CASE WHEN lh = 1 THEN 'lh' ELSE 'miss' END, k, g0 FROM sv
    UNION ALL SELECT arm, grp, cls, tw, 'reach_s', k, reach_s FROM sv WHERE kill IS 'attack'
    UNION ALL SELECT arm, grp, cls, tw, 'reach_cap', k, reach_cap FROM sv WHERE kill IS 'attack' AND reach_s IS NOT NULL
    UNION ALL SELECT arm, grp, cls, tw, 'no_reach', k, reach_s IS NULL FROM sv WHERE kill IS 'attack'
    UNION ALL SELECT arm, grp, cls, tw, 'ec_in_0', k, ec_in = 0 FROM sv WHERE kill IS 'attack' AND ec_in IS NOT NULL
    UNION ALL SELECT arm, grp, cls, tw, 'ec_in_1', k, ec_in = 1 FROM sv WHERE kill IS 'attack' AND ec_in IS NOT NULL
    UNION ALL SELECT arm, grp, cls, tw, 'ec_in_2', k, ec_in >= 2 FROM sv WHERE kill IS 'attack' AND ec_in IS NOT NULL
),
-- include: stand_cells
SELECT arm, grp, d1 AS cls, d2 AS tw, cell, n, hg, thin, round(mean, 4) AS mean, round(q1, 1) AS q1, round(median, 1) AS median, round(q3, 1) AS q3, round(hg_sd, 3) AS hg_sd
FROM cs ORDER BY arm, grp, cls, tw, cell
