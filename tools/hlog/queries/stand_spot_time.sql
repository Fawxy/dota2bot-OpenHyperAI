-- Whether the standing spot is covered, over every lane second (units, spot and params are @stand_hazard's): one row per batch,
-- lineup, lane (the hero's home lane), team and hero, and a last row per batch pooling all heroes (`hero` = 'all', the other
-- columns NULL).
-- Columns: batch, lineup, lane, team, hero, n (hero-seconds sampled), clear (share with e_spot 0, 3 decimals), near (share with the
-- hero within 300 of the spot), clear_near (share both).
-- Params: like (a path fragment or run label; it also fills hero_sec, so pass it with batch) or batch (the exact run name), one is
-- required; from, until (60 and 600); step (2); pos (1,3); rg_max (350); side (opp); spot (150); reach_buf (98); front_r (900); and
-- win, dwin (the fragment reads them; unused here).
WITH gm AS MATERIALIZED (
    SELECT +g.game_id AS game_id, g.label, r.batch, r.lineup, r.arm, r.seat_team
    FROM games g JOIN run_label r ON r.game_id = g.game_id
    WHERE g.bots > 0 AND (g.file LIKE coalesce(:like, '') OR r.batch = :batch)
        AND g.game = (SELECT max(g2.game) FROM games g2 WHERE g2.file = g.file)
),
-- include: stand_hazard_rows
st_h AS (
    SELECT r.*, h.lane,
        r.e_spot = 0 AS c, r.spot_d <= 300 AS nr
    FROM sh_rows r JOIN (
        SELECT game_id, pid, home AS lane FROM sit_home
    ) h ON h.game_id = r.game_id AND h.pid = r.pid
)
SELECT * FROM (
SELECT batch, lineup, lane, team, hero, count(*) AS n, round(avg(c), 3) AS clear, round(avg(nr), 3) AS near, round(avg(c AND nr), 3) AS clear_near
FROM st_h GROUP BY batch, lineup, lane, team, hero
UNION ALL
SELECT batch, NULL, NULL, NULL, 'all', count(*), round(avg(c), 3), round(avg(nr), 3), round(avg(c AND nr), 3)
FROM st_h GROUP BY batch
)
ORDER BY batch, hero = 'all', lineup, lane, team, hero
