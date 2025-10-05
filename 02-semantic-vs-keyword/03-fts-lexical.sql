-- ============================================================================
-- 03-fts-lexical.sql - Full-Text Search (Lexical) Examples
-- ============================================================================
-- This file demonstrates PostgreSQL's built-in full-text search capabilities
-- using tsvector, tsquery, and various ranking functions.
--
-- Lexical search strengths:
-- - Fast and efficient (uses GIN indexes)
-- - Exact keyword matching with stemming
-- - Boolean operators (AND, OR, NOT)
-- - Phrase matching
-- - Custom dictionaries and synonyms
--
-- Lexical search weaknesses:
-- - Cannot understand synonyms without configuration
-- - Cannot match conceptual similarity
-- - Requires users to use "right" keywords
-- ============================================================================

\echo '=== Full-Text Search (Lexical) Examples ==='

-- ============================================================================
-- Basic FTS Queries
-- ============================================================================

\echo ''
\echo '--- Example 1: Basic keyword search ---'
\echo 'Query: Find products mentioning "laptop"'

SELECT
    name,
    ts_rank(search_vector, query) AS rank,
    price_cents / 100.0 AS price
FROM products,
     to_tsquery('english', 'laptop') AS query
WHERE search_vector @@ query
ORDER BY rank DESC, price_cents
LIMIT 5;

\echo ''
\echo '--- Example 2: Multi-word search with AND ---'
\echo 'Query: Products with both "gaming" AND "performance"'

SELECT
    name,
    ts_rank(search_vector, query) AS rank,
    price_cents / 100.0 AS price
FROM products,
     to_tsquery('english', 'gaming & performance') AS query
WHERE search_vector @@ query
ORDER BY rank DESC
LIMIT 5;

\echo ''
\echo '--- Example 3: OR search for alternatives ---'
\echo 'Query: Products with "wireless" OR "bluetooth"'

SELECT
    name,
    ts_rank(search_vector, query) AS rank,
    price_cents / 100.0 AS price
FROM products,
     to_tsquery('english', 'wireless | bluetooth') AS query
WHERE search_vector @@ query
ORDER BY rank DESC
LIMIT 5;

\echo ''
\echo '--- Example 4: Negation with NOT ---'
\echo 'Query: Products with "headphones" but NOT "gaming"'

SELECT
    name,
    ts_rank(search_vector, query) AS rank,
    price_cents / 100.0 AS price
FROM products,
     to_tsquery('english', 'headphones & !gaming') AS query
WHERE search_vector @@ query
ORDER BY rank DESC
LIMIT 5;

-- ============================================================================
-- Phrase Matching
-- ============================================================================

\echo ''
\echo '--- Example 5: Phrase search ---'
\echo 'Query: Exact phrase "home gym"'

SELECT
    name,
    ts_rank(search_vector, phraseto_tsquery('english', 'home gym')) AS rank,
    price_cents / 100.0 AS price
FROM products
WHERE search_vector @@ phraseto_tsquery('english', 'home gym')
ORDER BY rank DESC
LIMIT 5;

-- ============================================================================
-- Weighted Ranking
-- ============================================================================

\echo ''
\echo '--- Example 6: Custom ranking with weights ---'
\echo 'Query: "laptop" with custom weights for name (A) vs description (B)'
\echo 'Weight A (name) = 1.0, Weight B (description) = 0.4'

SELECT
    name,
    ts_rank('{0.0, 0.0, 0.4, 1.0}'::float4[], search_vector, query) AS custom_rank,
    ts_rank(search_vector, query) AS default_rank,
    price_cents / 100.0 AS price
FROM products,
     to_tsquery('english', 'laptop') AS query
WHERE search_vector @@ query
ORDER BY custom_rank DESC
LIMIT 5;

-- ============================================================================
-- Fuzzy Matching with Trigrams
-- ============================================================================

\echo ''
\echo '--- Example 7: Fuzzy matching for typos ---'
\echo 'Query: "labtop" (typo) using trigram similarity'

SELECT
    name,
    similarity(name, 'labtop') AS similarity_score,
    price_cents / 100.0 AS price
FROM products
WHERE name % 'labtop'  -- % operator uses trigram index
ORDER BY similarity_score DESC
LIMIT 5;

-- ============================================================================
-- Search with Highlighting
-- ============================================================================

\echo ''
\echo '--- Example 8: Highlight matched terms ---'
\echo 'Query: "noise canceling" with highlighted results'

SELECT
    name,
    ts_headline('english', description,
                to_tsquery('english', 'noise & canceling'),
                'StartSel=<<, StopSel=>>, MaxWords=50, MinWords=25') AS snippet,
    ts_rank(search_vector, to_tsquery('english', 'noise & canceling')) AS rank
FROM products
WHERE search_vector @@ to_tsquery('english', 'noise & canceling')
ORDER BY rank DESC
LIMIT 3;

-- ============================================================================
-- Prefix Matching
-- ============================================================================

\echo ''
\echo '--- Example 9: Prefix search for autocomplete ---'
\echo 'Query: Words starting with "gam" (gaming, gamers, game)'

SELECT
    name,
    ts_rank(search_vector, query) AS rank,
    price_cents / 100.0 AS price
FROM products,
     to_tsquery('english', 'gam:*') AS query  -- :* is prefix wildcard
WHERE search_vector @@ query
ORDER BY rank DESC
LIMIT 5;

-- ============================================================================
-- Advanced: Stemming Examples
-- ============================================================================

\echo ''
\echo '--- Example 10: Stemming demonstration ---'
\echo 'Query: "developer" matches "development", "developing", "develop"'

SELECT
    name,
    ts_rank(search_vector, to_tsquery('english', 'developer')) AS rank,
    -- Show which form was matched
    ts_headline('english', description,
                to_tsquery('english', 'developer'),
                'MaxWords=30') AS matched_context
FROM products
WHERE search_vector @@ to_tsquery('english', 'developer')
ORDER BY rank DESC
LIMIT 5;

-- ============================================================================
-- Plainto_tsquery for User Input
-- ============================================================================

\echo ''
\echo '--- Example 11: Safe user input handling ---'
\echo 'Query: Natural language "laptop for video editing"'
\echo 'plainto_tsquery converts to: laptop & video & editing'

SELECT
    name,
    ts_rank(search_vector, plainto_tsquery('english', 'laptop for video editing')) AS rank,
    price_cents / 100.0 AS price
FROM products
WHERE search_vector @@ plainto_tsquery('english', 'laptop for video editing')
ORDER BY rank DESC
LIMIT 5;

-- ============================================================================
-- Websearch_to_tsquery (PostgreSQL 11+)
-- ============================================================================

\echo ''
\echo '--- Example 12: Web search syntax ---'
\echo 'Query: "gaming laptop" -budget (exclude budget)'

SELECT
    name,
    ts_rank(search_vector, websearch_to_tsquery('english', '"gaming laptop" -budget')) AS rank,
    price_cents / 100.0 AS price
FROM products
WHERE search_vector @@ websearch_to_tsquery('english', '"gaming laptop" -budget')
ORDER BY rank DESC
LIMIT 5;

-- ============================================================================
-- Performance Analysis
-- ============================================================================

\echo ''
\echo '--- Example 13: Query plan analysis ---'
\echo 'EXPLAIN for FTS query (should show Bitmap Index Scan on GIN index)'

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT name, ts_rank(search_vector, query) AS rank
FROM products,
     to_tsquery('english', 'laptop & gaming') AS query
WHERE search_vector @@ query
ORDER BY rank DESC
LIMIT 10;

-- ============================================================================
-- Statistics
-- ============================================================================

\echo ''
\echo '--- FTS Index Statistics ---'
SELECT
    schemaname,
    relname AS tablename,
    indexrelname AS indexname,
    idx_scan AS scans,
    idx_tup_read AS tuples_read,
    idx_tup_fetch AS tuples_fetched
FROM pg_stat_user_indexes
WHERE indexrelname = 'products_search_vector_idx';

\echo ''
\echo '=== Key Takeaways ==='
\echo '1. FTS is excellent for exact keyword matching with stemming'
\echo '2. Use @@ operator for matching, ts_rank() for relevance scoring'
\echo '3. GIN indexes make FTS queries very fast'
\echo '4. Limitations: Cannot understand synonyms or conceptual similarity'
\echo '5. Example: Searching "laptop" will not find "notebook computer" or "portable computer"'
\echo ''
\echo 'Next: Run 04-vector-semantic.sql to see how semantic search handles these limitations'
