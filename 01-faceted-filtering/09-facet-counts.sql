-- Fast Faceted Filtering - Facet Counts
-- Computing available filter options and counts for UI

\echo ''
\echo '========================================='
\echo 'FACET COUNT PATTERNS FOR UI'
\echo '========================================='
\echo ''

-- Pattern 1: Simple Facet Counts (No Active Filters)
\echo '1. Basic Facet Counts: Show all brands with product counts'
\echo ''

SELECT
  b.id AS brand_id,
  b.name AS brand_name,
  count(p.id) AS product_count,
  count(*) FILTER (WHERE p.in_stock) AS in_stock_count,
  min(p.price_cents) / 100.0 AS min_price,
  max(p.price_cents) / 100.0 AS max_price
FROM brand b
LEFT JOIN product p ON p.brand_id = b.id
GROUP BY b.id, b.name
ORDER BY product_count DESC;

\echo ''

-- Pattern 2: Filtered Facet Counts
\echo '2. Facet Counts WITH Active Filters'
\echo '   Scenario: User filtered by type=Laptop, show brand counts'
\echo ''

WITH filtered_products AS (
  SELECT id, brand_id, type_id, price_cents, in_stock
  FROM product
  WHERE type_id = 1  -- Laptop
    AND in_stock = true
    AND price_cents BETWEEN 10000 AND 200000
)
SELECT
  b.id AS brand_id,
  b.name AS brand_name,
  count(fp.id) AS available_products
FROM brand b
JOIN filtered_products fp ON fp.brand_id = b.id
GROUP BY b.id, b.name
HAVING count(fp.id) > 0
ORDER BY available_products DESC
LIMIT 20;

\echo ''

-- Pattern 3: Multi-Facet Counts in One Query
\echo '3. Multiple Facet Counts at Once (Brands + Types)'
\echo '   More efficient than separate queries'
\echo ''

WITH filtered_products AS (
  SELECT id, brand_id, type_id, price_cents, in_stock
  FROM product
  WHERE in_stock = true
    AND price_cents BETWEEN 10000 AND 150000
)
SELECT
  'brand' AS facet_type,
  b.id::text AS facet_id,
  b.name AS facet_name,
  count(fp.id) AS product_count
FROM brand b
JOIN filtered_products fp ON fp.brand_id = b.id
GROUP BY b.id, b.name

UNION ALL

SELECT
  'type' AS facet_type,
  pt.id::text AS facet_id,
  pt.name AS facet_name,
  count(fp.id) AS product_count
FROM product_type pt
JOIN filtered_products fp ON fp.type_id = pt.id
GROUP BY pt.id, pt.name

ORDER BY facet_type, product_count DESC;

\echo ''

-- Pattern 4: Price Range Buckets
\echo '4. Price Range Facets (Buckets)'
\echo '   Show distribution across price ranges'
\echo ''

SELECT
  CASE
    WHEN price_cents < 10000 THEN '$0-100'
    WHEN price_cents < 25000 THEN '$100-250'
    WHEN price_cents < 50000 THEN '$250-500'
    WHEN price_cents < 100000 THEN '$500-1000'
    WHEN price_cents < 200000 THEN '$1000-2000'
    ELSE '$2000+'
  END AS price_range,
  count(*) AS products,
  round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS percentage
FROM product
WHERE in_stock = true
GROUP BY
  CASE
    WHEN price_cents < 10000 THEN '$0-100'
    WHEN price_cents < 25000 THEN '$100-250'
    WHEN price_cents < 50000 THEN '$250-500'
    WHEN price_cents < 100000 THEN '$500-1000'
    WHEN price_cents < 200000 THEN '$1000-2000'
    ELSE '$2000+'
  END
ORDER BY min(price_cents);

\echo ''

-- Pattern 5: Dynamic Attribute Facets (from JSONB)
\echo '5. Dynamic Facets from JSONB Attributes'
\echo '   Count by color (from attrs)'
\echo ''

SELECT
  attrs->>'color' AS color,
  count(*) AS products
FROM product
WHERE in_stock = true
  AND attrs ? 'color'
GROUP BY attrs->>'color'
ORDER BY products DESC;

\echo ''

-- Or using generated columns (faster)
SELECT
  color,
  count(*) AS products
FROM product
WHERE in_stock = true
  AND color IS NOT NULL
GROUP BY color
ORDER BY products DESC;

\echo ''

-- Pattern 6: Precomputed Facet Counts (Materialized View)
\echo '6. Using Precomputed Facet Counts (Fast!)'
\echo '   Query the materialized view instead of computing live'
\echo ''

SELECT
  b.name AS brand,
  pt.name AS type,
  pfc.product_count,
  pfc.in_stock_count,
  round(pfc.min_price / 100.0, 2) AS min_price,
  round(pfc.max_price / 100.0, 2) AS max_price
FROM product_facet_counts pfc
JOIN brand b ON b.id = pfc.brand_id
JOIN product_type pt ON pt.id = pfc.type_id
WHERE pfc.product_count > 100
ORDER BY pfc.product_count DESC
LIMIT 20;

\echo ''
\echo 'Note: Materialized view is pre-computed for speed'
\echo 'Refresh with: REFRESH MATERIALIZED VIEW CONCURRENTLY product_facet_counts;'
\echo ''

-- Pattern 7: Hierarchical Facets (Nested Counts)
\echo '7. Hierarchical Facets: Type -> Brand'
\echo '   Nested grouping for drill-down UI'
\echo ''

SELECT
  pt.name AS product_type,
  b.name AS brand,
  count(p.id) AS products,
  min(p.price_cents) / 100.0 AS min_price,
  max(p.price_cents) / 100.0 AS max_price
FROM product p
JOIN brand b ON p.brand_id = b.id
JOIN product_type pt ON p.type_id = pt.id
WHERE p.in_stock = true
GROUP BY GROUPING SETS (
  (pt.id, pt.name, b.id, b.name),  -- Type + Brand
  (pt.id, pt.name)                 -- Type only
)
ORDER BY pt.name, brand NULLS FIRST;

\echo ''

-- Pattern 8: JSON API Response Format
\echo '8. Facet Counts as JSON (for API responses)'
\echo '   Return counts in JSON format'
\echo ''

SELECT jsonb_build_object(
  'brands', (
    SELECT jsonb_agg(
      jsonb_build_object(
        'id', b.id,
        'name', b.name,
        'count', count(p.id)
      )
      ORDER BY count(p.id) DESC
    )
    FROM brand b
    LEFT JOIN product p ON p.brand_id = b.id AND p.in_stock = true
    GROUP BY b.id, b.name
    HAVING count(p.id) > 0
    LIMIT 10
  ),
  'types', (
    SELECT jsonb_agg(
      jsonb_build_object(
        'id', pt.id,
        'name', pt.name,
        'count', count(p.id)
      )
      ORDER BY count(p.id) DESC
    )
    FROM product_type pt
    LEFT JOIN product p ON p.type_id = pt.id AND p.in_stock = true
    GROUP BY pt.id, pt.name
    HAVING count(p.id) > 0
  ),
  'price_ranges', (
    SELECT jsonb_agg(
      jsonb_build_object(
        'range', price_range,
        'count', product_count
      )
      ORDER BY min_price
    )
    FROM (
      SELECT
        CASE
          WHEN price_cents < 10000 THEN '$0-100'
          WHEN price_cents < 50000 THEN '$100-500'
          WHEN price_cents < 100000 THEN '$500-1000'
          ELSE '$1000+'
        END AS price_range,
        min(price_cents) AS min_price,
        count(*) AS product_count
      FROM product
      WHERE in_stock = true
      GROUP BY 1
    ) sub
  )
) AS facets;

\echo ''

-- Pattern 9: Performance Test: Live vs Precomputed
\echo '9. Performance Comparison: Live Count vs Materialized View'
\echo ''

\timing on

\echo 'Method A: Live aggregation'
SELECT
  brand_id,
  type_id,
  count(*) AS cnt
FROM product
WHERE in_stock = true
GROUP BY brand_id, type_id;

\echo ''

\echo 'Method B: Materialized view (precomputed)'
SELECT
  brand_id,
  type_id,
  product_count AS cnt
FROM product_facet_counts;

\timing off

\echo ''

-- Pattern 10: Incremental Facet Updates (Trigger Pattern)
\echo '10. Incremental Updates to Facet Table'
\echo '    Alternative to materialized views for real-time counts'
\echo ''

-- Create a regular table for facet counts (instead of mat view)
DROP TABLE IF EXISTS product_facet_counts_table;
CREATE TABLE product_facet_counts_table AS
SELECT
  brand_id,
  type_id,
  count(*) AS product_count,
  count(*) FILTER (WHERE in_stock) AS in_stock_count,
  min(price_cents) AS min_price,
  max(price_cents) AS max_price
FROM product
GROUP BY brand_id, type_id;

CREATE UNIQUE INDEX ON product_facet_counts_table(brand_id, type_id);

\echo 'Created facet counts table'
\echo ''

-- Trigger function to maintain counts
CREATE OR REPLACE FUNCTION update_facet_counts()
RETURNS TRIGGER AS $$
BEGIN
  -- Handle INSERT
  IF TG_OP = 'INSERT' THEN
    INSERT INTO product_facet_counts_table (brand_id, type_id, product_count, in_stock_count, min_price, max_price)
    VALUES (NEW.brand_id, NEW.type_id, 1,
            CASE WHEN NEW.in_stock THEN 1 ELSE 0 END,
            NEW.price_cents, NEW.price_cents)
    ON CONFLICT (brand_id, type_id) DO UPDATE
    SET product_count = product_facet_counts_table.product_count + 1,
        in_stock_count = product_facet_counts_table.in_stock_count +
                         CASE WHEN NEW.in_stock THEN 1 ELSE 0 END,
        min_price = LEAST(product_facet_counts_table.min_price, NEW.price_cents),
        max_price = GREATEST(product_facet_counts_table.max_price, NEW.price_cents);
  END IF;

  -- Handle DELETE (omitted for brevity - would decrement counts)
  -- Handle UPDATE (omitted for brevity - would adjust counts)

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

\echo 'Created trigger function (simplified - INSERT only)'
\echo ''

-- Cleanup
DROP TABLE IF EXISTS product_facet_counts_table CASCADE;
DROP FUNCTION IF EXISTS update_facet_counts() CASCADE;

\echo ''
\echo '========================================='
\echo 'FACET COUNT RECOMMENDATIONS'
\echo '========================================='
\echo ''
\echo 'For small datasets (< 100K products):'
\echo '  - Compute facet counts live'
\echo '  - Use CTEs to filter once, count multiple facets'
\echo ''
\echo 'For medium datasets (100K - 1M products):'
\echo '  - Materialized view with periodic refresh'
\echo '  - REFRESH MATERIALIZED VIEW CONCURRENTLY (non-blocking)'
\echo ''
\echo 'For large datasets (> 1M products):'
\echo '  - Separate facet count table with triggers'
\echo '  - Or background job to update incrementally'
\echo '  - Consider approximate counts (HyperLogLog) if exact not needed'
\echo ''
\echo 'For real-time requirements:'
\echo '  - Cache in Redis/Memcached with TTL'
\echo '  - Combine cached global counts + live delta'
\echo ''

\echo ''
\echo '========================================='
\echo 'Facet counts complete!'
\echo 'Next: 10-monitoring.sql'
\echo '========================================='
