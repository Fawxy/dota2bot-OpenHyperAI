-- One row per opportunity of @mid_harass (`--p rows=1`): a clean second the enemy mid was within base attack range + 150 and visible, with whether it was
-- attacked, the state and the price (definitions in mid_harass.sql). Columns: game (label), arm, pid, hero, t, taken (pro: an attack order on the enemy mid in
-- [t, t+1); ours and oha: an attack hit), basis (order or hit), hit, ord_outcome (pro: landed, cancelled, other), cast_on, the mid's hp, mana, lvl, own_f, en_f,
-- ec500, tw_en, the enemy mid's e_hp, e_mana, e_lvl, e_own_f, e_en_f, e_ec500, swing, rdiff, dealt5, taken5, creep5, short5, ld30, exp30, eld30, eexp30, short30.
-- Params: like, arm, game, as @mid_harass.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_harass_secs
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = o.game_id) AS game, o.arm, o.pid, o.hero, o.s AS t,
    CASE WHEN o.arm = 'pro' THEN o.ord_t IS NOT NULL ELSE o.hit END AS taken, CASE WHEN o.arm = 'pro' THEN 'order' ELSE 'hit' END AS basis, o.hit, o.ord_outcome, o.cast_on,
    round(o.hp, 3) AS hp, round(o.mana, 3) AS mana, o.lvl, o.own_f, o.en_f, o.ec500, o.tw_en,
    round(o.ehp, 3) AS e_hp, round(o.emana, 3) AS e_mana, o.elvl AS e_lvl, o.eown_f AS e_own_f, o.een_f AS e_en_f, o.eec500 AS e_ec500,
    o.swing, o.rg - o.erg AS rdiff, o.dealt5, o.taken5, o.creep5, o.short5, o.ld30, round(o.exp30, 2) AS exp30, o.eld30, round(o.eexp30, 2) AS eexp30, o.short30
FROM hz o ORDER BY o.game_id, o.s, o.pid
