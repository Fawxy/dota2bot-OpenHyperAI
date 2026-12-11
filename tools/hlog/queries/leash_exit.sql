-- The harass's step-back shadow per arm (design 2026-12-11-leash-read.md s7 Q2; harass_row.ts `exitShadow`, harass_offer.ts `RefuseShadow`; shadow
-- only, nothing is ended or refused): the row's harass starts (`ev=job job=harass phase=start`), the would-be exits (`ev=choice kind=harass_exit`,
-- one an attempt) and the starts that would have been refused (`kind=harass why=closing`; the row's or a shadow cycle's). `would_exit_per_start` and
-- `would_refuse_per_start` are over the row's starts.
-- Params: lbl (LIKE pattern on games.label), until (default 600; the line's t).
-- ensure: ev_job(job, phase, why)
-- ensure: ev_choice(kind, go, src, why)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, coalesce(run_label_part(label, 'arm'), '-') AS arm FROM games WHERE bots > 0 AND label LIKE :lbl),
j AS (
    SELECT gm.arm, sum(j.phase = 'start') AS starts
    FROM ev_job j JOIN gm USING (game_id) WHERE j.job = 'harass' AND j.t < coalesce(:until, 600) GROUP BY gm.arm
),
c AS (
    SELECT gm.arm,
        sum(c.kind = 'harass_exit' AND c.src = 'shadow') AS would_exit,
        sum(c.kind = 'harass' AND c.why = 'closing' AND c.src = 'shadow') AS would_refuse
    FROM ev_choice c JOIN gm USING (game_id) WHERE c.t < coalesce(:until, 600) GROUP BY gm.arm
)
SELECT gm.arm, coalesce(j.starts, 0) AS starts, coalesce(c.would_exit, 0) AS would_exit, coalesce(c.would_refuse, 0) AS would_refuse,
    round(coalesce(c.would_exit, 0) * 1.0 / max(1, coalesce(j.starts, 0)), 3) AS would_exit_per_start,
    round(coalesce(c.would_refuse, 0) * 1.0 / max(1, coalesce(j.starts, 0)), 3) AS would_refuse_per_start
FROM (SELECT DISTINCT arm FROM gm) gm LEFT JOIN j ON j.arm = gm.arm LEFT JOIN c ON c.arm = gm.arm
ORDER BY 1;
