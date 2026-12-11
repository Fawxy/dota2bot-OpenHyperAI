-- A rig rep's cue (drill.ts RigRep.cue): when each cue actor started, seconds into its rep, and how many of the rep's
-- steps ran as cue steps (ph=step with `cue` 1). A rep whose cue never started has no row: compare with @drill's reps.
-- Params: like (LIKE pattern on games.file), name (drill name, optional).
-- ensure: ev_drill(ph, name, pid, rep, step, secs, cue)
WITH gm AS MATERIALIZED (
    SELECT DISTINCT d.game_id FROM ev_drill d JOIN games g ON g.game_id = d.game_id
    WHERE g.file LIKE coalesce(:like, '%') AND (:name IS NULL OR d.name = :name)
)
SELECT c.game_id AS game, c.name, c.rep, c.pid, c.step AS first_step, round(c.secs, 1) AS secs,
    (SELECT count(*) FROM ev_drill s WHERE s.game_id = c.game_id AND s.ph = 'step' AND s.cue = 1 AND s.pid = c.pid AND s.rep IS c.rep) AS cue_steps
FROM ev_drill c JOIN gm ON gm.game_id = c.game_id
WHERE c.ph = 'cue'
ORDER BY c.game_id, c.rep, c.pid
