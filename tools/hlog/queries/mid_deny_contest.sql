-- What a mid does when its own creep is at deny HP and the enemy mid is inside attack range: deny it, hit the hero, both, take an enemy creep, or neither; and what it cost. Summary cells
-- (this query; `rows=1` gives one row per moment, queries/mid_deny_contest_rows.sql, filterable by game and pid). Pro, ours and oha (old builds) over the replay store.
-- Columns: arm (pro, ours, oha), cell, n (the cell's denominator), value.
-- Params: like, arm, game, pid, and splits that narrow the moments (NULL: none): strict (1: the conditions held when the creep first came to deny HP), edge (over100, within100, under-100: the
-- mid's base attack range minus the enemy mid's), comp (1: an enemy lane creep at last-hit HP within reach at the start, 0: none), esw (1: the enemy mid was mid-swing at the start, 0: not),
-- mindur (seconds: only moments that last that long, start to the creep's death), win (seconds: read the choice only in the first win seconds of the moment; NULL: to the creep's death), basis (ord: label by orders, pro only; else by what happened).
-- Moment, choice labels, state and price: fragments/dc_rows.sql (clean 1v1 second, own mid-lane creep at or under half HP, enemy mid visible within base range + 100, the mid within range + 300 of
-- the creep; one moment per (mid, creep), from the first such second to the creep's death). Labels: deny, punish, both_deny_first, both_punish_first, lasthit, neither.
-- Cells: mid_games (n games; value mids), moments_per_game, strict_share, one_hit_share (creep HP within one of the mid's median hits), comp_share, esw_share, share_<label> (n moments),
-- ord_share_<label> and ord_agree (pro: by orders; agree: the same label as by what happened), deny_try_share (a swing at the creep), deny_got_of_try (n tries: the creep died to this mid's deny),
-- deny_got_share, e_got_share (the enemy mid got the last hit on it), fate_<who got it> (shares), cancel_<landed|move|retarget|other> (pro: n moments with an order on the hero), amb_sw_share
-- (moments with a swing facing both creep and hero), esw_at_<what> (n moments with the enemy mid mid-swing), aggro_ord_s and aggro_hit_s (median seconds since the last attack order / hit on the
-- enemy mid, within 20 s; n those),
-- price <m|e><5|30>_<dealt|taken|creep|lh|dn|gold|xp> <label>: the mean change in the mid's (m) and the enemy mid's (e) running totals over 5 s and 30 s from the start (n moments).
WITH
-- include: replay_heroes
-- include: mid_window
-- include: dc_rows
ar AS MATERIALIZED (SELECT arm, count(DISTINCT game_id * 16 + pid) AS n FROM mp WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) AND (:pid IS NULL OR pid = :pid) GROUP BY arm),
base AS MATERIALIZED (
    SELECT p.*, CASE WHEN :basis = 'ord' THEN choice_ord ELSE choice END AS ch FROM dp p
    WHERE (:strict IS NULL OR strict = :strict) AND (:edge IS NULL OR edge_band = :edge) AND (:comp IS NULL OR comp = :comp) AND (:esw IS NULL OR esw = :esw) AND (:mindur IS NULL OR dur >= :mindur)
),
mom AS (SELECT arm, count(*) AS n FROM base GROUP BY arm),
lab(ch) AS (VALUES ('deny'), ('punish'), ('both_deny_first'), ('both_punish_first'), ('lasthit'), ('neither')),
med AS (
    SELECT arm, k, n, v FROM (
        SELECT arm, k, v, row_number() OVER (PARTITION BY arm, k ORDER BY v) AS rn, count(*) OVER (PARTITION BY arm, k) AS n
        FROM (SELECT arm, 'aggro_ord_s' AS k, aggro_ord_s AS v FROM base WHERE aggro_ord_s IS NOT NULL UNION ALL SELECT arm, 'aggro_hit_s', aggro_hit_s FROM base WHERE aggro_hit_s IS NOT NULL)
    ) WHERE rn = (n + 1) / 2
)
SELECT arm, cell, n, round(value, 4) AS value FROM (
    SELECT arm, 'mid_games' AS cell, n, n AS value FROM ar
    UNION ALL SELECT a.arm, 'moments_per_game', a.n, 1.0 * coalesce(m.n, 0) / a.n FROM ar a LEFT JOIN mom m ON m.arm = a.arm
    UNION ALL SELECT arm, 'strict_share', count(*), avg(strict) FROM base GROUP BY arm
    UNION ALL SELECT arm, 'one_hit_share', count(*), avg(one_hit) FROM base GROUP BY arm
    UNION ALL SELECT arm, 'comp_share', count(*), avg(comp) FROM base GROUP BY arm
    UNION ALL SELECT arm, 'esw_share', count(*), avg(esw) FROM base GROUP BY arm
    UNION ALL SELECT b.arm, 'share_' || l.ch, count(*), avg(b.ch = l.ch) FROM base b CROSS JOIN lab l WHERE b.ch IS NOT NULL GROUP BY b.arm, l.ch
    UNION ALL SELECT b.arm, 'ord_share_' || l.ch, count(*), avg(b.choice_ord = l.ch) FROM base b CROSS JOIN lab l WHERE b.choice_ord IS NOT NULL GROUP BY b.arm, l.ch
    UNION ALL SELECT arm, 'ord_agree', count(*), avg(choice = choice_ord) FROM base WHERE choice_ord IS NOT NULL GROUP BY arm
    UNION ALL SELECT arm, 'deny_try_share', count(*), avg(m_cr_t IS NOT NULL) FROM base GROUP BY arm
    UNION ALL SELECT arm, 'deny_got_of_try', count(*), avg(deny_got) FROM base WHERE m_cr_t IS NOT NULL GROUP BY arm
    UNION ALL SELECT arm, 'deny_got_share', count(*), avg(deny_got) FROM base GROUP BY arm
    UNION ALL SELECT arm, 'e_got_share', count(*), avg(e_got) FROM base GROUP BY arm
    UNION ALL SELECT b.arm, 'fate_' || b.fate, m.n, 1.0 * count(*) / m.n FROM base b JOIN mom m ON m.arm = b.arm GROUP BY b.arm, b.fate
    UNION ALL SELECT b.arm, 'cancel_' || b.cancel, m.n, 1.0 * count(*) / m.n FROM base b JOIN (SELECT arm, count(cancel) AS n FROM base GROUP BY arm) m ON m.arm = b.arm WHERE b.cancel IS NOT NULL GROUP BY b.arm, b.cancel
    UNION ALL SELECT arm, 'amb_sw_share', count(*), avg(amb_sw > 0) FROM base GROUP BY arm
    UNION ALL SELECT b.arm, 'esw_at_' || b.esw_at, m.n, 1.0 * count(*) / m.n FROM base b JOIN (SELECT arm, count(*) AS n FROM base WHERE esw GROUP BY arm) m ON m.arm = b.arm WHERE b.esw AND b.esw_at IS NOT NULL GROUP BY b.arm, b.esw_at
    UNION ALL SELECT arm, k, n, v FROM med
    UNION ALL SELECT arm, 'price m5_dealt ' || ch, count(m5_dealt), avg(m5_dealt) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m5_taken ' || ch, count(m5_taken), avg(m5_taken) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m5_creep ' || ch, count(m5_creep), avg(m5_creep) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m5_lh ' || ch, count(m5_lh), avg(m5_lh) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m5_dn ' || ch, count(m5_dn), avg(m5_dn) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m5_gold ' || ch, count(m5_gold), avg(m5_gold) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m5_xp ' || ch, count(m5_xp), avg(m5_xp) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m30_dealt ' || ch, count(m30_dealt), avg(m30_dealt) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m30_taken ' || ch, count(m30_taken), avg(m30_taken) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m30_creep ' || ch, count(m30_creep), avg(m30_creep) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m30_lh ' || ch, count(m30_lh), avg(m30_lh) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m30_dn ' || ch, count(m30_dn), avg(m30_dn) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m30_gold ' || ch, count(m30_gold), avg(m30_gold) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price m30_xp ' || ch, count(m30_xp), avg(m30_xp) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e5_dealt ' || ch, count(e5_dealt), avg(e5_dealt) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e5_taken ' || ch, count(e5_taken), avg(e5_taken) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e5_creep ' || ch, count(e5_creep), avg(e5_creep) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e5_lh ' || ch, count(e5_lh), avg(e5_lh) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e5_dn ' || ch, count(e5_dn), avg(e5_dn) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e5_gold ' || ch, count(e5_gold), avg(e5_gold) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e5_xp ' || ch, count(e5_xp), avg(e5_xp) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e30_dealt ' || ch, count(e30_dealt), avg(e30_dealt) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e30_taken ' || ch, count(e30_taken), avg(e30_taken) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e30_creep ' || ch, count(e30_creep), avg(e30_creep) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e30_lh ' || ch, count(e30_lh), avg(e30_lh) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e30_dn ' || ch, count(e30_dn), avg(e30_dn) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e30_gold ' || ch, count(e30_gold), avg(e30_gold) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
    UNION ALL SELECT arm, 'price e30_xp ' || ch, count(e30_xp), avg(e30_xp) FROM base WHERE ch IS NOT NULL GROUP BY arm, ch
) WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) ORDER BY arm, cell
