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
--   kills       the team's kill counter over the window (each hero's ev_snap `kills` at its last snapshot at or before `until` less the
--               one at or before `from`, summed); assists the same on ev_snap `as`, NULL in a log that has no `as` (before it was logged)
--   nw_gain     net worth gained over the window, read the same way on ev_snap `nw`; nw_gain_cores that of pos 1-3
--   bldg_lost   the team's buildings that fell in the window (ev=building_fall)
--   trips       the team's farm-loop camp trips that left in the window (ev=camp_trip `left`), trips_cleared those ending `cleared`,
--               trips_lane those begun at a lane front (`orig=lane`), trip_lh the last hits made on them (`kills`)
-- and the label's parts for pairing (view run_label): game_id, batch, lineup, seat_team, rep.
-- The creep log covers 0:00 to `Telemetry.CreepDeathUntil` (default 720 s; set with `--set Humaniser.Telemetry.CreepDeathUntil=<s>`, which
-- games.set holds), and to where the game stopped. An arm that bakes its overrides into general.lua (a host arm) has no `set`, so the
-- log is also asked: a unit line (ev=unit_seen, ev=unit_gone, ev=creep_death) after the declared end means the creep log ran on, and
-- it is then read as covered to 30 s past the last such line (a wave spawns every 30 s, so a running creep log is never quiet longer).
-- `logged_until` is the lesser of that and the game's end; when `until` is past it the log cannot say how
-- many creeps or neutrals died in the window, so theirs, t_lh, t_none, c300, c300_lh, shares, n_lh and lh_rest are NULL, not 0. lh_tot, deaths,
-- kills, nw_gain, trips and bldg_lost come from lines logged all game, so they are read whatever logged_until is.
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (default 600 and 1200).
-- Seconds a game.
-- default: from=600 until=1200
-- ensure: ev_snap(pid, lh, hp, x, y, deaths, kills, as, nw)
-- ensure: ev_camp_trip(pid, why, orig, left, kills)
-- ensure: ev_unit_seen(team)
-- ensure: ev_unit_gone(team)
-- ensure: ev_creep_death(team)
-- ensure: ev_building_fall(team)
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: creep_paid_rows
-- include: unit_life_neutral
-- include: ep_death
al_cov AS (
    SELECT game_id, CASE WHEN last_unit > declared THEN min(last_unit + 30, max_t) ELSE min(declared, max_t) END AS logged_until FROM (
        SELECT g.game_id, g.max_t, coalesce(CASE WHEN instr(g."set", 'CreepDeathUntil=') > 0
                THEN CAST(substr(g."set", instr(g."set", 'CreepDeathUntil=') + 16) AS REAL) END, 720) AS declared,
            max(coalesce((SELECT max(t) FROM ev_unit_seen u WHERE u.game_id = g.game_id), 0),
                coalesce((SELECT max(t) FROM ev_unit_gone u WHERE u.game_id = g.game_id), 0),
                coalesce((SELECT max(t) FROM ev_creep_death u WHERE u.game_id = g.game_id), 0)) AS last_unit
        FROM games g WHERE g.game_id IN (SELECT game_id FROM gm))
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
al_ctr AS (
    SELECT game_id, team, sum(lh1 - lh0) AS lh_tot, sum(k1 - k0) AS kills, CASE WHEN count(a1) > 0 THEN sum(coalesce(a1, 0) - coalesce(a0, 0)) END AS assists,
        sum(nw1 - nw0) AS nw_gain, sum(CASE WHEN pos <= 3 THEN nw1 - nw0 ELSE 0 END) AS nw_gain_cores
    FROM (SELECT b.game_id, b.team, b.pos,
            coalesce((SELECT s.lh FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:until, 1200) ORDER BY s.t DESC LIMIT 1), 0) AS lh1,
            coalesce((SELECT s.lh FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:from, 600) ORDER BY s.t DESC LIMIT 1), 0) AS lh0,
            coalesce((SELECT s.kills FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:until, 1200) ORDER BY s.t DESC LIMIT 1), 0) AS k1,
            coalesce((SELECT s.kills FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:from, 600) ORDER BY s.t DESC LIMIT 1), 0) AS k0,
            (SELECT s."as" FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:until, 1200) ORDER BY s.t DESC LIMIT 1) AS a1,
            (SELECT s."as" FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:from, 600) ORDER BY s.t DESC LIMIT 1) AS a0,
            coalesce((SELECT s.nw FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:until, 1200) ORDER BY s.t DESC LIMIT 1), 0) AS nw1,
            coalesce((SELECT s.nw FROM ev_snap s WHERE s.game_id = b.game_id AND s.pid = b.pid AND s.t <= coalesce(:from, 600) ORDER BY s.t DESC LIMIT 1), 0) AS nw0
        FROM cp_hb b)
    GROUP BY game_id, team
),
al_trip AS (
    SELECT c.game_id, b.team, count(*) AS trips, sum(c.why = 'cleared') AS trips_cleared, sum(c.orig = 'lane') AS trips_lane, sum(coalesce(c.kills, 0)) AS trip_lh
    FROM ev_camp_trip c JOIN cp_hb b ON b.game_id = c.game_id AND b.pid = c.pid
    WHERE c."left" >= coalesce(:from, 600) AND c."left" < coalesce(:until, 1200) GROUP BY c.game_id, b.team
),
al_dead AS (
    SELECT d.game_id, b.team, sum(d.n) AS deaths FROM ep_death d JOIN cp_hb b ON b.game_id = d.game_id AND b.pid = d.pid
    WHERE d.t >= coalesce(:from, 600) AND d.t < coalesce(:until, 1200) GROUP BY d.game_id, b.team
)
SELECT gm.game_id, gm.file, gm.game, gm.label, r.batch, r.lineup, r.arm, r.seat_team, r.rep,
    CASE WHEN r.seat_team IS NULL THEN NULL WHEN r.seat_team = m.team THEN 'test' ELSE 'opp' END AS side,
    m.team, cov.logged_until,
    CASE WHEN ok.v THEN coalesce(c.theirs, 0) END AS theirs, CASE WHEN ok.v THEN coalesce(c.t_lh, 0) END AS t_lh,
    CASE WHEN ok.v AND c.theirs > 0 THEN round(1.0 * c.t_lh / c.theirs, 3) END AS share,
    CASE WHEN ok.v THEN coalesce(c.t_none, 0) END AS t_none,
    CASE WHEN ok.v THEN coalesce(c.c300, 0) END AS c300, CASE WHEN ok.v THEN coalesce(c.c300_lh, 0) END AS c300_lh,
    CASE WHEN ok.v AND c.c300 > 0 THEN round(1.0 * c.c300_lh / c.c300, 3) END AS c300_share,
    CASE WHEN ok.v THEN coalesce(nu.n_lh, 0) END AS n_lh, coalesce(l.lh_tot, 0) AS lh_tot,
    CASE WHEN ok.v THEN coalesce(l.lh_tot, 0) - coalesce(c.t_lh, 0) - coalesce(nu.n_lh, 0) END AS lh_rest,
    coalesce(dd.deaths, 0) AS deaths, coalesce(l.kills, 0) AS kills, l.assists, coalesce(l.nw_gain, 0) AS nw_gain, coalesce(l.nw_gain_cores, 0) AS nw_gain_cores,
    coalesce(tr.trips, 0) AS trips, coalesce(tr.trips_cleared, 0) AS trips_cleared, coalesce(tr.trips_lane, 0) AS trips_lane, coalesce(tr.trip_lh, 0) AS trip_lh,
    (SELECT count(*) FROM ev_building_fall f WHERE f.game_id = gm.game_id AND f.team = m.team
        AND f.t >= coalesce(:from, 600) AND f.t < coalesce(:until, 1200)) AS bldg_lost
FROM gm CROSS JOIN (SELECT 2 AS team UNION ALL SELECT 3) m
JOIN al_cov cov ON cov.game_id = gm.game_id
LEFT JOIN (SELECT game_id, coalesce(:until, 1200) <= logged_until AS v FROM al_cov) ok ON ok.game_id = gm.game_id
LEFT JOIN al_cp c ON c.game_id = gm.game_id AND c.team = m.team
LEFT JOIN al_neut nu ON nu.game_id = gm.game_id AND nu.team = m.team
LEFT JOIN al_ctr l ON l.game_id = gm.game_id AND l.team = m.team
LEFT JOIN al_trip tr ON tr.game_id = gm.game_id AND tr.team = m.team
LEFT JOIN al_dead dd ON dd.game_id = gm.game_id AND dd.team = m.team
LEFT JOIN run_label r ON r.game_id = gm.game_id
ORDER BY gm.file, gm.game, m.team
