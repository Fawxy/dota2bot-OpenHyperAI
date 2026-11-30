-- Why a side-lane core did not get each enemy lane creep of its lane before 10:00, from the bot logs (the log twin of @side_missed, over the replay store; the side-lane twin of @mid_missed_log): one cell per arm and position.
-- Rows: @side_missed_log_rows.
-- Columns: arm (ours, oha; with split=1 ours_on, ours_off, oha_on, oha_off: the batch's switch under test, the label's arm), pos (1: the safe-lane core, 3: the off-lane core), cell, n (core-games for a per-game cell, creeps for a share), value.
-- Cores: ev_bot pos 1 in its team's safe lane (Radiant bot, Dire top) and pos 3 in its off lane (Radiant top, Dire bot); a hero's lane is the modal lane over 1:00-5:00 of its snapshots every 5 s, as @gain_ledger does it; a core in
-- another lane is left out. Creeps: every enemy lane creep of the core's lane that died before 10:00 (fragment sml_rows), one row per core. Cells, as @side_missed: core_games, creeps_per_game, lh_per_game, share_lh, <link>_per_game and
-- share_<link> (links success, take, position), <link>_<cause>_per_game and share_<link>_<cause>, who_<who>_per_game and share_who_<who> (the killer, over the missed creeps; who_ally_lane is the lane partner's own last hits,
-- ally_other another hero of the team), busy_<what>_per_game and away_<where>_per_game; for ours also said_<said>_per_game and share_said_<said> (over the missed creeps), take_said_<said>_per_game and near_said_<said>_per_game
-- (position/near creeps), and chance_missed_per_game. `said` is read for any hero that has creep lines (the creep row and the decider are not mid-only).
-- The XP share, over all the creeps the params leave in (last hit or not): share_xp_core (the core within 1500 of the creep's death place), share_xp_partner (and a lane partner), share_xp_alone (and no other ally), share_xp_other
-- (no lane partner, another ally), xp_allies_mean (n creeps with the core in range; the mean of the other allies in range). Positions are the snapshots, 1 Hz, interpolated to the death time.
-- Shares are of the creeps the params leave in (a split with none in a core-game does not count that game).
-- Params: like or batch (run names, comma-joined; one is required), pid, arm, chance (1: only creeps that died within the core's attack range + 300), reach (1: only creeps that died within 860 of the core's own tier-1 tower of the lane), split (1), until.
-- Known differences from @side_missed (the replay twin): (1) swings are seen at 1 Hz for oha (snap attack target only) and by snap or job for ours, so success reads low and take high against the twin; success + take is the comparable sum.
-- (2) reach and chance use the snap's current attack range; the twin uses base range. (3) The XP positions are the 1 Hz snapshots, the twin's hero_pos at 5 Hz. (4) A log's lane is the modal lane of snapshots, a pro game's rp_hero.lane.
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, label, CASE run_label_part(label, 'seat') WHEN 'rad' THEN 2 WHEN 'dire' THEN 3 END AS seat_team,
        run_label_part(label, 'batch') AS bat, run_label_part(label, 'arm') AS sw FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR instr(',' || coalesce(:batch, '') || ',', ',' || run_label_part(label, 'batch') || ',') > 0)),
-- include: sml_rows
mx AS MATERIALIZED (SELECT CASE WHEN :split = 1 THEN m.arm || '_' || coalesce(m.sw, '') ELSE m.arm END AS a, m.pos, m.link, coalesce(m.cause, '') AS cause, m.who, coalesce(m.detail, '') AS detail,
        coalesce(m.said, '') AS said, m.chance, m.game_id * 16 + m.pid AS gp, x.xs, x.xn, x.xp
    FROM mm m LEFT JOIN sx x ON x.game_id = m.game_id AND x.pid = m.pid AND x.uid = m.uid),
cells AS MATERIALIZED (
    SELECT a, pos, cell, d, CASE WHEN cell = '_games' THEN count(DISTINCT gp) WHEN cell = 'xp_allies' THEN sum(xn) ELSE count(*) END AS c FROM (
        SELECT mx.a, mx.pos, mx.gp, mx.xn, k.d0 AS d, CASE k.k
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
            WHEN 11 THEN '_games' WHEN 12 THEN '_creeps' WHEN 13 THEN CASE WHEN link <> 'lh' THEN '_miss' END
            WHEN 14 THEN CASE WHEN xs = 1 THEN 'xp_core' END
            WHEN 15 THEN CASE WHEN xs = 1 AND xp = 1 THEN 'xp_partner' END
            WHEN 16 THEN CASE WHEN xs = 1 AND xn = 0 THEN 'xp_alone' END
            WHEN 17 THEN CASE WHEN xs = 1 AND xp = 0 AND xn > 0 THEN 'xp_other' END
            WHEN 18 THEN CASE WHEN xs = 1 THEN 'xp_allies' END END AS cell
        FROM mx CROSS JOIN (SELECT 1 AS k, 'all' AS d0 UNION ALL SELECT 2, 'all' UNION ALL SELECT 3, 'all' UNION ALL SELECT 4, 'miss' UNION ALL SELECT 5, 'all' UNION ALL SELECT 6, 'all'
            UNION ALL SELECT 7, 'miss' UNION ALL SELECT 8, 'miss' UNION ALL SELECT 9, 'miss' UNION ALL SELECT 10, 'all' UNION ALL SELECT 11, 'all' UNION ALL SELECT 12, 'all' UNION ALL SELECT 13, 'all'
            UNION ALL SELECT 14, 'all' UNION ALL SELECT 15, 'all' UNION ALL SELECT 16, 'all' UNION ALL SELECT 17, 'all' UNION ALL SELECT 18, 'all') k
    ) WHERE cell IS NOT NULL GROUP BY a, pos, cell, d
),
w AS MATERIALIZED (
    SELECT a, pos, cell, d, c, max(CASE WHEN cell = '_games' THEN c END) OVER (PARTITION BY a, pos) AS n, max(CASE WHEN cell = '_creeps' THEN c END) OVER (PARTITION BY a, pos) AS creeps,
        max(CASE WHEN cell = '_miss' THEN c END) OVER (PARTITION BY a, pos) AS mis,
        max(CASE WHEN cell = 'xp_allies' THEN c END) OVER (PARTITION BY a, pos) AS xa FROM cells
)
SELECT a AS arm, pos, name AS cell, nn AS n, round(value, 4) AS value FROM (
    SELECT w.a, w.pos, CASE WHEN w.cell = '_games' THEN 'core_games' WHEN w.cell = '_creeps' THEN 'creeps_per_game' WHEN k.k = 2 THEN 'xp_allies_mean' WHEN k.k = 0 THEN w.cell || '_per_game' ELSE 'share_' || w.cell END AS name,
        CASE WHEN k.k = 2 THEN w.c WHEN k.k = 0 OR w.cell IN ('_games', '_creeps') THEN w.n WHEN w.d = 'miss' THEN w.mis ELSE w.creeps END AS nn,
        CASE WHEN k.k = 2 THEN 1.0 * w.xa / w.c WHEN w.cell = '_games' THEN w.c WHEN k.k = 0 OR w.cell = '_creeps' THEN 1.0 * w.c / w.n WHEN w.d = 'miss' THEN 1.0 * w.c / w.mis ELSE 1.0 * w.c / w.creeps END AS value
    FROM w CROSS JOIN (SELECT 0 AS k UNION ALL SELECT 1 UNION ALL SELECT 2) k
    WHERE w.cell <> '_miss' AND (k.k <> 2 OR w.cell = 'xp_core') AND (k.k = 0 OR w.cell NOT IN ('_games', '_creeps', 'chance_missed')) AND w.cell <> 'xp_allies' AND (k.k <> 0 OR w.cell NOT LIKE 'xp\_%' ESCAPE '\')
) WHERE (:arm IS NULL OR instr(',' || :arm || ',', ',' || a || ',') > 0) ORDER BY arm, pos, cell
