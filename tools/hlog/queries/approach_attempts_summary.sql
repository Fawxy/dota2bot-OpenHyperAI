-- The creep row's live approaches, summarised per arm and position (slice oha-creep-approach; the rows are @approach_attempts, columns in fragment creep_approach_rows):
-- `n` approaches, `handed` the row's go took over, the ends (`e_gone`, `e_claimed`, `e_far`, `e_refused`, `e_cut`, `e_open`), the creep's fate over all of them (`f_row`, `f_self`,
-- `f_mate`, `f_denied`, `f_nobody`) and over the handed ones (`h_row`, `h_self`, `h_mate`, `h_denied`, `h_nobody`), `aps_q1`, `aps_med`, `aps_q3` the seconds held, `hplost` the HP lost
-- over the approaches (a handed one to the attempt's end), `hurt_h`, `hurt_c` the hero's snapshots damaged in the last second by a hero or a creep, `died5` the approaches with a
-- death within 5 s of their end.
-- Params: like (LIKE pattern on games.file) or batch (the exact run name), one is required.
WITH gm AS MATERIALIZED (SELECT +game_id AS game_id, file, coalesce(run_label_part(label, 'arm'), file) AS arm FROM games
    WHERE bots > 0 AND (file LIKE coalesce(:like, '') OR run_label_part(label, 'batch') = :batch)),
-- include: creep_approach_rows
ap AS MATERIALIZED (
    SELECT gm.arm, a.* FROM creep_approach_rows a JOIN gm USING (game_id)
),
rk AS (
    SELECT arm, pos, aps, row_number() OVER (PARTITION BY arm, pos ORDER BY aps) AS r, count(*) OVER (PARTITION BY arm, pos) AS n FROM ap WHERE aps IS NOT NULL
),
qa AS (
    SELECT arm, pos, avg(CASE WHEN r = (n + 3) / 4 THEN aps END) AS q1, avg(CASE WHEN r IN ((n + 1) / 2, (n + 2) / 2) THEN aps END) AS med,
        avg(CASE WHEN r = n - (n + 3) / 4 + 1 THEN aps END) AS q3 FROM rk GROUP BY arm, pos
)
SELECT ap.arm, ap.pos, count(*) AS n, sum(handed) AS handed,
    sum(ae = 'gone') AS e_gone, sum(ae = 'claimed') AS e_claimed, sum(ae = 'far') AS e_far, sum(ae LIKE 'refused%') AS e_refused, sum(ae LIKE 'cut%') AS e_cut, sum(ae = 'open') AS e_open,
    sum(fate = 'row') AS f_row, sum(fate = 'self') AS f_self, sum(fate = 'mate') AS f_mate, sum(fate = 'denied') AS f_denied, sum(fate = 'nobody') AS f_nobody,
    sum(handed = 1 AND fate = 'row') AS h_row, sum(handed = 1 AND fate = 'self') AS h_self, sum(handed = 1 AND fate = 'mate') AS h_mate, sum(handed = 1 AND fate = 'denied') AS h_denied, sum(handed = 1 AND fate = 'nobody') AS h_nobody,
    round(max(qa.q1), 2) AS aps_q1, round(max(qa.med), 2) AS aps_med, round(max(qa.q3), 2) AS aps_q3,
    sum(hplost) AS hplost, sum(hurt_h) AS hurt_h, sum(hurt_c) AS hurt_c, sum(died5) AS died5
FROM ap LEFT JOIN qa ON qa.arm = ap.arm AND qa.pos = ap.pos
GROUP BY ap.arm, ap.pos
ORDER BY ap.arm, ap.pos
