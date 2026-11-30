-- Why a side-lane core did not get each enemy lane creep of its lane before 10:00, over the replay store: the side-lane twin of @mid_missed (read its header for the links, causes and the swing finder).
-- Summary cells (this query; `rows=1` gives one row per missed creep, queries/side_missed_rows.sql, filterable by game and pid).
-- Columns: arm (pro, ours, oha), pos (1: the safe-lane core, 3: the off-lane core), cell, n (the cell's denominator: core-games for a per-game cell, creeps for a share), value.
-- Cores: fragment side_window: pos 1 in its team's safe lane (Radiant bot, Dire top), pos 3 in its off lane (Radiant top, Dire bot); a pro game's lane from rp_hero.lane (a `swap` game left out), a log's bot game's
-- the modal lane over 1:00-5:00 as @gain_ledger; a core in another lane is left out. Creeps: every enemy lane creep of rp_unit.lane = the core's lane that died before 600 s, one row per core (fragment sm_rows).
-- Params: like, arm, game, pid, rows, ctype (the creep type to keep: melee, ranged, flag, siege; default every type) and two splits, each 0 or 1: chance (1: only creeps that died within the core's base range + 300 at the whole
-- second of the death), reach (1: died within 860 of the core's own tier-1 tower of the lane, centre to centre). A split narrows the creeps, so the shares are of that split's creeps and a core-game with none is not counted.
-- Each creep not last hit by the core gets a link and a cause, as @mid_missed: success (swing at it in its last 2 s, or a hit, and something else got it; cause tower, deny, creep, ally_lane, ally_other, other),
-- take (no swing, within base range + 98 when a swing could still land; cause busy or idle), position (cause dead, away, near).
-- who, the creep's killer over the missed creeps: deny, ally_lane (the core's lane partner, or a unit of its: the support's last hits), ally_other (another hero of the team), tower, creep, other.
-- Cells: core_games (n games; value cores), creeps_per_game, lh_per_game (the core's own last hits), share_lh, <link>_per_game and share_<link>, <link>_<cause>_per_game and share_<link>_<cause>,
-- who_<who>_per_game and share_who_<who> (who_ally_lane is the support's own last hits on these creeps), busy_<what>_per_game and away_<where>_per_game, late_s_<q1|median|q3> and late_pos_share (as @mid_missed).
-- The XP share, over all the creeps the params leave in (n creeps; last hit or not; sx in sm_rows, 1500 from the death spot, hero_pos at 5 Hz): share_xp_core (the core in range), share_xp_partner (the core and a lane partner
-- in range), share_xp_alone (the core in range and no other ally), share_xp_other (the core in range, no lane partner, another ally), xp_allies_mean (n creeps with the core in range; the mean of the other allies in range).
-- Per-game cells are the arm's total over its core-games.
WITH
-- include: replay_heroes
-- include: side_window
mm_scope AS (SELECT :ctype AS ctype, :reach AS reach),
-- include: sm_rows
xx AS MATERIALIZED (SELECT m.arm, m.pos, m.link, coalesce(m.cause, '') AS cause, m.who, coalesce(m.detail, '') AS detail, m.late_s, x.xs, x.xn, x.xp FROM mm m LEFT JOIN sx x ON x.game_id = m.game_id AND x.pid = m.pid AND x.uid = m.uid),
ar AS MATERIALIZED (SELECT arm, pos, count(DISTINCT game_id * 16 + pid) AS n FROM mm GROUP BY arm, pos),
ag AS MATERIALIZED (SELECT arm, pos, link, cause, who, detail, count(*) AS c FROM xx GROUP BY 1, 2, 3, 4, 5, 6),
tot AS MATERIALIZED (SELECT arm, pos, sum(c) AS creeps FROM ag GROUP BY arm, pos),
cells AS MATERIALIZED (
    SELECT arm, pos, 'lh' AS cell, sum(c) AS c FROM ag WHERE link = 'lh' GROUP BY arm, pos
    UNION ALL SELECT arm, pos, link, sum(c) FROM ag WHERE link <> 'lh' GROUP BY 1, 2, 3
    UNION ALL SELECT arm, pos, link || '_' || cause, sum(c) FROM ag WHERE link <> 'lh' GROUP BY 1, 2, 3
    UNION ALL SELECT arm, pos, 'who_' || who, sum(c) FROM ag WHERE link <> 'lh' GROUP BY 1, 2, 3
    UNION ALL SELECT arm, pos, 'busy_' || detail, sum(c) FROM ag WHERE link = 'take' AND cause = 'busy' GROUP BY 1, 2, 3
    UNION ALL SELECT arm, pos, 'away_' || detail, sum(c) FROM ag WHERE link = 'position' AND cause = 'away' GROUP BY 1, 2, 3
),
xcells AS (
    SELECT arm, pos, 'xp_core' AS cell, sum(coalesce(xs, 0) = 1) AS c FROM xx GROUP BY 1, 2
    UNION ALL SELECT arm, pos, 'xp_partner', sum(coalesce(xs, 0) = 1 AND coalesce(xp, 0) = 1) FROM xx GROUP BY 1, 2
    UNION ALL SELECT arm, pos, 'xp_alone', sum(coalesce(xs, 0) = 1 AND coalesce(xn, 0) = 0) FROM xx GROUP BY 1, 2
    UNION ALL SELECT arm, pos, 'xp_other', sum(coalesce(xs, 0) = 1 AND coalesce(xp, 0) = 0 AND coalesce(xn, 0) > 0) FROM xx GROUP BY 1, 2
),
lt AS MATERIALIZED (
    SELECT arm, pos, CASE WHEN p.label IS NULL THEN 'late_pos_share' ELSE 'late_s_' || p.label END AS cell, n, CASE WHEN p.label IS NULL THEN ps ELSE v END AS value
    FROM (SELECT arm, pos, late_s AS v, row_number() OVER (PARTITION BY arm, pos ORDER BY late_s) AS rn, count(*) OVER (PARTITION BY arm, pos) AS n,
            avg(late_s > 0) OVER (PARTITION BY arm, pos) AS ps FROM xx WHERE link = 'success' AND late_s IS NOT NULL) l
        JOIN (SELECT 'q1' AS label, 0.25 AS p UNION ALL SELECT 'median', 0.5 UNION ALL SELECT 'q3', 0.75 UNION ALL SELECT NULL, NULL) p
            ON (p.label IS NULL AND l.rn = 1) OR l.rn = CAST(l.n * p.p + 0.999999 AS INT)
)
SELECT arm, pos, cell, n, round(value, 4) AS value FROM (
    SELECT arm, pos, 'core_games' AS cell, n, n AS value FROM ar
    UNION ALL SELECT t.arm, t.pos, 'creeps_per_game', a.n, 1.0 * t.creeps / a.n FROM tot t JOIN ar a ON a.arm = t.arm AND a.pos = t.pos
    UNION ALL SELECT c.arm, c.pos, CASE k.k WHEN 0 THEN c.cell || '_per_game' ELSE 'share_' || c.cell END, CASE k.k WHEN 0 THEN a.n ELSE t.creeps END,
        CASE k.k WHEN 0 THEN 1.0 * c.c / a.n ELSE 1.0 * c.c / t.creeps END
        FROM cells c JOIN ar a ON a.arm = c.arm AND a.pos = c.pos JOIN tot t ON t.arm = c.arm AND t.pos = c.pos CROSS JOIN (SELECT 0 AS k UNION ALL SELECT 1) k
    UNION ALL SELECT c.arm, c.pos, 'share_' || c.cell, t.creeps, 1.0 * c.c / t.creeps FROM xcells c JOIN tot t ON t.arm = c.arm AND t.pos = c.pos
    UNION ALL SELECT arm, pos, 'xp_allies_mean', count(*), avg(coalesce(xn, 0)) FROM xx WHERE xs = 1 GROUP BY arm, pos
    UNION ALL SELECT arm, pos, cell, n, value FROM lt
) WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) ORDER BY arm, pos, cell
