-- One row per cast of @mid_casts (`--p rows=1`): an ability cast by a mid in a clean second, what it touched, the state and the price (definitions in mid_casts.sql).
-- Columns: game (label), arm, pid, hero, tc (s), inf, class, cr_hits (hits on enemy lane creeps), own_hits (on own creeps), kills (enemy creeps killed by the cast),
-- denies (own creeps denied by it), hero_hits and hero_dmg (hits on any enemy hero, and their damage), mid_hits (hits on the enemy mid), followed, expected, excess,
-- hp, mana, lvl, ec500, half (enemy lane creeps within 700 at or under half HP), d_enemy, enemy_in_range, mana_spent, gold3, dmg_in5, short (1: a row missing at
-- floor(tc) + 3 or + 5, read from the nearest earlier one), mana_after (mana at the first hero_pos row at or after tc + 0.4), mana_after_share (of its max mana), res_cost
-- (the mana cost at its current level of the most expensive other ability the mid has cast before tc; its level is that of its latest cast), reserve_k (mana_after / res_cost).
-- Params: like, arm, game, as @mid_casts.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_rate
-- include: mid_cast_rows
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = x.game_id) AS game, x.arm, x.pid, x.hero, x.tc, x.inf, x.class, x.cr_hits, x.own_hits, x.kills, x.denies, x.hero_hits,
    x.hero_dmg, x.mid_hits, x.followed, round(x.expected, 2) AS expected, round(x.excess, 2) AS excess, round(x.hp, 3) AS hp, round(x.mana, 3) AS mana, x.lvl, x.ec500,
    x.half, round(x.d_enemy) AS d_enemy, x.enemy_in_range, x.mana_spent, x.gold3, x.dmg_in5, x.short,
    x.mana_after, round(x.mana_after_share, 3) AS mana_after_share, x.res_cost, round(x.reserve_k, 2) AS reserve_k
FROM cx x ORDER BY x.game_id, x.tc, x.pid
