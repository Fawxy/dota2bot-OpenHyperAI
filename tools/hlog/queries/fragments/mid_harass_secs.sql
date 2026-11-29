-- Fragment (`-- include: mid_harass_secs`, after mid_window; param arm): the harass funnel's rows, as @mid_harass describes them.
-- rate: per game and mid, the last hits plus denies (rs_hero c_lh + c_dn) it gained per clean second. hs: one row per (mid, clean second) where the enemy
-- mid stood within the mid's base attack range + 150 and was visible to its team (the enemy's hero_pos v2 for Radiant, v3 for Dire, at that second).
-- ho: hs with the taken flags (ord_t the first attack order on the enemy mid in [t, t+1), pro only; hit; cast_on) and the state; hf adds the first hit and
-- the first move or stop order within 1.5 s after the order; hz the order's outcome and the price. Ends with a comma.
rate AS MATERIALIZED (
    SELECT m.game_id, m.pid, 1.0 * sum((r.c_lh + r.c_dn) - coalesce(r0.c_lh + r0.c_dn, 0)) / count(*) AS per_sec
    FROM mp m CROSS JOIN cs ON cs.game_id = m.game_id
        CROSS JOIN rs_hero r ON r.game_id = m.game_id AND r.pid = m.pid AND r.t = cs.t
        LEFT JOIN rs_hero r0 ON r0.game_id = m.game_id AND r0.pid = m.pid AND r0.t = cs.t - 1
    GROUP BY m.game_id, m.pid
),
hs AS MATERIALIZED (
    SELECT m.game_id, m.arm, m.pid, m.hero, m.epid, m.team, m.rg, m.erg, m.ranged, cs.t AS s,
        me.hp * 1.0 / me.mhp AS hp, me.own_f, me.en_f, me.ec500, me.tw_en, me.c_dmg_out AS out0, me.c_dmg_in AS in0, me.c_dmg_creep AS cr0, me.c_lh + me.c_dn AS ld0,
        en.hp * 1.0 / en.mhp AS ehp, en.own_f AS eown_f, en.en_f AS een_f, en.ec500 AS eec500, en.c_lh + en.c_dn AS eld0
    FROM mp m CROSS JOIN cs ON cs.game_id = m.game_id
        CROSS JOIN rs_hero me ON me.game_id = m.game_id AND me.pid = m.pid AND me.t = cs.t
        CROSS JOIN rs_hero en ON en.game_id = m.game_id AND en.pid = m.epid AND en.t = cs.t
    WHERE (me.x - en.x) * (me.x - en.x) + (me.y - en.y) * (me.y - en.y) <= (m.rg + 150) * (m.rg + 150)
        AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0)
        AND (SELECT CASE WHEN m.team = 2 THEN v2 ELSE v3 END FROM hero_pos WHERE game_id = m.game_id AND pid = m.epid AND t >= cs.t - 0.01 AND t < cs.t + 0.5 ORDER BY t LIMIT 1) = 1
),
ho AS MATERIALIZED (
    SELECT h.*,
        CASE WHEN h.arm = 'pro' THEN (SELECT min(t) FROM hero_order WHERE game_id = h.game_id AND pid = h.pid AND type = 4 AND tp = h.epid AND t >= h.s AND t < h.s + 1) END AS ord_t,
        EXISTS (SELECT 1 FROM unit_hit u WHERE u.game_id = h.game_id AND u.t >= h.s AND u.t < h.s + 1 AND u.ak = 'hero' AND u.ap = h.pid AND u.tk = 'hero'
            AND u.tp = h.epid AND (u.inf IS NULL OR u.inf = '')) AS hit,
        EXISTS (SELECT 1 FROM hero_cast c WHERE c.game_id = h.game_id AND c.pid = h.pid AND c.tp = h.epid AND c.t >= h.s AND c.t < h.s + 1) AS cast_on,
        EXISTS (SELECT 1 FROM hero_pos p WHERE p.game_id = h.game_id AND p.pid = h.epid AND p.t >= h.s - 0.6 AND p.t <= h.s AND p.act = 1503)
            OR EXISTS (SELECT 1 FROM unit_hit u WHERE u.game_id = h.game_id AND u.t >= h.s - 0.6 AND u.t <= h.s AND u.ak = 'hero' AND u.ap = h.epid AND u.tk = 'lane'
                AND (u.inf IS NULL OR u.inf = '')) AS swing,
        (SELECT mana * 1.0 / maxmana FROM hero_pos WHERE game_id = h.game_id AND pid = h.pid AND t >= h.s - 0.01 AND t < h.s + 0.5 ORDER BY t LIMIT 1) AS mana,
        (SELECT lvl FROM hero_pos WHERE game_id = h.game_id AND pid = h.pid AND t >= h.s - 0.01 AND t < h.s + 0.5 ORDER BY t LIMIT 1) AS lvl,
        (SELECT mana * 1.0 / maxmana FROM hero_pos WHERE game_id = h.game_id AND pid = h.epid AND t >= h.s - 0.01 AND t < h.s + 0.5 ORDER BY t LIMIT 1) AS emana,
        (SELECT lvl FROM hero_pos WHERE game_id = h.game_id AND pid = h.epid AND t >= h.s - 0.01 AND t < h.s + 0.5 ORDER BY t LIMIT 1) AS elvl
    FROM hs h
),
hf AS MATERIALIZED (
    SELECT o.*,
        (SELECT min(t) FROM unit_hit u WHERE u.game_id = o.game_id AND u.t >= o.ord_t AND u.t <= o.ord_t + 1.5 AND u.ak = 'hero' AND u.ap = o.pid AND u.tk = 'hero'
            AND u.tp = o.epid AND (u.inf IS NULL OR u.inf = '')) AS fh_t,
        (SELECT min(t) FROM hero_order WHERE game_id = o.game_id AND pid = o.pid AND type IN (1, 21) AND t > o.ord_t AND t <= o.ord_t + 1.5) AS cn_t
    FROM ho o
),
hz AS MATERIALIZED (
    SELECT o.*,
        CASE WHEN o.ord_t IS NULL THEN NULL ELSE
            CASE WHEN o.fh_t IS NOT NULL AND (o.cn_t IS NULL OR o.fh_t <= o.cn_t) THEN 'landed' WHEN o.cn_t IS NOT NULL THEN 'cancelled' ELSE 'other' END END AS ord_outcome,
        coalesce(x5.c_dmg_out, (SELECT c_dmg_out FROM rs_hero WHERE game_id = o.game_id AND pid = o.pid AND t <= o.s + 5 ORDER BY t DESC LIMIT 1)) - o.out0 AS dealt5,
        coalesce(x5.c_dmg_in, (SELECT c_dmg_in FROM rs_hero WHERE game_id = o.game_id AND pid = o.pid AND t <= o.s + 5 ORDER BY t DESC LIMIT 1)) - o.in0 AS taken5,
        coalesce(x5.c_dmg_creep, (SELECT c_dmg_creep FROM rs_hero WHERE game_id = o.game_id AND pid = o.pid AND t <= o.s + 5 ORDER BY t DESC LIMIT 1)) - o.cr0 AS creep5,
        x5.t IS NULL AS short5,
        coalesce(m30.c_lh + m30.c_dn, (SELECT c_lh + c_dn FROM rs_hero WHERE game_id = o.game_id AND pid = o.pid AND t <= o.s + 30 ORDER BY t DESC LIMIT 1)) - o.ld0 AS ld30,
        coalesce(e30.c_lh + e30.c_dn, (SELECT c_lh + c_dn FROM rs_hero WHERE game_id = o.game_id AND pid = o.epid AND t <= o.s + 30 ORDER BY t DESC LIMIT 1)) - o.eld0 AS eld30,
        30 * r.per_sec AS exp30, 30 * er.per_sec AS eexp30, m30.t IS NULL OR e30.t IS NULL AS short30
    FROM hf o
        LEFT JOIN rs_hero x5 ON x5.game_id = o.game_id AND x5.pid = o.pid AND x5.t = o.s + 5
        LEFT JOIN rs_hero m30 ON m30.game_id = o.game_id AND m30.pid = o.pid AND m30.t = o.s + 30
        LEFT JOIN rs_hero e30 ON e30.game_id = o.game_id AND e30.pid = o.epid AND e30.t = o.s + 30
        LEFT JOIN rate r ON r.game_id = o.game_id AND r.pid = o.pid
        LEFT JOIN rate er ON er.game_id = o.game_id AND er.pid = o.epid
),
