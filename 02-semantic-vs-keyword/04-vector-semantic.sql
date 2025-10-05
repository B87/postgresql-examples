-- ============================================================================
-- 04-vector-semantic.sql - Semantic Search with Vector Embeddings
-- ============================================================================
-- This file demonstrates semantic search using pgvector and embeddings.
--
-- PREREQUISITE: Run tools/generate-embeddings to populate the embedding column
-- with vector representations of product descriptions.
--
-- Semantic search strengths:
-- - Understands conceptual similarity
-- - Handles synonyms automatically
-- - Matches intent, not just keywords
-- - Works across languages (with multilingual models)
--
-- Semantic search weaknesses:
-- - Requires embedding generation (API costs or compute)
-- - Slower than FTS without proper indexing
-- - Less explainable (why did this match?)
-- - May miss exact keyword matches
-- ============================================================================

\echo '=== Semantic Search (Vector) Examples ==='

-- ============================================================================
-- Check Embeddings
-- ============================================================================

\echo ''
\echo '--- Checking embedding status ---'
SELECT
    COUNT(*) AS total_products,
    COUNT(embedding) AS products_with_embeddings,
    ROUND(100.0 * COUNT(embedding) / COUNT(*), 2) AS coverage_percent
FROM products;

-- Abort if no embeddings
DO $$
DECLARE
    embedding_count INTEGER;
BEGIN
    SELECT COUNT(embedding) INTO embedding_count FROM products;
    IF embedding_count = 0 THEN
        RAISE EXCEPTION 'No embeddings found! Run tools/generate-embeddings first.';
    END IF;
END $$;

-- ============================================================================
-- Basic Semantic Search
-- ============================================================================

\echo ''
\echo '--- Example 1: Conceptual search ---'
\echo 'Query: "portable computer for coding"'
\echo 'Note: No exact keyword "laptop" but should find laptops based on meaning'
\echo ''
\echo 'First, we need a query embedding. In a real application, you would:'
\echo '1. Get embedding from OpenAI API for the query text'
\echo '2. Use that embedding in the similarity search'
\echo ''
\echo 'For this demo, we will use an existing product embedding as a query.'
\echo 'Let us find products similar to "TechPro UltraBook Pro 15" (developer laptop)'

WITH query_embedding AS (
    SELECT embedding
    FROM products
    WHERE sku = 'LAPTOP-001'
    LIMIT 1
)
SELECT
    p.name,
    p.price_cents / 100.0 AS price,
    1 - (p.embedding <=> qe.embedding) AS cosine_similarity,
    p.embedding <-> qe.embedding AS l2_distance
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'LAPTOP-001'  -- Exclude the query product itself
ORDER BY p.embedding <=> qe.embedding  -- Cosine distance (lower = more similar)
LIMIT 5;

-- ============================================================================
-- Distance Operators
-- ============================================================================

\echo ''
\echo '--- Example 2: Understanding distance operators ---'
\echo 'pgvector provides three distance operators:'
\echo '  <->  L2 distance (Euclidean)'
\echo '  <#>  Inner product (negative, lower = more similar)'
\echo '  <=>  Cosine distance (1 - cosine similarity, lower = more similar)'
\echo ''
\echo 'For normalized embeddings (like OpenAI), cosine distance is most common.'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'HEADPHONE-001' LIMIT 1
)
SELECT
    p.name,
    p.embedding <-> qe.embedding AS l2_dist,
    p.embedding <#> qe.embedding AS inner_prod,
    p.embedding <=> qe.embedding AS cosine_dist
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'HEADPHONE-001'
ORDER BY cosine_dist
LIMIT 5;

-- ============================================================================
-- Similarity Threshold Filtering
-- ============================================================================

\echo ''
\echo '--- Example 3: Filtering by similarity threshold ---'
\echo 'Query: Find products similar to gaming laptop with cosine similarity > 0.7'
\echo 'Note: Cosine similarity = 1 - cosine distance'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-003' LIMIT 1
)
SELECT
    p.name,
    ROUND((1 - (p.embedding <=> qe.embedding))::numeric, 3) AS similarity,
    p.price_cents / 100.0 AS price
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'LAPTOP-003'
  AND (p.embedding <=> qe.embedding) < 0.3  -- similarity > 0.7 (1 - 0.3)
ORDER BY p.embedding <=> qe.embedding
LIMIT 10;

-- ============================================================================
-- Semantic Search Across Categories
-- ============================================================================

\echo ''
\echo '--- Example 4: Cross-category semantic matches ---'
\echo 'Query: Find products semantically similar to "home security"'
\echo 'Using SmartHome Security Hub as query'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'SMARTHOME-001' LIMIT 1
)
SELECT
    p.name,
    c.name AS category,
    ROUND((1 - (p.embedding <=> qe.embedding))::numeric, 3) AS similarity
FROM products p
JOIN categories c ON p.category_id = c.id
CROSS JOIN query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'SMARTHOME-001'
ORDER BY p.embedding <=> qe.embedding
LIMIT 10;

-- ============================================================================
-- Comparing Semantic vs Lexical
-- ============================================================================

\echo ''
\echo '--- Example 5: Semantic finds conceptual matches that FTS misses ---'
\echo 'Scenario: User searches for "equipment for working out at home"'
\echo ''
\echo 'FTS would look for exact keywords: "equipment", "working", "home"'
\echo 'Semantic understands concept: home gym, fitness, strength training'
\echo ''
\echo 'Using FitLife PowerRack as reference (home gym equipment)'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'FITNESS-001' LIMIT 1
)
SELECT
    'SEMANTIC' AS search_type,
    p.name,
    ROUND((1 - (p.embedding <=> qe.embedding))::numeric, 3) AS score
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'FITNESS-001'
ORDER BY p.embedding <=> qe.embedding
LIMIT 5;

-- Compare with FTS for same concept
\echo ''
\echo 'FTS search for "equipment working home":'
SELECT
    'LEXICAL' AS search_type,
    name,
    ROUND(ts_rank(search_vector, to_tsquery('english', 'equipment & working & home'))::numeric, 3) AS score
FROM products
WHERE search_vector @@ to_tsquery('english', 'equipment & working & home')
ORDER BY ts_rank(search_vector, to_tsquery('english', 'equipment & working & home')) DESC
LIMIT 5;

-- ============================================================================
-- Performance: Sequential Scan vs Index Scan
-- ============================================================================

\echo ''
\echo '--- Example 6: Performance without index (sequential scan) ---'
\echo 'For small datasets (<100K), sequential scan is acceptable'

EXPLAIN (ANALYZE, BUFFERS)
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001' LIMIT 1
)
SELECT name, p.embedding <=> qe.embedding AS distance
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
ORDER BY distance
LIMIT 10;

\echo ''
\echo 'Note: With HNSW index (created after loading data), query will use index scan'
\echo 'To create HNSW index: CREATE INDEX products_embedding_idx ON products'
\echo '  USING hnsw (embedding vector_cosine_ops) WITH (m = 16, ef_construction = 64);'

-- ============================================================================
-- Demonstrating Synonym Understanding
-- ============================================================================

\echo ''
\echo '--- Example 7: Automatic synonym handling ---'
\echo 'Semantic search understands synonyms without configuration:'
\echo '  - "laptop" = "notebook" = "portable computer"'
\echo '  - "wireless" = "cordless" = "bluetooth"'
\echo '  - "cheap" = "affordable" = "budget"'
\echo ''
\echo 'Finding products similar to budget laptop (should match "affordable", "cheap")'

WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-004' LIMIT 1
)
SELECT
    p.name,
    p.price_cents / 100.0 AS price,
    ROUND((1 - (p.embedding <=> qe.embedding))::numeric, 3) AS similarity
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
  AND p.sku != 'LAPTOP-004'
ORDER BY p.embedding <=> qe.embedding
LIMIT 5;

-- ============================================================================
-- Practical Example: Similar Products (Recommendations)
-- ============================================================================

\echo ''
\echo '--- Example 8: Product recommendations ---'
\echo 'User viewing: TechPro UltraBook Pro 15'
\echo 'Show similar products they might also like:'

CREATE OR REPLACE FUNCTION find_similar_products(
    product_sku TEXT,
    max_results INTEGER DEFAULT 5,
    min_similarity FLOAT DEFAULT 0.5
)
RETURNS TABLE (
    product_name TEXT,
    category TEXT,
    price NUMERIC,
    similarity NUMERIC
) AS $$
BEGIN
    RETURN QUERY
    WITH query_embedding AS (
        SELECT embedding FROM products WHERE sku = product_sku LIMIT 1
    )
    SELECT
        p.name::TEXT,
        c.name::TEXT,
        ROUND((p.price_cents / 100.0)::numeric, 2),
        ROUND((1 - (p.embedding <=> qe.embedding))::numeric, 3)
    FROM products p
    JOIN categories c ON p.category_id = c.id
    CROSS JOIN query_embedding qe
    WHERE p.embedding IS NOT NULL
      AND p.sku != product_sku
      AND (p.embedding <=> qe.embedding) < (1 - min_similarity)
    ORDER BY p.embedding <=> qe.embedding
    LIMIT max_results;
END;
$$ LANGUAGE plpgsql;

-- Test the function
SELECT * FROM find_similar_products('LAPTOP-001', 5, 0.6);

-- ============================================================================
-- Statistics
-- ============================================================================

\echo ''
\echo '--- Vector Column Statistics ---'
SELECT
    COUNT(*) AS total_products,
    COUNT(embedding) AS with_embeddings,
    pg_size_pretty(AVG(pg_column_size(embedding))::bigint) AS avg_embedding_size,
    pg_size_pretty(SUM(pg_column_size(embedding))::bigint) AS total_embedding_size
FROM products
WHERE embedding IS NOT NULL;

\echo ''
\echo '=== Key Takeaways ==='
\echo '1. Semantic search understands meaning and concepts, not just keywords'
\echo '2. Handles synonyms automatically (no dictionary configuration needed)'
\echo '3. Use cosine distance (<=> operator) for OpenAI embeddings'
\echo '4. Requires embeddings (API cost or local model compute)'
\echo '5. Great for "fuzzy" searches where users describe what they want'
\echo '6. Less explainable than keyword search'
\echo ''
\echo 'Next: Run 05-hybrid-rrf.sql to combine FTS and semantic search'
