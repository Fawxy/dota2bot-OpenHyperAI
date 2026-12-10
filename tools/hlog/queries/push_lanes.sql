-- Where a team pushed: one row per game and bot hero, its living snapshots (one a second) in [from, until) by push mode.
-- Columns: file, game, label, arm, side (`test` the label's seat, `opp` the other, NULL with no seat: view run_label), team, pid,
-- hero, pos, then:
--   live_s     its living snapshots (HP above 0) in the window
--   push_s     of those, the ones in any push mode (ev_snap mode push_top, push_mid, push_bot); top_s, mid_s, bot_s by lane
--   stack_s    of its push seconds, those with three or more teammates in the same push mode in the same whole second (four or
--              more of the team on one lane's push)
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (default 600 and 1200).
-- ensure: ev_snap(pid, hp, mode)
-- ensure: ev_bot(pid, team, hero, pos)
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
pl_hb AS MATERIALIZED (
    SELECT game_id, pid, max(team) AS team, max(hero) AS hero, max(pos) AS pos FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY 1, 2
),
pl_snap AS MATERIALIZED (
    SELECT s.game_id, s.pid, b.team, CAST(s.t AS INTEGER) AS sec, s.mode
    FROM ev_snap s JOIN pl_hb b ON b.game_id = s.game_id AND b.pid = s.pid
    WHERE s.hp > 0 AND s.t >= coalesce(:from, 600) AND s.t < coalesce(:until, 1200)
),
pl_lane AS MATERIALIZED (
    SELECT game_id, team, sec, mode, count(DISTINCT pid) AS n FROM pl_snap WHERE mode LIKE 'push\_%' ESCAPE '\' GROUP BY 1, 2, 3, 4
)
SELECT gm.file, gm.game, gm.label, r.arm,
    CASE WHEN r.seat_team IS NULL THEN NULL WHEN r.seat_team = b.team THEN 'test' ELSE 'opp' END AS side,
    b.team, b.pid, b.hero, b.pos,
    count(s.sec) AS live_s,
    coalesce(sum(s.mode LIKE 'push\_%' ESCAPE '\'), 0) AS push_s,
    coalesce(sum(s.mode = 'push_top'), 0) AS top_s,
    coalesce(sum(s.mode = 'push_mid'), 0) AS mid_s,
    coalesce(sum(s.mode = 'push_bot'), 0) AS bot_s,
    coalesce(sum(s.mode LIKE 'push\_%' ESCAPE '\' AND l.n >= 4), 0) AS stack_s
FROM gm JOIN pl_hb b ON b.game_id = gm.game_id
LEFT JOIN pl_snap s ON s.game_id = b.game_id AND s.pid = b.pid
LEFT JOIN pl_lane l ON l.game_id = s.game_id AND l.team = s.team AND l.sec = s.sec AND l.mode = s.mode
LEFT JOIN run_label r ON r.game_id = gm.game_id
GROUP BY gm.game_id, b.pid
ORDER BY gm.file, gm.game, b.team, b.pos
