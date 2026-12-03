-- Fragment (`-- include: stand_walk_rows`, after stand_heroes and lane_t1; params arm, pid): @stand_walk's rows, one per (hero of a group, enemy lane creep of its lane that died from 63 s to 600 s) with the hero alive, in its lane
-- (rs_hero.lane) and within 1500 of the creep three seconds before the death (the whole second at or before td - 3 for the lane and life, the 5 Hz hero_pos sample nearest td - 3 for the distance).
-- sw(game_id, pid, arm, grp, hero, pos, lane, team, eteam, rg, uid, ctype, td, x1, y1, in_tw, lh, owned, kill, d3, g5, g4, g3, g2, g1, g0, pg2, reach_s, reach_cap, ec_in, hv3), distances in game units:
--   lh: the hero's credit (by_own, or by_kind hero, as fragment sm_rows' `lh`); owned: by_own = pid (a unit of the hero took it); kill: for a lh not owned, the killing hit (the hero's unit_hit on a lane creep of the name and
--   team within 0.06 s of the death, the latest): attack (no inflictor) or spell; NULL when no such row. in_tw: the death spot within 860 of the hero's own tier-1 tower of the lane (mtl).
--   Gap gK = max(0, distance - base attack range - 98) at K s before the death (hero_pos at the 0.2 s sample nearest, the creep's position interpolated between unit_pos seconds and, past its last second, towards its death spot),
--   NULL when the hero has no sample (dead) or the creep is not yet spawned.
--   pg2: the proxy the bot logs allow (they hold no creep position before the death): max(0, the hero's distance 2 s before the death to the creep's DEATH SPOT - base attack range - 98), NULL when the hero has no sample.
--   reach_s: for an attack last hit, the seconds before the death since which the gap was 0 at every 0.2 s sample up to the death (NULL when it was over 0 at the death's sample; 10 when it was 0 over the whole 10 s read,
--   reach_cap = 1). ec_in: enemy heroes alive whose own base range + 98 covers the hero at the start of that stretch. hv3: the enemy team does not see the hero at the sample nearest td - 3 (1 unseen, 0 seen; hero_pos
--   v2 and v3 are the visibility to Radiant and Dire; NULL when the hero has no sample).
-- Ends with a comma.
sj(j) AS (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13), (14), (15), (16), (17), (18), (19), (20), (21), (22), (23), (24), (25), (26), (27), (28), (29), (30), (31), (32), (33), (34), (35), (36), (37), (38), (39), (40), (41), (42), (43), (44), (45), (46), (47), (48), (49), (50)),
sw0 AS MATERIALIZED (
    SELECT g.game_id, g.pid, g.arm, g.grp, g.hero, g.pos, g.lane, g.team, g.eteam, g.rg, u.uid, u.name, u.type AS ctype, u.t1 AS td, u.x1, u.y1,
        u.team AS cteam, coalesce(u.by_own = g.pid, 0) AS owned,
        CASE WHEN (u.by_own = g.pid AND u.by_team <> u.team) OR (u.by_kind = 'hero' AND u.by_pid = g.pid) THEN 1 ELSE 0 END AS lh
    FROM sg g CROSS JOIN rp_unit u ON u.game_id = g.game_id AND u.team = g.eteam
    WHERE g.grp IS NOT NULL AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || g.arm || ',') > 0) AND (:pid IS NULL OR g.pid = :pid)
        AND u.kind = 'lane' AND u.lane = g.lane AND u.end = 'death' AND u.t1 >= 63 AND u.t1 < 600
),
sw1 AS MATERIALIZED (
    SELECT c.*, CASE WHEN c.lh = 1 AND c.owned = 0 THEN (
            SELECT CASE WHEN coalesce(h.inf, '') = '' THEN 'attack' ELSE 'spell' END FROM unit_hit h
            WHERE h.game_id = c.game_id AND h.t BETWEEN c.td - 0.06 AND c.td + 0.06 AND h.ap = c.pid AND h.ak = 'hero' AND h.tk = 'lane' AND h.tn = c.name AND h.tt = c.cteam
            ORDER BY h.t DESC LIMIT 1) END AS kill
    FROM sw0 c JOIN rs_hero r ON r.game_id = c.game_id AND r.pid = c.pid AND r.t = CAST(c.td - 3 AS INT) AND r.lane = c.lane
),
swx AS MATERIALIZED (
    SELECT q.game_id, q.pid, q.uid, q.j, p.x AS hx, p.y AS hy, p.v2, p.v3,
        max(0.0, sqrt((p.x - q.cx) * (p.x - q.cx) + (p.y - q.cy) * (p.y - q.cy)) - q.rg - 98) AS gap,
        sqrt((p.x - q.cx) * (p.x - q.cx) + (p.y - q.cy) * (p.y - q.cy)) AS d
    FROM (
        SELECT c.game_id, c.pid, c.uid, c.rg, j.j, c.td - 0.2 * j.j AS tt,
            CASE WHEN j.j = 0 THEN c.x1 WHEN a0.x IS NULL THEN NULL ELSE a0.x + (coalesce(a1.x, c.x1) - a0.x) * min(1.0, (c.td - 0.2 * j.j - CAST(c.td - 0.2 * j.j AS INT)) / CASE WHEN a1.x IS NULL THEN max(c.td - CAST(c.td - 0.2 * j.j AS INT), 0.001) ELSE 1.0 END) END AS cx,
            CASE WHEN j.j = 0 THEN c.y1 WHEN a0.x IS NULL THEN NULL ELSE a0.y + (coalesce(a1.y, c.y1) - a0.y) * min(1.0, (c.td - 0.2 * j.j - CAST(c.td - 0.2 * j.j AS INT)) / CASE WHEN a1.x IS NULL THEN max(c.td - CAST(c.td - 0.2 * j.j AS INT), 0.001) ELSE 1.0 END) END AS cy
        FROM sw1 c CROSS JOIN sj j
            LEFT JOIN unit_pos a0 ON a0.game_id = c.game_id AND a0.uid = c.uid AND a0.t = CAST(c.td - 0.2 * j.j AS INT)
            LEFT JOIN unit_pos a1 ON a1.game_id = c.game_id AND a1.uid = c.uid AND a1.t = CAST(c.td - 0.2 * j.j AS INT) + 1
    ) q
        LEFT JOIN hero_pos p ON p.game_id = q.game_id AND p.pid = q.pid AND p.t = CAST(round(q.tt * 5) AS INT) / 5.0
),
swa AS MATERIALIZED (
    SELECT game_id, pid, uid,
        max(CASE WHEN j = 10 THEN hx END) AS hx2, max(CASE WHEN j = 10 THEN hy END) AS hy2,
        max(CASE WHEN j = 15 THEN d END) AS d3, max(CASE WHEN j = 25 THEN gap END) AS g5, max(CASE WHEN j = 20 THEN gap END) AS g4, max(CASE WHEN j = 15 THEN gap END) AS g3,
        max(CASE WHEN j = 10 THEN gap END) AS g2, max(CASE WHEN j = 5 THEN gap END) AS g1, max(CASE WHEN j = 0 THEN gap END) AS g0,
        max(CASE WHEN j = 15 THEN CASE WHEN v2 IS NULL THEN NULL ELSE 1 END END) AS has3, min(CASE WHEN gap IS NULL OR gap > 0 THEN j END) AS jstar
    FROM swx GROUP BY game_id, pid, uid
),
sw AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.arm, c.grp, c.hero, c.pos, c.lane, c.team, c.eteam, c.rg, c.uid, c.ctype, c.td, c.x1, c.y1,
        sqrt((c.x1 - o.x) * (c.x1 - o.x) + (c.y1 - o.y) * (c.y1 - o.y)) <= 860 AS in_tw, c.lh, c.owned, c.kill, a.d3, a.g5, a.g4, a.g3, a.g2, a.g1, a.g0,
        CASE WHEN a.hx2 IS NULL THEN NULL ELSE max(0.0, sqrt((a.hx2 - c.x1) * (a.hx2 - c.x1) + (a.hy2 - c.y1) * (a.hy2 - c.y1)) - c.rg - 98) END AS pg2,
        CASE WHEN c.kill IS NOT 'attack' THEN NULL WHEN a.jstar IS NULL THEN 10.0 WHEN a.jstar = 0 THEN NULL ELSE 0.2 * (a.jstar - 1) END AS reach_s,
        coalesce(c.kill = 'attack' AND a.jstar IS NULL, 0) AS reach_cap,
        CASE WHEN c.kill IS 'attack' AND (a.jstar IS NULL OR a.jstar > 0) THEN
            (SELECT count(*) FROM sg e JOIN hero_pos q ON q.game_id = e.game_id AND q.pid = e.pid AND q.t = CAST(round((c.td - 0.2 * coalesce(a.jstar - 1, 50)) * 5) AS INT) / 5.0
                WHERE e.game_id = c.game_id AND e.team = c.eteam
                    AND (q.x - m.hx) * (q.x - m.hx) + (q.y - m.hy) * (q.y - m.hy) <= (e.rg + 98) * (e.rg + 98)) END AS ec_in,
        CASE WHEN h.v2 IS NULL THEN NULL WHEN c.team = 2 THEN 1 - h.v3 ELSE 1 - h.v2 END AS hv3
    FROM sw1 c JOIN swa a ON a.game_id = c.game_id AND a.pid = c.pid AND a.uid = c.uid
        JOIN mtl o ON o.team = c.team AND o.lane = c.lane
        LEFT JOIN swx h ON h.game_id = c.game_id AND h.pid = c.pid AND h.uid = c.uid AND h.j = 15
        LEFT JOIN swx m ON m.game_id = c.game_id AND m.pid = c.pid AND m.uid = c.uid AND m.j = coalesce(a.jstar - 1, 50)
    WHERE a.d3 <= 1500
),
