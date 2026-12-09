-- The buildings a team took, and the fights it won (ports the scratch post10.js): one row per game, team and band, from the taking
-- team's side. A building fall (ev=building_fall) is logged by its owner, so `team` took the falls whose owner is the other team.
-- Columns: file, game, label, arm, side (`test` the label's seat, `opp` the other, NULL with no seat: view run_label), team,
-- band (its first second; bands start at `from` and are `band` long, the last cut at `until`), tower1, tower2, tower3, tower4 (the base
-- towers), rax, taken (all of them), then won, won_built.
--   won        won fights whose first enemy death falls in the band (fragment won_fight holds the rule: the enemy lost at least 2
--              more heroes inside 20 s, one rout one fight). Deaths are the shared rule of fragment ep_death (the hero's last living
--              moment, a rise of 2 counted twice), where post10.js dated a death at the first snapshot after the respawn.
--   won_built  of those, the fights an enemy building fell in within 110 s of the first death (the owner is the enemy).
-- A band with nothing in it is a row of zeros. Params: like (a path fragment or run label) or batch (the exact run name), one is
-- required; from, until (default 600 and 1200); band seconds (default 300).
-- A few seconds a game.
-- ensure: ev_snap(pid, x, y, hp, deaths)
WITH RECURSIVE gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: ep_death
bt_bands(b) AS (
    SELECT coalesce(:from, 600) UNION ALL SELECT b + coalesce(:band, 300) FROM bt_bands WHERE b + coalesce(:band, 300) < coalesce(:until, 1200)
),
-- include: won_fight
SELECT gm.file, gm.game, gm.label, r.arm,
    CASE WHEN r.seat_team IS NULL THEN NULL WHEN r.seat_team = m.team THEN 'test' ELSE 'opp' END AS side,
    m.team, a.b AS band,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = 5 - m.team AND f.kind = 'tower' AND f.tier = 1
        AND f.t >= a.b AND f.t < min(a.b + coalesce(:band, 300), coalesce(:until, 1200))) AS tower1,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = 5 - m.team AND f.kind = 'tower' AND f.tier = 2
        AND f.t >= a.b AND f.t < min(a.b + coalesce(:band, 300), coalesce(:until, 1200))) AS tower2,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = 5 - m.team AND f.kind = 'tower' AND f.tier = 3
        AND f.t >= a.b AND f.t < min(a.b + coalesce(:band, 300), coalesce(:until, 1200))) AS tower3,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = 5 - m.team AND f.kind = 'tower' AND f.tier = 4
        AND f.t >= a.b AND f.t < min(a.b + coalesce(:band, 300), coalesce(:until, 1200))) AS tower4,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = 5 - m.team AND f.kind = 'rax'
        AND f.t >= a.b AND f.t < min(a.b + coalesce(:band, 300), coalesce(:until, 1200))) AS rax,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = 5 - m.team
        AND f.t >= a.b AND f.t < min(a.b + coalesce(:band, 300), coalesce(:until, 1200))) AS taken,
    (SELECT count(*) FROM bt_won w WHERE w.game_id = gm.game_id AND w.team = m.team
        AND w.t >= a.b AND w.t < a.b + coalesce(:band, 300)) AS won,
    (SELECT coalesce(sum(w.built), 0) FROM bt_won w WHERE w.game_id = gm.game_id AND w.team = m.team
        AND w.t >= a.b AND w.t < a.b + coalesce(:band, 300)) AS won_built
FROM gm CROSS JOIN (SELECT 2 AS team UNION ALL SELECT 3) m CROSS JOIN bt_bands a
LEFT JOIN run_label r ON r.game_id = gm.game_id
ORDER BY gm.file, gm.game, m.team, a.b
