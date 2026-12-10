-- What a hero in push mode did at an enemy tower: one row per game and bot hero, over its living snapshots (one a second) in
-- [from, until) in any push mode within 1,200 of a standing enemy tower (map_towers; fallen at its ev=building_fall).
-- Columns: file, game, label, arm, side (`test` the label's seat, `opp` the other, NULL with no seat: view run_label), team, pid,
-- hero, pos, then:
--   at_s       those snapshots (the nearest standing enemy tower is "the tower")
--   tw_s, crp_s, hero_s, bld_s, none_s   of at_s, by the hero's attack target (ev_snap tgt): an enemy tower, a creep (any other
--              unit not a hero or building), a hero, another building, nothing
--   open_s     of at_s, those with no living enemy bot hero within 1,600 of the hero (its snapshot in the second before);
--              open_tw_s, open_none_s its tower and nothing seconds
--   wave_s     of at_s, those with the team's own wave front in the tower's lane within 1,000 of the tower (ev_front, the last at or
--              before the snapshot); NULL lanes (base towers) never count
--   died8      the hero's deaths (fragment ep_death) with an at_s snapshot in the 8 s before
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (default 600 and 1200).
-- ensure: ev_snap(pid, x, y, hp, deaths, mode, tgt)
-- ensure: ev_bot(pid, team, hero, pos)
-- ensure: ev_front(team, topx, topy, midx, midy, botx, boty)
-- ensure: ev_building_fall(team, kind, id)
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: map_towers
-- include: ep_death
pt_hb AS MATERIALIZED (
    SELECT game_id, pid, max(team) AS team, max(hero) AS hero, max(pos) AS pos FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY 1, 2
),
pt_push AS MATERIALIZED (
    SELECT s.game_id, s.pid, b.team, s.t, s.x, s.y, s.tgt
    FROM ev_snap s JOIN pt_hb b ON b.game_id = s.game_id AND b.pid = s.pid
    WHERE s.hp > 0 AND s.mode LIKE 'push\_%' ESCAPE '\' AND s.t >= coalesce(:from, 600) AND s.t < coalesce(:until, 1200)
),
pt_tw AS MATERIALIZED (
    SELECT p.*, m.lane, m.x AS tx, m.y AS ty,
        row_number() OVER (PARTITION BY p.game_id, p.pid, p.t ORDER BY (p.x - m.x) * (p.x - m.x) + (p.y - m.y) * (p.y - m.y)) AS k
    FROM pt_push p JOIN mtw m ON m.team = 5 - p.team
    WHERE (p.x - m.x) * (p.x - m.x) + (p.y - m.y) * (p.y - m.y) <= 1200 * 1200
        AND NOT EXISTS (SELECT 1 FROM ev_building_fall f WHERE f.game_id = p.game_id AND f.team = m.team AND f.kind = 'tower'
            AND f.id = m.id AND f.t <= p.t)
),
pt_at AS MATERIALIZED (
    SELECT a.game_id, a.pid, a.team, a.t,
        CASE WHEN a.tgt IS NULL OR a.tgt = '' THEN 'none'
            WHEN a.tgt LIKE CASE a.team WHEN 2 THEN 'npc_dota_badguys_tower%' ELSE 'npc_dota_goodguys_tower%' END THEN 'tw'
            WHEN a.tgt LIKE 'npc_dota_hero%' THEN 'hero'
            WHEN a.tgt LIKE '%tower%' OR a.tgt LIKE '%rax%' OR a.tgt LIKE '%fort%' OR a.tgt LIKE '%fillers%' OR a.tgt LIKE '%healers%' THEN 'bld'
            ELSE 'crp' END AS tk,
        NOT EXISTS (SELECT 1 FROM pt_hb e JOIN ev_snap o ON o.game_id = e.game_id AND o.pid = e.pid
            WHERE e.game_id = a.game_id AND e.team = 5 - a.team AND o.t BETWEEN a.t - 1 AND a.t AND o.hp > 0
                AND (o.x - a.x) * (o.x - a.x) + (o.y - a.y) * (o.y - a.y) <= 1600 * 1600) AS open,
        (SELECT CASE a.lane WHEN 'top' THEN (f.topx - a.tx) * (f.topx - a.tx) + (f.topy - a.ty) * (f.topy - a.ty)
                WHEN 'mid' THEN (f.midx - a.tx) * (f.midx - a.tx) + (f.midy - a.ty) * (f.midy - a.ty)
                WHEN 'bot' THEN (f.botx - a.tx) * (f.botx - a.tx) + (f.boty - a.ty) * (f.boty - a.ty) END
            FROM ev_front f WHERE f.game_id = a.game_id AND f.team = a.team AND f.t <= a.t ORDER BY f.t DESC LIMIT 1) <= 1000 * 1000 AS wave
    FROM pt_tw a WHERE a.k = 1
)
SELECT gm.file, gm.game, gm.label, r.arm,
    CASE WHEN r.seat_team IS NULL THEN NULL WHEN r.seat_team = b.team THEN 'test' ELSE 'opp' END AS side,
    b.team, b.pid, b.hero, b.pos,
    count(a.t) AS at_s,
    coalesce(sum(a.tk = 'tw'), 0) AS tw_s, coalesce(sum(a.tk = 'crp'), 0) AS crp_s, coalesce(sum(a.tk = 'hero'), 0) AS hero_s,
    coalesce(sum(a.tk = 'bld'), 0) AS bld_s, coalesce(sum(a.tk = 'none'), 0) AS none_s,
    coalesce(sum(a.open), 0) AS open_s, coalesce(sum(a.open AND a.tk = 'tw'), 0) AS open_tw_s,
    coalesce(sum(a.open AND a.tk = 'none'), 0) AS open_none_s,
    coalesce(sum(a.wave), 0) AS wave_s,
    (SELECT count(*) FROM ep_death d WHERE d.game_id = b.game_id AND d.pid = b.pid AND d.t >= coalesce(:from, 600)
        AND d.t < coalesce(:until, 1200) + 8
        AND EXISTS (SELECT 1 FROM pt_at x WHERE x.game_id = d.game_id AND x.pid = d.pid AND x.t BETWEEN d.t - 8 AND d.t)) AS died8
FROM gm JOIN pt_hb b ON b.game_id = gm.game_id
LEFT JOIN pt_at a ON a.game_id = b.game_id AND a.pid = b.pid
LEFT JOIN run_label r ON r.game_id = gm.game_id
GROUP BY gm.game_id, b.pid
ORDER BY gm.file, gm.game, b.team, b.pos
