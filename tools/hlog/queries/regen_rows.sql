-- One row per regen use, low spell or regen purchase of @regen (`--p rows=1`), definitions in regen.sql.
-- Columns: rec (use, low, buy), game (label), arm, pos, pid, hero, t (s: the use, the spell's first second, the buy), what (item without `item_`, or the spell's kind hp / mana),
-- hp_share, mana_share (use: at floor(t) - 1; buy: at the last hero_pos row up to 1 s before), miss_hp, miss_mana, en900, ne_d, own_f, since_hero_dmg (s; NULL: none in 30 s),
-- near_base (within 2000 of own fountain), nom_hp, nom_mana, dur, overflow, overflow_share, broken (flask, clarity, bottle only), target_pid (hero_item.tp: the hero an item was
-- cast on), t_end, len (low: the spell's end second and length), how (low: cross, died, open), cause, regens (regen uses of the right kind inside the spell), first_use_s (buy).
-- Params: like, arm, pos, game, as @regen.
WITH
-- include: regen_rows
z AS (SELECT 1)
SELECT * FROM (
    SELECT 'use' AS rec, (SELECT label FROM games WHERE game_id = u.game_id) AS game, u.arm, u.pos, u.pid, u.hero, u.t, substr(u.item, 6) AS what,
        round(u.hp_sh, 3) AS hp_share, round(u.mana_sh, 3) AS mana_share, u.miss_hp, u.miss_mana, u.en900, u.ne_d, u.own_f, u.since_hero_dmg, u.near_base,
        u.nom_hp, u.nom_mana, u.dur, u.ovf AS overflow, round(u.ovf_share, 3) AS overflow_share, u.broken, u.tp AS target_pid,
        NULL AS t_end, NULL AS len, NULL AS how, NULL AS cause, NULL AS regens, NULL AS first_use_s
    FROM uy u
    UNION ALL
    SELECT 'low', (SELECT label FROM games WHERE game_id = l.game_id), l.arm, l.pos, l.pid, l.hero, l.t0, l.kind,
        NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, l.t1, l.len, l.how, l.cause, l.regens, NULL
    FROM lx l
    UNION ALL
    SELECT 'buy', (SELECT label FROM games WHERE game_id = b.game_id), b.arm, b.pos, b.pid, b.hero, b.t, substr(b.item, 6),
        round(b.hp_sh, 3), round(b.mana_sh, 3), NULL, NULL, NULL, NULL, NULL, NULL, b.near_base, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, round(b.first_use_s, 2)
    FROM bx b
) ORDER BY game, pid, t, rec
