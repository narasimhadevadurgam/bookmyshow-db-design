-- ============================================================
-- BookMyShow - Schema Definition (P1)
-- ============================================================
-- Target: MySQL 8.0+
-- Normalization: 1NF, 2NF, 3NF, BCNF compliant
--
-- Design notes on normalization:
--   1NF  : All columns hold atomic values, each table has a primary key,
--          no repeating groups (e.g. no comma-separated show timings).
--   2NF  : No partial dependency. The composite-key table (booking_seat) has
--          every non-key column depend on the WHOLE key.
--   3NF  : No transitive dependency. e.g. city name is not stored on theatre;
--          theatre references city_id, and city holds its own attributes.
--   BCNF : Every base table's determinants are candidate keys, so all tables
--          are in BCNF EXCEPT booking_seat, which is intentionally kept at a
--          controlled denormalization: it duplicates show_id (booking_id ->
--          show_id, where booking_id is not a candidate key of booking_seat) so
--          that PRIMARY KEY (show_id, seat_id) can enforce "one seat per show".
--          The duplicate cannot drift because booking_seat references booking via
--          the composite FK (booking_id, show_id). See DESIGN.md for the tradeoff.
-- ============================================================

DROP DATABASE IF EXISTS bookmyshow;
CREATE DATABASE bookmyshow;
USE bookmyshow;

-- ------------------------------------------------------------
-- City : a city in which theatres operate
-- ------------------------------------------------------------
CREATE TABLE city (
    city_id      INT AUTO_INCREMENT PRIMARY KEY,
    name         VARCHAR(100) NOT NULL,
    state        VARCHAR(100) NOT NULL,
    UNIQUE KEY uq_city_name_state (name, state)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Theatre : a physical multiplex located in a city
-- ------------------------------------------------------------
CREATE TABLE theatre (
    theatre_id   INT AUTO_INCREMENT PRIMARY KEY,
    name         VARCHAR(150) NOT NULL,
    address      VARCHAR(255) NOT NULL,
    city_id      INT NOT NULL,
    -- RESTRICT: a city with theatres cannot be deleted out from under them.
    CONSTRAINT fk_theatre_city
        FOREIGN KEY (city_id) REFERENCES city (city_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Screen : an auditorium inside a theatre (Screen 1, Screen 2, ...)
-- A theatre has many screens; a screen belongs to exactly one theatre.
-- ------------------------------------------------------------
CREATE TABLE screen (
    screen_id      INT AUTO_INCREMENT PRIMARY KEY,
    theatre_id     INT NOT NULL,
    screen_name    VARCHAR(50) NOT NULL,      -- e.g. 'Screen 1', 'IMAX'
    -- total_capacity is an advertised/cached figure, NOT derived from COUNT(seat).
    -- It is intentionally denormalized so the seat map can be populated lazily
    -- while the marketing capacity is still known. It may legitimately differ
    -- from the number of rows in `seat` for a screen.
    total_capacity INT NOT NULL,
    CONSTRAINT fk_screen_theatre
        FOREIGN KEY (theatre_id) REFERENCES theatre (theatre_id)
        ON DELETE CASCADE,
    UNIQUE KEY uq_screen_per_theatre (theatre_id, screen_name)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Movie : a film that can be scheduled for shows
-- ------------------------------------------------------------
CREATE TABLE movie (
    movie_id         INT AUTO_INCREMENT PRIMARY KEY,
    title            VARCHAR(200) NOT NULL,
    language         VARCHAR(50)  NOT NULL,   -- e.g. 'Telugu', 'Hindi', 'English'
    duration_minutes INT          NOT NULL,
    -- certification is a closed set -> ENUM prevents typos. Shown as '(UA)' in UI.
    -- CBFC ratings: U (universal), UA (parental guidance), A (adults only),
    -- S (restricted to a specialised audience).
    certification    ENUM('U', 'UA', 'A', 'S') NOT NULL,
    release_date     DATE         NOT NULL,
    CONSTRAINT chk_movie_duration CHECK (duration_minutes > 0)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Show : a scheduled screening of a movie in a screen at a
--        specific date and start time.
--
-- The natural business identity of a show is
--   (screen_id, show_date, start_time)
-- because a single screen cannot run two shows at the same
-- date+time. We enforce that with a UNIQUE constraint while
-- keeping a surrogate PK for easy referencing.
--
-- BCNF: determinant (screen_id, show_date, start_time) is a
-- candidate key -> enforced UNIQUE. movie_id, end_time, base_price
-- all depend on the whole show identity.
--
-- Known limitation: end_time is a bare TIME. For a show that crosses
-- midnight (e.g. 22:30 -> 00:55) end_time < start_time, so it represents
-- the next calendar day. The P2 listing query does not do end-time math,
-- but any future "is the show still running at time X" / duration logic
-- should derive end from start_time + movie.duration_minutes, or store an
-- end_datetime, rather than subtracting the two TIME values.
-- ------------------------------------------------------------
CREATE TABLE `show` (
    show_id       INT AUTO_INCREMENT PRIMARY KEY,
    screen_id     INT NOT NULL,
    movie_id      INT NOT NULL,
    show_date     DATE NOT NULL,
    start_time    TIME NOT NULL,
    end_time      TIME NOT NULL,           -- next-day if < start_time (see note above)
    -- format     = the projection dimension shown next to the language,
    --              e.g. '2D', '3D', 'IMAX 3D'  (UI renders 'Telugu,2D').
    -- experience = the audio/hall experience tag under each timing,
    --              e.g. '4K Dolby 7.1', '4K ATMOS', 'Playhouse 4K'.
    -- These are separate axes: a '3D' format can pair with any experience.
    format        VARCHAR(10)  NOT NULL,
    experience    VARCHAR(50)  NOT NULL,
    subtitle_lang VARCHAR(30)  NULL,       -- subtitle language (UI tag '[ENG]'); NULL if none
    base_price    DECIMAL(8,2) NOT NULL,
    -- RESTRICT: cannot drop a screen/movie that still has scheduled shows.
    CONSTRAINT fk_show_screen
        FOREIGN KEY (screen_id) REFERENCES screen (screen_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_show_movie
        FOREIGN KEY (movie_id)  REFERENCES movie (movie_id)
        ON DELETE RESTRICT,
    UNIQUE KEY uq_show_slot (screen_id, show_date, start_time),
    CONSTRAINT chk_show_price CHECK (base_price >= 0)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Seat : a physical seat inside a screen (row + number)
-- Belongs to exactly one screen.
-- ------------------------------------------------------------
CREATE TABLE seat (
    seat_id      INT AUTO_INCREMENT PRIMARY KEY,
    screen_id    INT NOT NULL,
    seat_row     VARCHAR(5)  NOT NULL,       -- e.g. 'A', 'B'
    seat_number  INT         NOT NULL,       -- e.g. 1, 2, 3
    seat_type    ENUM('REGULAR', 'PREMIUM', 'RECLINER') NOT NULL,
    -- CASCADE: removing a screen removes its seat map.
    CONSTRAINT fk_seat_screen
        FOREIGN KEY (screen_id) REFERENCES screen (screen_id)
        ON DELETE CASCADE,
    UNIQUE KEY uq_seat_in_screen (screen_id, seat_row, seat_number)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Customer : a registered user who books tickets
-- ------------------------------------------------------------
CREATE TABLE customer (
    customer_id  INT AUTO_INCREMENT PRIMARY KEY,
    name         VARCHAR(150) NOT NULL,
    email        VARCHAR(150) NOT NULL,
    phone        VARCHAR(20)  NOT NULL,
    UNIQUE KEY uq_customer_email (email)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Booking : a booking transaction made by a customer for a show
-- ------------------------------------------------------------
CREATE TABLE booking (
    booking_id   INT AUTO_INCREMENT PRIMARY KEY,
    customer_id  INT NOT NULL,
    show_id      INT NOT NULL,
    booking_time DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    total_amount DECIMAL(10,2) NOT NULL,
    -- status is a closed set -> ENUM prevents typos like 'CONFIREMD'.
    status       ENUM('CONFIRMED', 'CANCELLED') NOT NULL DEFAULT 'CONFIRMED',
    -- RESTRICT: keep booking history even if a customer/show is targeted for delete.
    CONSTRAINT fk_booking_customer
        FOREIGN KEY (customer_id) REFERENCES customer (customer_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_booking_show
        FOREIGN KEY (show_id) REFERENCES `show` (show_id)
        ON DELETE RESTRICT,
    -- Candidate key referenced by booking_seat so a seat row's show is
    -- guaranteed to match the booking's show (see booking_seat below).
    UNIQUE KEY uq_booking_id_show (booking_id, show_id),
    CONSTRAINT chk_booking_amount CHECK (total_amount >= 0)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- Booking_Seat : which seats were reserved in a booking.
-- Junction table between booking and seat, scoped to a show.
--
-- A given seat can be sold only once per show. The natural key
-- (show_id, seat_id) enforces that.
--
-- Integrity: booking_id references booking via the COMPOSITE key
-- (booking_id, show_id). This guarantees that a booking_seat row's
-- show_id equals the parent booking's show_id - you cannot attach a
-- seat from show X to a booking that was made for show Y.
--
-- Normalization note: show_id here is intentionally duplicated from
-- booking (booking_id -> show_id). That is a deliberate, controlled
-- denormalization so the "one seat per show" rule can be enforced by a
-- single-table PRIMARY KEY. See DESIGN.md (BCNF section) for the tradeoff.
--
-- Known limitation: this schema does not declaratively enforce that the
-- booked seat belongs to the show's screen (seat.screen_id = show.screen_id).
-- MySQL cannot express that cross-table CHECK without a trigger. Application
-- logic (or a BEFORE INSERT trigger) must guarantee it; the sample data is
-- kept consistent by hand.
-- ------------------------------------------------------------
CREATE TABLE booking_seat (
    booking_id   INT NOT NULL,
    show_id      INT NOT NULL,
    seat_id      INT NOT NULL,
    price        DECIMAL(8,2) NOT NULL,
    PRIMARY KEY (show_id, seat_id),          -- one seat sold once per show
    -- CASCADE: deleting a booking releases (deletes) its seat reservations.
    CONSTRAINT fk_bseat_booking
        FOREIGN KEY (booking_id, show_id) REFERENCES booking (booking_id, show_id)
        ON DELETE CASCADE,
    -- RESTRICT: a seat that is part of a reservation cannot be deleted.
    CONSTRAINT fk_bseat_seat
        FOREIGN KEY (seat_id) REFERENCES seat (seat_id)
        ON DELETE RESTRICT,
    CONSTRAINT chk_bseat_price CHECK (price >= 0)
) ENGINE=InnoDB;

-- ============================================================
-- Sample Data
-- ============================================================

-- Cities
INSERT INTO city (name, state) VALUES
    ('Hyderabad', 'Telangana'),      -- city_id = 1
    ('Bengaluru', 'Karnataka');      -- city_id = 2

-- Theatres
INSERT INTO theatre (name, address, city_id) VALUES
    ('PVR: Nexus Mall',   'Kukatpally, Hyderabad',     1),  -- theatre_id = 1
    ('INOX: GVK One',     'Banjara Hills, Hyderabad',  1),  -- theatre_id = 2
    ('PVR: Forum Mall',   'Koramangala, Bengaluru',    2);  -- theatre_id = 3

-- Screens
INSERT INTO screen (theatre_id, screen_name, total_capacity) VALUES
    (1, 'Screen 1', 150),   -- screen_id = 1  (PVR Nexus)
    (1, 'Screen 2', 120),   -- screen_id = 2  (PVR Nexus)
    (1, 'IMAX',     200),   -- screen_id = 3  (PVR Nexus)
    (2, 'Screen 1', 180),   -- screen_id = 4  (INOX GVK)
    (3, 'Screen 1', 160);   -- screen_id = 5  (PVR Forum)

-- Movies (titles/languages mirror the BookMyShow reference screenshot)
INSERT INTO movie (title, language, duration_minutes, certification, release_date) VALUES
    ('Dasara',                        'Telugu',  156, 'UA', '2023-03-30'),  -- movie_id = 1
    ('Kisi Ka Bhai Kisi Ki Jaan',     'Hindi',   145, 'UA', '2023-04-21'),  -- movie_id = 2
    ('Tu Jhoothi Main Makkaar',       'Hindi',   152, 'UA', '2023-03-08'),  -- movie_id = 3
    ('Avatar: The Way of Water',      'English', 192, 'UA', '2022-12-16');  -- movie_id = 4

-- Shows
-- Multiple shows on 2026-09-01 at PVR: Nexus Mall (theatre_id = 1)
INSERT INTO `show`
    (screen_id, movie_id, show_date, start_time, end_time, format, experience, subtitle_lang, base_price) VALUES
    -- Dasara (Telugu, 2D) -> single show
    (1, 1, '2026-09-01', '12:15:00', '14:51:00', '2D', '4K Dolby 7.1',  NULL,  200.00),  -- show_id = 1
    -- Kisi Ka Bhai Kisi Ki Jaan (Hindi, 2D) -> five shows across screens
    (2, 2, '2026-09-01', '13:00:00', '15:25:00', '2D', '4K ATMOS',      NULL,  220.00),  -- show_id = 2  01:00 PM
    (2, 2, '2026-09-01', '16:10:00', '18:35:00', '2D', '4K ATMOS',      NULL,  240.00),  -- show_id = 3  04:10 PM
    (2, 2, '2026-09-01', '18:20:00', '20:45:00', '2D', '4K Dolby 7.1',  NULL,  260.00),  -- show_id = 4  06:20 PM
    (3, 2, '2026-09-01', '19:20:00', '21:45:00', '2D', '4K ATMOS',      NULL,  260.00),  -- show_id = 5  07:20 PM
    (3, 2, '2026-09-01', '22:30:00', '00:55:00', '2D', '4K ATMOS',      NULL,  280.00),  -- show_id = 6  10:30 PM
    -- Tu Jhoothi Main Makkaar (Hindi, 2D) -> single show
    (1, 3, '2026-09-01', '13:15:00', '15:47:00', '2D', 'Dolby 7.1',     NULL,  210.00),  -- show_id = 7  01:15 PM
    -- Avatar: The Way of Water (English, 3D) -> single show with ENG subtitles
    (3, 4, '2026-09-01', '13:20:00', '16:32:00', '3D', 'Playhouse 4K',  'ENG', 350.00),  -- show_id = 8  01:20 PM
    -- A show on a DIFFERENT date (excluded by date filter in P2)
    (1, 1, '2026-09-02', '20:00:00', '22:36:00', '2D', '4K Dolby 7.1',  NULL,  200.00),  -- show_id = 9
    -- A show at a DIFFERENT theatre, same date (excluded by theatre filter in P2)
    (4, 4, '2026-09-01', '15:00:00', '18:12:00', '3D', 'IMAX 3D',       'ENG', 400.00);  -- show_id = 10

-- Seats (a small sample for screen_id = 1)
INSERT INTO seat (screen_id, seat_row, seat_number, seat_type) VALUES
    (1, 'A', 1, 'REGULAR'),   -- seat_id = 1
    (1, 'A', 2, 'REGULAR'),   -- seat_id = 2
    (1, 'A', 3, 'PREMIUM'),   -- seat_id = 3
    (1, 'B', 1, 'PREMIUM');   -- seat_id = 4

-- Customers
INSERT INTO customer (name, email, phone) VALUES
    ('Ravi Kumar',  'ravi@example.com',  '9000000001'),  -- customer_id = 1
    ('Priya Nair',  'priya@example.com', '9000000002');  -- customer_id = 2

-- Bookings (both for shows on screen_id = 1, so the seats below belong to that screen)
INSERT INTO booking (customer_id, show_id, booking_time, total_amount, status) VALUES
    (1, 1, '2026-08-30 09:15:00', 400.00, 'CONFIRMED'),  -- booking_id = 1  (Dasara 12:15 PM)
    (2, 7, '2026-08-30 10:05:00', 210.00, 'CONFIRMED');  -- booking_id = 2  (Tu Jhoothi 01:15 PM)

-- Booking seats (seat_id 1-4 all belong to screen_id = 1)
INSERT INTO booking_seat (booking_id, show_id, seat_id, price) VALUES
    (1, 1, 1, 200.00),   -- Ravi  -> Dasara 12:15   -> seat A1
    (1, 1, 2, 200.00),   -- Ravi  -> Dasara 12:15   -> seat A2
    (2, 7, 1, 210.00);   -- Priya -> Tu Jhoothi 1:15 -> seat A1 (same seat, different show: allowed)
