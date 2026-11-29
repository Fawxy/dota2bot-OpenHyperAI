-- Part C's rows of @lasthit_timing (`--p rows=c`): one per mid last hit by attack (way attack in @mid_creeps) (lasthit_timing.sql, fragments/lt_race.sql).
-- Columns: game (label), arm, pid, hero, uid, td (s), s0 (the swing's start, s), reach_lead (s before the death the mid has been within attack range + 48 + 50
-- of the creep without leaving, 10 s at most), reach_cap (1: the whole 10 s), face_err (degrees between yaw and the direction to the creep at s0),
-- chain_gap (s since the mid's previous last hit), next_ready (1: at that last hit the mid was already within reach + 50 of this creep).
-- Params: like, arm, game, as @mid_creeps.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_creep_opps
-- include: lt_hits
-- include: lt_race
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = c.game_id) AS game, c.arm, c.pid, c.hero, c.uid, round(c.td, 2) AS td, c.s0, round(c.reach_lead, 2) AS reach_lead, c.reach_cap,
    round(c.face_err, 1) AS face_err, round(c.chain_gap, 2) AS chain_gap, c.next_ready
FROM tc c ORDER BY c.game_id, c.td
