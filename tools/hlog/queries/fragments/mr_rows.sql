-- Fragment (`-- include: mr_rows`, after mm_rows built with mm_scope = ranged creeps outside the tower's reach; params aggro, clean, arm, game, pid, chance): @mid_ranged's rows, one per (mid, enemy ranged mid-lane
-- creep that died before 600 s outside the reach (860, centre to centre) of the mid's own tier-1 tower), the mid's last hits included. Ends with a comma.
-- T is the creep's death. Moments are whole seconds: s5 = floor(T) - 5, s2 = floor(T) - 2 (rs_hero, unit_pos and rs_lane rows at that second), and tl, the last moment a swing could land (mm_rows' rule: T - 0.5 s, T - 0.9 s
-- for a ranged mid), from hero_pos and the creep's path interpolated as mm_rows does.
-- mrb: the creeps (mb). mrf: per creep and k (5, 2) the state at s_k: d (the mid's distance to the creep), def (d - (rg + 98): the mid's base attack range plus @mid_missed's 98 allowance: positive is how far the mid has to close
-- for a swing to be able to land), cbf (the creep's distance behind the front of its own team's mid lane: its distance to the base its team pushes at minus the front's; rs_lane's front is the creep nearest that base, of any type,
-- so a ranged creep is behind it, in practice behind the melee), cpm (how far the creep stands past the mid's team's front, towards the mid's base: the front's distance to that base minus the creep's), the mid's
-- own_f, en_f, ec500, ne_d (nearest enemy hero seen), hp share, emd (the enemy mid's distance), ehit (the enemy mid is alive within its base range + 100 of the mid), ehp.
-- mrl: the mid and the creep at tl. Close (the gap from s5 to tl is split exactly into the mid's part, d5 minus its distance to the creep's s5 spot from where it stands at tl, and the creep's part, the rest):
-- mid_adv, cr_adv (positive: closed that much), def_l (the deficit at tl). `close`: already (def at s5 <= 0), else not_closed (def_l > 0), else mid_walked, creep_came or both by whichever of mid_adv and cr_adv is over 100
-- (the larger when neither is). NULL: no rows (the creep or the mid not there at s5 or tl, mid dead).
-- mrx0, mrn, mrx: every attack order (hero_order type 4) a pro mid gave an enemy hero in the games' first 610 s, with: fh (the first hit by the mid on that hero within 1.5 s after it), cn (the first move, stop, hold, attack-move
-- or an attack on another target, order types 1, 2, 3, 10, 21, 4, within 1.5 s after it), nc (enemy lane creeps within aggro, 500 centre to centre by default, of the mid at the order's second), swung (the mid's hero_pos
-- act 1503 between the order and its end: a swing began), tdef (the target's deficit at that second: its distance minus rg + 98). A draw is an order with nc >= 1 cancelled before a hit (cn set, fh not set or after cn).
-- mrd: per creep, the draws in [T - 8, T - 1]: draw_t the first, draw_n their count, ord_n all orders on a hero in the window, ao_n those with an enemy creep in the radius (any outcome), intr_n the cancelled ones that
-- had a swing begun (a real attack interrupted: not a draw, see below); `draw` 0/1 (NULL outside pro, which has no orders); `ordk`: cancel (a draw), order (an attack order with a creep near, none cancelled before a swing: it landed or ran on), none.
-- A draw is an order with nc >= 1, cancelled (cn) within 1.5 s, with NO hit on the target within those 1.5 s (fh NULL) and no swing begun (hero_pos act 1503 from the order to its end). The first rule, cancelled before a hit, took in two
-- things the hand-read showed are not feints: a trade between mids in reach with a swing begun (an interrupted real attack), and attack, hold, attack sequences whose hit landed 0.4 s after the 'cancelled' order. intr_n counts them.
-- cr_resp: the creep's displacement towards the mid's position at the draw's second (from the creep's spot then to its spot 3 s later, or its death spot if it dies first), draw rows only; cr_adv above is every creep's own movement from s5 to tl.
-- mrw, inferred draw (every arm): at each second s in [floor(T) - 8, floor(T) - 2], enemy lane creeps within aggro of the mid that were not closing on the mid's spot in the 2 s before (<= 50) and closed >= 150 in the
-- 2 s after: n_pull. `inf` is 1 when the largest n_pull in the window is >= 2; inf_t the first such second. ASSUMED rule, graded on pro against `draw` in the summary.
-- kinf: the mid's hit on the creep in its last 0.15 s, an attack (inflictor '') preferred to a spell's entry (its inflictor); NULL no hit found: the kill is then by a spell or unit without a hit row). cr_pre: the creep's displacement towards the mid's s5 spot in the 3 s before s5 (positive: it was already walking at the mid).
-- cr_resp5: the same displacement as cr_resp, from s5 to s2 towards the mid's spot at s5, for every creep: what the creep does when no draw is looked at (the comparison for cr_resp).
-- mrp: enemy lane creeps within aggro of the mid at s5 (k c: w_in, and w_pull of them that closed 150 or more on the mid's s5 spot over the next 3 s: what the wave does when no draw is looked at) and at the draw's second (k d: dw_in, dw_pull; draw rows).
-- Price: dmg_in3, dmg_out3, creep3, deaths3 (c_dmg_in, c_dmg_out, c_dmg_creep, c_deaths at floor(T) + 3 minus at s2: hero damage taken and dealt, creep damage, deaths), ld10 and eld10 (c_lh + c_dn at floor(T) + 10 minus at floor(T):
-- the mid's and the enemy mid's last hits plus denies in T to T + 10, this creep's own included). NULL when the hero has no row at either second (dead).
mrb AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.arm, b.hero, b.team, b.epid, b.eteam, b.rg, b.ranged, b.uid, b.cteam, b.name, b.td, b.s, b.who, b.clean, b.chance, b.d_own, b.x1, b.y1, p.erg, p.eranged, p.ehero,
        b.s - 5 AS s5, b.s - 2 AS s2, b.td - CASE WHEN b.ranged THEN 0.9 ELSE 0.5 END AS tl,
        CASE b.cteam WHEN 2 THEN 5112 ELSE -5552 END AS bx, CASE b.cteam WHEN 2 THEN 4604 ELSE -5028 END AS by
    FROM mb b JOIN mp p ON p.game_id = b.game_id AND p.pid = b.pid
),
mrf0 AS (
    SELECT game_id, pid, uid, 5 AS k, s5 AS t, epid, team, cteam, rg, erg, bx, by FROM mrb
    UNION ALL SELECT game_id, pid, uid, 2, s2, epid, team, cteam, rg, erg, bx, by FROM mrb
),
mrf AS MATERIALIZED (
    SELECT q.game_id, q.pid, q.uid, q.k, m.x AS mx, m.y AS my, c.x AS cx, c.y AS cy, m.hp * 1.0 / m.mhp AS hp, m.own_f, m.en_f, m.ec500, m.ne_d,
        e.hp * 1.0 / e.mhp AS ehp, sqrt((m.x - e.x) * (m.x - e.x) + (m.y - e.y) * (m.y - e.y)) AS emd,
        sqrt((m.x - c.x) * (m.x - c.x) + (m.y - c.y) * (m.y - c.y)) AS d,
        sqrt((c.x - q.bx) * (c.x - q.bx) + (c.y - q.by) * (c.y - q.by)) - f.fd AS cbf,
        sqrt((g.fx - q.bx) * (g.fx - q.bx) + (g.fy - q.by) * (g.fy - q.by)) - sqrt((c.x - q.bx) * (c.x - q.bx) + (c.y - q.by) * (c.y - q.by)) AS cpm,
        q.rg, q.erg
    FROM mrf0 q
        LEFT JOIN rs_hero m ON m.game_id = q.game_id AND m.pid = q.pid AND m.t = q.t
        LEFT JOIN rs_hero e ON e.game_id = q.game_id AND e.pid = q.epid AND e.t = q.t
        LEFT JOIN unit_pos c ON c.game_id = q.game_id AND c.uid = q.uid AND c.t = q.t
        LEFT JOIN rs_lane f ON f.game_id = q.game_id AND f.lane = 'mid' AND f.team = q.cteam AND f.t = q.t
        LEFT JOIN rs_lane g ON g.game_id = q.game_id AND g.lane = 'mid' AND g.team = q.team AND g.t = q.t
),
mrl AS MATERIALIZED (
    SELECT q.game_id, q.pid, q.uid, q.cx, q.cy, p.x AS hx, p.y AS hy, p.alive
    FROM (
        SELECT b.game_id, b.pid, b.uid, b.tl,
            coalesce(a0.x, b.x1) + (coalesce(a1.x, b.x1) - coalesce(a0.x, b.x1)) * coalesce(min(1.0, (b.tl - CAST(b.tl AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN b.td ELSE CAST(b.tl AS INT) + 1 END - CAST(b.tl AS INT), 0)), 1.0) AS cx,
            coalesce(a0.y, b.y1) + (coalesce(a1.y, b.y1) - coalesce(a0.y, b.y1)) * coalesce(min(1.0, (b.tl - CAST(b.tl AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN b.td ELSE CAST(b.tl AS INT) + 1 END - CAST(b.tl AS INT), 0)), 1.0) AS cy
        FROM mrb b
            LEFT JOIN unit_pos a0 ON a0.game_id = b.game_id AND a0.uid = b.uid AND a0.t = CAST(b.tl AS INT)
            LEFT JOIN unit_pos a1 ON a1.game_id = b.game_id AND a1.uid = b.uid AND a1.t = CAST(b.tl AS INT) + 1
    ) q
        LEFT JOIN hero_pos p ON p.game_id = q.game_id AND p.pid = q.pid
            AND p.t = (SELECT max(t) FROM hero_pos WHERE game_id = q.game_id AND pid = q.pid AND t BETWEEN q.tl - 0.25 AND q.tl)
),
mrc AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.uid, f.d AS d5, f.d - (b.rg + 98) AS def5,
        sqrt((l.hx - l.cx) * (l.hx - l.cx) + (l.hy - l.cy) * (l.hy - l.cy)) - (b.rg + 98) AS def_l,
        f.d - sqrt((l.hx - f.cx) * (l.hx - f.cx) + (l.hy - f.cy) * (l.hy - f.cy)) AS mid_adv,
        sqrt((l.hx - f.cx) * (l.hx - f.cx) + (l.hy - f.cy) * (l.hy - f.cy)) - sqrt((l.hx - l.cx) * (l.hx - l.cx) + (l.hy - l.cy) * (l.hy - l.cy)) AS cr_adv
    FROM mrb b
        JOIN mrf f ON f.game_id = b.game_id AND f.pid = b.pid AND f.uid = b.uid AND f.k = 5
        LEFT JOIN mrl l ON l.game_id = b.game_id AND l.pid = b.pid AND l.uid = b.uid AND l.alive = 1
    WHERE f.d IS NOT NULL
),
mrx0 AS MATERIALIZED (
    SELECT x.*,
        EXISTS (SELECT 1 FROM hero_pos p WHERE p.game_id = x.game_id AND p.pid = x.pid AND p.act = 1503
            AND p.t BETWEEN x.ot AND coalesce(x.cn, x.fh, x.ot + 1)) AS swung
    FROM (
        SELECT x.game_id, x.pid, x.team, x.eteam, x.ot, x.tp, CAST(x.ot AS INT) + 0 AS s, m.x AS mx, m.y AS my, sqrt((m.x - e.x) * (m.x - e.x) + (m.y - e.y) * (m.y - e.y)) - (x.rg + 98) AS tdef,
            (SELECT min(u.t) FROM unit_hit u WHERE u.game_id = x.game_id AND u.t BETWEEN x.ot AND x.ot + 1.5 AND u.ak = 'hero' AND u.ap = x.pid AND u.tk = 'hero' AND u.tp = x.tp
                AND (u.inf IS NULL OR u.inf = '')) AS fh,
            (SELECT min(c.t) FROM hero_order c WHERE c.game_id = x.game_id AND c.pid = x.pid AND c.t > x.ot AND c.t <= x.ot + 1.5
                AND (c.type IN (1, 2, 3, 10, 21) OR (c.type = 4 AND coalesce(c.tp, -1) <> x.tp))) AS cn
        FROM (
            SELECT d.game_id, d.pid, d.team, d.eteam, d.rg, o.t AS ot, o.tp
            FROM (SELECT DISTINCT game_id, pid, team, eteam, rg FROM mrb WHERE arm = 'pro') d
                CROSS JOIN hero_order o ON o.game_id = d.game_id AND o.pid = d.pid AND o.t >= 0 AND o.t < 610
            WHERE o.type = 4 AND o.tp IS NOT NULL AND (o.tp >= 5) = (d.team = 2)
        ) x
            LEFT JOIN rs_hero m ON m.game_id = x.game_id AND m.pid = x.pid AND m.t = CAST(x.ot AS INT) + 0
            LEFT JOIN rs_hero e ON e.game_id = x.game_id AND e.pid = x.tp AND e.t = CAST(x.ot AS INT) + 0
    ) x
),
mrn AS MATERIALIZED (
    SELECT x.game_id, x.pid, x.ot, count(u.uid) AS nc
    FROM mrx0 x
        CROSS JOIN unit_pos c INDEXED BY unit_pos_t ON c.game_id = x.game_id AND c.t = x.s
        CROSS JOIN rp_unit u ON u.game_id = c.game_id AND u.uid = c.uid AND u.team = x.eteam AND u.kind = 'lane'
    WHERE (c.x - x.mx) * (c.x - x.mx) + (c.y - x.my) * (c.y - x.my) <= coalesce(:aggro, 500) * coalesce(:aggro, 500)
    GROUP BY x.game_id, x.pid, x.ot
),
mrx AS MATERIALIZED (
    SELECT x.*, coalesce(n.nc, 0) AS nc FROM mrx0 x LEFT JOIN mrn n ON n.game_id = x.game_id AND n.pid = x.pid AND n.ot = x.ot
),
mrd AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.uid, count(x.ot) AS ord_n, coalesce(sum(x.cn IS NOT NULL AND (x.fh IS NULL OR x.fh > x.cn)), 0) AS canc_n,
        coalesce(sum(x.cn IS NOT NULL AND x.fh IS NULL AND x.nc >= 1 AND x.swung = 0), 0) AS draw_n,
        coalesce(sum(x.cn IS NOT NULL AND (x.fh IS NULL OR x.fh > x.cn) AND x.nc >= 1 AND (x.swung = 1 OR x.fh IS NOT NULL)), 0) AS intr_n, coalesce(sum(x.nc >= 1), 0) AS ao_n,
        min(CASE WHEN x.cn IS NOT NULL AND x.fh IS NULL AND x.nc >= 1 AND x.swung = 0 THEN x.ot END) AS draw_t
    FROM mrb b LEFT JOIN mrx x ON x.game_id = b.game_id AND x.pid = b.pid AND x.ot BETWEEN b.td - 8 AND b.td - 1
    WHERE b.arm = 'pro'
    GROUP BY b.game_id, b.pid, b.uid
),
mrr AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.uid, x.nc AS draw_nc, x.swung AS draw_swung, x.tdef AS draw_tdef, x.tp AS draw_tp, x.cn - x.ot AS draw_cn, sqrt((a.x - m.x) * (a.x - m.x) + (a.y - m.y) * (a.y - m.y)) AS draw_cd,
        sqrt((a.x - m.x) * (a.x - m.x) + (a.y - m.y) * (a.y - m.y)) - sqrt((coalesce(z.x, b.x1) - m.x) * (coalesce(z.x, b.x1) - m.x) + (coalesce(z.y, b.y1) - m.y) * (coalesce(z.y, b.y1) - m.y)) AS cr_resp
    FROM mrb b JOIN mrd d ON d.game_id = b.game_id AND d.pid = b.pid AND d.uid = b.uid AND d.draw_t IS NOT NULL
        JOIN mrx x ON x.game_id = b.game_id AND x.pid = b.pid AND x.ot = d.draw_t
        LEFT JOIN rs_hero m ON m.game_id = b.game_id AND m.pid = b.pid AND m.t = x.s
        LEFT JOIN unit_pos a ON a.game_id = b.game_id AND a.uid = b.uid AND a.t = x.s
        LEFT JOIN unit_pos z ON z.game_id = b.game_id AND z.uid = b.uid AND z.t = x.s + 3 AND x.s + 3 < b.s
),
mrp0 AS (
    SELECT b.game_id, b.pid, b.uid, 'c' AS k, b.s5 AS s, b.eteam FROM mrb b
    UNION ALL SELECT b.game_id, b.pid, b.uid, 'd', x.s, b.eteam FROM mrb b JOIN mrd d ON d.game_id = b.game_id AND d.pid = b.pid AND d.uid = b.uid AND d.draw_t IS NOT NULL
        JOIN mrx x ON x.game_id = b.game_id AND x.pid = b.pid AND x.ot = d.draw_t
),
mrp AS MATERIALIZED (
    SELECT q.game_id, q.pid, q.uid, q.k, count(*) AS w_in,
        coalesce(sum(c1.x IS NOT NULL AND sqrt((c0.x - m.x) * (c0.x - m.x) + (c0.y - m.y) * (c0.y - m.y)) - sqrt((c1.x - m.x) * (c1.x - m.x) + (c1.y - m.y) * (c1.y - m.y)) >= 150), 0) AS w_pull
    FROM mrp0 q
        CROSS JOIN rs_hero m ON m.game_id = q.game_id AND m.pid = q.pid AND m.t = q.s + 0
        CROSS JOIN unit_pos c0 INDEXED BY unit_pos_t ON c0.game_id = q.game_id AND c0.t = q.s + 0
        CROSS JOIN rp_unit u ON u.game_id = c0.game_id AND u.uid = c0.uid AND u.team = q.eteam AND u.kind = 'lane'
        LEFT JOIN unit_pos c1 ON c1.game_id = q.game_id AND c1.uid = c0.uid AND c1.t = q.s + 3
    WHERE (c0.x - m.x) * (c0.x - m.x) + (c0.y - m.y) * (c0.y - m.y) <= coalesce(:aggro, 500) * coalesce(:aggro, 500)
    GROUP BY q.game_id, q.pid, q.uid, q.k
),
mrs AS MATERIALIZED (
    SELECT DISTINCT b.game_id, b.pid, b.eteam, b.s - o.k AS s FROM mrb b CROSS JOIN (SELECT 2 AS k UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8) o
),
mrw AS MATERIALIZED (
    SELECT w.game_id, w.pid, w.s, count(*) AS n_in, coalesce(sum(c1.x IS NOT NULL AND cp.x IS NOT NULL
        AND sqrt((cp.x - m.x) * (cp.x - m.x) + (cp.y - m.y) * (cp.y - m.y)) - sqrt((c0.x - m.x) * (c0.x - m.x) + (c0.y - m.y) * (c0.y - m.y)) <= 50
        AND sqrt((c0.x - m.x) * (c0.x - m.x) + (c0.y - m.y) * (c0.y - m.y)) - sqrt((c1.x - m.x) * (c1.x - m.x) + (c1.y - m.y) * (c1.y - m.y)) >= 150), 0) AS n_pull
    FROM mrs w
        CROSS JOIN rs_hero m ON m.game_id = w.game_id AND m.pid = w.pid AND m.t = w.s
        CROSS JOIN unit_pos c0 INDEXED BY unit_pos_t ON c0.game_id = w.game_id AND c0.t = w.s
        CROSS JOIN rp_unit u ON u.game_id = c0.game_id AND u.uid = c0.uid AND u.team = w.eteam AND u.kind = 'lane'
        LEFT JOIN unit_pos c1 ON c1.game_id = w.game_id AND c1.uid = c0.uid AND c1.t = w.s + 2
        LEFT JOIN unit_pos cp ON cp.game_id = w.game_id AND cp.uid = c0.uid AND cp.t = w.s - 2
    WHERE (c0.x - m.x) * (c0.x - m.x) + (c0.y - m.y) * (c0.y - m.y) <= coalesce(:aggro, 500) * coalesce(:aggro, 500)
    GROUP BY w.game_id, w.pid, w.s
),
mri AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.uid, max(w.n_pull) AS inf_n, min(CASE WHEN w.n_pull >= 2 THEN w.s END) AS inf_s
    FROM mrb b JOIN mrw w ON w.game_id = b.game_id AND w.pid = b.pid AND w.s BETWEEN b.s - 8 AND b.s - 2
    GROUP BY b.game_id, b.pid, b.uid
),
mr AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.arm, b.hero, b.ranged, b.ehero, b.eranged, b.uid, b.td, CAST(b.td / 60 AS INT) AS minute, b.who, b.clean, b.chance,
        coalesce(k.link, 'lh') AS out, k.cause, k.detail,
        cs5.t IS NOT NULL AS clean5,
        f5.d AS d_5, f5.d - (b.rg + 98) AS def_5, f5.cbf AS cbf_5, f5.cpm AS cpm_5, f5.own_f AS own_f_5, f5.en_f AS en_f_5, f5.ec500 AS ec500_5, f5.ne_d AS ne_d_5, f5.emd AS emd_5,
        f5.emd IS NOT NULL AND f5.emd <= b.erg + 100 AS ehit_5, f5.hp AS hp_5, f5.ehp AS ehp_5,
        f2.d AS d_2, f2.d - (b.rg + 98) AS def_2, f2.cbf AS cbf_2, f2.cpm AS cpm_2, f2.own_f AS own_f_2, f2.en_f AS en_f_2, f2.ec500 AS ec500_2, f2.ne_d AS ne_d_2, f2.emd AS emd_2,
        f2.emd IS NOT NULL AND f2.emd <= b.erg + 100 AS ehit_2, f2.hp AS hp_2, f2.ehp AS ehp_2,
        c.def_l, c.mid_adv, c.cr_adv,
        CASE WHEN c.d5 IS NULL OR c.def_l IS NULL THEN NULL WHEN c.def5 <= 0 THEN 'already' WHEN c.def_l > 0 THEN 'not_closed'
            WHEN c.mid_adv > 100 AND c.cr_adv > 100 THEN 'both' WHEN c.mid_adv > 100 THEN 'mid_walked' WHEN c.cr_adv > 100 THEN 'creep_came'
            WHEN c.mid_adv >= c.cr_adv THEN 'mid_walked' ELSE 'creep_came' END AS close,
        CASE WHEN b.arm <> 'pro' THEN NULL WHEN d.draw_t IS NULL THEN 0 ELSE 1 END AS draw, b.td - d.draw_t AS draw_dt, d.draw_n, d.intr_n, d.ao_n, d.ord_n, d.canc_n, CASE WHEN b.arm <> 'pro' THEN NULL WHEN d.draw_t IS NOT NULL THEN 'cancel' WHEN d.ao_n > 0 THEN 'order' ELSE 'none' END AS ordk,
        r.draw_nc, r.draw_swung, r.draw_cd, r.draw_tdef, r.draw_cn, r.draw_tp, r.cr_resp,
        coalesce(pc.w_in, 0) AS w_in, coalesce(pc.w_pull, 0) AS w_pull, pd.w_in AS dw_in, pd.w_pull AS dw_pull,
        coalesce(i.inf_n, 0) AS inf_n, coalesce(i.inf_n, 0) >= 2 AS inf, b.s - i.inf_s AS inf_dt,
        ma.c_dmg_in - m2.c_dmg_in AS dmg_in3, ma.c_dmg_out - m2.c_dmg_out AS dmg_out3, ma.c_dmg_creep - m2.c_dmg_creep AS creep3, ma.c_deaths - m2.c_deaths AS deaths3,
        (SELECT h.inf FROM unit_hit h WHERE h.game_id = b.game_id AND h.t BETWEEN b.td - 0.15 AND b.td + 0.05 AND h.ak = 'hero' AND h.ap = b.pid AND h.tk = 'lane' AND h.tn = b.name ORDER BY (h.inf IS NULL OR h.inf = '') DESC, h.t DESC LIMIT 1) AS kinf,
        CASE WHEN f5.d IS NULL THEN NULL ELSE f5.d - sqrt((f5.mx - coalesce(f2.cx, b.x1)) * (f5.mx - coalesce(f2.cx, b.x1)) + (f5.my - coalesce(f2.cy, b.y1)) * (f5.my - coalesce(f2.cy, b.y1))) END AS cr_resp5,
        CASE WHEN cpr.x IS NULL OR f5.d IS NULL THEN NULL ELSE sqrt((cpr.x - f5.mx) * (cpr.x - f5.mx) + (cpr.y - f5.my) * (cpr.y - f5.my)) - f5.d END AS cr_pre,
        mb2.c_lh + mb2.c_dn - m0.c_lh - m0.c_dn AS ld10, eb2.c_lh + eb2.c_dn - e0.c_lh - e0.c_dn AS eld10
    FROM mrb b
        LEFT JOIN mm k ON k.game_id = b.game_id AND k.pid = b.pid AND k.uid = b.uid
        LEFT JOIN cs cs5 ON cs5.game_id = b.game_id AND cs5.t = b.s5
        LEFT JOIN mrf f5 ON f5.game_id = b.game_id AND f5.pid = b.pid AND f5.uid = b.uid AND f5.k = 5
        LEFT JOIN mrf f2 ON f2.game_id = b.game_id AND f2.pid = b.pid AND f2.uid = b.uid AND f2.k = 2
        LEFT JOIN unit_pos cpr ON cpr.game_id = b.game_id AND cpr.uid = b.uid AND cpr.t = b.s5 - 3
        LEFT JOIN mrc c ON c.game_id = b.game_id AND c.pid = b.pid AND c.uid = b.uid
        LEFT JOIN mrd d ON d.game_id = b.game_id AND d.pid = b.pid AND d.uid = b.uid
        LEFT JOIN mrr r ON r.game_id = b.game_id AND r.pid = b.pid AND r.uid = b.uid
        LEFT JOIN mrp pc ON pc.game_id = b.game_id AND pc.pid = b.pid AND pc.uid = b.uid AND pc.k = 'c'
        LEFT JOIN mrp pd ON pd.game_id = b.game_id AND pd.pid = b.pid AND pd.uid = b.uid AND pd.k = 'd'
        LEFT JOIN mri i ON i.game_id = b.game_id AND i.pid = b.pid AND i.uid = b.uid
        LEFT JOIN rs_hero m2 ON m2.game_id = b.game_id AND m2.pid = b.pid AND m2.t = b.s2
        LEFT JOIN rs_hero ma ON ma.game_id = b.game_id AND ma.pid = b.pid AND ma.t = b.s + 3
        LEFT JOIN rs_hero m0 ON m0.game_id = b.game_id AND m0.pid = b.pid AND m0.t = b.s + 0
        LEFT JOIN rs_hero mb2 ON mb2.game_id = b.game_id AND mb2.pid = b.pid AND mb2.t = b.s + 10
        LEFT JOIN rs_hero e0 ON e0.game_id = b.game_id AND e0.pid = b.epid AND e0.t = b.s + 0
        LEFT JOIN rs_hero eb2 ON eb2.game_id = b.game_id AND eb2.pid = b.epid AND eb2.t = b.s + 10
),
