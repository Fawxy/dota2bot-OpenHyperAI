-- Each start of one of our rows, real or would-be, with the hero's situation at it and what followed (master
-- docs/proposals/2026-12-02-what-a-row-takes.md s4 item 3): one row per start. Real starts show what the row got; shadow
-- starts show what stock did with the hero in the same situation.
-- A start, by `src`:
--   real    the decider's begin line (`ev=choice kind=decider` with `beg`), at its own time: the row is `beg`, the target
--           `btgt`, `way` the creep row's `bway`. A game whose build writes no begin lines (ckpt3, before oha-start-from)
--           takes the rows' own go lines (`src=own go=1`) instead: creep at `slot + gat` (the read that started the attempt),
--           pull, stack and rune_detour at the line's time (written at the begin)
--   shadow  a shadow line that wanted the start (`src=shadow want=1`), at the moment the row would have begun:
--             creep, aggro  `slot + wo` (the first read where arriving was possible; aggro, a deleted row, on logs before oha-aggro-delete: the first read failing no check).
--                           Never the line's own time: these lines are written when the opportunity closes
--                           (creep_offer.ts closeAll and its unlisted-creep loop). A creep shadow
--                           wants every creep the hero could reach in time; the row's go also asks its claim, kind and
--                           timing rules, so a creep shadow start too is an upper bound on the row's
--             harass        `slot`, the cycle's start: a cycle opens on the read that would begin the row (harass_row.ts)
--             pull, stack   the line's time: written at the first round the leave window opens (pull_job.ts dueSlot,
--                           stack_job.ts rowSlot), the earliest the row could begin. The row begins then unless its start
--                           check holds it (pull: a weak camp, `startBlock`; stack: `rowBlock`), which the shadow does not
--                           apply, so a shadow start here is an upper bound on the row's
--             rune_detour   the line's time (a deleted row, on logs before oha-rune-detour-delete)
--             farm_loop     the line's time: written at the slot's first read that would begin a trip (farm_loop.ts `slotOf`). A
--                           trip runs for its walk and clear, so pass `win` (a trip's median seconds), and `from`, `until` past 600
--           One per line: a creep or aggro line is one hero and creep, a harass line one cycle, a pull or stack line one slot.
-- Columns: label, batch, lineup, arm, seat_team, rep, side (test: the label's seat; opp; NULL with no seat), team, pid, pos,
-- row, src, t, tgt (`creep:<cid>`, `hero:<pid>`, `slot:<s>`, the begin's btgt), way, aim (the creep row's: `deny` on our
-- own creep, `lh` on theirs; a begin's `bway` deny, else lh; a creep line's `who` o, else lh); the situation (fragment situation:
-- hp, live, lane, home, rg, e_reach, e_d, e_near, a_near, front_d, e_front, a_front, p_n, p_live, p_d); and over
-- (t, t + :win], default 30 s:
--   hp_dealt   HP the enemy's heroes standing in the start's lane (its lane, else its home lane) lost in seconds a hero hit
--              them (view hp_loss with `hit`; whole seconds, so a creep's share of a mixed second is in it)
--   atk_s      the hero's live seconds attacking an enemy hero (hero_sec)
--   ka, ka_k   kill attempts (fragment ep_kill) begun in the window that the hero took part in, and those that killed
--   lh, dn     its last hits and denies (the game's own counters on ev_snap, the last snapshot at or before each end)
--   hp_lost, hp_lost_h   HP it lost, to anything and to heroes (hp_loss)
--   died       1 when it died in the window (fragment ep_death)
--   p_out_s    seconds a live lane partner was outnumbered (more live enemy heroes within 900 than it and its allies there)
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (the starts'
-- times, default 0 and 600); row (comma separated, default all); src (real or shadow, default both); win; and the
-- situation's reach_by, reach_buf, front_r. Fill hero_sec first (pass like, or store.fillHeroSec).
-- ensure: ev_choice(kind, src, go, want, slot, wo, gat, cid, hep, beg, btgt, bway, who)
-- ensure: ev_snap(lh, dn)
WITH gm AS MATERIALIZED (
    SELECT +g.game_id AS game_id, g.label, r.batch, r.lineup, r.arm, r.seat_team, r.rep
    FROM games g JOIN run_label r ON r.game_id = g.game_id
    WHERE g.bots > 0 AND (g.file LIKE coalesce(:like, '') OR r.batch = :batch)
        AND g.game = (SELECT max(g2.game) FROM games g2 WHERE g2.file = g.file)
),
st_par AS (SELECT coalesce(:from, 0) AS lo, coalesce(:until, 600) AS hi, coalesce(:win, 30) AS win),
st_beg AS MATERIALIZED (
    SELECT DISTINCT c.game_id FROM gm JOIN ev_choice c ON c.game_id = gm.game_id WHERE c.kind = 'decider' AND c.beg IS NOT NULL
),
st_raw AS (
    SELECT c.game_id, c.pid, c.t, 'real' AS src, c.beg AS row_, c.btgt AS tgt, c.bway AS way,
        CASE WHEN c.beg = 'creep' THEN CASE WHEN c.bway = 'deny' THEN 'deny' ELSE 'lh' END END AS aim
    FROM gm JOIN ev_choice c ON c.game_id = gm.game_id WHERE c.kind = 'decider' AND c.beg IS NOT NULL
    UNION ALL
    SELECT c.game_id, c.pid, CASE WHEN c.kind = 'creep' THEN c.slot + c.gat ELSE c.t END, 'real', c.kind,
        CASE WHEN c.kind = 'creep' THEN 'creep:' || c.cid ELSE 'slot:' || c.slot END, NULL,
        CASE WHEN c.kind = 'creep' THEN CASE WHEN c.who = 'o' THEN 'deny' ELSE 'lh' END END
    FROM gm JOIN ev_choice c ON c.game_id = gm.game_id
    WHERE c.src = 'own' AND c.go = 1 AND c.kind IN ('creep', 'pull', 'stack', 'rune_detour')
        AND c.game_id NOT IN (SELECT game_id FROM st_beg)
    UNION ALL
    SELECT c.game_id, c.pid,
        CASE WHEN c.kind IN ('creep', 'aggro') THEN c.slot + c.wo WHEN c.kind = 'harass' THEN c.slot ELSE c.t END, 'shadow', c.kind,
        CASE WHEN c.kind IN ('creep', 'aggro') THEN 'creep:' || c.cid WHEN c.kind = 'harass' THEN 'hero:' || c.hep ELSE 'slot:' || c.slot END, NULL,
        CASE WHEN c.kind = 'creep' THEN CASE WHEN c.who = 'o' THEN 'deny' ELSE 'lh' END END
    FROM gm JOIN ev_choice c ON c.game_id = gm.game_id
    WHERE c.src = 'shadow' AND c.want = 1 AND c.kind IN ('creep', 'aggro', 'harass', 'pull', 'stack', 'rune_detour', 'farm_loop')
        AND (c.kind NOT IN ('creep', 'aggro') OR c.wo IS NOT NULL)
),
st AS MATERIALIZED (
    SELECT row_number() OVER (ORDER BY r.game_id, r.pid, r.t) AS sid, r.*
    FROM st_raw r CROSS JOIN st_par p
    WHERE r.t >= p.lo AND r.t <= p.hi AND (:row IS NULL OR instr(',' || :row || ',', ',' || r.row_ || ',') > 0)
        AND (:src IS NULL OR r.src = :src)
),
sit_at AS (SELECT game_id, pid, t FROM st),
-- include: situation
ep_win AS (SELECT -1e9 AS lo, 1e9 AS hi),
-- include: ep_kill
st_s AS MATERIALIZED (
    SELECT st.*, s.sec, s.team, s.hero, s.hp, s.live, s.lane, s.home, s.rg, s.e_reach, s.e_d, s.e_near, s.a_near, s.front_d,
        s.e_front, s.a_front, s.p_n, s.p_live, s.p_d,
        CASE WHEN s.lane IN ('top', 'mid', 'bot') THEN s.lane ELSE s.home END AS wlane
    FROM st JOIN situation s ON s.game_id = st.game_id AND s.pid = st.pid AND s.t = st.t
),
st_hl AS MATERIALIZED (
    SELECT l.game_id, l.pid, v.team, v.lane, l.t, l.loss_hp, l.hit
    FROM gm CROSS JOIN hp_loss l ON l.game_id = gm.game_id
    JOIN hero_sec v ON v.game_id = l.game_id AND v.pid = l.pid AND v.sec = CAST(round(l.t) AS INTEGER)
),
w_dealt AS (
    SELECT s.sid, sum(l.loss_hp) AS hp_dealt
    FROM st_s s CROSS JOIN st_par p JOIN st_hl l ON l.game_id = s.game_id AND l.team <> s.team AND l.lane = s.wlane AND l.hit
        AND l.t > s.t AND l.t <= s.t + p.win
    GROUP BY s.sid
),
w_lost AS (
    SELECT s.sid, sum(l.loss_hp) AS hp_lost, sum(CASE WHEN l.hit THEN l.loss_hp ELSE 0 END) AS hp_lost_h
    FROM st_s s CROSS JOIN st_par p JOIN st_hl l ON l.game_id = s.game_id AND l.pid = s.pid AND l.t > s.t AND l.t <= s.t + p.win
    GROUP BY s.sid
),
w_atk AS (
    SELECT s.sid, count(*) AS atk_s
    FROM st_s s CROSS JOIN st_par p JOIN hero_sec h ON h.game_id = s.game_id AND h.pid = s.pid AND h.sec > s.sec AND h.sec <= s.sec + p.win
    WHERE h.live AND h.hits IS NOT NULL
    GROUP BY s.sid
),
st_ka AS MATERIALIZED (
    SELECT DISTINCT k.game_id, h.apid, k.tpid, k.t0, k.killed
    FROM ep_kill k JOIN ep_hit h ON h.game_id = k.game_id AND h.team = k.team AND h.tpid = k.tpid AND h.sec BETWEEN k.t0 AND k.t1
),
w_ka AS (
    SELECT s.sid, count(*) AS ka, sum(k.killed) AS ka_k
    FROM st_s s CROSS JOIN st_par p JOIN st_ka k ON k.game_id = s.game_id AND k.apid = s.pid AND k.t0 > s.t AND k.t0 <= s.t + p.win
    GROUP BY s.sid
),
w_died AS (
    SELECT s.sid, 1 AS died
    FROM st_s s CROSS JOIN st_par p JOIN ep_death d ON d.game_id = s.game_id AND d.pid = s.pid AND d.t > s.t AND d.t <= s.t + p.win
    GROUP BY s.sid
),
w_pout AS (
    SELECT s.sid, count(*) AS p_out_s
    FROM st_s s CROSS JOIN st_par p
    JOIN sit_home ph ON ph.game_id = s.game_id AND ph.home = s.home AND ph.pid <> s.pid AND (ph.pid < 5) = (s.pid < 5)
    JOIN hero_sec h ON h.game_id = s.game_id AND h.pid = ph.pid AND h.sec > s.sec AND h.sec <= s.sec + p.win
    WHERE h.live AND h.en900 > h.al900 + 1
    GROUP BY s.sid
)
SELECT gm.label, gm.batch, gm.lineup, gm.arm, gm.seat_team, gm.rep,
    CASE WHEN gm.seat_team IS NULL THEN NULL WHEN s.team = gm.seat_team THEN 'test' ELSE 'opp' END AS side,
    s.team, s.pid, lp.pos, s.row_ AS "row", s.src, round(s.t, 1) AS t, s.tgt, s.way, s.aim,
    s.hp, s.live, s.lane, s.home, s.rg, s.e_reach, s.e_d, s.e_near, s.a_near, s.front_d, s.e_front, s.a_front, s.p_n, s.p_live, s.p_d,
    coalesce(wd.hp_dealt, 0) AS hp_dealt, coalesce(wa.atk_s, 0) AS atk_s, coalesce(wk.ka, 0) AS ka, coalesce(wk.ka_k, 0) AS ka_k,
    (SELECT x.lh FROM ev_snap x WHERE x.game_id = s.game_id AND x.pid = s.pid AND x.t <= s.t + p.win AND x.lh IS NOT NULL ORDER BY x.t DESC LIMIT 1)
        - (SELECT x.lh FROM ev_snap x WHERE x.game_id = s.game_id AND x.pid = s.pid AND x.t <= s.t AND x.lh IS NOT NULL ORDER BY x.t DESC LIMIT 1) AS lh,
    (SELECT x.dn FROM ev_snap x WHERE x.game_id = s.game_id AND x.pid = s.pid AND x.t <= s.t + p.win AND x.dn IS NOT NULL ORDER BY x.t DESC LIMIT 1)
        - (SELECT x.dn FROM ev_snap x WHERE x.game_id = s.game_id AND x.pid = s.pid AND x.t <= s.t AND x.dn IS NOT NULL ORDER BY x.t DESC LIMIT 1) AS dn,
    coalesce(wl.hp_lost, 0) AS hp_lost, coalesce(wl.hp_lost_h, 0) AS hp_lost_h, coalesce(wx.died, 0) AS died, coalesce(wp.p_out_s, 0) AS p_out_s
FROM st_s s CROSS JOIN st_par p
JOIN gm ON gm.game_id = s.game_id
LEFT JOIN lineup lp ON lp.game_id = s.game_id AND lp.pid = s.pid
LEFT JOIN w_dealt wd ON wd.sid = s.sid
LEFT JOIN w_atk wa ON wa.sid = s.sid
LEFT JOIN w_ka wk ON wk.sid = s.sid
LEFT JOIN w_lost wl ON wl.sid = s.sid
LEFT JOIN w_died wx ON wx.sid = s.sid
LEFT JOIN w_pout wp ON wp.sid = s.sid
ORDER BY gm.label, s.pid, s.t
