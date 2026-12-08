-- The after-10:00 laning line and its guards (master docs/proposals/2026-12-09-after-the-laning-stage.md s1.1, s3): one row per game and
-- team, over the game seconds [from, until), from that team's side.
-- Columns: file, game, label, arm, side (`test` the label's seat, `opp` the other, NULL with no seat: view run_label), team, logged_until,
-- then the line, all read as fragment creep_paid_rows reads them (how a reach is measured is in its header):
--   theirs      the other team's lane creeps that died in the window
--   t_lh        those a hero of `team` last-hit; share = t_lh / theirs (NULL with no creep)
--   t_none      those that died with no live hero of `team` within 1,500 (band `none`)
--   c300        those that died with a pos 1-3 hero of `team` within 300 of attack reach (cband in, r150 or r300); c300_lh the ones of
--               them it last-hit, c300_share their share (NULL with none)
-- and the guards:
--   n_lh        neutrals last-hit by a hero of `team` (view unit_life's neutral rows, fragment unit_life_neutral: a neutral counts when
--               its t1 is in the window and its killer is a hero of `team`; a neutral nobody's log names a killer of is in no team's count)
--   lh_tot      the team's last hits, lane and neutral: each hero's `lh` at its last snapshot at or before `until` less the one at or
--               before `from`, summed. t_lh and n_lh are its two parts as the creep log has them; lh_rest = lh_tot - t_lh - n_lh is what the
--               creep log does not place; on post1 (stock, 12 team-games) it is about 15 per cent of lh_tot, and its cause is not
--               established (it may hold last hits of the team's own creeps, which the log reads as no one's, or neutrals no line named)
--   deaths      the team's hero deaths in the window (fragment ep_death: a hero's last living moment)
--   bldg_lost   the team's buildings that fell in the window (ev=building_fall)
-- The creep log covers 0:00 to `Telemetry.CreepDeathUntil` (default 720 s; set with `--set Humaniser.Telemetry.CreepDeathUntil=<s>`, which
-- games.set holds), and to where the game stopped. `logged_until` is the lesser of the two; when `until` is past it the log cannot say how
-- many creeps or neutrals died in the window, so theirs, t_lh, t_none, c300, c300_lh, shares, n_lh and lh_rest are NULL, not 0. lh_tot, deaths and
-- bldg_lost come from snapshots and building lines, which are logged all game, so they are read whatever logged_until is.
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (default 600 and 1200).
-- Seconds a game.
-- default: from=600 until=1200
-- ensure: ev_snap(pid, lh, hp, x, y, deaths)
-- ensure: ev_building_fall(team)
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: creep_paid_rows
-- include: unit_life_neutral
-- include: ep_death
al_cov AS (
    SELECT game_id, min(coalesce(CASE WHEN instr("set", 'CreepDeathUntil=') > 0
        THEN CAST(substr("set", instr("set", 'CreepDeathUntil=') + 16) AS REAL) END, 720), max_t) AS logged_until
    FROM games WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id
),
al_cp AS (
    SELECT game_id, team, count(*) AS theirs, sum(how = 'lh') AS t_lh, sum(band = 'none') AS t_none,
        sum(cband IN ('in', 'r150', 'r300')) AS c300, sum(cband IN ('in', 'r150', 'r300') AND how = 'lh') AS c300_lh
    FROM creep_paid_rows WHERE whose = 'theirs' GROUP BY game_id, team
),
al_neut AS (
    SELECT n.game_id, b.team, count(*) AS n_lh FROM ul_nlife n JOIN cp_hb b ON b.game_id = n.game_id AND b.pid = n.by_pid
    WHERE n.by_kind = 'hero' AND n.t1 >= coalesce(:from, 600) AND n.t1 < coalesce(:until, 1200) GROUP BY n.game_id, b.team
),
al_lh AS (
    SELECT b.game_id, b.team, sum(
        coalesce((SELECT s.lh FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:until, 1200) ORDER BY s.t DESC LIMIT 1), 0)
        - coalesce((SELECT s.lh FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:from, 600) ORDER BY s.t DESC LIMIT 1), 0)) AS lh_tot
    FROM cp_hb b GROUP BY b.game_id, b.team
),
al_dead AS (
    SELECT d.game_id, b.team, sum(d.n) AS deaths FROM ep_death d JOIN cp_hb b ON b.game_id = d.game_id AND b.pid = d.pid
    WHERE d.t >= coalesce(:from, 600) AND d.t < coalesce(:until, 1200) GROUP BY d.game_id, b.team
)
SELECT gm.file, gm.game, gm.label, r.arm,
    CASE WHEN r.seat_team IS NULL THEN NULL WHEN r.seat_team = m.team THEN 'test' ELSE 'opp' END AS side,
    m.team, cov.logged_until,
    CASE WHEN ok.v THEN coalesce(c.theirs, 0) END AS theirs, CASE WHEN ok.v THEN coalesce(c.t_lh, 0) END AS t_lh,
    CASE WHEN ok.v AND c.theirs > 0 THEN round(1.0 * c.t_lh / c.theirs, 3) END AS share,
    CASE WHEN ok.v THEN coalesce(c.t_none, 0) END AS t_none,
    CASE WHEN ok.v THEN coalesce(c.c300, 0) END AS c300, CASE WHEN ok.v THEN coalesce(c.c300_lh, 0) END AS c300_lh,
    CASE WHEN ok.v AND c.c300 > 0 THEN round(1.0 * c.c300_lh / c.c300, 3) END AS c300_share,
    CASE WHEN ok.v THEN coalesce(nu.n_lh, 0) END AS n_lh, coalesce(l.lh_tot, 0) AS lh_tot,
    CASE WHEN ok.v THEN coalesce(l.lh_tot, 0) - coalesce(c.t_lh, 0) - coalesce(nu.n_lh, 0) END AS lh_rest,
    coalesce(dd.deaths, 0) AS deaths,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = m.team
        AND f.t >= coalesce(:from, 600) AND f.t < coalesce(:until, 1200)) AS bldg_lost
FROM gm CROSS JOIN (SELECT 2 AS team UNION ALL SELECT 3) m
JOIN al_cov cov ON cov.game_id = gm.game_id
LEFT JOIN (SELECT game_id, coalesce(:until, 1200) <= logged_until AS v FROM al_cov) ok ON ok.game_id = gm.game_id
LEFT JOIN al_cp c ON c.game_id = gm.game_id AND c.team = m.team
LEFT JOIN al_neut nu ON nu.game_id = gm.game_id AND nu.team = m.team
LEFT JOIN al_lh l ON l.game_id = gm.game_id AND l.team = m.team
LEFT JOIN al_dead dd ON dd.game_id = gm.game_id AND dd.team = m.team
LEFT JOIN run_label r ON r.game_id = gm.game_id
ORDER BY gm.file, gm.game, m.team
