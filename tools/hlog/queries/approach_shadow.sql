-- The core's approach shadow (slice oha-creep-approach-shadow, creep_approach.ts): one row per would-be approach, from the first `ev=choice kind=approach` line
-- naming a creep to its death or the hero's line changing (fragment approach_rows: read its header for the columns).
-- `why` the best answer over the run (off: the approach would go; danger, far, claimed), `hold` the seconds it would hold the hero (to the go), `fate` who got the creep
-- (row, self, mate, denied, nobody), `due_err` the creep's death less the forecast's due at the start, and from the hero's snapshots over the window what stock did:
-- `s_creep`, `s_hero`, `s_none` its attack target, `s_this` on this creep, `hp_lost`, `c_hits` and `h_hits` the snapshots damaged by a creep or a hero. The summary is @approach_summary.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), one is required; from, until (default 0 and 600); pid.
WITH gm AS MATERIALIZED (SELECT game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: approach_rows
x AS (SELECT 1)
SELECT gm.arm, a.game_id, a.team, a.pos, a.pid, a.cid, a.ck, round(a.t0, 1) AS t0, round(a.t1, 1) AS t1, a.why, a.go, a.nlines, a.ncand, a.mode, a.atk, round(a.hpp, 2) AS hpp,
    a.x, a.y, a.walk, a.hold, a.due_t, a.dies_t, a.death_t, a.due_err, a.dies_err, a.fate,
    a.snaps, a.s_creep, a.s_hero, a.s_none, a.s_this, a.s_attack, a.s_retreat, a.hp_lost, a.c_hits, a.h_hits
FROM approach_rows a JOIN gm USING (game_id)
WHERE :pid IS NULL OR instr(',' || :pid || ',', ',' || a.pid || ',') > 0
ORDER BY gm.arm, a.game_id, a.pid, a.t0
