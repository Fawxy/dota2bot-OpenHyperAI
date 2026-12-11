-- Ours.EscapeTp (oha_sanity.ts HoldsChannel): each teleport OHA's Lua wanted while hit by a hero, held (`on` 1) or let
-- through on the off arm (`on` 0, the shadow), and what followed: a death within 10 and 30 s (the deaths counter: snap
-- has no row while dead), a teleport that went through within 30 s and how long after, and teleports cancelled within
-- 10 s (ev_tp dist under 1000). `why` is the motive; `ne` the enemy heroes in reach; `thr` the interrupt read (round 2).
-- Params: like (LIKE pattern on games.file).
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id FROM games WHERE file LIKE coalesce(:like, '%')),
h AS (
    SELECT s.game_id, s.pid, s.t, s."on", s.hp, s.why, s.ne,
        (SELECT d.deaths FROM ev_snap d WHERE d.game_id = s.game_id AND d.pid = s.pid AND d.t <= s.t ORDER BY d.t DESC LIMIT 1) AS d0,
        (SELECT d.deaths FROM ev_snap d WHERE d.game_id = s.game_id AND d.pid = s.pid AND d.t <= s.t + 10 ORDER BY d.t DESC LIMIT 1) AS d10,
        (SELECT d.deaths FROM ev_snap d WHERE d.game_id = s.game_id AND d.pid = s.pid AND d.t <= s.t + 30 ORDER BY d.t DESC LIMIT 1) AS d30,
        (SELECT min(p.t - p.dur) - s.t FROM ev_tp p WHERE p.game_id = s.game_id AND p.pid = s.pid
            AND p.t - p.dur >= s.t - 0.5 AND p.t - p.dur <= s.t + 30 AND p.dist >= 1000) AS tp_after,
        (SELECT count(*) FROM ev_tp p WHERE p.game_id = s.game_id AND p.pid = s.pid
            AND p.t - p.dur >= s.t - 0.5 AND p.t - p.dur <= s.t + 10 AND p.dist < 1000) AS canc
    FROM ev_sanity s JOIN gm ON gm.game_id = s.game_id
    WHERE s.kind = 'tp_hit'
)
SELECT "on", count(*) AS n, round(avg(hp)) AS hp, sum(d10 > d0) AS died10, sum(d30 > d0) AS died30,
    sum(tp_after IS NOT NULL) AS tp30, round(avg(tp_after), 1) AS wait_s, sum(canc) AS cancelled10
FROM h
GROUP BY "on"
ORDER BY "on"
