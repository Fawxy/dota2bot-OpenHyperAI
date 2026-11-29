-- Fragment (`-- include: regen_rows`; params like, arm, pos, game): the regen funnel's rows, as @regen describes them. Ends with a comma.
-- (A numeric `--p pos=2` binds as REAL and concatenates as '2.0': replace() takes the '.0' off.)
-- hr: the heroes read (replay_heroes' pro and bot games, position known, a pro game with a `swap` left out) and fo: each team's fountain (dynamic.js FOUNTAIN).
-- ux: each hero_item row before 600 s whose item is in regen_data's ri, with the state at floor(t) - 1 (rs_hero row, hero_pos mana row), the nominal restore and
-- the damage taken inside the item's duration. lw: the seconds that can begin a low spell (alive, in lane: within 2500 of the lane's own front in rs_lane, and HP share under
-- 0.45 or mana share under 0.30), lp each with the previous such second; lr those that follow a gap (a candidate start) with the first second at or after it that ends a spell (HP share
-- at least 0.55 or mana share at least 0.40, or the hero's last alive second before a death: e, NULL if none before 600); ls the candidates that start a spell: the first, or one
-- after the previous candidate's end e; sp: the spells, how they ended (cross, died, open); bx: each regen hero_buy.
-- include: replay_heroes
-- include: regen_data
hr AS MATERIALIZED (
    SELECT r.game_id, r.pid, r.team, gm.rarm AS arm, r.pos, r.hero FROM rp_hero r JOIN gm ON gm.game_id = r.game_id
    WHERE gm.rarm IS NOT NULL AND r.pos IS NOT NULL AND NOT EXISTS (SELECT 1 FROM rp_hero s WHERE s.game_id = r.game_id AND s.swap = 1)
    UNION ALL SELECT b.game_id, b.pid, b.team, b.arm, b.pos, b.hero FROM bots b
),
hs AS MATERIALIZED (
    SELECT * FROM hr WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) AND (:pos IS NULL OR instr(',' || replace(:pos, '.0', '') || ',', ',' || pos || ',') > 0)
        AND (:game IS NULL OR game_id = :game)
),
fo(team, fx, fy) AS (VALUES (2, -6850, -6461), (3, 7020, 6345)),
ux AS MATERIALIZED (
    SELECT h.game_id, h.arm, h.pos, h.pid, h.hero, h.team, i.t, i.inf AS item, i.tp, CAST(i.t AS INT) - 1 AS s,
        r.hp * 1.0 / r.mhp AS hp_sh, r.mhp - r.hp AS miss_hp, p.mana * 1.0 / p.maxmana AS mana_sh, p.maxmana - p.mana AS miss_mana,
        r.en900, r.ne_d, r.own_f,
        sqrt((r.x - f.fx) * (r.x - f.fx) + (r.y - f.fy) * (r.y - f.fy)) <= 2000 AS near_base,
        (SELECT r.t - r1.t FROM rs_hero r1 CROSS JOIN rs_hero r0 ON r0.game_id = r1.game_id AND r0.pid = r1.pid AND r0.t = r1.t - 1
            WHERE r1.game_id = h.game_id AND r1.pid = h.pid AND r1.t <= r.t AND r1.t >= r.t - 30 AND r1.c_dmg_in > r0.c_dmg_in ORDER BY r1.t DESC LIMIT 1) AS since_hero_dmg,
        ri.hp AS nom_hp, ri.mana AS nom_mana, ri.dur,
        CASE WHEN i.inf IN ('item_bottle', 'item_clarity', 'item_flask') THEN
            (SELECT c_dmg_in + c_dmg_tower FROM rs_hero WHERE game_id = h.game_id AND pid = h.pid AND t <= CAST(ceil(i.t + ri.dur) AS INT) ORDER BY t DESC LIMIT 1)
            - (SELECT c_dmg_in + c_dmg_tower FROM rs_hero WHERE game_id = h.game_id AND pid = h.pid AND t <= CAST(ceil(i.t) AS INT) ORDER BY t DESC LIMIT 1) > 0 END AS broken
    FROM hs h CROSS JOIN hero_item i ON i.game_id = h.game_id AND i.pid = h.pid AND i.t < 600
        CROSS JOIN ri ON ri.item = i.inf
        LEFT JOIN rs_hero r ON r.game_id = h.game_id AND r.pid = h.pid AND r.t = CAST(i.t AS INT) - 1
        LEFT JOIN hero_pos p ON p.rowid = (SELECT rowid FROM hero_pos WHERE game_id = h.game_id AND pid = h.pid AND t >= CAST(i.t AS INT) - 1.01 AND t < CAST(i.t AS INT) - 0.9 ORDER BY t LIMIT 1)
        LEFT JOIN fo f ON f.team = h.team
),
uz AS (
    SELECT *,
        CASE WHEN nom_hp IS NOT NULL AND miss_hp IS NOT NULL THEN max(0, nom_hp - miss_hp) END AS ovf_hp,
        CASE WHEN nom_mana IS NOT NULL AND miss_mana IS NOT NULL THEN max(0, nom_mana - miss_mana) END AS ovf_mana
    FROM ux
),
uy AS MATERIALIZED (
    SELECT *, ovf_hp + ovf_mana AS ovf, CASE WHEN nom_hp + nom_mana > 0 THEN (ovf_hp + ovf_mana) / (nom_hp + nom_mana) END AS ovf_share FROM uz
),
lw AS MATERIALIZED (
    SELECT h.game_id, h.pid, 'hp' AS kind, r.t
    FROM hs h CROSS JOIN rs_hero r ON r.game_id = h.game_id AND r.pid = h.pid AND r.t >= 0 AND r.t < 600 AND r.hp < 0.45 * r.mhp
        CROSS JOIN rs_lane l ON l.game_id = r.game_id AND l.lane = r.lane AND l.team = r.team AND l.t = r.t
    WHERE (r.x - l.fx) * (r.x - l.fx) + (r.y - l.fy) * (r.y - l.fy) <= 2500 * 2500
    UNION ALL
    SELECT h.game_id, h.pid, 'mana', r.t
    FROM hs h CROSS JOIN rs_hero r ON r.game_id = h.game_id AND r.pid = h.pid AND r.t >= 0 AND r.t < 600
        CROSS JOIN hero_pos p ON p.rowid = (SELECT rowid FROM hero_pos WHERE game_id = r.game_id AND pid = r.pid AND t >= r.t - 0.01 ORDER BY t LIMIT 1)
        CROSS JOIN rs_lane l ON l.game_id = r.game_id AND l.lane = r.lane AND l.team = r.team AND l.t = r.t
    WHERE p.mana < 0.30 * p.maxmana AND (r.x - l.fx) * (r.x - l.fx) + (r.y - l.fy) * (r.y - l.fy) <= 2500 * 2500
),
lp AS MATERIALIZED (
    SELECT *, lag(t) OVER (PARTITION BY game_id, pid, kind ORDER BY t) AS prev FROM lw
),
lr AS MATERIALIZED (
    SELECT a.game_id, a.pid, a.kind, a.t,
        CASE a.kind WHEN 'hp' THEN
            (SELECT r.t FROM rs_hero r WHERE r.game_id = a.game_id AND r.pid = a.pid AND r.t >= a.t AND r.t <= 599
                AND (r.hp >= 0.55 * r.mhp OR NOT EXISTS (SELECT 1 FROM rs_hero n WHERE n.game_id = r.game_id AND n.pid = r.pid AND n.t = r.t + 1)) ORDER BY r.t LIMIT 1)
        ELSE
            (SELECT r.t FROM rs_hero r WHERE r.game_id = a.game_id AND r.pid = a.pid AND r.t >= a.t AND r.t <= 599
                AND ((SELECT p.mana >= 0.40 * p.maxmana FROM hero_pos p WHERE p.game_id = r.game_id AND p.pid = r.pid AND p.t >= r.t - 0.01 ORDER BY p.t LIMIT 1)
                    OR NOT EXISTS (SELECT 1 FROM rs_hero n WHERE n.game_id = r.game_id AND n.pid = r.pid AND n.t = r.t + 1)) ORDER BY r.t LIMIT 1)
        END AS e
    FROM lp a WHERE a.prev IS NULL OR a.t - a.prev > 1
),
lq AS MATERIALIZED (
    SELECT *, row_number() OVER (PARTITION BY game_id, pid, kind ORDER BY t) AS rn, lag(e) OVER (PARTITION BY game_id, pid, kind ORDER BY t) AS pe FROM lr
),
ls AS MATERIALIZED (
    SELECT game_id, pid, kind, t AS t0, e FROM lq WHERE rn = 1 OR pe < t
),
sp AS (
    SELECT s.game_id, h.arm, h.pos, s.pid, h.hero, s.kind, s.t0, s.e, h.team,
        CASE WHEN s.e IS NULL THEN 'open'
            WHEN s.kind = 'hp' AND (SELECT hp >= 0.55 * mhp FROM rs_hero WHERE game_id = s.game_id AND pid = s.pid AND t = s.e) THEN 'cross'
            WHEN s.kind = 'mana' AND (SELECT mana >= 0.40 * maxmana FROM hero_pos WHERE game_id = s.game_id AND pid = s.pid AND t >= s.e - 0.01 ORDER BY t LIMIT 1) THEN 'cross'
            ELSE 'died' END AS how
    FROM ls s JOIN hs h ON h.game_id = s.game_id AND h.pid = s.pid
),
sx AS (
    SELECT p.*, CASE how WHEN 'open' THEN 600 WHEN 'died' THEN e + 1 ELSE e END AS t1,
        (SELECT count(*) FROM hero_item u WHERE u.game_id = p.game_id AND u.pid = p.pid AND u.t >= p.t0 AND u.t < CASE p.how WHEN 'open' THEN 600 ELSE p.e + 1 END
            AND u.inf IN (SELECT item FROM ri WHERE CASE p.kind WHEN 'hp' THEN coalesce(hp, 1) > 0 ELSE coalesce(mana, 1) > 0 END)) AS regens,
        (SELECT sqrt((r.x - f.fx) * (r.x - f.fx) + (r.y - f.fy) * (r.y - f.fy)) <= 2000 FROM rs_hero r CROSS JOIN fo f ON f.team = p.team
            WHERE r.game_id = p.game_id AND r.pid = p.pid AND r.t = coalesce(p.e, 599)) AS at_base
    FROM sp p
),
lx AS MATERIALIZED (
    SELECT *, t1 - t0 AS len,
        CASE WHEN how = 'died' THEN 'died' WHEN how = 'open' THEN 'open' WHEN regens > 0 THEN 'regen' WHEN at_base THEN 'base' ELSE 'passive' END AS cause
    FROM sx
),
bx AS MATERIALIZED (
    SELECT h.game_id, h.arm, h.pos, h.pid, h.hero, b.t, b.item,
        p.hp * 1.0 / p.maxhp AS hp_sh, p.mana * 1.0 / p.maxmana AS mana_sh,
        sqrt((p.x - f.fx) * (p.x - f.fx) + (p.y - f.fy) * (p.y - f.fy)) <= 2000 AS near_base,
        (SELECT i.t - b.t FROM hero_item i WHERE i.game_id = h.game_id AND i.pid = h.pid AND i.t >= b.t AND i.t < 600
            AND (i.inf = b.item OR (b.item = 'item_tango' AND i.inf = 'item_tango_single')) ORDER BY i.t LIMIT 1) AS first_use_s
    FROM hs h CROSS JOIN hero_buy b ON b.game_id = h.game_id AND b.pid = h.pid AND b.t < 600
        LEFT JOIN hero_pos p ON p.rowid = (SELECT rowid FROM hero_pos WHERE game_id = h.game_id AND pid = h.pid AND t <= b.t AND t > b.t - 1 ORDER BY t DESC LIMIT 1)
        LEFT JOIN fo f ON f.team = h.team
    WHERE b.item IN (SELECT item FROM ri)
),
