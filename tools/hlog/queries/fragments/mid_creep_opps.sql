-- Fragment (`-- include: mid_creep_opps`, after mid_window; param arm): the creep funnel's rows, as @mid_creeps describes them.
-- ld: every lane creep death before 600 s in the games read. dd: each death of an enemy lane creep in a clean second, per mid, with the creep's
-- last position (unit_pos at floor(td); the death spot rp_unit x1 y1 when the creep has no row that second: cfall) and the mid's at that second.
-- op: the deaths the mid stood within base attack range + 300 of (`arm` keeps the mids of those arms): the state, outcome and price columns.
-- far: per game and mid, the deaths it stood further from. nk, nkh: the mid's attack hits on an enemy lane creep in a clean second that killed
-- no creep (no lane creep of that name and team died within 0.1 s of the hit), and each one's target's HP share. Ends with a comma.
ld AS MATERIALIZED (
    SELECT u.game_id, u.uid, u.team, u.name, u.t1, CAST(u.t1 AS INT) AS s, u.maxhp, u.x1, u.y1, u.by_kind, u.by_pid, u.by_own, u.by_team
    FROM rp_unit u
    WHERE u.game_id IN (SELECT game_id FROM mp) AND u.kind = 'lane' AND u.end = 'death' AND u.t1 < 600
),
dd AS MATERIALIZED (
    SELECT m.game_id, m.pid, m.arm, m.hero, m.epid, m.eteam, m.rg, m.erg, m.ranged, m.eranged, d.uid, d.name, d.team AS cteam, d.t1 AS td, cs.t AS s,
        d.maxhp, d.by_kind, d.by_pid, d.by_own, d.by_team,
        coalesce(cp.x, d.x1) AS cx, coalesce(cp.y, d.y1) AS cy, cp.x IS NULL AS cfall, me.x AS mx, me.y AS my,
        me.c_dmg_in AS din0, me.c_dmg_creep AS dcr0
    FROM ld d
        CROSS JOIN cs ON cs.game_id = d.game_id AND cs.t = d.s
        CROSS JOIN mp m ON m.game_id = d.game_id AND m.eteam = d.team
        CROSS JOIN rs_hero me ON me.game_id = m.game_id AND me.pid = m.pid AND me.t = cs.t
        LEFT JOIN unit_pos cp ON cp.game_id = d.game_id AND cp.uid = d.uid AND cp.t = cs.t
),
far AS (
    SELECT game_id, pid, arm, count(*) AS n FROM dd
    WHERE (cx - mx) * (cx - mx) + (cy - my) * (cy - my) > (rg + 300) * (rg + 300) GROUP BY 1, 2, 3
),
oc AS MATERIALIZED (
    SELECT d.*,
        CASE
            WHEN d.by_own = d.pid AND d.by_team <> d.cteam THEN 'lh'
            WHEN d.by_kind = 'hero' AND d.by_pid = d.pid THEN 'lh'
            WHEN d.by_kind = 'deny' AND d.by_pid = d.epid THEN 'denied'
            WHEN d.by_own = d.epid AND d.by_team = d.cteam THEN 'denied'
            WHEN d.by_kind IN ('hero', 'deny') OR d.by_own IS NOT NULL THEN 'other_hero'
            WHEN d.by_kind IN ('creep', 'tower') THEN 'creep_or_tower'
            ELSE 'unknown'
        END AS outcome,
        CASE WHEN d.arm = 'pro' THEN (SELECT max(t) FROM hero_order WHERE game_id = d.game_id AND pid = d.pid AND type = 4 AND tu = d.uid AND t BETWEEN d.td - 30 AND d.td) END AS ord_t
    FROM dd d
    WHERE (d.cx - d.mx) * (d.cx - d.mx) + (d.cy - d.my) * (d.cy - d.my) <= (d.rg + 300) * (d.rg + 300)
        AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || d.arm || ',') > 0)
),
sp0 AS MATERIALIZED (
    SELECT o.game_id, o.uid, o.pid, o.td,
        (SELECT inf FROM (SELECT h.inf, abs(h.t - o.td) AS dt FROM unit_hit h WHERE h.game_id = o.game_id AND h.t BETWEEN o.td - 0.1 AND o.td + 0.1
            AND h.ak = 'hero' AND h.ap = o.pid AND h.tk = 'lane' AND h.tn = o.name ORDER BY dt LIMIT 1)) AS inf
    FROM oc o WHERE o.outcome = 'lh'
),
sp AS MATERIALIZED (
    SELECT s.game_id, s.uid, s.pid, s.inf, s.td - (SELECT max(c.t) FROM hero_cast c WHERE c.game_id = s.game_id AND c.pid = s.pid AND c.inf = s.inf AND c.t BETWEEN s.td - 3 AND s.td + 0.1) AS cast_lag,
        CASE WHEN s.inf IS NULL OR s.inf = '' THEN 'attack'
            WHEN EXISTS (SELECT 1 FROM hero_cast c WHERE c.game_id = s.game_id AND c.pid = s.pid AND c.inf = s.inf AND c.t BETWEEN s.td - 3 AND s.td + 0.1) THEN 'spell'
            ELSE 'modifier' END AS cls
    FROM sp0 s
),
cst AS MATERIALIZED (
    SELECT s.game_id, s.uid, s.pid, s.inf, count(*) AS kills, min(u2.t1) AS cast_t
    FROM sp s JOIN oc o ON o.game_id = s.game_id AND o.uid = s.uid AND o.pid = s.pid
        JOIN ld u2 ON u2.game_id = s.game_id AND u2.team = o.cteam AND u2.t1 BETWEEN o.td - 0.3 AND o.td + 0.3
    WHERE s.cls = 'spell' AND EXISTS (SELECT 1 FROM unit_hit h WHERE h.game_id = s.game_id AND h.t BETWEEN u2.t1 - 0.1 AND u2.t1 + 0.1 AND h.ak = 'hero'
        AND h.ap = s.pid AND h.inf = s.inf AND h.tk = 'lane' AND h.tn = u2.name)
    GROUP BY s.game_id, s.uid, s.pid, s.inf
),
op AS MATERIALIZED (
    SELECT o.game_id, o.arm, o.pid, o.hero, o.uid, o.td, o.s, o.outcome, o.cfall,
        CASE WHEN o.outcome = 'lh' THEN sp.cls END AS way,
        CASE WHEN sp.cls = 'spell' THEN c.kills END AS cast_kills, c.cast_t,
        m1.hp * 1.0 / m1.mhp AS hp, o.ranged, o.rg AS range,
        (SELECT mana * 1.0 / maxmana FROM hero_pos WHERE game_id = o.game_id AND pid = o.pid AND t >= o.s - 1.01 AND t < o.s - 0.5 ORDER BY t LIMIT 1) AS mana,
        (SELECT lvl FROM hero_pos WHERE game_id = o.game_id AND pid = o.pid AND t >= o.s - 1.01 AND t < o.s - 0.5 ORDER BY t LIMIT 1) AS lvl,
        m1.own_f, m1.en_f, m1.ec500,
        CASE WHEN m1.ec500 IS NULL THEN NULL WHEN m1.ec500 = 0 THEN '0' WHEN m1.ec500 <= 2 THEN '1-2' ELSE '3+' END AS ec_band,
        sqrt((m1.x - e1.x) * (m1.x - e1.x) + (m1.y - e1.y) * (m1.y - e1.y)) AS d_enemy,
        CASE WHEN e1.x IS NULL THEN NULL WHEN (m1.x - e1.x) * (m1.x - e1.x) + (m1.y - e1.y) * (m1.y - e1.y) <= (o.erg + 150) * (o.erg + 150) THEN 'yes' ELSE 'no' END AS enemy_in_range,
        c1.hp * 1.0 / o.maxhp AS creep_hp,
        o.ord_t, o.td - o.ord_t AS ord_lead, op1.hp * 1.0 / o.maxhp AS ord_hp,
        CASE WHEN o.outcome = 'lh' THEN (SELECT v FROM (SELECT g.v, abs(g.t - o.td) AS dt FROM hero_gain g WHERE g.game_id = o.game_id AND g.pid = o.pid
            AND g.t BETWEEN o.td - 0.5 AND o.td + 0.5 AND g.kind = 'gold' AND g.reason = 13 ORDER BY dt LIMIT 1)) END AS gold,
        coalesce(x5.c_dmg_in, (SELECT c_dmg_in FROM rs_hero WHERE game_id = o.game_id AND pid = o.pid AND t <= o.s + 5 ORDER BY t DESC LIMIT 1)) - o.din0 AS dmg_hero5,
        coalesce(x5.c_dmg_creep, (SELECT c_dmg_creep FROM rs_hero WHERE game_id = o.game_id AND pid = o.pid AND t <= o.s + 5 ORDER BY t DESC LIMIT 1)) - o.dcr0 AS dmg_creep5,
        x5.t IS NULL AS dmg_short
    FROM oc o
        LEFT JOIN sp ON sp.game_id = o.game_id AND sp.uid = o.uid AND sp.pid = o.pid
        LEFT JOIN cst c ON c.game_id = o.game_id AND c.uid = o.uid AND c.pid = o.pid
        LEFT JOIN rs_hero m1 ON m1.game_id = o.game_id AND m1.pid = o.pid AND m1.t = o.s - 1
        LEFT JOIN rs_hero e1 ON e1.game_id = o.game_id AND e1.pid = o.epid AND e1.t = o.s - 1
        LEFT JOIN unit_pos c1 ON c1.game_id = o.game_id AND c1.uid = o.uid AND c1.t = o.s - 1
        LEFT JOIN rs_hero x5 ON x5.game_id = o.game_id AND x5.pid = o.pid AND x5.t = o.s + 5
        LEFT JOIN unit_pos op1 ON op1.game_id = o.game_id AND op1.uid = o.uid AND op1.t = CAST(o.ord_t AS INT)
),
nk AS MATERIALIZED (
    SELECT m.game_id, m.arm, m.pid, h.t, h.tn, h.tt, cs.t AS s, me.x AS mx, me.y AS my
    FROM mp m CROSS JOIN cs ON cs.game_id = m.game_id
        CROSS JOIN unit_hit h ON h.game_id = cs.game_id AND h.t >= cs.t AND h.t < cs.t + 1
        CROSS JOIN rs_hero me ON me.game_id = m.game_id AND me.pid = m.pid AND me.t = cs.t
    WHERE h.ak = 'hero' AND h.ap = m.pid AND h.tk = 'lane' AND h.tt = m.eteam AND (h.inf IS NULL OR h.inf = '')
        AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0)
        AND NOT EXISTS (SELECT 1 FROM ld WHERE ld.game_id = h.game_id AND ld.team = h.tt AND ld.name = h.tn AND ld.t1 BETWEEN h.t - 0.1 AND h.t + 0.1)
),
nkh AS MATERIALIZED (
    SELECT n.arm, n.game_id, n.pid,
        (SELECT hp FROM (SELECT p.hp * 1.0 / u.maxhp AS hp, (p.x - n.mx) * (p.x - n.mx) + (p.y - n.my) * (p.y - n.my) AS d
            FROM unit_pos p JOIN rp_unit u ON u.game_id = p.game_id AND u.uid = p.uid
            WHERE p.game_id = n.game_id AND p.t = n.s AND u.kind = 'lane' AND u.team = n.tt AND u.name = n.tn ORDER BY d LIMIT 1)) AS hp
    FROM nk n
),
