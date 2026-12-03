-- Fragment (`-- include: stand_class_rows`, after stand_heroes; params arm, grp, pid, from, until): @stand_class's rows, one per hero-second from :from (default 60) to :until (default 599) with the hero alive and in its lane
-- (rs_hero row whose lane is the hero's lane in stand_heroes).
-- sc(game_id, pid, arm, grp, team, s, x, y, hp_pct, reach, gap, expo, e, m, tw_in, ec500, hl_h, hl_c, died, unseen):
--   unseen: the enemy team does not see the hero at second s (hero_pos v2, v3 at t = s: the visibility to Radiant and Dire; 1 unseen, 0 seen, NULL no sample).
--   reach: the walk to the enemy lane creep of the hero's lane that dies soonest in (s, s + 4], at the creep's unit_pos of second s: gap = max(0, distance - base attack range - 98), walk = gap / 300 (a flat 300 move speed; items
--   and slows are not in the store): in_reach (gap 0), w05 (walk up to 0.5 s), w1 (0.5 to 1), w2 (1 to 2), w2p (over 2), none (no enemy lane creep of the lane dies in the next 4 s), nopos (one does, with no position at s).
--   e: live enemy heroes whose own base range + 98 covers the hero; m: live enemy heroes the hero's own base range + 98 covers (rs_hero positions at s). expo: none (e 0, m 0), free (e 0, m 1 or more), they (e 1, m 0),
--   both (e 1, m 1 or more), two (e 2 or more, any m).
--   tw_in: the nearest standing enemy tower within 860 (rs_hero.tw_en); ec500: enemy lane creeps within 500 (rs_hero.ec500); hp_pct: hp / mhp in percent.
--   hl_h, hl_c: HP lost over (s, s + 5] to enemy heroes and to lane creeps (unit_hit damage on the hero, every inflictor; damage in the death second counts); died: the hero dies in (s, s + 8] (rs_hero c_deaths rises across a gap in its
--   rows: the death is in the second after its last row).
-- Ends with a comma.
sc_lc AS MATERIALIZED (
    SELECT game_id, uid, team, lane, t1 FROM rp_unit
    WHERE kind = 'lane' AND end = 'death' AND t1 > 60 AND t1 <= 604 AND game_id IN (SELECT game_id FROM sg WHERE grp IS NOT NULL)
),
sc_nd AS MATERIALIZED (
    SELECT game_id, team, lane, s, uid, t1 FROM (
        SELECT l.game_id, l.team, l.lane, CAST(l.t1 AS INT) + (l.t1 > CAST(l.t1 AS INT)) - k.k AS s, l.uid, l.t1,
            row_number() OVER (PARTITION BY l.game_id, l.team, l.lane, CAST(l.t1 AS INT) + (l.t1 > CAST(l.t1 AS INT)) - k.k ORDER BY l.t1, l.uid) AS rn
        FROM sc_lc l CROSS JOIN (SELECT 1 AS k UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4) k
    ) WHERE rn = 1
),
sc_s AS MATERIALIZED (
    SELECT g.game_id, g.pid, g.arm, g.grp, g.team, g.eteam, g.rg, g.lane, r.t AS s, r.x, r.y, 100.0 * r.hp / r.mhp AS hp_pct, r.tw_en <= 860 AS tw_in, r.ec500
    FROM sg g JOIN rs_hero r ON r.game_id = g.game_id AND r.pid = g.pid
    WHERE g.grp IS NOT NULL AND (:grp IS NULL OR g.grp = :grp) AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || g.arm || ',') > 0) AND (:pid IS NULL OR g.pid = :pid)
        AND r.t >= coalesce(:from, 60) AND r.t <= coalesce(:until, 599) AND r.lane = g.lane AND r.mhp > 0
),
sc_r AS MATERIALIZED (
    SELECT s.*, n.uid AS nuid, u.x IS NOT NULL AS has_pos,
        CASE WHEN u.x IS NULL THEN NULL ELSE max(0.0, sqrt((s.x - u.x) * (s.x - u.x) + (s.y - u.y) * (s.y - u.y)) - s.rg - 98) END AS gap
    FROM sc_s s LEFT JOIN sc_nd n ON n.game_id = s.game_id AND n.team = s.eteam AND n.lane = s.lane AND n.s = s.s
        LEFT JOIN unit_pos u ON u.game_id = n.game_id AND u.uid = n.uid AND u.t = n.s
),
sc_x AS MATERIALIZED (
    SELECT s.game_id, s.pid, s.s,
        sum((er.x - s.x) * (er.x - s.x) + (er.y - s.y) * (er.y - s.y) <= (e.rg + 98) * (e.rg + 98)) AS e,
        sum((er.x - s.x) * (er.x - s.x) + (er.y - s.y) * (er.y - s.y) <= (s.rg + 98) * (s.rg + 98)) AS m
    FROM sc_s s JOIN sg e ON e.game_id = s.game_id AND e.team = s.eteam
        JOIN rs_hero er ON er.game_id = e.game_id AND er.pid = e.pid AND er.t = s.s
    GROUP BY s.game_id, s.pid, s.s
),
sc_hb AS MATERIALIZED (
    SELECT game_id, tp AS pid, CAST(t AS INT) + (t > CAST(t AS INT)) AS sec, sum(CASE WHEN ak = 'hero' THEN dmg ELSE 0 END) AS h, sum(CASE WHEN ak = 'lane' THEN dmg ELSE 0 END) AS c
    FROM unit_hit WHERE tk = 'hero' AND t > 59 AND t <= 606 AND game_id IN (SELECT game_id FROM sg WHERE grp IS NOT NULL) GROUP BY 1, 2, 3
),
sc_l AS MATERIALIZED (
    SELECT s.game_id, s.pid, s.s, coalesce(sum(b.h), 0) AS hl_h, coalesce(sum(b.c), 0) AS hl_c
    FROM sc_s s LEFT JOIN sc_hb b ON b.game_id = s.game_id AND b.pid = s.pid AND b.sec > s.s AND b.sec <= s.s + 5
    GROUP BY s.game_id, s.pid, s.s
),
sc_dl AS MATERIALIZED (
    SELECT game_id, pid, t AS l FROM (
        SELECT game_id, pid, t, c_deaths, lead(c_deaths) OVER (PARTITION BY game_id, pid ORDER BY t) AS nd FROM rs_hero WHERE game_id IN (SELECT game_id FROM sg WHERE grp IS NOT NULL)
    ) WHERE nd > c_deaths
),
sc_dd AS MATERIALIZED (
    SELECT DISTINCT d.game_id, d.pid, d.l - j.j AS s FROM sc_dl d CROSS JOIN (SELECT 0 AS j UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7) j
),
sc AS MATERIALIZED (
    SELECT r.game_id, r.pid, r.arm, r.grp, r.team, r.s, r.x, r.y, r.hp_pct, r.tw_in, r.ec500, r.gap, r.nuid,
        CASE WHEN r.nuid IS NULL THEN 'none' WHEN NOT r.has_pos THEN 'nopos' WHEN r.gap <= 0 THEN 'in_reach' WHEN r.gap <= 150 THEN 'w05' WHEN r.gap <= 300 THEN 'w1' WHEN r.gap <= 600 THEN 'w2' ELSE 'w2p' END AS reach,
        coalesce(x.e, 0) AS e, coalesce(x.m, 0) AS m,
        CASE WHEN coalesce(x.e, 0) = 0 THEN CASE WHEN coalesce(x.m, 0) = 0 THEN 'none' ELSE 'free' END
            WHEN x.e = 1 THEN CASE WHEN x.m = 0 THEN 'they' ELSE 'both' END ELSE 'two' END AS expo,
        l.hl_h, l.hl_c, d.s IS NOT NULL AS died,
        CASE WHEN v.v2 IS NULL THEN NULL WHEN r.team = 2 THEN 1 - v.v3 ELSE 1 - v.v2 END AS unseen
    FROM sc_r r LEFT JOIN sc_x x ON x.game_id = r.game_id AND x.pid = r.pid AND x.s = r.s
        JOIN sc_l l ON l.game_id = r.game_id AND l.pid = r.pid AND l.s = r.s
        LEFT JOIN sc_dd d ON d.game_id = r.game_id AND d.pid = r.pid AND d.s = r.s
        LEFT JOIN hero_pos v ON v.game_id = r.game_id AND v.pid = r.pid AND v.t = r.s
),
