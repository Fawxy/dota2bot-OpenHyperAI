-- One row per laning hero-second of @stand_class (`--p rows=1`); definitions in fragments/stand_class_rows.sql.
-- Columns: game (label), arm, grp, pid, team, s, hp_pct, reach, gap (to the soonest-dying creep, NULL when none), e, m, expo, tw_in, ec500, hl_h, hl_c, died, x, y, unseen. Params: like, arm, grp, game, pid, from, until, rg_max.
WITH
-- include: replay_heroes
-- include: side_window
-- include: stand_heroes
-- include: stand_class_rows
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = c.game_id) AS game, c.arm, c.grp, c.pid, c.team, c.s, round(c.hp_pct) AS hp_pct, c.reach, round(c.gap) AS gap, c.e, c.m, c.expo, c.tw_in, c.ec500, c.hl_h, c.hl_c, c.died, c.x, c.y, c.unseen
FROM sc c ORDER BY c.game_id, c.pid, c.s
