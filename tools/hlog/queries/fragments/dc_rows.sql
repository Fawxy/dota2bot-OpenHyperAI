-- Fragment (`-- include: dc_rows`, after replay_heroes and mid_window; params arm, pid, game, like): @mid_deny_contest's moments, one row per (mid, own mid-lane creep) in dr.
-- Moment: in a clean 1v1 second s before 600 s, an own mid-lane creep that dies before 600 s stands at deny HP (unit_pos hp * 2 <= rp_unit maxhp, the game's rule: at or under half), the
-- enemy mid is within the mid's base attack range + 100 and visible to the mid's team (hero_pos v2 for Radiant, v3 for Dire), and the mid is within its base range + 300 of the creep
-- (rs_hero positions; the creep's by unit_pos at s). The moment starts at the first such second (t0 = s, whole-second resolution) and ends at the creep's death td. `strict`: s is also the
-- first second the creep stood at deny HP (the conditions held when it came to deny HP).
-- te: the end of the read, min(td, s + win seconds) (param win, NULL: the creep's death); every window below runs from s to te.
-- Choice, from what happened (every arm; `choice`): the mid's released swings in [s, te + 0.05] (hero_pos `lat`, the release time, see lt_race), each given a target. When the hero's attack hit
-- (unit_hit, no inflictor, from 0.05 s before the release to 1.2 s after, the first) is found the hit's target decides: the enemy mid (hero), or a lane creep of the moment creep's team
-- when the swing faced the creep within 45 degrees and the creep's HP trace (creep_hp) shows a drop of 5 or more at that tick, or the trace does not cover the time (creep); else other. With no hit
-- found the facing decides (yaw within 25 degrees of the direction and within the hero's base range + 300, at the sample that first shows the release; the smaller error when both; `amb_sw`
-- counts those swings). m_cr_t and m_hr_t are the first swing at each; hits on the enemy mid by attack (unit_hit, no inflictor, in [s, te + 0.1]) are `hit_h`, by a spell or other inflictor
-- `spell_h` (not part of the label). deny_other_sw: swings that hit another own creep (a deny of a different creep). deny: a swing at the creep and nothing at the hero;
-- punish: a swing at the hero or a hit on it, none at the creep; both_deny_first or both_punish_first by the first swing's time (the first hit's when only a hit shows the punish);
-- lasthit: neither, and the mid last-hit an enemy lane creep in the window (rp_unit by_kind hero, by_pid); neither. `deny_got`: the creep died to this mid's deny (by_kind deny, by_pid).
-- Choice, from orders (pro; `choice_ord`): hero_order type 4 by the mid in [s, te]: on the creep (tu its uid; o_deny), on the enemy mid (tp; o_hero), on an enemy lane creep (o_creep); labelled the
-- same way, lasthit when only enemy creeps were ordered. `cancel`: the first order on the hero: landed (a hit on it within 1.5 s, before any move or stop), move (a type 1 or 21 order within 1.5 s
-- first), retarget (another type 4 order first), other. `standing`: the last move, attack or attack-move order in the 3 s before s (hero, deny, creep, other_attack, move, amove); NULL none. choice_ord counts a standing hero, deny or creep order as given at s (it is still in force); `cancel` reads only orders given in the window. dur: td - s.
-- The enemy mid's side: e_cr_t (its first swing at our creep, by the same facing rule), e_hr_t (at our mid), e_got (it last-hit the creep), e_hit (its hits on our mid), e_ord (its order on the creep: pro).
-- State at s: edge (base range minus the enemy's), hp_m, hp_e, mana_m, mana_e, d_mm (the mids' distance), ec500, ac500, d_cm (the mid to the creep), chp (creep HP), hits_left (chp in the mid's median
-- hit on enemy lane creeps, hd, over the game), one_hit (chp <= hd), comp (an enemy lane creep at HP <= hd within base range + 98 of the mid: `comp_n`), esw (the enemy mid mid-swing: hero_pos
-- act 1503 or its hit on a lane creep in [s - 0.6, s]) and esw_at (our_creep, own_creep, hero, unseen from its hits then), aggro_ord_s (pro: s minus the last attack order on the enemy mid in 20 s
-- before s) and aggro_hit_s (every arm: s minus the last attack hit on it in 20 s; an order that does not become a hit is not seen in the second).
-- Price: for the mid (m5_*, m30_*) and the enemy mid (e5_*, e30_*), rs_hero's running totals at s + 5 and s + 30 minus at s: dealt (c_dmg_out), taken (c_dmg_in), creep (c_dmg_creep), lh, dn, gold, xp.
-- Ends with a comma.
dch AS MATERIALIZED (
    SELECT game_id, pid, avg(dmg) AS hd FROM (
        SELECT u.game_id, u.ap AS pid, u.dmg, row_number() OVER (PARTITION BY u.game_id, u.ap ORDER BY u.dmg) AS rn, count(*) OVER (PARTITION BY u.game_id, u.ap) AS n
        FROM mp m CROSS JOIN unit_hit u ON u.game_id = m.game_id
        WHERE u.t < 600 AND u.ap = m.pid AND u.ak = 'hero' AND u.tk = 'lane' AND u.tt = m.eteam AND (u.inf IS NULL OR u.inf = '')
            AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) AND (:pid IS NULL OR m.pid = :pid)
    ) WHERE rn IN ((n + 1) / 2, (n + 2) / 2) GROUP BY game_id, pid
),
dcc AS MATERIALIZED (
    SELECT m.game_id, m.pid, m.epid, m.arm, m.hero, m.ehero, m.team, m.eteam, m.rg, m.erg, m.ranged, m.eranged,
        u.uid, u.name, u.type, u.t1 AS td, u.maxhp, u.by_kind, u.by_pid, u.x1, u.y1, p.t AS s, p.hp AS chp, p.x AS cx, p.y AS cy
    FROM mp m CROSS JOIN rp_unit u ON u.game_id = m.game_id AND u.team = m.team
        CROSS JOIN unit_pos p ON p.game_id = u.game_id AND p.uid = u.uid
    WHERE u.kind = 'lane' AND u.lane = 'mid' AND u.end = 'death' AND u.t1 < 600 AND p.t < u.t1 AND p.hp * 2 <= u.maxhp
        AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || m.arm || ',') > 0) AND (:pid IS NULL OR m.pid = :pid)
),
dcf AS MATERIALIZED (SELECT game_id, pid, uid, min(s) AS s_first FROM dcc GROUP BY game_id, pid, uid),
dcn AS MATERIALIZED (
    SELECT c.*, me.x AS mx, me.y AS my, en.x AS ex, en.y AS ey, me.hp * 1.0 / me.mhp AS hp_m, en.hp * 1.0 / en.mhp AS hp_e, me.ec500, me.ac500,
        sqrt((me.x - en.x) * (me.x - en.x) + (me.y - en.y) * (me.y - en.y)) AS d_mm, sqrt((me.x - c.cx) * (me.x - c.cx) + (me.y - c.cy) * (me.y - c.cy)) AS d_cm
    FROM dcc c CROSS JOIN cs ON cs.game_id = c.game_id AND cs.t = c.s
        CROSS JOIN rs_hero me ON me.game_id = c.game_id AND me.pid = c.pid AND me.t = c.s
        CROSS JOIN rs_hero en ON en.game_id = c.game_id AND en.pid = c.epid AND en.t = c.s
    WHERE (me.x - en.x) * (me.x - en.x) + (me.y - en.y) * (me.y - en.y) <= (c.rg + 100) * (c.rg + 100)
        AND (me.x - c.cx) * (me.x - c.cx) + (me.y - c.cy) * (me.y - c.cy) <= (c.rg + 300) * (c.rg + 300)
        AND (SELECT CASE WHEN c.team = 2 THEN v2 ELSE v3 END FROM hero_pos WHERE game_id = c.game_id AND pid = c.epid AND t >= c.s - 0.01 AND t < c.s + 0.5 ORDER BY t LIMIT 1) = 1
),
dm AS MATERIALIZED (
    SELECT n.*, n.s = f.s_first AS strict, h.hd, min(n.td, n.s + coalesce(:win, 1e9)) AS te
    FROM (SELECT n.*, row_number() OVER (PARTITION BY game_id, pid, uid ORDER BY s) AS rn FROM dcn n) n
        JOIN dcf f ON f.game_id = n.game_id AND f.pid = n.pid AND f.uid = n.uid
        LEFT JOIN dch h ON h.game_id = n.game_id AND h.pid = n.pid
    WHERE n.rn = 1
),
dcw0 AS MATERIALIZED (
    SELECT m.game_id, m.pid, m.uid, r.role, CASE r.role WHEN 'm' THEN m.pid ELSE m.epid END AS hp, CASE r.role WHEN 'm' THEN m.epid ELSE m.pid END AS op,
        CASE r.role WHEN 'm' THEN m.rg ELSE m.erg END AS rng, m.td, m.te, m.team AS ct, m.x1, m.y1, p.lat, min(p.t) AS ts
    FROM dm m CROSS JOIN (SELECT 'm' AS role UNION ALL SELECT 'e') r
        CROSS JOIN hero_pos p ON p.game_id = m.game_id AND p.pid = CASE r.role WHEN 'm' THEN m.pid ELSE m.epid END AND p.t BETWEEN m.s AND m.te + 0.3
    WHERE p.lat BETWEEN m.s AND m.te + 0.05
    GROUP BY m.game_id, m.pid, m.uid, r.role, p.lat
),
dcw AS MATERIALIZED (
    SELECT g.*, abs(dd - 360 * round(dd / 360)) AS err_c, sqrt(dx * dx + dy * dy) AS d_c, abs(de - 360 * round(de / 360)) AS err_o, sqrt(ox * ox + oy * oy) AS d_o,
        (SELECT u.tk || ':' || coalesce(u.tt, '') || ':' || coalesce(u.tp, '') FROM unit_hit u WHERE u.game_id = g.game_id AND u.t BETWEEN g.lat - 0.05 AND g.lat + 1.2
            AND u.ak = 'hero' AND u.ap = g.hp AND (u.inf IS NULL OR u.inf = '') ORDER BY u.t LIMIT 1) AS ht,
        (SELECT u.t FROM unit_hit u WHERE u.game_id = g.game_id AND u.t BETWEEN g.lat - 0.05 AND g.lat + 1.2
            AND u.ak = 'hero' AND u.ap = g.hp AND (u.inf IS NULL OR u.inf = '') ORDER BY u.t LIMIT 1) AS ht_t
    FROM (
        SELECT g.*, h.yaw - degrees(atan2(g.cy - h.y, g.cx - h.x)) AS dd, g.cx - h.x AS dx, g.cy - h.y AS dy,
            h.yaw - degrees(atan2(o.y - h.y, o.x - h.x)) AS de, o.x - h.x AS ox, o.y - h.y AS oy
        FROM (
            SELECT w.*, coalesce(a0.x, w.x1) + (coalesce(a1.x, w.x1) - coalesce(a0.x, w.x1)) * coalesce(min(1.0, (w.ts - CAST(w.ts AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN w.td ELSE CAST(w.ts AS INT) + 1 END - CAST(w.ts AS INT), 0)), 1.0) AS cx,
                coalesce(a0.y, w.y1) + (coalesce(a1.y, w.y1) - coalesce(a0.y, w.y1)) * coalesce(min(1.0, (w.ts - CAST(w.ts AS INT)) / nullif(CASE WHEN a1.x IS NULL THEN w.td ELSE CAST(w.ts AS INT) + 1 END - CAST(w.ts AS INT), 0)), 1.0) AS cy
            FROM dcw0 w
                LEFT JOIN unit_pos a0 ON a0.game_id = w.game_id AND a0.uid = w.uid AND a0.t = CAST(w.ts AS INT)
                LEFT JOIN unit_pos a1 ON a1.game_id = w.game_id AND a1.uid = w.uid AND a1.t = CAST(w.ts AS INT) + 1
        ) g
            JOIN hero_pos h ON h.game_id = g.game_id AND h.pid = g.hp AND h.t = g.ts
            LEFT JOIN hero_pos o ON o.game_id = g.game_id AND o.pid = g.op AND o.t = g.ts
    ) g
),
dcs AS MATERIALIZED (
    SELECT game_id, pid, uid, role, lat, ts,
        CASE WHEN ht IS NOT NULL THEN CASE WHEN ht LIKE 'hero:%:' || op THEN 'hero'
                WHEN ht = 'lane:' || ct || ':' AND err_c <= 45 AND (
                    NOT EXISTS (SELECT 1 FROM creep_hp a WHERE a.game_id = dcw.game_id AND a.uid = dcw.uid AND a.t BETWEEN ht_t - 2 AND ht_t + 2)
                    OR EXISTS (SELECT 1 FROM creep_hp a WHERE a.game_id = dcw.game_id AND a.uid = dcw.uid AND a.t BETWEEN ht_t - 0.05 AND ht_t + 0.15
                        AND a.hp <= coalesce((SELECT b.hp FROM creep_hp b WHERE b.game_id = a.game_id AND b.uid = a.uid AND b.t < a.t ORDER BY b.t DESC LIMIT 1), 1e9) - 5)) THEN 'creep'
                ELSE 'other' END
            WHEN err_c <= 25 AND d_c <= rng + 300 AND (err_o IS NULL OR err_o > 25 OR d_o > rng + 300 OR err_c <= err_o) THEN 'creep'
            WHEN err_o <= 25 AND d_o <= rng + 300 THEN 'hero' ELSE 'other' END AS tgt,
        ht, ct,
        ht IS NULL AS nohit,
        ht IS NULL AND err_c <= 25 AND d_c <= rng + 300 AND err_o <= 25 AND d_o <= rng + 300 AS amb
    FROM dcw
),
dcg AS MATERIALIZED (
    SELECT game_id, pid, uid, min(CASE WHEN role = 'm' AND tgt = 'creep' THEN lat END) AS m_cr_t, min(CASE WHEN role = 'm' AND tgt = 'hero' THEN lat END) AS m_hr_t,
        min(CASE WHEN role = 'e' AND tgt = 'creep' THEN lat END) AS e_cr_t, min(CASE WHEN role = 'e' AND tgt = 'hero' THEN lat END) AS e_hr_t,
        sum(role = 'm' AND amb) AS amb_sw, sum(role = 'm' AND tgt = 'other') AS other_sw, sum(role = 'm' AND tgt = 'other' AND ht = 'lane:' || ct || ':') AS deny_other_sw
    FROM dcs GROUP BY game_id, pid, uid
),
dck AS MATERIALIZED (
    SELECT game_id, uid, team, by_pid, t1 FROM rp_unit
    WHERE kind = 'lane' AND end = 'death' AND by_kind = 'hero' AND t1 < 650 AND game_id IN (SELECT game_id FROM mp)
),
dco AS MATERIALIZED (
    SELECT m.game_id, m.pid, m.uid,
        (SELECT min(o.t) FROM hero_order o WHERE o.game_id = m.game_id AND o.pid = m.pid AND o.type = 4 AND o.tu = m.uid AND o.t BETWEEN m.s AND m.te) AS o_deny,
        (SELECT min(o.t) FROM hero_order o WHERE o.game_id = m.game_id AND o.pid = m.pid AND o.type = 4 AND o.tp = m.epid AND o.t BETWEEN m.s AND m.te) AS o_hero,
        (SELECT min(o.t) FROM hero_order o JOIN rp_unit c ON c.game_id = o.game_id AND c.uid = o.tu
            WHERE o.game_id = m.game_id AND o.pid = m.pid AND o.type = 4 AND o.t BETWEEN m.s AND m.te AND c.team = m.eteam AND c.kind = 'lane') AS o_creep,
        (SELECT min(o.t) FROM hero_order o WHERE o.game_id = m.game_id AND o.pid = m.epid AND o.type = 4 AND o.tu = m.uid AND o.t BETWEEN m.s AND m.te) AS e_ord,
        (SELECT max(o.t) FROM hero_order o WHERE o.game_id = m.game_id AND o.pid = m.pid AND o.type = 4 AND o.tp = m.epid AND o.t >= m.s - 20 AND o.t < m.s) AS ag_t,
        (SELECT CASE WHEN o.type = 4 THEN CASE WHEN o.tp = m.epid THEN 'hero' WHEN o.tu = m.uid THEN 'deny'
                    WHEN EXISTS (SELECT 1 FROM rp_unit c WHERE c.game_id = o.game_id AND c.uid = o.tu AND c.team = m.eteam AND c.kind = 'lane') THEN 'creep' ELSE 'other_attack' END
                WHEN o.type = 3 THEN 'amove' ELSE 'move' END
            FROM hero_order o WHERE o.game_id = m.game_id AND o.pid = m.pid AND o.type IN (1, 3, 4, 21) AND o.t >= m.s - 3 AND o.t < m.s ORDER BY o.t DESC LIMIT 1) AS standing
    FROM dm m WHERE m.arm = 'pro'
),
dcx AS MATERIALIZED (
    SELECT o.*,
        (SELECT min(t) FROM unit_hit u WHERE u.game_id = o.game_id AND u.t BETWEEN o.o_hero AND o.o_hero + 1.5 AND u.ak = 'hero' AND u.ap = o.pid AND u.tk = 'hero' AND u.tp = o.epid AND (u.inf IS NULL OR u.inf = '')) AS fh_t,
        (SELECT min(t) FROM hero_order x WHERE x.game_id = o.game_id AND x.pid = o.pid AND x.type IN (1, 21) AND x.t > o.o_hero AND x.t <= o.o_hero + 1.5) AS cn_t,
        (SELECT min(t) FROM hero_order x WHERE x.game_id = o.game_id AND x.pid = o.pid AND x.type = 4 AND (x.tp IS NOT o.epid) AND x.t > o.o_hero AND x.t <= o.o_hero + 1.5) AS rt_t
    FROM (SELECT d.*, m.epid, m.eteam FROM dco d JOIN dm m ON m.game_id = d.game_id AND m.pid = d.pid AND m.uid = d.uid) o
),
dr AS MATERIALIZED (
    SELECT m.game_id, m.pid, m.epid, m.arm, m.hero, m.ehero, m.team, m.uid, m.type, m.s, m.td, m.te, m.strict, m.rg, m.erg, m.ranged, m.eranged, m.chp, m.maxhp, m.hd,
        g.m_cr_t, g.m_hr_t, g.e_cr_t, g.e_hr_t, g.amb_sw, g.other_sw, g.deny_other_sw,
        (SELECT count(*) FROM unit_hit u WHERE u.game_id = m.game_id AND u.t BETWEEN m.s AND m.te + 0.1 AND u.ak = 'hero' AND u.ap = m.pid AND u.tk = 'hero' AND u.tp = m.epid AND (u.inf IS NULL OR u.inf = '')) AS hit_h,
        (SELECT min(u.t) FROM unit_hit u WHERE u.game_id = m.game_id AND u.t BETWEEN m.s AND m.te + 0.1 AND u.ak = 'hero' AND u.ap = m.pid AND u.tk = 'hero' AND u.tp = m.epid AND (u.inf IS NULL OR u.inf = '')) AS hit_h_t,
        (SELECT count(*) FROM unit_hit u WHERE u.game_id = m.game_id AND u.t BETWEEN m.s AND m.te + 0.1 AND u.ak = 'hero' AND u.ap = m.epid AND u.tk = 'hero' AND u.tp = m.pid AND (u.inf IS NULL OR u.inf = '')) AS e_hit,
        EXISTS (SELECT 1 FROM hero_cast c WHERE c.game_id = m.game_id AND c.pid = m.pid AND c.tp = m.epid AND c.t BETWEEN m.s AND m.te + 0.1) AS cast_h,
        (SELECT count(*) FROM unit_hit u WHERE u.game_id = m.game_id AND u.t BETWEEN m.s AND m.te + 0.1 AND u.ak = 'hero' AND u.ap = m.pid AND u.tk = 'hero' AND u.tp = m.epid AND u.inf IS NOT NULL AND u.inf <> '') AS spell_h,
        EXISTS (SELECT 1 FROM dck k WHERE k.game_id = m.game_id AND k.team = m.eteam AND k.by_pid = m.pid AND k.t1 BETWEEN m.s AND m.te + 0.1) AS lh_enemy,
        CASE WHEN m.by_kind = 'deny' AND m.by_pid = m.pid THEN 'deny_mid' WHEN m.by_kind = 'deny' THEN 'deny_ally' WHEN m.by_kind = 'hero' AND m.by_pid = m.epid THEN 'enemy_lh'
            WHEN m.by_kind = 'hero' THEN 'enemy_hero_other' ELSE coalesce(m.by_kind, 'other') END AS fate,
        m.by_kind = 'deny' AND m.by_pid = m.pid AS deny_got, m.by_kind = 'hero' AND m.by_pid = m.epid AS e_got,
        m.rg - m.erg AS edge, m.hp_m, m.hp_e, m.d_mm, m.d_cm, m.ec500, m.ac500,
        (SELECT mana * 1.0 / maxmana FROM hero_pos WHERE game_id = m.game_id AND pid = m.pid AND t >= m.s - 0.01 AND t < m.s + 0.5 ORDER BY t LIMIT 1) AS mana_m,
        (SELECT mana * 1.0 / maxmana FROM hero_pos WHERE game_id = m.game_id AND pid = m.epid AND t >= m.s - 0.01 AND t < m.s + 0.5 ORDER BY t LIMIT 1) AS mana_e,
        m.chp * 1.0 / m.hd AS hits_left, m.chp <= m.hd AS one_hit,
        (SELECT count(*) FROM unit_pos q JOIN rp_unit u2 ON u2.game_id = q.game_id AND u2.uid = q.uid
            WHERE q.game_id = m.game_id AND q.t = m.s AND u2.team = m.eteam AND u2.kind = 'lane' AND q.hp > 0 AND q.hp <= m.hd
                AND (q.x - m.mx) * (q.x - m.mx) + (q.y - m.my) * (q.y - m.my) <= (m.rg + 98) * (m.rg + 98)) AS comp_n,
        EXISTS (SELECT 1 FROM hero_pos p WHERE p.game_id = m.game_id AND p.pid = m.epid AND p.t >= m.s - 0.6 AND p.t <= m.s AND p.act = 1503)
            OR EXISTS (SELECT 1 FROM unit_hit u WHERE u.game_id = m.game_id AND u.t >= m.s - 0.6 AND u.t <= m.s AND u.ak = 'hero' AND u.ap = m.epid AND u.tk = 'lane' AND (u.inf IS NULL OR u.inf = '')) AS esw,
        (SELECT CASE u.tk WHEN 'hero' THEN 'hero' WHEN 'lane' THEN CASE WHEN u.tt = m.team THEN 'our_creep' ELSE 'own_creep' END ELSE 'other' END
            FROM unit_hit u WHERE u.game_id = m.game_id AND u.t >= m.s - 0.6 AND u.t <= m.s AND u.ak = 'hero' AND u.ap = m.epid AND (u.inf IS NULL OR u.inf = '') ORDER BY u.t DESC LIMIT 1) AS esw_at,
        (SELECT max(u.t) FROM unit_hit u WHERE u.game_id = m.game_id AND u.t >= m.s - 20 AND u.t < m.s AND u.ak = 'hero' AND u.ap = m.pid AND u.tk = 'hero' AND u.tp = m.epid AND (u.inf IS NULL OR u.inf = '')) AS ag_hit,
        x.o_deny, x.o_hero, x.o_creep, x.e_ord, x.ag_t, x.standing, x.fh_t, x.cn_t, x.rt_t,
        CASE WHEN x.o_hero IS NULL THEN NULL WHEN x.fh_t IS NOT NULL AND (x.cn_t IS NULL OR x.fh_t <= x.cn_t) AND (x.rt_t IS NULL OR x.fh_t <= x.rt_t) THEN 'landed'
            WHEN x.cn_t IS NOT NULL AND (x.rt_t IS NULL OR x.cn_t <= x.rt_t) THEN 'move' WHEN x.rt_t IS NOT NULL THEN 'retarget' ELSE 'other' END AS cancel
    FROM dm m
        LEFT JOIN dcg g ON g.game_id = m.game_id AND g.pid = m.pid AND g.uid = m.uid
        LEFT JOIN dcx x ON x.game_id = m.game_id AND x.pid = m.pid AND x.uid = m.uid
),
dz AS MATERIALIZED (
    SELECT r.*,
        CASE WHEN r.m_cr_t IS NOT NULL AND (r.m_hr_t IS NULL AND r.hit_h = 0) THEN 'deny' WHEN r.m_cr_t IS NULL AND (r.m_hr_t IS NOT NULL OR r.hit_h > 0) THEN 'punish'
            WHEN r.m_cr_t IS NOT NULL THEN CASE WHEN r.m_cr_t <= coalesce(r.m_hr_t, r.hit_h_t) THEN 'both_deny_first' ELSE 'both_punish_first' END
            WHEN r.lh_enemy THEN 'lasthit' ELSE 'neither' END AS choice,
        CASE WHEN r.arm <> 'pro' THEN NULL WHEN d_e IS NOT NULL AND h_e IS NULL THEN 'deny' WHEN d_e IS NULL AND h_e IS NOT NULL THEN 'punish'
            WHEN d_e IS NOT NULL THEN CASE WHEN d_e <= h_e THEN 'both_deny_first' ELSE 'both_punish_first' END
            WHEN c_e IS NOT NULL THEN 'lasthit' ELSE 'neither' END AS choice_ord,
        CASE WHEN r.edge > 100 THEN 'over100' WHEN r.edge >= -100 THEN 'within100' ELSE 'under-100' END AS edge_band,
        r.comp_n > 0 AS comp,
        r.s - r.ag_t AS aggro_ord_s, r.s - r.ag_hit AS aggro_hit_s,
        m0.c_dmg_out AS a_out, m0.c_dmg_in AS a_in, m0.c_dmg_creep AS a_cr, m0.c_lh AS a_lh, m0.c_dn AS a_dn, m0.c_gold AS a_gold, m0.c_xp AS a_xp,
        e0.c_dmg_out AS b_out, e0.c_dmg_in AS b_in, e0.c_dmg_creep AS b_cr, e0.c_lh AS b_lh, e0.c_dn AS b_dn, e0.c_gold AS b_gold, e0.c_xp AS b_xp
    FROM (SELECT r.*, coalesce(r.o_deny, CASE WHEN r.standing = 'deny' THEN r.s END) AS d_e, coalesce(r.o_hero, CASE WHEN r.standing = 'hero' THEN r.s END) AS h_e,
            coalesce(r.o_creep, CASE WHEN r.standing = 'creep' THEN r.s END) AS c_e, r.td - r.s AS dur FROM dr r) r
        CROSS JOIN rs_hero m0 ON m0.game_id = r.game_id AND m0.pid = r.pid AND m0.t = r.s
        CROSS JOIN rs_hero e0 ON e0.game_id = r.game_id AND e0.pid = r.epid AND e0.t = r.s
),
dp AS MATERIALIZED (
    SELECT z.*,
        m5.c_dmg_out - z.a_out AS m5_dealt, m5.c_dmg_in - z.a_in AS m5_taken, m5.c_dmg_creep - z.a_cr AS m5_creep, m5.c_lh - z.a_lh AS m5_lh, m5.c_dn - z.a_dn AS m5_dn, m5.c_gold - z.a_gold AS m5_gold, m5.c_xp - z.a_xp AS m5_xp,
        m30.c_dmg_out - z.a_out AS m30_dealt, m30.c_dmg_in - z.a_in AS m30_taken, m30.c_dmg_creep - z.a_cr AS m30_creep, m30.c_lh - z.a_lh AS m30_lh, m30.c_dn - z.a_dn AS m30_dn, m30.c_gold - z.a_gold AS m30_gold, m30.c_xp - z.a_xp AS m30_xp,
        e5.c_dmg_out - z.b_out AS e5_dealt, e5.c_dmg_in - z.b_in AS e5_taken, e5.c_dmg_creep - z.b_cr AS e5_creep, e5.c_lh - z.b_lh AS e5_lh, e5.c_dn - z.b_dn AS e5_dn, e5.c_gold - z.b_gold AS e5_gold, e5.c_xp - z.b_xp AS e5_xp,
        e30.c_dmg_out - z.b_out AS e30_dealt, e30.c_dmg_in - z.b_in AS e30_taken, e30.c_dmg_creep - z.b_cr AS e30_creep, e30.c_lh - z.b_lh AS e30_lh, e30.c_dn - z.b_dn AS e30_dn, e30.c_gold - z.b_gold AS e30_gold, e30.c_xp - z.b_xp AS e30_xp,
        m5.t IS NULL OR e5.t IS NULL OR m30.t IS NULL OR e30.t IS NULL AS short
    FROM dz z
        LEFT JOIN rs_hero m5 ON m5.game_id = z.game_id AND m5.pid = z.pid AND m5.t = z.s + 5
        LEFT JOIN rs_hero m30 ON m30.game_id = z.game_id AND m30.pid = z.pid AND m30.t = z.s + 30
        LEFT JOIN rs_hero e5 ON e5.game_id = z.game_id AND e5.pid = z.epid AND e5.t = z.s + 5
        LEFT JOIN rs_hero e30 ON e30.game_id = z.game_id AND e30.pid = z.epid AND e30.t = z.s + 30
),
