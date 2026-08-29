# BookMyShow - Database Design Case Study

Solution to the BookMyShow ticketing platform problem-solving case.

For a given theatre, the app shows the next 7 dates; selecting a date lists all
shows running in that theatre along with their show timings.

## Deliverables

| File | Description |
|------|-------------|
| [`DESIGN.md`](./DESIGN.md) | Full write-up: entities, attributes, ERD, normalization (1NF-BCNF) justification, sample rows, and P1/P2 solutions |
| [`schema.sql`](./schema.sql) | **P1** - `CREATE TABLE` statements (BCNF compliant) + sample `INSERT` data |
| [`queries.sql`](./queries.sql) | **P2** - query listing all shows on a given date at a given theatre with timings |

## Problems solved

- **P1** - List all entities, their attributes and table structures. Provide the
  SQL to create the tables with sample rows, following 1NF, 2NF, 3NF and BCNF.
- **P2** - Query to list all shows on a given date at a given theatre with their
  respective show timings.

## How to run (MySQL 8.0+)

Using the classic client:

```bash
mysql -u root -p < schema.sql
mysql -u root -p < queries.sql
```

Or inside MySQL Shell (`mysqlsh`):

```
\sql
\connect root@localhost
\source schema.sql
\source queries.sql
```

## Verified output (P2)

Query for theatre `PVR: Nexus Mall` on `2026-09-01` returns 8 shows, matching the
reference UI (Dasara, 5x Kisi Ka Bhai Kisi Ki Jaan, Tu Jhoothi Main Makkaar,
Avatar: The Way of Water) with certification, language+format, screen, timings,
experience tag and subtitle. See [`DESIGN.md`](./DESIGN.md) for the full result table.
