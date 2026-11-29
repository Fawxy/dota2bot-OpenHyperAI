-- Fragment (`-- include: mid_rate`, after mid_window): rate: per game and mid, the last hits plus denies (rs_hero c_lh + c_dn) it gained per clean second
-- (per_sec), the rate the funnels' expected counts are made from. Ends with a comma.
rate AS MATERIALIZED (
    SELECT m.game_id, m.pid, 1.0 * sum((r.c_lh + r.c_dn) - coalesce(r0.c_lh + r0.c_dn, 0)) / count(*) AS per_sec
    FROM mp m CROSS JOIN cs ON cs.game_id = m.game_id
        CROSS JOIN rs_hero r ON r.game_id = m.game_id AND r.pid = m.pid AND r.t = cs.t
        LEFT JOIN rs_hero r0 ON r0.game_id = m.game_id AND r0.pid = m.pid AND r0.t = cs.t - 1
    GROUP BY m.game_id, m.pid
),
