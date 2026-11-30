-- The creep cast's value rule, read (master docs/proposals/2026-11-30-cast-on-marginal-gold.md s5 steps 1 and 2): per arm, hero position
-- and cell, our own pTeam (the share of their creeps our team got where no cast of the hero's went) and the creeps the rule's shadow would
-- have cast on, with their fate. The rows, the join to the creep's death and the params are `q @creep_offers`'s (fragment
-- creep_offer_rows); only `who=t` lines with a joined death count.
-- The cell is the offer's, from the line's own answers (`walk`, `ein`, `eh` as they stood when arriving first became possible), so it reads
-- the same on every arm and on logs before the shadow: `i` walk 0 or `o` above, then `c` ein or eh above 0, or `u` (creep_row.ts CastCell).
-- The shadow's own cell at its read is `vc`, which can differ; it is not the grouping.
-- Columns: arm, pos, cell, games, n (lines, no cast of the hero's: cg not 1), us (of those, paid to our team), p_team (us / n), then the
-- shadow (the `v*` fields, only where the creep row's cast pass ran: NULL on the stock arm and on logs before oha-cast-value-shadow):
-- wv (lines weighed), vk (would cast), add (would cast where the attack could still take the creep: vad 1), add_us and add_lost (of add,
-- paid to us, or not), add_g (add per game), add_mana (their summed pick mana per game), vg (mean gain on vk lines), and the vk=0
-- reasons: w_gain, w_floor, w_tower, w_gate (any of the cast's gates).
-- Params: as @creep_offers (like or batch required; from, until, back, fwd; comma lists ck, pid, hero).
-- ensure: ev_choice(cg, vk, va, vw, vc, vad, vgd, vgs, vp, vv, vb, vm, vt, vs, vsm)
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: creep_offer_rows
cv AS (
    SELECT o.*, r.arm, (CASE WHEN o.walk = 0 THEN 'i' ELSE 'o' END) || (CASE WHEN o.ein > 0 OR o.eh > 0 THEN 'c' ELSE 'u' END) AS cell,
        c.cg, c.vk, c.vw, c.vad, c.vv, c.vsm
    FROM creep_offer_rows o
    JOIN ev_choice c ON c.game_id = o.game_id AND c.seq = o.seq
    LEFT JOIN run_label r ON r.game_id = o.game_id
    WHERE o.who = 't' AND o.matched = 1
)
SELECT arm, pos, cell, count(DISTINCT game_id) AS games,
    coalesce(sum(coalesce(cg, 0) <> 1), 0) AS n,
    coalesce(sum(coalesce(cg, 0) <> 1 AND paid = 'us'), 0) AS us,
    round(1.0 * sum(coalesce(cg, 0) <> 1 AND paid = 'us') / nullif(sum(coalesce(cg, 0) <> 1), 0), 2) AS p_team,
    coalesce(sum(vk IS NOT NULL), 0) AS wv, coalesce(sum(vk = 1), 0) AS vk,
    coalesce(sum(vk = 1 AND vad = 1), 0) AS "add",
    coalesce(sum(vk = 1 AND vad = 1 AND paid = 'us'), 0) AS add_us,
    coalesce(sum(vk = 1 AND vad = 1 AND coalesce(paid, '') <> 'us'), 0) AS add_lost,
    round(1.0 * sum(vk = 1 AND vad = 1) / count(DISTINCT game_id), 2) AS add_g,
    round(1.0 * coalesce(sum(CASE WHEN vk = 1 AND vad = 1 THEN vsm END), 0) / count(DISTINCT game_id)) AS add_mana,
    round(avg(CASE WHEN vk = 1 THEN vv END), 1) AS vg,
    coalesce(sum(vk = 0 AND vw = 'gain'), 0) AS w_gain, coalesce(sum(vk = 0 AND vw = 'floor'), 0) AS w_floor,
    coalesce(sum(vk = 0 AND vw = 'tower'), 0) AS w_tower, coalesce(sum(vk = 0 AND vw NOT IN ('gain', 'floor', 'tower')), 0) AS w_gate
FROM cv
GROUP BY arm, pos, cell
ORDER BY arm, pos, cell
