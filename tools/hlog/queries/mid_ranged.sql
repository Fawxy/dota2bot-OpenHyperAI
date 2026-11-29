-- How a mid gets (or does not get) the ENEMY RANGED lane creep outside its own tower's reach, over the replay store: where the mid stood as the creep came to last-hit HP, how the gap to it closed, whether a creep
-- aggro was drawn first, and what it cost. Summary cells (this query; `rows=1` gives one row per creep, queries/mid_ranged_rows.sql, filterable by game and pid).
-- Columns: arm (pro, ours, oha), cell, n (the cell's denominator), value. Cells are `<metric> <cut>`; `cut` (param) keeps the cells whose cut contains it (`--p cut=cmp`).
-- Params: like, arm, game, pid, rows, cut, still (1: only creeps not already walking at the mid at s5, cr_pre under 100; 0: the rest), spell (0: leave out the creeps whose last hit by the mid was a spell's or a passive's, whose swing the `close` rule cannot see; 1: only those), chance (1: only creeps @mid_creeps counts), clean (1: died in a clean 1v1 second), aggro (radius of a draw, default 500: wiki and engine-physics.md "The draw" for
-- idle creeps under server orders; the bot-API rig measured about 250 for fighting wave creeps, so --p aggro=250 is the sensitivity read).
-- Rows: one per (mid, enemy ranged mid-lane creep that died before 600 s outside 860 of the mid's own tier-1 tower), the mid's last hits included; definitions, assumptions and every column in fragments/mr_rows.sql.
-- Cuts: all; def=<band> (the reach deficit at T-5: in_reach, 0-150, 150-400, 400+); close=<already|mid_walked|creep_came|both|not_closed>; draw=<0|1> (pro, from orders); inf=<0|1> (every arm, from what the creeps did);
--   ordk=<cancel|order|none> (pro: a cancelled attack order with no swing begun and an enemy creep in the radius, any other attack order on a hero with a creep in the radius, none), draw=1 creep_in_radius=<0|1> (this creep within the aggro radius of the mid at the draw), spell_kill=1 (the mid's killing hit was a spell),
--   cmp draw=<d> def=<band> eh=<0|1> (eh: the enemy mid could hit the mid's stand spot at T-5) and cmpi inf=<i> def=<band> eh=<0|1>, the same with the inferred draw, cmpo ordk=<k> def=<band> eh=<0|1>.
-- Metrics: n (creeps), share (of the arm's creeps), lh_share (the mid's own last hit), then means over the creeps with the value: dmg_in3, dmg_out3, creep3, deaths3, ld10, eld10 (the price: T-2 to T+3 and T to T+10),
--   cr_adv (the creep's displacement towards the mid, T-5 to tl), cr_adv_still (the same for creeps that were not already walking at the mid: cr_pre under 100), cr_resp (draw rows: its displacement towards the mid in the 3 s from the draw), cr_resp5 (every creep: the same from s5, the no-draw comparison), w_in and w_pull (enemy lane creeps within the radius of the mid at s5, and how many of them closed 150 or more on it in 3 s; per creep row), dw_in and dw_pull (the same at the draw's second, draw rows), mid_adv.
-- Plus per arm: mid_games, creeps_per_game, lh_per_game, and for pro the grade of `inf` against `draw`: grade_agree, grade_recall (inf = 1 among draw = 1), grade_precision (draw = 1 among inf = 1).
WITH
-- include: replay_heroes
-- include: mid_window
mm_scope AS (SELECT 'ranged' AS ctype, 0 AS reach),
-- include: mm_rows
-- include: mr_rows
base AS MATERIALIZED (
    SELECT arm, game_id, pid, out = 'lh' AS lh, close, draw, ordk, inf, draw_cd <= coalesce(:aggro, 500) AS dr_in, coalesce(kinf <> '', 0) AS spell, cr_pre < 100 AS still, ehit_5 AS eh, def_5, cr_adv, CASE WHEN cr_pre < 100 THEN cr_adv END AS cr_adv_still, cr_resp, cr_resp5, w_in, w_pull, dw_in, dw_pull, mid_adv, dmg_in3, dmg_out3, creep3, deaths3, ld10, eld10,
        CASE WHEN def_5 IS NULL THEN NULL WHEN def_5 <= 0 THEN 'in_reach' WHEN def_5 <= 150 THEN '0-150' WHEN def_5 <= 400 THEN '150-400' ELSE '400+' END AS band
    FROM mr WHERE (:spell IS NULL OR coalesce(kinf <> '', 0) = :spell) AND (:still IS NULL OR coalesce(cr_pre < 100, 0) = :still)
),
ck(k) AS (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10)),
cuts AS MATERIALIZED (
    SELECT * FROM (
        SELECT b.*, CASE k.k WHEN 0 THEN 'all'
            WHEN 1 THEN 'def=' || band WHEN 2 THEN 'close=' || close WHEN 3 THEN 'draw=' || draw WHEN 4 THEN 'ordk=' || ordk
            WHEN 5 THEN CASE WHEN draw = 1 THEN 'draw=1 creep_in_radius=' || dr_in END WHEN 6 THEN CASE WHEN spell THEN 'spell_kill=1' END WHEN 7 THEN 'inf=' || inf
            WHEN 8 THEN 'cmpo ordk=' || ordk || ' def=' || band || ' eh=' || eh WHEN 9 THEN 'cmp draw=' || draw || ' def=' || band || ' eh=' || eh
            WHEN 10 THEN 'cmpi inf=' || inf || ' def=' || band || ' eh=' || eh END AS cut
        FROM base b CROSS JOIN ck k
    ) WHERE cut IS NOT NULL
),
tot AS (SELECT arm, count(*) AS n, count(DISTINCT game_id * 16 + pid) AS g, sum(lh) AS lh FROM base GROUP BY arm),
gr AS (SELECT 'pro' AS arm, count(*) AS n, avg(inf = draw) AS agree, avg(CASE WHEN draw = 1 THEN inf END) AS recall, avg(CASE WHEN inf = 1 THEN draw END) AS prec,
    sum(draw = 1) AS nd, sum(inf = 1) AS ni FROM base WHERE draw IS NOT NULL),
agg AS MATERIALIZED (
    SELECT arm, cut, count(*) AS n, avg(lh) AS lh_share,
        count(dmg_in3) AS n_dmg_in3, avg(dmg_in3) AS dmg_in3, count(dmg_out3) AS n_dmg_out3, avg(dmg_out3) AS dmg_out3, count(creep3) AS n_creep3, avg(creep3) AS creep3,
        count(deaths3) AS n_deaths3, avg(deaths3) AS deaths3, count(ld10) AS n_ld10, avg(ld10) AS ld10, count(eld10) AS n_eld10, avg(eld10) AS eld10,
        count(cr_adv) AS n_cr_adv, avg(cr_adv) AS cr_adv, count(cr_adv_still) AS n_cr_adv_still, avg(cr_adv_still) AS cr_adv_still, count(cr_resp) AS n_cr_resp, avg(cr_resp) AS cr_resp, count(cr_resp5) AS n_cr_resp5, avg(cr_resp5) AS cr_resp5,
        count(mid_adv) AS n_mid_adv, avg(mid_adv) AS mid_adv, count(w_in) AS n_w_in, avg(w_in) AS w_in, avg(w_pull) AS w_pull, count(dw_in) AS n_dw_in, avg(dw_in) AS dw_in, avg(dw_pull) AS dw_pull
    FROM cuts GROUP BY arm, cut
),
mk(k) AS (VALUES ('dmg_in3'), ('dmg_out3'), ('creep3'), ('deaths3'), ('ld10'), ('eld10'), ('cr_adv'), ('cr_adv_still'), ('cr_resp'), ('cr_resp5'), ('w_in'), ('w_pull'), ('dw_in'), ('dw_pull'), ('mid_adv')),
met AS MATERIALIZED (
    SELECT a.arm, m.k || ' ' || a.cut AS cell, CASE m.k WHEN 'dmg_in3' THEN n_dmg_in3 WHEN 'dmg_out3' THEN n_dmg_out3 WHEN 'creep3' THEN n_creep3 WHEN 'deaths3' THEN n_deaths3 WHEN 'ld10' THEN n_ld10
            WHEN 'eld10' THEN n_eld10 WHEN 'cr_adv' THEN n_cr_adv WHEN 'cr_adv_still' THEN n_cr_adv_still WHEN 'cr_resp' THEN n_cr_resp WHEN 'cr_resp5' THEN n_cr_resp5 WHEN 'w_in' THEN n_w_in WHEN 'w_pull' THEN n_w_in WHEN 'dw_in' THEN n_dw_in WHEN 'dw_pull' THEN n_dw_in ELSE n_mid_adv END AS n,
        CASE m.k WHEN 'dmg_in3' THEN dmg_in3 WHEN 'dmg_out3' THEN dmg_out3 WHEN 'creep3' THEN creep3 WHEN 'deaths3' THEN deaths3 WHEN 'ld10' THEN ld10 WHEN 'eld10' THEN eld10
            WHEN 'cr_adv' THEN cr_adv WHEN 'cr_adv_still' THEN cr_adv_still WHEN 'cr_resp' THEN cr_resp WHEN 'cr_resp5' THEN cr_resp5 WHEN 'w_in' THEN w_in WHEN 'w_pull' THEN w_pull WHEN 'dw_in' THEN dw_in WHEN 'dw_pull' THEN dw_pull ELSE mid_adv END AS value
        FROM agg a CROSS JOIN mk m
),
res AS MATERIALIZED (
    SELECT arm, 'mid_games' AS cell, g AS n, g AS value FROM tot
    UNION ALL SELECT arm, 'creeps_per_game', g, 1.0 * n / g FROM tot
    UNION ALL SELECT arm, 'lh_per_game', g, 1.0 * lh / g FROM tot
    UNION ALL SELECT arm, 'grade_agree', n, agree FROM gr
    UNION ALL SELECT arm, 'grade_recall', nd, recall FROM gr
    UNION ALL SELECT arm, 'grade_precision', ni, prec FROM gr
    UNION ALL SELECT a.arm, 'n ' || a.cut, a.n, a.n FROM agg a
    UNION ALL SELECT a.arm, 'share ' || a.cut, a.n, 1.0 * a.n / t.n FROM agg a JOIN tot t ON t.arm = a.arm
    UNION ALL SELECT arm, 'lh_share ' || cut, n, lh_share FROM agg
    UNION ALL SELECT arm, cell, n, value FROM met
)
SELECT arm, cell, n, round(value, 4) AS value FROM res WHERE n > 0 AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) AND (:cut IS NULL OR instr(cell, :cut) > 0 OR cell NOT LIKE '% %') ORDER BY arm, cell
