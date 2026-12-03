-- One row per (hero of a group, enemy lane creep of its lane that died from 63 s to 600 s, hero within 1500 of it three seconds before) of @stand_walk (`--p rows=1`); definitions in fragments/stand_walk_rows.sql.
-- Columns: game (label), arm, grp, pid, hero, pos, uid, ctype (rp_unit.type), td (s), in_tw (the death spot within 860 of the hero's own tier-1 tower), lh, kill (attack, spell), d3 (distance to the creep 3 s before),
-- g5 to g0 (the gap at 5 to 0 s before the death), pg2 (the gap 2 s before to the death spot), reach_s, reach_cap, ec_in, hv3 (1: the enemy team did not see the hero 3 s before). Params: like, arm, game, pid, rg_max.
WITH
-- include: replay_heroes
-- include: side_window
-- include: stand_heroes
-- include: lane_t1
-- include: stand_walk_rows
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = s.game_id) AS game, s.arm, s.grp, s.pid, s.hero, s.pos, s.uid, s.ctype, round(s.td, 2) AS td, s.in_tw, s.lh, s.kill, round(s.d3) AS d3,
    round(s.g5) AS g5, round(s.g4) AS g4, round(s.g3) AS g3, round(s.g2) AS g2, round(s.g1) AS g1, round(s.g0) AS g0, round(s.pg2) AS pg2, s.reach_s, s.reach_cap, s.ec_in, s.hv3
FROM sw s ORDER BY s.game_id, s.td, s.pid
