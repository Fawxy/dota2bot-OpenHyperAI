-- Fragment (`-- include: assist_rows`): the assist shadow's lines (assist_offer.ts, `ev=choice kind=assist`), one row each, joined to
-- the hero's and the partner's casts and the enemy's death; one definition for @assist_rows and @assist_shadow. The includer defines
-- `gm(game_id)` first. CTE `assist_rows(game_id, pid, team, pos, t0, slot, ...the line's fields..., cast3, same, pcast3, died)`:
--   t0      the second the joins start from: the line's own time when `want=1` (written at the first read with a spell to add, which
--           can be later than `slot`), `slot` when `want=0` (that line is written at the slot's close, 5 s or more after it)
--   cast3   the hero's first cast of a spell (no item) in [t0, t0 + 3], NULL none. The cast log names no target, so a spell thrown
--           at a creep counts
--   same    1 when the hero cast the line's pick `asp` in that window
--   pcast3  the partner's first cast of a spell in the same window
--   died    1 when the enemy hero has a death (fragment ep_death) in [t0, t0 + 8]
-- Ends with a comma.
-- ensure: ev_choice(pid, kind, slot, want, why, lane, mode, apid, hep, aehp, ahd, apd, hhp, amn, amx, asl, asp, ask, asc, asd, aov, aoe, aon, aet, aen, aal, adis, acd, acr, amc)
-- ensure: ev_cast(pid, ab)
-- include: ep_death
assist_line AS MATERIALIZED (
    SELECT c.*, CASE WHEN c.want = 1 THEN c.t ELSE c.slot END AS t0
    FROM gm CROSS JOIN ev_choice c ON c.game_id = gm.game_id
    WHERE c.kind = 'assist'
),
assist_rows AS (
    SELECT c.game_id, c.pid, l.team, l.pos, c.t0, c.slot, c.lane, c.want, c.why, c.mode, c.apid, c.hep, c.aehp, c.ahd, c.apd, c.hhp,
        c.amn, c.amx, c.asl, c.asp, c.ask, c.asc, c.asd, c.aov, c.aoe, c.aon, c.aet, c.aen, c.aal, c.adis, c.acd, c.acr, c.amc,
        (SELECT k.ab FROM ev_cast k WHERE k.game_id = c.game_id AND k.pid = c.pid AND k.t >= c.t0 AND k.t <= c.t0 + 3
            AND k.ab NOT LIKE 'item_%' ORDER BY k.t LIMIT 1) AS cast3,
        EXISTS (SELECT 1 FROM ev_cast k WHERE k.game_id = c.game_id AND k.pid = c.pid AND k.t >= c.t0 AND k.t <= c.t0 + 3
            AND k.ab = c.asp) AS same,
        (SELECT k.ab FROM ev_cast k WHERE k.game_id = c.game_id AND k.pid = c.apid AND k.t >= c.t0 AND k.t <= c.t0 + 3
            AND k.ab NOT LIKE 'item_%' ORDER BY k.t LIMIT 1) AS pcast3,
        EXISTS (SELECT 1 FROM ep_death e WHERE e.game_id = c.game_id AND e.pid = c.hep AND e.t >= c.t0 AND e.t <= c.t0 + 8) AS died
    FROM assist_line c LEFT JOIN lineup l ON l.game_id = c.game_id AND l.pid = c.pid
),
