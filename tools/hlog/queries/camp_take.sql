-- The camp take's shadow (slice oha-camp-take-shadow, camp_take.ts; master docs/proposals/2026-12-01-core-takes-the-stack.md s5 step 1):
-- `ev=choice kind=camptake`, one line per core and camp within 2,400 each time its answer or `why` changed. Per arm and position (a
-- core's lines only: pos 1 to 3), per hero-game: `camps` priced (distinct camps), `lines`, `stacked` (lines at the record's bar), `go` windows
-- (lines that say go), and the lines by `why`: `w_stack`, `w_weak`, `w_far`, `w_quiet`, `w_hp`, `w_price` (a camp's reasons change as the hero
-- moves, so one camp can add to several). Over the go windows: `away` the mean seconds away, `net` the shadow's mean net, `pay` the camp's mean
-- gold, `take` the camp's gold less the HP term, `missed` the mean gold of their creeps dying meanwhile (the forecast's, before the 0.6), and what the
-- hero earned by staying over each window, from its own snapshots as @camp_take_windows: `earn_lh` its last hits, `earn_lhg` those at 39.5 gold each
-- (compare with `take`), `earn_nw` its net worth change (includes passive gold) and `n_earn` the windows that has them for.
-- `by=game` gives a row per game and team instead of pooling the games of an arm. The step's answer: if `earn_lhg` reads near `take`, the take is a draw.
-- `go1` and `w1_*` are the same counts for the stack-free answer (`ctgo1`, `ctwhy1`: the rule with the record's bar set aside, any camp holding a
-- neutral), which is the one that reads on a build that makes no stacks; `win=go1` makes its windows the ones `away` to `n_earn` describe.
-- The wave answer (`ctgow`, `ctwhyw`: the same price with our own lane creeps at the camp, slice oha-camp-take-wave), all NULL on logs before its fields:
-- `wave_camps` the camps a hero priced with `ctwv` of 2 or more (distinct, per hero-game), `wave_lines` those lines, `gow` the windows of the wave answer (lines where `ctgow`
-- turned 1), and the lines by `ctwhyw`: `ww_far`, `ww_quiet`, `ww_hp`, `ww_price`, `ww_stack`, `ww_nowave`; `ww_pull` the wave lines with a pull or stack of ours holding the camp (`ctpull`).
-- `wave_lines` and `ww_*` count every line, including one written for another answer's change or a repeat after the hero left reach, so they are lines, not changes of
-- the wave answer. Every older column counts only lines that are not `extra` (a line written only because the wave answer changed), so a build with the wave fields reads as
-- before in them; so does `win` unset or `go1`.
-- `win=wave` makes the windows the lines where `ctgow` turned 1 (a wave-only line inside a go window is no window of the others): `away` is then `ctawayw`, `net` `ctnetw`, `pay` `ctpayw`, `take` the
-- wave pay less its HP term, `missed` `ctmgw`, and the earn is over the wave away.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name); from, until (default 0 and 600); by=game; win=go1 or wave.
-- ensure: ev_choice(pid, kind)
WITH gm AS MATERIALIZED (SELECT game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: camp_take_rows
cr AS (
    SELECT r.*, gm.arm, (CASE WHEN :win = 'wave' THEN r.wstart WHEN :win = 'go1' THEN NOT r.extra AND r.ctgo1 = 1 ELSE NOT r.extra AND r.go = 1 END) AS win, g.nw1 - g.nw0 AS d_nw, g.lh1 - g.lh0 AS d_lh
    FROM camp_take_rows r JOIN gm USING (game_id) LEFT JOIN camp_take_go g ON g.game_id = r.game_id AND g.seq = r.seq
)
SELECT arm, CASE WHEN :by = 'game' THEN game_id END AS game_id, CASE WHEN :by = 'game' THEN team END AS team, pos,
    count(DISTINCT game_id || ':' || pid) AS hero_games,
    round(1.0 * count(DISTINCT game_id || ':' || pid || ':' || ctidx) / count(DISTINCT game_id || ':' || pid), 2) AS camps,
    round(1.0 * sum(NOT extra) / count(DISTINCT game_id || ':' || pid), 1) AS lines,
    round(1.0 * sum(NOT extra AND ctstrong = 1) / count(DISTINCT game_id || ':' || pid), 1) AS stacked,
    round(1.0 * sum(NOT extra AND go = 1) / count(DISTINCT game_id || ':' || pid), 2) AS go,
    round(1.0 * sum(NOT extra AND why = 'stack') / count(DISTINCT game_id || ':' || pid), 1) AS w_stack,
    round(1.0 * sum(NOT extra AND why = 'weak') / count(DISTINCT game_id || ':' || pid), 1) AS w_weak,
    round(1.0 * sum(NOT extra AND why = 'far') / count(DISTINCT game_id || ':' || pid), 1) AS w_far,
    round(1.0 * sum(NOT extra AND why = 'quiet') / count(DISTINCT game_id || ':' || pid), 1) AS w_quiet,
    round(1.0 * sum(NOT extra AND why = 'hp') / count(DISTINCT game_id || ':' || pid), 1) AS w_hp,
    round(1.0 * sum(NOT extra AND why = 'price') / count(DISTINCT game_id || ':' || pid), 1) AS w_price,
    round(1.0 * sum(NOT extra AND ctgo1 = 1) / count(DISTINCT game_id || ':' || pid), 2) AS go1,
    round(1.0 * sum(NOT extra AND ctwhy1 = 'far') / count(DISTINCT game_id || ':' || pid), 1) AS w1_far,
    round(1.0 * sum(NOT extra AND ctwhy1 = 'quiet') / count(DISTINCT game_id || ':' || pid), 1) AS w1_quiet,
    round(1.0 * sum(NOT extra AND ctwhy1 = 'hp') / count(DISTINCT game_id || ':' || pid), 1) AS w1_hp,
    round(1.0 * sum(NOT extra AND ctwhy1 = 'price') / count(DISTINCT game_id || ':' || pid), 1) AS w1_price,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * count(DISTINCT CASE WHEN ctwv >= 2 THEN game_id || ':' || pid || ':' || ctidx END) / count(DISTINCT game_id || ':' || pid), 2) END AS wave_camps,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwv >= 2) / count(DISTINCT game_id || ':' || pid), 1) END AS wave_lines,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(wstart) / count(DISTINCT game_id || ':' || pid), 2) END AS gow,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwhyw = 'far') / count(DISTINCT game_id || ':' || pid), 1) END AS ww_far,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwhyw = 'quiet') / count(DISTINCT game_id || ':' || pid), 1) END AS ww_quiet,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwhyw = 'hp') / count(DISTINCT game_id || ':' || pid), 1) END AS ww_hp,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwhyw = 'price') / count(DISTINCT game_id || ':' || pid), 1) END AS ww_price,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwhyw = 'stack') / count(DISTINCT game_id || ':' || pid), 1) END AS ww_stack,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwhyw = 'nowave') / count(DISTINCT game_id || ':' || pid), 1) END AS ww_nowave,
    CASE WHEN count(ctwhyw) = 0 THEN NULL ELSE round(1.0 * sum(ctwv >= 2 AND ctpull IS NOT NULL) / count(DISTINCT game_id || ':' || pid), 1) END AS ww_pull,
    round(avg(CASE WHEN win = 1 THEN CASE WHEN :win = 'wave' THEN ctawayw ELSE ctaway END END), 1) AS away,
    round(avg(CASE WHEN win = 1 THEN CASE WHEN :win = 'wave' THEN ctnetw ELSE ctnet END END), 1) AS net,
    round(avg(CASE WHEN win = 1 THEN CASE WHEN :win = 'wave' THEN ctpayw ELSE ctpay END END), 1) AS pay,
    round(avg(CASE WHEN win = 1 THEN CASE WHEN :win = 'wave' THEN ctpayw - cthpgw ELSE ctpay - cthpg END END), 1) AS take,
    round(avg(CASE WHEN win = 1 THEN CASE WHEN :win = 'wave' THEN ctmgw ELSE ctmg END END), 1) AS missed,
    round(avg(CASE WHEN win = 1 THEN d_lh END), 2) AS earn_lh,
    round(avg(CASE WHEN win = 1 THEN d_lh * 39.5 END), 1) AS earn_lhg,
    round(avg(CASE WHEN win = 1 THEN d_nw END), 1) AS earn_nw,
    coalesce(sum(win = 1 AND d_nw IS NOT NULL), 0) AS n_earn
FROM cr
GROUP BY arm, CASE WHEN :by = 'game' THEN game_id END, CASE WHEN :by = 'game' THEN team END, pos
ORDER BY arm, game_id, team, pos
