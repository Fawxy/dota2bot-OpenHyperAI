-- Why a mid did not get each enemy mid-lane creep before 10:00, from the bot logs (the log twin of @mid_missed, over the replay store): one cell per arm. Rows: @mid_missed_log_rows.
-- Columns: arm (ours, oha; with split=1 ours_on, ours_off, oha_on, oha_off: the batch's switch under test, the label's arm), cell, n (mid-games for a per-game cell, creeps for a share), value.
-- Creeps: every enemy lane creep of lane mid that died before 10:00 (fragment mml_rows), one row per mid. Cells, as @mid_missed: mid_games, creeps_per_game, lh_per_game, share_lh, <link>_per_game and share_<link>
-- (links success, take, position), <link>_<cause>_per_game and share_<link>_<cause>, who_<who>_per_game and share_who_<who> (the killer, over the missed creeps), busy_<what>_per_game and away_<where>_per_game;
-- for ours also said_<said>_per_game and share_said_<said> (over the missed creeps), take_said_<said>_per_game and near_said_<said>_per_game (position/near creeps), and chance_missed_per_game.
-- Shares are of the creeps the params leave in (a split with none in a mid-game does not count that game).
-- Params: like or batch (run names, comma-joined; one is required), pid, arm, chance (1: only creeps that died within the mid's attack range + 300), reach (1: only creeps that died within 860 of the mid's own tier-1 tower), split (1), until.
-- Known differences from @mid_missed (the replay twin): (1) swings are seen at 1 Hz for oha (snap attack target only) and by snap or job for ours, so success reads low and take high against the twin; success + take is the comparable sum.
-- (2) reach and chance use the snap's current attack range; the twin uses base range and, for chance, a clean 1v1 second.
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, label, CASE run_label_part(label, 'seat') WHEN 'rad' THEN 2 WHEN 'dire' THEN 3 END AS seat_team,
        run_label_part(label, 'batch') AS bat, run_label_part(label, 'arm') AS sw FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR instr(',' || coalesce(:batch, '') || ',', ',' || run_label_part(label, 'batch') || ',') > 0)),
-- include: mml_rows
mx AS MATERIALIZED (SELECT CASE WHEN :split = 1 THEN arm || '_' || coalesce(sw, '') ELSE arm END AS a, link, coalesce(cause, '') AS cause, who, coalesce(detail, '') AS detail,
        coalesce(said, '') AS said, chance, game_id * 16 + pid AS gp FROM mm),
cells AS MATERIALIZED (
    SELECT a, cell, d, CASE WHEN cell = '_games' THEN count(DISTINCT gp) ELSE count(*) END AS c FROM (
        SELECT mx.a, mx.gp, k.d0 AS d, CASE k.k
            WHEN 1 THEN CASE WHEN link = 'lh' THEN 'lh' END
            WHEN 2 THEN CASE WHEN link <> 'lh' THEN link END
            WHEN 3 THEN CASE WHEN link <> 'lh' THEN link || '_' || cause END
            WHEN 4 THEN CASE WHEN link <> 'lh' THEN 'who_' || who END
            WHEN 5 THEN CASE WHEN link = 'take' AND cause = 'busy' THEN 'busy_' || detail END
            WHEN 6 THEN CASE WHEN link = 'position' AND cause = 'away' THEN 'away_' || detail END
            WHEN 7 THEN CASE WHEN link <> 'lh' AND said <> '' THEN 'said_' || said END
            WHEN 8 THEN CASE WHEN link = 'take' AND said <> '' THEN 'take_said_' || said END
            WHEN 9 THEN CASE WHEN link = 'position' AND cause = 'near' AND said <> '' THEN 'near_said_' || said END
            WHEN 10 THEN CASE WHEN link <> 'lh' AND chance = 1 THEN 'chance_missed' END
            WHEN 11 THEN '_games' WHEN 12 THEN '_creeps' WHEN 13 THEN CASE WHEN link <> 'lh' THEN '_miss' END END AS cell
        FROM mx CROSS JOIN (SELECT 1 AS k, 'all' AS d0 UNION ALL SELECT 2, 'all' UNION ALL SELECT 3, 'all' UNION ALL SELECT 4, 'miss' UNION ALL SELECT 5, 'all' UNION ALL SELECT 6, 'all'
            UNION ALL SELECT 7, 'miss' UNION ALL SELECT 8, 'miss' UNION ALL SELECT 9, 'miss' UNION ALL SELECT 10, 'all' UNION ALL SELECT 11, 'all' UNION ALL SELECT 12, 'all' UNION ALL SELECT 13, 'all') k
    ) WHERE cell IS NOT NULL GROUP BY a, cell, d
),
w AS MATERIALIZED (
    SELECT a, cell, d, c, max(CASE WHEN cell = '_games' THEN c END) OVER (PARTITION BY a) AS n, max(CASE WHEN cell = '_creeps' THEN c END) OVER (PARTITION BY a) AS creeps,
        max(CASE WHEN cell = '_miss' THEN c END) OVER (PARTITION BY a) AS mis FROM cells
)
SELECT a AS arm, name AS cell, nn AS n, round(value, 4) AS value FROM (
    SELECT w.a, CASE WHEN w.cell = '_games' THEN 'mid_games' WHEN w.cell = '_creeps' THEN 'creeps_per_game' WHEN k.k = 0 THEN w.cell || '_per_game' ELSE 'share_' || w.cell END AS name,
        CASE WHEN k.k = 0 OR w.cell IN ('_games', '_creeps') THEN w.n WHEN w.d = 'miss' THEN w.mis ELSE w.creeps END AS nn,
        CASE WHEN w.cell = '_games' THEN w.c WHEN k.k = 0 OR w.cell = '_creeps' THEN 1.0 * w.c / w.n WHEN w.d = 'miss' THEN 1.0 * w.c / w.mis ELSE 1.0 * w.c / w.creeps END AS value
    FROM w CROSS JOIN (SELECT 0 AS k UNION ALL SELECT 1) k
    WHERE w.cell <> '_miss' AND (k.k = 0 OR w.cell NOT IN ('_games', '_creeps', 'chance_missed'))
) WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || a || ',') > 0) ORDER BY arm, cell
