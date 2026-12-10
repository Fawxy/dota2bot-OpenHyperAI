-- Deaths of the heroes that have danger lines (danger_read.ts), for danger_grade.js: the shared death (fragment ep_death) of any hero
-- with an `ev=danger` line in its game, up to game time :until (default 1200). `open` is 1 for a hero still dead when the log ends.
-- Params: like (a path fragment or a run label; default every game with bots), until.
-- ensure: ev_danger(pid)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, game FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '%') OR label LIKE coalesce(:like, '%'))),
-- include: ep_death
dp AS (SELECT DISTINCT d.game_id, d.pid FROM ev_danger d JOIN gm ON gm.game_id = d.game_id)
SELECT gm.game_id, gm.file, gm.game, e.pid, e.t, e.open
FROM ep_death e JOIN dp ON dp.game_id = e.game_id AND dp.pid = e.pid JOIN gm ON gm.game_id = e.game_id
WHERE e.t <= coalesce(:until, 1200)
ORDER BY gm.file, gm.game, e.pid, e.t
