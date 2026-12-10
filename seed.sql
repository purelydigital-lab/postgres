SET search_path TO saas_commerce, public;

-- ============================================================================
-- PART 1: BASELINE SEED (Readable data for Intro Lessons 1-6)
-- ============================================================================

-- 1. Seed 50 Organizations across plan tiers
INSERT INTO organizations (org_id, name, plan_tier, settings, created_at)
SELECT
    gen_random_uuid(),
    'Tenant Org ' || gs,
    CASE
        WHEN gs % 5 = 0 THEN 'enterprise'
        WHEN gs % 2 = 0 THEN 'pro'
        ELSE 'free'
    END,
    jsonb_build_object(
        'notifications', (gs % 3 <> 0),
        'tax_rate', CASE WHEN gs % 4 = 0 THEN 0.125 ELSE 0.080 END,
        'region', CASE WHEN gs % 2 = 0 THEN 'na-east' ELSE 'eu-central' END
    ),
    now() - ((50 - gs) * interval '12 days')
FROM generate_series(1, 50) AS gs;

-- 2. Seed 500 Users with a realistic 3-level hierarchy per organization
WITH org_list AS (
    SELECT org_id, row_number() OVER (ORDER BY name) AS org_num
    FROM organizations
),
owners AS (
    INSERT INTO users (org_id, manager_id, email, role, tags, is_active, created_at)
    SELECT
        o.org_id,
        NULL,
        'owner' || o.org_num || '@tenant' || o.org_num || '.example.com',
        'owner',
        ARRAY['billing', 'admin', 'ops'],
        true,
        now() - interval '90 days'
    FROM org_list o
    RETURNING user_id, org_id
),
managers AS (
    INSERT INTO users (org_id, manager_id, email, role, tags, is_active, created_at)
    SELECT
        ow.org_id,
        ow.user_id,
        'mgr' || m_idx || '.u' || ow.user_id || '@example.com',
        'manager',
        CASE WHEN m_idx = 1 THEN ARRAY['fulfillment', 'inventory'] ELSE ARRAY['analytics', 'reports'] END,
        true,
        now() - interval '75 days'
    FROM owners ow
    CROSS JOIN generate_series(1, 2) AS m_idx
    RETURNING user_id, org_id
),
ranked_managers AS (
    SELECT
        user_id,
        org_id,
        row_number() OVER (PARTITION BY org_id ORDER BY user_id) AS mgr_slot
    FROM managers
)
INSERT INTO users (org_id, manager_id, email, role, tags, is_active, created_at)
SELECT
    rm.org_id,
    rm.user_id,
    'staff' || s_idx || '.m' || rm.user_id || '@example.com',
    CASE WHEN s_idx = 4 THEN 'analyst' ELSE 'member' END,
    CASE
        WHEN s_idx = 1 THEN ARRAY['packing', 'shipping']
        WHEN s_idx = 2 THEN ARRAY['support']
        WHEN s_idx = 3 THEN ARRAY['packing']
        ELSE ARRAY['sql', 'exports']
    END,
    (s_idx <> 4 OR rm.mgr_slot = 1), -- keep a few inactive users for filtering lessons
    now() - ((60 - s_idx * 5) * interval '1 day')
FROM ranked_managers rm
CROSS JOIN generate_series(1, 4) AS s_idx;

-- 3. Seed 250 Products (5 per organization), leaving a few intentionally unsold
INSERT INTO products (org_id, sku, name, category, unit_price, metadata, created_at)
SELECT
    o.org_id,
    'SKU-' || lpad(p_idx::text, 3, '0'),
    CASE p_idx
        WHEN 1 THEN 'Industrial Label Printer'
        WHEN 2 THEN 'Thermal Receipt Rolls (12-Pack)'
        WHEN 3 THEN 'Wireless Barcode Scanner'
        WHEN 4 THEN 'Heavy-Duty Poly Mailers (100ct)'
        ELSE 'Smart Warehouse Scale'
    END,
    CASE p_idx
        WHEN 1 THEN 'hardware'
        WHEN 2 THEN 'supplies'
        WHEN 3 THEN 'hardware'
        WHEN 4 THEN 'packaging'
        ELSE 'hardware'
    END,
    round((15.00 + (p_idx * 18.50) + ((row_number() OVER ()) % 7) * 3.25)::numeric, 2),
    jsonb_build_object(
        'weight_kg', round((0.4 + p_idx * 0.85)::numeric, 2),
        'warranty_months', CASE WHEN p_idx IN (1, 3, 5) THEN 24 ELSE 0 END,
        'colors', CASE WHEN p_idx = 4 THEN '["kraft", "white"]'::jsonb ELSE '["matte-black"]'::jsonb END
    ),
    now() - interval '80 days'
FROM organizations o
CROSS JOIN generate_series(1, 5) AS p_idx;

-- Seed initial stock in inventory_ledger for active products (skip every 11th product so EXISTS vs NOT IN has clear examples)
INSERT INTO inventory_ledger (product_id, change_qty, reason, recorded_at)
SELECT
    product_id,
    250,
    'initial_stock',
    now() - interval '80 days'
FROM products
WHERE product_id % 11 <> 0;

-- 4. Seed 2,000 baseline Orders across the past 180 days
WITH sampled_users AS (
    SELECT
        user_id,
        org_id,
        row_number() OVER (ORDER BY user_id) AS u_rn,
        count(*) OVER () AS u_total
    FROM users
)
INSERT INTO orders (org_id, placed_by_user_id, status, total_amount, ordered_at)
SELECT
    su.org_id,
    su.user_id,
    CASE
        WHEN gs % 13 = 0 THEN 'cancelled'
        WHEN gs % 7 = 0  THEN 'pending'
        WHEN gs % 3 = 0  THEN 'shipped'
        ELSE 'paid'
    END,
    round((25.00 + ((gs * 37) % 450) + ((gs * 13) % 99) / 100.0)::numeric, 2),
    now() - ((gs % 180) * interval '1 day') - ((gs % 24) * interval '1 hour')
FROM generate_series(1, 2000) AS gs
JOIN sampled_users su
  ON su.u_rn = ((gs - 1) % su.u_total) + 1;

-- 5. Seed Order Items for baseline orders (1 to 3 items per order)
WITH org_products AS (
    SELECT
        product_id,
        org_id,
        unit_price,
        row_number() OVER (PARTITION BY org_id ORDER BY product_id) AS p_slot,
        count(*) OVER (PARTITION BY org_id) AS p_cnt
    FROM products
)
INSERT INTO order_items (order_id, product_id, quantity, unit_price_at_purchase)
SELECT
    o.order_id,
    op.product_id,
    ((o.order_id + item_no) % 4) + 1 AS quantity,
    op.unit_price
FROM orders o
CROSS JOIN generate_series(1, 2) AS item_no
JOIN org_products op
  ON op.org_id = o.org_id
 AND op.p_slot = (((o.order_id + item_no - 1) % op.p_cnt) + 1);
