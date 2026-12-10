-- The leash shadow on a melee hero between creeps (leash_shadow.ts, design 2026-12-11-leash-read.md s7 Q3): `ev=leash use=stand`, once a
-- second for a melee hero in Valve's laning with no task of ours, both teams. Per arm: the lines, those with a creep due within 6 s, of
-- those the ones no enemy reach covers at the leash spot (`cov` 0), and of those the ones the hero stands over 300 from it: the seconds
-- the funnel's step 4 counts. The funnel's steps 1 to 3 (dead, low HP, in retreat, casting) read the snapshots and run on this view's
-- rows by hero and second; this view counts what the lines themselves carry.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), until (default 600; the line's t).
-- ensure: ev_leash(use, pid, hx, hy, bx, by, cov, due)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
l AS (
    SELECT gm.arm, gm.game_id, e.*, sqrt((e.hx - e.bx) * (e.hx - e.bx) + (e.hy - e."by") * (e.hy - e."by")) AS away
    FROM ev_leash e JOIN gm USING (game_id)
    WHERE e.use = 'stand' AND e.t < coalesce(:until, 600)
),
g AS (SELECT arm, count(DISTINCT game_id) AS games FROM gm GROUP BY arm)
SELECT l.arm, g.games,
    count(*) AS secs,
    sum(l.due <= 6) AS due6,
    sum(l.due <= 6 AND l.cov = 0) AS uncovered,
    sum(l.due <= 6 AND l.cov = 0 AND l.away > 300) AS unused,
    round(sum(l.due <= 6 AND l.cov = 0 AND l.away > 300) * 60.0 / max(1, count(*)), 1) AS unused_per_min
FROM l JOIN g USING (arm)
GROUP BY l.arm
ORDER BY l.arm;
