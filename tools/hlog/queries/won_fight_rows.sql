-- The winners after each won fight (fragment won_fight): one row per won fight and hero of the winning team, read at the fight's end
-- (`at` = t + 20, t its first enemy death) and over the 30 s after it.
-- Columns: file, game, label, arm, side (`test` the label's seat, `opp` the other, NULL with no seat), team (the winner), t, built
-- (an enemy building fell in [t, t + 110]), kills (enemy deaths in [t, t + 20]), spread (the farthest of those deaths from the first:
-- the rule counts deaths anywhere on the map, so a large spread is pickoffs in different lanes, not one fight), fall_t (the first
-- such fall), pid, hero, pos, then for the hero:
--   alive      1 when it has a living snapshot in [at - 5, at]: HP above 0 and not in a death's (t, gap] (fragment ep_death). Bots log
--              nothing while dead, so a hero dead at `at` has none
--   x, y       that snapshot's place, the last one; NULL when not alive
--   fight_d    its distance at `at` from where the fight's first enemy death fell (ep_death x, y): the winners who fought it are near
--   tw_id      the nearest enemy tower open to a push at `at`: standing, with the lane's tower one tier lower fallen (tier 1 always
--              open; a base tower once any tier 3 fell); tw_lane, tw_tier its lane and tier; tw_d the hero's distance to it
--   wv_d       the distance from the hero to its own team's wave front in tw_lane (ev_front, the last at or before `at`); NULL for a base tower
--   wv_tw      the distance from that front to the tower
--   mode0      the mode holding the hero at `at` (ev_snap mode)
--   top_mode   the mode with most of its seconds in (at, at + 30], top_s those seconds, push_s its seconds in any push_* mode,
--              snaps its snapshots in the window (fewer than 30 when it died or the log ended)
--   push90_s   its seconds in any push_* mode in (at, at + 90], the rest of the 110 s the line judges
--   tw_reach   its nearest approach to tw_id over (at, at + 90], alive (a tower's reach is 860 centre to centre)
--   tw_hit_s   its seconds with an enemy tower as its attack target (ev_snap tgt) in (at, at + 90], any tower
-- ensure: ev_snap(tgt)
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (default 600 and 1200).
-- A few seconds a game.
-- ensure: ev_snap(pid, x, y, hp, deaths, mode)
-- ensure: ev_bot(pid, team, hero, pos)
-- ensure: ev_front(team, topx, topy, midx, midy, botx, boty)
WITH RECURSIVE gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: ep_death
-- include: won_fight
-- include: map_towers
wr_place AS MATERIALIZED (
    SELECT w.game_id, w.team, w.t, min(d.x) AS fx0, min(d.y) AS fy0
    FROM bt_won w JOIN ep_death d ON d.game_id = w.game_id AND d.t = w.t
    JOIN bt_hb h ON h.game_id = d.game_id AND h.pid = d.pid AND h.team = 5 - w.team
    GROUP BY w.game_id, w.team, w.t
),
wr_kills AS MATERIALIZED (
    SELECT p.game_id, p.team, p.t, sum(d.n) AS kills,
        max(round(sqrt((d.x - p.fx0) * (d.x - p.fx0) + (d.y - p.fy0) * (d.y - p.fy0)))) AS spread
    FROM wr_place p JOIN ep_death d ON d.game_id = p.game_id AND d.t BETWEEN p.t AND p.t + 20
    JOIN bt_hb h ON h.game_id = d.game_id AND h.pid = d.pid AND h.team = 5 - p.team
    GROUP BY p.game_id, p.team, p.t
),
wr_hero AS MATERIALIZED (
    SELECT w.game_id, w.team, w.t, w.built, w.t + 20 AS at, h.pid,
        (SELECT max(b.hero) FROM ev_bot b WHERE b.game_id = w.game_id AND b.pid = h.pid) AS hero,
        (SELECT max(b.pos) FROM ev_bot b WHERE b.game_id = w.game_id AND b.pid = h.pid) AS pos
    FROM bt_won w JOIN bt_hb h ON h.game_id = w.game_id AND h.team = w.team
),
-- A living snapshot: HP above 0 and not in a death's (t, gap], where a killed hero logs a few where it fell or at its fountain.
wr_live AS MATERIALIZED (
    SELECT r.game_id, r.pid, r.t, s.x, s.y, s.mode,
        row_number() OVER (PARTITION BY r.game_id, r.pid, r.t ORDER BY s.t DESC) AS k
    FROM wr_hero r JOIN ev_snap s ON s.game_id = r.game_id AND s.pid = r.pid AND s.t BETWEEN r.at - 5 AND r.at
    WHERE s.hp > 0
        AND NOT EXISTS (SELECT 1 FROM ep_death d WHERE d.game_id = s.game_id AND d.pid = s.pid AND s.t > d.t AND s.t <= d.gap)
),
wr_at AS MATERIALIZED (
    SELECT r.*, l.x IS NOT NULL AS alive, l.x, l.y, l.mode AS mode0
    FROM wr_hero r LEFT JOIN wr_live l ON l.game_id = r.game_id AND l.pid = r.pid AND l.t = r.t AND l.k = 1
),
wr_open AS MATERIALIZED (
    SELECT w.game_id, w.team, w.t, m.id, m.lane, m.tier, m.x, m.y
    FROM bt_won w JOIN mtw m ON m.team = 5 - w.team
    WHERE NOT EXISTS (SELECT 1 FROM ev_building_fall f WHERE f.game_id = w.game_id AND f.team = m.team AND f.kind = 'tower' AND f.id = m.id AND f.t <= w.t + 20)
        AND (m.tier = 1
            OR EXISTS (SELECT 1 FROM ev_building_fall f WHERE f.game_id = w.game_id AND f.team = m.team AND f.kind = 'tower' AND f.t <= w.t + 20
                AND ((m.tier = 4 AND f.tier = 3) OR (m.tier < 4 AND f.tier = m.tier - 1 AND f.id = m.id - 1))))
),
wr_near AS MATERIALIZED (
    SELECT a.game_id, a.pid, a.t, o.id,
        row_number() OVER (PARTITION BY a.game_id, a.pid, a.t ORDER BY (o.x - a.x) * (o.x - a.x) + (o.y - a.y) * (o.y - a.y)) AS k
    FROM wr_at a JOIN wr_open o ON o.game_id = a.game_id AND o.team = a.team AND o.t = a.t
    WHERE a.x IS NOT NULL
),
wr_tw AS MATERIALIZED (
    SELECT a.*, n.id AS tw_id
    FROM wr_at a LEFT JOIN wr_near n ON n.game_id = a.game_id AND n.pid = a.pid AND n.t = a.t AND n.k = 1
),
wr_front AS MATERIALIZED (
    SELECT w.game_id, w.team, w.t,
        (SELECT f.seq FROM ev_front f WHERE f.game_id = w.game_id AND f.team = w.team AND f.t BETWEEN w.t + 15 AND w.t + 20 ORDER BY f.t DESC LIMIT 1) AS seq
    FROM bt_won w
),
wr_win AS MATERIALIZED (
    SELECT r.game_id, r.pid, r.t, s.mode, count(*) AS n
    FROM wr_hero r JOIN ev_snap s ON s.game_id = r.game_id AND s.pid = r.pid AND s.t > r.at AND s.t <= r.at + 30
    GROUP BY r.game_id, r.pid, r.t, s.mode
),
wr_full AS (
    SELECT a.*, m.lane AS tw_lane, m.tier AS tw_tier, m.x AS mx, m.y AS my, p.fx0, p.fy0, wk.kills, wk.spread,
        CASE m.lane WHEN 'top' THEN fr.topx WHEN 'mid' THEN fr.midx WHEN 'bot' THEN fr.botx END AS fx,
        CASE m.lane WHEN 'top' THEN fr.topy WHEN 'mid' THEN fr.midy WHEN 'bot' THEN fr.boty END AS fy
    FROM wr_tw a
    LEFT JOIN mtw m ON m.team = 5 - a.team AND m.id = a.tw_id
    LEFT JOIN wr_front wf ON wf.game_id = a.game_id AND wf.team = a.team AND wf.t = a.t
    LEFT JOIN ev_front fr ON fr.game_id = wf.game_id AND fr.seq = wf.seq
    LEFT JOIN wr_place p ON p.game_id = a.game_id AND p.team = a.team AND p.t = a.t
    LEFT JOIN wr_kills wk ON wk.game_id = a.game_id AND wk.team = a.team AND wk.t = a.t
)
SELECT gm.file, gm.game, gm.label, rl.arm,
    CASE WHEN rl.seat_team IS NULL THEN NULL WHEN rl.seat_team = a.team THEN 'test' ELSE 'opp' END AS side,
    a.team, a.t, a.built, a.kills, a.spread,
    (SELECT min(f.t) FROM ev_building_fall f WHERE f.game_id = a.game_id AND f.team = 5 - a.team AND f.t BETWEEN a.t AND a.t + 110) AS fall_t,
    a.pid, a.hero, a.pos, a.alive, a.x, a.y,
    CASE WHEN a.x IS NOT NULL THEN round(sqrt((a.fx0 - a.x) * (a.fx0 - a.x) + (a.fy0 - a.y) * (a.fy0 - a.y))) END AS fight_d,
    a.tw_id, a.tw_lane, a.tw_tier,
    CASE WHEN a.x IS NOT NULL AND a.mx IS NOT NULL THEN round(sqrt((a.mx - a.x) * (a.mx - a.x) + (a.my - a.y) * (a.my - a.y))) END AS tw_d,
    CASE WHEN a.x IS NOT NULL THEN round(sqrt((a.fx - a.x) * (a.fx - a.x) + (a.fy - a.y) * (a.fy - a.y))) END AS wv_d,
    round(sqrt((a.fx - a.mx) * (a.fx - a.mx) + (a.fy - a.my) * (a.fy - a.my))) AS wv_tw,
    a.mode0,
    (SELECT k.mode FROM wr_win k WHERE k.game_id = a.game_id AND k.pid = a.pid AND k.t = a.t ORDER BY k.n DESC, k.mode LIMIT 1) AS top_mode,
    (SELECT max(k.n) FROM wr_win k WHERE k.game_id = a.game_id AND k.pid = a.pid AND k.t = a.t) AS top_s,
    (SELECT coalesce(sum(k.n), 0) FROM wr_win k WHERE k.game_id = a.game_id AND k.pid = a.pid AND k.t = a.t AND k.mode LIKE 'push%') AS push_s,
    (SELECT coalesce(sum(k.n), 0) FROM wr_win k WHERE k.game_id = a.game_id AND k.pid = a.pid AND k.t = a.t) AS snaps,
    (SELECT count(*) FROM ev_snap s WHERE s.game_id = a.game_id AND s.pid = a.pid AND s.t > a.at AND s.t <= a.at + 90 AND s.mode LIKE 'push%') AS push90_s,
    (SELECT round(min(sqrt((s.x - a.mx) * (s.x - a.mx) + (s.y - a.my) * (s.y - a.my)))) FROM ev_snap s
        WHERE s.game_id = a.game_id AND s.pid = a.pid AND s.t > a.at AND s.t <= a.at + 90 AND s.hp > 0) AS tw_reach,
    (SELECT count(*) FROM ev_snap s WHERE s.game_id = a.game_id AND s.pid = a.pid AND s.t > a.at AND s.t <= a.at + 90
        AND s.tgt LIKE CASE a.team WHEN 2 THEN 'npc_dota_badguys_tower%' ELSE 'npc_dota_goodguys_tower%' END) AS tw_hit_s
FROM wr_full a
JOIN gm ON gm.game_id = a.game_id
LEFT JOIN run_label rl ON rl.game_id = a.game_id
ORDER BY gm.file, a.team, a.t, a.pid
