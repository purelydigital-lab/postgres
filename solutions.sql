-- ============================================================================
-- PostgreSQL Intro-to-Intermediate Course: Solutions & Reference Queries
-- Schema: saas_commerce
-- ============================================================================

SET search_path TO saas_commerce, public;

-- ----------------------------------------------------------------------------
-- Exercise 1 (Lesson 2 — Data Types & Constraints)
-- List enterprise organizations with name, YYYY-MM-DD date, and numeric tax_rate.
-- ----------------------------------------------------------------------------
SELECT
    name,
    created_at::date AS created_date,
    (settings ->> 'tax_rate')::numeric AS tax_rate
FROM organizations
WHERE plan_tier = 'enterprise'
ORDER BY name;

-- ----------------------------------------------------------------------------
-- Exercise 2 (Lesson 3 — Filtering, NULLs & Sorting)
-- Active users ending in '.example.com', excluding 'member' and 'owner',
-- ordered by role ASC, user_id DESC, top 10 rows.
-- ----------------------------------------------------------------------------
SELECT
    user_id,
    org_id,
    manager_id,
    email,
    role,
    is_active
FROM users
WHERE is_active = true
  AND email LIKE '%.example.com'
  AND role NOT IN ('member', 'owner')
ORDER BY role ASC, user_id DESC
LIMIT 10;

-- ----------------------------------------------------------------------------
-- Exercise 3 (Lesson 4 — Aggregations, FILTER & HAVING)
-- Per product category: product_count, avg_price (2 decimals), and
-- premium_count (unit_price >= 50.00) via FILTER, filtered to premium_count >= 10.
-- ----------------------------------------------------------------------------
SELECT
    category,
    COUNT(*) AS product_count,
    ROUND(AVG(unit_price), 2) AS avg_price,
    COUNT(*) FILTER (WHERE unit_price >= 50.00) AS premium_count
FROM products
GROUP BY category
HAVING COUNT(*) FILTER (WHERE unit_price >= 50.00) >= 10
ORDER BY premium_count DESC, category ASC;

-- ----------------------------------------------------------------------------
-- Exercise 4 (Lesson 5 — Relational Joins & Self-Joins)
-- 'shipped' orders with organization_name, buyer_email ('Unknown Buyer' fallback),
-- ordered_at, and total_amount; ordered by ordered_at DESC, limit 15.
-- ----------------------------------------------------------------------------
SELECT
    o.order_id,
    org.name AS organization_name,
    COALESCE(u.email, 'Unknown Buyer') AS buyer_email,
    o.ordered_at,
    o.total_amount
FROM orders o
JOIN organizations org ON org.org_id = o.org_id
LEFT JOIN users u ON u.user_id = o.placed_by_user_id
WHERE o.status = 'shipped'
ORDER BY o.ordered_at DESC, o.order_id DESC
LIMIT 15;

-- ----------------------------------------------------------------------------
-- Exercise 5 (Lesson 6 — Upserts & RETURNING)
-- Upsert SKU 'SKU-950' for 'Tenant Org 1' and return key columns.
-- Wrapped in BEGIN/ROLLBACK so repeated runs stay idempotent on seed data.
-- ----------------------------------------------------------------------------
BEGIN;
    WITH target_org AS (
        SELECT org_id
        FROM organizations
        WHERE name = 'Tenant Org 1'
    )
    INSERT INTO products (org_id, sku, name, category, unit_price)
    SELECT
        org_id,
        'SKU-950',
        'Heavy-Duty Pallet Wrap Roll',
        'packaging',
        39.50
    FROM target_org
    ON CONFLICT (org_id, sku) DO UPDATE
    SET
        name = EXCLUDED.name,
        unit_price = EXCLUDED.unit_price
    RETURNING product_id, sku, name, unit_price;
ROLLBACK;

--=============================================================================
-- Intermediate Exercises (Lessons 7-14)
--=============================================================================

-- ----------------------------------------------------------------------------
-- Exercise 6 (Lesson 7 — CTEs & EXISTS)
-- Active users who have never placed an order, using NOT EXISTS.
-- ----------------------------------------------------------------------------
SELECT
    u.user_id,
    u.org_id,
    u.email,
    u.role
FROM users u
WHERE u.is_active = true
  AND NOT EXISTS (
      SELECT 1
      FROM orders o
      WHERE o.placed_by_user_id = u.user_id
  )
ORDER BY u.user_id
LIMIT 25;

-- ----------------------------------------------------------------------------
-- Exercise 7 (Lesson 8 — Window Functions)
-- Cumulative spend (ordered_at ASC, order_id ASC) and RANK() by total_amount DESC
-- per org_id for 'paid' orders; first 20 rows.
-- ----------------------------------------------------------------------------
SELECT
    order_id,
    org_id,
    ordered_at,
    total_amount,
    SUM(total_amount) OVER (
        PARTITION BY org_id
        ORDER BY ordered_at ASC, order_id ASC
    ) AS cumulative_spend,
    RANK() OVER (
        PARTITION BY org_id
        ORDER BY total_amount DESC
    ) AS spend_rank
FROM orders
WHERE status = 'paid'
ORDER BY org_id, ordered_at ASC, order_id ASC
LIMIT 20;

-- ----------------------------------------------------------------------------
-- Exercise 8 (Lesson 9 — JSONB & Arrays)
-- Users with 'sql' in tags array AND settings->>'region' = 'na-east'.
-- ----------------------------------------------------------------------------
SELECT
    u.user_id,
    u.email,
    u.tags,
    u.org_id
FROM users u
JOIN organizations org ON org.org_id = u.org_id
WHERE u.tags @> ARRAY['sql']::text[]
  AND org.settings ->> 'region' = 'na-east'
ORDER BY u.user_id;

-- ----------------------------------------------------------------------------
-- Exercise 9 (Lesson 10 — Views & Materialized Views)
-- Create view v_high_value_orgs (paid + shipped >= 3000.00) and query it.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_high_value_orgs AS
SELECT
    org.org_id,
    org.name,
    org.plan_tier,
    COALESCE(SUM(o.total_amount) FILTER (WHERE o.status IN ('paid', 'shipped')), 0)::numeric(12, 2) AS net_revenue
FROM organizations org
LEFT JOIN orders o ON o.org_id = org.org_id
GROUP BY org.org_id, org.name, org.plan_tier
HAVING COALESCE(SUM(o.total_amount) FILTER (WHERE o.status IN ('paid', 'shipped')), 0) >= 3000.00;

SELECT org_id, name, plan_tier, net_revenue
FROM v_high_value_orgs
ORDER BY net_revenue DESC;

-- ----------------------------------------------------------------------------
-- Exercise 10 (Lesson 11 — Transactions & Row Locking)
-- Lock product_id = 2 with FOR UPDATE, log +50 'restock', return entry.
-- Rolled back here to keep seed data clean; commit in live sessions.
-- ----------------------------------------------------------------------------
BEGIN;
    SELECT product_id, name
    FROM products
    WHERE product_id = 2
    FOR UPDATE;

    INSERT INTO inventory_ledger (product_id, change_qty, reason)
    VALUES (2, 50, 'restock')
    RETURNING ledger_id, product_id, change_qty, reason, recorded_at;
ROLLBACK;

-- ----------------------------------------------------------------------------
-- Exercise 11 (Lesson 12 — Composite & Partial Indexing)
-- Partial composite index on pending orders + query for 20 oldest pending orders.
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_pending_org_ordered_at
ON orders (org_id, ordered_at DESC)
WHERE status = 'pending';

WITH sample_org AS (
    SELECT org_id FROM organizations ORDER BY name LIMIT 1
)
SELECT o.order_id, o.org_id, o.total_amount, o.ordered_at
FROM orders o
JOIN sample_org so ON so.org_id = o.org_id
WHERE o.status = 'pending'
ORDER BY o.ordered_at ASC
LIMIT 20;

-- ----------------------------------------------------------------------------
-- Exercise 12 (Lesson 12 — GIN Index for JSONB)
-- GIN index using jsonb_path_ops on products.metadata for @> queries.
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_products_metadata_path_ops
ON products USING GIN (metadata jsonb_path_ops);

SELECT product_id, name, unit_price, metadata
FROM products
WHERE metadata @> '{"warranty_months": 24}'::jsonb
ORDER BY product_id
LIMIT 20;

-- ----------------------------------------------------------------------------
-- Exercise 13 (Lesson 13 — Reading EXPLAIN ANALYZE)
-- Inspect scan types, timing, and buffer hits/reads for product_id = 1 paid items.
-- ----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    oi.order_item_id,
    oi.order_id,
    oi.product_id,
    oi.quantity,
    oi.unit_price_at_purchase,
    o.ordered_at
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id
WHERE oi.product_id = 1
  AND o.status = 'paid';

-- ----------------------------------------------------------------------------
-- Exercise 14 (Lesson 14 — Capstone Optimization Challenge)
-- Monthly fulfilled revenue + MoM change per org, with covering partial index
-- and EXPLAIN (ANALYZE, BUFFERS) verification.
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_fulfilled_org_ordered_at
ON orders (org_id, ordered_at)
INCLUDE (total_amount)
WHERE status IN ('paid', 'shipped');

ANALYZE orders;

EXPLAIN (ANALYZE, BUFFERS)
WITH monthly_org_revenue AS (
    SELECT
        org_id,
        date_trunc('month', ordered_at)::date AS revenue_month,
        SUM(total_amount)::numeric(12, 2) AS net_revenue
    FROM orders
    WHERE status IN ('paid', 'shipped')
    GROUP BY org_id, date_trunc('month', ordered_at)::date
)
SELECT
    org_id,
    revenue_month,
    net_revenue,
    LAG(net_revenue) OVER (
        PARTITION BY org_id
        ORDER BY revenue_month
    ) AS prev_month_revenue,
    (net_revenue - LAG(net_revenue) OVER (
        PARTITION BY org_id
        ORDER BY revenue_month
    ))::numeric(12, 2) AS mom_change
FROM monthly_org_revenue
ORDER BY org_id, revenue_month;
