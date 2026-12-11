-- Ours.RoamGrab (oha_sanity.ts Engaged): by game half and position, the times a hero file asked J.IsGoingOnSomeone during
-- team roam's last-hit grab (ev=sanity kind grab_cast, one per run; `on` 1 answered no) and the spell casts that came
-- within 1 s of such an ask (ev=cast trg 1). On the off arm those casts are what the switch would refuse, an upper bound:
-- another branch may have cast. Compare a seat's arm with the other seat's off arm, never the totals of one game.
-- Params: like (LIKE pattern on games.file).
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id FROM games WHERE file LIKE coalesce(:like, '%')),
pos AS (SELECT game_id, pid, min(pos) AS pos FROM ev_bot GROUP BY game_id, pid),
asks AS (
    SELECT s.game_id, s.pid, CASE WHEN s.t < 600 THEN '0-10' ELSE '10-20+' END AS half, s."on", count(*) AS asks, sum(s.th = 1) AS asks_hero
    FROM ev_sanity s JOIN gm ON gm.game_id = s.game_id
    WHERE s.kind = 'grab_cast'
    GROUP BY 1, 2, 3, 4
),
casts AS (
    SELECT c.game_id, c.pid, CASE WHEN c.t < 600 THEN '0-10' ELSE '10-20+' END AS half,
        sum(c.ab NOT LIKE 'item_%') AS spells, sum(c.cl = 'k') AS disables, sum(c.ab LIKE 'item_%') AS items
    FROM ev_cast c JOIN gm ON gm.game_id = c.game_id
    WHERE c.trg = 1
    GROUP BY 1, 2, 3
)
SELECT a.half, a."on", p.pos, count(*) AS heroes, sum(a.asks) AS asks, sum(a.asks_hero) AS asks_hero,
    sum(coalesce(c.spells, 0)) AS spells, sum(coalesce(c.disables, 0)) AS disables, sum(coalesce(c.items, 0)) AS items
FROM asks a
LEFT JOIN casts c ON c.game_id = a.game_id AND c.pid = a.pid AND c.half = a.half
LEFT JOIN pos p ON p.game_id = a.game_id AND p.pid = a.pid
GROUP BY a.half, a."on", p.pos
ORDER BY a.half, p.pos, a."on"
