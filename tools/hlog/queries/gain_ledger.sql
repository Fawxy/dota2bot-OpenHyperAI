-- The gold and XP ledger to 10:00 (docs/proposals/2026-11-30-pro-replays.md s5): one row per arm, lane, position, minute (1 to 10,
-- cumulative to the end of that minute) and source, as the mean per hero-game (n of them in the cell). Columns: arm, lane, pos, minute,
-- source, n, gold, xp, cnt; with `per`=hero also game (the run label) and pid, n 1.
-- Arms: pro and pub (replay games, label pro_* / pub_*, swap games left out; lane and pos from rp_hero), ours and oha (a log's bot game:
-- ours is the seat the label names (run_label.seat_team), a game with no seat is left out; pos from ev_bot, lane the modal lane over
-- 1:00-5:00 of hero_pos sampled every 5 s as @dynamic_heroes home).
-- Gold sources (hero_gain reasons): creep 13, neutral 14, kill 12 (hero kill or assist), building 11, bounty 17 (bounty rune), death 1
-- (negative), other (every other code, runes and the unexplained ones), passive (the clock, one rate below), total (all but death, with
-- passive; sales, reason 6, are in no row). XP: xp_creep 2 (lane and neutral creeps: the code does not tell them apart), xp_hero 1,
-- xp_other, xp_total. Denies: deny, cnt = per-hero count from rp_unit (by_kind deny, by_pid); no gold. Last hits are no row: a kill by a
-- hero's unit is credited to the unit in rp_unit, so creep gold is the creep income.
-- Params: like (path fragment or label), arm (comma list of pro, pub, ours, oha, pro_win, pro_lose), per (hero for one row per hero),
-- wl (1: a pro game's heroes are split to pro_win and pro_lose: the winner of a game's lane is the side whose lane heroes earned more summed
-- gold by 10:00 (total, passive in), a tie is left out), passive (gold/s, default 1.46: the rate replay_check.js uses).
-- ensure: ev_bot(pid, team, pos)
WITH k AS (SELECT coalesce(:passive, 1.46) AS passive),
gm AS MATERIALIZED (
    SELECT +g.game_id AS game_id, g.label, r.seat_team,
        CASE WHEN g.label LIKE 'pro\_%' ESCAPE '\' THEN 'pro' WHEN g.label LIKE 'pub\_%' ESCAPE '\' THEN 'pub' END AS rarm
    FROM games g JOIN run_label r ON r.game_id = g.game_id
    WHERE g.file LIKE coalesce(:like, '%') AND EXISTS (SELECT 1 FROM rp_game p WHERE p.game_id = g.game_id)
),
bots AS MATERIALIZED (
    SELECT gm.game_id, b.pid, b.team, b.pos, CASE WHEN b.team = gm.seat_team THEN 'ours' ELSE 'oha' END AS arm
    FROM gm JOIN (
        SELECT game_id, pid, team, pos, row_number() OVER (PARTITION BY game_id, pid ORDER BY seq DESC) AS rn
        FROM ev_bot WHERE pos IS NOT NULL AND team IS NOT NULL AND game_id IN (SELECT game_id FROM gm WHERE rarm IS NULL AND seat_team IS NOT NULL)
    ) b ON b.game_id = gm.game_id AND b.rn = 1
),
pts AS (
    SELECT 'sec' AS kind, b.game_id * 16 + b.pid AS k, CAST(round(p.t) AS INT) AS seq, p.t, p.x, p.y
    FROM bots b CROSS JOIN hero_pos p ON p.game_id = b.game_id AND p.pid = b.pid AND p.t >= 60 AND p.t < 300
    WHERE CAST(round(p.t * 5) AS INT) % 25 = 0
),
-- include: lane_label
home AS (
    SELECT k, lane, row_number() OVER (PARTITION BY k ORDER BY count(*) DESC, min(seq)) AS rk
    FROM lab WHERE lane NOT IN ('base', 'other') GROUP BY k, lane
),
hg0 AS MATERIALIZED (
    SELECT r.game_id, r.pid, r.team, gm.rarm AS arm, r.lane, r.pos
    FROM rp_hero r JOIN gm ON gm.game_id = r.game_id
    WHERE gm.rarm IS NOT NULL AND r.pos IS NOT NULL AND NOT EXISTS (SELECT 1 FROM rp_hero s WHERE s.game_id = r.game_id AND s.swap = 1)
    UNION ALL
    SELECT b.game_id, b.pid, b.team, b.arm, h.lane, b.pos
    FROM bots b LEFT JOIN home h ON h.k = b.game_id * 16 + b.pid AND h.rk = 1
),
ev AS MATERIALIZED (
    SELECT h.game_id, h.pid, min(10, CAST(g.t / 60 AS INT) + 1) AS m,
        CASE g.kind
            WHEN 'gold' THEN CASE g.reason WHEN 13 THEN 'creep' WHEN 14 THEN 'neutral' WHEN 12 THEN 'kill' WHEN 11 THEN 'building'
                WHEN 17 THEN 'bounty' WHEN 1 THEN 'death' ELSE 'other' END
            ELSE CASE g.reason WHEN 2 THEN 'xp_creep' WHEN 1 THEN 'xp_hero' ELSE 'xp_other' END
        END AS src,
        sum(g.v) AS v
    FROM hg0 h JOIN hero_gain g ON g.game_id = h.game_id AND g.pid = h.pid
    WHERE g.t <= 600 AND NOT (g.kind = 'gold' AND g.reason = 6)
    GROUP BY 1, 2, 3, 4
    UNION ALL
    SELECT h.game_id, h.pid, c.m, 'passive', 60 * k.passive FROM hg0 h, k, (SELECT 1 AS m UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5
        UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9 UNION ALL SELECT 10) c
),
tot AS MATERIALIZED (
    SELECT game_id, pid, m, CASE WHEN src LIKE 'xp\_%' ESCAPE '\' THEN 'xp_total' ELSE 'total' END AS src, sum(v) AS v
    FROM ev WHERE src <> 'death' GROUP BY 1, 2, 3, 4
),
dn AS (
    SELECT u.game_id, u.by_pid AS pid, min(10, CAST(u.t1 / 60 AS INT) + 1) AS m, 'deny' AS src, count(*) AS v
    FROM gm CROSS JOIN rp_unit u ON u.game_id = gm.game_id
    WHERE u.by_kind = 'deny' AND u.end = 'death' AND u.by_pid IS NOT NULL AND u.t1 <= 600
    GROUP BY 1, 2, 3
),
hs AS MATERIALIZED (SELECT * FROM ev UNION ALL SELECT * FROM tot UNION ALL SELECT * FROM dn),
lt AS (
    SELECT h.game_id, h.lane, h.team, sum(t.v) AS gold
    FROM hg0 h JOIN tot t ON t.game_id = h.game_id AND t.pid = h.pid AND t.src = 'total'
    WHERE h.arm = 'pro' AND :wl IS NOT NULL GROUP BY 1, 2, 3
),
hg AS MATERIALIZED (
    SELECT h.game_id, h.pid, h.lane, h.pos,
        CASE WHEN :wl IS NOT NULL AND h.arm = 'pro' THEN CASE WHEN a.gold > o.gold THEN 'pro_win' WHEN a.gold < o.gold THEN 'pro_lose' END ELSE h.arm END AS arm
    FROM hg0 h LEFT JOIN lt a ON a.game_id = h.game_id AND a.lane = h.lane AND a.team = h.team
        LEFT JOIN lt o ON o.game_id = h.game_id AND o.lane = h.lane AND o.team <> h.team
    WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || h.arm || ',') > 0 OR :wl IS NOT NULL)
),
cell AS (
    SELECT arm, lane, pos, CASE WHEN :per = 'hero' THEN game_id END AS gk, CASE WHEN :per = 'hero' THEN pid END AS pk, count(*) AS n
    FROM hg WHERE arm IS NOT NULL AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) GROUP BY 1, 2, 3, 4, 5
),
srcs(src) AS (VALUES ('creep'), ('neutral'), ('kill'), ('building'), ('bounty'), ('other'), ('death'), ('passive'), ('total'),
    ('xp_creep'), ('xp_hero'), ('xp_other'), ('xp_total'), ('deny')),
mins(m) AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10)),
agg AS (
    SELECT g.arm, g.lane, g.pos, CASE WHEN :per = 'hero' THEN g.game_id END AS gk, CASE WHEN :per = 'hero' THEN g.pid END AS pk, s.m, s.src, sum(s.v) AS v
    FROM hg g JOIN hs s ON s.game_id = g.game_id AND s.pid = g.pid WHERE g.arm IS NOT NULL GROUP BY 1, 2, 3, 4, 5, 6, 7
),
grid AS (
    SELECT c.arm, c.lane, c.pos, c.gk, c.pk, c.n, s.src, m.m AS minute, coalesce(a.v, 0) AS v
    FROM cell c CROSS JOIN srcs s CROSS JOIN mins m
    LEFT JOIN agg a ON a.arm = c.arm AND a.lane IS c.lane AND a.pos = c.pos AND a.gk IS c.gk AND a.pk IS c.pk AND a.src = s.src AND a.m = m.m
)
SELECT arm, lane, pos, (SELECT label FROM games WHERE game_id = gk) AS game, pk AS pid, minute, src AS source, n,
    CASE WHEN src NOT LIKE 'xp\_%' ESCAPE '\' AND src <> 'deny' THEN round(1.0 * cum / n, 1) END AS gold,
    CASE WHEN src LIKE 'xp\_%' ESCAPE '\' THEN round(1.0 * cum / n, 1) END AS xp,
    CASE WHEN src = 'deny' THEN round(1.0 * cum / n, 2) END AS cnt
FROM (SELECT *, sum(v) OVER (PARTITION BY arm, lane, pos, gk, pk, src ORDER BY minute) AS cum FROM grid)
ORDER BY arm, lane, pos, game, pid, minute, source
