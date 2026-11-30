-- The camp take's go windows (slice oha-camp-take-shadow, camp_take.ts; master docs/proposals/2026-12-01-core-takes-the-stack.md s5 step 1): one row per
-- `ev=choice kind=camptake` line that says go, with what the shadow priced (`ctpay` the camp's gold, `ctmg` the gold of their lane creeps the forecast has
-- dying while the hero is away, `cthpg` the HP term, `ctnet`) and what the hero earned by staying: `d_nw` its net worth and `d_lh` its last hits from the
-- last snapshot at or before the line to the first at or after t + `ctaway`, `span` the seconds between those two snapshots (net worth is gold plus
-- items, so a purchase in the window does not lower it). NULL where the log ends first. `held` is the seconds until the
-- hero's next line for the camp (the go lasted that long), `gap` = `ctnet` - `d_nw` is what staying earned against what the take priced at its net.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name); from, until (default 0 and 600); pid.
-- ensure: ev_choice(pid, kind, ctidx)
WITH gm AS MATERIALIZED (SELECT game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: camp_take_rows
x AS (SELECT 1)
SELECT gm.arm, g.game_id, g.team, g.pos, g.pid, g.t, g.ctidx AS camp, g.cttype AS type, g.ctn AS n, g.ctdist AS dist, g.ctaway AS away,
    g.ctpay AS pay, g.ctmn AS missed_n, g.ctmg AS missed_g, g.cthpg AS hp_g, g.ctnet AS net, g.cthp AS hp, g.held,
    g.nw1 - g.nw0 AS d_nw, g.lh1 - g.lh0 AS d_lh, round(g.t1 - g.t0, 1) AS span, g.ctnet - (g.nw1 - g.nw0) AS gap
FROM camp_take_go g JOIN gm USING (game_id)
WHERE (:pid IS NULL OR instr(',' || :pid || ',', ',' || g.pid || ',') > 0)
ORDER BY gm.arm, g.game_id, g.pid, g.t
