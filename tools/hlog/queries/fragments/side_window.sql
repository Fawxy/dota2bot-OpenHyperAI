-- Fragment (`-- include: side_window`, after replay_heroes; params game, arm): the side lanes' cores and their lane partners in the replay store, as @side_missed reads them.
-- pts, home: a bot hero's lane, as @gain_ledger (hero_pos every 5 s over 1:00-5:00, the modal lane, base and other not counted). ph: every hero's lane (a pro game's from rp_hero.lane, a swap game left out,
-- a log's bot game's from home), the lane partners' source. cores: pos 1 in its team's safe lane (Radiant bot, Dire top) and pos 3 in its off lane (Radiant top, Dire bot), a hero whose lane is another
-- one left out; arm pro, ours or oha as in replay_heroes (`game`: only that game_id; `arm` is applied where the funnel reads a core, as in mid_window). mp: one row per core with its enemy team (eteam),
-- its lane and its base attack range (rg, bat, ranged: hero_base, a temp table made from hero_data.json). sp: one row per (core, ppid), every other hero of its team with the same ph lane: the lane
-- partner(s), the support in a pro game. Ends with a comma.
pts AS (
    SELECT 'sec' AS kind, b.game_id * 16 + b.pid AS k, CAST(round(p.t) AS INT) AS seq, p.t, p.x, p.y
    FROM bots b CROSS JOIN hero_pos p ON p.game_id = b.game_id AND p.pid = b.pid AND p.t >= 60 AND p.t < 300
    WHERE CAST(round(p.t * 5) AS INT) % 25 = 0
),
-- include: lane_label
home AS (
    SELECT k, lane, row_number() OVER (PARTITION BY k ORDER BY count(*) DESC, min(seq)) AS rk
    FROM lab WHERE lane NOT IN ('base', 'other') GROUP BY k, lane
),
ph AS MATERIALIZED (
    SELECT r.game_id, r.pid, r.team, gm.rarm AS arm, r.hero, r.pos, r.lane
    FROM rp_hero r JOIN gm ON gm.game_id = r.game_id
    WHERE gm.rarm IS NOT NULL AND NOT EXISTS (SELECT 1 FROM rp_hero s WHERE s.game_id = r.game_id AND s.swap = 1)
    UNION ALL
    SELECT b.game_id, b.pid, b.team, b.arm, b.hero, b.pos, h.lane
    FROM bots b LEFT JOIN home h ON h.k = b.game_id * 16 + b.pid AND h.rk = 1
),
cores AS MATERIALIZED (
    SELECT * FROM ph
    WHERE pos IN (1, 3) AND (:game IS NULL OR game_id = :game)
        AND lane = CASE WHEN (pos = 1) = (team = 2) THEN 'bot' ELSE 'top' END
),
mp AS MATERIALIZED (
    SELECT a.game_id, a.pid, a.team, a.arm, a.hero, a.pos, a.lane, 5 - a.team AS eteam, ha.range AS rg, ha.bat, ha.ranged
    FROM cores a LEFT JOIN hero_base ha ON ha.hero = a.hero
),
sp AS MATERIALIZED (
    SELECT a.game_id, a.pid, p.pid AS ppid FROM cores a JOIN ph p ON p.game_id = a.game_id AND p.team = a.team AND p.pid <> a.pid AND p.lane = a.lane
),
