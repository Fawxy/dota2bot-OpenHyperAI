-- Fragment (`-- include: camp_take_rows`): the camp take shadow's lines (`ev=choice kind=camptake`, camp_take.ts) with the hero's team and position, and for
-- each line that says go the hero's own net worth and last hits at the line and `ctaway` seconds on: what it earned by staying. One definition for
-- @camp_take and @camp_take_windows. The includer defines `gm(game_id, file, arm)` first.
-- CTEs `camp_take_rows(game_id, seq, t, team, pos, pid, lane, go, why, ctidx, cttype, ctteam, ctdist, ctn, ctsrc, ctage, ctstrong, ctnear, ctsecs, ctphp,
-- ctwalk, ctaway, ctgold, ctpay, ctmn, ctmg, ctfc, cthz, cthpg, ctnet, cthp, ctq, ctgo1, ctwhy1, ctwv, ctwe, ctpull, ctgow, ctwhyw, ctnetw, ctpayw, cthpgw, ctawayw, ctmgw, extra, wstart, held, held_w)`
-- (the wave columns are NULL on logs before slice oha-camp-take-wave; `extra` 1 on a line written only because the wave answer changed, which no older column counts;
-- `wstart` 1 where `ctgow` turned 1; `held`: seconds until the same hero's next line for the camp that is not `extra`, NULL for the last; `held_w` on a `wstart` line: seconds
-- until `ctgow` is next not 1) and `camp_take_go(... nw0, nw1, lh0, lh1, t1, span)` over the go lines: `nw0`, `lh0` the last snapshot at or before the line, `nw1`, `lh1`
-- the first at or after t + ctaway (NULL when the log ends first), `span` their seconds apart. A window is a line that is not `extra` with go 1, or with `ctgo1` 1 under
-- `win=go1` (the rule with the stack bar set aside; NULL on logs before it), or under `win=wave` a `wstart` line (`ctgow` turned 1 on it, the rule with our lane creeps at the camp;
-- its earn window is `ctawayw`, not `ctaway`). A wave-only line inside a go window is neither a window nor an end to its `held`. Params: from, until (default 0 and 600), win. Ends with a comma.
-- ensure: ev_choice(pid, kind, src, go, why, lane, slot, ctidx, cttype, ctteam, ctdist, ctn, ctsrc, ctage, ctstrong, ctnear, ctsecs, ctphp, ctwalk, ctaway, ctgold, ctpay, ctmn, ctmg, ctfc, cthz, cthpg, ctnet, cthp, ctq, ctgo1, ctwhy1, ctwv, ctwe, ctpull, ctgow, ctwhyw, ctnetw, ctpayw, cthpgw, ctawayw, ctmgw)
-- ensure: ev_snap(pid, nw, lh)
-- ensure: ev_bot(pid, team, pos)
ct_bot AS MATERIALIZED (SELECT game_id, pid, max(team) AS team, max(pos) AS pos FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id, pid),
ct_x AS MATERIALIZED (
    SELECT c.game_id, c.seq, c.t, b.team, b.pos, c.pid, c.lane, c.go, c.why, c.ctidx, c.cttype, c.ctteam, c.ctdist, c.ctn, c.ctsrc, c.ctage,
        c.ctstrong, c.ctnear, c.ctsecs, c.ctphp, c.ctwalk, c.ctaway, c.ctgold, c.ctpay, c.ctmn, c.ctmg, c.ctfc, c.cthz, c.cthpg, c.ctnet, c.cthp, c.ctq, c.ctgo1, c.ctwhy1,
        c.ctwv, c.ctwe, c.ctpull, c.ctgow, c.ctwhyw, c.ctnetw, c.ctpayw, c.cthpgw, c.ctawayw, c.ctmgw,
        row_number() OVER w AS rn, lag(c.go) OVER w AS pgo, lag(c.why) OVER w AS pwhy, lag(c.ctgo1) OVER w AS pgo1, lag(c.ctwhy1) OVER w AS pwhy1,
        lag(c.ctgow) OVER w AS pgow, lag(c.ctwhyw) OVER w AS pwhyw
    FROM ev_choice c JOIN ct_bot b ON b.game_id = c.game_id AND b.pid = c.pid
    WHERE c.kind = 'camptake' AND c.game_id IN (SELECT game_id FROM gm)
        AND c.t >= coalesce(:from, 0) AND c.t < coalesce(:until, 600)
    WINDOW w AS (PARTITION BY c.game_id, c.pid, c.ctidx ORDER BY c.t, c.seq)
),
-- `extra`: a line written only because the wave answer changed (every older field as on the hero's previous line for the camp, `ctgow` or `ctwhyw` not); never on
-- logs before the wave fields. `wstart`: the wave answer turned 1 on this line.
ct_y AS MATERIALIZED (
    SELECT *, (rn > 1 AND ctgow IS NOT NULL AND pgow IS NOT NULL AND go IS pgo AND why IS pwhy AND ctgo1 IS pgo1 AND ctwhy1 IS pwhy1
            AND (ctgow IS NOT pgow OR ctwhyw IS NOT pwhyw)) AS extra,
        (ctgow = 1 AND (rn = 1 OR pgow IS NOT 1)) AS wstart
    FROM ct_x
),
ct_held AS MATERIALIZED (
    SELECT game_id, seq, lead(t) OVER (PARTITION BY game_id, pid, ctidx ORDER BY t, seq) - t AS held FROM ct_y WHERE NOT extra
),
camp_take_rows AS MATERIALIZED (
    SELECT y.*, h.held,
        CASE WHEN y.wstart THEN (SELECT min(z.t) FROM ct_y z WHERE z.game_id = y.game_id AND z.pid = y.pid AND z.ctidx = y.ctidx
            AND (z.t > y.t OR (z.t = y.t AND z.seq > y.seq)) AND z.ctgow IS NOT 1) - y.t END AS held_w
    FROM ct_y y LEFT JOIN ct_held h ON h.game_id = y.game_id AND h.seq = y.seq
),
camp_take_go AS MATERIALIZED (
    SELECT r.*,
        (SELECT s.nw FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t <= r.t ORDER BY s.t DESC LIMIT 1) AS nw0,
        (SELECT s.lh FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t <= r.t ORDER BY s.t DESC LIMIT 1) AS lh0,
        (SELECT s.t FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t <= r.t ORDER BY s.t DESC LIMIT 1) AS t0,
        (SELECT s.nw FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t >= r.t + r.wa ORDER BY s.t LIMIT 1) AS nw1,
        (SELECT s.lh FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t >= r.t + r.wa ORDER BY s.t LIMIT 1) AS lh1,
        (SELECT s.t FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t >= r.t + r.wa ORDER BY s.t LIMIT 1) AS t1
    FROM (SELECT x.*, CASE WHEN :win = 'wave' THEN x.ctawayw ELSE x.ctaway END AS wa FROM camp_take_rows x
        WHERE CASE WHEN :win = 'wave' THEN x.wstart ELSE NOT x.extra AND (CASE WHEN :win = 'go1' THEN x.ctgo1 ELSE x.go END) = 1 END) r
),
