# Quick Reference - Faceted Filtering Patterns

## Index Strategies

### Single-Column Indexes (Preferred)

```sql
CREATE INDEX product_brand_idx ON product(brand_id);
CREATE INDEX product_price_idx ON product(price_cents);
CREATE INDEX product_instock_idx ON product(in_stock);
```

✅ Let PostgreSQL combine them with Bitmap AND
✅ More flexible than composite indexes
✅ Works for many filter combinations

### Partial Indexes (High Performance)

```sql
CREATE INDEX product_instock_price_idx ON product(price_cents)
WHERE in_stock = true;
```

✅ Smaller index size
✅ Faster for common query patterns
✅ Use for global predicates

### Covering Indexes (Avoid Heap Lookups)

```sql
CREATE INDEX product_price_covering_idx ON product(price_cents)
INCLUDE (brand_id, type_id, name);
```

✅ Index-only scans
✅ No heap access needed
⚠️ Larger index size

## JSONB Patterns

### ❌ Anti-Pattern: Runtime Casting

```sql
-- SLOW - can't use index efficiently
WHERE (attrs->>'storage_gb')::int >= 512
```

### ✅ Solution 1: Generated Columns

```sql
ALTER TABLE product
  ADD COLUMN storage_gb int
  GENERATED ALWAYS AS ((attrs->>'storage_gb')::int) STORED;

CREATE INDEX ON product(storage_gb);

-- Fast range queries
WHERE storage_gb >= 512
```

### ✅ Solution 2: Expression Index

```sql
CREATE INDEX ON product(((attrs->>'storage_gb')::int));

-- Use exact expression in query
WHERE (attrs->>'storage_gb')::int >= 512
```

### ✅ Solution 3: GIN for Equality

```sql
CREATE INDEX ON product USING gin(attrs jsonb_path_ops);

-- Fast containment queries
WHERE attrs @> '{"color": "Black"}'::jsonb
```

## Query Patterns

### Multiple Filters with Arrays

```sql
SELECT * FROM product
WHERE brand_id = ANY(ARRAY[1,2,3])
  AND type_id = ANY(ARRAY[10,11])
  AND in_stock = true
  AND price_cents BETWEEN 10000 AND 50000
ORDER BY price_cents
LIMIT 50;
```

### NULL Handling

```sql
-- Optional filter
WHERE ($min_price IS NULL OR price_cents >= $min_price)
  AND ($max_price IS NULL OR price_cents <= $max_price)
```

### Prepared Statements

```sql
PREPARE faceted_search (int[], int[], boolean, int, int) AS
SELECT * FROM product
WHERE brand_id = ANY($1)
  AND type_id = ANY($2)
  AND in_stock = $3
  AND price_cents BETWEEN $4 AND $5;

-- Execute many times
EXECUTE faceted_search(ARRAY[1,2], ARRAY[10], true, 10000, 50000);
```

## GIN Token Array Pattern

### Setup

```sql
ALTER TABLE product ADD COLUMN filters text[];
CREATE INDEX ON product USING gin(filters);

-- Populate
UPDATE product
SET filters = ARRAY[
  'brand:' || brand_id::text,
  'type:' || type_id::text,
  'color:' || (attrs->>'color')
];
```

### Query

```sql
SELECT * FROM product
WHERE filters @> ARRAY['brand:1', 'type:10', 'color:Black'];
```

✅ Single index for many equality facets
✅ Fast containment with GIN

## Facet Counts

### Live Computation

```sql
WITH filtered AS (
  SELECT * FROM product
  WHERE in_stock AND price_cents BETWEEN 10000 AND 50000
)
SELECT brand_id, count(*) AS products
FROM filtered
GROUP BY brand_id
ORDER BY products DESC;
```

### Precomputed (Materialized View)

```sql
CREATE MATERIALIZED VIEW product_facet_counts AS
SELECT brand_id, type_id, count(*) AS product_count
FROM product WHERE in_stock
GROUP BY brand_id, type_id;

-- Refresh periodically
REFRESH MATERIALIZED VIEW CONCURRENTLY product_facet_counts;
```

## Performance Tuning

### EXPLAIN Analysis

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM product
WHERE brand_id = ANY(ARRAY[1,2,3])
  AND price_cents BETWEEN 10000 AND 50000;
```

Look for:

* ✅ `Bitmap Index Scan` + `BitmapAnd`
* ✅ `Index Scan` for ranges
* ✅ Low buffer reads
* ⚠️ `Seq Scan` on large tables
* ⚠️ Estimated vs actual row mismatch

### Update Statistics

```sql
ANALYZE product;  -- Update after bulk changes
```

### Vacuum When Needed

```sql
-- Check dead tuples
SELECT n_dead_tup, n_live_tup FROM pg_stat_user_tables
WHERE tablename = 'product';

-- Clean up
VACUUM ANALYZE product;
```

## Common Issues

### Issue: Index Not Used

**Cause:** Type mismatch or low selectivity
**Fix:**

```sql
-- Bad: casting prevents index use
WHERE brand_id::text = '1'

-- Good: match types
WHERE brand_id = 1
```

### Issue: Slow Queries After Working Fine

**Cause:** Stale statistics
**Fix:**

```sql
ANALYZE product;
```

### Issue: High Memory Usage

**Cause:** Huge filter arrays
**Fix:**

```sql
-- Instead of ARRAY[1,2,3,...100000]
WITH filter_ids AS (SELECT unnest($1::int[]) AS id)
SELECT p.* FROM product p
JOIN filter_ids f ON p.id = f.id;
```

## Monitoring

### Check Index Usage

```sql
SELECT indexrelname, idx_scan, idx_tup_read
FROM pg_stat_user_indexes
WHERE tablename = 'product'
ORDER BY idx_scan DESC;
```

### Find Slow Queries

```sql
SELECT query, mean_exec_time
FROM pg_stat_statements
WHERE query LIKE '%product%'
ORDER BY mean_exec_time DESC
LIMIT 10;
```

### Cache Hit Ratio

```sql
SELECT
  sum(heap_blks_hit)::float / nullif(sum(heap_blks_hit) + sum(heap_blks_read), 0) AS cache_ratio
FROM pg_statio_user_tables
WHERE tablename = 'product';
```

Target: > 0.95 (95% cache hit rate)

## Decision Guide

| Pattern | Use When | Don't Use When |
|---------|----------|----------------|
| Single-column indexes | Multiple optional filters | Always filter on same 2-3 columns together |
| Composite index | Always filter by same prefix | Filters vary by query |
| Partial index | Global predicate (e.g., in\_stock) | Condition changes often |
| JSONB + GIN | Equality filters on dynamic attrs | Need range queries on numbers |
| Generated columns | Range queries on JSONB | Attributes change constantly |
| GIN token array | 100+ equality facets | Need range queries |
| Materialized view | Same facet counts queried often | Data changes every second |

## Example Use Cases

* **E-commerce**: Filters by brand, category, price, specs
* **Real estate**: Location, price, bedrooms, sqft
* **Job boards**: Location, salary, experience, remote
* **Documents**: Category, date, status, tags

## References

* Blog Post: https://www.bbarroso.page/blog/postgres-faceted-filtering
* PostgreSQL Indexes: https://www.postgresql.org/docs/current/indexes.html
* JSONB Indexing: https://www.postgresql.org/docs/current/datatype-json.html#JSON-INDEXING
