-- Fragment (`-- include: approach_rows`): the core's approach shadow (`ev=choice kind=approach src=shadow`, creep_approach.ts, slice oha-creep-approach-shadow),
-- one row per would-be approach: a hero and a creep (one pair, once, whatever `far` and `none` lines come between), from its first go line (why off, danger or
-- claimed: a go, or a go that something refused; a pair with only `far` lines starts at its first line) to the creep's death. One definition for @approach_shadow and @approach_summary. The includer defines
-- `gm(game_id, ...)` first.
-- CTE `approach_rows(game_id, pid, team, pos, cid, t0, t1, why, go, nlines, ck, mode, atk, hpp, x, y, walk, hold, due_t, dies_t, ncand, death_t, due_err, dies_err,
-- fate, snaps, s_creep, s_hero, s_none, s_this, s_attack, s_retreat, hp_lost, c_hits, h_hits)`:
--   t0, t1     the start line's second and the end: the creep's death, else t0 + 4 (the horizon), at most 8 s on
--   why, go    the best answer over all the pair's lines: `off` (it would go; `on` when the approach switch is on and it went) before `danger`, `claimed`, `far`; go 1 when any line said go
--   x, y, walk, hold, due_t, dies_t, ck, mode, atk, hpp, ncand   the start line's: the stand spot, the row's `Need` (s), the seconds from the read to the go (the first line from the start that has one; NULL with none),
--              the forecast's game times for the due and the death (`dies_t` NULL when nothing was hitting the creep), the creep's kind, the hero's mode, its attack target
--              kind (creep, hero, other, none), its HP share, and how many creeps were failing the check
--   death_t    the creep's death (the hero's team's `creep_death` of that cid within 30 s of t0); due_err, dies_err = death_t less due_t and dies_t: the forecast's error
--              at the start (positive: the creep lived longer than forecast)
--   fate       who got the creep: `row` (this hero, by a creep-row attempt that ended ok), `self` (this hero otherwise), `mate`, `denied` (an enemy hero denied it),
--              `nobody` (a tower, a creep, a spell nobody logged, or no death joined)
--   Over the hero's snapshots in [t0, t1), what stock did meanwhile: snaps; s_creep, s_hero, s_none the snapshots whose attack target is a unit (`u`: a lane creep, neutral
--              or tower), a hero (`h`) or nothing; s_this those on this very creep; s_attack, s_retreat those in mode attack or retreat; hp_lost the HP from the first to the last
--              snapshot (`hv`); c_hits, h_hits the snapshots damaged in the last second by a creep (`hc`) or a hero (`hit`). Our creeps at deny HP in the core's reach are not on
--              a snapshot and are not here.
-- Params: from, until (default 0 and 600) on the first line's second. Ends with a comma.
-- ensure: ev_choice(pid, kind, src, go, why, cid, ck, mode, hpp, appn, appatk, appx, appy, appdue, appdies, appwalk, appgo)
-- ensure: ev_snap(pid, hv, tid, mode, hit, hc)
-- ensure: ev_creep_death(team, cid)
-- include: creep_attempt_rows
ap_bot AS MATERIALIZED (SELECT game_id, pid, max(team) AS team, max(pos) AS pos FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id, pid),
ap_l AS MATERIALIZED (
    SELECT c.game_id, c.seq, c.t, c.pid, c.cid, c.go, c.why, c.ck, c.mode, c.hpp, c.appn, c.appatk, c.appx, c.appy, c.appdue, c.appdies, c.appwalk, c.appgo
    FROM ev_choice c
    WHERE c.kind = 'approach' AND c.src = 'shadow' AND c.cid IS NOT NULL AND c.game_id IN (SELECT game_id FROM gm)
),
ap_g AS MATERIALIZED (
    SELECT l.game_id, l.pid, l.cid, coalesce(min(CASE WHEN l.why <> 'far' THEN l.t END), min(l.t)) AS t0, count(*) AS nlines, max(l.go) AS go,
        CASE min(CASE l.why WHEN 'off' THEN 0 WHEN 'on' THEN 0 WHEN 'danger' THEN 1 WHEN 'claimed' THEN 2 ELSE 3 END) WHEN 0 THEN 'off' WHEN 1 THEN 'danger' WHEN 2 THEN 'claimed' ELSE 'far' END AS why
    FROM ap_l l GROUP BY l.game_id, l.pid, l.cid
    HAVING coalesce(min(CASE WHEN l.why <> 'far' THEN l.t END), min(l.t)) >= coalesce(:from, 0) AND coalesce(min(CASE WHEN l.why <> 'far' THEN l.t END), min(l.t)) < coalesce(:until, 600)
),
ap_x AS MATERIALIZED (
    SELECT g.game_id, g.pid, b.team, b.pos, g.cid, g.t0, g.nlines, g.go, g.why,
        f.ck, f.mode, f.appatk AS atk, f.hpp, f.appx AS x, f.appy AS y, f.appwalk AS walk,
        (SELECT f2.appgo FROM ap_l f2 WHERE f2.game_id = g.game_id AND f2.pid = g.pid AND f2.cid = g.cid AND f2.t >= g.t0 AND f2.appgo IS NOT NULL ORDER BY f2.t, f2.seq LIMIT 1) AS hold,
        f.appdue AS due_t, CASE WHEN f.appdies >= 0 THEN f.appdies END AS dies_t, f.appn AS ncand,
        (SELECT min(d.t) FROM ev_creep_death d WHERE d.game_id = g.game_id AND d.team = b.team AND d.cid = g.cid AND d.t >= g.t0 AND d.t <= g.t0 + 30) AS death_t,
        (SELECT d.seq FROM ev_creep_death d WHERE d.game_id = g.game_id AND d.team = b.team AND d.cid = g.cid AND d.t >= g.t0 AND d.t <= g.t0 + 30 ORDER BY d.t LIMIT 1) AS dseq
    FROM ap_g g JOIN ap_bot b ON b.game_id = g.game_id AND b.pid = g.pid
    JOIN ap_l f ON f.game_id = g.game_id AND f.pid = g.pid AND f.cid = g.cid AND f.t = g.t0
        AND f.seq = (SELECT min(f3.seq) FROM ap_l f3 WHERE f3.game_id = g.game_id AND f3.pid = g.pid AND f3.cid = g.cid AND f3.t = g.t0)
),
ap_t AS MATERIALIZED (
    SELECT x.*, min(coalesce(x.death_t, x.t0 + 4), x.t0 + 8) AS t1
    FROM ap_x x
),
ap_p AS MATERIALIZED (
    SELECT game_id, cd_seq, by_kind, CAST(by_pid AS INTEGER) AS by_pid FROM ul_lall WHERE cd_seq IS NOT NULL
),
approach_rows AS (
    SELECT t.game_id, t.pid, t.team, t.pos, t.cid, t.t0, t.t1, t.why, t.go, t.nlines, t.ck, t.mode, t.atk, t.hpp, t.x, t.y, t.walk, t.hold, t.due_t, t.dies_t, t.ncand, t.death_t,
        round(t.death_t - t.due_t, 2) AS due_err, round(t.death_t - t.dies_t, 2) AS dies_err,
        CASE WHEN p.cd_seq IS NULL THEN 'nobody'
            WHEN p.by_kind = 'hero' AND p.by_pid = t.pid THEN CASE WHEN EXISTS (SELECT 1 FROM creep_attempt_rows a WHERE a.game_id = t.game_id AND a.pid = t.pid AND a.cid = t.cid AND a.why = 'ok') THEN 'row' ELSE 'self' END
            WHEN p.by_kind = 'hero' THEN 'mate' WHEN p.by_kind = 'deny' THEN 'denied' ELSE 'nobody' END AS fate,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1) AS snaps,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND s.tid LIKE 'u%') AS s_creep,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND s.tid LIKE 'h%') AS s_hero,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND (s.tid IS NULL OR s.tid = '')) AS s_none,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND s.tid = 'u' || t.cid) AS s_this,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND s.mode = 'attack') AS s_attack,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND s.mode = 'retreat') AS s_retreat,
        (SELECT s.hv FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 ORDER BY s.t LIMIT 1)
            - (SELECT s.hv FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 ORDER BY s.t DESC LIMIT 1) AS hp_lost,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND s.hc = 1) AS c_hits,
        (SELECT count(*) FROM ev_snap s WHERE s.game_id = t.game_id AND s.pid = t.pid AND s.t >= t.t0 AND s.t < t.t1 AND s.hit = 1) AS h_hits
    FROM ap_t t LEFT JOIN ap_p p ON p.game_id = t.game_id AND p.cd_seq = t.dseq
),
