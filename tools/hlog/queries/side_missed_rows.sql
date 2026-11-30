-- One row per enemy lane creep of a side-lane core's lane that the core did not last-hit before 10:00 (`--p rows=1` of @side_missed; `lh=1` adds the core's own last hits, link lh). Definitions in side_missed.sql and
-- fragments/sm_rows.sql. Columns: game (label), arm, pid, hero, pos, lane, td (s), minute, uid, kind (rp_unit.type), who (got it: deny, ally_lane, ally_other, tower, creep, other), link, cause, detail (busy: what the core was
-- doing; away: where; success: swing kind rel or prog, or hit when only a hit row found it), late_s, swing_face (degrees), hits (the core's hits on the creep ever), hit_last2, chance, in_tw, d_own and d_en (the death spot
-- to the core's / the enemy's tier-1 tower of the lane), n_own and n_en (the fronts' creep counts), tshots (tower shots on the creep), and the core at td - 2: d_b2 (to the creep), own_f, en_f, tw_own, ec500, ac500, hp_b2,
-- mana_b2, ne_pid, ne_d, act_b2, move (closing, hold, away over the 2 s); tl_d (distance to the creep at the last moment a swing could land), binf (the last cast's ability in the 1.5 s before); and the XP share: xs (the
-- core within 1500 of the death spot), xn (other allies within 1500), xp (a lane partner within 1500). Params: like, arm, game, pid, chance, reach, lh.
WITH
-- include: replay_heroes
-- include: side_window
mm_scope AS (SELECT :ctype AS ctype, :reach AS reach),
-- include: sm_rows
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = m.game_id) AS game, m.arm, m.pid, m.hero, m.pos, m.lane, round(m.td, 2) AS td, m.minute, m.uid, m.type AS kind, m.who, m.link, m.cause, m.detail,
    round(m.late_s, 2) AS late_s, round(m.face_err) AS swing_face, m.hits, m.hit_last2, m.chance, m.in_tw, round(m.d_own) AS d_own, round(m.d_en) AS d_en,
    m.n_own, m.n_en, m.tshots, round(m.d_b2) AS d_b2, m.own_f, m.en_f, m.tw_own, m.ec500, m.ac500,
    round(m.hp_b2, 2) AS hp_b2, round(m.mana_b2, 2) AS mana_b2, m.ne_pid, round(m.ne_d) AS ne_d, m.act_b2, m.move, round(m.tl_d) AS tl_d, m.binf, x.xs, x.xn, x.xp
FROM mm m LEFT JOIN sx x ON x.game_id = m.game_id AND x.pid = m.pid AND x.uid = m.uid WHERE m.link <> 'lh' OR :lh = 1
ORDER BY m.game_id, m.td, m.pid
