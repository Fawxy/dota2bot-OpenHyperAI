-- Whether a laning hero holds a spot near the enemy lane creeps or goes in and out, over the replay store (pro, ours, oha; `rows=1` is not offered: the cells come from stints and last hits).
-- A forward stint: consecutive laning seconds (fragment stand_class_rows' sc_s: from :from to :until, hero alive and in its lane) with the hero within its base attack range + 300 of the nearest enemy lane creep of any lane
-- (fragment stand_rhythm_rows). A second the hero is dead or out of its lane ends a stint; a stint cut by the 1:00 or 10:00 edge is kept.
-- Columns: arm, grp, cell, n, hg, thin, mean, q1, median, q3, hg_sd (fragment stand_cells; read hg, a hero-game's values are not independent). Cells: stint_len (s; one value a stint), stints_pm (stints a minute of the hero's laning seconds;
-- one value a hero-game), fwd_share (share of laning seconds forward; one value a second), away_len (s between two stints, both in the window, no second missing between), and for each attack last hit of the hero (stand_walk_rows' kill = attack):
-- after<K> (K = 1, 2, 3, 5: the hero's distance to the nearest enemy lane creep at the whole second nearest the death plus K, game units) and fwd_after<K> (share of those within base range + 300).
-- Params: like, arm, game, pid, from, until, rg_max.
WITH
-- include: replay_heroes
-- include: side_window
-- include: stand_heroes
-- include: lane_t1
-- include: stand_walk_rows
-- include: stand_class_rows
-- include: stand_rhythm_rows
qv AS (
    SELECT arm, grp, 'all' AS d1, 'all' AS d2, 'stint_len' AS cell, game_id * 16 + pid AS k, len AS v FROM rh_st
    UNION ALL SELECT arm, grp, 'all', 'all', 'away_len', game_id * 16 + pid, len FROM rh_aw
    UNION ALL SELECT arm, grp, 'all', 'all', 'fwd_share', game_id * 16 + pid, f FROM rh_f
    UNION ALL SELECT s.arm, s.grp, 'all', 'all', 'stints_pm', s.game_id * 16 + s.pid, 60.0 * coalesce(t.n, 0) / s.secs
        FROM (SELECT game_id, pid, arm, grp, count(*) AS secs FROM rh_f GROUP BY game_id, pid) s
        LEFT JOIN (SELECT game_id, pid, count(*) AS n FROM rh_st GROUP BY game_id, pid) t ON t.game_id = s.game_id AND t.pid = s.pid
    UNION ALL SELECT l.arm, l.grp, 'all', 'all', 'after' || l.k, l.game_id * 16 + l.pid, l.d FROM rh_al l
    UNION ALL SELECT l.arm, l.grp, 'all', 'all', 'fwd_after' || l.k, l.game_id * 16 + l.pid, l.d <= l.rg + 300 FROM rh_al l
),
-- include: stand_cells
SELECT arm, grp, cell, n, hg, thin, round(mean, 4) AS mean, round(q1, 1) AS q1, round(median, 1) AS median, round(q3, 1) AS q3, round(hg_sd, 3) AS hg_sd FROM cs ORDER BY arm, grp, cell
