-- Fragment (`-- include: stand_cells`, after a CTE `qv(arm, grp, d1, d2, cell, k, v)` of the including query, one row per measured value, k the hero-game (game_id * 16 + pid)): the cell table of the stand reads, as the final SELECT's source `cs`.
-- Columns: arm, grp, d1, d2, cell, n (values), hg (hero-games with one), thin (1 when hg is under 30), mean (the share for a 0/1 value), q1, median, q3 (nearest rank over the values), hg_sd (the standard deviation of the per-hero-game means;
-- NULL for one hero-game). Consecutive seconds or neighbouring creeps of one hero are not independent: n counts values, hg is the count that carries the weight. Ends with a comma.
qr AS MATERIALIZED (
    SELECT arm, grp, d1, d2, cell, k, v, row_number() OVER (PARTITION BY arm, grp, d1, d2, cell ORDER BY v) AS rn, count(*) OVER (PARTITION BY arm, grp, d1, d2, cell) AS n FROM qv WHERE v IS NOT NULL
),
qp AS MATERIALIZED (
    SELECT arm, grp, d1, d2, cell, k, avg(v) AS m FROM qr GROUP BY arm, grp, d1, d2, cell, k
),
qh AS MATERIALIZED (
    SELECT arm, grp, d1, d2, cell, count(*) AS hg, CASE WHEN count(*) > 1 THEN sqrt(max(0.0, avg(m * m) - avg(m) * avg(m)) * count(*) / (count(*) - 1)) END AS hg_sd FROM qp GROUP BY arm, grp, d1, d2, cell
),
cs AS (
    SELECT r.arm, r.grp, r.d1, r.d2, r.cell, r.n, h.hg, h.hg < 30 AS thin, avg(r.v) AS mean,
        min(CASE WHEN r.rn = CAST(r.n * 0.25 + 0.999999 AS INT) THEN r.v END) AS q1, min(CASE WHEN r.rn = CAST(r.n * 0.5 + 0.999999 AS INT) THEN r.v END) AS median,
        min(CASE WHEN r.rn = CAST(r.n * 0.75 + 0.999999 AS INT) THEN r.v END) AS q3, h.hg_sd
    FROM qr r JOIN qh h ON h.arm = r.arm AND h.grp = r.grp AND h.d1 = r.d1 AND h.d2 = r.d2 AND h.cell = r.cell
    GROUP BY r.arm, r.grp, r.d1, r.d2, r.cell
)
