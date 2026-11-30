-- Fragment (`-- include: camp_take_rows`): the camp take shadow's lines (`ev=choice kind=camptake`, camp_take.ts) with the hero's team and position, and for
-- each line that says go the hero's own net worth and last hits at the line and `ctaway` seconds on: what it earned by staying. One definition for
-- @camp_take and @camp_take_windows. The includer defines `gm(game_id, file, arm)` first.
-- CTEs `camp_take_rows(game_id, seq, t, team, pos, pid, lane, go, why, ctidx, cttype, ctteam, ctdist, ctn, ctsrc, ctage, ctstrong, ctnear, ctsecs, ctphp,
-- ctwalk, ctaway, ctgold, ctpay, ctmn, ctmg, ctfc, cthz, cthpg, ctnet, cthp, ctq, ctgo1, ctwhy1, held)` (`held`: seconds until the same hero's next line for the camp, NULL
-- for the last) and `camp_take_go(... nw0, nw1, lh0, lh1, t1, span)` over the go lines: `nw0`, `lh0` the last snapshot at or before the line, `nw1`, `lh1`
-- the first at or after t + ctaway (NULL when the log ends first), `span` their seconds apart. A window is a line with go 1, or with `ctgo1` 1 under
-- `win=go1` (the rule with the stack bar set aside; NULL on logs before it). Params: from, until (default 0 and 600), win. Ends with a comma.
-- ensure: ev_choice(pid, kind, src, go, why, lane, slot, ctidx, cttype, ctteam, ctdist, ctn, ctsrc, ctage, ctstrong, ctnear, ctsecs, ctphp, ctwalk, ctaway, ctgold, ctpay, ctmn, ctmg, ctfc, cthz, cthpg, ctnet, cthp, ctq, ctgo1, ctwhy1)
-- ensure: ev_snap(pid, nw, lh)
-- ensure: ev_bot(pid, team, pos)
ct_bot AS MATERIALIZED (SELECT game_id, pid, max(team) AS team, max(pos) AS pos FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id, pid),
camp_take_rows AS MATERIALIZED (
    SELECT c.game_id, c.seq, c.t, b.team, b.pos, c.pid, c.lane, c.go, c.why, c.ctidx, c.cttype, c.ctteam, c.ctdist, c.ctn, c.ctsrc, c.ctage,
        c.ctstrong, c.ctnear, c.ctsecs, c.ctphp, c.ctwalk, c.ctaway, c.ctgold, c.ctpay, c.ctmn, c.ctmg, c.ctfc, c.cthz, c.cthpg, c.ctnet, c.cthp, c.ctq, c.ctgo1, c.ctwhy1,
        lead(c.t) OVER (PARTITION BY c.game_id, c.pid, c.ctidx ORDER BY c.t, c.seq) - c.t AS held
    FROM ev_choice c JOIN ct_bot b ON b.game_id = c.game_id AND b.pid = c.pid
    WHERE c.kind = 'camptake' AND c.game_id IN (SELECT game_id FROM gm)
        AND c.t >= coalesce(:from, 0) AND c.t < coalesce(:until, 600)
),
camp_take_go AS MATERIALIZED (
    SELECT r.*,
        (SELECT s.nw FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t <= r.t ORDER BY s.t DESC LIMIT 1) AS nw0,
        (SELECT s.lh FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t <= r.t ORDER BY s.t DESC LIMIT 1) AS lh0,
        (SELECT s.t FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t <= r.t ORDER BY s.t DESC LIMIT 1) AS t0,
        (SELECT s.nw FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t >= r.t + r.ctaway ORDER BY s.t LIMIT 1) AS nw1,
        (SELECT s.lh FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t >= r.t + r.ctaway ORDER BY s.t LIMIT 1) AS lh1,
        (SELECT s.t FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t >= r.t + r.ctaway ORDER BY s.t LIMIT 1) AS t1
    FROM camp_take_rows r WHERE (CASE WHEN :win = 'go1' THEN r.ctgo1 ELSE r.go END) = 1
),
