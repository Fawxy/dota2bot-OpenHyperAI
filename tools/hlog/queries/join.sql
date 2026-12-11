-- The fight join (bot humaniser/fight_join.ts, Ours.FightJoin): one row per join window (`ev=choice kind=join`, one line when a
-- hero's slot on an enemy opens and one more if it turns to go) in games whose file matches :like, with its result (`ev=join`)
-- when it went. Window: src (own: switch on; shadow: off), want, go, why (the first failing check, or `off`), the enemy `jt`,
-- the ally `ja` and `jh` (1: a human), distance `jd`, seconds to stand in range `jar`, the exchange's span `jex`, the trade
-- signals seen `jvia` (a, e, h, p: fight_join.ts Via), and the joiner's HP share `hpp`. Result: `secs` held, `hit` (an attack fired
-- at the enemy), `end` (gone, over, far, lost, or the check that ended it). A slot's later answers are not logged: `why` is
-- the first reason only.
-- Params: like (a path fragment or one log), required.
-- ensure: ev_choice(kind, pid, aid, src, want, go, why, slot, jt, ja, jh, jd, jar, jex, jvia, hpp, mode, png)
-- ensure: ev_join(pid, aid, tgt, secs, hit, why)
SELECT g.file, c.t, c.pid, c.src, c.want, c.go, c.why, c.slot, c.jt, c.ja, c.jh, c.jd, c.jar, c.jex, c.jvia, c.hpp, c.mode,
    c.png, j.secs, j.hit, j.why AS "end"
FROM ev_choice c
JOIN games g ON g.game_id = c.game_id
LEFT JOIN ev_join j ON j.game_id = c.game_id AND j.pid = c.pid AND j.aid = c.aid AND c.go = 1
WHERE c.kind = 'join' AND g.file LIKE '%' || :like || '%'
ORDER BY g.file, c.t, c.pid;
