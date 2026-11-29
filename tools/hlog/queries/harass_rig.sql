-- The harass rig (bot drill `harass`, slice oha-harass): one row per ready rep and cast hero. A rep's graded part runs from
-- its cast's ready line (`ev=drill ph=ready ok=1`) to the next rep's start on its team. Per rep: the cast's first harass job
-- started in that part (`ev=job job=harass phase=start`; `go_s`, seconds from ready), whether its attack order went
-- (`phase=order`), its end (`fate`: why, with msg or cut), attacks begun after the order and their creeps on the hero (the
-- job's own `xat`, `xag`), and the rig's own truth (`watch`): the cast's attacks fired at an enemy hero from the order to the
-- end (`atk`) and their lane creeps' attacks fired at it from the order to 1 s after the end (`chit`). Carried out: an order
-- and at least one attack fired at the hero (`done`); creep attacks on it are shown, not graded (the user, 30/11/2026: the rig
-- proves the cycle runs; the clearance read is graded apart).
-- Params: like (LIKE pattern on games.file).
-- ensure: ev_drill(ph, name, pid, team, role, rep, ok)
-- ensure: ev_job(pid, job, aid, phase, why, msg, cut, xat, xag)
-- ensure: ev_choice(pid, kind, aid, hmt)
WITH
gm AS MATERIALIZED (SELECT game_id, file FROM games WHERE file LIKE coalesce(:like, '%')),
rep AS MATERIALIZED (
    SELECT d.game_id, d.team, d.rep, d.t AS start, lead(d.t) OVER (PARTITION BY d.game_id, d.team ORDER BY d.rep) AS next
    FROM ev_drill d JOIN gm USING (game_id) WHERE d.ph = 'rep' AND d.name = 'harass'
),
cast AS MATERIALIZED (
    SELECT r.game_id, r.pid, max(r.team) AS team FROM ev_drill r JOIN gm USING (game_id) WHERE r.ph = 'role' AND r.role = 'cast' GROUP BY r.game_id, r.pid
),
rd AS MATERIALIZED (
    SELECT d.game_id, d.pid, c.team, d.rep, min(d.t) AS released FROM ev_drill d JOIN gm USING (game_id) JOIN cast c ON c.game_id = d.game_id AND c.pid = d.pid
    WHERE d.ph = 'ready' AND d.ok = 1 AND d.name = 'harass' GROUP BY d.game_id, d.pid, d.rep
),
w AS MATERIALIZED (
    SELECT rd.*, coalesce(rep.next, rd.released + 30) AS stop FROM rd JOIN rep ON rep.game_id = rd.game_id AND rep.team = rd.team AND rep.rep = rd.rep
),
st AS MATERIALIZED (
    SELECT w.game_id, w.pid, w.rep, w.released, w.stop,
        (SELECT j.aid FROM ev_job j WHERE j.game_id = w.game_id AND j.pid = w.pid AND j.job = 'harass' AND j.phase = 'start'
            AND j.t >= w.released AND j.t < w.stop ORDER BY j.t LIMIT 1) AS aid,
        (SELECT min(j.t) FROM ev_job j WHERE j.game_id = w.game_id AND j.pid = w.pid AND j.job = 'harass' AND j.phase = 'start'
            AND j.t >= w.released AND j.t < w.stop) AS go_t
    FROM w
),
jb AS MATERIALIZED (
    SELECT st.*,
        (SELECT min(j.t) FROM ev_job j WHERE j.game_id = st.game_id AND j.pid = st.pid AND j.job = 'harass' AND j.aid = st.aid AND j.phase = 'order' AND j.t >= st.go_t) AS ord_t,
        (SELECT min(j.t) FROM ev_job j WHERE j.game_id = st.game_id AND j.pid = st.pid AND j.job = 'harass' AND j.aid = st.aid AND j.phase = 'end' AND j.t >= st.go_t) AS end_t
    FROM st
),
r AS (
    SELECT jb.*, e.why || CASE WHEN e.msg IS NOT NULL THEN ':' || e.msg WHEN e.cut IS NOT NULL THEN ':' || e.cut ELSE '' END AS fate, e.xat, e.xag,
        (SELECT count(*) FROM ev_drill a WHERE a.game_id = jb.game_id AND a.pid = jb.pid AND a.ph = 'atk' AND a.t >= jb.ord_t AND a.t <= jb.end_t) AS atk,
        (SELECT count(*) FROM ev_drill c WHERE c.game_id = jb.game_id AND c.pid = jb.pid AND c.ph = 'chit' AND c.t >= jb.ord_t AND c.t <= jb.end_t + 1) AS chit,
        (SELECT max(h.hmt) FROM ev_choice h WHERE h.game_id = jb.game_id AND h.pid = jb.pid AND h.kind = 'harass' AND h.aid = jb.aid) AS meet
    FROM jb LEFT JOIN ev_job e ON e.game_id = jb.game_id AND e.pid = jb.pid AND e.job = 'harass' AND e.aid = jb.aid AND e.phase = 'end' AND e.t = jb.end_t
)
SELECT gm.file, r.pid, r.rep, round(r.released, 1) AS released, round(r.go_t - r.released, 1) AS go_s,
    r.meet, r.ord_t IS NOT NULL AS primed, r.fate, r.xat, r.xag, r.atk, r.chit,
    (r.ord_t IS NOT NULL AND coalesce(r.atk, 0) > 0) AS done
FROM r JOIN gm USING (game_id)
ORDER BY gm.file, r.pid, r.rep;
