-- Fast Faceted Filtering in PostgreSQL - Basic Query Examples
-- Demonstrates common filtering patterns from the blog post

\echo ''
\echo '========================================='
\echo 'BASIC FILTERING EXAMPLES'
\echo '========================================='
\echo ''

-- Example 1: Single brand + price range
\echo '1. Single brand (Apple) with price range ($500-$1500)'
\echo '   Pattern: Single equality + numeric range'
\echo ''

SELECT
  p.id,
  p.name,
  b.name AS brand,
  round(p.price_cents / 100.0, 2) AS price_dollars,
  p.in_stock
FROM product p
JOIN brand b ON p.brand_id = b.id
WHERE p.brand_id = 1  -- Apple
  AND p.price_cents BETWEEN 50000 AND 150000
  AND p.in_stock = true
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''

-- Example 2: Multiple brands + multiple types
\echo '2. Multiple brands (Apple, Dell, HP) + multiple types (Laptop, Tablet)'
\echo '   Pattern: Multiple equality filters (bitmap AND)'
\echo ''

SELECT
  p.id,
  p.name,
  b.name AS brand,
  pt.name AS type,
  round(p.price_cents / 100.0, 2) AS price_dollars,
  p.in_stock
FROM product p
JOIN brand b ON p.brand_id = b.id
JOIN product_type pt ON p.type_id = pt.id
WHERE p.brand_id = ANY(ARRAY[1, 2, 3])  -- Apple, Dell, HP
  AND p.type_id = ANY(ARRAY[1, 3])      -- Laptop, Tablet
  AND p.in_stock = true
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''

-- Example 3: Complex multi-attribute filter
\echo '3. Complex filter: brands + types + price + weight + in_stock'
\echo '   Pattern: Many filters combined via bitmap AND'
\echo ''

SELECT
  p.id,
  p.name,
  b.name AS brand,
  pt.name AS type,
  round(p.price_cents / 100.0, 2) AS price_dollars,
  p.weight_kg,
  p.in_stock
FROM product p
JOIN brand b ON p.brand_id = b.id
JOIN product_type pt ON p.type_id = pt.id
WHERE p.brand_id = ANY(ARRAY[1, 2, 3, 4, 5])
  AND p.type_id = ANY(ARRAY[1, 2])
  AND p.in_stock = true
  AND p.price_cents BETWEEN 10000 AND 50000
  AND p.weight_kg BETWEEN 0.5 AND 5.0
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''
\echo '========================================='
\echo 'JSONB FILTERING EXAMPLES'
\echo '========================================='
\echo ''

-- Example 4: JSONB containment query
\echo '4. JSONB containment: Products with color=Black'
\echo '   Pattern: GIN index for equality on JSONB'
\echo ''

SELECT
  p.id,
  p.name,
  p.attrs->>'color' AS color,
  p.attrs->>'storage_gb' AS storage_gb,
  round(p.price_cents / 100.0, 2) AS price_dollars
FROM product p
WHERE p.attrs @> '{"color": "Black"}'::jsonb
  AND p.in_stock = true
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''

-- Example 5: Generated columns for typed JSONB filtering
\echo '5. Generated columns: Products with 512GB+ storage and 16GB+ RAM'
\echo '   Pattern: Range queries on generated columns from JSONB'
\echo ''

SELECT
  p.id,
  p.name,
  p.color,
  p.storage_gb,
  p.ram_gb,
  round(p.price_cents / 100.0, 2) AS price_dollars
FROM product p
WHERE p.storage_gb >= 512
  AND p.ram_gb >= 16
  AND p.in_stock = true
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''

-- Example 6: Multiple JSONB containment filters
\echo '6. Multiple JSONB filters: Black color + 1024GB storage'
\echo '   Pattern: Combine JSONB equality filters'
\echo ''

SELECT
  p.id,
  p.name,
  p.attrs->>'color' AS color,
  p.attrs->>'storage_gb' AS storage_gb,
  p.attrs->>'ram_gb' AS ram_gb,
  round(p.price_cents / 100.0, 2) AS price_dollars
FROM product p
WHERE p.attrs @> '{"color": "Black", "storage_gb": "1024"}'::jsonb
  AND p.in_stock = true
ORDER BY p.price_cents DESC
LIMIT 10;

\echo ''
\echo '========================================='
\echo 'GIN TOKEN ARRAY FILTERING'
\echo '========================================='
\echo ''

-- Example 7: GIN token array for equality facets
\echo '7. GIN token array: Brand + Type + Color using single array index'
\echo '   Pattern: Efficient equality filtering with one GIN index'
\echo ''

SELECT
  p.id,
  p.name,
  p.filters AS filter_tokens,
  round(p.price_cents / 100.0, 2) AS price_dollars
FROM product p
WHERE p.filters @> ARRAY['brand:1', 'type:1', 'color:Black']
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''
\echo '========================================='
\echo 'EAV ATTRIBUTE FILTERING'
\echo '========================================='
\echo ''

-- Example 8: EAV numeric attribute range
\echo '8. EAV pattern: Products with width between 300-400mm'
\echo '   Pattern: Typed EAV with EXISTS subquery'
\echo ''

SELECT
  p.id,
  p.name,
  round(p.price_cents / 100.0, 2) AS price_dollars,
  pa.num_value AS width_mm
FROM product p
JOIN product_attribute pa ON p.id = pa.product_id
WHERE pa.attribute_key = 'width_mm'
  AND pa.num_value BETWEEN 300 AND 400
  AND p.in_stock = true
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''

-- Example 9: EAV with multiple attributes (EXISTS pattern to avoid fan-out)
\echo '9. EAV pattern: Width 300-400mm AND touch_screen = true'
\echo '   Pattern: Multiple EXISTS to avoid Cartesian product'
\echo ''

SELECT
  p.id,
  p.name,
  round(p.price_cents / 100.0, 2) AS price_dollars
FROM product p
WHERE p.in_stock
  AND EXISTS (
    SELECT 1 FROM product_attribute pa
    WHERE pa.product_id = p.id
      AND pa.attribute_key = 'width_mm'
      AND pa.num_value BETWEEN 300 AND 400
  )
  AND EXISTS (
    SELECT 1 FROM product_attribute pa
    WHERE pa.product_id = p.id
      AND pa.attribute_key = 'touch_screen'
      AND pa.bool_value = true
  )
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''
\echo '========================================='
\echo 'DENORMALIZED DOCUMENT RETRIEVAL'
\echo '========================================='
\echo ''

-- Example 10: Fast retrieval with denormalized doc
\echo '10. Denormalized doc: Filter on indexed columns, return full JSON'
\echo '    Pattern: Filter on typed columns, retrieve from doc (no joins)'
\echo ''

SELECT
  p.id,
  p.doc
FROM product p
WHERE p.brand_id = ANY(ARRAY[1, 2, 3])
  AND p.type_id = 1
  AND p.in_stock
  AND p.price_cents BETWEEN 50000 AND 150000
ORDER BY p.price_cents
LIMIT 5;

\echo ''
\echo '========================================='
\echo 'NULL HANDLING AND EDGE CASES'
\echo '========================================='
\echo ''

-- Example 11: Handle NULL weight values
\echo '11. NULL handling: Products with weight NULL or < 2kg'
\echo '    Pattern: Handle optional attributes gracefully'
\echo ''

SELECT
  p.id,
  p.name,
  p.weight_kg,
  round(p.price_cents / 100.0, 2) AS price_dollars
FROM product p
WHERE p.in_stock
  AND (p.weight_kg IS NULL OR p.weight_kg < 2.0)
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''

-- Example 12: Optional filter parameters
\echo '12. Optional filters: Allow NULL to mean "any value"'
\echo '    Pattern: Flexible API filters'
\echo ''

-- Simulating optional price range (NULL = no filter)
WITH filter_params AS (
  SELECT
    50000::int AS min_price,    -- Set to NULL to skip min
    NULL::int AS max_price,     -- NULL = no max limit
    true AS require_in_stock
)
SELECT
  p.id,
  p.name,
  round(p.price_cents / 100.0, 2) AS price_dollars,
  p.in_stock
FROM product p, filter_params f
WHERE (f.min_price IS NULL OR p.price_cents >= f.min_price)
  AND (f.max_price IS NULL OR p.price_cents <= f.max_price)
  AND (NOT f.require_in_stock OR p.in_stock = true)
ORDER BY p.price_cents ASC
LIMIT 10;

\echo ''
\echo '========================================='
\echo 'PREPARED STATEMENT PATTERN'
\echo '========================================='
\echo ''

-- Example 13: Prepared statement for repeated execution
\echo '13. Prepared statement: Optimize repeated filter queries'
\echo '    Pattern: Save planning overhead'
\echo ''

-- Prepare the statement (run once)
PREPARE faceted_search (int[], int[], boolean, int, int, numeric, numeric, int) AS
SELECT
  p.id,
  p.name,
  round(p.price_cents / 100.0, 2) AS price_dollars,
  p.weight_kg
FROM product p
WHERE p.brand_id = ANY($1::int[])
  AND p.type_id = ANY($2::int[])
  AND p.in_stock = $3::boolean
  AND p.price_cents BETWEEN $4::int AND $5::int
  AND p.weight_kg BETWEEN $6::numeric AND $7::numeric
ORDER BY p.price_cents ASC
LIMIT $8::int;

-- Execute multiple times with different parameters
\echo 'Execution 1: Brands [1,2], Types [1,3], $100-$500, 0.5-5kg'
EXECUTE faceted_search(
  ARRAY[1,2],      -- brand_ids
  ARRAY[1,3],      -- type_ids
  true,            -- in_stock
  10000, 50000,    -- price range (cents)
  0.5, 5.0,        -- weight range (kg)
  5                -- limit
);

\echo ''
\echo 'Execution 2: Brands [3,4,5], Types [2], $200-$1000, 1-10kg'
EXECUTE faceted_search(
  ARRAY[3,4,5],
  ARRAY[2],
  true,
  20000, 100000,
  1.0, 10.0,
  5
);

-- Clean up prepared statement
DEALLOCATE faceted_search;

\echo ''
\echo '========================================='
\echo 'Next: Run 04-performance-tests.sql for EXPLAIN analysis'
\echo '========================================='
