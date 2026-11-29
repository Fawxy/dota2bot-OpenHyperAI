-- Why a mid did not get each enemy mid-lane creep before 10:00, over the replay store: the whole denominator, not only the creeps @mid_creeps counts. Summary cells (this query;
-- `rows=1` gives one row per missed creep, queries/mid_missed_rows.sql, filterable by game and pid).
-- Columns: arm (pro, ours, oha), cell, n (the cell's denominator: mid-games for a per-game cell, creeps for a share), value.
-- Params: like, arm, game, pid, rows, ctype (the creep type to keep: melee, ranged, flag, siege; default every type), and three splits, each 0 or 1: chance (1: only creeps @mid_creeps counts: died in a clean 1v1 second, the mid within base range + 300), reach (1: died within
-- 860 of the mid's own tier-1 mid tower, centre to centre), clean (1: died in a clean 1v1 second). A split narrows the creeps, so the shares are of that split's creeps and a mid-game with none is
-- not counted.
-- Mids, clean seconds and `who` classes: as @mid_creeps (fragments mid_window, mid_creep_opps, mm_rows). Creeps: every enemy lane creep of rp_unit.lane mid that died before 600 s, one row per mid.
-- Each creep not last hit by the mid gets a link and a cause (fragments/mm_rows.sql for the rules, assumed leads and the swing finder):
--   success: a swing by the mid at the creep in its last 2 s (facing it, released or in progress) or a hit on it found, and something else got it: cause tower, deny, creep, ally_hero, other.
--   take: no such swing, the mid within base range + 98 of the creep at the last moment a swing could land (td - 0.5 s, 0.9 s ranged): cause busy (an attack or cast on something else in the
--     1.5 s before; the what in the rows' detail) or idle.
--   position: not within that: cause dead, away (over 1500 from the creep; where in detail: base, river, top, bot, mid, elsewhere), near.
-- Cells: mid_games (n games; value mids), creeps_per_game, lh_per_game (the mid's own last hits), share_lh (n creeps), <link>_per_game and share_<link>, <link>_<cause>_per_game and
-- share_<link>_<cause>, who_<who>_per_game and share_who_<who> (the creep's killer, over the missed creeps), busy_<what>_per_game and away_<where>_per_game (counts per mid-game; share over creeps),
-- late_s_<q1|median|q3> (success rows with a late_s: n those; positive: the hit would have landed after the death; nearest rank), late_pos_share (share of them above 0).
-- Per-game cells are the arm's total over its mid-games.
WITH
-- include: replay_heroes
-- include: mid_window
mm_scope AS (SELECT :ctype AS ctype, :reach AS reach),
-- include: mm_rows
ar AS MATERIALIZED (SELECT arm, count(DISTINCT game_id * 16 + pid) AS n FROM mm GROUP BY arm),
ag AS MATERIALIZED (SELECT arm, link, coalesce(cause, '') AS cause, who, coalesce(detail, '') AS detail, count(*) AS c FROM mm GROUP BY 1, 2, 3, 4, 5),
tot AS MATERIALIZED (SELECT arm, sum(c) AS creeps FROM ag GROUP BY arm),
cells AS MATERIALIZED (
    SELECT arm, 'lh' AS cell, sum(c) AS c FROM ag WHERE link = 'lh' GROUP BY arm
    UNION ALL SELECT arm, link, sum(c) FROM ag WHERE link <> 'lh' GROUP BY 1, 2
    UNION ALL SELECT arm, link || '_' || cause, sum(c) FROM ag WHERE link <> 'lh' GROUP BY 1, 2
    UNION ALL SELECT arm, 'who_' || who, sum(c) FROM ag WHERE link <> 'lh' GROUP BY 1, 2
    UNION ALL SELECT arm, 'busy_' || detail, sum(c) FROM ag WHERE link = 'take' AND cause = 'busy' GROUP BY 1, 2
    UNION ALL SELECT arm, 'away_' || detail, sum(c) FROM ag WHERE link = 'position' AND cause = 'away' GROUP BY 1, 2
),
lt AS MATERIALIZED (
    SELECT arm, CASE WHEN p.label IS NULL THEN 'late_pos_share' ELSE 'late_s_' || p.label END AS cell, n, CASE WHEN p.label IS NULL THEN pos ELSE v END AS value
    FROM (SELECT arm, late_s AS v, row_number() OVER (PARTITION BY arm ORDER BY late_s) AS rn, count(*) OVER (PARTITION BY arm) AS n,
            avg(late_s > 0) OVER (PARTITION BY arm) AS pos FROM mm WHERE link = 'success' AND late_s IS NOT NULL) l
        JOIN (SELECT 'q1' AS label, 0.25 AS p UNION ALL SELECT 'median', 0.5 UNION ALL SELECT 'q3', 0.75 UNION ALL SELECT NULL, NULL) p
            ON (p.label IS NULL AND l.rn = 1) OR l.rn = CAST(l.n * p.p + 0.999999 AS INT)
)
SELECT arm, cell, n, round(value, 4) AS value FROM (
    SELECT arm, 'mid_games' AS cell, n, n AS value FROM ar
    UNION ALL SELECT t.arm, 'creeps_per_game', a.n, 1.0 * t.creeps / a.n FROM tot t JOIN ar a ON a.arm = t.arm
    UNION ALL SELECT c.arm, CASE k.k WHEN 0 THEN c.cell || '_per_game' ELSE 'share_' || c.cell END, CASE k.k WHEN 0 THEN a.n ELSE t.creeps END,
        CASE k.k WHEN 0 THEN 1.0 * c.c / a.n ELSE 1.0 * c.c / t.creeps END
        FROM cells c JOIN ar a ON a.arm = c.arm JOIN tot t ON t.arm = c.arm CROSS JOIN (SELECT 0 AS k UNION ALL SELECT 1) k
    UNION ALL SELECT arm, cell, n, value FROM lt
) WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || arm || ',') > 0) ORDER BY arm, cell
