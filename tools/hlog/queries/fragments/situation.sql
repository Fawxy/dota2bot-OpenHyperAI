-- Fragment (`-- include: situation`): the one definition of a hero's situation at a moment (master
-- docs/proposals/2026-12-02-what-a-row-takes.md s4 item 2, offline). The including query defines `gm(game_id, ...)` and
-- `sit_at(game_id, pid, t)` (the moments: a row's start, a shadow's would-be start), fills hero_sec for gm's games, and names
-- hero_base somewhere in its SQL (store.query then makes that temp table). Read at the hero-second round(t): each hero's
-- last snapshot in [round(t) - 0.5, round(t) + 0.5), so within about 0.5 s of t either side. Heroes snapshot about once a
-- second at offsets of their own, so two heroes' positions can be up to a second apart: a distance is good to about a
-- second's walk (300 units at 300 speed), which is the resolution of e_reach, e_d and p_d. True positions of every hero,
-- visible or not (the bot's own read sees only what its team sees: a gate's inputs are logged on its line and checked
-- against this, the proposal s4 item 2).
-- CTE `situation(game_id, pid, t, sec, team, hero, hp, live, lane, home, rg, e_reach, e_d, e_near, a_near, front_d, e_front,
-- a_front, p_n, p_live, p_d)`, one row per distinct sit_at row whose hero has a hero-second there:
--   hp, live, lane  the hero's HP %, alive and playing, and where it stands (hero_sec: top, mid, bot, base, other)
--   home            its lane over 1:00-5:00 (the lane of most of its live lane seconds there), as side_window and gain_ledger
--   rg              its base attack range (hero_base, from hero_data.json); NULL for a hero the data lacks
--   e_reach         live enemy heroes in attack reach. :reach_by `own` (default): within our hero's rg + :reach_buf of it, so it
--                   could hit them where it stands; `their`: within each enemy's own rg + :reach_buf, so they could hit it;
--                   `either`. :reach_buf (default 98) is the buffer @mid_missed, @side_missed and dc_rows put on base range.
--                   The default asks the support gate's question (s5 item 1: a creep, or the hit on a hero in reach)
--   e_d             distance to the nearest live enemy hero (hero_sec near); e_near, a_near: live enemy heroes, and allies
--                   other than itself, within 900 of it (hero_sec en900, al900)
--   front_d         distance to its own team's creep front on its home lane (ev_front, the last line in the second, else the
--                   second before); e_front, a_front: live enemy heroes, and allied heroes with itself, within :front_r
--                   (default 900, the radius of e_near) of that front. NULL with no home or no front line
--   p_n, p_live     teammates sharing its home lane (its lane partners: none for a lone mid), and how many are alive and playing
--   p_d             distance to the nearest live partner
-- Ends with a comma.
-- ensure: ev_front(team, topx, topy, midx, midy, botx, boty)
sit_par AS (SELECT coalesce(:reach_by, 'own') AS reach_by, coalesce(:reach_buf, 98) AS buf, coalesce(:front_r, 900) AS front_r),
sit_home AS MATERIALIZED (
    SELECT game_id, pid, lane AS home FROM (
        SELECT h.game_id, h.pid, h.lane, row_number() OVER (PARTITION BY h.game_id, h.pid ORDER BY count(*) DESC, h.lane) AS rn
        FROM gm CROSS JOIN hero_sec h ON h.game_id = gm.game_id
        WHERE h.sec >= 60 AND h.sec < 300 AND h.live AND h.lane IN ('top', 'mid', 'bot')
        GROUP BY h.game_id, h.pid, h.lane
    ) WHERE rn = 1
),
sit_me AS MATERIALIZED (
    SELECT a.game_id, a.pid, a.t, h.sec, h.team, h.hero, h.x, h.y, h.hp, h.live, h.lane, h.near, h.en900, h.al900, hm.home, hb.range AS rg
    FROM (SELECT DISTINCT game_id, pid, t FROM sit_at) a
    JOIN hero_sec h ON h.game_id = a.game_id AND h.pid = a.pid
        AND h.sec = CAST(round(a.t) AS INTEGER)
    LEFT JOIN sit_home hm ON hm.game_id = a.game_id AND hm.pid = a.pid
    LEFT JOIN hero_base hb ON hb.hero = h.hero
),
sit_fsec AS MATERIALIZED (
    SELECT game_id, team, sec, topx, topy, midx, midy, botx, boty FROM (
        SELECT f.game_id, f.team, CAST(round(f.t) AS INTEGER) AS sec, f.topx, f.topy, f.midx, f.midy, f.botx, f.boty,
            row_number() OVER (PARTITION BY f.game_id, f.team, CAST(round(f.t) AS INTEGER) ORDER BY f.seq DESC) AS rn
        FROM gm CROSS JOIN ev_front f ON f.game_id = gm.game_id
    ) WHERE rn = 1
),
sit_front AS (
    SELECT m.game_id, m.pid, m.t,
        CASE m.home WHEN 'top' THEN coalesce(f0.topx, f1.topx) WHEN 'mid' THEN coalesce(f0.midx, f1.midx) WHEN 'bot' THEN coalesce(f0.botx, f1.botx) END AS fx,
        CASE m.home WHEN 'top' THEN coalesce(f0.topy, f1.topy) WHEN 'mid' THEN coalesce(f0.midy, f1.midy) WHEN 'bot' THEN coalesce(f0.boty, f1.boty) END AS fy
    FROM sit_me m
    LEFT JOIN sit_fsec f0 ON f0.game_id = m.game_id AND f0.team = m.team AND f0.sec = m.sec
    LEFT JOIN sit_fsec f1 ON f1.game_id = m.game_id AND f1.team = m.team AND f1.sec = m.sec - 1
),
sit_others AS (
    SELECT m.game_id, m.pid, m.t,
        sum(o.team <> m.team AND (o.x - m.x) * (o.x - m.x) + (o.y - m.y) * (o.y - m.y) <= (
            CASE p.reach_by WHEN 'their' THEN ob.range + p.buf WHEN 'either' THEN max(ob.range, m.rg) + p.buf ELSE m.rg + p.buf END) * (
            CASE p.reach_by WHEN 'their' THEN ob.range + p.buf WHEN 'either' THEN max(ob.range, m.rg) + p.buf ELSE m.rg + p.buf END)) AS e_reach,
        sum(fr.fx IS NOT NULL AND o.team <> m.team AND (o.x - fr.fx) * (o.x - fr.fx) + (o.y - fr.fy) * (o.y - fr.fy) <= p.front_r * p.front_r) AS e_front,
        sum(fr.fx IS NOT NULL AND o.team = m.team AND (o.x - fr.fx) * (o.x - fr.fx) + (o.y - fr.fy) * (o.y - fr.fy) <= p.front_r * p.front_r) AS a_front,
        sum(o.team = m.team AND oh.home IS m.home AND m.home IS NOT NULL) AS p_live,
        min(CASE WHEN o.team = m.team AND oh.home IS m.home AND m.home IS NOT NULL
            THEN CAST(sqrt((o.x - m.x) * (o.x - m.x) + (o.y - m.y) * (o.y - m.y)) AS INTEGER) END) AS p_d
    FROM sit_me m CROSS JOIN sit_par p
    JOIN sit_front fr ON fr.game_id = m.game_id AND fr.pid = m.pid AND fr.t = m.t
    JOIN hero_sec o ON o.game_id = m.game_id AND o.sec = m.sec AND o.pid <> m.pid AND o.live
    LEFT JOIN hero_base ob ON ob.hero = o.hero
    LEFT JOIN sit_home oh ON oh.game_id = o.game_id AND oh.pid = o.pid
    GROUP BY m.game_id, m.pid, m.t
),
-- Partners counted dead or alive (sit_others reads only live heroes).
sit_pn AS (
    SELECT m.game_id, m.pid, m.t, count(oh.pid) AS p_n
    FROM sit_me m LEFT JOIN sit_home oh ON oh.game_id = m.game_id AND oh.home = m.home AND oh.pid <> m.pid
        AND (oh.pid < 5) = (m.pid < 5)
    GROUP BY m.game_id, m.pid, m.t
),
situation AS MATERIALIZED (
    SELECT m.game_id, m.pid, m.t, m.sec, m.team, m.hero, m.hp, m.live, m.lane, m.home, m.rg,
        coalesce(o.e_reach, 0) AS e_reach, m.near AS e_d, m.en900 AS e_near, m.al900 AS a_near,
        CASE WHEN fr.fx IS NOT NULL THEN CAST(sqrt((fr.fx - m.x) * (fr.fx - m.x) + (fr.fy - m.y) * (fr.fy - m.y)) AS INTEGER) END AS front_d,
        CASE WHEN fr.fx IS NOT NULL THEN coalesce(o.e_front, 0) END AS e_front,
        CASE WHEN fr.fx IS NOT NULL THEN coalesce(o.a_front, 0) + (m.live AND (fr.fx - m.x) * (fr.fx - m.x) + (fr.fy - m.y) * (fr.fy - m.y) <= p.front_r * p.front_r) END AS a_front,
        pn.p_n, coalesce(o.p_live, 0) AS p_live, o.p_d
    FROM sit_me m CROSS JOIN sit_par p
    JOIN sit_front fr ON fr.game_id = m.game_id AND fr.pid = m.pid AND fr.t = m.t
    JOIN sit_pn pn ON pn.game_id = m.game_id AND pn.pid = m.pid AND pn.t = m.t
    LEFT JOIN sit_others o ON o.game_id = m.game_id AND o.pid = m.pid AND o.t = m.t
),
