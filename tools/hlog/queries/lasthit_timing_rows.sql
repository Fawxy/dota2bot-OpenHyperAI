-- Part A's rows of @lasthit_timing (`--p rows=1`): one per enemy lane creep that took a shot from the mid's own team's tower and died in a clean second
-- before 10:00 with the mid within 1500 of it at the first shot (definitions in lasthit_timing.sql and fragments/lt_hits.sql). Columns: game (label), arm,
-- pid, hero, uid, kind (rp_unit.type), shots (the tower's shots that landed), tdmg (HP a shot took after armour), td (s), outcome (lh, tower, denied, other),
-- hits (the mid's attack hits matched to the creep), lead (s before the death of its first hit), shots_before (tower shots landed before that hit),
-- hp_tw (HP in tower damage before the last hit that did not kill), hit_list (JSON, one [s before the death, s after the creep's next tower shot (negative:
-- before it; null: no later shot), HP before in tower damage, HP before in the mid's median hits] per hit).
-- Params: like, arm, game, as @mid_creeps.
WITH
-- include: replay_heroes
-- include: mid_window
-- include: mid_creep_opps
-- include: lt_hits
hj AS (
    SELECT game_id, uid, json_group_array(json_array(round(ht - td, 2), round(rel, 2), round(x_tower, 2), round(x_hit, 2)) ORDER BY ht) AS hit_list
    FROM (SELECT h.*, t.td FROM ah h JOIN ta t ON t.game_id = h.game_id AND t.uid = h.uid) GROUP BY 1, 2
)
SELECT (SELECT label FROM games WHERE game_id = t.game_id) AS game, t.arm, t.pid, t.hero, t.uid, t.type AS kind, t.shots, round(t.tdmg, 1) AS tdmg, round(t.td, 2) AS td, t.o AS outcome,
    a.hits, round(a.lead, 2) AS lead, a.shots_before, round(a.hp_tw, 2) AS hp_tw, h.hit_list
FROM ta t JOIN ta2 a ON a.game_id = t.game_id AND a.uid = t.uid LEFT JOIN hj h ON h.game_id = t.game_id AND h.uid = t.uid
ORDER BY t.game_id, t.td
