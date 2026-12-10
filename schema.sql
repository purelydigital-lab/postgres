-- Create and switch to a dedicated schema
DROP SCHEMA IF EXISTS saas_commerce CASCADE;
CREATE SCHEMA saas_commerce;
SET search_path TO saas_commerce, public;

-- 1. Organizations (Tenants)
CREATE TABLE organizations (
    org_id      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name        TEXT NOT NULL,
    plan_tier   TEXT NOT NULL CHECK (plan_tier IN ('free', 'pro', 'enterprise')),
    settings    JSONB NOT NULL DEFAULT '{"notifications": true, "tax_rate": 0.0}'::jsonb,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. Users (Team Members & Self-Referencing Hierarchy)
CREATE TABLE users (
    user_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    org_id      UUID NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    manager_id  BIGINT REFERENCES users(user_id) ON DELETE SET NULL,
    email       TEXT NOT NULL UNIQUE,
    role        TEXT NOT NULL CHECK (role IN ('owner', 'admin', 'manager', 'member', 'analyst')),
    tags        TEXT[] NOT NULL DEFAULT '{}'::text[],
    is_active   BOOLEAN NOT NULL DEFAULT true,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 3. Products (Catalog)
CREATE TABLE products (
    product_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    org_id      UUID NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    sku         TEXT NOT NULL,
    name        TEXT NOT NULL,
    category    TEXT NOT NULL,
    unit_price  NUMERIC(10, 2) NOT NULL CHECK (unit_price >= 0),
    metadata    JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_products_org_sku UNIQUE (org_id, sku)
);

-- 4. Orders (Transactions)
CREATE TABLE orders (
    order_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    org_id            UUID NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    placed_by_user_id BIGINT REFERENCES users(user_id) ON DELETE SET NULL,
    status            TEXT NOT NULL CHECK (status IN ('pending', 'paid', 'shipped', 'cancelled')),
    total_amount      NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),
    ordered_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 5. Order Items (Line Items)
CREATE TABLE order_items (
    order_item_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id               BIGINT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id             BIGINT NOT NULL REFERENCES products(product_id) ON DELETE RESTRICT,
    quantity               INT NOT NULL CHECK (quantity > 0),
    unit_price_at_purchase NUMERIC(10, 2) NOT NULL CHECK (unit_price_at_purchase >= 0)
);

-- 6. Inventory Ledger (Audit & Concurrency)
CREATE TABLE inventory_ledger (
    ledger_id   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id  BIGINT NOT NULL REFERENCES products(product_id) ON DELETE CASCADE,
    change_qty  INT NOT NULL CHECK (change_qty <> 0),
    reason      TEXT NOT NULL CHECK (reason IN ('initial_stock', 'order_fulfillment', 'restock', 'adjustment', 'return')),
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
