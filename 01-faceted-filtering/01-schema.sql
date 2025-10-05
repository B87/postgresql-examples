-- Fast Faceted Filtering in PostgreSQL - Schema
-- Blog post: https://www.bbarroso.page/blog/postgres-faceted-filtering

-- Drop existing tables if they exist
DROP TABLE IF EXISTS product_attribute CASCADE;
DROP TABLE IF EXISTS product CASCADE;
DROP TABLE IF EXISTS product_type CASCADE;
DROP TABLE IF EXISTS brand CASCADE;

-- Brand lookup table
CREATE TABLE brand (
  id   serial PRIMARY KEY,
  name text UNIQUE NOT NULL,
  created_at timestamptz DEFAULT now()
);

COMMENT ON TABLE brand IS 'Brand lookup table for products';

-- Product type/category lookup table
CREATE TABLE product_type (
  id   serial PRIMARY KEY,
  name text UNIQUE NOT NULL,
  created_at timestamptz DEFAULT now()
);

COMMENT ON TABLE product_type IS 'Product type/category lookup table';

-- Main product table (normalized baseline schema)
CREATE TABLE product (
  id            bigserial PRIMARY KEY,
  brand_id      int NOT NULL REFERENCES brand(id),
  type_id       int NOT NULL REFERENCES product_type(id),
  name          text NOT NULL,

  -- Numeric attributes for range filtering
  price_cents   int NOT NULL CHECK (price_cents >= 0),
  weight_kg     numeric(10,2) CHECK (weight_kg >= 0),

  -- Boolean filters
  in_stock      boolean NOT NULL DEFAULT false,

  -- Optional: long-tail attributes as JSONB
  attrs         jsonb DEFAULT '{}'::jsonb,

  -- Denormalized document for fast retrieval (optional pattern)
  doc           jsonb,

  -- Token array for GIN equality facets (optional pattern)
  filters       text[] DEFAULT '{}'::text[],

  -- Timestamps
  created_at    timestamptz DEFAULT now(),
  updated_at    timestamptz DEFAULT now()
);

COMMENT ON TABLE product IS 'Main product catalog with multiple filtering approaches';
COMMENT ON COLUMN product.attrs IS 'Dynamic JSONB attributes (color, storage, RAM, etc.)';
COMMENT ON COLUMN product.doc IS 'Denormalized JSON document for fast retrieval without joins';
COMMENT ON COLUMN product.filters IS 'Token array for GIN-based equality filtering';

-- Core single-column indexes (rely on Bitmap AND for combinations)
CREATE INDEX product_brand_idx   ON product(brand_id);
CREATE INDEX product_type_idx    ON product(type_id);
CREATE INDEX product_instock_idx ON product(in_stock);
CREATE INDEX product_price_idx   ON product(price_cents);
CREATE INDEX product_weight_idx  ON product(weight_kg);

COMMENT ON INDEX product_brand_idx IS 'Single-column index for brand filtering';
COMMENT ON INDEX product_price_idx IS 'Btree index for price range queries';

-- JSONB indexes for dynamic attributes
-- jsonb_path_ops is more efficient for containment queries (@>)
CREATE INDEX product_attrs_gin ON product USING gin(attrs jsonb_path_ops);

COMMENT ON INDEX product_attrs_gin IS 'GIN index for JSONB containment queries';

-- GIN index for token array equality filtering
CREATE INDEX product_filters_gin ON product USING gin(filters);

COMMENT ON INDEX product_filters_gin IS 'GIN index for efficient equality facet filtering';

-- Partial index example: only index in-stock products with price
CREATE INDEX product_instock_price_idx ON product(price_cents)
WHERE in_stock = true;

COMMENT ON INDEX product_instock_price_idx IS 'Partial index for common in-stock + price queries';

-- Covering index example: include commonly retrieved columns
CREATE INDEX product_price_covering_idx ON product(price_cents)
INCLUDE (brand_id, type_id, in_stock, name);

COMMENT ON INDEX product_price_covering_idx IS 'Covering index to avoid heap lookups for price queries';

-- Generated columns for typed JSONB attributes (Postgres 12+)
-- Extract common JSONB fields into indexed columns
ALTER TABLE product
  ADD COLUMN color text GENERATED ALWAYS AS (attrs->>'color') STORED,
  ADD COLUMN storage_gb int GENERATED ALWAYS AS ((attrs->>'storage_gb')::int) STORED,
  ADD COLUMN ram_gb int GENERATED ALWAYS AS ((attrs->>'ram_gb')::int) STORED;

-- Index generated columns for efficient filtering
CREATE INDEX product_color_idx ON product(color);
CREATE INDEX product_storage_idx ON product(storage_gb);
CREATE INDEX product_ram_idx ON product(ram_gb);

COMMENT ON COLUMN product.color IS 'Generated column from JSONB attrs for indexed equality filtering';
COMMENT ON COLUMN product.storage_gb IS 'Generated column from JSONB attrs for indexed range filtering';

-- EAV table for unlimited dynamic attributes (alternative to JSONB)
CREATE TABLE product_attribute (
  product_id    bigint NOT NULL REFERENCES product(id) ON DELETE CASCADE,
  attribute_key text NOT NULL,
  num_value     numeric,
  text_value    text,
  bool_value    boolean,

  PRIMARY KEY (product_id, attribute_key),

  -- Ensure only one value type is set per row
  CHECK (
    (num_value IS NOT NULL)::int +
    (text_value IS NOT NULL)::int +
    (bool_value IS NOT NULL)::int = 1
  )
);

COMMENT ON TABLE product_attribute IS 'EAV table for typed dynamic attributes (alternative to JSONB)';
COMMENT ON COLUMN product_attribute.num_value IS 'Numeric attribute value for range queries';

-- Indexes for EAV attribute queries
CREATE INDEX product_attr_num_idx  ON product_attribute(attribute_key, num_value)
WHERE num_value IS NOT NULL;

CREATE INDEX product_attr_text_idx ON product_attribute(attribute_key, text_value)
WHERE text_value IS NOT NULL;

CREATE INDEX product_attr_bool_idx ON product_attribute(attribute_key, bool_value)
WHERE bool_value IS NOT NULL;

COMMENT ON INDEX product_attr_num_idx IS 'Partial index for numeric attribute range queries';

-- Materialized view for facet counts (optional pattern for performance)
CREATE MATERIALIZED VIEW product_facet_counts AS
SELECT
  brand_id,
  type_id,
  count(*) AS product_count,
  min(price_cents) AS min_price,
  max(price_cents) AS max_price,
  count(*) FILTER (WHERE in_stock) AS in_stock_count
FROM product
WHERE in_stock = true
GROUP BY brand_id, type_id;

CREATE UNIQUE INDEX product_facet_counts_idx ON product_facet_counts(brand_id, type_id);

COMMENT ON MATERIALIZED VIEW product_facet_counts IS 'Precomputed facet counts for fast UI rendering';

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ language 'plpgsql';

-- Trigger to auto-update updated_at
CREATE TRIGGER update_product_updated_at
BEFORE UPDATE ON product
FOR EACH ROW
EXECUTE FUNCTION update_updated_at_column();

-- Function to generate token array for GIN filtering
CREATE OR REPLACE FUNCTION generate_product_filters(p product)
RETURNS text[] AS $$
BEGIN
  RETURN ARRAY[
    'brand:' || p.brand_id::text,
    'type:' || p.type_id::text,
    'instock:' || p.in_stock::text
  ] || COALESCE(
    -- Add color token if present
    CASE WHEN p.attrs ? 'color' THEN ARRAY['color:' || (p.attrs->>'color')] ELSE ARRAY[]::text[] END,
    ARRAY[]::text[]
  );
END;
$$ LANGUAGE plpgsql IMMUTABLE;

COMMENT ON FUNCTION generate_product_filters IS 'Generates token array from product attributes for GIN filtering';

-- Create some helper views for common queries
CREATE VIEW product_summary AS
SELECT
  p.id,
  p.name,
  b.name AS brand_name,
  pt.name AS product_type,
  p.price_cents,
  p.price_cents / 100.0 AS price_dollars,
  p.weight_kg,
  p.in_stock,
  p.color,
  p.storage_gb,
  p.ram_gb
FROM product p
JOIN brand b ON p.brand_id = b.id
JOIN product_type pt ON p.type_id = pt.id;

COMMENT ON VIEW product_summary IS 'Readable product view with joined names';

-- Grant permissions (adjust as needed for your setup)
-- GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly_user;
-- GRANT ALL ON ALL TABLES IN SCHEMA public TO app_user;

ANALYZE brand;
ANALYZE product_type;
ANALYZE product;
ANALYZE product_attribute;

\echo 'Schema created successfully!'
\echo 'Next step: Run 02-sample-data.sql to populate with test data'
