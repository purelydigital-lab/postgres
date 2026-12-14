SET search_path TO saas_commerce, public;

-- ============================================================================
-- SCALE-UP SCRIPT (Optional — run before Lessons 12-14 for ~500k orders)
-- ============================================================================

WITH sampled_users AS (
    SELECT
        user_id,
        org_id,
        row_number() OVER (ORDER BY user_id) AS u_rn,
        count(*) OVER () AS u_total
    FROM users
),
new_orders AS (
    INSERT INTO orders (org_id, placed_by_user_id, status, total_amount, ordered_at)
    SELECT
        su.org_id,
        su.user_id,
        CASE
            WHEN gs % 17 = 0 THEN 'cancelled'
            WHEN gs % 9 = 0  THEN 'pending'
            WHEN gs % 3 = 0  THEN 'shipped'
            ELSE 'paid'
        END,
        round((19.00 + ((gs * 53) % 750) + ((gs * 19) % 99) / 100.0)::numeric, 2),
        now() - ((gs % 365) * interval '1 day') - ((gs % 86400) * interval '1 second')
    FROM generate_series(1, 498000) AS gs
    JOIN sampled_users su
      ON su.u_rn = ((gs - 1) % su.u_total) + 1
    RETURNING order_id, org_id
),
org_products AS (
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
    no.order_id,
    op.product_id,
    ((no.order_id + item_no) % 5) + 1,
    op.unit_price
FROM new_orders no
CROSS JOIN generate_series(1, 3) AS item_no
JOIN org_products op
  ON op.org_id = no.org_id
 AND op.p_slot = (((no.order_id + item_no - 1) % op.p_cnt) + 1);

ANALYZE;
