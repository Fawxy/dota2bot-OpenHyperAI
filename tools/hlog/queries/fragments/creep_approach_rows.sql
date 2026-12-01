-- Fragment (`-- include: creep_approach_rows`): the creep row's live approaches (creep_row.ts, Ours.CreepApproach, `ev=job job=creep phase=approach`), one row each, whether
-- the row's go took it over or not; one definition for @approach_attempts. The includer defines `gm(game_id, ...)` first.
-- CTE `creep_approach_rows(game_id, pid, team, pos, aid, cid, t0, t1, apg, aps, ae, handed, why, hp0, hp1, hplost, death_t, fate, hurt, died5)`:
--   t0, t1     the begin's second and the approach's end (the approach_end line's, else the hand-over's: the start line's second)
--   apg        the seconds the approach rule gave to the go at the begin
--   aps        the seconds in the approach (the end line's, or the start line's at the hand-over); NULL for an approach no line closed (the game ended)
--   ae         how it ended: `handed` (the row's go took it over: a `phase=start` line with the same aid), else the approach_end line's `why`: `gone`, `claimed`, `far`,
--              `refused:<why>`, `cut:<mode>`; `open` when no line closed it
--   handed     1 when ae is `handed`
--   why        a handed approach's own end (the creep row's `why`: ok, taken_by_other, ...); NULL when not handed
--   hp0, hp1, hplost   the hero's HP at the begin and at the end of the approach, or for a handed one at the end of the attempt; hplost their difference
--   death_t    the creep's death (the hero's team's `creep_death` of that cid within 30 s of the begin); fate who got the creep: `row` (this hero, by a creep-row
--              attempt that ended ok), `self` (this hero otherwise), `mate`, `denied`, `nobody` (a tower, a creep, a spell nobody logged, or no death joined)
--   hurt       the hero's HP lost to heroes over the approach and the attempt's window, by the snapshots (`hit` and `hc`): the snapshots damaged in the last second by a hero (h) or a creep (c) are `hurt_h`, `hurt_c`
--   died5      1 when the hero died within 5 s of the approach's end (fragment ep_death)
-- Ends with a comma.
-- ensure: ev_job(pid, job, phase, aid, cid, why, aps, apg, hp0, hp1)
-- ensure: ev_creep_death(team, cid)
-- ensure: ev_snap(pid, hv, hit, hc)
-- ensure: ev_bot(pid, team, pos)
-- include: creep_attempt_rows
cp_bot AS MATERIALIZED (SELECT game_id, pid, max(team) AS team, max(pos) AS pos FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id, pid),
cp_b AS MATERIALIZED (
    SELECT j.game_id, j.pid, j.aid, j.cid, j.t AS t0, j.apg, j.hp0 FROM ev_job j
    WHERE j.job = 'creep' AND j.phase = 'approach' AND j.game_id IN (SELECT game_id FROM gm)
),
cp_e AS MATERIALIZED (
    SELECT j.game_id, j.pid, j.aid, j.t AS t1, j.why, j.aps, j.hp1 FROM ev_job j
    WHERE j.job = 'creep' AND j.phase = 'approach_end' AND j.game_id IN (SELECT game_id FROM gm)
),
cp_s AS MATERIALIZED (
    SELECT j.game_id, j.pid, j.aid, j.t AS t1, j.aps FROM ev_job j
    WHERE j.job = 'creep' AND j.phase = 'start' AND j.aps IS NOT NULL AND j.game_id IN (SELECT game_id FROM gm)
),
cp_h AS MATERIALIZED (
    SELECT b.game_id, b.pid, b.aid, b.cid, b.t0, b.apg, b.hp0, k.team, k.pos,
        CASE WHEN s.aid IS NOT NULL THEN 'handed' WHEN e.aid IS NOT NULL THEN e.why ELSE 'open' END AS ae,
        coalesce(e.aps, s.aps) AS aps, coalesce(e.t1, s.t1) AS t1, e.hp1 AS ehp1,
        (SELECT a.why FROM creep_attempt_rows a WHERE s.aid IS NOT NULL AND a.game_id = b.game_id AND a.pid = b.pid AND a.cid = b.cid AND a.t0 = s.t1) AS why,
        (SELECT a.hp1 FROM creep_attempt_rows a WHERE s.aid IS NOT NULL AND a.game_id = b.game_id AND a.pid = b.pid AND a.cid = b.cid AND a.t0 = s.t1) AS ahp1,
        (SELECT min(d.t) FROM ev_creep_death d WHERE d.game_id = b.game_id AND d.team = k.team AND d.cid = b.cid AND d.t >= b.t0 AND d.t <= b.t0 + 30) AS death_t,
        (SELECT d.seq FROM ev_creep_death d WHERE d.game_id = b.game_id AND d.team = k.team AND d.cid = b.cid AND d.t >= b.t0 AND d.t <= b.t0 + 30 ORDER BY d.t LIMIT 1) AS dseq
    FROM cp_b b JOIN cp_bot k ON k.game_id = b.game_id AND k.pid = b.pid
    LEFT JOIN cp_e e ON e.game_id = b.game_id AND e.pid = b.pid AND e.aid = b.aid
    LEFT JOIN cp_s s ON s.game_id = b.game_id AND s.pid = b.pid AND s.aid = b.aid
),
cp_p AS MATERIALIZED (
    SELECT game_id, cd_seq, by_kind, CAST(by_pid AS INTEGER) AS by_pid FROM ul_lall WHERE cd_seq IS NOT NULL
),
creep_approach_rows AS (
    SELECT h.game_id, h.pid, h.team, h.pos, h.aid, h.cid, h.t0, h.t1, h.apg, h.aps, h.ae, CASE WHEN h.ae = 'handed' THEN 1 ELSE 0 END AS handed, h.why, h.hp0,
        coalesce(h.ahp1, h.ehp1) AS hp1, h.hp0 - coalesce(h.ahp1, h.ehp1) AS hplost, h.death_t,
        CASE WHEN p.cd_seq IS NULL THEN 'nobody'
            WHEN p.by_kind = 'hero' AND p.by_pid = h.pid THEN CASE WHEN EXISTS (SELECT 1 FROM creep_attempt_rows a WHERE a.game_id = h.game_id AND a.pid = h.pid AND a.cid = h.cid AND a.why = 'ok') THEN 'row' ELSE 'self' END
            WHEN p.by_kind = 'hero' THEN 'mate' WHEN p.by_kind = 'deny' THEN 'denied' ELSE 'nobody' END AS fate,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = h.game_id AND s.pid = h.pid AND s.t >= h.t0 AND s.t < coalesce(h.t1, h.t0 + 8) AND s.hit = 1) AS hurt_h,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = h.game_id AND s.pid = h.pid AND s.t >= h.t0 AND s.t < coalesce(h.t1, h.t0 + 8) AND s.hc = 1) AS hurt_c,
        EXISTS (SELECT 1 FROM ep_death e WHERE e.game_id = h.game_id AND e.pid = h.pid AND e.t >= h.t0 AND e.t <= coalesce(h.t1, h.t0) + 5) AS died5
    FROM cp_h h LEFT JOIN cp_p p ON p.game_id = h.game_id AND p.cd_seq = h.dseq
),
