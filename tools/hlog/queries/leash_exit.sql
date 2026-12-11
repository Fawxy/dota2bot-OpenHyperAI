-- Ours.HarassExit's decisions per arm (design 2026-12-11-leash-read.md s7 Q2; harass_row.ts, harass_offer.ts `Refuse`): the row's harass starts
-- (`ev=job job=harass phase=start`), the attempts ended `closing` (the exit, switch on), the exits the off arm would have taken (`ev=choice
-- kind=harass_exit src=shadow`, one a attempt), and the starts the guard refused (`kind=harass why=closing src=own`) or would have (`src=shadow`).
-- `would_refuse` also counts, with the switch on, a shadow cycle's start refused for a hero the row does not serve (it only keeps that cycle
-- from being logged). `refused_per_start` is refusals over starts; `exits_per_start` the closing ends over starts. The off arm shows `would_exit` and
-- `would_refuse`; the on arm shows `exits` and `refused`.
-- Params: lbl (LIKE pattern on games.label), until (default 600; the line's t).
-- ensure: ev_job(job, phase, why)
-- ensure: ev_choice(kind, go, src, why)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, coalesce(run_label_part(label, 'arm'), '-') AS arm FROM games WHERE bots > 0 AND label LIKE :lbl),
j AS (
    SELECT gm.arm, sum(j.phase = 'start') AS starts, sum(j.phase = 'end' AND j.why = 'closing') AS exits
    FROM ev_job j JOIN gm USING (game_id) WHERE j.job = 'harass' AND j.t < coalesce(:until, 600) GROUP BY gm.arm
),
c AS (
    SELECT gm.arm,
        sum(c.kind = 'harass_exit' AND c.src = 'shadow') AS would_exit,
        sum(c.kind = 'harass' AND c.why = 'closing' AND c.src = 'own') AS refused,
        sum(c.kind = 'harass' AND c.why = 'closing' AND c.src = 'shadow') AS would_refuse
    FROM ev_choice c JOIN gm USING (game_id) WHERE c.t < coalesce(:until, 600) GROUP BY gm.arm
)
SELECT gm.arm, coalesce(j.starts, 0) AS starts, coalesce(j.exits, 0) AS exits, coalesce(c.would_exit, 0) AS would_exit,
    coalesce(c.refused, 0) AS refused, coalesce(c.would_refuse, 0) AS would_refuse,
    round(coalesce(j.exits, 0) * 1.0 / max(1, coalesce(j.starts, 0)), 3) AS exits_per_start,
    round(coalesce(c.refused, 0) * 1.0 / max(1, coalesce(j.starts, 0)), 3) AS refused_per_start
FROM (SELECT DISTINCT arm FROM gm) gm LEFT JOIN j ON j.arm = gm.arm LEFT JOIN c ON c.arm = gm.arm
ORDER BY 1;
