-- How dangerous a second near the creep front is, by situation, from games the stock bots played (for the decision whether melee
-- side-lane cores should stand closer to their front): one hero-second is a row of fragment stand_hazard_rows, grouped by cell.
-- Units: seconds from :from to :until, every :step-th, where the hero is alive and playing, standing in its home lane (top or bot),
-- its lineup position is in :pos and its base attack range is at most :rg_max. :side picks the team: `opp` (the team that is not
-- the label's seat team, the stock script in our head-to-head batches), `test` (the seat team) or `both`; a game with no seat team
-- counts both teams under any value.
-- Cell: band (front_d, the distance to its own team's creep front: `a <300`, `b 300-499`, `c 500-799`, `d 800+`), partner (1 when a
-- live lane partner is within 900), e_reach (live enemy heroes whose own attack range plus :reach_buf covers the hero: 0, 1, 2 for
-- two or more), hpb (the hero's HP: `hi` 70% or more, `mid` 40-69, `lo` under 40).
-- The spot: the point :spot units from the hero's own creep front towards the hero (the hero's own position when it is nearer the
-- front), the front being the situation fragment's (ev_front, the hero's home lane). e_spot counts the live enemy heroes whose own
-- range plus :reach_buf reaches the spot (0, 1, 2 for two or more): the cover where a row sending the hero there would put it.
-- Columns: band, partner, e_reach, hpb, n (hero-seconds), games, heroes (distinct game and hero), hpl_h and hpl (mean HP lost over the
-- next :win seconds to heroes, and to anything), hit_share (share of the seconds with any HP lost to heroes in the window), died
-- (seconds followed by the hero's death within :dwin), died_k (that per 1,000 seconds). Consecutive seconds of one hero are not
-- independent, so `died` counts seconds before a death, not deaths.
-- `--p by=spot` groups by band, e_spot and hpb instead (no partner or e_reach column); the outcome columns are the same.
-- `--p rows=1` gives one row per second instead (stand_hazard_rows.sql): label, batch, arm, lineup, pid, hero, pos, team, sec,
-- front_d, band, partner, e_reach, e_spot, hpb, hp, e_d, a_near, spot_d (the hero's distance to the spot), hp_lost_h, hp_lost, died.
-- Params: like (a path fragment or run label; it also fills hero_sec, so pass it with batch) or batch (the exact run name), one is
-- required; from, until (default 60 and 600); step (2); pos (comma list, 1,3); rg_max (350); side (opp); win (5); dwin (8);
-- reach_buf (98); spot (150); by (hero, or spot); front_r (900, the front's radius in the situation fragment).
WITH gm AS MATERIALIZED (
    SELECT +g.game_id AS game_id, g.label, r.batch, r.lineup, r.arm, r.seat_team
    FROM games g JOIN run_label r ON r.game_id = g.game_id
    WHERE g.bots > 0 AND (g.file LIKE coalesce(:like, '') OR r.batch = :batch)
        AND g.game = (SELECT max(g2.game) FROM games g2 WHERE g2.file = g.file)
),
-- include: stand_hazard_rows
SELECT band, CASE WHEN :by = 'spot' THEN NULL ELSE partner END AS partner, CASE WHEN :by = 'spot' THEN NULL ELSE e_reach END AS e_reach,
    CASE WHEN :by = 'spot' THEN e_spot END AS e_spot, hpb, count(*) AS n, count(DISTINCT game_id) AS games,
    count(DISTINCT game_id || ':' || pid) AS heroes,
    round(avg(hp_lost_h), 1) AS hpl_h, round(avg(hp_lost), 1) AS hpl, round(avg(hp_lost_h > 0), 3) AS hit_share,
    sum(died) AS died, round(1000.0 * sum(died) / count(*), 1) AS died_k
FROM sh_rows
GROUP BY 1, 2, 3, 4, hpb
ORDER BY 1, 2, 3, 4, CASE hpb WHEN 'hi' THEN 0 WHEN 'mid' THEN 1 ELSE 2 END
