-- The danger read's lines, one row each (danger_read.ts `ev=danger`: per living bot hero, once a second, what the enemies in reach
-- within 3 s would do and the walk to cover), with what happened to that hero next. Graded by danger_grade.js.
-- Columns: game_id, file, game, pid, t, hpp (HP percent), cls (lethal | zone | chip | safe), mg (margin to cover, seconds), otw (tier of an
-- allied tower holding the hero, else 0), vis (visible enemy heroes within 1,600), and the outcomes:
--   to_death  seconds from the line to the hero's next death (the shared death, fragment ep_death; its `t` is the last living moment), else NULL
--   lost5     HP percent lost by t + 5: the line's hpp less the lowest ev=snap hp in (t, t + 5]; the whole hpp when the hero died within 5 s;
--             NULL with no snapshot in the window and no death
--   retreat5  1 when the hero's mode changed to retreat in (t, t + 5]
--   tp5       1 when the hero started a teleport in (t, t + 5]: an ev=cast of item_tpscroll, or an ev=tp that began there (its t less dur)
-- Params: like (a LIKE pattern on the file or run label, `\` escapes; danger_grade.js passes a bare label as an exact match; default every game with bots), pid.
-- ensure: ev_danger(pid, hpp, cls, mg, otw, vis)
-- ensure: ev_snap(pid, hp)
-- ensure: ev_mode(pid, to)
-- ensure: ev_cast(pid, ab)
-- ensure: ev_tp(pid, dur)
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, game FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '%') ESCAPE '\' OR label LIKE coalesce(:like, '%') ESCAPE '\')),
-- include: ep_death
dr AS (
    SELECT gm.game_id, gm.file, gm.game, d.pid, d.t, d.hpp, d.cls, d.mg, d.otw, d.vis,
        (SELECT min(e.t) - d.t FROM ep_death e WHERE e.game_id = d.game_id AND e.pid = d.pid AND e.t >= d.t) AS to_death
    FROM gm JOIN ev_danger d ON d.game_id = gm.game_id
    WHERE :pid IS NULL OR d.pid = :pid
)
SELECT r.game_id, r.file, r.game, r.pid, r.t, r.hpp, r.cls, r.mg, r.otw, r.vis, r.to_death,
    CASE WHEN r.to_death <= 5 THEN r.hpp
         ELSE (SELECT r.hpp - min(s.hp) FROM ev_snap s WHERE s.game_id = r.game_id AND s.pid = r.pid AND s.t > r.t AND s.t <= r.t + 5) END AS lost5,
    EXISTS (SELECT 1 FROM ev_mode m WHERE m.game_id = r.game_id AND m.pid = r.pid AND m."to" = 'retreat' AND m.t > r.t AND m.t <= r.t + 5) AS retreat5,
    EXISTS (SELECT 1 FROM ev_cast c WHERE c.game_id = r.game_id AND c.pid = r.pid AND c.ab = 'item_tpscroll' AND c.t > r.t AND c.t <= r.t + 5)
        OR EXISTS (SELECT 1 FROM ev_tp p WHERE p.game_id = r.game_id AND p.pid = r.pid AND p.t - coalesce(p.dur, 0) > r.t AND p.t - coalesce(p.dur, 0) <= r.t + 5) AS tp5
FROM dr r
ORDER BY r.file, r.game, r.pid, r.t
