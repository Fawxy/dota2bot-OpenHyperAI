-- Fragment (`-- include: mid_window`, after replay_heroes; params like, game, arm): the mid lane's clean 1v1 seconds of the replay store.
-- mids: position 2 of each team: a pro game's from rp_hero.pos (a `swap` game left out), a log's bot game's from ev_bot.pos, arm pro, ours or oha
-- (`game`: only that game_id; `arm`: a comma list, applied where the funnel reads a mid, not here, so a pair keeps both). mp: one row per
-- (mid, enemy mid) with each one's hero and base attack range (rg, erg: hero_base, a temp table made from hero_data.json) and class (ranged: base
-- range over 300). cs: the clean seconds, one row per (game, whole second t, 0 <= t < 600) where both mids have an rs_hero row, stand within 1800
-- of each other, and no other hero is within 2000 of either (rs_hero joined on game, pid, t). cmin: clean seconds per game.
-- CROSS JOIN fixes the join order: left to itself SQLite scans rs_hero here. Ends with a comma.
mids AS MATERIALIZED (
    SELECT r.game_id, r.pid, r.team, gm.rarm AS arm, r.hero
    FROM rp_hero r JOIN gm ON gm.game_id = r.game_id
    WHERE gm.rarm IS NOT NULL AND r.pos = 2 AND (:game IS NULL OR r.game_id = :game)
        AND NOT EXISTS (SELECT 1 FROM rp_hero s WHERE s.game_id = r.game_id AND s.swap = 1)
    UNION ALL
    SELECT b.game_id, b.pid, b.team, b.arm, b.hero FROM bots b WHERE b.pos = 2 AND (:game IS NULL OR b.game_id = :game)
),
mp AS MATERIALIZED (
    SELECT a.game_id, a.pid, a.team, a.arm, a.hero, e.pid AS epid, e.team AS eteam, e.arm AS earm, e.hero AS ehero,
        ha.range AS rg, ha.bat, ha.ranged, he.range AS erg, he.ranged AS eranged
    FROM mids a JOIN mids e ON e.game_id = a.game_id AND e.team <> a.team
        LEFT JOIN hero_base ha ON ha.hero = a.hero LEFT JOIN hero_base he ON he.hero = e.hero
),
p10(pid) AS (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)),
cs AS MATERIALIZED (
    SELECT m.game_id, a.t, m.pid AS pa, m.epid AS pb, a.x AS ax, a.y AS ay, b.x AS bx, b.y AS by
    FROM mp m
        CROSS JOIN rs_hero a ON a.game_id = m.game_id AND a.pid = m.pid AND a.t >= 0 AND a.t < 600
        CROSS JOIN rs_hero b ON b.game_id = m.game_id AND b.pid = m.epid AND b.t = a.t
    WHERE m.team < m.eteam
        AND (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) <= 1800 * 1800
        AND NOT EXISTS (
            SELECT 1 FROM p10 o JOIN rs_hero h ON h.game_id = m.game_id AND h.pid = o.pid AND h.t = a.t
            WHERE o.pid <> m.pid AND o.pid <> m.epid
                AND ((h.x - a.x) * (h.x - a.x) + (h.y - a.y) * (h.y - a.y) <= 2000 * 2000
                  OR (h.x - b.x) * (h.x - b.x) + (h.y - b.y) * (h.y - b.y) <= 2000 * 2000))
),
cmin AS (SELECT game_id, count(*) AS secs FROM cs GROUP BY game_id),
