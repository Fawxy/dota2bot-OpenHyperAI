-- The mid lane's harass funnel in clean 1v1 windows over the replay store: every second the mid could have attacked the enemy mid, whether it did, the
-- state, and the price after. Summary cells (this query; `rows=1` gives one row per second, queries/mid_harass_rows.sql).
-- Columns: arm (pro, ours, oha), cell, n (the cell's denominator), value.
-- Params: like (run label or path fragment), arm (comma list of pro, ours, oha), game (one game_id), rows (1: one row per opportunity).
-- Mids and clean seconds: as @mid_creeps (fragments/mid_window.sql).
-- Opportunity: a clean second t where the enemy mid is within the mid's hero_data.json base attack range + 150 (rs_hero positions at t) and visible to the
-- mid's team (the enemy's hero_pos v2 for Radiant, v3 for Dire). One row per (mid, second).
-- Taken: pro, an attack order on the enemy mid (hero_order type 4, tp its pid) in [t, t+1): landed (an attack hit by the mid on it, no inflictor, within 1.5 s
-- after the order, not after a move or stop order), cancelled (a move or stop order, types 1 and 21, within 1.5 s after the order and before any such hit),
-- other. Ours and oha have no orders: taken is an attack hit on the enemy mid in [t, t+1). `hit` (that hit-based flag) is on every row, so the arms compare
-- on landed hits alone. cast_on: a cast with the enemy mid as target (hero_cast tp) in [t, t+1).
-- State at t: both mids' HP and mana share, level, own_f, en_f, ec500 (the enemy mid's columns e_...); tw_en; swing (the enemy mid was mid-swing at a creep:
-- hero_pos act 1503 in the 0.6 s before t, or its attack hit on a lane creep in [t - 0.6, t]); rdiff (the mid's base attack range minus the enemy's).
-- Price: dealt5, taken5, creep5 (c_dmg_out, c_dmg_in, c_dmg_creep at t + 5 minus at t: damage to the enemy mid, from it, from lane creeps; the nearest row at or before
-- when the hero has none then: short5); ld30, eld30 (last hits plus denies of the mid and of the enemy mid, t + 30 minus t) against exp30, eexp30 (30 times its own
-- (c_lh + c_dn) per clean second over the game's clean seconds; short30: a row missing at t + 30).
-- Cells: taken_share and hit_share over all seconds and by ec500 (band 0, 1-2, 3+), swing (yes, no) and rdiff (<-100, -100..100, >100); n the seconds.
-- Pro: landed_share, cancelled_share, other_share of the taken seconds (n taken). trade5 (dealt5 - taken5), creep5, and excess30 / e_excess30 (ld30 - exp30 for the
-- mid and for the enemy mid) as means, over the taken and the not-taken seconds in the same cells: `<metric> <taken|not_taken> <cut>`.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_harass_secs
base AS (
    SELECT arm, CASE WHEN arm = 'pro' THEN ord_t IS NOT NULL ELSE hit END AS taken, hit, ord_outcome, ec500, swing, rg - erg AS rdiff,
        dealt5 - taken5 AS trade5, creep5, ld30 - exp30 AS excess30, eld30 - eexp30 AS e_excess30
    FROM hz
),
cuts AS (
    SELECT arm, 'all' AS k, '' AS v, taken, hit, ord_outcome, trade5, creep5, excess30, e_excess30 FROM base
    UNION ALL SELECT arm, 'ec500', CASE WHEN ec500 = 0 THEN '0' WHEN ec500 <= 2 THEN '1-2' ELSE '3+' END, taken, hit, ord_outcome, trade5, creep5, excess30, e_excess30 FROM base
    UNION ALL SELECT arm, 'swing', CASE WHEN swing THEN 'yes' ELSE 'no' END, taken, hit, ord_outcome, trade5, creep5, excess30, e_excess30 FROM base
    UNION ALL SELECT arm, 'rdiff', CASE WHEN rdiff < -100 THEN '<-100' WHEN rdiff <= 100 THEN '-100..100' ELSE '>100' END, taken, hit, ord_outcome, trade5, creep5, excess30, e_excess30 FROM base
),
lab AS (SELECT *, CASE WHEN k = 'all' THEN 'all' ELSE k || '=' || v END AS cut FROM cuts),
mm AS (
    SELECT arm, cut, taken, 'trade5' AS m, trade5 AS x FROM lab
    UNION ALL SELECT arm, cut, taken, 'creep5', creep5 FROM lab
    UNION ALL SELECT arm, cut, taken, 'excess30', excess30 FROM lab
    UNION ALL SELECT arm, cut, taken, 'e_excess30', e_excess30 FROM lab
)
SELECT arm, cell, n, round(value, 4) AS value FROM (
    SELECT arm, 'taken_share ' || cut AS cell, count(*) AS n, avg(taken) AS value FROM lab GROUP BY arm, cut
    UNION ALL SELECT arm, 'hit_share ' || cut, count(*), avg(hit) FROM lab GROUP BY arm, cut
    UNION ALL SELECT arm, o.o || '_share ' || cut, count(*), avg(ord_outcome = o.o) FROM lab CROSS JOIN (SELECT 'landed' AS o UNION ALL SELECT 'cancelled' UNION ALL SELECT 'other') o
        WHERE arm = 'pro' AND ord_outcome IS NOT NULL GROUP BY arm, cut, o.o
    UNION ALL SELECT arm, m || ' ' || CASE WHEN taken THEN 'taken ' ELSE 'not_taken ' END || cut, count(x), avg(x) FROM mm WHERE x IS NOT NULL GROUP BY arm, m, taken, cut
) ORDER BY arm, cell
