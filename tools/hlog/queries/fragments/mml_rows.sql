-- Fragment (`-- include: mml_rows`; the includer defines `gm(game_id, label, seat_team, bat, sw)` first): @mid_missed_log's rows, one per (mid hero, enemy mid-lane creep that died before `until`
-- (default 600)), read from the bot logs: the replay twin @mid_missed's question asked of our own telemetry. Params: pid, arm, chance, reach, until, from, back, fwd (the last four go to creep_offer_rows).
-- Creeps: the owner team's own `unit_seen` / `unit_gone` rows of lane mid (fragment unit_life_lane: every creep its team ever saw, with its death time and place whoever was near), so the denominator
-- needs no inference. `who` (killer, from the taker's creep_death `by`, the owner's `by`, a tower flag): lh (this mid's last hit), deny, ally_hero (another hero of the mid's team), tower, creep
-- (nobody logged: a creep, or a spell nobody logged; in an unrecorded game the two are one class).
-- Mids: lineup pos 2 of each team; arm `ours` is the team of the label's seat, `stock` the other.
-- The hero's state at a moment is its snapshots (once a second) at or up to 1.5 s before and the first after, interpolated; the creep is at its death place (the log holds no creep position before the death).
--   b2 = td - 2, tl = td - 0.5 (0.9 for a hero whose base attack range, the least `ar` of its snaps, is over 320: ASSUMED lead a swing needs, as the twin), e0 = td.
--   chance: alive and within snap `ar` + 300 of the death place at td (current range; the twin uses base range and clean seconds).
-- mcid: the mid's team's own id for the creep (cmap: the taker's creep_death cid paired to it, else an offer line's owner-side match); NULL when neither exists.
-- link, as the twin: success (a swing at it in its last 2 s and another took it), take (no swing, alive within `ar` + 98 of the place at tl), position (not).
--   swing evidence: `job` (ours only: ev=job job=creep for the cid, swing ordered, `start + so`, in [td - 2, td + 0.05] with the job running into the last 2 s), `snap` (a snapshot in [td - 2, td + 0.1]
--   whose attack target `tid` is u<mcid>: once a second, so a swing that starts and ends between two snapshots is missed, both arms), `both`.
--   success cause: who (tower, deny, ally_hero, creep). take: busy (a snapshot in (tl - 1.5, tl + 0.25] shows a cast, or an attack target that is not this creep, or act 4 with no target logged (detail unseen): `detail` what) or idle.
--   position: dead (not alive at tl), away (over 1,500 from the place: `detail` base (within 2,500 of own fountain), river (|x + y| <= 900), else the snapshot's nearest lane, else elsewhere), near.
-- said (ours only; NULL for stock): none (no creep line for the cid), refused (the creep row's `go` 0: `said_why` its why, `said_lw` its lw), decider_refused (go 1 and a decider `ref` for creep:<cid>:
--   `said_why` the refusal's why, `said_lw` bfrom, the mode Valve held), begun (a decider `beg` for creep:<cid> or a job start: `said_why` the job's end why, `said_lw` the begin's bfrom), went_unbegun (go 1, neither).
-- ensure: ev_snap(pid, x, y, alive, hp, ar, tgt, tid, act, mode, ed, ln)
-- ensure: ev_choice(pid, kind, src, go, why, lw, cid, ref, beg, held, btgt, bfrom)
-- ensure: ev_job(pid, job, phase, why, cid, so, ps, k)
-- ensure: ev_bot(pid, team, pos, hero)
-- include: creep_offer_rows
mt1(team, x, y) AS (VALUES (2, -1544, -1408), (3, 524, 652)),
ml_fo(team, x, y) AS (VALUES (2, -7200, -6700), (3, 7000, 6600)),
ml_b AS MATERIALIZED (
    SELECT game_id, pid, max(team) AS team, max(pos) AS pos, max(hero) AS hero FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id, pid
),
ml_m AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.team, b.hero, gm.bat, gm.sw, CASE WHEN b.team = gm.seat_team THEN 'ours' ELSE 'stock' END AS arm,
        (SELECT min(s.ar) FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t < 600 AND s.ar IS NOT NULL) AS bar
    FROM ml_b b JOIN gm ON gm.game_id = b.game_id
    WHERE b.pos = 2 AND (:pid IS NULL OR b.pid = :pid)
        AND (:arm IS NULL OR instr(',' || :arm || ',', ',' || CASE WHEN b.team = gm.seat_team THEN 'ours' ELSE 'stock' END || ',') > 0)
),
ml_o AS MATERIALIZED (SELECT game_id, pid, team, who, cid, muid, walk FROM creep_offer_rows WHERE muid IS NOT NULL),
ml_ow AS MATERIALIZED (SELECT game_id, pid, muid, walk FROM ml_o WHERE pid IN (SELECT pid FROM ml_m)),
ml_cmap AS MATERIALIZED (
    SELECT DISTINCT game_id, team, cid, uid FROM (
        SELECT game_id, team, lcid AS cid, uid FROM creep_paid_rows WHERE whose = 'theirs' AND lcid IS NOT NULL
        UNION ALL SELECT game_id, team, cid, muid FROM ml_o WHERE who = 't'
    )
),
ml_c AS MATERIALIZED (
    SELECT m.game_id, m.pid, m.team, m.hero, m.bat, m.sw, m.arm, m.bar, u.uid, u.type, u.t1 AS td, CAST(u.t1 AS INT) AS s, u.x1, u.y1, u.by_kind, CAST(u.by_pid AS INT) AS by_pid,
        u.cd_seq IS NOT NULL AS cd, u.by_src, u.hp1,
        CASE WHEN u.by_kind = 'hero' AND CAST(u.by_pid AS INT) = m.pid THEN 'lh' WHEN u.by_kind = 'deny' THEN 'deny' WHEN u.by_kind = 'hero' THEN 'ally_hero'
            WHEN u.by_kind = 'tower' THEN 'tower' ELSE 'creep' END AS who,
        (SELECT k.cid FROM ml_cmap k WHERE k.game_id = m.game_id AND k.team = m.team AND k.uid = u.uid LIMIT 1) AS mcid
    FROM ml_m m JOIN ul_lall u ON u.game_id = m.game_id AND u.team = 5 - m.team AND u.lane = 'mid' AND u.t1 IS NOT NULL AND u.t1 < coalesce(:until, 600)
),
ml_q0 AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid, k.k, c.td - CASE k.k WHEN 'b2' THEN 2 WHEN 'tl' THEN CASE WHEN c.bar > 320 THEN 0.9 ELSE 0.5 END ELSE 0 END AS t
    FROM ml_c c CROSS JOIN (SELECT 'b2' AS k UNION ALL SELECT 'tl' UNION ALL SELECT 'e0') k
),
ml_q1 AS MATERIALIZED (
    SELECT q.*,
        (SELECT max(s.t) FROM ev_snap s WHERE s.game_id = q.game_id AND s.pid = q.pid AND s.t <= q.t AND s.t >= q.t - 1.5) AS sb,
        (SELECT min(s.t) FROM ev_snap s WHERE s.game_id = q.game_id AND s.pid = q.pid AND s.t > q.t AND s.t <= q.t + 1.5) AS sa,
        (SELECT max(s.t) FROM ev_snap s WHERE s.game_id = q.game_id AND s.pid = q.pid AND s.t <= q.t + 0.25 AND s.t >= q.t - 1.25) AS sc
    FROM ml_q0 q
),
ml_q AS MATERIALIZED (
    SELECT q.game_id, q.pid, q.uid, q.k, q.t, q.sb,
        coalesce(b.alive, a.alive) AS alive,
        CASE WHEN b.t IS NOT NULL AND a.t IS NOT NULL AND b.alive = 1 AND a.alive = 1 THEN b.x + (a.x - b.x) * (q.t - b.t) / (a.t - b.t) ELSE coalesce(b.x, a.x) END AS hx,
        CASE WHEN b.t IS NOT NULL AND a.t IS NOT NULL AND b.alive = 1 AND a.alive = 1 THEN b.y + (a.y - b.y) * (q.t - b.t) / (a.t - b.t) ELSE coalesce(b.y, a.y) END AS hy,
        coalesce(b.ar, a.ar) AS ar, coalesce(b.hp, a.hp) AS hp, coalesce(b.ed, a.ed) AS ed, coalesce(b.mode, a.mode) AS mode, coalesce(b.ln, a.ln) AS ln,
        c.act AS act1, c.tid AS tid1, c.tgt AS tgt1, p.act AS act0, p.tid AS tid0, p.tgt AS tgt0
    FROM ml_q1 q LEFT JOIN ev_snap b ON b.game_id = q.game_id AND b.pid = q.pid AND b.t = q.sb LEFT JOIN ev_snap a ON a.game_id = q.game_id AND a.pid = q.pid AND a.t = q.sa
        LEFT JOIN ev_snap c ON c.game_id = q.game_id AND c.pid = q.pid AND c.t = q.sc
        LEFT JOIN ev_snap p ON p.game_id = q.game_id AND p.pid = q.pid AND p.t = (SELECT max(t) FROM ev_snap WHERE game_id = q.game_id AND pid = q.pid AND t < q.sc AND t >= q.t - 1.5)
),
ml_w AS MATERIALIZED (
    SELECT game_id, pid, uid,
        max(CASE WHEN k = 'b2' THEN alive END) AS b2_alive, max(CASE WHEN k = 'b2' THEN hx END) AS b2x, max(CASE WHEN k = 'b2' THEN hy END) AS b2y,
        max(CASE WHEN k = 'b2' THEN hp END) AS hp_b2, max(CASE WHEN k = 'b2' THEN ed END) AS ed_b2, max(CASE WHEN k = 'b2' THEN mode END) AS mode_b2,
        max(CASE WHEN k = 'tl' THEN alive END) AS tl_alive, max(CASE WHEN k = 'tl' THEN hx END) AS tlx, max(CASE WHEN k = 'tl' THEN hy END) AS tly,
        max(CASE WHEN k = 'tl' THEN ar END) AS tl_ar, max(CASE WHEN k = 'tl' THEN ln END) AS tl_ln,
        max(CASE WHEN k = 'tl' THEN act1 END) AS act1, max(CASE WHEN k = 'tl' THEN tid1 END) AS tid1, max(CASE WHEN k = 'tl' THEN tgt1 END) AS tgt1,
        max(CASE WHEN k = 'tl' THEN act0 END) AS act0, max(CASE WHEN k = 'tl' THEN tid0 END) AS tid0, max(CASE WHEN k = 'tl' THEN tgt0 END) AS tgt0,
        max(CASE WHEN k = 'e0' THEN alive END) AS e0_alive, max(CASE WHEN k = 'e0' THEN ar END) AS e0_ar, max(CASE WHEN k = 'e0' THEN hx END) AS e0x, max(CASE WHEN k = 'e0' THEN hy END) AS e0y
    FROM ml_q GROUP BY game_id, pid, uid
),
ml_sn AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid, count(*) AS n FROM ml_c c
        CROSS JOIN ev_snap s ON s.game_id = c.game_id AND s.pid = c.pid AND s.t BETWEEN c.td - 2 AND c.td
    WHERE c.mcid IS NOT NULL AND s.act = 4 AND s.tid = 'u' || c.mcid GROUP BY 1, 2, 3
),
ml_jj AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.uid, c.td, j.t, j.phase, j.why, j.so
    FROM ml_c c CROSS JOIN ev_job j ON j.game_id = c.game_id AND j.pid = c.pid AND j.t BETWEEN c.td - 40 AND c.td + 3
    WHERE c.mcid IS NOT NULL AND c.arm = 'ours' AND j.job = 'creep' AND j.cid = c.mcid
),
ml_js AS MATERIALIZED (
    SELECT game_id, pid, uid, td, max(t) AS ts FROM ml_jj WHERE phase = 'start' AND t <= td + 0.05 GROUP BY 1, 2, 3, 4
),
ml_j AS MATERIALIZED (
    SELECT s.game_id, s.pid, s.uid, s.td, s.ts,
        (SELECT e.t FROM ml_jj e WHERE e.game_id = s.game_id AND e.pid = s.pid AND e.uid = s.uid AND e.phase IN ('end', 'drop') AND e.t >= s.ts ORDER BY e.t LIMIT 1) AS te,
        (SELECT e.why FROM ml_jj e WHERE e.game_id = s.game_id AND e.pid = s.pid AND e.uid = s.uid AND e.phase IN ('end', 'drop') AND e.t >= s.ts ORDER BY e.t LIMIT 1) AS ewhy,
        (SELECT e.so FROM ml_jj e WHERE e.game_id = s.game_id AND e.pid = s.pid AND e.uid = s.uid AND e.phase IN ('end', 'drop') AND e.t >= s.ts ORDER BY e.t LIMIT 1) AS so
    FROM ml_js s
),
-- what our code said (ours): the creep line per cid, the decider's refusal and begin per cid
ml_ol AS MATERIALIZED (
    SELECT game_id, pid, cid, go, why, lw FROM (
        SELECT c.game_id, c.pid, c.cid, c.go, c.why, c.lw, row_number() OVER (PARTITION BY c.game_id, c.pid, c.cid ORDER BY c.t DESC) AS rn
        FROM ml_m m CROSS JOIN ev_choice c ON c.game_id = m.game_id AND c.pid = m.pid
        WHERE m.arm = 'ours' AND c.kind = 'creep' AND c.src IN ('own', 'shadow')
    ) WHERE rn = 1
),
ml_dl AS MATERIALIZED (
    SELECT c.game_id, c.pid, c.btgt, max(c.ref IS NOT NULL) AS refused, max(c.beg IS NOT NULL) AS began,
        max(CASE WHEN c.ref IS NOT NULL THEN c.why END) AS rwhy, max(c.bfrom) AS bfrom
    FROM ml_m m CROSS JOIN ev_choice c ON c.game_id = m.game_id AND c.pid = m.pid
        WHERE m.arm = 'ours' AND c.kind = 'decider' AND c.btgt LIKE 'creep:%' AND (c.ref IS NOT NULL OR c.beg IS NOT NULL)
    GROUP BY 1, 2, 3
),
ml_l AS MATERIALIZED (
    SELECT c.*, w.b2_alive, w.hp_b2, w.ed_b2, w.mode_b2, w.tl_alive, w.tl_ar, w.tl_ln, w.tlx, w.tly, w.act1, w.tid1, w.tgt1, w.act0, w.tid0, w.tgt0, w.e0_alive, w.e0_ar,
        sqrt((w.b2x - c.x1) * (w.b2x - c.x1) + (w.b2y - c.y1) * (w.b2y - c.y1)) AS d_b2,
        sqrt((w.tlx - c.x1) * (w.tlx - c.x1) + (w.tly - c.y1) * (w.tly - c.y1)) AS tl_d,
        sqrt((w.e0x - c.x1) * (w.e0x - c.x1) + (w.e0y - c.y1) * (w.e0y - c.y1)) AS e0_d,
        coalesce(sn.n, 0) AS snap_n, j.ts AS j_ts, j.te AS j_te, j.ewhy AS j_ewhy,
        j.ts IS NOT NULL AND j.so IS NOT NULL AND j.so >= 0 AND j.ts + j.so BETWEEN c.td - 2 AND c.td + 0.05 AND coalesce(j.te, c.td) >= c.td - 2 AS job_swing,
        sqrt((c.x1 - o.x) * (c.x1 - o.x) + (c.y1 - o.y) * (c.y1 - o.y)) AS d_own
    FROM ml_c c
        JOIN mt1 o ON o.team = c.team
        LEFT JOIN ml_w w ON w.game_id = c.game_id AND w.pid = c.pid AND w.uid = c.uid
        LEFT JOIN ml_sn sn ON sn.game_id = c.game_id AND sn.pid = c.pid AND sn.uid = c.uid
        LEFT JOIN ml_j j ON j.game_id = c.game_id AND j.pid = c.pid AND j.uid = c.uid
),
ml_k AS MATERIALIZED (
    SELECT l.*, l.e0_alive = 1 AND l.e0_d <= l.e0_ar + 300 AS chance,
        CASE WHEN l.who = 'lh' THEN 'lh' WHEN l.snap_n > 0 OR l.job_swing THEN 'success'
            WHEN l.tl_alive = 1 AND l.tl_d <= l.tl_ar + 98 THEN 'take' ELSE 'position' END AS link
    FROM ml_l l
),
mm AS MATERIALIZED (
    SELECT k.game_id, k.pid, k.hero, k.arm, k.bat, k.sw, k.uid, k.type, k.td, CAST(k.td / 60 AS INT) AS minute, k.who, k.link, k.chance, k.d_own, k.d_own <= 860 AS in_tw,
        CASE k.link
            WHEN 'success' THEN k.who
            WHEN 'take' THEN CASE WHEN k.act1 = 6 OR k.act0 = 6 OR (k.tid1 IS NOT NULL AND k.tid1 <> 'u' || k.mcid) OR (k.tid0 IS NOT NULL AND k.tid0 <> 'u' || k.mcid) OR (k.act1 = 4 AND k.tid1 IS NULL) THEN 'busy' ELSE 'idle' END
            WHEN 'position' THEN CASE WHEN k.tl_alive = 0 OR k.tl_alive IS NULL THEN 'dead' WHEN k.tl_d > 1500 THEN 'away' ELSE 'near' END END AS cause,
        CASE k.link
            WHEN 'success' THEN CASE WHEN k.snap_n > 0 AND k.job_swing THEN 'both' WHEN k.job_swing THEN 'job' ELSE 'snap' END
            WHEN 'take' THEN CASE WHEN k.act1 = 6 OR (k.act1 IS NULL AND k.act0 = 6) THEN 'cast'
                WHEN k.tid1 IS NOT NULL AND k.tid1 <> 'u' || k.mcid THEN CASE WHEN k.tid1 GLOB 'h*' THEN 'enemy_hero' WHEN k.tgt1 LIKE '%neutral%' THEN 'neutral'
                    WHEN k.tgt1 LIKE '%' || CASE k.team WHEN 2 THEN 'badguys' ELSE 'goodguys' END || '%' THEN 'enemy_creep' WHEN k.tgt1 LIKE '%creep%' THEN 'own_creep' ELSE 'other' END
                WHEN k.act0 = 6 THEN 'cast'
                WHEN k.tid0 IS NOT NULL AND k.tid0 <> 'u' || k.mcid THEN CASE WHEN k.tid0 GLOB 'h*' THEN 'enemy_hero' WHEN k.tgt0 LIKE '%neutral%' THEN 'neutral'
                    WHEN k.tgt0 LIKE '%' || CASE k.team WHEN 2 THEN 'badguys' ELSE 'goodguys' END || '%' THEN 'enemy_creep' WHEN k.tgt0 LIKE '%creep%' THEN 'own_creep' ELSE 'other' END
                WHEN k.act1 = 4 THEN 'unseen' END
            WHEN 'position' THEN CASE WHEN k.tl_alive = 1 AND k.tl_d > 1500 THEN
                CASE WHEN (k.tlx - fo.x) * (k.tlx - fo.x) + (k.tly - fo.y) * (k.tly - fo.y) <= 2500 * 2500 THEN 'base' WHEN abs(k.tlx + k.tly) <= 900 THEN 'river'
                    ELSE coalesce(k.tl_ln, 'elsewhere') END END END AS detail,
        CASE WHEN k.arm <> 'ours' THEN NULL WHEN ol.cid IS NULL THEN 'none' WHEN dl.began THEN 'begun' WHEN k.j_ts IS NOT NULL THEN 'begun' WHEN dl.refused THEN 'decider_refused'
            WHEN ol.go = 1 THEN 'went_unbegun' ELSE 'refused' END AS said,
        CASE WHEN k.arm <> 'ours' THEN NULL WHEN dl.began OR k.j_ts IS NOT NULL THEN k.j_ewhy WHEN dl.refused THEN dl.rwhy ELSE ol.why END AS said_why,
        CASE WHEN k.arm <> 'ours' THEN NULL WHEN dl.began OR dl.refused THEN dl.bfrom ELSE ol.lw END AS said_lw,
        round(k.tl_d) AS tl_d, round(k.d_b2) AS d_b2, k.hp_b2, round(k.ed_b2) AS ed_b2, k.mode_b2, k.hp1 AS hp_gone, k.cd, k.by_src, k.mcid, k.mcid IS NOT NULL AS mapped,
        (SELECT d.held FROM ev_choice d WHERE d.game_id = k.game_id AND d.pid = k.pid AND d.kind = 'decider' AND d.ref IS NULL AND k.arm = 'ours'
            AND d.t <= k.td - 2 AND d.t >= k.td - 30 ORDER BY d.t DESC LIMIT 1) AS held_b2,
        (SELECT min(o.walk) FROM ml_ow o WHERE o.game_id = k.game_id AND o.pid = k.pid AND o.muid = k.uid) AS offer_walk
    FROM ml_k k
        LEFT JOIN ml_fo fo ON fo.team = k.team
        LEFT JOIN ml_ol ol ON ol.game_id = k.game_id AND ol.pid = k.pid AND ol.cid = k.mcid
        LEFT JOIN ml_dl dl ON dl.game_id = k.game_id AND dl.pid = k.pid AND dl.btgt = 'creep:' || k.mcid
    WHERE (:chance IS NULL OR k.chance = :chance) AND (:reach IS NULL OR (k.d_own <= 860) = :reach)
),
