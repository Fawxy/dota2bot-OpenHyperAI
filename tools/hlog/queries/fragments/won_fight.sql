-- Fragment (`-- include: won_fight`): the one definition of a won fight. Needs `gm(game_id)` and fragment ep_death before it, and the
-- params from and until (defaults 600 and 1200). CTEs:
--   bt_hb(game_id, pid, team)          each bot's team
--   bt_death(game_id, team, t, n)      ep_death's deaths with the dead hero's team
--   bt_won(game_id, team, t, built)    one row a won fight: `team` won it, `t` is its first enemy death, built 1 when an enemy building fell
--                                      in [t, t + 110].
-- A fight is won when the enemy lost at least 2 more heroes than `team` did: enemy deaths in [d, d + 20] less own deaths in
-- [d - 10, d + 20], for an enemy death at d. After a won fight the next one is read from d + 110 (20 s of fight and the 90 s its
-- follow-up is judged over), so one rout is one fight. A first death in [from, until - 90) is judged. Ends with a comma.
-- ensure: ev_building_fall(team, kind, tier)
-- ensure: ev_bot(pid, team)
bt_hb AS MATERIALIZED (SELECT game_id, pid, max(team) AS team FROM ev_bot WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id, pid),
bt_death AS MATERIALIZED (SELECT d.game_id, h.team, d.t, d.n FROM ep_death d JOIN bt_hb h ON h.game_id = d.game_id AND h.pid = d.pid),
bt_cand AS MATERIALIZED (
    SELECT d.game_id, 5 - d.team AS team, d.t FROM bt_death d
    WHERE d.t >= coalesce(:from, 600) AND d.t < coalesce(:until, 1200) - 90
        AND (SELECT coalesce(sum(e.n), 0) FROM bt_death e WHERE e.game_id = d.game_id AND e.team = d.team AND e.t BETWEEN d.t AND d.t + 20)
          - (SELECT coalesce(sum(o.n), 0) FROM bt_death o WHERE o.game_id = d.game_id AND o.team <> d.team AND o.t BETWEEN d.t - 10 AND d.t + 20) >= 2
),
bt_chain(game_id, team, t) AS (
    SELECT game_id, team, min(t) FROM bt_cand GROUP BY game_id, team
    UNION ALL
    SELECT c.game_id, c.team, (SELECT min(k.t) FROM bt_cand k WHERE k.game_id = c.game_id AND k.team = c.team AND k.t >= c.t + 110)
    FROM bt_chain c WHERE c.t IS NOT NULL
),
bt_won AS (
    SELECT c.game_id, c.team, c.t,
        EXISTS (SELECT 1 FROM ev_building_fall f WHERE f.game_id = c.game_id AND f.team = 5 - c.team AND f.t BETWEEN c.t AND c.t + 110) AS built
    FROM bt_chain c WHERE c.t IS NOT NULL
),
