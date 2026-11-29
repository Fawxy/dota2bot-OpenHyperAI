-- The harass row's attempts (slice oha-harass, harass_row.ts): `ev=job job=harass` end lines, per arm (the run label's arm part, else the
-- file) and position, per game: attempts, primed (an order went), each end (ok; missed noreach, gone, fled; cancelled with its message:
-- filled, left, gone, danger, acting, replaced; preempted with its cut), attacks begun after the prime, the enemy's HP lost over the hit
-- phase, primed attempts where their creeps named the hero (`drew`, the draw the row must not take) and HP the hero lost per attempt.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), until (default 600).
-- ensure: ev_job(pid, job, phase, why, msg, cut, ot, xat, xdh, xag, hp0, hp1)
-- ensure: ev_bot(pid, pos)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
pos AS (SELECT b.game_id, b.pid, max(b.pos) AS pos FROM ev_bot b JOIN gm USING (game_id) GROUP BY b.game_id, b.pid),
j AS (
    SELECT gm.arm, p.pos, e.*, e.why || CASE WHEN e.msg IS NOT NULL THEN ':' || e.msg WHEN e.cut IS NOT NULL THEN ':' || e.cut ELSE '' END AS fate
    FROM ev_job e JOIN gm USING (game_id) LEFT JOIN pos p ON p.game_id = e.game_id AND p.pid = e.pid
    WHERE e.job = 'harass' AND e.phase = 'end' AND e.t < coalesce(:until, 600)
),
g AS (SELECT arm, count(DISTINCT game_id) AS games FROM gm GROUP BY arm),
f AS (SELECT arm, pos, group_concat(fate || '=' || n, ' ') AS fates FROM (SELECT arm, pos, fate, count(*) AS n FROM j GROUP BY arm, pos, fate ORDER BY n DESC) GROUP BY arm, pos)
SELECT j.arm, j.pos, g.games,
    round(count(*) * 1.0 / g.games, 1) AS tries,
    round(sum(j.ot >= 0) * 1.0 / g.games, 1) AS primed,
    round(sum(j.why = 'ok') * 1.0 / g.games, 1) AS ok,
    round(sum(coalesce(j.xat, 0)) * 1.0 / g.games, 1) AS attacks,
    round(sum(coalesce(j.xdh, 0)) * 1.0 / g.games, 0) AS enemy_hp,
    round(sum(j.xag > 0) * 1.0 / g.games, 1) AS drew,
    round(avg(j.hp0 - j.hp1), 0) AS hp_lost,
    f.fates
FROM j JOIN g USING (arm) LEFT JOIN f ON f.arm = j.arm AND f.pos IS j.pos
GROUP BY j.arm, j.pos
ORDER BY j.arm, j.pos;
