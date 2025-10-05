-- Fast Faceted Filtering - Performance Monitoring
-- Production monitoring queries for faceted filtering systems

\echo ''
\echo '========================================='
\echo 'PERFORMANCE MONITORING & TROUBLESHOOTING'
\echo '========================================='
\echo ''

-- Monitoring 1: Slow Queries from pg_stat_statements
\echo '1. Find Slow Filter Queries'
\echo '   Requires: pg_stat_statements extension'
\echo ''

SELECT
  substring(query, 1, 100) AS query_snippet,
  calls,
  round(total_exec_time::numeric, 2) AS total_time_ms,
  round(mean_exec_time::numeric, 2) AS mean_time_ms,
  round(stddev_exec_time::numeric, 2) AS stddev_time_ms,
  round((100 * total_exec_time / sum(total_exec_time) OVER ())::numeric, 2) AS pct_total
FROM pg_stat_statements
WHERE query LIKE '%product%'
  AND query LIKE '%WHERE%'
  AND query NOT LIKE '%pg_stat_statements%'
ORDER BY mean_exec_time DESC
LIMIT 20;

\echo ''

-- Monitoring 2: Index Usage Statistics
\echo '2. Index Usage and Effectiveness'
\echo '   Shows which indexes are actually being used'
\echo ''

SELECT
  schemaname,
  tablename,
  indexrelname,
  idx_scan AS scans,
  idx_tup_read AS tuples_read,
  idx_tup_fetch AS tuples_fetched,
  pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
  CASE
    WHEN idx_scan = 0 THEN 'UNUSED'
    WHEN idx_scan < 100 THEN 'Low usage'
    WHEN idx_scan < 1000 THEN 'Medium usage'
    ELSE 'High usage'
  END AS usage_category
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND tablename IN ('product', 'product_attribute')
ORDER BY idx_scan DESC;

\echo ''

-- Monitoring 3: Table and Index Sizes
\echo '3. Storage Usage'
\echo '   Monitor disk space used by tables and indexes'
\echo ''

SELECT
  schemaname,
  tablename,
  pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS total_size,
  pg_size_pretty(pg_relation_size(schemaname||'.'||tablename)) AS table_size,
  pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename) -
                 pg_relation_size(schemaname||'.'||tablename)) AS indexes_size,
  round(100.0 * (pg_total_relation_size(schemaname||'.'||tablename) -
                 pg_relation_size(schemaname||'.'||tablename)) /
        NULLIF(pg_total_relation_size(schemaname||'.'||tablename), 0), 1) AS index_pct
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename IN ('product', 'brand', 'product_type', 'product_attribute')
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;

\echo ''

-- Monitoring 4: Table Bloat and Dead Tuples
\echo '4. Table Bloat Detection'
\echo '   Check for excessive dead tuples needing VACUUM'
\echo ''

SELECT
  schemaname,
  tablename,
  n_live_tup AS live_tuples,
  n_dead_tup AS dead_tuples,
  round(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 2) AS dead_pct,
  last_vacuum,
  last_autovacuum,
  last_analyze,
  last_autoanalyze,
  CASE
    WHEN n_dead_tup > n_live_tup * 0.20 THEN 'NEEDS VACUUM'
    WHEN n_dead_tup > n_live_tup * 0.10 THEN 'Consider vacuum'
    ELSE 'OK'
  END AS vacuum_recommendation
FROM pg_stat_user_tables
WHERE schemaname = 'public'
  AND tablename IN ('product', 'product_attribute')
ORDER BY dead_pct DESC;

\echo ''

-- Monitoring 5: Cache Hit Ratios
\echo '5. Buffer Cache Hit Ratios'
\echo '   High ratios (>95%) indicate good caching'
\echo ''

SELECT
  'Overall' AS scope,
  sum(heap_blks_read) AS heap_read,
  sum(heap_blks_hit) AS heap_hit,
  round(100.0 * sum(heap_blks_hit) /
    NULLIF(sum(heap_blks_hit) + sum(heap_blks_read), 0), 2) AS heap_hit_ratio,
  sum(idx_blks_read) AS idx_read,
  sum(idx_blks_hit) AS idx_hit,
  round(100.0 * sum(idx_blks_hit) /
    NULLIF(sum(idx_blks_hit) + sum(idx_blks_read), 0), 2) AS idx_hit_ratio
FROM pg_statio_user_tables
WHERE schemaname = 'public'

UNION ALL

SELECT
  relname,
  heap_blks_read,
  heap_blks_hit,
  round(100.0 * heap_blks_hit /
    NULLIF(heap_blks_hit + heap_blks_read, 0), 2),
  idx_blks_read,
  idx_blks_hit,
  round(100.0 * idx_blks_hit /
    NULLIF(idx_blks_hit + idx_blks_read, 0), 2)
FROM pg_statio_user_tables
WHERE schemaname = 'public'
  AND relname IN ('product', 'product_attribute')

ORDER BY 1;

\echo ''
\echo 'Note: Hit ratio < 90% may indicate insufficient shared_buffers'
\echo ''

-- Monitoring 6: Query Planner Statistics
\echo '6. Statistics Freshness'
\echo '   Outdated statistics cause poor query plans'
\echo ''

SELECT
  schemaname,
  tablename,
  n_live_tup,
  n_mod_since_analyze,
  last_analyze,
  last_autoanalyze,
  CASE
    WHEN last_analyze IS NULL AND last_autoanalyze IS NULL THEN 'NEVER ANALYZED'
    WHEN n_mod_since_analyze > n_live_tup * 0.20 THEN 'NEEDS ANALYZE'
    WHEN n_mod_since_analyze > n_live_tup * 0.10 THEN 'Consider analyze'
    ELSE 'OK'
  END AS analyze_recommendation
FROM pg_stat_user_tables
WHERE schemaname = 'public'
  AND tablename IN ('product', 'brand', 'product_type', 'product_attribute')
ORDER BY n_mod_since_analyze DESC;

\echo ''

-- Monitoring 7: Lock Contention
\echo '7. Lock Contention (Currently Held Locks)'
\echo '   Heavy lock contention can slow down writes'
\echo ''

SELECT
  pl.pid,
  pa.usename,
  pa.application_name,
  pl.locktype,
  pl.relation::regclass AS relation,
  pl.mode,
  pl.granted,
  pa.state,
  pa.query_start,
  now() - pa.query_start AS duration
FROM pg_locks pl
LEFT JOIN pg_stat_activity pa ON pl.pid = pa.pid
WHERE pl.relation IN (
    'product'::regclass,
    'product_attribute'::regclass
  )
ORDER BY pa.query_start;

\echo ''

-- Monitoring 8: Sequential Scans (Potential Missing Indexes)
\echo '8. Tables with Excessive Sequential Scans'
\echo '   High seq_scan count may indicate missing indexes'
\echo ''

SELECT
  schemaname,
  tablename,
  seq_scan,
  seq_tup_read,
  idx_scan,
  n_live_tup,
  round(100.0 * seq_scan / NULLIF(seq_scan + idx_scan, 0), 2) AS seq_scan_pct,
  CASE
    WHEN seq_scan > idx_scan AND n_live_tup > 10000 THEN 'Review for missing indexes'
    WHEN seq_scan > 1000 AND seq_tup_read / NULLIF(seq_scan, 0) > 10000 THEN 'Large sequential scans'
    ELSE 'OK'
  END AS recommendation
FROM pg_stat_user_tables
WHERE schemaname = 'public'
ORDER BY seq_scan DESC
LIMIT 10;

\echo ''

-- Monitoring 9: Index Bloat Estimation
\echo '9. Index Bloat Estimation'
\echo '   Bloated indexes waste space and slow queries'
\echo ''

SELECT
  schemaname,
  tablename,
  indexrelname,
  pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
  idx_scan,
  idx_tup_read,
  idx_tup_fetch,
  CASE
    WHEN idx_scan = 0 THEN 'Consider dropping (unused)'
    WHEN pg_relation_size(indexrelid) > 100 * 1024 * 1024 AND idx_scan < 100 THEN 'Rarely used but large'
    ELSE 'OK'
  END AS recommendation
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND tablename IN ('product', 'product_attribute')
ORDER BY pg_relation_size(indexrelid) DESC;

\echo ''

-- Monitoring 10: Active Long-Running Queries
\echo '10. Long-Running Queries (> 1 minute)'
\echo '    May indicate problem queries or lock contention'
\echo ''

SELECT
  pid,
  usename,
  application_name,
  client_addr,
  state,
  query_start,
  now() - query_start AS duration,
  wait_event_type,
  wait_event,
  substring(query, 1, 100) AS query_snippet
FROM pg_stat_activity
WHERE (now() - query_start) > interval '1 minute'
  AND state != 'idle'
  AND query NOT LIKE '%pg_stat_activity%'
ORDER BY duration DESC;

\echo ''

-- Troubleshooting Guide
\echo ''
\echo '========================================='
\echo 'TROUBLESHOOTING GUIDE'
\echo '========================================='
\echo ''

-- Problem 1: Suddenly Slow Queries
\echo 'PROBLEM: Queries suddenly slow after working fine'
\echo ''
\echo 'Diagnosis:'

SELECT
  'Statistics freshness' AS check_name,
  CASE
    WHEN max(n_mod_since_analyze) > max(n_live_tup) * 0.20 THEN 'STALE - Run ANALYZE'
    ELSE 'OK'
  END AS status
FROM pg_stat_user_tables
WHERE tablename = 'product'

UNION ALL

SELECT
  'Dead tuples',
  CASE
    WHEN max(n_dead_tup::numeric / NULLIF(n_live_tup, 0)) > 0.20 THEN 'HIGH - Run VACUUM'
    ELSE 'OK'
  END
FROM pg_stat_user_tables
WHERE tablename = 'product'

UNION ALL

SELECT
  'Cache hit ratio',
  CASE
    WHEN (sum(heap_blks_hit)::numeric / NULLIF(sum(heap_blks_hit) + sum(heap_blks_read), 0)) < 0.90
      THEN 'LOW - Consider increasing shared_buffers'
    ELSE 'OK'
  END
FROM pg_statio_user_tables
WHERE tablename = 'product';

\echo ''
\echo 'Fix: Run these commands if issues detected:'
\echo '  VACUUM ANALYZE product;'
\echo '  VACUUM ANALYZE product_attribute;'
\echo ''

-- Problem 2: Index Not Being Used
\echo ''
\echo 'PROBLEM: Index exists but not being used'
\echo ''
\echo 'Common causes:'
\echo '  1. Type mismatch (e.g., WHERE brand_id::text = ...)'
\echo '  2. Function on column (e.g., WHERE lower(name) = ...)'
\echo '  3. Low selectivity (Postgres prefers seq scan if >10% of rows match)'
\echo '  4. Stale statistics (planner has wrong row estimates)'
\echo ''
\echo 'Diagnosis:'
\echo '  Run EXPLAIN (ANALYZE, BUFFERS) on your query'
\echo '  Check for "Seq Scan" when you expect "Index Scan"'
\echo '  Look at row estimate vs actual rows'
\echo ''
\echo 'Fix:'
\echo '  1. Remove type casts/functions from WHERE clause'
\echo '  2. Create expression index if function needed'
\echo '  3. Use partial index for low-selectivity filters'
\echo '  4. Run ANALYZE to update statistics'
\echo ''

-- Problem 3: Memory Errors
\echo ''
\echo 'PROBLEM: Out of memory with large filter arrays'
\echo ''
\echo 'Solution: Use CTE or temp table instead of huge array'
\echo ''
\echo 'Instead of:'
\echo '  WHERE id = ANY(ARRAY[1,2,3,...100000])'
\echo ''
\echo 'Use:'
\echo '  WITH filter_ids AS ('
\echo '    SELECT unnest(ARRAY[...]) AS id'
\echo '  )'
\echo '  SELECT p.* FROM product p'
\echo '  JOIN filter_ids f ON p.id = f.id'
\echo ''

\echo ''
\echo '========================================='
\echo 'MAINTENANCE COMMANDS'
\echo '========================================='
\echo ''

\echo 'Regular Maintenance Tasks:'
\echo ''
\echo '1. Update statistics (weekly or after bulk changes):'
\echo '   ANALYZE product;'
\echo '   ANALYZE product_attribute;'
\echo ''
\echo '2. Clean up dead tuples (as needed):'
\echo '   VACUUM ANALYZE product;'
\echo ''
\echo '3. Refresh materialized views (hourly/daily):'
\echo '   REFRESH MATERIALIZED VIEW CONCURRENTLY product_facet_counts;'
\echo ''
\echo '4. Reindex if needed (monthly or after heavy updates):'
\echo '   REINDEX INDEX CONCURRENTLY product_price_idx;'
\echo ''
\echo '5. Reset pg_stat_statements (to clear accumulated stats):'
\echo '   SELECT pg_stat_statements_reset();'
\echo ''

\echo ''
\echo '========================================='
\echo 'ALERTS TO SET UP'
\echo '========================================='
\echo ''

\echo 'Recommended monitoring alerts:'
\echo ''
\echo '1. Slow query threshold'
\echo '   Alert if: mean_exec_time > 1000ms for filter queries'
\echo ''
\echo '2. Cache hit ratio'
\echo '   Alert if: cache_hit_ratio < 90%'
\echo ''
\echo '3. Dead tuple ratio'
\echo '   Alert if: dead_tuples / live_tuples > 20%'
\echo ''
\echo '4. Index bloat'
\echo '   Alert if: unused index > 1GB or rarely used index > 500MB'
\echo ''
\echo '5. Statistics staleness'
\echo '   Alert if: last_analyze > 7 days ago'
\echo ''
\echo '6. Long-running queries'
\echo '   Alert if: query running > 5 minutes'
\echo ''

\echo ''
\echo '========================================='
\echo 'Monitoring setup complete!'
\echo 'Use these queries in your production monitoring system'
\echo '========================================='
