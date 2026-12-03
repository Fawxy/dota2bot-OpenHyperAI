-- Fragment (`-- include: stand_hazard_rows`): the hero-seconds of @stand_hazard with their situation and what followed. The including
-- query defines `gm(game_id, label, batch, lineup, arm, seat_team)` first (as row_starts.sql does) and fills hero_sec for gm's games.
-- CTE `sh_rows(game_id, label, batch, arm, lineup, pid, hero, pos, team, sec, front_d, band, partner, e_reach, hpb, hp, e_d, a_near,
-- spot_d, e_spot, hp_lost_h, hp_lost, died)`; the columns and params are @stand_hazard's. e_reach is counted by the enemies' own range (fragment
-- situation with reach_by `their`), done here because the fragment reads that from a param and a named query cannot set one.
-- The spot is the point :spot units (default 150) from the hero's own creep front towards the hero, the hero's own position when it
-- is nearer the front than that; the front is the fragment situation's (sit_front: fx, fy). e_spot counts the enemies reaching the spot the way e_reach
-- counts those reaching the hero; spot_d is the hero's distance to it.
-- Ends with a comma.
-- ensure: ev_bot(pid, team, pos)
sh_par AS (
    SELECT coalesce(:from, 60) AS lo, coalesce(:until, 600) AS hi, coalesce(:step, 2) AS step, coalesce(:win, 5) AS win,
        coalesce(:dwin, 8) AS dwin, coalesce(:rg_max, 350) AS rg_max, coalesce(:pos, '1,3') AS pos, coalesce(:side, 'opp') AS side,
        coalesce(:reach_buf, 98) AS buf, coalesce(:spot, 150) AS spot
),
sit_at AS (
    SELECT h.game_id, h.pid, h.sec AS t
    FROM gm CROSS JOIN sh_par p JOIN hero_sec h ON h.game_id = gm.game_id
    JOIN lineup lp ON lp.game_id = h.game_id AND lp.pid = h.pid
    WHERE h.sec >= p.lo AND h.sec <= p.hi AND h.sec % p.step = 0 AND h.live AND h.lane IN ('top', 'bot')
        AND instr(',' || p.pos || ',', ',' || lp.pos || ',') > 0
        AND (gm.seat_team IS NULL OR p.side = 'both' OR (p.side = 'opp' AND h.team <> gm.seat_team) OR (p.side = 'test' AND h.team = gm.seat_team))
),
-- include: situation
-- include: ep_death
sh_s0 AS MATERIALIZED (
    SELECT s.game_id, s.pid, s.t, s.sec, s.team, s.hero, s.hp, s.front_d, s.e_d, s.a_near, s.p_live, s.p_d, h.x, h.y, fr.fx, fr.fy,
        sqrt((h.x - fr.fx) * (h.x - fr.fx) + (h.y - fr.fy) * (h.y - fr.fy)) AS fd
    FROM situation s JOIN hero_sec h ON h.game_id = s.game_id AND h.pid = s.pid AND h.sec = s.sec
    JOIN sit_front fr ON fr.game_id = s.game_id AND fr.pid = s.pid AND fr.t = s.t
    CROSS JOIN sh_par p
    WHERE s.live AND s.lane = s.home AND s.home IN ('top', 'bot') AND s.rg <= p.rg_max AND s.front_d IS NOT NULL AND s.hp IS NOT NULL
),
sh_s AS MATERIALIZED (
    SELECT s.*, CASE WHEN s.fd <= p.spot THEN s.x ELSE s.fx + (s.x - s.fx) * p.spot / s.fd END AS sx,
        CASE WHEN s.fd <= p.spot THEN s.y ELSE s.fy + (s.y - s.fy) * p.spot / s.fd END AS sy
    FROM sh_s0 s CROSS JOIN sh_par p
),
sh_reach AS (
    SELECT s.game_id, s.pid, s.t,
        sum((o.x - s.x) * (o.x - s.x) + (o.y - s.y) * (o.y - s.y) <= (ob.range + p.buf) * (ob.range + p.buf)) AS n,
        sum((o.x - s.sx) * (o.x - s.sx) + (o.y - s.sy) * (o.y - s.sy) <= (ob.range + p.buf) * (ob.range + p.buf)) AS n_spot
    FROM sh_s s CROSS JOIN sh_par p
    JOIN hero_sec o ON o.game_id = s.game_id AND o.sec = s.sec AND o.team <> s.team AND o.live
    JOIN hero_base ob ON ob.hero = o.hero
    GROUP BY s.game_id, s.pid, s.t
),
sh_hl AS MATERIALIZED (
    SELECT l.game_id, l.pid, l.t, l.loss_hp, l.hit
    FROM gm CROSS JOIN hp_loss l ON l.game_id = gm.game_id
),
sh_lost AS (
    SELECT s.game_id, s.pid, s.t, coalesce(sum(CASE WHEN l.hit THEN l.loss_hp END), 0) AS hp_lost_h, coalesce(sum(l.loss_hp), 0) AS hp_lost
    FROM sh_s s CROSS JOIN sh_par p
    LEFT JOIN sh_hl l ON l.game_id = s.game_id AND l.pid = s.pid AND l.t > s.t AND l.t <= s.t + p.win
    GROUP BY s.game_id, s.pid, s.t
),
sh_rows AS (
    SELECT s.game_id, gm.label, gm.batch, gm.arm, gm.lineup, s.pid, s.hero, lp.pos, s.team, s.sec, s.front_d,
        CASE WHEN s.front_d < 300 THEN 'a <300' WHEN s.front_d < 500 THEN 'b 300-499' WHEN s.front_d < 800 THEN 'c 500-799' ELSE 'd 800+' END AS band,
        coalesce(s.p_live > 0 AND s.p_d <= 900, 0) AS partner,
        min(coalesce(r.n, 0), 2) AS e_reach,
        CASE WHEN s.hp >= 70 THEN 'hi' WHEN s.hp >= 40 THEN 'mid' ELSE 'lo' END AS hpb,
        s.hp, s.e_d, s.a_near, CAST(round(CASE WHEN s.fd <= p.spot THEN 0 ELSE s.fd - p.spot END) AS INTEGER) AS spot_d,
        min(coalesce(r.n_spot, 0), 2) AS e_spot, w.hp_lost_h, w.hp_lost,
        EXISTS (SELECT 1 FROM ep_death d WHERE d.game_id = s.game_id AND d.pid = s.pid AND d.t > s.t AND d.t <= s.t + p.dwin) AS died
    FROM sh_s s CROSS JOIN sh_par p
    JOIN gm ON gm.game_id = s.game_id
    JOIN lineup lp ON lp.game_id = s.game_id AND lp.pid = s.pid
    JOIN sh_lost w ON w.game_id = s.game_id AND w.pid = s.pid AND w.t = s.t
    LEFT JOIN sh_reach r ON r.game_id = s.game_id AND r.pid = s.pid AND r.t = s.t
),
