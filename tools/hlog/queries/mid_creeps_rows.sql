-- One row per opportunity of @mid_creeps (`--p rows=1`): the mid's enemy lane creep deaths in clean seconds within base attack range + 300, with outcome,
-- state at floor(td) - 1 and price (definitions in mid_creeps.sql). Columns: game (label), arm, pid, hero, td (s), outcome, way (lh only), inf (the inflictor of
-- a spell), cast_kills, ranged, range, hp, mana, lvl, own_f, en_f, ec500, d_enemy, enemy_in_range, creep_hp, ord_lead and ord_hp (pro), gold, dmg_hero5,
-- dmg_creep5, dmg_short (1: a missing row at floor(td) + 5 read from the nearest earlier one), cfall (1: the creep's position is its death spot).
-- Params: like, arm, game, as @mid_creeps.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_creep_opps
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = o.game_id) AS game, o.arm, o.pid, o.hero, o.td, o.outcome, o.way, sp.inf, o.cast_kills, o.ranged, o.range,
    round(o.hp, 3) AS hp, round(o.mana, 3) AS mana, o.lvl, o.own_f, o.en_f, o.ec500, round(o.d_enemy) AS d_enemy, o.enemy_in_range, round(o.creep_hp, 3) AS creep_hp,
    round(o.ord_lead, 2) AS ord_lead, round(o.ord_hp, 3) AS ord_hp, o.gold, o.dmg_hero5, o.dmg_creep5, o.dmg_short, o.cfall
FROM op o LEFT JOIN sp ON sp.game_id = o.game_id AND sp.uid = o.uid AND sp.pid = o.pid
ORDER BY o.game_id, o.td, o.pid
