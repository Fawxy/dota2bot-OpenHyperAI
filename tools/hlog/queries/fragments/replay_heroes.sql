-- Fragment (`-- include: replay_heroes`): the games and the heroes of the replay store, as @gain_ledger reads them. gm: each replay game (+game_id,
-- label, seat_team, rarm: pro or pub for a replay game with no log, else NULL), the games `like` names. bots: each hero of a log's bot game
-- (game_id, pid, team, pos, hero, arm: ours is the seat the label names, oha the other team; a game with no seat is left out). Ends with a comma.
gm AS MATERIALIZED (
    SELECT +g.game_id AS game_id, g.label, r.seat_team,
        CASE WHEN g.label LIKE 'pro\_%' ESCAPE '\' THEN 'pro' WHEN g.label LIKE 'pub\_%' ESCAPE '\' THEN 'pub' END AS rarm
    FROM games g JOIN run_label r ON r.game_id = g.game_id
    WHERE g.file LIKE coalesce(:like, '%') AND EXISTS (SELECT 1 FROM rp_game p WHERE p.game_id = g.game_id)
),
bots AS MATERIALIZED (
    SELECT gm.game_id, b.pid, b.team, b.pos, b.hero, CASE WHEN b.team = gm.seat_team THEN 'ours' ELSE 'oha' END AS arm
    FROM gm JOIN (
        SELECT game_id, pid, team, pos, hero, row_number() OVER (PARTITION BY game_id, pid ORDER BY seq DESC) AS rn
        FROM ev_bot WHERE pos IS NOT NULL AND team IS NOT NULL AND game_id IN (SELECT game_id FROM gm WHERE rarm IS NULL AND seat_team IS NOT NULL)
    ) b ON b.game_id = gm.game_id AND b.rn = 1
),
