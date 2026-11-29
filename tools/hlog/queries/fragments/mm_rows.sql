-- Fragment (`-- include: mm_rows`, after mid_window and a CTE `mm_scope(ctype, reach)` of one row, each NULL for no limit: the creep type (rp_unit.type) and in_tw 0 or 1 to keep; params arm, game, pid, chance, clean): @mid_missed's rows, one per (mid, enemy lane creep of the mid lane that died before 600 s).
-- mb: every such creep (rp_unit lane mid, team the enemy mid's) of each mid, whoever killed it and wherever the mid stood. who: lh (the mid's last hit, by_pid or by_own),
-- deny (an enemy hero denied it), ally_hero (another hero of the mid's team), tower, creep, other. chance: 1 when @mid_creeps counts it (died in a clean second with the mid, at that whole second, within base attack range + 300 of the creep's position then, its death spot when it has none).
-- clean: the creep died in a clean 1v1 second (a cs row at floor(td)). d_own, d_en: the death spot's distance to the mid's own / the enemy's tier-1 mid tower
-- (mt1: the positions of map_towers.json); in_tw: d_own <= 860 (a tower's reach, centre to centre). `arm` and `game` act as in @mid_creeps; `pid` keeps one mid; `chance`, `reach` (in_tw)
-- and `clean`, each 0 or 1, keep the creeps with that flag. The mid's own last hits are in mb but take no further work (they carry link lh).
-- mq0, mq: the mid's state at three moments per missed creep (k): b2 (td - 2), tl (td minus the lead a swing needs: 0.5 s melee, 0.9 s ranged; ASSUMED, no attack point is stored) and e0
-- (td - 0.25); the hero_pos sample at or up to 0.25 s before it (position, hp, mana, yaw, act, alive) and the creep's position interpolated between its whole-second unit_pos rows (to its death
-- spot when the next second has none), d between them.
-- swl: the mid's released swings in the creep's last 2 s: the distinct hero_pos `lat` (the release time, see lt_race) within [td - 2, td + 0.05] and the first sample that shows it. swp: a swing still in
-- progress at the death (act 1503 at a sample within 0.2 s before td, no release within 0.6 s of td, 1.2 s for a ranged mid: lt_race's rule). swc: each of them with the facing error (the mid's yaw
-- against the direction to the creep at the sample), the distance to the creep and, for a released swing, the landing time `land`: the release plus the mid's median flight in the game (flm: the first attack hit by the mid within 1.5 s after each release minus the release; about 0.02 s melee, 0.15 s a fast
-- ranged hero; the same for every distance). swb: per creep the latest swing facing it within 25 degrees and within the mid's base range + 200: the swing at this creep (a swing is not tied to a target in the store).
-- mh0, mh: the mid's attack hits (no inflictor) on enemy lane creeps, each given to the nearest creep of that name and team standing at that second (the rule of @mid_creeps' non-killing hits):
-- hits and hit_last2 (a hit within the creep's last 2 s, to 0.1 s after the death) per creep.
-- lk: link. success: swb exists or hit_last2 > 0 (cause: who; late_s: land - td for a released swing, positive when it would have landed after the death; NULL for one in progress or a hit that
-- landed). take: no swing and the mid within base range + 98 of the creep at tl (cause busy or idle). position: not within that (cause dead, away, near).
-- bz: busy's evidence for take rows: the latest release (lat) in [tl - 1.1, tl + 0.4] (an attack started in the 1.5 s before tl) with the target of the mid's next attack hit within 1.5 s after it
-- (unit_hit: enemy_hero, enemy_creep, own_creep, neutral, other; none found: unseen), and the latest hero_cast in [tl - 1.5, tl]; the later one is the what (a cast: `cast`).
-- dead: hero_pos says dead at tl, or has no sample and rs_hero (a row per second alive) has none at the second. nodata: alive but no sample.
-- away's where: base (within 2500 of own fountain), river (|x + y| <= 900: the river band; rune spots are on it, ASSUMED), else the rs_hero lane of the second (top, bot, mid), else elsewhere.
-- mm: the rows with the facts. Ends with a comma.
mt1(team, x, y) AS (VALUES (2, -1544, -1408), (3, 524, 652)),
mb AS MATERIALIZED (
    SELECT * FROM (
        SELECT c.*, cc.t IS NOT NULL AS clean,
            cc.t IS NOT NULL AND me.x IS NOT NULL AND (me.x - coalesce(cp.x, c.x1)) * (me.x - coalesce(cp.x, c.x1)) + (me.y - coalesce(cp.y, c.y1)) * (me.y - coalesce(cp.y, c.y1)) <= (c.rg + 300) * (c.rg + 300) AS chance,
            sqrt((c.x1 - o.x) * (c.x1 - o.x) + (c.y1 - o.y) * (c.y1 - o.y)) AS d_own,
            sqrt((c.x1 - e.x) * (c.x1 - e.x) + (c.y1 - e.y) * (c.y1 - e.y)) AS d_en
        FROM (
            SELECT m.game_id, m.pid, m.arm, m.hero, m.team, m.epid, m.eteam, m.rg, m.ranged, u.uid, u.name, u.team AS cteam, u.type, u.t0, u.t1 AS td, CAST(u.t1 AS INT) AS s,
                u.x1, u.y1, u.by_kind, u.by_pid, u.by_own, u.by_team,
                CASE WHEN (u.by_own = m.pid AND u.by_team <> u.team) OR (u.by_kind = 'hero' AND u.by_pid = m.pid) THEN 'lh'
                    WHEN u.by_kind = 'deny' OR (u.by_own IS NOT NULL AND u.by_team = u.team) THEN 'deny'
                    WHEN u.by_kind = 'hero' OR u.by_own IS NOT NULL THEN 'ally_hero'
                    WHEN u.by_kind = 'tower' THEN 'tower' WHEN u.by_kind = 'creep' THEN 'creep' ELSE 'other' END AS who
            FROM mp m CROSS JOIN rp_unit u ON u.game_id = m.game_id AND u.team = m.eteam
            WHERE u.kind = 'lane' AND u.lane = 'mid' AND u.end = 'death' AND u.t1 < 600 AND u.type = coalesce((SELECT ctype FROM mm_scope), u.type)
                AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) AND (:pid IS NULL OR m.pid = :pid)
        ) c
            JOIN mt1 o ON o.team = c.team JOIN mt1 e ON e.team = c.eteam
            LEFT JOIN cs cc ON cc.game_id = c.game_id AND cc.t = c.s
            LEFT JOIN rs_hero me ON me.game_id = c.game_id AND me.pid = c.pid AND me.t = c.s
            LEFT JOIN unit_pos cp ON cp.game_id = c.game_id AND cp.uid = c.uid AND cp.t = c.s
    )
    WHERE (:chance IS NULL OR chance = :chance) AND (:clean IS NULL OR clean = :clean) AND ((SELECT reach FROM mm_scope) IS NULL OR (d_own <= 860) = (SELECT reach FROM mm_scope))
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
    WHERE u.game_id IN (SELECT game_id FROM mp) AND u.kind = 'lane' AND u.lane = 'mid' AND u.t0 < 600 AND p.t < 600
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
    SELECT l.game_id, l.pid, l.arm, l.hero, l.uid, l.type, l.td, CAST(l.td / 60 AS INT) AS minute, l.who, l.link,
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
        l.chance, l.clean, l.d_own, l.d_en, l.d_own <= 860 AS in_tw, l.rg, l.ranged,
        l.tl_d, l.face_err, z.binf,
        (SELECT count(*) FROM tower_shot s WHERE s.game_id = l.game_id AND s.uid = l.uid) AS tshots,
        (SELECT sqrt((r.cx - o.x) * (r.cx - o.x) + (r.cy - o.y) * (r.cy - o.y)) FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = 'mid' AND r.team = l.team AND r.t = l.s) AS clash_d0,
        (SELECT sqrt((r.cx - o.x) * (r.cx - o.x) + (r.cy - o.y) * (r.cy - o.y)) FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = 'mid' AND r.team = l.team AND r.t = l.s - 5) AS clash_d5,
        (SELECT n FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = 'mid' AND r.team = l.team AND r.t = l.s) AS n_own,
        (SELECT n FROM rs_lane r WHERE r.game_id = l.game_id AND r.lane = 'mid' AND r.team = l.eteam AND r.t = l.s) AS n_en,
        b.d AS d_b2, b.hp * 1.0 / b.maxhp AS hp_b2, b.mana * 1.0 / b.maxmana AS mana_b2, b.act AS act_b2,
        r2.own_f, r2.en_f, r2.tw_own, r2.ec500, r2.ac500, r2.ne_pid, r2.ne_d,
        CASE WHEN b.d IS NULL OR e0.d IS NULL THEN NULL WHEN b.d - e0.d > 100 THEN 'closing' WHEN b.d - e0.d < -100 THEN 'away' ELSE 'hold' END AS move
    FROM lk l
        JOIN mt1 o ON o.team = l.team
        LEFT JOIN bz z ON z.game_id = l.game_id AND z.pid = l.pid AND z.uid = l.uid
        LEFT JOIN (SELECT 2 AS team, -7200 AS x, -6700 AS y UNION ALL SELECT 3, 7000, 6600) fo ON fo.team = l.team
        LEFT JOIN mq b ON b.game_id = l.game_id AND b.pid = l.pid AND b.uid = l.uid AND b.k = 'b2'
        LEFT JOIN mq e0 ON e0.game_id = l.game_id AND e0.pid = l.pid AND e0.uid = l.uid AND e0.k = 'e0'
        LEFT JOIN rs_hero r2 ON r2.game_id = l.game_id AND r2.pid = l.pid AND r2.t = CAST(l.td - 2 AS INT)
    UNION ALL
    SELECT game_id, pid, arm, hero, uid, type, td, CAST(td / 60 AS INT), who, 'lh', NULL, NULL, NULL, NULL, NULL, NULL, chance, clean, d_own, d_en, d_own <= 860, rg, ranged,
        NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
    FROM mb WHERE who = 'lh'
),
