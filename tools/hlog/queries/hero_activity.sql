-- A bot hero's minute by what it is doing, whatever the mode (ports the scratch minute.js): one row per arm, side, role and band, the
-- seconds of each minute in each category, pooled over the heroes and games read. Categories are exclusive and tested in this order,
-- from the snapshot at the start of each interval to the next one (ev=snap, about once a second):
--   dead      the hero was not alive, or the next snapshot came over 3 s later (a dead bot logs nothing)
--   base      within 2,200 of its own fountain
--   neutral   its target (`tgt`) is a neutral: a hero name never counts, an unit name holding a neutral word does (list below)
--   creep     a lane creep or siege unit ('creep' or 'siege' in the name)
--   hero      its target is a hero, or its mode is `attack`
--   building  a tower, barracks or ancient (tower, rax, fort, fillers)
--   retreat   mode `retreat`
--   stand     under 40 units a second to the next snapshot, no target of the kinds above
--   walk      anything else; split by the mode into walk_lane (laning, push_*, defend_* but defend_ally), walk_farm (farm, team_roam,
--             roam) and walk_other
-- minute.js tested a name against `neutral|kobold|troll|satyr|centaur|wolf|ogre|golem|harpy|ursa|wildkin|dragon|thunderhide|frostbitten|
-- warpine|prowler|gnoll|ghost|fel_beast|mud|ice_shaman|rock|roshan` before it tested for a hero, so a hero whose name holds one of those
-- (Ogre Magi, Ursa, Troll Warlord, Dragon Knight, Centaur Warrunner) counted as a neutral. Here `npc_dota_hero_*` is tested first.
-- It reads ev_snap and not the hero_sec view: hero_sec has no target, and a target kind is what separates a lane creep from a
-- neutral.
-- Columns: arm, side (`test` the label's seat, `opp` the other, NULL with no seat: view run_label), role (`core` pos 1-3, `supp` pos 4-5),
-- band (its first second: bands start at `from` and are `band` long), hero_games (heroes with an interval in the band, per game),
-- hero_secs (seconds read, intervals capped at 300 s), then per minute: s_creep, s_neutral, s_building, s_hero, s_walk, s_walk_lane,
-- s_walk_farm, s_walk_other, s_stand, s_retreat, s_base, s_dead (60 * the category's seconds / hero_secs; they add up to 60 with
-- s_walk's three parts counted once), lh_min and nw_min (a hero's last hits and net worth gained a minute of game time, dead
-- minutes in the divisor: the whole interval from one snapshot to the next, a death's gap too).
-- Params: like (a path fragment or run label) or batch (the exact run name), one is required; from, until (default 600 and 1200: an
-- interval counts when it starts in [from, until) and ends by until); band seconds (default 300).
-- A few seconds for a batch of six.
WITH gm AS MATERIALIZED (SELECT game_id, file, game, label FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
hm_hb AS MATERIALIZED (SELECT game_id, pid, max(team) AS team, max(pos) AS pos FROM ev_bot
    WHERE game_id IN (SELECT game_id FROM gm) GROUP BY game_id, pid),
hm_snap AS MATERIALIZED (
    SELECT s.game_id, s.pid, s.t, s.x, s.y, s.alive, s.mode, s.tgt, s.lh, s.nw,
        lead(s.t) OVER w AS t2, lead(s.x) OVER w AS x2, lead(s.y) OVER w AS y2, lead(s.lh) OVER w AS lh2, lead(s.nw) OVER w AS nw2
    FROM ev_snap s
    WHERE s.game_id IN (SELECT game_id FROM gm) AND s.t >= max(0, coalesce(:from, 600)) AND s.t <= coalesce(:until, 1200)
    WINDOW w AS (PARTITION BY s.game_id, s.pid ORDER BY s.t, s.seq)
),
hm_tk AS MATERIALIZED (
    SELECT tgt, CASE
        WHEN tgt LIKE 'npc\_dota\_hero\_%' ESCAPE '\' THEN 'hero'
        WHEN EXISTS (SELECT 1 FROM (VALUES ('neutral'), ('kobold'), ('troll'), ('satyr'), ('centaur'), ('wolf'), ('ogre'), ('golem'), ('harpy'),
            ('ursa'), ('wildkin'), ('dragon'), ('thunderhide'), ('frostbitten'), ('warpine'), ('prowler'), ('gnoll'), ('ghost'), ('fel_beast'),
            ('mud'), ('ice_shaman'), ('rock'), ('roshan')) w WHERE instr(d.tgt, w.column1) > 0) THEN 'neutral'
        WHEN instr(tgt, 'creep') > 0 OR instr(tgt, 'siege') > 0 THEN 'creep'
        WHEN instr(tgt, 'hero') > 0 THEN 'hero'
        WHEN instr(tgt, 'tower') > 0 OR instr(tgt, 'rax') > 0 OR instr(tgt, 'fort') > 0 OR instr(tgt, 'fillers') > 0 THEN 'building'
        ELSE 'other' END AS kind
    FROM (SELECT DISTINCT tgt FROM hm_snap WHERE tgt IS NOT NULL AND tgt <> '') d
),
hm_iv AS MATERIALIZED (
    SELECT p.game_id, p.pid, h.team, CASE WHEN h.pos <= 3 THEN 'core' ELSE 'supp' END AS role,
        coalesce(:from, 600) + CAST((p.t - coalesce(:from, 600)) / coalesce(:band, 300) AS INTEGER) * coalesce(:band, 300) AS band,
        p.t2 - p.t AS dt, min(p.t2 - p.t, 300) AS secs,
        CASE WHEN coalesce(p.alive, 0) = 0 OR p.t2 - p.t > 3 THEN 'dead'
            WHEN (p.x - CASE h.team WHEN 2 THEN -7000 ELSE 7000 END) * (p.x - CASE h.team WHEN 2 THEN -7000 ELSE 7000 END)
                + (p.y - CASE h.team WHEN 2 THEN -6500 ELSE 6400 END) * (p.y - CASE h.team WHEN 2 THEN -6500 ELSE 6400 END) < 2200 * 2200 THEN 'base'
            WHEN k.kind = 'neutral' THEN 'neutral'
            WHEN k.kind = 'creep' THEN 'creep'
            WHEN k.kind = 'hero' OR p.mode = 'attack' THEN 'hero'
            WHEN k.kind = 'building' THEN 'building'
            WHEN p.mode = 'retreat' THEN 'retreat'
            WHEN sqrt((p.x2 - p.x) * (p.x2 - p.x) + (p.y2 - p.y) * (p.y2 - p.y)) / max(p.t2 - p.t, 0.5) < 40 THEN 'stand'
            WHEN p.mode IN ('farm', 'team_roam', 'roam') THEN 'walk_farm'
            WHEN p.mode = 'laning' OR substr(p.mode, 1, 5) = 'push_' OR (substr(p.mode, 1, 7) = 'defend_' AND p.mode <> 'defend_ally') THEN 'walk_lane'
            ELSE 'walk_other' END AS cat,
        max(0, p.lh2 - p.lh) AS dlh, p.nw2 - p.nw AS dnw
    FROM hm_snap p JOIN hm_hb h ON h.game_id = p.game_id AND h.pid = p.pid
    LEFT JOIN hm_tk k ON k.tgt = p.tgt
    WHERE p.t2 IS NOT NULL AND p.t >= coalesce(:from, 600) AND p.t < coalesce(:until, 1200)
)
SELECT r.arm,
    CASE WHEN r.seat_team IS NULL THEN NULL WHEN r.seat_team = i.team THEN 'test' ELSE 'opp' END AS side,
    i.role, i.band, count(DISTINCT i.game_id * 100 + i.pid) AS hero_games, round(sum(i.secs)) AS hero_secs,
    round(60.0 * sum(CASE WHEN i.cat = 'creep' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_creep,
    round(60.0 * sum(CASE WHEN i.cat = 'neutral' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_neutral,
    round(60.0 * sum(CASE WHEN i.cat = 'building' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_building,
    round(60.0 * sum(CASE WHEN i.cat = 'hero' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_hero,
    round(60.0 * sum(CASE WHEN i.cat LIKE 'walk\_%' ESCAPE '\' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_walk,
    round(60.0 * sum(CASE WHEN i.cat = 'walk_lane' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_walk_lane,
    round(60.0 * sum(CASE WHEN i.cat = 'walk_farm' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_walk_farm,
    round(60.0 * sum(CASE WHEN i.cat = 'walk_other' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_walk_other,
    round(60.0 * sum(CASE WHEN i.cat = 'stand' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_stand,
    round(60.0 * sum(CASE WHEN i.cat = 'retreat' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_retreat,
    round(60.0 * sum(CASE WHEN i.cat = 'base' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_base,
    round(60.0 * sum(CASE WHEN i.cat = 'dead' THEN i.secs ELSE 0 END) / sum(i.secs), 1) AS s_dead,
    round(60.0 * sum(i.dlh) / sum(i.dt), 2) AS lh_min, round(60.0 * sum(i.dnw) / sum(i.dt)) AS nw_min
FROM hm_iv i LEFT JOIN run_label r ON r.game_id = i.game_id
GROUP BY r.arm, side, i.role, i.band
ORDER BY r.arm, side, i.role, i.band
