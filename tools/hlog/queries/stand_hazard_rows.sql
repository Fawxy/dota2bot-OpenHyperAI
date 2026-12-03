-- One row per hero-second of @stand_hazard (`--p rows=1`), to trace one case. Units, cells and params are @stand_hazard's.
-- Columns: label, batch, arm, lineup, pid, hero, pos, team, sec, front_d, band, partner, e_reach, e_spot, hpb, hp, e_d, a_near, spot_d, hp_lost_h,
-- spot_d (distance to the spot), e_spot (enemies reaching it), hp_lost (HP lost in the next :win seconds, to heroes and to anything), died (1 when it died within :dwin).
WITH gm AS MATERIALIZED (
    SELECT +g.game_id AS game_id, g.label, r.batch, r.lineup, r.arm, r.seat_team
    FROM games g JOIN run_label r ON r.game_id = g.game_id
    WHERE g.bots > 0 AND (g.file LIKE coalesce(:like, '') OR r.batch = :batch)
        AND g.game = (SELECT max(g2.game) FROM games g2 WHERE g2.file = g.file)
),
-- include: stand_hazard_rows
SELECT label, batch, arm, lineup, pid, hero, pos, team, sec, front_d, band, partner, e_reach, e_spot, hpb, hp, e_d, a_near, spot_d, hp_lost_h, hp_lost, died
FROM sh_rows
ORDER BY label, pid, sec
