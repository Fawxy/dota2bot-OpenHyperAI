-- HP-% lost to heroes in the 5 s after each leash line (creep act; harass own start; each harass swing), split by what the leash read there, and
-- after each harass exit: the job's `closing` end (Ours.HarassExit on) and the exit the off arm would have taken (`ev=choice kind=harass_exit
-- src=shadow`). Harmed: over 15 points to heroes, or a death, in the 5 s (offer_danger's measure).
-- Cells: creep `inside` / `clear` (cl0), by melee or ranged (the hero's smallest attack range); harass start `spell_refused` (bws under mb) /
-- `kept`; swing `sbk` (the step-back condition: the binding enemy inside its reach without the step, or closing) / `inside` (in reach by the
-- enemy's step alone, not coming) / `clear` (cl0 not under 0), the row's swings only;
-- exit `closing` (the switch's own) / `would` (the off arm's shadow).
-- Columns: arm (the run label's, else `-`), use, reach, cell, n, loss_pts (mean), harmed, harmed_pct, deaths.
-- Params: lbl (LIKE pattern on games.label, e.g. %leash1%).
-- ensure: ev_leash(use, ph, aid, cl0, bws, mb, sbk)
-- ensure: ev_job(job, phase, why)
-- ensure: ev_choice(kind, go, src)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, coalesce(run_label_part(label, 'arm'), '-') AS arm FROM games WHERE bots > 0 AND label LIKE :lbl),
ar AS (SELECT s.game_id, s.pid, min(s.ar) AS ar FROM ev_snap s JOIN gm USING (game_id) WHERE s.ar > 0 GROUP BY s.game_id, s.pid),
l AS (
    SELECT e.game_id, gm.arm, e.pid, e.t, e.use,
        CASE WHEN ar.ar <= 300 THEN 'melee' ELSE 'ranged' END AS reach,
        CASE WHEN e.use = 'creep' THEN (CASE WHEN e.cl0 < 0 THEN 'inside' ELSE 'clear' END)
             WHEN e.use = 'swing' THEN (CASE WHEN e.sbk = 1 THEN 'sbk' WHEN e.cl0 < 0 THEN 'inside' ELSE 'clear' END)
             ELSE (CASE WHEN e.bws IS NOT NULL AND e.bws < e.mb THEN 'spell_refused' ELSE 'kept' END) END AS cell
    FROM ev_leash e JOIN gm USING (game_id) LEFT JOIN ar ON ar.game_id = e.game_id AND ar.pid = e.pid
    WHERE e.t < 600 AND e.cl0 IS NOT NULL
      AND ((e.use = 'creep' AND e.ph = 'act') OR (e.use = 'harass' AND e.ph = 'offer' AND e.aid IS NOT NULL) OR (e.use = 'swing' AND e.ph = 'act' AND e.aid IS NOT NULL))
    UNION ALL
    SELECT j.game_id, gm.arm, j.pid, j.t, 'exit', 'all', 'closing'
    FROM ev_job j JOIN gm USING (game_id) WHERE j.job = 'harass' AND j.phase = 'end' AND j.why = 'closing' AND j.t < 600
    UNION ALL
    SELECT c.game_id, gm.arm, c.pid, c.t, 'exit', 'all', 'would'
    FROM ev_choice c JOIN gm USING (game_id) WHERE c.kind = 'harass_exit' AND c.go = 0 AND c.src = 'shadow' AND c.t < 600
),
h AS (
    SELECT l.game_id, l.arm, l.pid, l.t, l.use, l.reach, l.cell,
        coalesce(sum(CASE WHEN p.src LIKE '%hero%' THEN p.loss END), 0) AS loss,
        coalesce(max(p.died), 0) AS died
    FROM l LEFT JOIN hp_loss p ON p.game_id = l.game_id AND p.pid = l.pid AND p.t > l.t AND p.t <= l.t + 5
    GROUP BY l.game_id, l.pid, l.t, l.use, l.cell
)
SELECT arm, use, CASE WHEN use = 'creep' THEN reach ELSE 'all' END AS reach, cell, count(*) AS n,
    round(avg(loss), 1) AS loss_pts, sum(loss > 15 OR died = 1) AS harmed,
    round(100.0 * sum(loss > 15 OR died = 1) / count(*), 1) AS harmed_pct, sum(died) AS deaths
FROM h GROUP BY 1, 2, 3, 4 ORDER BY 1, 2, 3, 4;
