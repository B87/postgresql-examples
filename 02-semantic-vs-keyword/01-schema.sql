-- ============================================================================
-- 01-schema.sql - Schema with Full-Text Search and Vector Search Support
-- ============================================================================
-- This schema demonstrates how to set up a product catalog with both:
-- 1. Full-text search (FTS) using tsvector and GIN indexes
-- 2. Semantic search using pgvector for embeddings
-- 3. Traditional faceted filtering (brand, category, price)
--
-- Use case: E-commerce product search with hybrid search capabilities
-- ============================================================================

\echo '=== Creating product search schema with FTS and vector support ==='

-- Drop existing objects (for idempotent runs)
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS brands CASCADE;
DROP TABLE IF EXISTS categories CASCADE;

-- ============================================================================
-- Supporting Tables: Brands and Categories
-- ============================================================================

CREATE TABLE brands (
    id SERIAL PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE categories (
    id SERIAL PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    slug TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================================
-- Main Products Table
-- ============================================================================
-- This table combines traditional columns with FTS and vector columns

CREATE TABLE products (
    -- Primary identifiers
    id BIGSERIAL PRIMARY KEY,
    sku TEXT NOT NULL UNIQUE,

    -- Product attributes
    name TEXT NOT NULL,
    description TEXT NOT NULL,

    -- Foreign keys for faceted filtering
    brand_id INTEGER REFERENCES brands(id),
    category_id INTEGER REFERENCES categories(id),

    -- Pricing and inventory
    price_cents INTEGER NOT NULL CHECK (price_cents >= 0),
    in_stock BOOLEAN DEFAULT true,
    stock_quantity INTEGER DEFAULT 0,

    -- Full-Text Search: tsvector column
    -- Combines name (weight A) and description (weight B) for relevance ranking
    search_vector tsvector,

    -- Semantic Search: vector embeddings (1536 dimensions for OpenAI text-embedding-3-small)
    -- This will store the embedding of the full product description
    embedding vector(1536),

    -- Metadata
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================================
-- Generated Column for FTS (Alternative Approach)
-- ============================================================================
-- Instead of manually maintaining search_vector, you can use a generated column
-- Uncomment this if you prefer automatic tsvector updates:
--
-- ALTER TABLE products
--   ADD COLUMN search_vector_generated tsvector
--   GENERATED ALWAYS AS (
--     setweight(to_tsvector('english', coalesce(name, '')), 'A') ||
--     setweight(to_tsvector('english', coalesce(description, '')), 'B')
--   ) STORED;

-- ============================================================================
-- Indexes for Full-Text Search
-- ============================================================================

-- GIN index for full-text search on tsvector column
CREATE INDEX products_search_vector_idx
    ON products
    USING GIN (search_vector);

-- Optional: Trigram index for fuzzy matching (typo tolerance)
CREATE INDEX products_name_trgm_idx
    ON products
    USING GIN (name gin_trgm_ops);

-- ============================================================================
-- Indexes for Vector Search
-- ============================================================================

-- For small datasets (<100K rows), you can start without an index
-- Vector similarity search will use sequential scan

-- For larger datasets, create an HNSW index after loading data:
-- CREATE INDEX products_embedding_idx
--     ON products
--     USING hnsw (embedding vector_cosine_ops)
--     WITH (m = 16, ef_construction = 64);
--
-- HNSW parameters:
-- - m: max connections per layer (16 is good default, higher = better recall but slower build)
-- - ef_construction: size of dynamic candidate list (64-200, higher = better quality but slower build)

-- ============================================================================
-- Indexes for Faceted Filtering
-- ============================================================================

-- Single-column indexes for bitmap AND operations
CREATE INDEX products_brand_id_idx ON products(brand_id);
CREATE INDEX products_category_id_idx ON products(category_id);
CREATE INDEX products_price_cents_idx ON products(price_cents);
CREATE INDEX products_in_stock_idx ON products(in_stock) WHERE in_stock = true;

-- Covering index for price sorting with common fields
CREATE INDEX products_price_covering_idx
    ON products(price_cents)
    INCLUDE (name, brand_id, category_id, in_stock);

-- ============================================================================
-- Trigger Function to Auto-Update search_vector
-- ============================================================================

CREATE OR REPLACE FUNCTION products_search_vector_update()
RETURNS TRIGGER AS $$
BEGIN
    -- Combine name (weight A) and description (weight B)
    -- Weight A = highest relevance, B = medium, C = low, D = lowest
    NEW.search_vector :=
        setweight(to_tsvector('english', coalesce(NEW.name, '')), 'A') ||
        setweight(to_tsvector('english', coalesce(NEW.description, '')), 'B');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER products_search_vector_trigger
    BEFORE INSERT OR UPDATE OF name, description
    ON products
    FOR EACH ROW
    EXECUTE FUNCTION products_search_vector_update();

-- ============================================================================
-- Trigger Function to Auto-Update updated_at
-- ============================================================================

CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER products_updated_at_trigger
    BEFORE UPDATE ON products
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at();

-- ============================================================================
-- Helper Views
-- ============================================================================

-- View with denormalized brand and category names for easier querying
CREATE OR REPLACE VIEW products_enriched AS
SELECT
    p.id,
    p.sku,
    p.name,
    p.description,
    b.name AS brand_name,
    c.name AS category_name,
    c.slug AS category_slug,
    p.price_cents,
    p.price_cents / 100.0 AS price_dollars,
    p.in_stock,
    p.stock_quantity,
    p.search_vector,
    p.embedding,
    p.created_at,
    p.updated_at
FROM products p
LEFT JOIN brands b ON p.brand_id = b.id
LEFT JOIN categories c ON p.category_id = c.id;

-- ============================================================================
-- Statistics and Comments
-- ============================================================================

COMMENT ON TABLE products IS 'Product catalog with full-text and semantic search support';
COMMENT ON COLUMN products.search_vector IS 'tsvector for PostgreSQL full-text search (FTS)';
COMMENT ON COLUMN products.embedding IS 'Vector embeddings (1536-d) for semantic similarity search';

\echo '=== Schema created successfully ==='
\echo 'Next steps:'
\echo '1. Run 02-sample-data.sql to load test data'
\echo '2. Run tools/generate-embeddings to create vector embeddings (requires OpenAI API key)'
\echo '3. After loading >10K products, create HNSW index for faster vector search'
