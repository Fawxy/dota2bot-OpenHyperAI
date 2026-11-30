-- The camp take's go windows (slice oha-camp-take-shadow, camp_take.ts; master docs/proposals/2026-12-01-core-takes-the-stack.md s5 step 1): one row per
-- `ev=choice kind=camptake` line that says go, with what the shadow priced and what the hero earned by staying.
-- The take: `pay` (`ctpay`) the camp's gold, `hp_g` (`cthpg`) the HP term, `take` = pay - hp_g, what the take gains before the lane it leaves;
-- `missed_n`, `missed_g` the lane creeps the forecast has dying meanwhile and their gold (not in `take`; `net` = take - 0.6 missed_g).
-- Staying: from the hero's snapshots, the last at or before the line to the first at or after t + `ctaway` (`span` seconds apart; NULL where the log
-- ends first): `d_lh` its last hits, `lh_g` = d_lh x 39.5 (the wave's mean creep gold, (3 x 37 + 47) / 4, creep_gold.ts), and `d_nw` its net worth
-- change, which is gold plus items and INCLUDES the passive gold it earns away too (the bot logs carry no gold by reason: the ledger is replay only).
-- `gap_lh` = take - lh_g and `gap_nw` = take - d_nw: above 0 the camp's pay beat what staying earned; near 0 the take is a draw (step 1). `held` is
-- the seconds until the hero's next line for the camp (the go lasted that long).
-- `win=go1` takes the windows of the stack-free answer (`ctgo1`, any camp holding a neutral) instead of `go` (a camp at the bar).
-- Params: win, like (LIKE pattern on games.file) or batch (the exact run name); from, until (default 0 and 600); pid.
-- ensure: ev_choice(pid, kind, ctidx)
WITH gm AS MATERIALIZED (SELECT game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: camp_take_rows
x AS (SELECT 1)
SELECT gm.arm, g.game_id, g.team, g.pos, g.pid, g.t, g.ctidx AS camp, g.cttype AS type, g.ctn AS n, g.go, g.ctgo1 AS go1, g.ctwhy1 AS why1, g.ctdist AS dist, g.ctaway AS away,
    g.ctpay AS pay, g.cthpg AS hp_g, g.ctpay - g.cthpg AS take, g.ctmn AS missed_n, g.ctmg AS missed_g, g.ctnet AS net, g.cthp AS hp, g.held,
    g.lh1 - g.lh0 AS d_lh, (g.lh1 - g.lh0) * 39.5 AS lh_g, g.nw1 - g.nw0 AS d_nw, round(g.t1 - g.t0, 1) AS span,
    g.ctpay - g.cthpg - (g.lh1 - g.lh0) * 39.5 AS gap_lh, g.ctpay - g.cthpg - (g.nw1 - g.nw0) AS gap_nw
FROM camp_take_go g JOIN gm USING (game_id)
WHERE (:pid IS NULL OR instr(',' || :pid || ',', ',' || g.pid || ',') > 0)
ORDER BY gm.arm, g.game_id, g.pid, g.t
