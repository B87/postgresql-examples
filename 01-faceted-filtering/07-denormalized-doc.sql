-- Fast Faceted Filtering in PostgreSQL - Denormalized JSONB Documents
-- Using JSONB for fast reads without joins

\echo ''
\echo '========================================='
\echo 'DENORMALIZED PRODUCT JSON FOR FAST READS'
\echo '========================================='
\echo ''

\echo 'This pattern keeps a full denormalized JSONB document per product'
\echo 'for read-time assembly, while using typed columns for filtering.'
\echo ''

-- Add doc column for denormalized data
ALTER TABLE product
  ADD COLUMN IF NOT EXISTS doc jsonb DEFAULT '{}'::jsonb;

\echo 'Added doc column (JSONB) to product table'
\echo ''

-- Populate doc with full product payload
\echo 'Populating doc with denormalized product data (brand name, type name, specs)...'
UPDATE product p SET doc = jsonb_build_object(
  'id', p.id,
  'name', p.name,
  'sku', p.sku,
  'brand', jsonb_build_object(
    'id', b.id,
    'name', b.name
  ),
  'type', jsonb_build_object(
    'id', t.id,
    'name', t.name
  ),
  'price', jsonb_build_object(
    'cents', p.price_cents,
    'formatted', '$' || (p.price_cents / 100.0)::numeric(10,2)::text
  ),
  'specs', jsonb_build_object(
    'weight_kg', p.weight_kg,
    'in_stock', p.in_stock,
    'attributes', p.attrs
  ),
  'media', jsonb_build_object(
    'images', ARRAY[
      'https://cdn.example.com/products/' || p.id || '/img1.webp',
      'https://cdn.example.com/products/' || p.id || '/img2.webp'
    ],
    'videos', ARRAY[]::text[]
  )
)
FROM brand b, product_type t
WHERE p.brand_id = b.id AND p.type_id = t.id;

\echo 'Doc column populated'
\echo ''

-- Analyze to update statistics
ANALYZE product;

\echo ''
\echo '========================================='
\echo 'PATTERN 1: TYPED COLUMNS FOR FILTERING, DOC FOR RETRIEVAL'
\echo '========================================='
\echo ''

\echo 'Filter on indexed typed columns, return the doc'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, doc
FROM product
WHERE brand_id = ANY(ARRAY[1,2,3])
  AND type_id = ANY(ARRAY[1,2])
  AND in_stock = true
  AND price_cents BETWEEN 10000 AND 50000
ORDER BY price_cents
LIMIT 10;

\echo ''
\echo 'Sample result (first row):'
SELECT jsonb_pretty(doc) FROM product WHERE in_stock LIMIT 1;

\echo ''
\echo '========================================='
\echo 'PATTERN 2: GENERATED COLUMNS FROM DOC (SOURCE OF TRUTH)'
\echo '========================================='
\echo ''

-- Create a separate table to demo this pattern (don't modify existing product table)
DROP TABLE IF EXISTS product_doc_first;

CREATE TABLE product_doc_first (
  id bigserial PRIMARY KEY,
  doc jsonb NOT NULL,
  -- Generated columns extracted from doc for indexing
  g_brand_id int GENERATED ALWAYS AS ((doc->'brand'->>'id')::int) STORED,
  g_type_id int GENERATED ALWAYS AS ((doc->'type'->>'id')::int) STORED,
  g_price_cents int GENERATED ALWAYS AS ((doc->'price'->>'cents')::int) STORED,
  g_in_stock boolean GENERATED ALWAYS AS (COALESCE((doc->'specs'->>'in_stock')::boolean, false)) STORED
);

\echo 'Created product_doc_first table with generated columns from JSONB'
\echo ''

-- Create indexes on generated columns
CREATE INDEX product_doc_g_brand_idx ON product_doc_first(g_brand_id);
CREATE INDEX product_doc_g_type_idx ON product_doc_first(g_type_id);
CREATE INDEX product_doc_g_price_idx ON product_doc_first(g_price_cents);
CREATE INDEX product_doc_g_instock_idx ON product_doc_first(g_in_stock);

\echo 'Created indexes on generated columns'
\echo ''

-- Insert sample data
INSERT INTO product_doc_first (doc)
SELECT doc FROM product LIMIT 10000;

ANALYZE product_doc_first;

\echo 'Inserted 10K sample rows'
\echo ''

\echo 'Query using generated columns for filtering, return doc:'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, doc
FROM product_doc_first
WHERE g_brand_id = 1
  AND g_type_id = 2
  AND g_in_stock = true
  AND g_price_cents BETWEEN 10000 AND 50000
ORDER BY g_price_cents
LIMIT 10;

\echo ''
\echo '========================================='
\echo 'PERFORMANCE COMPARISON'
\echo '========================================='
\echo ''

\echo 'Traditional normalized approach (with joins):'
\timing on
SELECT
  p.id,
  p.name,
  b.name AS brand_name,
  t.name AS type_name,
  p.price_cents,
  p.in_stock
FROM product p
JOIN brand b ON p.brand_id = b.id
JOIN product_type t ON p.type_id = t.id
WHERE p.brand_id = 1
  AND p.type_id = 2
  AND p.in_stock = true
  AND p.price_cents BETWEEN 10000 AND 50000
LIMIT 10;

\echo ''
\echo 'Denormalized JSONB approach (no joins):'
SELECT
  id,
  doc->>'name' AS name,
  doc->'brand'->>'name' AS brand_name,
  doc->'type'->>'name' AS type_name,
  (doc->'price'->>'cents')::int AS price_cents,
  (doc->'specs'->>'in_stock')::boolean AS in_stock
FROM product
WHERE brand_id = 1
  AND type_id = 2
  AND in_stock = true
  AND price_cents BETWEEN 10000 AND 50000
LIMIT 10;

\timing off

\echo ''
\echo '========================================='
\echo 'STORAGE OVERHEAD ANALYSIS'
\echo '========================================='
\echo ''

SELECT
  'product (normalized)' AS table_name,
  pg_size_pretty(pg_relation_size('product')) AS table_size,
  pg_size_pretty(pg_total_relation_size('product')) AS total_size_with_indexes
UNION ALL
SELECT
  'product_doc_first (doc-first)',
  pg_size_pretty(pg_relation_size('product_doc_first')),
  pg_size_pretty(pg_total_relation_size('product_doc_first'));

\echo ''
\echo '========================================='
\echo 'WHEN TO USE DENORMALIZED DOC'
\echo '========================================='
\echo ''
\echo '✓ GOOD FOR:'
\echo '  - Read-heavy workloads (10:1 read:write or higher)'
\echo '  - APIs that need full object payloads'
\echo '  - Avoiding N+1 join queries'
\echo '  - Flexible schema evolution (add fields without migrations)'
\echo '  - Fast JSON API responses'
\echo ''
\echo '✗ NOT GOOD FOR:'
\echo '  - Write-heavy workloads (must update doc + typed columns)'
\echo '  - Complex aggregations across denormalized fields'
\echo '  - Strict referential integrity requirements'
\echo ''
\echo 'RECOMMENDATIONS:'
\echo '  1. Keep typed columns authoritative, doc for retrieval (Pattern 1)'
\echo '  2. Or make doc authoritative, use generated columns for indexes (Pattern 2)'
\echo '  3. Store only what you render (URLs/IDs, not blobs)'
\echo '  4. Large docs are TOASTed automatically, reads remain fast'
\echo '  5. Use triggers or application code to keep doc in sync'
\echo ''
