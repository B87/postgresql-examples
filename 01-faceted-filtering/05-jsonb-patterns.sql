-- Fast Faceted Filtering - JSONB Patterns
-- Demonstrates JSONB approaches: containment, generated columns, and expression indexes

\echo ''
\echo '========================================='
\echo 'JSONB FILTERING PATTERNS'
\echo '========================================='
\echo ''

-- Pattern 1: JSONB Containment with GIN
\echo '1. JSONB Containment (@>) - Equality Filters'
\echo '   Uses: product_attrs_gin (jsonb_path_ops)'
\echo ''

-- Single attribute
SELECT
  p.id,
  p.name,
  p.attrs->>'color' AS color,
  round(p.price_cents / 100.0, 2) AS price
FROM product p
WHERE p.attrs @> '{"color": "Black"}'::jsonb
  AND p.in_stock
LIMIT 5;

\echo ''

-- Multiple attributes
SELECT
  p.id,
  p.name,
  p.attrs->>'color' AS color,
  p.attrs->>'storage_gb' AS storage,
  round(p.price_cents / 100.0, 2) AS price
FROM product p
WHERE p.attrs @> '{"color": "Silver", "ram_gb": "16"}'::jsonb
  AND p.in_stock
LIMIT 5;

\echo ''

-- Pattern 2: The Problem with Runtime Casts
\echo '2. ANTI-PATTERN: Runtime Casting (SLOW!)'
\echo '   Problem: Cannot use index efficiently'
\echo ''

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM product
WHERE (attrs->>'storage_gb')::int >= 512  -- Runtime cast, slow!
  AND in_stock;

\echo ''
\echo 'Analysis: See the sequential scan or slow index scan due to cast'
\echo ''

-- Pattern 3: Generated Columns Solution
\echo '3. SOLUTION: Generated Columns with Typed Indexes'
\echo '   Uses: product_storage_idx, product_ram_idx (btree on generated columns)'
\echo ''

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM product
WHERE storage_gb >= 512  -- Generated column, fast index!
  AND ram_gb >= 16
  AND in_stock;

\echo ''
\echo 'Analysis: Uses btree index scans on generated columns'
\echo ''

-- Show the actual results
SELECT
  p.id,
  p.name,
  p.storage_gb,
  p.ram_gb,
  p.color,
  round(p.price_cents / 100.0, 2) AS price
FROM product p
WHERE p.storage_gb >= 512
  AND p.ram_gb >= 16
  AND p.in_stock
ORDER BY p.price_cents
LIMIT 10;

\echo ''

-- Pattern 4: Expression Index (Alternative Approach)
\echo '4. Expression Index for JSONB Extraction'
\echo '   Alternative: Index the expression directly'
\echo ''

-- Create an expression index (if not using generated columns)
DROP INDEX IF EXISTS product_attrs_storage_expr_idx;
CREATE INDEX product_attrs_storage_expr_idx ON product(((attrs->>'storage_gb')::int))
WHERE (attrs->>'storage_gb') IS NOT NULL;

\echo 'Created expression index on storage_gb extraction'
\echo ''

-- Query using the expression index
EXPLAIN (ANALYZE, BUFFERS)
SELECT
  p.id,
  p.name,
  (p.attrs->>'storage_gb')::int AS storage_gb,
  round(p.price_cents / 100.0, 2) AS price
FROM product p
WHERE (p.attrs->>'storage_gb')::int >= 1024
  AND p.in_stock
LIMIT 10;

\echo ''
\echo 'Analysis: Expression index allows efficient range queries on JSONB'
\echo ''

-- Pattern 5: Combining JSONB and Typed Filters
\echo '5. Hybrid: Typed Filters + JSONB Containment'
\echo '   Best of both worlds'
\echo ''

SELECT
  p.id,
  p.name,
  b.name AS brand,
  pt.name AS type,
  p.storage_gb,
  p.ram_gb,
  p.color,
  round(p.price_cents / 100.0, 2) AS price
FROM product p
JOIN brand b ON p.brand_id = b.id
JOIN product_type pt ON p.type_id = pt.id
WHERE p.brand_id = ANY(ARRAY[1,2,3])  -- Typed FK filter
  AND p.price_cents BETWEEN 50000 AND 150000  -- Typed range
  AND p.storage_gb >= 512  -- Generated column from JSONB
  AND p.color = 'Black'  -- Generated column from JSONB
  AND p.in_stock
ORDER BY p.price_cents
LIMIT 10;

\echo ''

-- Pattern 6: JSONB Key Existence
\echo '6. Check JSONB Key Existence'
\echo '   Note: Requires jsonb_ops (not jsonb_path_ops)'
\echo ''

-- Create alternate GIN index if needed
DROP INDEX IF EXISTS product_attrs_gin_ops;
CREATE INDEX product_attrs_gin_ops ON product USING gin(attrs jsonb_ops);

\echo 'Created GIN index with jsonb_ops for key existence checks'
\echo ''

-- Check if key exists
SELECT
  count(*) AS products_with_warranty
FROM product
WHERE attrs ? 'warranty_years';

\echo ''

-- Check if any of multiple keys exist
SELECT
  count(*) AS products_with_extended_attrs
FROM product
WHERE attrs ?| ARRAY['warranty_years', 'refurbished'];

\echo ''

-- Check if all keys exist
SELECT
  count(*) AS products_with_all_attrs
FROM product
WHERE attrs ?& ARRAY['color', 'storage_gb', 'ram_gb'];

\echo ''

-- Pattern 7: JSONB Array Operations
\echo '7. JSONB Arrays (if you have array-valued attributes)'
\echo ''

-- Add a sample array attribute
UPDATE product
SET attrs = attrs || '{"features": ["wireless", "touchscreen"]}'::jsonb
WHERE id <= 100
  AND type_id = 1;

\echo 'Added sample array attribute to first 100 laptops'
\echo ''

-- Query for array containment
SELECT
  p.id,
  p.name,
  p.attrs->'features' AS features
FROM product p
WHERE p.attrs->'features' @> '["wireless"]'::jsonb
LIMIT 10;

\echo ''

-- Pattern 8: JSONB Performance Comparison
\echo '8. Performance Comparison: Containment vs Generated Column'
\echo ''

\echo 'Method A: JSONB Containment (GIN index)'
\timing on
SELECT count(*)
FROM product
WHERE attrs @> '{"color": "Black"}'::jsonb
  AND in_stock;
\timing off

\echo ''
\echo 'Method B: Generated Column (btree index)'
\timing on
SELECT count(*)
FROM product
WHERE color = 'Black'
  AND in_stock;
\timing off

\echo ''
\echo 'Analysis: Generated columns are usually faster for high-selectivity filters'
\echo ''

-- Pattern 9: JSONB Update Patterns
\echo '9. Updating JSONB Attributes'
\echo ''

-- Update a specific key
BEGIN;

UPDATE product
SET attrs = jsonb_set(attrs, '{warranty_years}', '"3"', true)
WHERE id = 1;

SELECT attrs FROM product WHERE id = 1;

ROLLBACK;

\echo ''

-- Pattern 10: When to Use Each Approach
\echo '========================================='
\echo 'DECISION GUIDE'
\echo '========================================='
\echo ''
\echo 'Use JSONB + GIN when:'
\echo '  - Equality/containment filters only'
\echo '  - Attributes are truly dynamic (hundreds of different keys)'
\echo '  - Schema flexibility is critical'
\echo ''
\echo 'Use Generated Columns when:'
\echo '  - Need range queries on numeric attributes'
\echo '  - Attribute set is relatively stable (< 20 common attributes)'
\echo '  - Want best query performance'
\echo ''
\echo 'Use Expression Indexes when:'
\echo '  - Cannot use generated columns (Postgres < 12)'
\echo '  - Only need to index specific JSONB paths'
\echo '  - Want to minimize storage overhead'
\echo ''
\echo 'Use EAV Table when:'
\echo '  - Truly unlimited attribute keys (100s-1000s)'
\echo '  - Need to query across attribute names'
\echo '  - Want strongest typing and constraints'
\echo ''

-- Cleanup
DROP INDEX IF EXISTS product_attrs_storage_expr_idx;
DROP INDEX IF EXISTS product_attrs_gin_ops;

\echo ''
\echo '========================================='
\echo 'JSONB patterns complete!'
\echo 'Next: 06-gin-token-array.sql'
\echo '========================================='
