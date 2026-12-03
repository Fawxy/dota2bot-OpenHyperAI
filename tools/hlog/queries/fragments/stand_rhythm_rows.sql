-- Fragment (`-- include: stand_rhythm_rows`, after stand_heroes, lane_t1, stand_walk_rows and stand_class_rows; params as those): the forward stints and the spots after last hits of @stand_rhythm.
-- rh_rc: every lane creep's unit_pos with its team, from 58 s to 612 s. rh_d: each laning hero-second of stand_class_rows' sc_s with `dmin`, the distance to the nearest enemy lane creep (any lane; NULL when none is alive) and f = 1 when it is
-- within base attack range + 300 (forward). rh_st: the forward stints (f = 1 over consecutive seconds of the hero's rows: a second the hero is dead or out of its lane ends one), one row each: game_id, pid, arm, grp, a (first second), b (last), len.
-- rh_aw: the spells between two stints with no second missing between them (away_len); a spell that ends in the hero's death or in leaving the lane is not one.
-- rh_ah: each attack last hit of the hero (stand_walk_rows' sw, kill = attack): the hero's distance (rs_hero position at the whole second) to the nearest enemy lane creep alive at second round(td) + K, K = 1, 2, 3, 5 (the whole second
-- nearest the death plus K, so each K is within half a second of K s; NULL when the hero is dead at it), and f at each. The creep the hero killed is not alive then. Ends with a comma.
rh_rc AS MATERIALIZED (
    SELECT u.game_id, u.t, r.team, u.x, u.y FROM unit_pos u JOIN rp_unit r ON r.game_id = u.game_id AND r.uid = u.uid
    WHERE r.kind = 'lane' AND u.t >= 58 AND u.t <= 612 AND u.game_id IN (SELECT game_id FROM sg WHERE grp IS NOT NULL)
),
rh_d AS MATERIALIZED (
    SELECT s.game_id, s.pid, s.arm, s.grp, s.s, s.rg, min(sqrt((c.x - s.x) * (c.x - s.x) + (c.y - s.y) * (c.y - s.y))) AS dmin
    FROM sc_s s LEFT JOIN rh_rc c ON c.game_id = s.game_id AND c.t = s.s AND c.team = s.eteam
    GROUP BY s.game_id, s.pid, s.s
),
rh_f AS MATERIALIZED (
    SELECT *, coalesce(dmin <= rg + 300, 0) AS f, s - row_number() OVER (PARTITION BY game_id, pid, coalesce(dmin <= rg + 300, 0) ORDER BY s) AS isl FROM rh_d
),
rh_is AS MATERIALIZED (
    SELECT game_id, pid, arm, grp, f, min(s) AS a, max(s) AS b, count(*) AS len FROM rh_f GROUP BY game_id, pid, f, isl
),
rh_st AS MATERIALIZED (SELECT game_id, pid, arm, grp, a, b, len FROM rh_is WHERE f = 1),
rh_aw AS MATERIALIZED (
    SELECT w.game_id, w.pid, w.arm, w.grp, w.len FROM rh_is w
    WHERE w.f = 0 AND EXISTS (SELECT 1 FROM rh_st x WHERE x.game_id = w.game_id AND x.pid = w.pid AND x.b = w.a - 1)
        AND EXISTS (SELECT 1 FROM rh_st y WHERE y.game_id = w.game_id AND y.pid = w.pid AND y.a = w.b + 1)
),
rh_ah AS MATERIALIZED (
    SELECT h.game_id, h.pid, h.arm, h.grp, h.uid, k.k, e.x AS hx, e.y AS hy, CAST(round(h.td) AS INT) + k.k AS s, h.rg
    FROM sw h CROSS JOIN (SELECT 1 AS k UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 5) k
        JOIN rs_hero e ON e.game_id = h.game_id AND e.pid = h.pid AND e.t = CAST(round(h.td) AS INT) + k.k
    WHERE h.lh = 1 AND h.kill = 'attack'
),
rh_al AS MATERIALIZED (
    SELECT a.game_id, a.pid, a.arm, a.grp, a.uid, a.k, a.rg, min(sqrt((c.x - a.hx) * (c.x - a.hx) + (c.y - a.hy) * (c.y - a.hy))) AS d
    FROM rh_ah a JOIN sg g ON g.game_id = a.game_id AND g.pid = a.pid JOIN rh_rc c ON c.game_id = a.game_id AND c.t = a.s AND c.team = g.eteam
    GROUP BY a.game_id, a.pid, a.uid, a.k
),
