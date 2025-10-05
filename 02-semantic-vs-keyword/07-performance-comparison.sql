-- ============================================================================
-- 07-performance-comparison.sql - Benchmarking Search Strategies
-- ============================================================================
-- Compare performance of FTS, vector, and hybrid search approaches
-- ============================================================================

\echo '=== Search Performance Comparison ==='

-- Enable timing
\timing on

-- ============================================================================
-- Benchmark Setup
-- ============================================================================

\echo ''
\echo '--- Warming up caches ---'
SELECT COUNT(*) FROM products;
SELECT COUNT(*) FROM products WHERE search_vector IS NOT NULL;
SELECT COUNT(*) FROM products WHERE embedding IS NOT NULL;

-- ============================================================================
-- FTS Performance
-- ============================================================================

\echo ''
\echo '--- FTS Query Performance ---'
\echo 'Query 1: Simple keyword search'
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT name, ts_rank(search_vector, query) AS rank
FROM products,
     plainto_tsquery('english', 'laptop') AS query
WHERE search_vector @@ query
ORDER BY rank DESC
LIMIT 20;

\echo ''
\echo 'Query 2: Multi-keyword search with filters'
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT p.name, ts_rank(p.search_vector, query) AS rank
FROM products p,
     plainto_tsquery('english', 'gaming laptop performance') AS query
WHERE p.search_vector @@ query
  AND p.price_cents < 300000
  AND p.in_stock = true
ORDER BY rank DESC
LIMIT 20;

-- ============================================================================
-- Vector Search Performance
-- ============================================================================

\echo ''
\echo '--- Vector Search Performance ---'
\echo 'Query 1: Cosine similarity (sequential scan for small dataset)'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT p.name, p.embedding <=> qe.embedding AS distance
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
ORDER BY distance
LIMIT 20;

\echo ''
\echo 'Query 2: Vector search with filters'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT p.name, p.embedding <=> qe.embedding AS distance
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.price_cents < 300000
  AND p.in_stock = true
ORDER BY distance
LIMIT 20;

-- ============================================================================
-- Hybrid Search Performance
-- ============================================================================

\echo ''
\echo '--- Hybrid Search Performance ---'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT * FROM hybrid_search_rrf(
    'laptop programming developer',
    (SELECT embedding FROM query_embedding),
    60,
    20
);

-- ============================================================================
-- Performance Summary Table
-- ============================================================================

\echo ''
\echo '--- Performance Summary ---'
\echo 'Run each query 10 times and average the results'

DO $$
DECLARE
    i INTEGER;
    fts_start TIMESTAMP;
    fts_total INTERVAL := '0 seconds';
    vector_start TIMESTAMP;
    vector_total INTERVAL := '0 seconds';
    hybrid_start TIMESTAMP;
    hybrid_total INTERVAL := '0 seconds';
    dummy_count INTEGER;
BEGIN
    -- Warm up
    SELECT COUNT(*) INTO dummy_count FROM products WHERE search_vector @@ plainto_tsquery('english', 'laptop');

    -- FTS benchmark
    FOR i IN 1..10 LOOP
        fts_start := clock_timestamp();
        SELECT COUNT(*) INTO dummy_count
        FROM products
        WHERE search_vector @@ plainto_tsquery('english', 'laptop programming')
        LIMIT 20;
        fts_total := fts_total + (clock_timestamp() - fts_start);
    END LOOP;

    -- Vector benchmark
    FOR i IN 1..10 LOOP
        vector_start := clock_timestamp();
        WITH qe AS (SELECT embedding FROM products WHERE sku = 'LAPTOP-001')
        SELECT COUNT(*) INTO dummy_count
        FROM products p, qe
        WHERE p.embedding IS NOT NULL
        ORDER BY p.embedding <=> qe.embedding
        LIMIT 20;
        vector_total := vector_total + (clock_timestamp() - vector_start);
    END LOOP;

    -- Hybrid benchmark
    FOR i IN 1..10 LOOP
        hybrid_start := clock_timestamp();
        WITH qe AS (SELECT embedding FROM products WHERE sku = 'LAPTOP-001')
        SELECT COUNT(*) INTO dummy_count
        FROM hybrid_search_rrf('laptop programming', (SELECT * FROM qe), 60, 20);
        hybrid_total := hybrid_total + (clock_timestamp() - hybrid_start);
    END LOOP;

    -- Results
    RAISE NOTICE '';
    RAISE NOTICE 'Average query times (10 iterations):';
    RAISE NOTICE '  FTS:     % ms', ROUND(EXTRACT(epoch FROM fts_total / 10) * 1000, 2);
    RAISE NOTICE '  Vector:  % ms', ROUND(EXTRACT(epoch FROM vector_total / 10) * 1000, 2);
    RAISE NOTICE '  Hybrid:  % ms', ROUND(EXTRACT(epoch FROM hybrid_total / 10) * 1000, 2);
END $$;

-- ============================================================================
-- Index Usage Statistics
-- ============================================================================

\echo ''
\echo '--- Index Usage Statistics ---'
SELECT
    schemaname,
    tablename,
    indexname,
    idx_scan AS scans,
    idx_tup_read AS tuples_read,
    idx_tup_fetch AS tuples_fetched,
    pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes
WHERE tablename = 'products'
ORDER BY idx_scan DESC;

-- ============================================================================
-- Query Statistics from pg_stat_statements
-- ============================================================================

\echo ''
\echo '--- Top queries by total time ---'
SELECT
    SUBSTRING(query, 1, 80) AS query_snippet,
    calls,
    ROUND(total_exec_time::numeric, 2) AS total_ms,
    ROUND(mean_exec_time::numeric, 2) AS avg_ms,
    ROUND((100 * total_exec_time / SUM(total_exec_time) OVER ())::numeric, 2) AS pct_total
FROM pg_stat_statements
WHERE query LIKE '%products%'
  AND query NOT LIKE '%pg_stat_statements%'
ORDER BY total_exec_time DESC
LIMIT 10;

\timing off

\echo ''
\echo '=== Performance Insights ==='
\echo '1. FTS is typically fastest (GIN index scan)'
\echo '2. Vector search without HNSW index uses sequential scan (slower)'
\echo '3. Hybrid combines both but adds RRF computation overhead'
\echo '4. With HNSW index, vector search becomes competitive with FTS'
\echo '5. Filtered queries benefit from bitmap index scans'
\echo ''
\echo 'Recommendations:'
\echo '- Small datasets (<10K): FTS or hybrid without vector index'
\echo '- Large datasets (>100K): Add HNSW index for vector search'
\echo '- High QPS: Use connection pooling and prepared statements'
\echo '- Complex filters: Ensure proper indexes on filter columns'
