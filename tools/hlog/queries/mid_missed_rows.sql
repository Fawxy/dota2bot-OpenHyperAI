-- One row per enemy mid-lane creep a mid did not last-hit before 10:00 (`--p rows=1` of @mid_missed; `lh=1` adds the mid's own last hits, link lh). Definitions in mid_missed.sql and
-- fragments/mm_rows.sql. Columns: game (label), arm, pid, hero, td (s), minute, uid, kind (rp_unit.type), who (got it: deny, ally_hero, tower, creep, other), link, cause, detail (busy: what the mid was
-- doing; away: where; success: swing kind rel or prog, or hit when only a hit row found it), late_s, swing_face (degrees), hits (the mid's hits on the creep ever), hit_last2, chance, clean, in_tw,
-- d_own and d_en (the death spot to the mid's / the enemy's tier-1 mid tower), clash_d0 and clash_d5 (the clash point to the mid's own tier-1 at the death second and 5 s before), n_own and n_en (the
-- fronts' creep counts), tshots (tower shots on the creep), and the mid at td - 2: d_b2 (to the creep), own_f, en_f, tw_own, ec500, ac500, hp_b2, mana_b2, ne_pid, ne_d, act_b2, move (closing,
-- hold, away over the 2 s); tl_d (distance to the creep at the last moment a swing could land), binf (the last cast's ability in the 1.5 s before). Params: like, arm, game, pid, chance, reach, clean, lh.
WITH
-- include: replay_heroes
-- include: mid_window
mm_scope AS (SELECT :ctype AS ctype, :reach AS reach),
-- include: mm_rows
z AS (SELECT 1)
SELECT (SELECT label FROM games WHERE game_id = m.game_id) AS game, m.arm, m.pid, m.hero, round(m.td, 2) AS td, m.minute, m.uid, m.type AS kind, m.who, m.link, m.cause, m.detail,
    round(m.late_s, 2) AS late_s, round(m.face_err) AS swing_face, m.hits, m.hit_last2, m.chance, m.clean, m.in_tw, round(m.d_own) AS d_own, round(m.d_en) AS d_en,
    round(m.clash_d0) AS clash_d0, round(m.clash_d5) AS clash_d5, m.n_own, m.n_en, m.tshots, round(m.d_b2) AS d_b2, m.own_f, m.en_f, m.tw_own, m.ec500, m.ac500,
    round(m.hp_b2, 2) AS hp_b2, round(m.mana_b2, 2) AS mana_b2, m.ne_pid, round(m.ne_d) AS ne_d, m.act_b2, m.move, round(m.tl_d) AS tl_d, m.binf
FROM mm m WHERE m.link <> 'lh' OR :lh = 1
ORDER BY m.game_id, m.td, m.pid
