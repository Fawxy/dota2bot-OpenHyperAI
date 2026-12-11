-- Whether the enemy that bound an exit or a refusal went on to hit our hero (Ours.HarassExit; design 2026-12-11-leash-read.md s7 Q2). One row per
-- harass exit (`ev=choice kind=harass_exit`; `real` for the switch's own `go=1`, `would` for the off arm's shadow) and per start refusal
-- (`kind=harass why=closing`; `real` for `src=own`, `would` for `src=shadow`: the off arm's, or a shadow cycle's). Fields as logged (leash_shadow.ts
-- `Detail`): `cdur` seconds the enemy came at us without a break (its own motion), `lure` a hurt creep of ours near it, `ldue` that creep's due,
-- `ein` inside its own reach without the step, `epos` its lane position by OHA's `GetPosition` (an estimate for an enemy hero), `eat` its attack
-- target (log only: unchecked for an enemy hero).
-- `hit3`: 1 when a hero damaged ours in (t, t + 3] (view hp_loss, sources with `hero`: the damage flag of any enemy hero, since no snapshot names the
-- attacker's pid, so a second enemy near counts); `hl5`: HP-% lost to heroes in (t, t + 5].
-- Params: lbl (LIKE pattern on games.label); grp (0 or absent: one row per event; 1: grouped by arm, kind, real, `cband` of cdur (0-0.4, 0.4-1,
-- 1+), lure, ein and `pos` (core 1-3, support 4-5, unk), with `n`, `hit3` (count), `hit3_pct`, mean `hl5` and `harmed` (hl5 over 15)).
-- ensure: ev_choice(kind, why, src, go, cdur, lure, ldue, ein, epos, eat)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), '-') AS arm FROM games WHERE bots > 0 AND label LIKE :lbl),
e AS MATERIALIZED (
    SELECT gm.arm, gm.file, c.game_id, c.pid, c.t,
        CASE WHEN c.kind = 'harass_exit' THEN 'exit' ELSE 'refusal' END AS kind,
        CASE WHEN c.src = 'own' THEN 'real' ELSE 'would' END AS real,
        c.cdur, c.lure, c.ldue, c.ein, c.epos, c.eat,
        CASE WHEN c.cdur IS NULL THEN 'unk' WHEN c.cdur < 0.4 THEN '0-0.4' WHEN c.cdur < 1 THEN '0.4-1' ELSE '1+' END AS cband,
        CASE WHEN c.epos IS NULL THEN 'unk' WHEN c.epos <= 3 THEN 'core' ELSE 'support' END AS pos
    FROM ev_choice c JOIN gm USING (game_id)
    WHERE c.t < 600 AND ((c.kind = 'harass_exit') OR (c.kind = 'harass' AND c.why = 'closing'))
),
h AS (
    SELECT e.*,
        coalesce(sum(CASE WHEN p.src LIKE '%hero%' THEN p.loss END), 0) AS hl5,
        coalesce(max(CASE WHEN p.src LIKE '%hero%' AND p.t <= e.t + 3 AND p.loss > 0 THEN 1 END), 0) AS hit3
    FROM e LEFT JOIN hp_loss p ON p.game_id = e.game_id AND p.pid = e.pid AND p.t > e.t AND p.t <= e.t + 5
    GROUP BY e.game_id, e.pid, e.t, e.kind, e.real
)
SELECT arm, kind, real, file, pid, round(t, 1) AS t, cdur, lure, ldue, ein, epos, eat, cband, pos, 1 AS n, hit3, round(hl5, 1) AS hl5, hl5 > 15 AS harmed
FROM h WHERE coalesce(:grp, 0) = 0
UNION ALL
SELECT arm, kind, real, NULL, NULL, NULL, NULL, coalesce(lure, 0), NULL, coalesce(ein, 0), NULL, NULL, cband, pos, count(*), sum(hit3), round(avg(hl5), 1), sum(hl5 > 15)
FROM h WHERE coalesce(:grp, 0) = 1 GROUP BY arm, kind, real, cband, coalesce(lure, 0), coalesce(ein, 0), pos
ORDER BY 1, 2, 3, 13, 8, 10;
