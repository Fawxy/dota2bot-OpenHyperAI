-- The pressure a team put on the enemy's heroes (master docs/proposals/2026-12-02-what-a-row-takes.md s3 item 1): one row per
-- game and pressing team, over the game seconds [:from, :to) (default 0 to 600). `pressure.js` pairs these rows on against off.
-- Columns: game_id, file, batch, lineup, arm, seat_team, rep (view run_label), team (the pressing team), side (test: the label's seat;
-- opp; NULL with no seat), then
--   hp, hp_top, hp_mid, hp_bot, hp_away   HP the other team's heroes lost in seconds a hero damaged them (view hp_loss with
--                                         `hit`: the whole second's loss, so a creep's share of a mixed second is in it; a
--                                         death counts what was left), split by the lane the victim stood in (hero_sec's lane;
--                                         away: jungle, river or base). NULL for a game whose build logs no HP value (`hv`)
--   hp_pct                                the same in HP-% points (every build)
--   atk_p1 .. atk_p5                      live seconds a hero of that lineup position spent attacking an enemy hero (hero_sec)
--   ka, ka_killed                         kill attempts begun in the window (fragment ep_kill), and those that killed
--   ka_p1 .. ka_p5                        attempts a hero of that position took part in (attacked the target during the run)
--   ka_core, ka_sup                       attempts a core (pos 1-3) or a support (pos 4-5) took part in
--   kills                                 the team's kill counter (ev_snap kills) at the last snapshot at or before :to
--   nw, lh, dn, deaths                    the team's net worth, last hits, denies and deaths (ev_snap), each hero's last snapshot
--                                         at or before :to summed; a total from the start of the game, :from does not cut it
--   nw_p1 .. nw_p5, lh_p1 .. lh_p5,       the same net worth, last hits and deaths of the hero at that lineup position (ev=bot pos)
--   deaths_p1 .. deaths_p5
-- A spell names no target in the logs, so seconds and attempts count attacks only; HP lost to a spell alone is in hp only when
-- the damage flag set (`hit`). Params: batch (one run name or several, comma separated), from, to. Reads hero_sec as it is: fill it
-- first (store.fillHeroSec; with `q`, also pass --p like=<a fragment of the batch's files>).
-- ensure: ev_snap(kills, nw, lh, dn, deaths)
WITH gm AS MATERIALIZED (
    SELECT +g.game_id AS game_id, g.file, r.batch, r.lineup, r.arm, r.seat_team, r.rep
    FROM games g JOIN run_label r ON r.game_id = g.game_id
    WHERE g.bots > 0 AND instr(',' || :batch || ',', ',' || r.batch || ',') > 0
        AND g.game = (SELECT max(g2.game) FROM games g2 WHERE g2.file = g.file)
),
-- An attempt begun before :to may end, and its target die, after it.
ep_win AS (SELECT -1e9 AS lo, coalesce(:to, 600) + 60 AS hi),
-- include: ep_kill
pw AS (SELECT coalesce(:from, 0) AS lo, coalesce(:to, 600) AS hi),
teams AS (SELECT gm.*, t.team FROM gm CROSS JOIN (SELECT 2 AS team UNION ALL SELECT 3) t),
sec AS (
    SELECT h.game_id, h.team,
        sum(h.pos = 1 AND h.hits IS NOT NULL) AS atk_p1, sum(h.pos = 2 AND h.hits IS NOT NULL) AS atk_p2,
        sum(h.pos = 3 AND h.hits IS NOT NULL) AS atk_p3, sum(h.pos = 4 AND h.hits IS NOT NULL) AS atk_p4,
        sum(h.pos = 5 AND h.hits IS NOT NULL) AS atk_p5
    FROM gm CROSS JOIN pw CROSS JOIN hero_sec h ON h.game_id = gm.game_id
    WHERE h.live AND h.sec >= pw.lo AND h.sec < pw.hi
    GROUP BY h.game_id, h.team
),
hp AS (
    SELECT l.game_id, 5 - v.team AS team,
        CASE WHEN count(*) = count(l.loss_hp) THEN sum(l.loss_hp) END AS hp,
        CASE WHEN count(*) = count(l.loss_hp) THEN coalesce(sum(CASE WHEN v.lane = 'top' THEN l.loss_hp END), 0) END AS hp_top,
        CASE WHEN count(*) = count(l.loss_hp) THEN coalesce(sum(CASE WHEN v.lane = 'mid' THEN l.loss_hp END), 0) END AS hp_mid,
        CASE WHEN count(*) = count(l.loss_hp) THEN coalesce(sum(CASE WHEN v.lane = 'bot' THEN l.loss_hp END), 0) END AS hp_bot,
        CASE WHEN count(*) = count(l.loss_hp) THEN coalesce(sum(CASE WHEN v.lane IS NULL OR v.lane NOT IN ('top', 'mid', 'bot') THEN l.loss_hp END), 0) END AS hp_away,
        sum(l.loss) AS hp_pct
    FROM gm CROSS JOIN pw CROSS JOIN hp_loss l ON l.game_id = gm.game_id
    JOIN hero_sec v ON v.game_id = l.game_id AND v.pid = l.pid AND v.sec = CAST(round(l.t) AS INTEGER)
    WHERE l.hit AND l.t >= pw.lo AND l.t < pw.hi
    GROUP BY l.game_id, 5 - v.team
),
att AS (
    SELECT k.game_id, k.team, k.tpid, k.t0, k.killed,
        max(w.pos = 1) AS p1, max(w.pos = 2) AS p2, max(w.pos = 3) AS p3, max(w.pos = 4) AS p4, max(w.pos = 5) AS p5,
        max(w.pos BETWEEN 1 AND 3) AS pc, max(w.pos BETWEEN 4 AND 5) AS ps
    FROM ep_kill k CROSS JOIN pw
    JOIN ep_hit h ON h.game_id = k.game_id AND h.team = k.team AND h.tpid = k.tpid AND h.sec BETWEEN k.t0 AND k.t1
    JOIN ep_who w ON w.game_id = h.game_id AND w.pid = h.apid
    WHERE k.t0 >= pw.lo AND k.t0 < pw.hi
    GROUP BY k.game_id, k.team, k.tpid, k.t0
),
ka AS (
    SELECT game_id, team, count(*) AS ka, sum(killed) AS ka_killed, coalesce(sum(p1), 0) AS ka_p1, coalesce(sum(p2), 0) AS ka_p2,
        coalesce(sum(p3), 0) AS ka_p3, coalesce(sum(p4), 0) AS ka_p4, coalesce(sum(p5), 0) AS ka_p5,
        coalesce(sum(pc), 0) AS ka_core, coalesce(sum(ps), 0) AS ka_sup
    FROM att GROUP BY game_id, team
),
kl AS (
    SELECT w.game_id, w.team, sum((SELECT s.kills FROM ev_snap s WHERE s.game_id = w.game_id AND s.pid = w.pid AND s.t <= pw.hi
            AND s.kills IS NOT NULL ORDER BY s.t DESC LIMIT 1)) AS kills
    FROM ep_who w CROSS JOIN pw GROUP BY w.game_id, w.team
),
hero_gain AS (
    SELECT w.game_id, w.team, w.pos,
        (SELECT s.nw FROM ev_snap s WHERE s.game_id = w.game_id AND s.pid = w.pid AND s.t <= pw.hi AND s.nw IS NOT NULL ORDER BY s.t DESC, s.seq DESC LIMIT 1) AS nw,
        (SELECT s.lh FROM ev_snap s WHERE s.game_id = w.game_id AND s.pid = w.pid AND s.t <= pw.hi AND s.lh IS NOT NULL ORDER BY s.t DESC, s.seq DESC LIMIT 1) AS lh,
        (SELECT s.dn FROM ev_snap s WHERE s.game_id = w.game_id AND s.pid = w.pid AND s.t <= pw.hi AND s.dn IS NOT NULL ORDER BY s.t DESC, s.seq DESC LIMIT 1) AS dn,
        (SELECT s.deaths FROM ev_snap s WHERE s.game_id = w.game_id AND s.pid = w.pid AND s.t <= pw.hi AND s.deaths IS NOT NULL ORDER BY s.t DESC, s.seq DESC LIMIT 1) AS deaths
    FROM ep_who w CROSS JOIN pw
),
gn AS (
    SELECT game_id, team, sum(nw) AS nw, sum(lh) AS lh, sum(dn) AS dn, sum(deaths) AS deaths,
        sum(CASE WHEN pos = 1 THEN nw END) AS nw_p1, sum(CASE WHEN pos = 2 THEN nw END) AS nw_p2, sum(CASE WHEN pos = 3 THEN nw END) AS nw_p3,
        sum(CASE WHEN pos = 4 THEN nw END) AS nw_p4, sum(CASE WHEN pos = 5 THEN nw END) AS nw_p5,
        sum(CASE WHEN pos = 1 THEN lh END) AS lh_p1, sum(CASE WHEN pos = 2 THEN lh END) AS lh_p2, sum(CASE WHEN pos = 3 THEN lh END) AS lh_p3,
        sum(CASE WHEN pos = 4 THEN lh END) AS lh_p4, sum(CASE WHEN pos = 5 THEN lh END) AS lh_p5,
        sum(CASE WHEN pos = 1 THEN deaths END) AS deaths_p1, sum(CASE WHEN pos = 2 THEN deaths END) AS deaths_p2, sum(CASE WHEN pos = 3 THEN deaths END) AS deaths_p3,
        sum(CASE WHEN pos = 4 THEN deaths END) AS deaths_p4, sum(CASE WHEN pos = 5 THEN deaths END) AS deaths_p5
    FROM hero_gain GROUP BY game_id, team
)
SELECT t.game_id, t.file, t.batch, t.lineup, t.arm, t.seat_team, t.rep, t.team,
    CASE WHEN t.seat_team IS NULL THEN NULL WHEN t.team = t.seat_team THEN 'test' ELSE 'opp' END AS side,
    CASE WHEN hp.game_id IS NULL THEN 0 ELSE hp.hp END AS hp, coalesce(hp.hp_top, 0) AS hp_top, coalesce(hp.hp_mid, 0) AS hp_mid,
    coalesce(hp.hp_bot, 0) AS hp_bot, coalesce(hp.hp_away, 0) AS hp_away, round(coalesce(hp.hp_pct, 0), 1) AS hp_pct,
    coalesce(s.atk_p1, 0) AS atk_p1, coalesce(s.atk_p2, 0) AS atk_p2, coalesce(s.atk_p3, 0) AS atk_p3,
    coalesce(s.atk_p4, 0) AS atk_p4, coalesce(s.atk_p5, 0) AS atk_p5,
    coalesce(ka.ka, 0) AS ka, coalesce(ka.ka_killed, 0) AS ka_killed, coalesce(ka.ka_p1, 0) AS ka_p1, coalesce(ka.ka_p2, 0) AS ka_p2,
    coalesce(ka.ka_p3, 0) AS ka_p3, coalesce(ka.ka_p4, 0) AS ka_p4, coalesce(ka.ka_p5, 0) AS ka_p5,
    coalesce(ka.ka_core, 0) AS ka_core, coalesce(ka.ka_sup, 0) AS ka_sup, coalesce(kl.kills, 0) AS kills,
    gn.nw, gn.lh, gn.dn, gn.deaths, gn.nw_p1, gn.nw_p2, gn.nw_p3, gn.nw_p4, gn.nw_p5, gn.lh_p1, gn.lh_p2, gn.lh_p3, gn.lh_p4, gn.lh_p5,
    gn.deaths_p1, gn.deaths_p2, gn.deaths_p3, gn.deaths_p4, gn.deaths_p5
FROM teams t
LEFT JOIN sec s ON s.game_id = t.game_id AND s.team = t.team
LEFT JOIN hp ON hp.game_id = t.game_id AND hp.team = t.team
LEFT JOIN ka ON ka.game_id = t.game_id AND ka.team = t.team
LEFT JOIN kl ON kl.game_id = t.game_id AND kl.team = t.team
LEFT JOIN gn ON gn.game_id = t.game_id AND gn.team = t.team
ORDER BY t.file, t.team
