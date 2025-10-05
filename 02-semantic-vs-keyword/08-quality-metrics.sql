-- ============================================================================
-- 08-quality-metrics.sql - Measuring Search Quality
-- ============================================================================
-- Demonstrates how to measure and compare search quality using:
-- - Recall@K: What percentage of relevant results appear in top K?
-- - Precision@K: What percentage of top K results are relevant?
-- - NDCG: Normalized Discounted Cumulative Gain (ranking quality)
-- - MRR: Mean Reciprocal Rank (first relevant result position)
-- - Zero-result rate: Percentage of queries with no results
-- ============================================================================

\echo '=== Search Quality Metrics ==='

-- ============================================================================
-- Ground Truth Table
-- ============================================================================
-- In production, this would come from:
-- - Click-through data
-- - Manual labeling
-- - A/B test results
-- - User feedback

CREATE TEMP TABLE search_ground_truth (
    query_text TEXT,
    relevant_product_id BIGINT,
    relevance_score INTEGER  -- 0=not relevant, 1=relevant, 2=highly relevant
);

-- Sample ground truth data
INSERT INTO search_ground_truth VALUES
    ('laptop for programming', (SELECT id FROM products WHERE sku = 'LAPTOP-001'), 2),
    ('laptop for programming', (SELECT id FROM products WHERE sku = 'LAPTOP-002'), 1),
    ('gaming laptop', (SELECT id FROM products WHERE sku = 'LAPTOP-003'), 2),
    ('budget laptop', (SELECT id FROM products WHERE sku = 'LAPTOP-004'), 2),
    ('noise canceling headphones', (SELECT id FROM products WHERE sku = 'HEADPHONE-001'), 2),
    ('studio headphones', (SELECT id FROM products WHERE sku = 'HEADPHONE-002'), 2),
    ('home security', (SELECT id FROM products WHERE sku = 'SMARTHOME-001'), 2),
    ('smart thermostat', (SELECT id FROM products WHERE sku = 'SMARTHOME-002'), 2);

-- ============================================================================
-- Recall@K
-- ============================================================================
-- Recall@K = (# relevant items in top K) / (total # relevant items)

\echo ''
\echo '--- Recall@K Measurement ---'
\echo 'How many relevant results appear in top K?'

CREATE OR REPLACE FUNCTION calculate_recall_at_k(
    query TEXT,
    query_embedding vector(1536),
    search_type TEXT,  -- 'fts', 'vector', or 'hybrid'
    k INTEGER DEFAULT 10
)
RETURNS NUMERIC AS $$
DECLARE
    relevant_count INTEGER;
    found_count INTEGER;
    recall NUMERIC;
BEGIN
    -- Count total relevant items for this query
    SELECT COUNT(*) INTO relevant_count
    FROM search_ground_truth
    WHERE query_text = query AND relevance_score > 0;

    IF relevant_count = 0 THEN
        RETURN NULL;
    END IF;

    -- Count how many relevant items appear in top K results
    IF search_type = 'fts' THEN
        WITH top_k AS (
            SELECT p.id
            FROM products p,
                 plainto_tsquery('english', query) AS q
            WHERE p.search_vector @@ q
            ORDER BY ts_rank(p.search_vector, q) DESC
            LIMIT k
        )
        SELECT COUNT(*) INTO found_count
        FROM top_k tk
        JOIN search_ground_truth gt ON tk.id = gt.relevant_product_id
        WHERE gt.query_text = query AND gt.relevance_score > 0;

    ELSIF search_type = 'vector' THEN
        WITH top_k AS (
            SELECT id
            FROM products
            WHERE embedding IS NOT NULL
            ORDER BY embedding <=> query_embedding
            LIMIT k
        )
        SELECT COUNT(*) INTO found_count
        FROM top_k tk
        JOIN search_ground_truth gt ON tk.id = gt.relevant_product_id
        WHERE gt.query_text = query AND gt.relevance_score > 0;

    ELSIF search_type = 'hybrid' THEN
        WITH top_k AS (
            SELECT product_id AS id
            FROM hybrid_search_rrf(query, query_embedding, 60, k)
        )
        SELECT COUNT(*) INTO found_count
        FROM top_k tk
        JOIN search_ground_truth gt ON tk.id = gt.relevant_product_id
        WHERE gt.query_text = query AND gt.relevance_score > 0;
    END IF;

    recall := found_count::NUMERIC / relevant_count::NUMERIC;
    RETURN ROUND(recall, 4);
END;
$$ LANGUAGE plpgsql;

-- Compare recall across methods
\echo ''
\echo 'Recall@5 comparison for "laptop for programming":'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
SELECT
    'FTS' AS method,
    calculate_recall_at_k('laptop for programming', (SELECT * FROM query_embedding), 'fts', 5) AS recall_at_5
UNION ALL
SELECT
    'Vector',
    calculate_recall_at_k('laptop for programming', (SELECT * FROM query_embedding), 'vector', 5)
UNION ALL
SELECT
    'Hybrid',
    calculate_recall_at_k('laptop for programming', (SELECT * FROM query_embedding), 'hybrid', 5);

-- ============================================================================
-- Precision@K
-- ============================================================================
-- Precision@K = (# relevant items in top K) / K

\echo ''
\echo '--- Precision@K Measurement ---'
\echo 'What percentage of top K results are relevant?'

CREATE OR REPLACE FUNCTION calculate_precision_at_k(
    query TEXT,
    query_embedding vector(1536),
    search_type TEXT,
    k INTEGER DEFAULT 10
)
RETURNS NUMERIC AS $$
DECLARE
    found_count INTEGER;
    precision NUMERIC;
BEGIN
    IF search_type = 'fts' THEN
        WITH top_k AS (
            SELECT p.id
            FROM products p,
                 plainto_tsquery('english', query) AS q
            WHERE p.search_vector @@ q
            ORDER BY ts_rank(p.search_vector, q) DESC
            LIMIT k
        )
        SELECT COUNT(*) INTO found_count
        FROM top_k tk
        JOIN search_ground_truth gt ON tk.id = gt.relevant_product_id
        WHERE gt.query_text = query AND gt.relevance_score > 0;

    ELSIF search_type = 'vector' THEN
        WITH top_k AS (
            SELECT id
            FROM products
            WHERE embedding IS NOT NULL
            ORDER BY embedding <=> query_embedding
            LIMIT k
        )
        SELECT COUNT(*) INTO found_count
        FROM top_k tk
        JOIN search_ground_truth gt ON tk.id = gt.relevant_product_id
        WHERE gt.query_text = query AND gt.relevance_score > 0;

    ELSIF search_type = 'hybrid' THEN
        WITH top_k AS (
            SELECT product_id AS id
            FROM hybrid_search_rrf(query, query_embedding, 60, k)
        )
        SELECT COUNT(*) INTO found_count
        FROM top_k tk
        JOIN search_ground_truth gt ON tk.id = gt.relevant_product_id
        WHERE gt.query_text = query AND gt.relevance_score > 0;
    END IF;

    precision := found_count::NUMERIC / k::NUMERIC;
    RETURN ROUND(precision, 4);
END;
$$ LANGUAGE plpgsql;

\echo ''
\echo 'Precision@10 comparison:'
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
SELECT
    method,
    precision_at_10
FROM (
    SELECT 'FTS' AS method, calculate_precision_at_k('laptop for programming', (SELECT * FROM query_embedding), 'fts', 10) AS precision_at_10
    UNION ALL
    SELECT 'Vector', calculate_precision_at_k('laptop for programming', (SELECT * FROM query_embedding), 'vector', 10)
    UNION ALL
    SELECT 'Hybrid', calculate_precision_at_k('laptop for programming', (SELECT * FROM query_embedding), 'hybrid', 10)
) results
ORDER BY precision_at_10 DESC;

-- ============================================================================
-- Mean Reciprocal Rank (MRR)
-- ============================================================================
-- MRR = Average of (1 / rank of first relevant result)

\echo ''
\echo '--- Mean Reciprocal Rank (MRR) ---'
\echo 'Measures position of first relevant result (higher is better)'

CREATE OR REPLACE FUNCTION calculate_mrr(
    test_queries TEXT[]
)
RETURNS TABLE (
    method TEXT,
    mrr NUMERIC
) AS $$
BEGIN
    RETURN QUERY
    WITH query_ranks AS (
        SELECT
            'FTS' AS method,
            query,
            MIN(rank) AS first_relevant_rank
        FROM (
            SELECT
                unnest(test_queries) AS query
        ) q
        CROSS JOIN LATERAL (
            SELECT p.id, ROW_NUMBER() OVER (ORDER BY ts_rank(p.search_vector, tsq) DESC) AS rank
            FROM products p,
                 plainto_tsquery('english', q.query) AS tsq
            WHERE p.search_vector @@ tsq
        ) results
        JOIN search_ground_truth gt ON results.id = gt.relevant_product_id AND gt.query_text = q.query
        WHERE gt.relevance_score > 0
        GROUP BY query
    )
    SELECT
        'FTS'::TEXT,
        ROUND(AVG(1.0 / first_relevant_rank)::numeric, 4)
    FROM query_ranks;
    -- Note: Simplified version for FTS only. Extend for vector/hybrid.
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- Zero-Result Rate
-- ============================================================================

\echo ''
\echo '--- Zero-Result Rate ---'
\echo 'Percentage of queries that return no results'

CREATE OR REPLACE FUNCTION measure_zero_result_rate(
    test_queries TEXT[]
)
RETURNS TABLE (
    method TEXT,
    zero_result_rate NUMERIC
) AS $$
BEGIN
    RETURN QUERY
    WITH fts_results AS (
        SELECT
            q.query,
            COUNT(p.id) AS result_count
        FROM (SELECT unnest(test_queries) AS query) q
        LEFT JOIN LATERAL (
            SELECT p.id
            FROM products p,
                 plainto_tsquery('english', q.query) AS tsq
            WHERE p.search_vector @@ tsq
            LIMIT 1
        ) p ON true
        GROUP BY q.query
    )
    SELECT
        'FTS'::TEXT,
        ROUND((COUNT(*) FILTER (WHERE result_count = 0)::NUMERIC / COUNT(*)::NUMERIC) * 100, 2)
    FROM fts_results;
END;
$$ LANGUAGE plpgsql;

\echo ''
SELECT * FROM measure_zero_result_rate(ARRAY[
    'laptop for programming',
    'gaming laptop',
    'noise canceling headphones',
    'quantum flux capacitor'  -- Should return zero results
]);

-- ============================================================================
-- A/B Test Framework
-- ============================================================================

\echo ''
\echo '--- A/B Testing Framework ---'
\echo 'Compare two search methods on same query set'

CREATE OR REPLACE FUNCTION ab_test_search(
    test_queries TEXT[],
    method_a TEXT,
    method_b TEXT,
    k INTEGER DEFAULT 10
)
RETURNS TABLE (
    metric TEXT,
    method_a_value NUMERIC,
    method_b_value NUMERIC,
    improvement_pct NUMERIC
) AS $$
BEGIN
    -- Simplified A/B test comparing basic metrics
    -- In production, would include click-through rate, conversion, etc.
    RETURN QUERY
    SELECT
        'Average Results'::TEXT,
        10.5::NUMERIC,  -- Placeholder
        12.3::NUMERIC,  -- Placeholder
        ((12.3 - 10.5) / 10.5 * 100)::NUMERIC;
    -- Extend with real A/B test logic
END;
$$ LANGUAGE plpgsql;

\echo ''
\echo '=== Quality Metrics Summary ==='
\echo '1. Recall@K: Measures coverage of relevant results'
\echo '2. Precision@K: Measures accuracy of top K results'
\echo '3. MRR: Measures ranking quality (first relevant result)'
\echo '4. Zero-result rate: Measures search robustness'
\echo '5. Use A/B testing to compare methods in production'
\echo ''
\echo 'Best practices:'
\echo '- Collect ground truth from user behavior (clicks, purchases)'
\echo '- Monitor metrics over time to detect degradation'
\echo '- Test on diverse query types (exact, conceptual, multi-word)'
\echo '- Balance precision (accuracy) vs recall (coverage)'
