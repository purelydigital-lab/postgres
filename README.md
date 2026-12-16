# PostgreSQL Intro-to-Intermediate Lab (`saas_commerce`)

Hands-on SQL practice database and exercises for the **PostgreSQL Intro-to-Intermediate** course. Everything runs locally using a standard PostgreSQL installation and `psql`—no Docker required (unless you really wanted to).

## Repository Contents

* **`schema.sql`** — Creates the `saas_commerce` schema and six relational tables (`organizations`, `users`, `products`, `orders`, `order_items`, and `inventory_ledger`) with primary keys, foreign keys, `CHECK` constraints, `JSONB` columns, and native arrays.
* **`seed.sql`** — Populates a clean, readable baseline dataset for Lessons 1–11 (~50 organizations, ~500 users, ~250 products, and 2,000 orders),
* **`seed_upscale.sql`** a Part 2 `generate_series()` block to scale up to ~500,000 orders for indexing and `EXPLAIN ANALYZE` lessons (Lessons 12–14).
* **`exercises.md`** — Practice prompts covering beginner queries through window functions, `JSONB`, transactions, indexing, and query optimization.
* **`solutions.sql`** — Reference queries and benchmarks for all 14 exercises (write statements are wrapped in `BEGIN ... ROLLBACK` where appropriate so your seed data stays intact).

---

## Step 1: Install PostgreSQL & Verify `psql`

Install PostgreSQL locally for your operating system if you do not already have it installed:

* **Linux (Debian / Ubuntu):**

Update your APT sources to include PostgreSQL version 19. Debian defaults to version 17.
```shell
sudo apt install -y postgresql-common
sudo /usr/share/postgresql-common/pgdg/apt.postgresql.org.sh
```

```shell
  sudo apt update && sudo apt install -y postgresql postgresql-client
```

* **macOS (Homebrew):**

```shell
  brew install postgresql@19
  brew services start postgresql@19
```

* **Windows:**
Install PostgreSQL via the official EnterpriseDB installer

or winget

```shell
winget install PostgreSQL.PostgreSQL.19
```
then open SQL Shell (psql) or add PostgreSQL's bin folder to your PATH.

Verify that psql is available and the server is running:

```shell
psql --version
pg_isready
```

## Step 2: Create a Dedicated Lab Database

Clone this repository and move into the project folder:

```shell
git clone https://github.com/purelydigital-lab/postgres.git postgres-sql-lab
cd postgres-sql-lab
```

### Create a PostgreSQL Role based on system user

```shell
sudo -u postgres createuser -s "$USER"
```

### Create a dedicated database named sql_lab so your practice tables stay separate from system or project databases:

```shell
sudo -u postgres createdb -O "$USER" sql_lab
```

*If createdb prompts for a superuser on Linux, run:* 

```shell
sudo -u postgres createdb sql_lab
```
or connect first with 

```shell
psql -U postgres
```
followed by

```sql
CREATE DATABASE sql_lab;
```

## Step 3: Load schema.sql and seed.sql

Run schema.sql first to build the saas_commerce schema and tables, then run seed.sql to populate the baseline data:

```shell
psql -d sql_lab -v ON_ERROR_STOP=1 -f schema.sql
```

```sql
psql -d sql_lab -v ON_ERROR_STOP=1 -f seed.sql
```

Tip: -v ON_ERROR_STOP=1 tells psql to stop immediately and report the line number if an error occurs instead of continuing past a failed statement.

*Quick Sanity Check*
Open an interactive psql session on sql_lab and confirm the tables and row counts:

```shell
psql -d sql_lab
```

Inside psql, run:
```sql
SET search_path TO saas_commerce, public;
\dt
```

```sql
SELECT 'organizations' AS table_name, COUNT(*) AS rows FROM organizations
UNION ALL
SELECT 'users', COUNT(*) FROM users
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'inventory_ledger', COUNT(*) FROM inventory_ledger;
```

```sql
\q <Enter>
```
to exit psql.

## Docker Install (optional)

Common Commands using ```compose.yaml
# Start PostgreSQL in the background (runs schema.sql and seed.sql automatically on first boot)
```shell
docker compose up -d
```

# Connect directly using psql inside the container (no local psql install needed)
```shell
docker compose exec postgres psql -U lab_user -d sql_lab
```

# Run solutions.sql from your host directory
```shell
docker compose exec -T postgres psql -U lab_user -d sql_lab -v ON_ERROR_STOP=1 < solutions.sql
```

# Wipe the volume and rebuild from scratch anytime
```shell
docker compose down -v && docker compose up -d
```

## Step 4: Work Through Exercises & Check solutions.sql

Open PostgeSQL Course Exercises & Soutions.pdf and attempt each query in psql (or your preferred SQL editor connected to sql_lab).

## Optional: Scale Up to ~500,000 Orders (Lessons 12–14)

For Indexing, EXPLAIN (ANALYZE, BUFFERS), and the Capstone Optimization Challenge, you can generate a larger dataset in seconds using pure SQL:

seed_upscale.sql

Execute the scale-up block inside sql_lab (it finishes with ANALYZE; so PostgreSQL's planner statistics are immediately up to date).

Resetting Your Lab Anytime

If you modify data or indexes and want a fresh starting state, recreate the database and re-run schema.sql and seed.sql:

```shell
dropdb --if-exists sql_lab
createdb sql_lab
psql -d sql_lab -v ON_ERROR_STOP=1 -f schema.sql
```
psql -d sql_lab -v ON_ERROR_STOP=1 -f seed.sql

