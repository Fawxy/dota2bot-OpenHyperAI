-- The mid lane's creep funnel in clean 1v1 windows over the replay store: every enemy lane creep that died while the mid stood within reach, whether
-- the mid took it, the state before, and the price after. Summary cells (this query; `rows=1` gives one row per opportunity, queries/mid_creeps_rows.sql).
-- Columns: arm (pro, ours, oha), cell, n (the cell's denominator, in its own unit), value.
-- Params: like (run label or path fragment), arm (comma list of pro, ours, oha), game (one game_id), rows (1: one row per opportunity).
-- Mids: position 2 of each team (pro: rp_hero.pos, `swap` games left out; ours and oha: ev_bot.pos, ours the seat the label names). Clean second: a whole
-- second 0 <= t < 600 where both mids are alive (rs_hero rows), within 1800 of each other and no other hero within 2000 of either (fragments/mid_window.sql).
-- Opportunity: an enemy lane creep (rp_unit kind lane) that dies at td in a clean second while the mid stood within its hero_data.json base attack range + 300
-- of the creep's position at floor(td) (unit_pos; the death spot when the creep has no row). One row per (mid, death). `further`: the deaths in clean
-- seconds with the mid further away, a count and no row.
-- Outcome: lh (the mid, or a unit of its own: by_own, with the credit a last hit and not a deny), denied (the enemy mid, or its unit, denied it),
-- other_hero, creep_or_tower, unknown. For lh: way attack (the nearest unit_hit by the mid on a creep of that name within 0.1 s of td has no inflictor), spell (it has an
-- inflictor the mid cast: a hero_cast by the mid with that inf in [td - 3, td + 0.1]) or modifier (any other inflictor: a passive or attack modifier; `inf` in the rows); a spell's cast_kills counts the lane creeps of the enemy team that
-- died within 0.3 s of td with a hit by the mid carrying the same inflictor within 0.1 s of their death.
-- State at floor(td) - 1: the mid's HP and mana share, level, own_f, en_f, ec500 (band 0, 1-2, 3+); the distance to the enemy mid; enemy_in_range (the enemy mid within
-- its base range + 150); the creep's HP share; ranged (base range over 300) and the range. Pro only: the closest attack order (hero_order type 4, tu the creep)
-- by the mid in the 30 s before td: ord_lead (s before td) and ord_hp (the creep's HP share at the order's floor second).
-- Price: gold (the hero_gain reason 13 entry by the mid within 0.5 s of td, lh only); dmg_hero5, dmg_creep5 (the mid's c_dmg_in, c_dmg_creep at floor(td) + 5
-- minus at floor(td); the nearest row at or before when the hero has none then: dmg_short).
-- Cells: share_<outcome> over all opportunities and by ec500, enemy_in_range and class (n: the opportunities); spell_lh_per_game, modifier_lh_per_game and multi_casts_per_game
-- (casts with cast_kills 2 or more; n games); opps_per_clean_min (per mid-minute; n opportunities); clean_min_per_game (n games); opps and further (n games);
-- pro: order_hp_q1/median/q3 and order_lead_q1/median/q3 (nearest rank; n orders found).
-- Attack density (the mid's attack hits on an enemy lane creep in a clean second that killed nothing: no lane creep of that name and team died within 0.1 s;
-- unit_hit has no target id, so the HP share is that of the nearest such creep to the mid at the hit's floor second): nonkill_hits_per_clean_min (n hits),
-- nonkill_hits_per_lh (n lh), nonkill_share_hp_<0.3, 0.3-0.6, >0.6 (n hits with a creep found).
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_creep_opps
outs(outcome) AS (VALUES ('lh'), ('denied'), ('other_hero'), ('creep_or_tower'), ('unknown')),
cuts AS (
    SELECT arm, outcome, 'all' AS k, '' AS v FROM op
    UNION ALL SELECT arm, outcome, 'ec500', coalesce(ec_band, 'na') FROM op
    UNION ALL SELECT arm, outcome, 'enemy_in_range', coalesce(enemy_in_range, 'na') FROM op
    UNION ALL SELECT arm, outcome, 'class', CASE WHEN ranged = 1 THEN 'ranged' ELSE 'melee' END FROM op
),
cnt AS MATERIALIZED (SELECT arm, k, v, outcome, count(*) AS c FROM cuts GROUP BY 1, 2, 3, 4),
cell AS (SELECT arm, k, v, sum(c) AS n FROM cnt GROUP BY 1, 2, 3),
share AS (
    SELECT c.arm, 'share_' || o.outcome || ' ' || CASE WHEN c.k = 'all' THEN 'all' ELSE c.k || '=' || c.v END AS cell, c.n, 1.0 * coalesce(x.c, 0) / c.n AS value
    FROM cell c CROSS JOIN outs o LEFT JOIN cnt x ON x.arm = c.arm AND x.k = c.k AND x.v = c.v AND x.outcome = o.outcome
),
ga AS (SELECT arm, count(DISTINCT game_id) AS games FROM mp WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) GROUP BY arm),
msec AS (
    SELECT m.arm, count(*) AS secs, count(DISTINCT m.game_id) AS games FROM mp m JOIN cs ON cs.game_id = m.game_id
    WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) GROUP BY m.arm
),
gsec AS (
    SELECT g.arm, count(*) AS secs FROM (SELECT DISTINCT arm, game_id FROM mp) g JOIN cs ON cs.game_id = g.game_id GROUP BY g.arm
),
ocount AS (SELECT arm, count(*) AS n, sum(way = 'spell') AS spell, sum(way = 'modifier') AS modifier, sum(outcome = 'lh') AS lh, count(DISTINCT CASE WHEN cast_kills >= 2 THEN game_id || '.' || pid || '.' || cast_t END) AS multi FROM op GROUP BY arm),
fcount AS (SELECT arm, sum(n) AS n FROM far WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) GROUP BY arm),
q(arm, what, v, rn, n) AS (
    SELECT arm, 'hp', ord_hp, row_number() OVER (PARTITION BY arm ORDER BY ord_hp), count(*) OVER (PARTITION BY arm) FROM op WHERE ord_hp IS NOT NULL
    UNION ALL SELECT arm, 'lead', ord_lead, row_number() OVER (PARTITION BY arm ORDER BY ord_lead), count(*) OVER (PARTITION BY arm) FROM op WHERE ord_lead IS NOT NULL AND ord_hp IS NOT NULL
),
pct(label, p) AS (VALUES ('q1', 0.25), ('median', 0.5), ('q3', 0.75)),
nkc AS (SELECT arm, count(*) AS n, sum(hp IS NOT NULL) AS nh, sum(hp < 0.3) AS lo, sum(hp >= 0.3 AND hp <= 0.6) AS mid, sum(hp > 0.6) AS hi FROM nkh GROUP BY arm)
SELECT arm, cell, n, round(value, 4) AS value FROM (
    SELECT arm, cell, n, value FROM share
    UNION ALL SELECT o.arm, 'opps', g.games, o.n FROM ocount o JOIN ga g ON g.arm = o.arm
    UNION ALL SELECT g.arm, 'further', g.games, coalesce(f.n, 0) FROM ga g LEFT JOIN fcount f ON f.arm = g.arm
    UNION ALL SELECT o.arm, 'spell_lh_per_game', g.games, 1.0 * o.spell / g.games FROM ocount o JOIN ga g ON g.arm = o.arm
    UNION ALL SELECT o.arm, 'modifier_lh_per_game', g.games, 1.0 * o.modifier / g.games FROM ocount o JOIN ga g ON g.arm = o.arm
    UNION ALL SELECT o.arm, 'multi_casts_per_game', g.games, 1.0 * o.multi / g.games FROM ocount o JOIN ga g ON g.arm = o.arm
    UNION ALL SELECT o.arm, 'opps_per_clean_min', o.n, 60.0 * o.n / s.secs FROM ocount o JOIN msec s ON s.arm = o.arm
    UNION ALL SELECT s.arm, 'clean_min_per_game', g.games, s.secs / 60.0 / g.games FROM gsec s JOIN ga g ON g.arm = s.arm
    UNION ALL SELECT q.arm, 'order_' || q.what || '_' || p.label, q.n, q.v FROM q JOIN pct p ON q.rn = CAST(q.n * p.p + 0.999999 AS INT)
    UNION ALL SELECT k.arm, 'nonkill_hits_per_clean_min', k.n, 60.0 * k.n / s.secs FROM nkc k JOIN msec s ON s.arm = k.arm
    UNION ALL SELECT k.arm, 'nonkill_hits_per_lh', o.lh, 1.0 * k.n / o.lh FROM nkc k JOIN ocount o ON o.arm = k.arm
    UNION ALL SELECT arm, 'nonkill_share_hp_<0.3', nh, 1.0 * lo / nh FROM nkc
    UNION ALL SELECT arm, 'nonkill_share_hp_0.3-0.6', nh, 1.0 * mid / nh FROM nkc
    UNION ALL SELECT arm, 'nonkill_share_hp_>0.6', nh, 1.0 * hi / nh FROM nkc
) ORDER BY arm, cell
