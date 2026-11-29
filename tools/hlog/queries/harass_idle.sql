-- Idle time in lane by arm (slice oha-harass, the small-row audit; reported beside the line, never judged: the harass moves it by firing).
-- Per game the team with the harass row on (any `ev=harass_window src=own` of its heroes) is `on`, the other `off`; per arm and position,
-- the hero's snapshots :from to :until (default 60-600) in laning, farm or no mode (`snaps`), and the share of those with no action
-- under way (`idle`: action type none or idle, ev=snap act 0 or 1) and with an attack on a hero (`on_hero`: ev=snap hit set).
-- Params: like (LIKE pattern on games.file), from, until.
-- ensure: ev_snap(pid, mode, act, hit)
-- ensure: ev_bot(pid, pos, team)
-- ensure: ev_harass_window(pid, src)
WITH
gm AS MATERIALIZED (SELECT game_id FROM games WHERE file LIKE coalesce(:like, '%')),
hero AS MATERIALIZED (SELECT b.game_id, b.pid, max(b.pos) AS pos, max(b.team) AS team FROM ev_bot b JOIN gm USING (game_id) GROUP BY 1, 2),
onteam AS MATERIALIZED (
    SELECT DISTINCT h.game_id, h.team FROM ev_harass_window w JOIN hero h ON h.game_id = w.game_id AND h.pid = w.pid WHERE w.src = 'own'
),
s AS (
    SELECT h.pos, CASE WHEN o.team IS NULL THEN 'off' ELSE 'on' END AS arm, s.act, s.hit
    FROM ev_snap s JOIN gm USING (game_id) JOIN hero h ON h.game_id = s.game_id AND h.pid = s.pid
    LEFT JOIN onteam o ON o.game_id = s.game_id AND o.team = h.team
    WHERE s.t >= coalesce(:from, 60) AND s.t <= coalesce(:until, 600) AND (s.mode IN ('laning', 'farm') OR s.mode IS NULL OR s.mode = 'none')
)
SELECT arm, pos, count(*) AS snaps, round(avg(act IN (0, 1)), 3) AS idle, round(avg(coalesce(hit, 0) > 0), 3) AS on_hero
FROM s GROUP BY arm, pos ORDER BY arm, pos;
