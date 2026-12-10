-- The enemy tower HP a team took (ev=tower_hp, logged by each tower's owner): one row per game and attacking team, over [from, until).
-- Columns: file, game, label, arm, side (`test` the label's seat, `opp` the other, NULL with no seat: view run_label), team (the
-- attacker), then for the other team's towers:
--   hp_lost   HP lost: the sum of each line's drop from the same tower's line before it (a tower's first line is its baseline and
--             drops nothing; a rise is not counted)
--   hp_near   of that, the drops where a living bot hero of `team` stood within 1,200 of the tower in the second before the line
--             (ev_snap, hp above 0): the hero pushes, apart from lane creeps alone. A human's hero logs no snapshot and is not counted
-- A team with no bots logs none of its towers, so the other team reads 0 there, not missing.
--   fallen    towers fallen (ev=building_fall)
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (default 600 and 1200).
-- ensure: ev_tower_hp(team, id, hp, mx)
-- ensure: ev_snap(pid, x, y, hp)
-- ensure: ev_bot(pid, team)
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: map_towers
td_hb AS MATERIALIZED (SELECT game_id, pid, max(team) AS team FROM ev_bot WHERE game_id IN (SELECT game_id FROM gm) GROUP BY 1, 2),
td_line AS MATERIALIZED (
    SELECT h.game_id, h.team, h.id, h.t, h.hp,
        lag(h.hp) OVER (PARTITION BY h.game_id, h.team, h.id ORDER BY h.t, h.seq) AS prev
    FROM ev_tower_hp h WHERE h.game_id IN (SELECT game_id FROM gm)
),
td_drop AS MATERIALIZED (
    SELECT l.game_id, 5 - l.team AS team, l.t, l.prev - l.hp AS lost,
        EXISTS (SELECT 1 FROM ev_snap s JOIN td_hb b ON b.game_id = s.game_id AND b.pid = s.pid AND b.team = 5 - l.team
            WHERE s.game_id = l.game_id AND s.t BETWEEN l.t - 1 AND l.t AND s.hp > 0
            AND (s.x - m.x) * (s.x - m.x) + (s.y - m.y) * (s.y - m.y) <= 1200 * 1200) AS near
    FROM td_line l JOIN mtw m ON m.team = l.team AND m.id = l.id
    WHERE l.prev IS NOT NULL AND l.prev > l.hp AND l.t >= coalesce(:from, 600) AND l.t < coalesce(:until, 1200)
)
SELECT gm.file, gm.game, gm.label, r.arm,
    CASE WHEN r.seat_team IS NULL THEN NULL WHEN r.seat_team = m.team THEN 'test' ELSE 'opp' END AS side,
    m.team,
    (SELECT coalesce(sum(d.lost), 0) FROM td_drop d WHERE d.game_id = gm.game_id AND d.team = m.team) AS hp_lost,
    (SELECT coalesce(sum(d.lost), 0) FROM td_drop d WHERE d.game_id = gm.game_id AND d.team = m.team AND d.near) AS hp_near,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = 5 - m.team AND f.kind = 'tower'
        AND f.t >= coalesce(:from, 600) AND f.t < coalesce(:until, 1200)) AS fallen
FROM gm CROSS JOIN (SELECT 2 AS team UNION ALL SELECT 3) m
LEFT JOIN run_label r ON r.game_id = gm.game_id
ORDER BY gm.file, gm.game, m.team
