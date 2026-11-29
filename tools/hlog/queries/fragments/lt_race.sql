-- Fragment (`-- include: lt_race`, after lt_hits; param arm): Parts B and C of @lasthit_timing, the deny race and the position and chain of a last hit.
-- A swing (sw1): hero_pos has m_flLastAttackTime (`lat`) and the animation (`act` 1503) every 0.2 s. `lat` is when an attack is released (the damage
-- of a melee hero, the launch of a ranged one: 0.02 s before the combat log's hit for melee heroes), not when the swing begins. The swing of a hero at a
-- creep's death td: if its `lat` at the last sample within 0.25 s after td (a release on td's tick shows one sample later) lies in [td - 0.6, td + 0.05] (td - 1.2 for a ranged hero: the projectile's flight) the swing landed at that `lat`; else, when the hero's
-- act is 1503 at a sample within 0.2 s before td, it was mid-swing when the creep died (would have landed). Its start `s0` is the first sample of the
-- unbroken act 1503 run holding that moment, so the true start is up to 0.2 s earlier; NULL when neither case holds. No order names the swing's target
-- (a local bot demo has none), so a swing is the hero's swing at the time, whatever it aimed at.
-- sw0 asks: the mid ('m') and the enemy mid ('e') at each Part B creep, and the mid ('c') at each Part C last hit.
-- tb0: Part B's creeps: dd rows (the mid's enemy lane creep of the mid lane that died in a clean second) where, at the whole seconds floor(td) - 1 and
-- floor(td) (the creep's last 2 s), both mids stood within their base attack range + 300 of it (rs_hero and unit_pos; the creep position at the death
-- second is dd's). The mid m (arm) could last-hit it, the other mid e could deny it. o: lh (m), denied (e), other.
-- tb: tb0 with each mid's swing (`m_sw`, `e_sw`: s0 minus td; `m_land`, `e_land`: 1 when the swing landed), its distance to the creep's death spot at the
-- death (hero_pos at or just before td), and the creep's HP (creep_hp, the value in force at s0) in units of that mid's median attack damage (hdl, hdp).
-- tc0: Part C's last hits: op rows with outcome lh and way attack. tc: reach_lead (s before td since the mid last came within attack range + 48 (both
-- hulls, as the repo's other reach reads) + 50 of the creep, from hero_pos at 5 Hz and unit_pos interpolated, 10 s back at most: `reach_cap` 1 when the
-- mid was in reach the whole 10 s), face_err (degrees between the mid's yaw and the direction to the creep at the swing's start s0), chain_gap (s since the
-- mid's previous last hit in these rows), next_ready (1: at that previous last hit the mid was already within reach + 50 of this creep; the creep's position
-- by unit_pos interpolated at that time).
-- Ends with a comma.
tb0 AS MATERIALIZED (
    SELECT d.game_id, d.pid, d.epid, d.arm, d.hero, d.uid, d.td, d.s, d.maxhp, d.rg, d.erg, d.ranged, d.eranged, u.x1, u.y1,
        CASE d.outcome WHEN 'lh' THEN 'lh' WHEN 'denied' THEN 'denied' ELSE 'other' END AS o
    FROM dd d
        CROSS JOIN rp_unit u ON u.game_id = d.game_id AND u.uid = d.uid
        CROSS JOIN unit_pos c1 ON c1.game_id = d.game_id AND c1.uid = d.uid AND c1.t = d.s - 1
        CROSS JOIN rs_hero a1 ON a1.game_id = d.game_id AND a1.pid = d.pid AND a1.t = d.s - 1
        CROSS JOIN rs_hero b1 ON b1.game_id = d.game_id AND b1.pid = d.epid AND b1.t = d.s - 1
        CROSS JOIN rs_hero b0 ON b0.game_id = d.game_id AND b0.pid = d.epid AND b0.t = d.s
    WHERE u.lane = 'mid' AND d.cfall = 0 AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || d.arm || ',') > 0)
        AND (a1.x - c1.x) * (a1.x - c1.x) + (a1.y - c1.y) * (a1.y - c1.y) <= (d.rg + 300) * (d.rg + 300)
        AND (b1.x - c1.x) * (b1.x - c1.x) + (b1.y - c1.y) * (b1.y - c1.y) <= (d.erg + 300) * (d.erg + 300)
        AND (d.mx - d.cx) * (d.mx - d.cx) + (d.my - d.cy) * (d.my - d.cy) <= (d.rg + 300) * (d.rg + 300)
        AND (b0.x - d.cx) * (b0.x - d.cx) + (b0.y - d.cy) * (b0.y - d.cy) <= (d.erg + 300) * (d.erg + 300)
),
tc0 AS MATERIALIZED (
    SELECT o.game_id, o.pid, o.arm, o.hero, o.uid, o.td, d.rg, d.ranged, u.x1, u.y1, d.cteam
    FROM op o
        CROSS JOIN dd d ON d.game_id = o.game_id AND d.pid = o.pid AND d.uid = o.uid
        CROSS JOIN rp_unit u ON u.game_id = o.game_id AND u.uid = o.uid
    WHERE o.outcome = 'lh' AND o.way = 'attack'
),
sw0 AS MATERIALIZED (
    SELECT game_id, uid, 'm' AS who, pid, td, ranged FROM tb0
    UNION ALL SELECT game_id, uid, 'e', epid, td, eranged FROM tb0
    UNION ALL SELECT game_id, uid, 'c', pid, td, ranged FROM tc0
),
sw1 AS MATERIALIZED (
    SELECT x.game_id, x.uid, x.who, x.pid, x.td, x.lat, x.landed,
        (SELECT min(p.t) FROM hero_pos p WHERE p.game_id = x.game_id AND p.pid = x.pid AND p.act = 1503
            AND p.t > coalesce((SELECT max(q.t) FROM hero_pos q WHERE q.game_id = x.game_id AND q.pid = x.pid AND q.act <> 1503
                AND q.t BETWEEN CASE WHEN x.landed THEN x.lat ELSE x.td END - 1 AND CASE WHEN x.landed THEN x.lat ELSE x.td END),
                CASE WHEN x.landed THEN x.lat ELSE x.td END - 1.001)
            AND p.t <= CASE WHEN x.landed THEN x.lat + 0.2 ELSE x.td END
            AND (x.landed OR EXISTS (SELECT 1 FROM hero_pos r WHERE r.game_id = x.game_id AND r.pid = x.pid AND r.act = 1503 AND r.t BETWEEN x.td - 0.2 AND x.td))
        ) AS s0
    FROM (
        SELECT w.*, l.lat, l.lat BETWEEN w.td - CASE WHEN w.ranged THEN 1.2 ELSE 0.6 END AND w.td + 0.05 AS landed
        FROM sw0 w LEFT JOIN hero_pos l ON l.game_id = w.game_id AND l.pid = w.pid
            AND l.t = (SELECT max(t) FROM hero_pos WHERE game_id = w.game_id AND pid = w.pid AND t BETWEEN w.td AND w.td + 0.25)
    ) x
),
tb AS MATERIALIZED (
    SELECT b.game_id, b.arm, b.pid, b.hero, b.epid, b.uid, b.td, b.o, b.rg, b.erg,
        m.s0 - b.td AS m_sw, e.s0 - b.td AS e_sw, m.landed AS m_land, e.landed AS e_land,
        (SELECT sqrt((p.x - b.x1) * (p.x - b.x1) + (p.y - b.y1) * (p.y - b.y1)) FROM hero_pos p WHERE p.game_id = b.game_id AND p.pid = b.pid AND p.t BETWEEN b.td - 0.25 AND b.td ORDER BY p.t DESC LIMIT 1) AS m_d,
        (SELECT sqrt((p.x - b.x1) * (p.x - b.x1) + (p.y - b.y1) * (p.y - b.y1)) FROM hero_pos p WHERE p.game_id = b.game_id AND p.pid = b.epid AND p.t BETWEEN b.td - 0.25 AND b.td ORDER BY p.t DESC LIMIT 1) AS e_d,
        (SELECT hp FROM creep_hp h WHERE h.game_id = b.game_id AND h.uid = b.uid AND h.t <= m.s0 ORDER BY h.t DESC LIMIT 1)
            / coalesce(ml.med, mp2.med) AS m_hp_x,
        (SELECT hp FROM creep_hp h WHERE h.game_id = b.game_id AND h.uid = b.uid AND h.t <= e.s0 ORDER BY h.t DESC LIMIT 1)
            / coalesce(el.med, ep.med) AS e_hp_x
    FROM tb0 b
        LEFT JOIN sw1 m ON m.game_id = b.game_id AND m.uid = b.uid AND m.who = 'm'
        LEFT JOIN sw1 e ON e.game_id = b.game_id AND e.uid = b.uid AND e.who = 'e'
        LEFT JOIN hdl ml ON ml.game_id = b.game_id AND ml.pid = b.pid AND ml.n >= 5
            AND ml.lvl = (SELECT q.lvl FROM hero_pos q WHERE q.game_id = b.game_id AND q.pid = b.pid AND q.t >= m.s0 ORDER BY q.t LIMIT 1)
        LEFT JOIN hdp mp2 ON mp2.game_id = b.game_id AND mp2.pid = b.pid
        LEFT JOIN hdl el ON el.game_id = b.game_id AND el.pid = b.epid AND el.n >= 5
            AND el.lvl = (SELECT q.lvl FROM hero_pos q WHERE q.game_id = b.game_id AND q.pid = b.epid AND q.t >= e.s0 ORDER BY q.t LIMIT 1)
        LEFT JOIN hdp ep ON ep.game_id = b.game_id AND ep.pid = b.epid
),
rs5a AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid, c.td, c.rg, p.t, p.x AS hx, p.y AS hy,
        a0.x + (coalesce(a1.x, c.x1) - a0.x) * min(1.0, (p.t - CAST(p.t AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(p.t AS INT) + 1 END - CAST(p.t AS INT), 0)) AS cx,
        a0.y + (coalesce(a1.y, c.y1) - a0.y) * min(1.0, (p.t - CAST(p.t AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(p.t AS INT) + 1 END - CAST(p.t AS INT), 0)) AS cy
    FROM tc0 c CROSS JOIN hero_pos p ON p.game_id = c.game_id AND p.pid = c.pid AND p.t BETWEEN c.td - 10 AND c.td
        JOIN unit_pos a0 ON a0.game_id = c.game_id AND a0.uid = c.uid AND a0.t = CAST(p.t AS INT)
        LEFT JOIN unit_pos a1 ON a1.game_id = c.game_id AND a1.uid = c.uid AND a1.t = CAST(p.t AS INT) + 1
),
rs5 AS MATERIALIZED (
    SELECT game_id, pid, uid, td, rg, t, (hx - cx) * (hx - cx) + (hy - cy) * (hy - cy) AS d2 FROM rs5a
),
rl AS MATERIALIZED (
    SELECT game_id, pid, uid, td, min(t) AS t_first,
        max(CASE WHEN d2 > (rg + 98) * (rg + 98) THEN t END) AS t_out,
        min(CASE WHEN d2 <= (rg + 98) * (rg + 98) THEN t END) AS t_in
    FROM rs5 GROUP BY 1, 2, 3, 4
),
rl2 AS MATERIALIZED (
    SELECT s.game_id, s.pid, s.uid, min(s.t) AS t_in2
    FROM rl r CROSS JOIN rs5 s ON s.game_id = r.game_id AND s.pid = r.pid AND s.uid = r.uid
    WHERE r.t_out IS NOT NULL AND s.t > r.t_out AND s.d2 <= (s.rg + 98) * (s.rg + 98) GROUP BY 1, 2, 3
),
fz AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid,
        abs(d - 360 * round(d / 360)) AS face_err
    FROM (
        SELECT c.game_id, c.pid, c.uid, p.yaw - degrees(atan2(
            a0.y + (coalesce(a1.y, c.y1) - a0.y) * min(1.0, (w.s0 - CAST(w.s0 AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(w.s0 AS INT) + 1 END - CAST(w.s0 AS INT), 0)) - p.y,
            a0.x + (coalesce(a1.x, c.x1) - a0.x) * min(1.0, (w.s0 - CAST(w.s0 AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(w.s0 AS INT) + 1 END - CAST(w.s0 AS INT), 0)) - p.x)) AS d
        FROM tc0 c CROSS JOIN sw1 w ON w.game_id = c.game_id AND w.uid = c.uid AND w.who = 'c' AND w.pid = c.pid
            CROSS JOIN hero_pos p ON p.game_id = c.game_id AND p.pid = c.pid AND p.t = w.s0
            CROSS JOIN unit_pos a0 ON a0.game_id = c.game_id AND a0.uid = c.uid AND a0.t = CAST(w.s0 AS INT)
            LEFT JOIN unit_pos a1 ON a1.game_id = c.game_id AND a1.uid = c.uid AND a1.t = CAST(w.s0 AS INT) + 1
    ) c
),
pv AS MATERIALIZED (
    SELECT x.game_id, x.pid, x.uid, x.pt, (SELECT max(t) FROM hero_pos WHERE game_id = x.game_id AND pid = x.pid AND t BETWEEN x.pt - 0.25 AND x.pt) AS ph
    FROM (SELECT c.game_id, c.pid, c.uid, (SELECT max(o2.td) FROM op o2 WHERE o2.game_id = c.game_id AND o2.pid = c.pid AND o2.outcome = 'lh' AND o2.td < c.td) AS pt
        FROM tc0 c) x
),
nr AS MATERIALIZED (
    SELECT v.game_id, v.pid, v.uid, v.pt,
        (p.x - (a0.x + (coalesce(a1.x, c.x1) - a0.x) * min(1.0, (v.pt - CAST(v.pt AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(v.pt AS INT) + 1 END - CAST(v.pt AS INT), 0))))
            * (p.x - (a0.x + (coalesce(a1.x, c.x1) - a0.x) * min(1.0, (v.pt - CAST(v.pt AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(v.pt AS INT) + 1 END - CAST(v.pt AS INT), 0))))
        + (p.y - (a0.y + (coalesce(a1.y, c.y1) - a0.y) * min(1.0, (v.pt - CAST(v.pt AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(v.pt AS INT) + 1 END - CAST(v.pt AS INT), 0))))
            * (p.y - (a0.y + (coalesce(a1.y, c.y1) - a0.y) * min(1.0, (v.pt - CAST(v.pt AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN c.td ELSE CAST(v.pt AS INT) + 1 END - CAST(v.pt AS INT), 0)))) AS d2,
        c.rg
    FROM pv v CROSS JOIN tc0 c ON c.game_id = v.game_id AND c.pid = v.pid AND c.uid = v.uid
        CROSS JOIN hero_pos p ON p.game_id = v.game_id AND p.pid = v.pid AND p.t = v.ph
        CROSS JOIN unit_pos a0 ON a0.game_id = v.game_id AND a0.uid = v.uid AND a0.t = CAST(v.pt AS INT)
        LEFT JOIN unit_pos a1 ON a1.game_id = v.game_id AND a1.uid = v.uid AND a1.t = CAST(v.pt AS INT) + 1
    WHERE v.pt IS NOT NULL AND v.ph IS NOT NULL
),
tc AS MATERIALIZED (
    SELECT c.game_id, c.arm, c.pid, c.hero, c.uid, c.td, w.s0, f.face_err,
        CASE WHEN r.t_out IS NULL THEN c.td - r.t_first ELSE c.td - coalesce(r2.t_in2, c.td) END AS reach_lead,
        r.t_out IS NULL AND r.t_first <= c.td - 9.8 AS reach_cap,
        c.td - v.pt AS chain_gap,
        CASE WHEN n.d2 IS NULL THEN NULL WHEN n.d2 <= (c.rg + 98) * (c.rg + 98) THEN 1 ELSE 0 END AS next_ready
    FROM tc0 c
        LEFT JOIN rl r ON r.game_id = c.game_id AND r.pid = c.pid AND r.uid = c.uid
        LEFT JOIN rl2 r2 ON r2.game_id = c.game_id AND r2.pid = c.pid AND r2.uid = c.uid
        LEFT JOIN sw1 w ON w.game_id = c.game_id AND w.uid = c.uid AND w.who = 'c' AND w.pid = c.pid
        LEFT JOIN fz f ON f.game_id = c.game_id AND f.pid = c.pid AND f.uid = c.uid
        LEFT JOIN pv v ON v.game_id = c.game_id AND v.pid = c.pid AND v.uid = c.uid
        LEFT JOIN nr n ON n.game_id = c.game_id AND n.pid = c.pid AND n.uid = c.uid
),
