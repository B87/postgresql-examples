-- Fast Faceted Filtering in PostgreSQL - Performance Tests
-- EXPLAIN analysis and performance benchmarks

\timing on

\echo ''
\echo '========================================='
\echo 'PERFORMANCE TESTING WITH EXPLAIN ANALYZE'
\echo '========================================='
\echo ''

-- Test 1: Bitmap Index Scan with AND
\echo '========================================='
\echo 'Test 1: Bitmap AND with Multiple Indexes'
\echo 'Expected: Multiple Bitmap Index Scans combined with BitmapAnd'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.name, p.price_cents
FROM product p
WHERE p.brand_id = ANY(ARRAY[1,2,3])
  AND p.type_id = ANY(ARRAY[1,2])
  AND p.in_stock = true
  AND p.price_cents BETWEEN 10000 AND 50000
LIMIT 50;

\echo ''
\echo 'Analysis: Should show BitmapAnd combining 3-4 index scans'
\echo ''

-- Test 2: Single Index Scan (Range)
\echo '========================================='
\echo 'Test 2: Simple Range Query on Price'
\echo 'Expected: Index Scan or Index Only Scan on product_price_idx'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.name, p.price_cents
FROM product p
WHERE p.price_cents BETWEEN 50000 AND 51000
ORDER BY p.price_cents
LIMIT 20;

\echo ''
\echo 'Analysis: Narrow range should use Index Scan'
\echo ''

-- Test 3: Partial Index Usage
\echo '========================================='
\echo 'Test 3: Partial Index on in_stock=true + price'
\echo 'Expected: Uses product_instock_price_idx (partial index)'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.name, p.price_cents
FROM product p
WHERE p.in_stock = true
  AND p.price_cents BETWEEN 20000 AND 80000
ORDER BY p.price_cents
LIMIT 50;

\echo ''
\echo 'Analysis: Should prefer partial index over full index'
\echo ''

-- Test 4: Covering Index (Index-Only Scan)
\echo '========================================='
\echo 'Test 4: Covering Index (No Heap Access)'
\echo 'Expected: Index Only Scan using product_price_covering_idx'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.price_cents, p.brand_id, p.type_id, p.name
FROM product p
WHERE p.price_cents BETWEEN 10000 AND 50000
ORDER BY p.price_cents
LIMIT 100;

\echo ''
\echo 'Analysis: Covering index includes all needed columns (no heap lookups)'
\echo ''

-- Test 5: GIN Index for JSONB Containment
\echo '========================================='
\echo 'Test 5: GIN Index on JSONB Containment'
\echo 'Expected: Bitmap Index Scan on product_attrs_gin'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.name, p.attrs
FROM product p
WHERE p.attrs @> '{"color": "Black", "storage_gb": "512"}'::jsonb
  AND p.in_stock = true
LIMIT 50;

\echo ''
\echo 'Analysis: GIN index for JSONB containment, combined with in_stock filter'
\echo ''

-- Test 6: Generated Column Index
\echo '========================================='
\echo 'Test 6: Generated Column for JSONB Range Query'
\echo 'Expected: Index Scan on product_storage_idx (btree on generated column)'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.name, p.storage_gb, p.ram_gb
FROM product p
WHERE p.storage_gb >= 512
  AND p.ram_gb >= 16
  AND p.in_stock = true
LIMIT 50;

\echo ''
\echo 'Analysis: Typed generated columns enable efficient range queries'
\echo ''

-- Test 7: GIN Array Containment (Token Array)
\echo '========================================='
\echo 'Test 7: GIN Index on Token Array'
\echo 'Expected: Bitmap Index Scan on product_filters_gin'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.name, p.filters
FROM product p
WHERE p.filters @> ARRAY['brand:1', 'type:1', 'instock:true']
LIMIT 50;

\echo ''
\echo 'Analysis: Single GIN index handles multiple equality facets'
\echo ''

-- Test 8: Denormalized Doc Retrieval
\echo '========================================='
\echo 'Test 8: Denormalized Document Pattern'
\echo 'Expected: Fast retrieval on indexed columns, return JSONB doc'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.doc
FROM product p
WHERE p.brand_id = ANY(ARRAY[1,2,3])
  AND p.type_id = 1
  AND p.in_stock = true
  AND p.price_cents BETWEEN 50000 AND 150000
ORDER BY p.price_cents
LIMIT 10;

\echo ''
\echo 'Analysis: Filters use indexes, doc retrieved from heap (no joins)'
\echo ''

-- Test 9: EAV Pattern with EXISTS
\echo '========================================='
\echo 'Test 9: EAV Attribute Filtering with EXISTS'
\echo 'Expected: Semi join using product_attr_num_idx'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT p.id, p.name, p.price_cents
FROM product p
WHERE p.in_stock
  AND EXISTS (
    SELECT 1 FROM product_attribute pa
    WHERE pa.product_id = p.id
      AND pa.attribute_key = 'width_mm'
      AND pa.num_value BETWEEN 300 AND 400
  )
LIMIT 20;

\echo ''
\echo 'Analysis: EXISTS prevents fan-out, uses attribute index'
\echo ''

-- Test 10: Selectivity Comparison (Low vs High)
\echo '========================================='
\echo 'Test 10A: High Selectivity Filter (Few Matches)'
\echo 'Expected: Index Scan preferred'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM product p
WHERE p.price_cents BETWEEN 295000 AND 300000;  -- Very narrow, few matches

\echo ''

\echo '========================================='
\echo 'Test 10B: Low Selectivity Filter (Many Matches)'
\echo 'Expected: May use Sequential Scan if matches >10% of table'
\echo '========================================='
\echo ''

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM product p
WHERE p.price_cents BETWEEN 10000 AND 200000;  -- Wide range, many matches

\echo ''
\echo 'Analysis: Planner chooses Seq Scan when selectivity is low'
\echo ''

-- Benchmark Summary
\echo ''
\echo '========================================='
\echo 'BENCHMARK SUMMARY'
\echo '========================================='
\echo ''

\echo 'Running aggregated performance tests...'
\echo ''

-- Benchmark: Simple filter
\echo 'Benchmark 1: Simple brand + price filter (run 5 times)'
SELECT 'Brand + Price' AS test, count(*) AS results
FROM product
WHERE brand_id = 1
  AND price_cents BETWEEN 50000 AND 150000
  AND in_stock = true;

-- Execute multiple times to see consistency
\o /dev/null
SELECT count(*) FROM product WHERE brand_id = 1 AND price_cents BETWEEN 50000 AND 150000 AND in_stock = true;
SELECT count(*) FROM product WHERE brand_id = 1 AND price_cents BETWEEN 50000 AND 150000 AND in_stock = true;
SELECT count(*) FROM product WHERE brand_id = 1 AND price_cents BETWEEN 50000 AND 150000 AND in_stock = true;
SELECT count(*) FROM product WHERE brand_id = 1 AND price_cents BETWEEN 50000 AND 150000 AND in_stock = true;
\o

\echo ''

-- Benchmark: Complex multi-attribute filter
\echo 'Benchmark 2: Complex filter with 5 conditions'
SELECT 'Multi-Attribute' AS test, count(*) AS results
FROM product
WHERE brand_id = ANY(ARRAY[1,2,3,4,5])
  AND type_id = ANY(ARRAY[1,2])
  AND in_stock = true
  AND price_cents BETWEEN 10000 AND 50000
  AND weight_kg BETWEEN 0.5 AND 5.0;

\echo ''

-- Benchmark: JSONB containment
\echo 'Benchmark 3: JSONB containment query'
SELECT 'JSONB Containment' AS test, count(*) AS results
FROM product
WHERE attrs @> '{"color": "Black"}'::jsonb
  AND in_stock = true;

\echo ''

-- Benchmark: Generated column
\echo 'Benchmark 4: Generated column range query'
SELECT 'Generated Column' AS test, count(*) AS results
FROM product
WHERE storage_gb >= 512
  AND ram_gb >= 16
  AND in_stock = true;

\echo ''

-- Benchmark: GIN token array
\echo 'Benchmark 5: GIN token array'
SELECT 'GIN Token Array' AS test, count(*) AS results
FROM product
WHERE filters @> ARRAY['brand:1', 'type:1'];

\echo ''
\echo '========================================='
\echo 'INDEX USAGE STATISTICS'
\echo '========================================='
\echo ''

-- Show index usage stats
SELECT
  schemaname,
  tablename,
  indexrelname,
  idx_scan,
  idx_tup_read,
  idx_tup_fetch,
  pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND tablename = 'product'
ORDER BY idx_scan DESC;

\echo ''
\echo '========================================='
\echo 'TABLE AND INDEX SIZES'
\echo '========================================='
\echo ''

SELECT
  schemaname,
  tablename,
  pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS total_size,
  pg_size_pretty(pg_relation_size(schemaname||'.'||tablename)) AS table_size,
  pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename) -
                 pg_relation_size(schemaname||'.'||tablename)) AS indexes_size
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename IN ('product', 'product_attribute')
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;

\echo ''
\echo '========================================='
\echo 'BUFFER CACHE HIT RATIO'
\echo '========================================='
\echo ''

SELECT
  'product' AS table_name,
  sum(heap_blks_read) AS heap_read,
  sum(heap_blks_hit) AS heap_hit,
  round(100.0 * sum(heap_blks_hit) /
    NULLIF(sum(heap_blks_hit) + sum(heap_blks_read), 0), 2) AS cache_hit_ratio,
  sum(idx_blks_read) AS idx_read,
  sum(idx_blks_hit) AS idx_hit,
  round(100.0 * sum(idx_blks_hit) /
    NULLIF(sum(idx_blks_hit) + sum(idx_blks_read), 0), 2) AS idx_cache_hit_ratio
FROM pg_statio_user_tables
WHERE relname = 'product';

\echo ''
\echo '========================================='
\echo 'Performance testing complete!'
\echo 'Next: Explore 05-jsonb-patterns.sql and beyond'
\echo '========================================='

\timing off
