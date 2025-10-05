-- Fast Faceted Filtering in PostgreSQL - Table Partitioning
-- Using partitioning to improve query performance on large datasets

\echo ''
\echo '========================================='
\echo 'TABLE PARTITIONING FOR FACETED FILTERING'
\echo '========================================='
\echo ''

\echo 'Partitioning helps when you have natural data segments that users'
\echo 'filter by frequently (market/region, status, time periods).'
\echo ''

-- Create partitioned table by market
DROP TABLE IF EXISTS product_partitioned CASCADE;

CREATE TABLE product_partitioned (
  id            bigserial,
  market_id     int NOT NULL,  -- partition key
  brand_id      int NOT NULL,
  type_id       int NOT NULL,
  name          text NOT NULL,
  sku           text NOT NULL,
  price_cents   int NOT NULL,
  weight_kg     numeric(10,2),
  in_stock      boolean NOT NULL DEFAULT false,
  attrs         jsonb DEFAULT '{}'::jsonb,
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (id, market_id)  -- must include partition key
) PARTITION BY LIST (market_id);

\echo 'Created partitioned table with market_id as partition key'
\echo ''

-- Create partitions for different markets
CREATE TABLE product_market_us PARTITION OF product_partitioned
  FOR VALUES IN (1);

CREATE TABLE product_market_eu PARTITION OF product_partitioned
  FOR VALUES IN (2);

CREATE TABLE product_market_asia PARTITION OF product_partitioned
  FOR VALUES IN (3, 4, 5);  -- multiple markets in one partition

\echo 'Created 3 partitions: US, EU, Asia'
\echo ''

-- Create indexes on partitioned table (automatically on each partition)
CREATE INDEX ON product_partitioned(brand_id);
CREATE INDEX ON product_partitioned(type_id);
CREATE INDEX ON product_partitioned(price_cents);
CREATE INDEX ON product_partitioned(in_stock);

\echo 'Created indexes on partitioned table (applied to all partitions)'
\echo ''

-- Insert sample data into partitions
INSERT INTO product_partitioned (market_id, brand_id, type_id, name, sku, price_cents, weight_kg, in_stock)
SELECT
  (id % 3) + 1 AS market_id,  -- Distribute across markets 1,2,3
  brand_id,
  type_id,
  name,
  sku,
  price_cents,
  weight_kg,
  in_stock
FROM product
LIMIT 30000;  -- 30K rows distributed across 3 partitions

ANALYZE product_partitioned;

\echo 'Inserted 30K rows distributed across partitions'
\echo ''

\echo ''
\echo '========================================='
\echo 'PARTITION PRUNING DEMONSTRATION'
\echo '========================================='
\echo ''

\echo 'Query WITH partition key (market_id) - only scans one partition'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents
FROM product_partitioned
WHERE market_id = 1
  AND brand_id = 1
  AND price_cents BETWEEN 10000 AND 50000
LIMIT 20;

\echo ''
\echo 'Notice: "Partitions pruned: 2" - only scanned product_market_us'
\echo ''

\echo 'Query WITHOUT partition key - scans ALL partitions (slower)'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents
FROM product_partitioned
WHERE brand_id = 1
  AND price_cents BETWEEN 10000 AND 50000
LIMIT 20;

\echo ''
\echo 'Notice: Scans all 3 partitions (Append plan with multiple scans)'
\echo ''

\echo ''
\echo '========================================='
\echo 'RANGE PARTITIONING FOR TIME-SERIES DATA'
\echo '========================================='
\echo ''

DROP TABLE IF EXISTS product_by_date CASCADE;

CREATE TABLE product_by_date (
  LIKE product INCLUDING ALL,
  created_at timestamptz NOT NULL DEFAULT now()
) PARTITION BY RANGE (created_at);

\echo 'Created range-partitioned table by created_at'
\echo ''

-- Create partitions for different time periods
CREATE TABLE product_2024_q1 PARTITION OF product_by_date
  FOR VALUES FROM ('2024-01-01') TO ('2024-04-01');

CREATE TABLE product_2024_q2 PARTITION OF product_by_date
  FOR VALUES FROM ('2024-04-01') TO ('2024-07-01');

CREATE TABLE product_2024_q3 PARTITION OF product_by_date
  FOR VALUES FROM ('2024-07-01') TO ('2024-10-01');

CREATE TABLE product_2024_q4 PARTITION OF product_by_date
  FOR VALUES FROM ('2024-10-01') TO ('2025-01-01');

CREATE TABLE product_current PARTITION OF product_by_date
  FOR VALUES FROM ('2025-01-01') TO (MAXVALUE);

\echo 'Created 5 quarterly partitions'
\echo ''

-- Different index strategies per partition
CREATE INDEX ON product_2024_q1 USING brin(price_cents);  -- Historical: BRIN
CREATE INDEX ON product_2024_q2 USING brin(price_cents);
CREATE INDEX ON product_2024_q3 USING brin(price_cents);
CREATE INDEX ON product_2024_q4 USING brin(price_cents);
CREATE INDEX ON product_current(price_cents);              -- Current: btree

\echo 'Created indexes: BRIN for historical partitions, btree for current'
\echo ''

-- Insert sample data with timestamps
INSERT INTO product_by_date (brand_id, type_id, name, sku, price_cents, weight_kg, in_stock, created_at)
SELECT
  brand_id,
  type_id,
  name,
  sku,
  price_cents,
  weight_kg,
  in_stock,
  NOW() - (random() * interval '365 days') AS created_at
FROM product
LIMIT 20000;

ANALYZE product_by_date;

\echo 'Inserted 20K rows with random timestamps across 2024-2025'
\echo ''

\echo 'Query with date range - partition pruning in action'
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, price_cents, created_at
FROM product_by_date
WHERE created_at >= '2024-07-01'
  AND created_at < '2024-10-01'
  AND price_cents BETWEEN 10000 AND 50000
LIMIT 20;

\echo ''
\echo '========================================='
\echo 'PARTITION INFORMATION'
\echo '========================================='
\echo ''

SELECT
  schemaname,
  tablename,
  pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS size
FROM pg_tables
WHERE tablename LIKE 'product_market_%' OR tablename LIKE 'product_2024_%' OR tablename = 'product_current'
ORDER BY tablename;

\echo ''
\echo 'Partition tree for product_partitioned:'
SELECT * FROM pg_partition_tree('product_partitioned');

\echo ''
\echo 'Partition tree for product_by_date:'
SELECT * FROM pg_partition_tree('product_by_date');

\echo ''
\echo '========================================='
\echo 'PARTITION PRUNING VERIFICATION'
\echo '========================================='
\echo ''

-- Query analyzer to see if partition pruning worked
\echo 'Check EXPLAIN output for these indicators:'
\echo '  - "Partitions pruned: N" - number of partitions skipped'
\echo '  - "Selected Partitions: N" - number of partitions scanned'
\echo '  - Single partition scan vs Append (multiple partitions)'
\echo ''

\echo '========================================='
\echo 'WHEN TO USE PARTITIONING'
\echo '========================================='
\echo ''
\echo '✓ GOOD PARTITION KEYS:'
\echo '  - Market/region (users rarely search across markets)'
\echo '  - Time periods (recent vs historical data)'
\echo '  - Status (active vs archived)'
\echo '  - Tenant ID in multi-tenant systems'
\echo ''
\echo '✗ BAD PARTITION KEYS:'
\echo '  - Brand or type (users often filter across these)'
\echo '  - Price ranges (arbitrary, changes over time)'
\echo '  - Any column that changes frequently'
\echo ''
\echo 'BENEFITS:'
\echo '  - Faster queries with partition pruning (scan less data)'
\echo '  - Easier data lifecycle management (drop old partitions)'
\echo '  - Better vacuum/analyze performance (per partition)'
\echo '  - Can use different index strategies per partition'
\echo ''
\echo 'TRADE-OFFS:'
\echo '  - Adds complexity (more objects to manage)'
\echo '  - Query planning overhead'
\echo '  - Only worth it if pruning reduces scanned data by >50%'
\echo '  - Queries without partition key scan all partitions'
\echo ''
\echo 'RULE OF THUMB:'
\echo '  - Table > 10M rows'
\echo '  - 80%+ of queries include partition key'
\echo '  - Natural data segments (time, geography, tenant)'
\echo '  - Partition count: 10-100 (not 1000s)'
\echo ''
