-- Fast Faceted Filtering in PostgreSQL - GIN Token Array Pattern
-- Using text arrays with GIN indexes for massive equality facets

\echo ''
\echo '========================================='
\echo 'GIN TOKEN ARRAY FOR MASSIVE EQUALITY FACETS'
\echo '========================================='
\echo ''

\echo 'This pattern is useful when you have hundreds of possible equality facets'
\echo '(brand, type, tags, flags, categories, etc.) and want a single index'
\echo 'instead of many individual btree indexes.'
\echo ''

-- Add filters column to product table
ALTER TABLE product
  ADD COLUMN IF NOT EXISTS filters text[] DEFAULT '{}'::text[];

\echo 'Added filters column (text array) to product table'
\echo ''

-- Populate filters with tokenized facet values
\echo 'Populating filters with tokens like "brand:12", "type:7", "color:red"...'
UPDATE product SET filters = ARRAY[
  'brand:' || brand_id::text,
  'type:' || type_id::text,
  'instock:' || in_stock::text,
  'price_range:' ||
    CASE
      WHEN price_cents < 50000 THEN 'low'
      WHEN price_cents < 150000 THEN 'mid'
      ELSE 'high'
    END
];

-- Add color from JSONB attrs if present
UPDATE product SET filters = filters || ARRAY['color:' || (attrs->>'color')]
WHERE attrs ? 'color';

\echo 'Filters populated'
\echo ''

-- Create GIN index on filters array
CREATE INDEX IF NOT EXISTS product_filters_gin ON product USING gin(filters);

\echo 'Created GIN index on filters array'
\echo ''

-- Analyze to update statistics
ANALYZE product;

\echo ''
\echo '========================================='
\echo 'EXAMPLE QUERIES WITH GIN TOKEN ARRAY'
\echo '========================================='
\echo ''

-- Query 1: Single facet containment
\echo 'Query 1: Find products with specific brand (using containment)'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents
FROM product
WHERE filters @> ARRAY['brand:1'];

\echo ''

-- Query 2: Multiple facets (AND logic)
\echo 'Query 2: Multiple facets - brand AND type AND price range'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents
FROM product
WHERE filters @> ARRAY['brand:1', 'type:2', 'price_range:mid']
LIMIT 20;

\echo ''

-- Query 3: Combining with other filters
\echo 'Query 3: Token array filters + numeric range'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents
FROM product
WHERE filters @> ARRAY['brand:1', 'instock:true']
  AND price_cents BETWEEN 100000 AND 200000
LIMIT 20;

\echo ''

-- Comparison: GIN array vs individual indexes
\echo ''
\echo '========================================='
\echo 'COMPARISON: GIN ARRAY VS INDIVIDUAL INDEXES'
\echo '========================================='
\echo ''

\echo 'Method 1: Individual btree indexes with Bitmap AND'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents
FROM product
WHERE brand_id = 1
  AND type_id = 2
  AND in_stock = true
LIMIT 20;

\echo ''

\echo 'Method 2: GIN token array (single index)'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents
FROM product
WHERE filters @> ARRAY['brand:1', 'type:2', 'instock:true']
LIMIT 20;

\echo ''
\echo '========================================='
\echo 'INDEX SIZE COMPARISON'
\echo '========================================='
\echo ''

SELECT
  indexrelname AS index_name,
  pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
  idx_scan,
  idx_tup_read,
  idx_tup_fetch
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND tablename = 'product'
  AND indexrelname IN ('product_brand_idx', 'product_type_idx', 'product_instock_idx', 'product_filters_gin')
ORDER BY pg_relation_size(indexrelid) DESC;

\echo ''
\echo '========================================='
\echo 'WHEN TO USE GIN TOKEN ARRAY'
\echo '========================================='
\echo ''
\echo '✓ GOOD FOR:'
\echo '  - Hundreds of possible equality facets (tags, categories, flags)'
\echo '  - Dynamic facets that change frequently'
\echo '  - Reducing number of indexes (disk space, write overhead)'
\echo '  - Containment queries (@> operator)'
\echo ''
\echo '✗ NOT GOOD FOR:'
\echo '  - Numeric ranges (use typed columns with btree)'
\echo '  - Sorting by facet values'
\echo '  - Very selective single-facet queries (btree faster)'
\echo ''
\echo 'TRADE-OFFS:'
\echo '  - Single GIN index vs many btree indexes'
\echo '  - Slightly slower for very selective queries'
\echo '  - Faster for queries with many facets'
\echo '  - Much less disk space and write overhead'
\echo ''
