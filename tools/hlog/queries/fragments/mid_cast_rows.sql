-- Fragment (`-- include: mid_cast_rows`, after mid_window and mid_rate; param arm): the cast funnel's rows, as @mid_casts describes them.
-- kd: lane creep deaths before 606 s in the games read. cc: each hero_cast by a mid in a clean second, with te, the end of its hit window (the next cast of the
-- same inf by the pid, or tc + 5). ch: the hits in the window (unit_hit by the pid with the cast's inf; unit_hit has no target id, so a hit is counted, not a creep).
-- ca: counts and damage by target. ck: the creeps the cast killed (enemy team) or denied (own team): a death credited to the mid (by_pid or by_own) within 0.1 s of
-- a hit of the window on a creep of that name and team; in3 counts those with a death in (floor(tc), floor(tc) + 3]. cz: one row per cast with class, state, price,
-- and the mana reserve: mana_after (hero_pos mana, first row at or after tc + 0.4), mana_after_share (of that row's max mana), res_cost (the mana cost, at its level, of the
-- most expensive other ability the mid has already cast in the game: the level is that of its latest cast before tc, a cost per level from regen_data), reserve_k.
-- include: regen_data
kd AS MATERIALIZED (
    SELECT u.game_id, u.team, u.name, u.t1, u.by_kind, u.by_pid, u.by_own, u.by_team
    FROM rp_unit u
    WHERE u.game_id IN (SELECT game_id FROM mp) AND u.kind = 'lane' AND u.end = 'death' AND u.t1 < 606
),
cc AS MATERIALIZED (
    SELECT m.game_id, m.arm, m.pid, m.hero, m.team, m.epid, m.eteam, m.rg, c.t AS tc, cs.t AS s, c.inf,
        min(coalesce((SELECT min(c2.t) FROM hero_cast c2 WHERE c2.game_id = c.game_id AND c2.pid = c.pid AND c2.inf = c.inf AND c2.t > c.t), 1e9), c.t + 5) AS te
    FROM cs CROSS JOIN mp m ON m.game_id = cs.game_id
        CROSS JOIN hero_cast c ON c.game_id = m.game_id AND c.pid = m.pid AND c.t >= cs.t AND c.t < cs.t + 1
    WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0)
),
ch AS MATERIALIZED (
    SELECT cc.game_id, cc.pid, cc.tc, cc.inf, cc.team, cc.eteam, cc.epid, h.t AS ht, h.tk, h.tt, h.tp, h.tn, h.dmg
    FROM cc CROSS JOIN unit_hit h ON h.game_id = cc.game_id AND h.t >= cc.tc AND h.t < cc.te
    WHERE h.ak = 'hero' AND h.ap = cc.pid AND h.inf = cc.inf
),
ca AS MATERIALIZED (
    SELECT game_id, pid, tc, inf,
        sum(tk = 'lane' AND tt = eteam) AS cr_hits, sum(tk = 'lane' AND tt = team) AS own_hits,
        sum(tk = 'hero' AND tt = eteam) AS hero_hits, sum(tk = 'hero' AND tp = epid) AS mid_hits,
        sum(CASE WHEN tk = 'hero' AND tt = eteam THEN dmg ELSE 0 END) AS hero_dmg
    FROM ch GROUP BY game_id, pid, tc, inf
),
ck AS MATERIALIZED (
    SELECT cc.game_id, cc.pid, cc.tc, cc.inf,
        sum(d.team = cc.eteam) AS kills, sum(d.team = cc.team) AS denies, sum(d.t1 > cc.s AND d.t1 <= cc.s + 3) AS in3
    FROM cc CROSS JOIN kd d ON d.game_id = cc.game_id AND d.t1 >= cc.tc - 0.1 AND d.t1 < cc.te + 0.1
    WHERE ((d.team = cc.eteam AND ((d.by_kind = 'hero' AND d.by_pid = cc.pid) OR (d.by_own = cc.pid AND d.by_team <> d.team)))
        OR (d.team = cc.team AND ((d.by_kind = 'deny' AND d.by_pid = cc.pid) OR (d.by_own = cc.pid AND d.by_team = d.team))))
        AND EXISTS (SELECT 1 FROM ch WHERE ch.game_id = cc.game_id AND ch.pid = cc.pid AND ch.tc = cc.tc AND ch.inf = cc.inf
            AND ch.tk = 'lane' AND ch.tn = d.name AND ch.tt = d.team AND ch.ht BETWEEN d.t1 - 0.1 AND d.t1 + 0.1)
    GROUP BY cc.game_id, cc.pid, cc.tc, cc.inf
),
cz AS MATERIALIZED (
    SELECT cc.game_id, cc.arm, cc.pid, cc.hero, cc.tc, cc.s, cc.inf,
        coalesce(ca.cr_hits, 0) AS cr_hits, coalesce(ca.own_hits, 0) AS own_hits, coalesce(ca.hero_hits, 0) AS hero_hits, coalesce(ca.mid_hits, 0) AS mid_hits,
        coalesce(ca.hero_dmg, 0) AS hero_dmg, coalesce(ck.kills, 0) AS kills, coalesce(ck.denies, 0) AS denies, coalesce(ck.in3, 0) AS in3,
        m1.hp * 1.0 / m1.mhp AS hp, m1.ec500,
        (SELECT mana * 1.0 / maxmana FROM hero_pos WHERE game_id = cc.game_id AND pid = cc.pid AND t >= cc.s - 1.01 AND t < cc.s - 0.5 ORDER BY t LIMIT 1) AS mana,
        (SELECT lvl FROM hero_pos WHERE game_id = cc.game_id AND pid = cc.pid AND t >= cc.s - 1.01 AND t < cc.s - 0.5 ORDER BY t LIMIT 1) AS lvl,
        sqrt((m1.x - e1.x) * (m1.x - e1.x) + (m1.y - e1.y) * (m1.y - e1.y)) AS d_enemy,
        CASE WHEN e1.x IS NULL THEN NULL WHEN (m1.x - e1.x) * (m1.x - e1.x) + (m1.y - e1.y) * (m1.y - e1.y) <= (cc.rg + 150) * (cc.rg + 150) THEN 'yes' ELSE 'no' END AS enemy_in_range,
        CASE WHEN m1.x IS NULL THEN NULL ELSE (SELECT count(*) FROM unit_pos p JOIN rp_unit u ON u.game_id = p.game_id AND u.uid = p.uid
            WHERE p.game_id = cc.game_id AND p.t = cc.s - 1 AND u.kind = 'lane' AND u.team = cc.eteam AND p.hp * 2 <= u.maxhp
                AND (p.x - m1.x) * (p.x - m1.x) + (p.y - m1.y) * (p.y - m1.y) <= 700 * 700) END AS half,
        (SELECT mana FROM hero_pos WHERE game_id = cc.game_id AND pid = cc.pid AND t <= cc.tc AND t > cc.tc - 1 ORDER BY t DESC LIMIT 1)
            - (SELECT mana FROM hero_pos WHERE game_id = cc.game_id AND pid = cc.pid AND t >= cc.tc + 0.4 AND t < cc.tc + 1.4 ORDER BY t LIMIT 1) AS mana_spent,
        (SELECT mana FROM hero_pos WHERE game_id = cc.game_id AND pid = cc.pid AND t >= cc.tc + 0.4 AND t < cc.tc + 1.4 ORDER BY t LIMIT 1) AS mana_after,
        (SELECT mana * 1.0 / maxmana FROM hero_pos WHERE game_id = cc.game_id AND pid = cc.pid AND t >= cc.tc + 0.4 AND t < cc.tc + 1.4 ORDER BY t LIMIT 1) AS mana_after_share,
        (SELECT max(a.mana) FROM (SELECT c2.inf, max(c2.lvl) AS lv FROM hero_cast c2
                WHERE c2.game_id = cc.game_id AND c2.pid = cc.pid AND c2.t < cc.tc AND c2.inf <> cc.inf GROUP BY c2.inf) k
            JOIN am a ON a.ab = k.inf AND a.lvl = (SELECT max(b.lvl) FROM am b WHERE b.ab = k.inf AND b.lvl <= k.lv)) AS res_cost,
        coalesce(x3.c_lh + x3.c_dn, (SELECT c_lh + c_dn FROM rs_hero WHERE game_id = cc.game_id AND pid = cc.pid AND t <= cc.s + 3 ORDER BY t DESC LIMIT 1))
            - (m0.c_lh + m0.c_dn) - coalesce(ck.in3, 0) AS followed,
        3 * r.per_sec AS expected,
        coalesce(x3.c_gold, (SELECT c_gold FROM rs_hero WHERE game_id = cc.game_id AND pid = cc.pid AND t <= cc.s + 3 ORDER BY t DESC LIMIT 1)) - m0.c_gold AS gold3,
        coalesce(x5.c_dmg_in, (SELECT c_dmg_in FROM rs_hero WHERE game_id = cc.game_id AND pid = cc.pid AND t <= cc.s + 5 ORDER BY t DESC LIMIT 1)) - m0.c_dmg_in AS dmg_in5,
        x3.t IS NULL OR x5.t IS NULL AS short
    FROM cc
        LEFT JOIN ca ON ca.game_id = cc.game_id AND ca.pid = cc.pid AND ca.tc = cc.tc AND ca.inf = cc.inf
        LEFT JOIN ck ON ck.game_id = cc.game_id AND ck.pid = cc.pid AND ck.tc = cc.tc AND ck.inf = cc.inf
        LEFT JOIN rs_hero m0 ON m0.game_id = cc.game_id AND m0.pid = cc.pid AND m0.t = cc.s
        LEFT JOIN rs_hero m1 ON m1.game_id = cc.game_id AND m1.pid = cc.pid AND m1.t = cc.s - 1
        LEFT JOIN rs_hero e1 ON e1.game_id = cc.game_id AND e1.pid = cc.epid AND e1.t = cc.s - 1
        LEFT JOIN rs_hero x3 ON x3.game_id = cc.game_id AND x3.pid = cc.pid AND x3.t = cc.s + 3
        LEFT JOIN rs_hero x5 ON x5.game_id = cc.game_id AND x5.pid = cc.pid AND x5.t = cc.s + 5
        LEFT JOIN rate r ON r.game_id = cc.game_id AND r.pid = cc.pid
),
cx AS MATERIALIZED (
    SELECT z.*,
        CASE WHEN kills > 0 AND hero_hits > 0 THEN 'lh+hero' WHEN kills > 0 THEN 'lh' WHEN hero_hits > 0 THEN 'hero' WHEN cr_hits > 0 THEN 'creeps' ELSE 'none' END AS class,
        followed - expected AS excess,
        CASE WHEN res_cost > 0 THEN mana_after * 1.0 / res_cost END AS reserve_k,
        CASE WHEN half IS NULL THEN NULL WHEN half = 0 THEN '0' WHEN half <= 2 THEN '1-2' ELSE '3+' END AS half_band
    FROM cz z
),
