-- Fragment (`-- include: sm_rows`, after side_window and a CTE `mm_scope(ctype, reach)` of one row, each NULL for no limit; params arm, game, pid, chance): @side_missed's rows, one per (core, enemy lane creep of the
-- core's lane that died before 600 s). A copy of fragment mm_rows (read it for the links, the swing finder and every assumed lead) with these differences: (1) the core and its lane come from side_window's mp
-- (lane top or bot), the creeps are rp_unit lane = that lane, the tower is the core's own tier-1 tower of that lane (mtl: map_towers.json, 7.41 positions); (2) no clean 1v1 split: `chance` is 1 when the core
-- was alive and within base attack range + 300 of the creep's position at the whole second of its death (rs_hero; its death spot when it has none), `reach` (in_tw) is d_own <= 860 as in mm_rows;
-- (3) `who` splits the mid's ally_hero: ally_lane (the killer, or the hero whose unit killed, is one of the core's lane partners, side_window's sp) and ally_other.
-- The XP share (sxp, sx): for each creep of the set, last hit or not, each hero of the core's team (ph) is in range when alive at the hero_pos sample at or up to 0.25 s before the death and within 1500
-- of the creep's death spot (experience range: docs/reference/specifics/lane-creeps-and-bounties.md). sx per creep: xs (the core in range), xn (the other allies in range), xp (a lane partner in range).
-- Whether the creep pays experience at all is not read (a deny pays none): the set is the creeps the core could have had.
-- mm: the rows with the facts. Ends with a comma.
mtl(team, lane, x, y) AS (VALUES (2, 'top', -6336, 1856), (2, 'bot', 4860, -6379), (3, 'top', -5275, 6036), (3, 'bot', 6269, -2240)),
mb AS MATERIALIZED (
    SELECT * FROM (
        SELECT c.*,
            me.x IS NOT NULL AND (me.x - coalesce(cp.x, c.x1)) * (me.x - coalesce(cp.x, c.x1)) + (me.y - coalesce(cp.y, c.y1)) * (me.y - coalesce(cp.y, c.y1)) <= (c.rg + 300) * (c.rg + 300) AS chance,
            sqrt((c.x1 - o.x) * (c.x1 - o.x) + (c.y1 - o.y) * (c.y1 - o.y)) AS d_own,
            sqrt((c.x1 - e.x) * (c.x1 - e.x) + (c.y1 - e.y) * (c.y1 - e.y)) AS d_en
        FROM (
            SELECT m.game_id, m.pid, m.arm, m.hero, m.team, m.pos, m.lane, m.eteam, m.rg, m.ranged, u.uid, u.name, u.team AS cteam, u.type, u.t0, u.t1 AS td, CAST(u.t1 AS INT) AS s,
                u.x1, u.y1, u.by_kind, u.by_pid, u.by_own, u.by_team,
                CASE WHEN (u.by_own = m.pid AND u.by_team <> u.team) OR (u.by_kind = 'hero' AND u.by_pid = m.pid) THEN 'lh'
                    WHEN u.by_kind = 'deny' OR (u.by_own IS NOT NULL AND u.by_team = u.team) THEN 'deny'
                    WHEN u.by_kind = 'hero' OR u.by_own IS NOT NULL THEN CASE WHEN EXISTS (SELECT 1 FROM sp WHERE sp.game_id = m.game_id AND sp.pid = m.pid AND sp.ppid = coalesce(u.by_own, u.by_pid))
                        THEN 'ally_lane' ELSE 'ally_other' END
                    WHEN u.by_kind = 'tower' THEN 'tower' WHEN u.by_kind = 'creep' THEN 'creep' ELSE 'other' END AS who
            FROM mp m CROSS JOIN rp_unit u ON u.game_id = m.game_id AND u.team = m.eteam
            WHERE u.kind = 'lane' AND u.lane = m.lane AND u.end = 'death' AND u.t1 < 600 AND u.type = coalesce((SELECT ctype FROM mm_scope), u.type)
                AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) AND (:pid IS NULL OR m.pid = :pid)
        ) c
            JOIN mtl o ON o.team = c.team AND o.lane = c.lane JOIN mtl e ON e.team = c.eteam AND e.lane = c.lane
            LEFT JOIN rs_hero me ON me.game_id = c.game_id AND me.pid = c.pid AND me.t = c.s
            LEFT JOIN unit_pos cp ON cp.game_id = c.game_id AND cp.uid = c.uid AND cp.t = c.s
    )
    WHERE (:chance IS NULL OR chance = :chance) AND ((SELECT reach FROM mm_scope) IS NULL OR (d_own <= 860) = (SELECT reach FROM mm_scope))
),
mm0 AS MATERIALIZED (SELECT * FROM mb WHERE who <> 'lh'),
mq0 AS MATERIALIZED (
    SELECT game_id, pid, uid, 'b2' AS k, td - 2 AS t, td, x1, y1 FROM mm0
    UNION ALL SELECT game_id, pid, uid, 'tl', td - CASE WHEN ranged THEN 0.9 ELSE 0.5 END, td, x1, y1 FROM mm0
    UNION ALL SELECT game_id, pid, uid, 'e0', td - 0.25, td, x1, y1 FROM mm0
),
mq AS MATERIALIZED (
    SELECT q.game_id, q.pid, q.uid, q.k, q.t, p.alive, p.hp, p.maxhp, p.mana, p.maxmana, p.act, p.x AS hx, p.y AS hy,
        sqrt((p.x - cx) * (p.x - cx) + (p.y - cy) * (p.y - cy)) AS d, cx, cy
    FROM (
        SELECT q.*, coalesce(a0.x, q.x1) + (coalesce(a1.x, q.x1) - coalesce(a0.x, q.x1)) * coalesce(min(1.0, (q.t - CAST(q.t AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN q.td ELSE CAST(q.t AS INT) + 1 END - CAST(q.t AS INT), 0)), 1.0) AS cx,
            coalesce(a0.y, q.y1) + (coalesce(a1.y, q.y1) - coalesce(a0.y, q.y1)) * coalesce(min(1.0, (q.t - CAST(q.t AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN q.td ELSE CAST(q.t AS INT) + 1 END - CAST(q.t AS INT), 0)), 1.0) AS cy
        FROM mq0 q
            LEFT JOIN unit_pos a0 ON a0.game_id = q.game_id AND a0.uid = q.uid AND a0.t = CAST(q.t AS INT)
            LEFT JOIN unit_pos a1 ON a1.game_id = q.game_id AND a1.uid = q.uid AND a1.t = CAST(q.t AS INT) + 1
    ) q
        LEFT JOIN hero_pos p ON p.game_id = q.game_id AND p.pid = q.pid
            AND p.t = (SELECT max(t) FROM hero_pos WHERE game_id = q.game_id AND pid = q.pid AND t BETWEEN q.t - 0.25 AND q.t)
),
swl AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid, c.td, c.x1, c.y1, p.lat, min(p.t) AS ts
    FROM mm0 c CROSS JOIN hero_pos p ON p.game_id = c.game_id AND p.pid = c.pid AND p.t BETWEEN c.td - 2 AND c.td + 0.25
    WHERE p.lat BETWEEN c.td - 2 AND c.td + 0.05
    GROUP BY c.game_id, c.pid, c.uid, p.lat
),
swp AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid, c.td, c.x1, c.y1, max(p.t) AS ts
    FROM mm0 c CROSS JOIN hero_pos p ON p.game_id = c.game_id AND p.pid = c.pid AND p.t BETWEEN c.td - 0.2 AND c.td
    WHERE p.act = 1503
        AND NOT EXISTS (SELECT 1 FROM swl l WHERE l.game_id = c.game_id AND l.pid = c.pid AND l.uid = c.uid AND l.lat >= c.td - CASE WHEN c.ranged THEN 1.2 ELSE 0.6 END)
    GROUP BY c.game_id, c.pid, c.uid
),
swc AS MATERIALIZED (
    SELECT g.game_id, g.pid, g.uid, g.kind, g.ts, g.lat, g.td, c.rg, c.ranged, p.x AS hx, p.y AS hy,
        abs(dd - 360 * round(dd / 360)) AS face_err, sqrt(dx * dx + dy * dy) AS d
    FROM (
        SELECT g.*, p.yaw - degrees(atan2(g.cy - p.y, g.cx - p.x)) AS dd, g.cx - p.x AS dx, g.cy - p.y AS dy
        FROM (
            SELECT w.*, coalesce(a0.x, w.x1) + (coalesce(a1.x, w.x1) - coalesce(a0.x, w.x1)) * coalesce(min(1.0, (w.ts - CAST(w.ts AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN w.td ELSE CAST(w.ts AS INT) + 1 END - CAST(w.ts AS INT), 0)), 1.0) AS cx,
                coalesce(a0.y, w.y1) + (coalesce(a1.y, w.y1) - coalesce(a0.y, w.y1)) * coalesce(min(1.0, (w.ts - CAST(w.ts AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN w.td ELSE CAST(w.ts AS INT) + 1 END - CAST(w.ts AS INT), 0)), 1.0) AS cy
            FROM (SELECT game_id, pid, uid, 'rel' AS kind, ts, lat, td, x1, y1 FROM swl UNION ALL SELECT game_id, pid, uid, 'prog', ts, NULL, td, x1, y1 FROM swp) w
                LEFT JOIN unit_pos a0 ON a0.game_id = w.game_id AND a0.uid = w.uid AND a0.t = CAST(w.ts AS INT)
                LEFT JOIN unit_pos a1 ON a1.game_id = w.game_id AND a1.uid = w.uid AND a1.t = CAST(w.ts AS INT) + 1
        ) g JOIN hero_pos p ON p.game_id = g.game_id AND p.pid = g.pid AND p.t = g.ts
    ) g
        JOIN hero_pos p ON p.game_id = g.game_id AND p.pid = g.pid AND p.t = g.ts
        JOIN mm0 c ON c.game_id = g.game_id AND c.pid = g.pid AND c.uid = g.uid
    WHERE g.cx IS NOT NULL
),
fl0 AS MATERIALIZED (
    SELECT x.game_id, x.pid, (SELECT min(h.t) FROM unit_hit h WHERE h.game_id = x.game_id AND h.t BETWEEN x.lat - 0.05 AND x.lat + 1.5 AND h.ak = 'hero' AND h.ap = x.pid
        AND (h.inf IS NULL OR h.inf = '')) - x.lat AS fl
    FROM (SELECT DISTINCT p.game_id, p.pid, p.lat FROM mp m CROSS JOIN hero_pos p ON p.game_id = m.game_id AND p.pid = m.pid
        WHERE p.t < 600 AND p.lat IS NOT NULL AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) AND (:pid IS NULL OR m.pid = :pid)) x
),
flr AS (SELECT game_id, pid, fl, row_number() OVER (PARTITION BY game_id, pid ORDER BY fl) AS rn, count(*) OVER (PARTITION BY game_id, pid) AS n FROM fl0 WHERE fl IS NOT NULL),
flm AS MATERIALIZED (SELECT game_id, pid, avg(fl) AS fl FROM flr WHERE rn IN ((n + 1) / 2, (n + 2) / 2) GROUP BY 1, 2),
swb AS MATERIALIZED (
    SELECT game_id, pid, uid, kind, ts, lat, face_err, d,
        CASE WHEN kind = 'rel' THEN lat + coalesce(fl, 0) - td END AS late
    FROM (SELECT s.*, (SELECT fl FROM flm f WHERE f.game_id = s.game_id AND f.pid = s.pid) AS fl, row_number() OVER (PARTITION BY game_id, pid, uid ORDER BY ts DESC) AS rn FROM swc s WHERE face_err <= 25 AND d <= rg + 200) WHERE rn = 1
),
mh0 AS MATERIALIZED (
    SELECT h.game_id, m.pid, m.eteam, h.t, h.tn, CAST(h.t AS INT) AS s, me.x AS hx0, me.y AS hy0
    FROM mp m CROSS JOIN unit_hit h ON h.game_id = m.game_id
        CROSS JOIN rs_hero me ON me.game_id = h.game_id AND me.pid = m.pid AND me.t = CAST(h.t AS INT)
    WHERE h.t < 600 AND h.ak = 'hero' AND h.ap = m.pid AND h.tk = 'lane' AND h.tt = m.eteam AND (h.inf IS NULL OR h.inf = '')
        AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) AND (:pid IS NULL OR m.pid = :pid)
),
lu AS MATERIALIZED (
    SELECT u.game_id, p.t, u.uid, u.team, u.name, p.x, p.y
    FROM rp_unit u CROSS JOIN unit_pos p ON p.game_id = u.game_id AND p.uid = u.uid
    WHERE u.game_id IN (SELECT game_id FROM mp) AND u.kind = 'lane' AND u.lane IN ('top', 'bot') AND u.t0 < 600 AND p.t < 600
),
mh AS MATERIALIZED (
    SELECT x.game_id, x.pid, x.t,
        (SELECT uid FROM (SELECT l.uid, (l.x - x.hx0) * (l.x - x.hx0) + (l.y - x.hy0) * (l.y - x.hy0) AS d FROM lu l
            WHERE l.game_id = x.game_id AND l.t = x.s AND l.team = x.eteam AND l.name = x.tn ORDER BY d LIMIT 1)) AS uid
    FROM mh0 x
),
mhc AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid, count(h.t) AS hits, coalesce(sum(h.t BETWEEN c.td - 2 AND c.td + 0.1), 0) AS hit_last2, max(h.t) AS last_hit
    FROM mm0 c LEFT JOIN mh h ON h.game_id = c.game_id AND h.pid = c.pid AND h.uid = c.uid AND h.t <= c.td + 0.1
    GROUP BY c.game_id, c.pid, c.uid
),
lk AS MATERIALIZED (
    SELECT c.*, s.kind AS sw_kind, s.face_err, s.late, hc.hits, hc.hit_last2, hc.last_hit,
        tl.alive AS tl_alive, tl.d AS tl_d, tl.hx AS tl_x, tl.hy AS tl_y, tl.t AS tl_t,
        CASE WHEN s.uid IS NOT NULL OR hc.hit_last2 > 0 THEN 'success'
            WHEN tl.alive = 1 AND tl.d <= c.rg + 98 THEN 'take' ELSE 'position' END AS link
    FROM mm0 c
        LEFT JOIN swb s ON s.game_id = c.game_id AND s.pid = c.pid AND s.uid = c.uid
        LEFT JOIN mhc hc ON hc.game_id = c.game_id AND hc.pid = c.pid AND hc.uid = c.uid
        LEFT JOIN mq tl ON tl.game_id = c.game_id AND tl.pid = c.pid AND tl.uid = c.uid AND tl.k = 'tl'
),
bz AS MATERIALIZED (
    SELECT l.game_id, l.pid, l.uid, l.bl, l.bc, l.binf,
        (SELECT CASE h.tk WHEN 'hero' THEN 'enemy_hero' WHEN 'lane' THEN CASE WHEN h.tt = l.eteam THEN 'enemy_creep' ELSE 'own_creep' END WHEN 'neutral' THEN 'neutral' ELSE 'other' END
            FROM unit_hit h WHERE h.game_id = l.game_id AND h.t BETWEEN l.bl - 0.05 AND l.bl + 1.5 AND h.ak = 'hero' AND h.ap = l.pid AND (h.inf IS NULL OR h.inf = '') ORDER BY h.t LIMIT 1) AS tgt
    FROM (
        SELECT l.game_id, l.pid, l.uid, l.eteam,
            (SELECT max(p.lat) FROM hero_pos p WHERE p.game_id = l.game_id AND p.pid = l.pid AND p.t BETWEEN l.tl_t - 1.1 AND l.tl_t + 0.6 AND p.lat BETWEEN l.tl_t - 1.1 AND l.tl_t + 0.4) AS bl,
            (SELECT max(c.t) FROM hero_cast c WHERE c.game_id = l.game_id AND c.pid = l.pid AND c.t BETWEEN l.tl_t - 1.5 AND l.tl_t) AS bc,
            (SELECT c.inf FROM hero_cast c WHERE c.game_id = l.game_id AND c.pid = l.pid AND c.t BETWEEN l.tl_t - 1.5 AND l.tl_t ORDER BY c.t DESC LIMIT 1) AS binf
        FROM lk l WHERE l.link = 'take'
    ) l
),
mm AS MATERIALIZED (
    SELECT l.game_id, l.pid, l.arm, l.hero, l.pos, l.lane, l.uid, l.type, l.td, CAST(l.td / 60 AS INT) AS minute, l.who, l.link,
        CASE l.link
            WHEN 'success' THEN CASE l.who WHEN 'lh' THEN 'other' ELSE l.who END
            WHEN 'take' THEN CASE WHEN z.bl IS NULL AND z.bc IS NULL THEN 'idle' ELSE 'busy' END
            ELSE CASE WHEN l.tl_alive = 0 OR (l.tl_alive IS NULL AND NOT EXISTS (SELECT 1 FROM rs_hero h WHERE h.game_id = l.game_id AND h.pid = l.pid AND h.t = CAST(l.td - 0.7 AS INT))) THEN 'dead' WHEN l.tl_alive IS NULL THEN 'nodata' WHEN l.tl_d > 1500 THEN 'away' ELSE 'near' END END AS cause,
        CASE l.link
            WHEN 'take' THEN CASE WHEN z.bl IS NULL AND z.bc IS NULL THEN NULL WHEN z.bc IS NOT NULL AND (z.bl IS NULL OR z.bc >= z.bl) THEN 'cast' ELSE coalesce(z.tgt, 'unseen') END
            WHEN 'position' THEN CASE WHEN l.tl_alive = 1 AND l.tl_d > 1500 THEN
                CASE WHEN (l.tl_x - fo.x) * (l.tl_x - fo.x) + (l.tl_y - fo.y) * (l.tl_y - fo.y) <= 2500 * 2500 THEN 'base'
                    WHEN abs(l.tl_x + l.tl_y) <= 900 THEN 'river'
                    ELSE coalesce((SELECT lane FROM rs_hero WHERE game_id = l.game_id AND pid = l.pid AND t = CAST(l.tl_t AS INT)), 'elsewhere') END END
            WHEN 'success' THEN l.sw_kind END AS detail,
        CASE WHEN l.link = 'success' THEN l.late END AS late_s, l.sw_kind, l.hit_last2, l.hits,
        l.chance, l.d_own, l.d_en, l.d_own <= 860 AS in_tw, l.rg, l.ranged,
        l.tl_d, l.face_err, z.binf,
        (SELECT count(*) FROM tower_shot s WHERE s.game_id = l.game_id AND s.uid = l.uid) AS tshots,
        (SELECT sqrt((r.cx - o.x) * (r.cx - o.x) + (r.cy - o.y) * (r.cy - o.y)) FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = l.lane AND r.team = l.team AND r.t = l.s) AS clash_d0,
        (SELECT sqrt((r.cx - o.x) * (r.cx - o.x) + (r.cy - o.y) * (r.cy - o.y)) FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = l.lane AND r.team = l.team AND r.t = l.s - 5) AS clash_d5,
        (SELECT n FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = l.lane AND r.team = l.team AND r.t = l.s) AS n_own,
        (SELECT n FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = l.lane AND r.team = l.eteam AND r.t = l.s) AS n_en,
        b.d AS d_b2, b.hp * 1.0 / b.maxhp AS hp_b2, b.mana * 1.0 / b.maxmana AS mana_b2, b.act AS act_b2,
        r2.own_f, r2.en_f, r2.tw_own, r2.ec500, r2.ac500, r2.ne_pid, r2.ne_d,
        CASE WHEN b.d IS NULL OR e0.d IS NULL THEN NULL WHEN b.d - e0.d > 100 THEN 'closing' WHEN b.d - e0.d < -100 THEN 'away' ELSE 'hold' END AS move
    FROM lk l
        JOIN mtl o ON o.team = l.team AND o.lane = l.lane
        LEFT JOIN bz z ON z.game_id = l.game_id AND z.pid = l.pid AND z.uid = l.uid
        LEFT JOIN (SELECT 2 AS team, -7200 AS x, -6700 AS y UNION ALL SELECT 3, 7000, 6600) fo ON fo.team = l.team
        LEFT JOIN mq b ON b.game_id = l.game_id AND b.pid = l.pid AND b.uid = l.uid AND b.k = 'b2'
        LEFT JOIN mq e0 ON e0.game_id = l.game_id AND e0.pid = l.pid AND e0.uid = l.uid AND e0.k = 'e0'
        LEFT JOIN rs_hero r2 ON r2.game_id = l.game_id AND r2.pid = l.pid AND r2.t = CAST(l.td - 2 AS INT)
    UNION ALL
    SELECT game_id, pid, arm, hero, pos, lane, uid, type, td, CAST(td / 60 AS INT), who, 'lh', NULL, NULL, NULL, NULL, NULL, NULL, chance, d_own, d_en, d_own <= 860, rg, ranged,
        NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM mb WHERE who = 'lh'
),

sxp AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.uid, a.pid = b.pid AS self,
        EXISTS (SELECT 1 FROM sp WHERE sp.game_id = b.game_id AND sp.pid = b.pid AND sp.ppid = a.pid) AS partner,
        coalesce((SELECT p.alive = 1 AND (p.x - b.x1) * (p.x - b.x1) + (p.y - b.y1) * (p.y - b.y1) <= 1500 * 1500 FROM hero_pos p
            WHERE p.game_id = b.game_id AND p.pid = a.pid AND p.t = (SELECT max(t) FROM hero_pos WHERE game_id = b.game_id AND pid = a.pid AND t BETWEEN b.td - 0.25 AND b.td)), 0) AS inr
    FROM mb b JOIN ph a ON a.game_id = b.game_id AND a.team = b.team
),
sx AS MATERIALIZED (
    SELECT game_id, pid, uid, max(self AND inr) AS xs, sum(NOT self AND inr) AS xn, max(partner AND inr) AS xp FROM sxp GROUP BY 1, 2, 3
),
