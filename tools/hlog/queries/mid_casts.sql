-- The mid lane's cast funnel in clean 1v1 windows over the replay store: every ability a mid casts, what the cast touched (creeps killed, creeps damaged, the
-- enemy hero) and what followed. Summary cells (this query; `rows=1` gives one row per cast, queries/mid_casts_rows.sql).
-- Columns: arm (pro, ours, oha), cell, n (the cell's denominator, in its own unit), value.
-- Params: like (run label or path fragment), arm (comma list of pro, ours, oha), game (one game_id), rows (1: one row per cast).
-- Mids and clean seconds: as @mid_creeps (fragments/mid_window.sql).
-- Cast: a hero_cast row by a mid at tc, in a clean second (floor(tc)), before 600 s. Items are not casts (hero_item).
-- Its hits: unit_hit rows by the same pid with the same inflictor from tc to the earlier of the next hero_cast of that inflictor by the pid and tc + 5 s.
-- unit_hit has no target id: damaged creeps are counted as hits, not creeps. Killed: enemy lane creeps (rp_unit) credited to the mid (by_pid or by_own) that died within
-- 0.1 s of one of those hits on a creep of the same name and team; denied: the same for the mid's own team's creeps. Hero hit: a hit on any enemy hero
-- (mid_hits: on the enemy mid), with its damage.
-- Class: lh+hero (killed an enemy creep and hit a hero), lh, hero, creeps (hit enemy creeps, killed none), none.
-- Setup: followed = the mid's c_lh + c_dn (rs_hero) at floor(tc) + 3 minus at floor(tc), less the kills and denies by this cast with a death in that span; expected = 3 times
-- the mid's own c_lh + c_dn per clean second in the game (fragments/mid_rate.sql); excess = followed - expected. The span starts at the whole second, up to 1 s before tc.
-- State at floor(tc) - 1: the mid's mana share, HP share, level; ec500; distance to the enemy mid and enemy_in_range (within the mid's base attack range + 150);
-- half: enemy lane creeps within 700 of the mid at or under half HP (unit_pos hp over rp_unit maxhp), band 0, 1-2, 3+.
-- Price: mana_spent (hero_pos mana at the last row at or before tc minus the first row at or after tc + 0.4; negative when regeneration exceeds a free cast), gold3 (c_gold
-- at floor(tc) + 3 minus at floor(tc)), hero_dmg, dmg_in5 (c_dmg_in at floor(tc) + 5 minus at floor(tc): damage the mid took from enemy heroes). A row missing at +3 or +5 is
-- read from the nearest earlier one.
-- Cells (value; n): casts_per_clean_min (casts; per mid-minute), share_<class> (casts), lh_per_cast, deny_per_cast, hero_dmg_per_cast, excess and mana_per_gold
-- (mana_spent over gold3, sums) by class (n: its casts), excess by half band (`excess half=<band>`), each over `all` and the classes; top_<class>_<rank> <inf>
-- (pro only: the five most common abilities of the class; n their casts, value the share of the class).
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_rate
-- include: mid_cast_rows
cls(class) AS (VALUES ('lh+hero'), ('lh'), ('hero'), ('creeps'), ('none')),
cut AS (
    SELECT arm, class AS k, kills, denies, hero_dmg, excess, mana_spent, gold3, half_band FROM cx
    UNION ALL SELECT arm, 'all', kills, denies, hero_dmg, excess, mana_spent, gold3, half_band FROM cx
),
tot AS (SELECT arm, count(*) AS n FROM cx GROUP BY arm),
msec AS (
    SELECT m.arm, count(*) AS secs FROM mp m JOIN cs ON cs.game_id = m.game_id
    WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) GROUP BY m.arm
),
agg AS (
    SELECT arm, k, count(*) AS n, avg(kills) AS lh, avg(denies) AS dn, avg(hero_dmg) AS hd, avg(excess) AS ex,
        1.0 * sum(mana_spent) / nullif(sum(gold3), 0) AS mpg
    FROM cut GROUP BY arm, k
),
band AS (SELECT arm, k, half_band, count(*) AS n, avg(excess) AS ex FROM cut WHERE half_band IS NOT NULL GROUP BY arm, k, half_band),
ab AS (
    SELECT arm, class, inf, count(*) AS n, row_number() OVER (PARTITION BY arm, class ORDER BY count(*) DESC, inf) AS rk FROM cx WHERE arm = 'pro' GROUP BY arm, class, inf
)
SELECT arm, cell, n, round(value, 4) AS value FROM (
    SELECT t.arm, 'casts_per_clean_min' AS cell, t.n, 60.0 * t.n / s.secs AS value FROM tot t JOIN msec s ON s.arm = t.arm
    UNION ALL SELECT t.arm, 'share_' || c.class, t.n, 1.0 * coalesce(a.n, 0) / t.n FROM tot t CROSS JOIN cls c LEFT JOIN agg a ON a.arm = t.arm AND a.k = c.class
    UNION ALL SELECT arm, 'lh_per_cast ' || k, n, lh FROM agg
    UNION ALL SELECT arm, 'deny_per_cast ' || k, n, dn FROM agg
    UNION ALL SELECT arm, 'hero_dmg_per_cast ' || k, n, hd FROM agg
    UNION ALL SELECT arm, 'excess ' || k, n, ex FROM agg
    UNION ALL SELECT arm, 'excess ' || k || ' half=' || half_band, n, ex FROM band
    UNION ALL SELECT arm, 'mana_per_gold ' || k, n, mpg FROM agg
    UNION ALL SELECT a.arm, 'top_' || a.class || '_' || a.rk || ' ' || a.inf, a.n, 1.0 * a.n / g.n FROM ab a JOIN agg g ON g.arm = a.arm AND g.k = a.class WHERE a.rk <= 5
) ORDER BY arm, cell
