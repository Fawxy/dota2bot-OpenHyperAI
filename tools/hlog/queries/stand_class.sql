-- Where a laning hero stands, in seconds classed on two axes, and what each class costs, over the replay store (pro, ours, oha arms; `rows=1` gives one row per hero-second, queries/stand_class_rows.sql).
-- Seconds: from :from (60) to :until (599), the hero alive and in its lane (fragment stand_class_rows holds every definition). Heroes: fragment stand_heroes (melee and ranged side-lane cores, mid, support; `rg_max` default 300).
-- Axes. Reach: the walk (gap / 300) to the enemy lane creep of the hero's lane that dies soonest within 4 s: in_reach, w05 (up to 0.5 s), w1 (0.5 to 1), w2 (1 to 2), w2p (over 2), none (none due), nopos (one is due, no position).
-- Exposure: e = live enemy heroes whose range + 98 covers the hero, m = those the hero's range + 98 covers: none (0, 0), free (e 0, m 1+), they (e 1, m 0), both (e 1, m 1+), two (e 2+, any m: not counted again in they or both).
-- Columns: arm, grp, hpb (all, hi: HP 70% or more, mid: 40 to 69, lo: under 40), reach, expo (`all` when the axis is not split: `by` = cell (default, both), reach, expo or all), n (hero-seconds), hg (hero-games with one), hgt (the hero-games
-- of the arm, group and hpb), thin (hg under 30), share (of the arm's, group's and hpb's seconds), share_sd (spread of that share over the hgt hero-games), hp_h and hp_c (mean HP lost over the next 5 s to enemy heroes, to lane creeps),
-- died_k (seconds followed by the hero's death within 8 s, per 1,000: consecutive seconds of one hero are not independent, so it is seconds before a death), tw_in (share inside an enemy tower's reach, 860), ec500 (mean enemy lane creeps within 500), unseen (share of the seconds the enemy team does not see the hero: hero_pos v2 and v3, the truth; unseen_n the seconds with a reading).
-- Params: like, arm, grp (one group), game, pid, from, until, by, rg_max.
WITH
-- include: replay_heroes
-- include: side_window
-- include: stand_heroes
-- include: stand_class_rows
hv(hpb) AS (VALUES ('all'), ('hi'), ('mid'), ('lo')),
scv AS MATERIALIZED (
    SELECT s.arm, s.grp, v.hpb, s.game_id * 16 + s.pid AS k,
        CASE WHEN coalesce(:by, 'cell') IN ('cell', 'reach') THEN s.reach ELSE 'all' END AS reach,
        CASE WHEN coalesce(:by, 'cell') IN ('cell', 'expo') THEN s.expo ELSE 'all' END AS expo,
        s.hl_h, s.hl_c, s.died, s.tw_in, s.ec500, s.unseen
    FROM sc s JOIN hv v ON v.hpb = 'all' OR v.hpb = CASE WHEN s.hp_pct >= 70 THEN 'hi' WHEN s.hp_pct >= 40 THEN 'mid' ELSE 'lo' END
),
tot AS MATERIALIZED (SELECT arm, grp, hpb, k, count(*) AS t FROM scv GROUP BY arm, grp, hpb, k),
tt AS MATERIALIZED (SELECT arm, grp, hpb, count(*) AS hgt, sum(t) AS n FROM tot GROUP BY arm, grp, hpb),
cc AS MATERIALIZED (SELECT arm, grp, hpb, reach, expo, k, count(*) AS c, sum(hl_h) AS h, sum(hl_c) AS cr, sum(died) AS d, sum(tw_in) AS tw, sum(ec500) AS ec, sum(unseen) AS un, count(unseen) AS unn FROM scv GROUP BY 1, 2, 3, 4, 5, 6),
sd AS MATERIALIZED (
    SELECT c.arm, c.grp, c.hpb, c.reach, c.expo, sum(1.0 * c.c / t.t) AS s1, sum(1.0 * c.c / t.t * c.c / t.t) AS s2
    FROM cc c JOIN tot t ON t.arm = c.arm AND t.grp = c.grp AND t.hpb = c.hpb AND t.k = c.k GROUP BY 1, 2, 3, 4, 5
)
SELECT c.arm, c.grp, c.hpb, c.reach, c.expo, sum(c.c) AS n, count(*) AS hg, tt.hgt, count(*) < 30 AS thin, round(1.0 * sum(c.c) / tt.n, 4) AS share,
    round(CASE WHEN tt.hgt > 1 THEN sqrt(max(0.0, sd.s2 / tt.hgt - (sd.s1 / tt.hgt) * (sd.s1 / tt.hgt)) * tt.hgt / (tt.hgt - 1)) END, 4) AS share_sd,
    round(1.0 * sum(c.h) / sum(c.c), 2) AS hp_h, round(1.0 * sum(c.cr) / sum(c.c), 2) AS hp_c, round(1000.0 * sum(c.d) / sum(c.c), 2) AS died_k, round(1.0 * sum(c.tw) / sum(c.c), 4) AS tw_in, round(1.0 * sum(c.ec) / sum(c.c), 2) AS ec500, round(1.0 * sum(c.un) / sum(c.unn), 4) AS unseen, sum(c.unn) AS unseen_n
FROM cc c JOIN tt ON tt.arm = c.arm AND tt.grp = c.grp AND tt.hpb = c.hpb JOIN sd ON sd.arm = c.arm AND sd.grp = c.grp AND sd.hpb = c.hpb AND sd.reach = c.reach AND sd.expo = c.expo
GROUP BY c.arm, c.grp, c.hpb, c.reach, c.expo ORDER BY c.arm, c.grp, c.hpb, c.reach, c.expo
