-- The core's approach shadow, summarised (slice oha-creep-approach-shadow; the rows are @approach_shadow, columns in fragment approach_rows). Per arm and position
-- (cores only), per hero-game: `n` would-be approaches, and by `why` (the best answer over all of a pair's lines) `w_off` (the approach would go), `w_danger`, `w_far`, `w_claimed`.
-- Over the approaches that would go (`why` off): `hold_q1`, `hold_med`, `hold_q3` the seconds the approach would hold the hero (to its go); the creep's fate per
-- hero-game: `f_row` (this hero last-hit it by a creep-row attempt), `f_self` (this hero otherwise), `f_mate`, `f_denied`, `f_nobody`; `got` the share of go approaches the
-- hero got (row + self) and `ungot` its complement, the line the later behaviour slice is measured on; `err_q1`, `err_med`, `err_q3` the forecast's error at the start (the
-- creep's death less its predicted due, s) over those whose creep died in the log. Stock in the held seconds (over the go approaches' snapshots in the window): `st_creep`,
-- `st_hero`, `st_none` the share of snapshots whose attack target was a unit (lane creep, neutral or tower), a hero or nothing, `st_this` on this very creep, `st_retreat` in
-- retreat mode, `hp_lost` the mean HP lost per approach, `c_hit`, `h_hit` the share of snapshots damaged in the last second by a creep or a hero. Our creeps at deny HP in the
-- core's reach are not on the snapshots and not here. `by=game` gives a row per game and team instead of pooling an arm; `all=1` reads the stock columns over every approach.
-- Params: like or batch (one is required); from, until (default 0 and 600); by=game; all=1.
WITH gm AS MATERIALIZED (SELECT game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: approach_rows
ap AS MATERIALIZED (
    SELECT gm.arm, CASE WHEN :by = 'game' THEN a.game_id END AS gid, CASE WHEN :by = 'game' THEN a.team END AS tm, a.*,
        (CASE WHEN CAST(coalesce(:all, 0) AS INTEGER) = 1 OR a.why = 'off' THEN 1 ELSE 0 END) AS inset
    FROM approach_rows a JOIN gm USING (game_id)
),
hg AS (
    SELECT arm, gid, tm, pos, count(DISTINCT game_id || ':' || pid) AS hero_games FROM ap GROUP BY arm, gid, tm, pos
),
rh AS (
    SELECT arm, gid, tm, pos, hold, row_number() OVER w AS r, count(*) OVER (PARTITION BY arm, gid, tm, pos) AS n
    FROM ap WHERE why = 'off' AND hold IS NOT NULL
    WINDOW w AS (PARTITION BY arm, gid, tm, pos ORDER BY hold)
),
qh AS (
    SELECT arm, gid, tm, pos,
        avg(CASE WHEN r = (n + 3) / 4 THEN hold END) AS q1,
        avg(CASE WHEN r IN ((n + 1) / 2, (n + 2) / 2) THEN hold END) AS med,
        avg(CASE WHEN r = n - (n + 3) / 4 + 1 THEN hold END) AS q3
    FROM rh GROUP BY arm, gid, tm, pos
),
re AS (
    SELECT arm, gid, tm, pos, due_err, row_number() OVER w AS r, count(*) OVER (PARTITION BY arm, gid, tm, pos) AS n
    FROM ap WHERE why = 'off' AND due_err IS NOT NULL
    WINDOW w AS (PARTITION BY arm, gid, tm, pos ORDER BY due_err)
),
qe AS (
    SELECT arm, gid, tm, pos,
        avg(CASE WHEN r = (n + 3) / 4 THEN due_err END) AS q1,
        avg(CASE WHEN r IN ((n + 1) / 2, (n + 2) / 2) THEN due_err END) AS med,
        avg(CASE WHEN r = n - (n + 3) / 4 + 1 THEN due_err END) AS q3
    FROM re GROUP BY arm, gid, tm, pos
),
sm AS (
    SELECT arm, gid, tm, pos, count(*) AS n,
        sum(why = 'off') AS w_off, sum(why = 'danger') AS w_danger, sum(why = 'far') AS w_far, sum(why = 'claimed') AS w_claimed,
        sum(why = 'off' AND fate = 'row') AS f_row, sum(why = 'off' AND fate = 'self') AS f_self, sum(why = 'off' AND fate = 'mate') AS f_mate,
        sum(why = 'off' AND fate = 'denied') AS f_denied, sum(why = 'off' AND fate = 'nobody') AS f_nobody,
        sum(inset * snaps) AS sn, sum(inset * s_creep) AS sc, sum(inset * s_hero) AS sh, sum(inset * s_none) AS sz, sum(inset * s_this) AS st,
        sum(inset * s_retreat) AS sr, sum(inset * c_hits) AS ch, sum(inset * h_hits) AS hh, avg(CASE WHEN inset = 1 THEN hp_lost END) AS hp_lost
    FROM ap GROUP BY arm, gid, tm, pos
)
SELECT sm.arm, sm.gid AS game_id, sm.tm AS team, sm.pos, hg.hero_games,
    round(1.0 * sm.n / hg.hero_games, 2) AS n,
    round(1.0 * sm.w_off / hg.hero_games, 2) AS w_off, round(1.0 * sm.w_danger / hg.hero_games, 2) AS w_danger,
    round(1.0 * sm.w_far / hg.hero_games, 2) AS w_far, round(1.0 * sm.w_claimed / hg.hero_games, 2) AS w_claimed,
    round(qh.q1, 2) AS hold_q1, round(qh.med, 2) AS hold_med, round(qh.q3, 2) AS hold_q3,
    round(1.0 * sm.f_row / hg.hero_games, 2) AS f_row, round(1.0 * sm.f_self / hg.hero_games, 2) AS f_self, round(1.0 * sm.f_mate / hg.hero_games, 2) AS f_mate,
    round(1.0 * sm.f_denied / hg.hero_games, 2) AS f_denied, round(1.0 * sm.f_nobody / hg.hero_games, 2) AS f_nobody,
    round(1.0 * (sm.f_row + sm.f_self) / nullif(sm.w_off, 0), 2) AS got, round(1.0 * (sm.w_off - sm.f_row - sm.f_self) / nullif(sm.w_off, 0), 2) AS ungot,
    round(qe.q1, 2) AS err_q1, round(qe.med, 2) AS err_med, round(qe.q3, 2) AS err_q3,
    round(1.0 * sm.sc / nullif(sm.sn, 0), 2) AS st_creep, round(1.0 * sm.sh / nullif(sm.sn, 0), 2) AS st_hero, round(1.0 * sm.sz / nullif(sm.sn, 0), 2) AS st_none,
    round(1.0 * sm.st / nullif(sm.sn, 0), 2) AS st_this, round(1.0 * sm.sr / nullif(sm.sn, 0), 2) AS st_retreat,
    round(1.0 * sm.ch / nullif(sm.sn, 0), 2) AS c_hit, round(1.0 * sm.hh / nullif(sm.sn, 0), 2) AS h_hit, round(sm.hp_lost, 1) AS hp_lost
FROM sm JOIN hg ON hg.arm = sm.arm AND hg.gid IS sm.gid AND hg.tm IS sm.tm AND hg.pos = sm.pos
LEFT JOIN qh ON qh.arm = sm.arm AND qh.gid IS sm.gid AND qh.tm IS sm.tm AND qh.pos = sm.pos
LEFT JOIN qe ON qe.arm = sm.arm AND qe.gid IS sm.gid AND qe.tm IS sm.tm AND qe.pos = sm.pos
ORDER BY sm.arm, sm.gid, sm.tm, sm.pos
