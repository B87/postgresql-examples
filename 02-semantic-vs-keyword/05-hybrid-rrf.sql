-- ============================================================================
-- 05-hybrid-rrf.sql - Hybrid Search with Reciprocal Rank Fusion (RRF)
-- ============================================================================
-- This file demonstrates hybrid search combining lexical (FTS) and semantic
-- (vector) approaches using Reciprocal Rank Fusion for score normalization.
--
-- Why hybrid search?
-- - FTS excels at exact keyword matching
-- - Semantic excels at conceptual matching
-- - Combining both gives best of both worlds
--
-- Why RRF over weighted averaging?
-- - Different score ranges (FTS rank vs cosine similarity)
-- - RRF normalizes by rank position, not raw scores
-- - More robust to score distribution differences
-- - Simpler to tune (one parameter: k)
-- ============================================================================

\echo '=== Hybrid Search with Reciprocal Rank Fusion ==='

-- ============================================================================
-- Reciprocal Rank Fusion (RRF) Function
-- ============================================================================
-- RRF formula: score = Σ 1 / (k + rank)
-- where k is a constant (typically 60) and rank is the position (1-based)
--
-- This combines multiple ranked lists into a single score

CREATE OR REPLACE FUNCTION reciprocal_rank_fusion(
    fts_results JSONB,
    vector_results JSONB,
    k INTEGER DEFAULT 60
)
RETURNS TABLE (
    product_id BIGINT,
    fts_rank INTEGER,
    vector_rank INTEGER,
    rrf_score NUMERIC
) AS $$
BEGIN
    RETURN QUERY
    WITH fts_ranked AS (
        SELECT
            (value->>'id')::BIGINT AS id,
            ROW_NUMBER() OVER ()::INTEGER AS rank
        FROM jsonb_array_elements(fts_results)
    ),
    vector_ranked AS (
        SELECT
            (value->>'id')::BIGINT AS id,
            ROW_NUMBER() OVER ()::INTEGER AS rank
        FROM jsonb_array_elements(vector_results)
    ),
    combined AS (
        SELECT
            COALESCE(f.id, v.id) AS id,
            f.rank AS fts_rank,
            v.rank AS vector_rank,
            COALESCE(1.0 / (k + f.rank), 0) + COALESCE(1.0 / (k + v.rank), 0) AS score
        FROM fts_ranked f
        FULL OUTER JOIN vector_ranked v ON f.id = v.id
    )
    SELECT id, fts_rank, vector_rank, ROUND(score::numeric, 6)
    FROM combined
    ORDER BY score DESC;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- Simplified RRF for Single Query
-- ============================================================================
-- More practical version that combines FTS and vector in one query

CREATE OR REPLACE FUNCTION hybrid_search_rrf(
    search_query TEXT,
    query_embedding vector(1536),
    k INTEGER DEFAULT 60,
    max_results INTEGER DEFAULT 20
)
RETURNS TABLE (
    product_id BIGINT,
    product_name TEXT,
    price NUMERIC,
    fts_rank INTEGER,
    vector_rank INTEGER,
    rrf_score NUMERIC,
    match_type TEXT
) AS $$
BEGIN
    RETURN QUERY
    WITH fts_search AS (
        SELECT
            id,
            ROW_NUMBER() OVER (ORDER BY ts_rank(search_vector, query) DESC)::INTEGER AS rank
        FROM products,
             plainto_tsquery('english', search_query) AS query
        WHERE search_vector @@ query
        LIMIT 100  -- Get top 100 from FTS
    ),
    vector_search AS (
        SELECT
            id,
            ROW_NUMBER() OVER (ORDER BY embedding <=> query_embedding)::INTEGER AS rank
        FROM products
        WHERE embedding IS NOT NULL
        LIMIT 100  -- Get top 100 from vector search
    ),
    rrf_scores AS (
        SELECT
            COALESCE(f.id, v.id) AS id,
            f.rank AS fts_rank,
            v.rank AS vector_rank,
            COALESCE(1.0 / (k + f.rank), 0.0) + COALESCE(1.0 / (k + v.rank), 0.0) AS score,
            CASE
                WHEN f.rank IS NOT NULL AND v.rank IS NOT NULL THEN 'both'
                WHEN f.rank IS NOT NULL THEN 'fts_only'
                ELSE 'vector_only'
            END AS match_type
        FROM fts_search f
        FULL OUTER JOIN vector_search v ON f.id = v.id
    )
    SELECT
        r.id,
        p.name,
        ROUND((p.price_cents / 100.0)::numeric, 2),
        r.fts_rank,
        r.vector_rank,
        ROUND(r.score::numeric, 6),
        r.match_type
    FROM rrf_scores r
    JOIN products p ON r.id = p.id
    ORDER BY r.score DESC
    LIMIT max_results;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- Example 1: Hybrid Search in Action
-- ============================================================================

\echo ''
\echo '--- Example 1: Hybrid search for "laptop for programming" ---'
\echo 'This combines FTS (exact keywords) with semantic (conceptual match)'
\echo ''
\echo 'Using LAPTOP-001 embedding as query example'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001' LIMIT 1
)
SELECT * FROM hybrid_search_rrf(
    'laptop for programming developers software engineering',
    (SELECT embedding FROM query_embedding),
    60,  -- k parameter
    10   -- max results
);

-- ============================================================================
-- Example 2: Comparing Search Strategies
-- ============================================================================

\echo ''
\echo '--- Example 2: Side-by-side comparison ---'
\echo 'Query: "noise canceling headphones for travel"'
\echo ''

-- FTS only
\echo 'FTS Only Results:'
SELECT
    'FTS' AS method,
    name,
    ROUND(ts_rank(search_vector, query)::numeric, 4) AS score
FROM products,
     plainto_tsquery('english', 'noise canceling headphones for travel') AS query
WHERE search_vector @@ query
ORDER BY score DESC
LIMIT 5;

\echo ''
\echo 'Vector Only Results (using HEADPHONE-001 as query):'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'HEADPHONE-001' LIMIT 1
)
SELECT
    'Vector' AS method,
    p.name,
    ROUND((1 - (p.embedding <=> qe.embedding))::numeric, 4) AS similarity
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'HEADPHONE-001'
ORDER BY p.embedding <=> qe.embedding
LIMIT 5;

\echo ''
\echo 'Hybrid (RRF) Results:'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'HEADPHONE-001' LIMIT 1
)
SELECT
    'Hybrid' AS method,
    product_name,
    rrf_score,
    match_type
FROM hybrid_search_rrf(
    'noise canceling headphones for travel',
    (SELECT embedding FROM query_embedding),
    60,
    5
);

-- ============================================================================
-- Example 3: Tuning the k Parameter
-- ============================================================================

\echo ''
\echo '--- Example 3: Effect of k parameter ---'
\echo 'k controls how much weight to give to lower-ranked items'
\echo '  - Lower k (20-40): Top results dominate'
\echo '  - Higher k (60-100): Lower results get more weight'
\echo '  - Typical value: 60'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001' LIMIT 1
)
SELECT
    k_value,
    product_name,
    rrf_score
FROM (
    SELECT 20 AS k_value, * FROM hybrid_search_rrf('laptop developer', (SELECT embedding FROM query_embedding), 20, 5)
    UNION ALL
    SELECT 60 AS k_value, * FROM hybrid_search_rrf('laptop developer', (SELECT embedding FROM query_embedding), 60, 5)
    UNION ALL
    SELECT 100 AS k_value, * FROM hybrid_search_rrf('laptop developer', (SELECT embedding FROM query_embedding), 100, 5)
) results
ORDER BY k_value, rrf_score DESC;

-- ============================================================================
-- Example 4: Why RRF vs Weighted Average?
-- ============================================================================

\echo ''
\echo '--- Example 4: RRF vs weighted average comparison ---'
\echo 'Problem with weighted average: Different score ranges'
\echo '  - FTS rank: 0.0 to ~1.0'
\echo '  - Cosine similarity: 0.0 to 1.0 (but clustered differently)'
\echo ''
\echo 'RRF solves this by using rank position instead of raw scores'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001' LIMIT 1
),
fts_results AS (
    SELECT
        id,
        name,
        ts_rank(search_vector, query) AS fts_score,
        ROW_NUMBER() OVER (ORDER BY ts_rank(search_vector, query) DESC)::INTEGER AS fts_rank
    FROM products,
         plainto_tsquery('english', 'laptop developer') AS query
    WHERE search_vector @@ query
    LIMIT 10
),
vector_results AS (
    SELECT
        p.id,
        p.name,
        1 - (p.embedding <=> qe.embedding) AS vector_score,
        ROW_NUMBER() OVER (ORDER BY p.embedding <=> qe.embedding)::INTEGER AS vector_rank
    FROM products p, query_embedding qe
    WHERE p.embedding IS NOT NULL
    LIMIT 10
)
SELECT
    COALESCE(f.name, v.name) AS name,
    ROUND(COALESCE(f.fts_score, 0)::numeric, 4) AS fts_score,
    ROUND(COALESCE(v.vector_score, 0)::numeric, 4) AS vector_score,
    -- Weighted average (problematic)
    ROUND((COALESCE(f.fts_score, 0) * 0.5 + COALESCE(v.vector_score, 0) * 0.5)::numeric, 4) AS weighted_avg,
    -- RRF (better)
    ROUND((COALESCE(1.0 / (60 + f.fts_rank), 0) + COALESCE(1.0 / (60 + v.vector_rank), 0))::numeric, 6) AS rrf_score
FROM fts_results f
FULL OUTER JOIN vector_results v ON f.id = v.id
ORDER BY rrf_score DESC
LIMIT 5;

-- ============================================================================
-- Example 5: Practical Hybrid Search Function
-- ============================================================================

\echo ''
\echo '--- Example 5: Production-ready hybrid search ---'
\echo 'This function handles the full workflow:'
\echo '1. Accepts user query text'
\echo '2. Performs FTS search'
\echo '3. Gets query embedding (in practice, from OpenAI API)'
\echo '4. Performs vector search'
\echo '5. Combines with RRF'
\echo '6. Returns enriched results with highlighting'

CREATE OR REPLACE FUNCTION search_products(
    query_text TEXT,
    query_vector vector(1536) DEFAULT NULL,
    max_results INTEGER DEFAULT 20,
    rrf_k INTEGER DEFAULT 60
)
RETURNS TABLE (
    id BIGINT,
    name TEXT,
    price NUMERIC,
    category TEXT,
    snippet TEXT,
    fts_rank INTEGER,
    vector_rank INTEGER,
    rrf_score NUMERIC,
    match_explanation TEXT
) AS $$
DECLARE
    fts_count INTEGER;
    vector_count INTEGER;
BEGIN
    -- Count results from each method
    SELECT COUNT(*) INTO fts_count
    FROM products
    WHERE search_vector @@ plainto_tsquery('english', query_text);

    SELECT COUNT(*) INTO vector_count
    FROM products
    WHERE embedding IS NOT NULL;

    RETURN QUERY
    WITH fts_search AS (
        SELECT
            p.id,
            ROW_NUMBER() OVER (ORDER BY ts_rank(p.search_vector, q) DESC)::INTEGER AS rank,
            ts_headline('english', p.description, q,
                       'MaxWords=30, MinWords=15, StartSel=<<, StopSel=>>') AS snippet
        FROM products p,
             plainto_tsquery('english', query_text) AS q
        WHERE p.search_vector @@ q
        LIMIT 100
    ),
    vector_search AS (
        SELECT
            p.id,
            ROW_NUMBER() OVER (ORDER BY p.embedding <=> query_vector)::INTEGER AS rank
        FROM products p
        WHERE p.embedding IS NOT NULL
          AND query_vector IS NOT NULL
        LIMIT 100
    ),
    rrf_combined AS (
        SELECT
            COALESCE(f.id, v.id) AS id,
            f.rank AS fts_rank,
            v.rank AS vector_rank,
            f.snippet,
            COALESCE(1.0 / (rrf_k + f.rank), 0.0) +
            COALESCE(1.0 / (rrf_k + v.rank), 0.0) AS score,
            CASE
                WHEN f.rank IS NOT NULL AND v.rank IS NOT NULL THEN
                    'Matched by keywords and semantic similarity'
                WHEN f.rank IS NOT NULL THEN
                    'Matched by keywords only'
                ELSE
                    'Matched by semantic similarity only'
            END AS explanation
        FROM fts_search f
        FULL OUTER JOIN vector_search v ON f.id = v.id
    )
    SELECT
        r.id,
        p.name,
        ROUND((p.price_cents / 100.0)::numeric, 2),
        c.name,
        COALESCE(r.snippet, SUBSTRING(p.description, 1, 150) || '...'),
        r.fts_rank,
        r.vector_rank,
        ROUND(r.score::numeric, 6),
        r.explanation
    FROM rrf_combined r
    JOIN products p ON r.id = p.id
    JOIN categories c ON p.category_id = c.id
    ORDER BY r.score DESC
    LIMIT max_results;
END;
$$ LANGUAGE plpgsql;

-- Test it
\echo ''
\echo 'Testing production search function:'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001' LIMIT 1
)
SELECT
    name,
    price,
    category,
    snippet,
    match_explanation
FROM search_products(
    'laptop for software development and programming',
    (SELECT embedding FROM query_embedding),
    5,
    60
);

-- ============================================================================
-- Performance Comparison
-- ============================================================================

\echo ''
\echo '--- Performance Analysis ---'
EXPLAIN (ANALYZE, BUFFERS)
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001' LIMIT 1
)
SELECT * FROM hybrid_search_rrf(
    'laptop programming',
    (SELECT embedding FROM query_embedding),
    60,
    10
);

\echo ''
\echo '=== Key Takeaways ==='
\echo '1. Hybrid search combines strengths of FTS and semantic search'
\echo '2. RRF normalizes scores by rank position (robust to score differences)'
\echo '3. k parameter (typically 60) controls weight distribution'
\echo '4. Results tagged with match_type show which method found them'
\echo '5. Better recall than either method alone'
\echo '6. Best for: diverse queries where users might use exact terms OR describe concepts'
\echo ''
\echo 'Next: Run 06-filtered-search.sql to combine search with faceted filtering'
