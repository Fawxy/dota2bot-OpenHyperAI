-- Case 2 of the escape teleport held (oha_sanity.ts HoldsCase2): each run of holds, by kind (tp_ally: a human ally hero
-- fighting nearby, `ap` its pid; tp_exempt: Huskar, or Slark from level 6, `why` the hero), the hero's HP %, and whether it
-- died within 10 and 30 s (the deaths counter: snap has no row while dead).
-- Params: like (LIKE pattern on games.file).
-- ensure: ev_sanity(pid, kind, why, hp, ap)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id FROM games WHERE file LIKE coalesce(:like, '%')),
h AS (
    SELECT s.game_id, s.pid, s.t, s.kind, s.why, s.hp, s.ap,
        (SELECT d.deaths FROM ev_snap d WHERE d.game_id = s.game_id AND d.pid = s.pid AND d.t <= s.t ORDER BY d.t DESC LIMIT 1) AS d0,
        (SELECT d.deaths FROM ev_snap d WHERE d.game_id = s.game_id AND d.pid = s.pid AND d.t <= s.t + 10 ORDER BY d.t DESC LIMIT 1) AS d10,
        (SELECT d.deaths FROM ev_snap d WHERE d.game_id = s.game_id AND d.pid = s.pid AND d.t <= s.t + 30 ORDER BY d.t DESC LIMIT 1) AS d30
    FROM ev_sanity s JOIN gm ON gm.game_id = s.game_id
    WHERE s.kind IN ('tp_ally', 'tp_exempt')
)
SELECT game_id AS game, round(t) AS t, pid, kind, why, hp, ap,
    (d10 > d0) AS died10, (d30 > d0) AS died30
FROM h
ORDER BY game_id, t
