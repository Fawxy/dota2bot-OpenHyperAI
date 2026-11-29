-- The primed harass cycle's shadow (slice oha-harass-shadow, harass_offer.ts): `ev=choice kind=harass`, one line per cycle the shadow
-- would have run. Per arm (the run label's arm part, else the file) and position, per game: cycles, each fate (ok, noreach, filled,
-- left, gone, retreat, dead, ended), the swings of the ok ones, those with a lure, and how many the real hero's own play also hit a
-- hero in (`real_hit`). `land` is ok over the cycles the hero kept (all but retreat, dead, ended).
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), until (default 600).
-- ensure: ev_choice(pid, kind, slot, hft, hhit, hlu, hrh, hst)
-- ensure: ev_bot(pid, pos)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
pos AS (SELECT b.game_id, b.pid, max(b.pos) AS pos FROM ev_bot b JOIN gm USING (game_id) GROUP BY b.game_id, b.pid),
c AS (
    SELECT gm.arm, p.pos, ch.*
    FROM ev_choice ch JOIN gm USING (game_id) LEFT JOIN pos p ON p.game_id = ch.game_id AND p.pid = ch.pid
    WHERE ch.kind = 'harass' AND ch.slot < coalesce(:until, 600)
),
g AS (SELECT arm, count(DISTINCT game_id) AS games FROM gm GROUP BY arm)
SELECT c.arm, c.pos, g.games,
    round(count(*) * 1.0 / g.games, 1) AS cycles,
    round(sum(c.hft = 'ok') * 1.0 / g.games, 1) AS ok,
    round(sum(c.hft = 'noreach') * 1.0 / g.games, 1) AS noreach,
    round(sum(c.hft = 'filled') * 1.0 / g.games, 1) AS filled,
    round(sum(c.hft = 'left') * 1.0 / g.games, 1) AS "left",
    round(sum(c.hft = 'gone') * 1.0 / g.games, 1) AS gone,
    round(sum(c.hft IN ('retreat', 'dead', 'ended')) * 1.0 / g.games, 1) AS cut,
    round(sum(CASE WHEN c.hft = 'ok' THEN c.hhit ELSE 0 END) * 1.0 / g.games, 1) AS swings,
    round(sum(c.hlu = 1) * 1.0 / g.games, 1) AS lure,
    round(sum(c.hrh = 1) * 1.0 / g.games, 1) AS real_hit,
    round(avg(c.hst), 0) AS step,
    round(sum(c.hft = 'ok') * 1.0 / max(1, sum(c.hft NOT IN ('retreat', 'dead', 'ended'))), 2) AS land
FROM c JOIN g USING (arm)
GROUP BY c.arm, c.pos
ORDER BY c.arm, c.pos;
