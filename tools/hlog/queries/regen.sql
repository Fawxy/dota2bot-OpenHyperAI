-- Regen to 10:00 for all five positions over the replay store: when heroes use and buy regen items, in what state, and what happened. Summary cells (this query;
-- `rows=1` gives one row per use, low spell or purchase, queries/regen_rows.sql). Columns: arm (pro, ours, oha), pos, cell, n (the cell's denominator), value.
-- Arms and positions as @gain_ledger (pos: net-worth rank for pro, the lineup's for ours and oha; a pro `swap` game left out). Before 600 s. A hero-game is one hero in one game.
-- Params: like (run label or path fragment), arm (comma list of pro, ours, oha), pos (comma list), game (one game_id), rows (1: one row per record).
-- Regen items (ri in regen_data.json, generated from the game files by gen_regen_data.js): bottle, clarity, flask, tango, tango_single, faerie_fire, enchanted_mango,
-- magic_stick, magic_wand, soul_ring. Item and ability numbers are the client's (regen_data.json: client, date).
-- A use: a hero_item row of one of them by the hero (also one cast on an ally: target_pid in the rows; counted as the hero's use, its state the hero's own).
--   State at floor(t) - 1: hp_share (rs_hero hp / mhp), mana_share (hero_pos mana / maxmana), miss_hp, miss_mana (absolute), en900, ne_d (nearest visible enemy hero), own_f,
--   since_hero_dmg (s from the latest second where c_dmg_in rose, looking back at most 30 s; NULL: none), near_base (within 2000 of the team's fountain, dynamic.js FOUNTAIN).
--   Restore: nom_hp, nom_mana (the item's whole nominal restore: a regen rate times its duration for clarity, salve and tango; NULL for stick and wand, which scale with
--   charges the store does not hold), dur. overflow = max(0, nom_hp - miss_hp) + max(0, nom_mana - miss_mana); overflow_share = overflow / (nom_hp + nom_mana).
--   Broken (flask, clarity, bottle; the rule is the brief's: the game files carry break_on_hero_damage for flask and bottle only): c_dmg_in + c_dmg_tower rose between the
--   rs_hero second ceil(t) and second ceil(t + dur) (the latest row at or before each, so a death inside counts what landed).
-- A low spell: begins at a second where the hero is alive, in lane (within 2500 of its rs_hero.lane's own front, rs_lane fx fy) and HP share is under 0.45 (kind hp) or hero_pos
--   mana share under 0.30 (kind mana), with no spell of that kind running; the lane test starts a spell only. Ends at the first second with HP share at least 0.55 or mana
--   share at least 0.40 (`cross`), at death (`died`: the second after the last alive one) or at 600 (`open`). len = end - start. Cause: died, open, else regen (a regen use of
--   the right kind inside [start, end]: HP spell, an item with nom_hp over 0; mana spell, nom_mana over 0; stick and wand both), else base (within 2000 of the fountain at the end),
--   else passive. A death with a regen use is `died`.
-- A purchase: a hero_buy of a regen item before 600 s: t, hp and mana share and near_base at the last hero_pos row up to 1 s before (NULL while dead), first_use_s (s to the
--   first use of that item at or after the buy, tango also by tango_single; NULL if none before 600). Gold on hand is not in the store: left out.
-- Cells (item without `item_`): uses_per_hg <item> (n hero-games), hp_share_q1 / _median / _q3 <item> and mana_share_q1 / _median / _q3 <item> (nearest rank; n uses with the state),
--   broken_share <item> (n uses), overflow_median and overflow_mean <item> (overflow_share, the median is mostly 0; n uses with a nominal restore), enemy_900_share <item> and `all` (uses with en900 over 0; n uses with the
--   state), low_per_hg <kind> (n hero-games), low_len_median <kind> (n spells), low_end_share <kind> <cause> (n spells), buys_per_hg <item> (n hero-games), buy_first_median <item>
--   (median time of a hero's first buy of it; n heroes that bought it).
WITH
-- include: regen_rows
hn AS (SELECT arm, pos, count(*) AS n FROM hs GROUP BY arm, pos),
pct(label, p) AS (VALUES ('q1', 0.25), ('median', 0.5), ('q3', 0.75)),
uc AS (SELECT arm, pos, substr(item, 6) AS item, count(*) AS n FROM uy GROUP BY arm, pos, item),
uq AS (
    SELECT arm, pos, item, what, v, count(*) OVER (PARTITION BY arm, pos, item, what) AS n, row_number() OVER (PARTITION BY arm, pos, item, what ORDER BY v) AS rn FROM (
        SELECT arm, pos, substr(item, 6) AS item, 'hp_share' AS what, hp_sh AS v FROM uy WHERE hp_sh IS NOT NULL
        UNION ALL SELECT arm, pos, substr(item, 6), 'mana_share', mana_sh FROM uy WHERE mana_sh IS NOT NULL
        UNION ALL SELECT arm, pos, substr(item, 6), 'overflow_median', ovf_share FROM uy WHERE ovf_share IS NOT NULL)
),
us AS (
    SELECT arm, pos, substr(item, 6) AS item, count(en900) AS ne, sum(en900 > 0) AS e9, count(broken) AS nb, sum(broken) AS br FROM uy GROUP BY arm, pos, item
    UNION ALL SELECT arm, pos, 'all', count(en900), sum(en900 > 0), 0, 0 FROM uy GROUP BY arm, pos
),
lc AS (SELECT arm, pos, kind, count(*) AS n, sum(len) AS l, sum(cause = 'regen') AS regen, sum(cause = 'base') AS base, sum(cause = 'died') AS died, sum(cause = 'passive') AS passive, sum(cause = 'open') AS open FROM lx GROUP BY arm, pos, kind),
lenq AS (SELECT arm, pos, kind, len, count(*) OVER (PARTITION BY arm, pos, kind) AS n, row_number() OVER (PARTITION BY arm, pos, kind ORDER BY len) AS rn FROM lx),
kinds(kind) AS (VALUES ('hp'), ('mana')),
bc AS (SELECT arm, pos, substr(item, 6) AS item, count(*) AS n FROM bx GROUP BY arm, pos, item),
bf AS (SELECT arm, pos, substr(item, 6) AS item, pid, game_id, min(t) AS t FROM bx GROUP BY arm, pos, item, game_id, pid),
bq AS (SELECT arm, pos, item, t, count(*) OVER (PARTITION BY arm, pos, item) AS n, row_number() OVER (PARTITION BY arm, pos, item ORDER BY t) AS rn FROM bf)
SELECT arm, pos, cell, n, round(value, 4) AS value FROM (
    SELECT c.arm, c.pos, 'uses_per_hg ' || c.item AS cell, h.n, 1.0 * c.n / h.n AS value FROM uc c JOIN hn h ON h.arm = c.arm AND h.pos = c.pos
    UNION ALL SELECT q.arm, q.pos, CASE WHEN q.what = 'overflow_median' THEN q.what ELSE q.what || '_' || p.label END || ' ' || q.item, q.n, q.v FROM uq q JOIN pct p ON q.rn = CAST(q.n * p.p + 0.999999 AS INT) AND (q.what <> 'overflow_median' OR p.label = 'median')
    UNION ALL SELECT arm, pos, 'overflow_mean ' || substr(item, 6), count(ovf_share), avg(ovf_share) FROM uy WHERE ovf_share IS NOT NULL GROUP BY arm, pos, item
    UNION ALL SELECT arm, pos, 'broken_share ' || item, nb, 1.0 * br / nb FROM us WHERE nb > 0
    UNION ALL SELECT arm, pos, 'enemy_900_share ' || item, ne, 1.0 * e9 / ne FROM us WHERE ne > 0
    UNION ALL SELECT c.arm, c.pos, 'low_per_hg ' || c.kind, h.n, 1.0 * c.n / h.n FROM lc c JOIN hn h ON h.arm = c.arm AND h.pos = c.pos
    UNION ALL SELECT arm, pos, 'low_len_median ' || kind, n, len FROM lenq WHERE rn = CAST(n * 0.5 + 0.999999 AS INT)
    UNION ALL SELECT arm, pos, 'low_end_share ' || kind || ' regen', n, 1.0 * regen / n FROM lc
    UNION ALL SELECT arm, pos, 'low_end_share ' || kind || ' base', n, 1.0 * base / n FROM lc
    UNION ALL SELECT arm, pos, 'low_end_share ' || kind || ' died', n, 1.0 * died / n FROM lc
    UNION ALL SELECT arm, pos, 'low_end_share ' || kind || ' passive', n, 1.0 * passive / n FROM lc
    UNION ALL SELECT arm, pos, 'low_end_share ' || kind || ' open', n, 1.0 * open / n FROM lc
    UNION ALL SELECT c.arm, c.pos, 'buys_per_hg ' || c.item, h.n, 1.0 * c.n / h.n FROM bc c JOIN hn h ON h.arm = c.arm AND h.pos = c.pos
    UNION ALL SELECT arm, pos, 'buy_first_median ' || item, n, t FROM bq WHERE rn = CAST(n * 0.5 + 0.999999 AS INT)
) ORDER BY arm, pos, cell
