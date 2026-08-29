-- ============================================================
-- BookMyShow - Query Solutions (P2)
-- ============================================================
-- Target: MySQL 8.0+
-- Run schema.sql first to create the `bookmyshow` database and data.
-- ============================================================

USE bookmyshow;

-- ------------------------------------------------------------
-- P2: List all shows on a GIVEN DATE at a GIVEN THEATRE
--     along with their respective show timings.
--
-- Parameters (edit the two values below to test):
--     :in_theatre_id -> the theatre to look at
--     :in_show_date  -> the chosen date (one of the next 7 dates)
-- ------------------------------------------------------------

SELECT
    t.name                         AS theatre_name,
    m.title                        AS movie_title,
    m.certification                AS certification,   -- shown as '(UA)' in the UI
    CONCAT(m.language, ',', s.format) AS language_format, -- e.g. 'Telugu,2D'
    sc.screen_name                 AS screen,
    s.show_date                    AS show_date,
    s.start_time                   AS start_time,
    s.end_time                     AS end_time,
    s.experience                   AS experience,      -- e.g. '4K Dolby 7.1', '4K ATMOS'
    s.subtitle_lang                AS subtitle,         -- e.g. 'ENG' or NULL
    s.base_price                   AS price
FROM `show` AS s
JOIN screen  AS sc ON sc.screen_id  = s.screen_id
JOIN theatre AS t  ON t.theatre_id  = sc.theatre_id
JOIN movie   AS m  ON m.movie_id    = s.movie_id
WHERE t.theatre_id = 1              -- :in_theatre_id  (PVR: Nexus Mall)
  AND s.show_date  = '2026-09-01'   -- :in_show_date
ORDER BY m.title, s.start_time;

-- Expected result for theatre_id = 1 on 2026-09-01 (mirrors the screenshot):
--   Avatar: The Way of Water (UA)  English,3D  13:20  Playhouse 4K  [ENG]
--   Dasara (UA)                    Telugu,2D   12:15  4K Dolby 7.1
--   Kisi Ka Bhai Kisi Ki Jaan (UA) Hindi,2D    13:00  4K ATMOS
--   Kisi Ka Bhai Kisi Ki Jaan (UA) Hindi,2D    16:10  4K ATMOS
--   Kisi Ka Bhai Kisi Ki Jaan (UA) Hindi,2D    18:20  4K Dolby 7.1
--   Kisi Ka Bhai Kisi Ki Jaan (UA) Hindi,2D    19:20  4K ATMOS
--   Kisi Ka Bhai Kisi Ki Jaan (UA) Hindi,2D    22:30  4K ATMOS
--   Tu Jhoothi Main Makkaar (UA)   Hindi,2D    13:15  Dolby 7.1
-- (show_id 9 on 2026-09-02 and show_id 10 at the other theatre are excluded.)


-- ------------------------------------------------------------
-- P2 (parameterised version using a prepared statement)
-- Handy when calling from application code / testing in MySQL CLI.
-- ------------------------------------------------------------
SET @in_theatre_id = 1;
SET @in_show_date  = '2026-09-01';

-- Note on quoting below: the whole statement is a single-quoted string, so an
-- embedded single quote is written as two single quotes (''). Therefore the
-- literal comma passed to CONCAT appears as '','' -> which is the escaped
-- form of ','  (open-quote, comma, close-quote).
PREPARE shows_stmt FROM '
    SELECT
        t.name                            AS theatre_name,
        m.title                           AS movie_title,
        m.certification                   AS certification,
        CONCAT(m.language, '','', s.format) AS language_format,
        sc.screen_name                    AS screen,
        s.show_date                       AS show_date,
        s.start_time                      AS start_time,
        s.end_time                        AS end_time,
        s.experience                      AS experience,
        s.subtitle_lang                   AS subtitle,
        s.base_price                      AS price
    FROM `show` AS s
    JOIN screen  AS sc ON sc.screen_id = s.screen_id
    JOIN theatre AS t  ON t.theatre_id = sc.theatre_id
    JOIN movie   AS m  ON m.movie_id   = s.movie_id
    WHERE t.theatre_id = ?
      AND s.show_date  = ?
    ORDER BY m.title, s.start_time';

EXECUTE shows_stmt USING @in_theatre_id, @in_show_date;
DEALLOCATE PREPARE shows_stmt;


-- ------------------------------------------------------------
-- Supporting query: the "next 7 dates" a theatre has shows
-- (this backs the date strip shown in the UI screenshot).
-- ------------------------------------------------------------
SELECT DISTINCT s.show_date
FROM `show` AS s
JOIN screen AS sc ON sc.screen_id = s.screen_id
WHERE sc.theatre_id = 1
  AND s.show_date BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 6 DAY)
ORDER BY s.show_date;
