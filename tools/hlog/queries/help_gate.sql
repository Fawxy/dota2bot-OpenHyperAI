-- The help gate (bot humaniser/help_gate.ts, Ours.HelpGate): team roam's two help bids by arm, branch, source mode and
-- whether the danger read was lethal, from `ev=choice kind=help_gate` (one line when a run of one branch's bids opens or its
-- answer changes) in games whose file matches :like. `src` own (switch on) or shadow; `want` 1 at lethal; `go` 1 when the bid
-- stood down; `why` the class when not wanted, `off` on a wanted shadow line; `held` the wanted lines whose read at the bid
-- was not lethal (a lethal read within the last second held the bid down). `lines` runs, `heroes` distinct (game, pid),
-- `hpp` mean HP share, `bid` mean desire bid, `ttk` mean seconds to kill.
-- Params: like (a path fragment or one log), required.
-- ensure: ev_choice(kind, pid, src, want, go, why, slot, lane, mode, hpp, hbr, dcls, hbid, htgt, dtot, dttk)
SELECT c.src, c.hbr AS branch, c.mode, c.want, c.go, c.why, count(*) AS lines, sum(c.want = 1 AND c.dcls <> 'lethal') AS held,
    count(DISTINCT c.game_id || ':' || c.pid) AS heroes, round(avg(c.hpp), 2) AS hpp, round(avg(c.hbid), 2) AS bid,
    round(avg(c.dttk), 1) AS ttk
FROM ev_choice c
JOIN games g ON g.game_id = c.game_id
WHERE c.kind = 'help_gate' AND g.file LIKE '%' || :like || '%'
GROUP BY c.src, c.hbr, c.mode, c.want, c.go, c.why
ORDER BY c.src, c.want DESC, lines DESC;
