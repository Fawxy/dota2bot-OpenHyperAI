-- The leash shadow on the creep read (leash_shadow.ts, design 2026-12-11-leash-read.md s7 Q1): `ev=leash use=creep`. At `ph=act`, where
-- the hero began its attack on the creep, per arm and melee or ranged (a hero whose lowest snapshot attack range is 300 or under is melee):
-- the attacks, those inside someone's reach (`cl0` under 0), those the leash would have stood clear (`cl1` at least 0), the mean
-- clearance the leash recovers (`cl1 - cl0`, over the inside ones) and the mean walk it adds (`wk1 - wk0`, over the same).
-- `act` lines carry the hero's own place as the spot, so the walk the leash adds is its whole walk from there. `cl0` counts spells and
-- the enemy's step (`cla` is attack reach alone); an attack with no enemy in sight has no `cl0` and counts in `n` only.
-- Ours.CreepStand (slice oha-creep-stand): `given` the offer lines with `std` 1 (the verb was given the leash's spot), `ordered` the creep
-- row's last hits (`job=creep phase=end k=lh`) whose verb ordered a walk to it (`st` over 0) and `on_spot` those that ended within 30 of it
-- (`sd`), all under the same arm and reach. `cleared_share` is `cleared` over `inside`.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), until (default 600; the line's t).
-- ensure: ev_leash(use, pid, ph, cl0, cl1, wk0, wk1)
-- ensure: ev_snap(pid, ar)
-- ensure: ev_job(job, phase, k, pid, st, sd)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
ar AS (SELECT s.game_id, s.pid, min(s.ar) AS ar FROM ev_snap s JOIN gm USING (game_id) WHERE s.ar > 0 GROUP BY s.game_id, s.pid),
l AS (
    SELECT gm.arm, gm.game_id, CASE WHEN ar.ar <= 300 THEN 'melee' ELSE 'ranged' END AS reach, e.*
    FROM ev_leash e JOIN gm USING (game_id) LEFT JOIN ar ON ar.game_id = e.game_id AND ar.pid = e.pid
    WHERE e.use = 'creep' AND e.ph = 'act' AND e.t < coalesce(:until, 600)
),
o AS (
    SELECT gm.arm, CASE WHEN ar.ar <= 300 THEN 'melee' ELSE 'ranged' END AS reach, sum(e.std = 1) AS given
    FROM ev_leash e JOIN gm USING (game_id) LEFT JOIN ar ON ar.game_id = e.game_id AND ar.pid = e.pid
    WHERE e.use = 'creep' AND e.ph = 'offer' AND e.t < coalesce(:until, 600) GROUP BY 1, 2
),
j AS (
    SELECT gm.arm, CASE WHEN ar.ar <= 300 THEN 'melee' ELSE 'ranged' END AS reach, sum(e.st > 0) AS ordered, sum(e.st > 0 AND e.sd <= 30) AS on_spot
    FROM ev_job e JOIN gm USING (game_id) LEFT JOIN ar ON ar.game_id = e.game_id AND ar.pid = e.pid
    WHERE e.job = 'creep' AND e.phase = 'end' AND e.k = 'lh' AND e.t < coalesce(:until, 600) GROUP BY 1, 2
),
g AS (SELECT arm, count(DISTINCT game_id) AS games FROM gm GROUP BY arm)
SELECT l.arm, l.reach, g.games,
    count(*) AS n,
    sum(l.cl0 < 0) AS inside,
    round(sum(l.cl0 < 0) * 1.0 / max(1, sum(l.cl0 IS NOT NULL)), 3) AS inside_share,
    sum(l.cl0 < 0 AND l.cl1 >= 0) AS cleared,
    round(avg(CASE WHEN l.cl0 < 0 THEN l.cl1 - l.cl0 END), 1) AS recovers,
    round(avg(CASE WHEN l.cl0 < 0 THEN l.wk1 - l.wk0 END), 2) AS adds_walk,
    coalesce(o.given, 0) AS given, coalesce(j.ordered, 0) AS ordered, coalesce(j.on_spot, 0) AS on_spot
FROM l JOIN g USING (arm) LEFT JOIN o ON o.arm = l.arm AND o.reach = l.reach LEFT JOIN j ON j.arm = l.arm AND j.reach = l.reach
GROUP BY l.arm, l.reach
ORDER BY l.arm, l.reach;
