# BookMyShow - Database Design Case Study

Problem-solving case for a movie ticketing platform. For a given theatre the UI
shows the next 7 dates; selecting a date lists all shows running in that theatre
with their show timings.

### Mapping the UI screenshot to the schema

The reference screen (theatre "PVR: Nexus", with a strip of the next 7 dates)
lists per movie. (The screenshot shows dates like `TUE 25 APR`; the sample data in
`schema.sql` uses `2026-09-01` as the chosen date. The specific calendar values are
illustrative - what matters is the structure: a date strip driven by distinct
`show.show_date` values.)

| UI element | Example in screenshot | Stored as |
|------------|-----------------------|-----------|
| Theatre name (header) | `PVR: Nexus` | `theatre.name` |
| Date strip (next 7 dates) | `TUE 25 APR`, `WED 26` ... | distinct `show.show_date` |
| Movie title + certification | `Dasara(UA)` | `movie.title`, `movie.certification` |
| Language + format | `Telugu,2D`, `English,3D` | `movie.language`, `show.format` |
| Show timing | `12:15 PM`, `04:10 PM` | `show.start_time` |
| Experience / audio tag | `4K Dolby 7.1`, `4K ATMOS`, `Playhouse 4K` | `show.experience` |
| Subtitle indicator | `[ENG]` | `show.subtitle_lang` |

`format`, `experience` and `subtitle_lang` live on **show** (not movie) because the
same movie runs with different formats/experiences across time slots - e.g. in the
screenshot "Kisi Ka Bhai Kisi Ki Jaan" has both `4K ATMOS` and `4K Dolby 7.1`
timings.

- **P1** - Entities, attributes, table structures (1NF - BCNF) + CREATE + sample data
- **P2** - Query to list all shows on a given date at a given theatre with timings

Files:
- [`schema.sql`](./schema.sql) - all `CREATE TABLE` statements + sample rows (P1)
- [`queries.sql`](./queries.sql) - the P2 query (and helpers)

Target database: **MySQL 8.0+**. Run `schema.sql` first, then `queries.sql`.

---

## P1 - Entities and Attributes

| Entity | Purpose | Key Attributes |
|--------|---------|----------------|
| **city** | City where theatres operate | city_id (PK), name, state |
| **theatre** | A physical multiplex in a city | theatre_id (PK), name, address, city_id (FK) |
| **screen** | An auditorium inside a theatre | screen_id (PK), theatre_id (FK), screen_name, total_capacity |
| **movie** | A film that can be scheduled | movie_id (PK), title, language, duration_minutes, certification, release_date |
| **show** | A screening of a movie in a screen at a date + time | show_id (PK), screen_id (FK), movie_id (FK), show_date, start_time, end_time, format, experience, subtitle_lang, base_price |
| **seat** | A physical seat in a screen | seat_id (PK), screen_id (FK), seat_row, seat_number, seat_type |
| **customer** | A user who books tickets | customer_id (PK), name, email, phone |
| **booking** | A booking transaction for a show | booking_id (PK), customer_id (FK), show_id (FK), booking_time, total_amount, status |
| **booking_seat** | Seats reserved in a booking (junction) | (show_id, seat_id) PK, booking_id (FK), price |

### Relationships

```
city 1 ────< theatre 1 ────< screen 1 ────< show >──── 1 movie
                              screen 1 ────< seat
customer 1 ────< booking 1 ────< booking_seat >──── 1 seat
                     booking >──── 1 show
```

- A **city** has many **theatres**.
- A **theatre** has many **screens**.
- A **screen** hosts many **shows** and contains many **seats**.
- A **movie** can be scheduled in many **shows**.
- A **customer** makes many **bookings**; each **booking** is for one **show** and covers one or more **seats** via **booking_seat**.

---

## Entity-Relationship (text ERD)

```
+---------+       +----------+       +----------+       +---------+
|  city   |1     *| theatre  |1     *|  screen  |1     *|  show   |
+---------+-------+----------+-------+----------+-------+---------+
| city_id |       |theatre_id|       |screen_id |       | show_id |
| name    |       | name     |       |theatre_id|       |screen_id|
| state   |       | address  |       |screen_nm |       |movie_id |
+---------+       | city_id  |       |capacity  |       |show_date|
                  +----------+       +----------+       |start_tm |
                                          |1            |end_tm   |
                                          |             |price    |
                                          |*            +----+----+
                                     +----------+             |1
                                     |   seat   |             |
                                     +----------+             |*
                                     | seat_id  |        +---------+
                                     |screen_id |        | booking |
                                     |seat_row  |        +---------+
                                     |seat_num  |        |booking_id|
                                     |seat_type |        |cust_id   |
                                     +----------+        |show_id   |
                                          |1             |book_time |
                                          |              |amount    |
                                          |*             |status    |
                                     +--------------+    +----+-----+
                                     | booking_seat |         |1
                                     +--------------+         |
                                     | show_id (PK) |         |*
                                     | seat_id (PK) |<--------+
                                     | booking_id   |
                                     | price        |
                                     +--------------+

+-----------+
| customer  |1 ----------------------------------------* booking
+-----------+
|customer_id|
| name      |
| email     |
| phone     |
+-----------+
```

---

## Normalization Justification

### 1NF - First Normal Form
- Every column is **atomic**. Show timings are individual `TIME`/`DATE` columns on
  `show`, never a comma-separated list. If a theatre runs five shows, that is five
  rows in `show`, not one row with five timings.
- Every table has a **primary key**.
- No repeating groups (e.g. no `seat1, seat2, seat3` columns - seats live in
  `booking_seat` as separate rows).

### 2NF - Second Normal Form
- Already in 1NF, and **no partial dependency** on a composite key.
- The only composite-key table is `booking_seat` with PK `(show_id, seat_id)`.
  Its non-key column `price` depends on the **whole** key (the price of a specific
  seat for a specific show), not on `show_id` or `seat_id` alone.

### 3NF - Third Normal Form
- No **transitive dependency**. A non-key attribute never depends on another
  non-key attribute.
- Example: we do **not** store `city_name` on `theatre`. The theatre only holds
  `city_id`; the city's own attributes (`name`, `state`) live in `city`. This
  removes the transitive dependency `theatre_id -> city_id -> city_name`.
- Similarly, `theatre_name` is not duplicated on `screen` or `show`; those tables
  reach it through foreign keys.
- **Deliberate exception:** `screen.total_capacity` is a cached/advertised figure,
  not `COUNT(seat)` for that screen. It is intentionally denormalized so the
  advertised capacity is known even before the seat map is fully populated, and it
  may legitimately differ from the number of `seat` rows. This is a conscious
  performance/UX tradeoff, not an oversight.

### Referential actions (ON DELETE)

FK delete behavior is set explicitly rather than left implicit:

| Foreign key | ON DELETE | Rationale |
|-------------|-----------|-----------|
| theatre -> city | RESTRICT | Don't orphan theatres |
| screen -> theatre | CASCADE | Removing a theatre removes its screens |
| seat -> screen | CASCADE | Removing a screen removes its seat map |
| show -> screen / movie | RESTRICT | Can't delete a screen/movie with scheduled shows |
| booking -> customer / show | RESTRICT | Preserve booking history |
| booking_seat -> booking | CASCADE | Deleting a booking releases its seats |
| booking_seat -> seat | RESTRICT | A reserved seat can't be deleted |

Closed-value columns use `ENUM` and monetary/duration columns carry
`CHECK (... >= 0)` guards to reject bad data at the database layer:

| Column | Allowed values |
|--------|----------------|
| `movie.certification` | `U`, `UA`, `A`, `S` (CBFC ratings) |
| `seat.seat_type` | `REGULAR`, `PREMIUM`, `RECLINER` |
| `booking.status` | `CONFIRMED`, `CANCELLED` |

`CHECK` guards: `duration_minutes > 0` (a 0-minute movie is impossible) and
`base_price / total_amount / price >= 0` (a free show may legitimately cost 0).

### BCNF - Boyce-Codd Normal Form
- For every non-trivial functional dependency `X -> Y`, **X is a candidate key**.
- `show`: the business rule "one screen cannot run two shows starting at the same
  date and time" gives the determinant `(screen_id, show_date, start_time)`. It is
  declared **UNIQUE**, so it is a candidate key. All other columns depend on the
  show identity. The surrogate `show_id` is just a convenient stand-in key.
- `seat`: `(screen_id, seat_row, seat_number)` is UNIQUE (a candidate key); it
  determines `seat_type`.
- `booking_seat`: PK `(show_id, seat_id)` enforces "a seat is sold at most once
  per show" and is a candidate key.
- `city`: `(name, state)` is UNIQUE; `customer`: `email` is UNIQUE.
- Every other base table (`city`, `theatre`, `screen`, `movie`, `seat`, `customer`,
  `booking`) has all its determinants as candidate keys, so those tables are in BCNF.

#### Honest tradeoff in `booking_seat`

`booking_seat` stores `show_id` even though a booking already knows its show
(`booking.booking_id -> booking.show_id`). Within `booking_seat` this creates the
dependency `booking_id -> show_id` where `booking_id` alone is **not** a candidate
key of that table - a strict BCNF wrinkle.

This is a **deliberate, controlled denormalization**, made for two concrete reasons:

1. It lets the "one seat sold once per show" rule be enforced by a single
   `PRIMARY KEY (show_id, seat_id)` - the cleanest possible integrity guarantee.
2. The redundant `show_id` is not left free to drift: `booking_seat` references
   `booking` through the **composite** foreign key `(booking_id, show_id)`
   (backed by `UNIQUE (booking_id, show_id)` on `booking`). So the duplicated
   `show_id` is forced to equal the parent booking's `show_id` - the anomaly BCNF
   normally protects against (inconsistent duplicate values) cannot occur.

In short: all tables are in BCNF except `booking_seat`, which is intentionally
kept at a controlled 2NF/3NF-with-enforced-redundancy design because the integrity
and simplicity benefits outweigh removing a duplicate column that the database
already keeps consistent.

---

## Sample Rows (excerpt)

**city**

| city_id | name | state |
|---|---|---|
| 1 | Hyderabad | Telangana |
| 2 | Bengaluru | Karnataka |

**theatre**

| theatre_id | name | address | city_id |
|---|---|---|---|
| 1 | PVR: Nexus Mall | Kukatpally, Hyderabad | 1 |
| 2 | INOX: GVK One | Banjara Hills, Hyderabad | 1 |
| 3 | PVR: Forum Mall | Koramangala, Bengaluru | 2 |

**screen**

| screen_id | theatre_id | screen_name | total_capacity |
|---|---|---|---|
| 1 | 1 | Screen 1 | 150 |
| 2 | 1 | Screen 2 | 120 |
| 3 | 1 | IMAX | 200 |
| 4 | 2 | Screen 1 | 180 |

**movie**

| movie_id | title | language | duration_minutes | certification | release_date |
|---|---|---|---|---|---|
| 1 | Dasara | Telugu | 156 | UA | 2023-03-30 |
| 2 | Kisi Ka Bhai Kisi Ki Jaan | Hindi | 145 | UA | 2023-04-21 |
| 3 | Tu Jhoothi Main Makkaar | Hindi | 152 | UA | 2023-03-08 |
| 4 | Avatar: The Way of Water | English | 192 | UA | 2022-12-16 |

**show** (all at theatre 1 / PVR: Nexus unless noted)

| show_id | screen_id | movie_id | show_date | start_time | end_time | format | experience | subtitle_lang | base_price |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 1 | 1 | 2026-09-01 | 12:15 | 14:51 | 2D | 4K Dolby 7.1 | NULL | 200.00 |
| 2 | 2 | 2 | 2026-09-01 | 13:00 | 15:25 | 2D | 4K ATMOS | NULL | 220.00 |
| 3 | 2 | 2 | 2026-09-01 | 16:10 | 18:35 | 2D | 4K ATMOS | NULL | 240.00 |
| 4 | 2 | 2 | 2026-09-01 | 18:20 | 20:45 | 2D | 4K Dolby 7.1 | NULL | 260.00 |
| 5 | 3 | 2 | 2026-09-01 | 19:20 | 21:45 | 2D | 4K ATMOS | NULL | 260.00 |
| 6 | 3 | 2 | 2026-09-01 | 22:30 | 00:55 | 2D | 4K ATMOS | NULL | 280.00 |
| 7 | 1 | 3 | 2026-09-01 | 13:15 | 15:47 | 2D | Dolby 7.1 | NULL | 210.00 |
| 8 | 3 | 4 | 2026-09-01 | 13:20 | 16:32 | 3D | Playhouse 4K | ENG | 350.00 |
| 9 | 1 | 1 | 2026-09-02 | 20:00 | 22:36 | 2D | 4K Dolby 7.1 | NULL | 200.00 |
| 10 | 4 | 4 | 2026-09-01 | 15:00 | 18:12 | 3D | IMAX 3D | ENG | 400.00 |

Rows 1-8 are the shows that appear when you pick theatre 1 on 2026-09-01. Row 9 is
a different date and row 10 is a different theatre, included to prove the P2 filter.

---

## P2 - Shows on a given date at a given theatre

```sql
SELECT
    t.name                            AS theatre_name,
    m.title                           AS movie_title,
    m.certification                   AS certification,      -- shown as '(UA)'
    CONCAT(m.language, ',', s.format) AS language_format,    -- e.g. 'Telugu,2D'
    sc.screen_name                    AS screen,
    s.show_date                       AS show_date,
    s.start_time                      AS start_time,
    s.end_time                        AS end_time,
    s.experience                      AS experience,         -- '4K Dolby 7.1' etc.
    s.subtitle_lang                   AS subtitle,           -- 'ENG' or NULL
    s.base_price                      AS price
FROM `show` AS s
JOIN screen  AS sc ON sc.screen_id = s.screen_id
JOIN theatre AS t  ON t.theatre_id = sc.theatre_id
JOIN movie   AS m  ON m.movie_id   = s.movie_id
WHERE t.theatre_id = 1              -- given theatre
  AND s.show_date  = '2026-09-01'   -- given date
ORDER BY m.title, s.start_time;
```

**Result for theatre 1 (PVR: Nexus) on 2026-09-01** - matches the screenshot:

| movie_title (cert) | language_format | screen | start_time | end_time | experience | subtitle | price |
|---|---|---|---|---|---|---|---|
| Avatar: The Way of Water (UA) | English,3D | IMAX | 13:20:00 | 16:32:00 | Playhouse 4K | ENG | 350.00 |
| Dasara (UA) | Telugu,2D | Screen 1 | 12:15:00 | 14:51:00 | 4K Dolby 7.1 | NULL | 200.00 |
| Kisi Ka Bhai Kisi Ki Jaan (UA) | Hindi,2D | Screen 2 | 13:00:00 | 15:25:00 | 4K ATMOS | NULL | 220.00 |
| Kisi Ka Bhai Kisi Ki Jaan (UA) | Hindi,2D | Screen 2 | 16:10:00 | 18:35:00 | 4K ATMOS | NULL | 240.00 |
| Kisi Ka Bhai Kisi Ki Jaan (UA) | Hindi,2D | Screen 2 | 18:20:00 | 20:45:00 | 4K Dolby 7.1 | NULL | 260.00 |
| Kisi Ka Bhai Kisi Ki Jaan (UA) | Hindi,2D | IMAX | 19:20:00 | 21:45:00 | 4K ATMOS | NULL | 260.00 |
| Kisi Ka Bhai Kisi Ki Jaan (UA) | Hindi,2D | IMAX | 22:30:00 | 00:55:00 | 4K ATMOS | NULL | 280.00 |
| Tu Jhoothi Main Makkaar (UA) | Hindi,2D | Screen 1 | 13:15:00 | 15:47:00 | Dolby 7.1 | NULL | 210.00 |

`ORDER BY m.title, s.start_time` groups all timings of a movie together (as the UI
does). The 2026-09-02 show and the other-theatre show are correctly excluded by the
`theatre_id` + `show_date` filter.

---

## How to run

```bash
mysql -u root -p < schema.sql
mysql -u root -p < queries.sql
```

Or from the MySQL client:

```sql
SOURCE schema.sql;
SOURCE queries.sql;
```
