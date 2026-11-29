-- Fragment (`-- include: lt_hits`, after mid_creep_opps; param arm): the mid's own attack damage and Part A of @lasthit_timing, the creeps under the mid's own tower.
-- hdl, hdp: the median damage (unit_hit dmg, no inflictor, on a lane creep) of each mid's attacks in the game, per level (hdl, n hits; used from
-- 5 hits) and over the game (hdp). A hit's level is the hero_pos lvl at its time.
-- tsa: per enemy lane creep of the mid lane that died before 600 s, the shots a tower landed on it (tower_shot): count, first time, `tdmg` the HP a
-- shot took (the mean over the shots not at the death tick, which is cut short; the largest when it has no other).
-- ta: Part A's creeps: a tsa creep in dd (died in a clean second, the mid of the other team) whose tower is that mid's team's, with the mid alive and
-- within 1500 of it at the first shot (hero_pos at or just before, unit_pos at the nearest whole second). The outcome o: lh, denied, tower
-- (by_kind tower), other. One row per creep.
-- ah: the mid's attack hits on the creep (unit_hit by the mid on a creep of that name and team, no inflictor, from 12 s before the first shot to the death),
-- each matched to the creep's own HP trace (creep_hp): the drop at the same tick (0.04 s before to 0.1 s after the hit) equal to the hit's damage, or
-- to it plus the tower's `tdmg` (the tower's shot landed on the same tick), or the death tick when the creep died with less HP than that. A hit with no
-- such drop is not kept. hp_b: the creep's HP just before; kill: the hit took it to 0; rel: the hit's time minus the creep's next tower shot after it
-- (negative: before the shot); x_tower, x_hit: hp_b in units of tdmg and of the mid's median hit.
-- ta2: per creep: hits, the first hit's lead on the death (td minus its time), shots_before (tower shots landed before the first hit), hp_tw (hp_b in
-- tdmg at the last hit that did not kill; NULL when none).
-- Ends with a comma.
hdh AS MATERIALIZED (
    SELECT u.game_id, u.ap AS pid, u.dmg,
        (SELECT p.lvl FROM hero_pos p WHERE p.game_id = u.game_id AND p.pid = u.ap AND p.t >= u.t - 0.001 ORDER BY p.t LIMIT 1) AS lvl
    FROM mids m CROSS JOIN unit_hit u ON u.game_id = m.game_id
    WHERE u.t < 600 AND u.ap = m.pid AND u.ak = 'hero' AND u.tk = 'lane' AND (u.inf IS NULL OR u.inf = '')
),
hdr AS (
    SELECT game_id, pid, lvl, dmg, row_number() OVER (PARTITION BY game_id, pid, lvl ORDER BY dmg) AS rn, count(*) OVER (PARTITION BY game_id, pid, lvl) AS n,
        row_number() OVER (PARTITION BY game_id, pid ORDER BY dmg) AS rp, count(*) OVER (PARTITION BY game_id, pid) AS np
    FROM hdh
),
hdl AS MATERIALIZED (SELECT game_id, pid, lvl, avg(dmg) AS med, max(n) AS n FROM hdr WHERE rn IN ((n + 1) / 2, (n + 2) / 2) GROUP BY 1, 2, 3),
hdp AS MATERIALIZED (SELECT game_id, pid, avg(dmg) AS med FROM hdr WHERE rp IN ((np + 1) / 2, (np + 2) / 2) GROUP BY 1, 2),
tsa AS MATERIALIZED (
    SELECT s.game_id, s.uid, s.team, count(*) AS shots, min(s.t) AS t0,
        coalesce(avg(CASE WHEN abs(s.t - u.t1) > 0.05 THEN s.dmg END), max(s.dmg)) AS tdmg
    FROM tower_shot s JOIN rp_unit u ON u.game_id = s.game_id AND u.uid = s.uid
    WHERE s.game_id IN (SELECT game_id FROM mp) AND u.lane = 'mid' AND u.end = 'death' AND u.t1 < 600
    GROUP BY s.game_id, s.uid, s.team
),
ta AS MATERIALIZED (
    SELECT d.game_id, d.pid, d.arm, d.hero, d.uid, d.name, d.cteam, d.td, d.maxhp, u.type, a.shots, a.t0, a.tdmg,
        CASE d.outcome WHEN 'lh' THEN 'lh' WHEN 'denied' THEN 'denied' WHEN 'creep_or_tower' THEN CASE WHEN d.by_kind = 'tower' THEN 'tower' ELSE 'other' END ELSE 'other' END AS o
    FROM dd d
        JOIN rp_unit u ON u.game_id = d.game_id AND u.uid = d.uid
        JOIN tsa a ON a.game_id = d.game_id AND a.uid = d.uid AND a.team <> d.cteam
        JOIN unit_pos cp ON cp.game_id = d.game_id AND cp.uid = d.uid AND cp.t = CAST(a.t0 + 0.5 AS INT)
    WHERE u.lane = 'mid' AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || d.arm || ',') > 0)
        AND (SELECT (p.x - cp.x) * (p.x - cp.x) + (p.y - cp.y) * (p.y - cp.y) FROM hero_pos p
            WHERE p.game_id = d.game_id AND p.pid = d.pid AND p.t BETWEEN a.t0 - 0.25 AND a.t0 ORDER BY p.t DESC LIMIT 1) <= 1500 * 1500
),
chd AS MATERIALIZED (
    SELECT c.game_id, c.uid, c.t, c.hp, lag(c.hp) OVER (PARTITION BY c.game_id, c.uid ORDER BY c.t) AS prev
    FROM ta t CROSS JOIN creep_hp c ON c.game_id = t.game_id AND c.uid = t.uid
),
ah0 AS MATERIALIZED (
    SELECT t.game_id, t.pid, t.uid, h.t AS ht, h.dmg, t.tdmg
    FROM ta t CROSS JOIN unit_hit h ON h.game_id = t.game_id AND h.t >= t.t0 - 12 AND h.t <= t.td + 0.1
    WHERE h.ak = 'hero' AND h.ap = t.pid AND h.tk = 'lane' AND h.tn = t.name AND h.tt = t.cteam AND (h.inf IS NULL OR h.inf = '')
),
ah1 AS MATERIALIZED (
    SELECT h.game_id, h.pid, h.uid, h.ht, h.dmg, h.tdmg, c.prev AS hp_b, c.hp = 0 AS kill,
        row_number() OVER (PARTITION BY h.game_id, h.uid, h.ht, h.dmg ORDER BY abs(c.t - h.ht)) AS rk
    FROM ah0 h JOIN chd c ON c.game_id = h.game_id AND c.uid = h.uid AND c.t BETWEEN h.ht - 0.04 AND h.ht + 0.1 AND c.prev > c.hp
    WHERE abs((c.prev - c.hp) - h.dmg) <= 1.5 OR abs((c.prev - c.hp) - h.dmg - h.tdmg) <= 1.5 OR (c.hp = 0 AND c.prev - c.hp <= h.dmg + h.tdmg + 1.5)
),
ah AS MATERIALIZED (
    SELECT h.game_id, h.pid, h.uid, h.ht, h.hp_b, h.kill,
        h.ht - (SELECT min(s.t) FROM tower_shot s WHERE s.game_id = h.game_id AND s.uid = h.uid AND s.t > h.ht + 0.001) AS rel,
        h.hp_b / h.tdmg AS x_tower,
        h.hp_b / coalesce(l.med, p.med) AS x_hit
    FROM ah1 h
        LEFT JOIN hdl l ON l.game_id = h.game_id AND l.pid = h.pid AND l.n >= 5
            AND l.lvl = (SELECT q.lvl FROM hero_pos q WHERE q.game_id = h.game_id AND q.pid = h.pid AND q.t >= h.ht - 0.001 ORDER BY q.t LIMIT 1)
        LEFT JOIN hdp p ON p.game_id = h.game_id AND p.pid = h.pid
    WHERE h.rk = 1
),
ta2 AS MATERIALIZED (
    SELECT t.game_id, t.uid, count(a.ht) AS hits, t.td - min(a.ht) AS lead,
        (SELECT count(*) FROM tower_shot s WHERE s.game_id = t.game_id AND s.uid = t.uid AND s.t < min(a.ht) - 0.001) AS shots_before,
        (SELECT x.x_tower FROM ah x WHERE x.game_id = t.game_id AND x.uid = t.uid AND x.kill = 0 ORDER BY x.ht DESC LIMIT 1) AS hp_tw
    FROM ta t LEFT JOIN ah a ON a.game_id = t.game_id AND a.uid = t.uid
    GROUP BY t.game_id, t.uid
),
