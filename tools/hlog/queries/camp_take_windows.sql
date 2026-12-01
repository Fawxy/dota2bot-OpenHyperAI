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
-- `win=wave` takes the windows of the wave answer (a line where `ctgow` turned 1, our own lane creeps at the camp; `held` runs to the line where `ctgow` is next not 1; a line written
-- only because the wave answer changed is no window and ends no other window's `held`): `away` is `ctawayw`, `pay` `ctpayw`, `hp_g` `cthpgw`,
-- `take` the wave pay less its HP term, `missed_g` `ctmgw` (`missed_n` NULL), `net` `ctnetw`, and the earn is over that away. The row also carries `wv`, `we` (our and their lane
-- creeps at the camp) and `pull` (the row of ours holding the camp: `pull` or `stack`).
-- Params: win, like (LIKE pattern on games.file) or batch (the exact run name); from, until (default 0 and 600); pid.
-- ensure: ev_choice(pid, kind, ctidx)
WITH gm AS MATERIALIZED (SELECT game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: camp_take_rows
x AS (SELECT 1)
SELECT gm.arm, g.game_id, g.team, g.pos, g.pid, g.t, g.ctidx AS camp, g.cttype AS type, g.ctn AS n, g.go, g.ctgo1 AS go1, g.ctwhy1 AS why1, g.ctdist AS dist, g.wa AS away,
    g.pay, g.hp_g, g.pay - g.hp_g AS take, g.missed_n, g.missed_g, g.net, g.cthp AS hp, CASE WHEN :win = 'wave' THEN g.held_w ELSE g.held END AS held,
    g.ctwv AS wv, g.ctwe AS we, g.ctpull AS pull, g.ctgow AS gow, g.ctwhyw AS whyw,
    g.lh1 - g.lh0 AS d_lh, (g.lh1 - g.lh0) * 39.5 AS lh_g, g.nw1 - g.nw0 AS d_nw, round(g.t1 - g.t0, 1) AS span,
    g.pay - g.hp_g - (g.lh1 - g.lh0) * 39.5 AS gap_lh, g.pay - g.hp_g - (g.nw1 - g.nw0) AS gap_nw
FROM (SELECT t.*, CASE WHEN :win = 'wave' THEN t.ctpayw ELSE t.ctpay END AS pay, CASE WHEN :win = 'wave' THEN t.cthpgw ELSE t.cthpg END AS hp_g,
        CASE WHEN :win = 'wave' THEN t.ctmgw ELSE t.ctmg END AS missed_g, CASE WHEN :win = 'wave' THEN NULL ELSE t.ctmn END AS missed_n,
        CASE WHEN :win = 'wave' THEN t.ctnetw ELSE t.ctnet END AS net FROM camp_take_go t) g JOIN gm USING (game_id)
WHERE (:pid IS NULL OR instr(',' || :pid || ',', ',' || g.pid || ',') > 0)
ORDER BY gm.arm, g.game_id, g.pid, g.t
