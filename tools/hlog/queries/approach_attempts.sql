-- The creep row's live approaches (slice oha-creep-approach, creep_row.ts, Ours.CreepApproach): one row per approach, the seconds it held the hero (`aps`), how it ended
-- (`ae`: handed, gone, claimed, far, refused:<why>, cut:<mode>, open) and who got the creep (`fate`: row, self, mate, denied, nobody); columns in fragment creep_approach_rows.
-- The summary is @approach_attempts_summary.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), one is required; pid.
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: creep_approach_rows
x AS (SELECT 1)
SELECT gm.arm, gm.file, a.pid, a.pos, a.aid, a.cid, round(a.t0, 1) AS t0, a.apg, a.aps, a.ae, a.handed, a.why, a.fate, a.hp0, a.hp1, a.hplost, a.hurt_h, a.hurt_c, a.died5
FROM creep_approach_rows a JOIN gm USING (game_id)
WHERE :pid IS NULL OR instr(',' || :pid || ',', ',' || a.pid || ',') > 0
ORDER BY gm.arm, gm.file, a.pid, a.t0
