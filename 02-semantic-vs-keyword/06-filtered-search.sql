-- ============================================================================
-- 06-filtered-search.sql - Combining Search with Faceted Filtering
-- ============================================================================
-- Demonstrates how to combine FTS/semantic search with traditional filters
-- See Post #1 (postgres-faceted-filtering) for deep dive on filtering
-- ============================================================================

\echo '=== Combining Search with Filters ==='

-- ============================================================================
-- FTS + Filters
-- ============================================================================

\echo ''
\echo '--- Example 1: FTS with price and category filters ---'
\echo 'Query: "laptop" under $2000 in Laptops category'

SELECT
    p.name,
    c.name AS category,
    p.price_cents / 100.0 AS price,
    ts_rank(p.search_vector, query) AS rank
FROM products p
JOIN categories c ON p.category_id = c.id,
     plainto_tsquery('english', 'laptop') AS query
WHERE p.search_vector @@ query
  AND p.category_id = (SELECT id FROM categories WHERE slug = 'laptops')
  AND p.price_cents < 200000
  AND p.in_stock = true
ORDER BY rank DESC, p.price_cents
LIMIT 10;

-- ============================================================================
-- Vector Search + Filters
-- ============================================================================

\echo ''
\echo '--- Example 2: Semantic search with filters ---'
\echo 'Find similar products to LAPTOP-001, under $3000, in stock'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
SELECT
    p.name,
    b.name AS brand,
    p.price_cents / 100.0 AS price,
    ROUND((1 - (p.embedding <=> qe.embedding))::numeric, 3) AS similarity
FROM products p
JOIN brands b ON p.brand_id = b.id
CROSS JOIN query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'LAPTOP-001'
  AND p.price_cents < 300000
  AND p.in_stock = true
ORDER BY p.embedding <=> qe.embedding
LIMIT 10;

-- ============================================================================
-- Hybrid Search + Filters
-- ============================================================================

\echo ''
\echo '--- Example 3: Hybrid RRF search with filters ---'

CREATE OR REPLACE FUNCTION hybrid_search_filtered(
    search_query TEXT,
    query_embedding vector(1536),
    category_slug TEXT DEFAULT NULL,
    brand_ids INTEGER[] DEFAULT NULL,
    min_price_cents INTEGER DEFAULT 0,
    max_price_cents INTEGER DEFAULT 999999999,
    in_stock_only BOOLEAN DEFAULT true,
    k INTEGER DEFAULT 60,
    max_results INTEGER DEFAULT 20
)
RETURNS TABLE (
    product_name TEXT,
    brand TEXT,
    category TEXT,
    price NUMERIC,
    stock INTEGER,
    rrf_score NUMERIC,
    match_type TEXT
) AS $$
BEGIN
    RETURN QUERY
    WITH fts_search AS (
        SELECT
            p.id,
            ROW_NUMBER() OVER (ORDER BY ts_rank(p.search_vector, q) DESC) AS rank
        FROM products p
        JOIN categories c ON p.category_id = c.id,
             plainto_tsquery('english', search_query) AS q
        WHERE p.search_vector @@ q
          AND (category_slug IS NULL OR c.slug = category_slug)
          AND (brand_ids IS NULL OR p.brand_id = ANY(brand_ids))
          AND p.price_cents BETWEEN min_price_cents AND max_price_cents
          AND (NOT in_stock_only OR p.in_stock = true)
        LIMIT 100
    ),
    vector_search AS (
        SELECT
            p.id,
            ROW_NUMBER() OVER (ORDER BY p.embedding <=> query_embedding) AS rank
        FROM products p
        JOIN categories c ON p.category_id = c.id
        WHERE p.embedding IS NOT NULL
          AND (category_slug IS NULL OR c.slug = category_slug)
          AND (brand_ids IS NULL OR p.brand_id = ANY(brand_ids))
          AND p.price_cents BETWEEN min_price_cents AND max_price_cents
          AND (NOT in_stock_only OR p.in_stock = true)
        LIMIT 100
    ),
    rrf_scores AS (
        SELECT
            COALESCE(f.id, v.id) AS id,
            COALESCE(1.0 / (k + f.rank), 0.0) + COALESCE(1.0 / (k + v.rank), 0.0) AS score,
            CASE
                WHEN f.rank IS NOT NULL AND v.rank IS NOT NULL THEN 'both'
                WHEN f.rank IS NOT NULL THEN 'fts'
                ELSE 'vector'
            END AS match_type
        FROM fts_search f
        FULL OUTER JOIN vector_search v ON f.id = v.id
    )
    SELECT
        p.name,
        b.name,
        c.name,
        ROUND((p.price_cents / 100.0)::numeric, 2),
        p.stock_quantity,
        ROUND(r.score::numeric, 6),
        r.match_type
    FROM rrf_scores r
    JOIN products p ON r.id = p.id
    JOIN brands b ON p.brand_id = b.id
    JOIN categories c ON p.category_id = c.id
    ORDER BY r.score DESC
    LIMIT max_results;
END;
$$ LANGUAGE plpgsql;

-- Test filtered hybrid search
\echo ''
\echo 'Hybrid search for "professional laptop" under $2500 in Laptops category:'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
SELECT * FROM hybrid_search_filtered(
    'professional laptop developer',
    (SELECT embedding FROM query_embedding),
    'laptops',      -- category
    NULL,           -- any brand
    0,              -- min price
    250000,         -- max price ($2500)
    true,           -- in stock only
    60,             -- k
    10              -- max results
);

\echo ''
\echo '=== Key Takeaways ==='
\echo '1. Always apply filters BEFORE search ranking for best performance'
\echo '2. Use bitmap index scans to combine multiple filters efficiently'
\echo '3. Filters reduce search space, improving both speed and relevance'
\echo '4. See Post #1 for comprehensive filtering strategies'
