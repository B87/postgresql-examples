# Fast Faceted Filtering in PostgreSQL - Code Examples

Complete working examples for the blog post: [Fast Faceted Filtering in PostgreSQL](https://www.bbarroso.page/blog/postgres-faceted-filtering)

## Quick Start

```bash
# Start PostgreSQL with Docker
docker-compose up -d

# Wait for PostgreSQL to be ready
sleep 5

# Run the setup (creates schema + sample data)
psql postgresql://postgres:postgres@localhost:5432/faceted_demo -f 01-schema.sql
psql postgresql://postgres:postgres@localhost:5432/faceted_demo -f 02-sample-data.sql

# Try example queries
psql postgresql://postgres:postgres@localhost:5432/faceted_demo -f 03-basic-queries.sql

# Run performance tests
psql postgresql://postgres:postgres@localhost:5432/faceted_demo -f 04-performance-tests.sql
```

## What's Included

### Core Files

* **`docker-compose.yml`** - PostgreSQL 16 with proper settings for testing
* **`01-schema.sql`** - Complete schema with all index strategies
* **`02-sample-data.sql`** - 100K+ products with realistic data distribution
* **`03-basic-queries.sql`** - Common filtering patterns
* **`04-performance-tests.sql`** - Query plan analysis and benchmarks

### Advanced Patterns

* **`05-jsonb-patterns.sql`** - JSONB with generated columns
* **`06-gin-token-array.sql`** - GIN index for massive equality facets
* **`07-denormalized-doc.sql`** - Fast retrieval with JSONB documents
* **`08-partitioning.sql`** - Partitioning by market/status
* **`09-facet-counts.sql`** - Computing facet counts efficiently
* **`10-monitoring.sql`** - Performance monitoring queries

## Example Queries Covered

### Basic Filtering

* Single brand + price range
* Multiple brands + multiple types
* Boolean filters (in\_stock)
* NULL handling for optional attributes

### Advanced Filtering

* JSONB attributes with containment
* Generated columns for numeric JSONB ranges
* GIN token arrays for equality facets
* Filtered searches with multiple numeric ranges

### Performance Patterns

* Bitmap index scans
* Covering indexes
* Partial indexes
* BRIN for clustered data
* Materialized views for facet counts

## Database Connection

Default connection string:

```
postgresql://postgres:postgres@localhost:5432/faceted_demo
```

Or use `psql` directly:

```bash
psql -h localhost -U postgres -d faceted_demo
```

## Schema Overview

```
brand              -- Brand lookup table
product_type       -- Product type/category lookup
product            -- Main product table (normalized)
product_attribute  -- EAV table for dynamic attributes
```

## Sample Data

The sample data includes:

* 20 brands (Apple, Dell, Lenovo, etc.)
* 10 product types (Laptop, Desktop, Tablet, etc.)
* 100,000 products with varied attributes
* Realistic price distribution ($100 - $3000)
* Stock status (70% in stock)
* JSONB attributes (color, storage, RAM, etc.)

## Testing Different Index Strategies

Each SQL file demonstrates different techniques:

1. **Single-column indexes** - Let Postgres combine them with Bitmap AND
2. **Composite indexes** - When you have consistent filter prefixes
3. **Generated columns** - Extract JSONB into typed columns
4. **GIN indexes** - For containment and array operations
5. **Partial indexes** - For global predicates (in\_stock = true)
6. **BRIN indexes** - For clustered/append-only data
7. **Covering indexes** - Include columns to avoid heap lookups

## Performance Benchmarks

Run `04-performance-tests.sql` to see:

* Query plan analysis with EXPLAIN (ANALYZE, BUFFERS)
* Comparison of different index strategies
* Impact of selectivity on index usage
* Bitmap AND vs Sequential scans

Expected performance on the sample dataset:

* Simple filters (1-2 conditions): < 5ms
* Complex filters (5+ conditions): < 20ms
* Facet count aggregations: < 50ms
* Full catalog scan with sorts: < 100ms

## Troubleshooting

**Connection refused:**

```bash
docker-compose ps  # Check if container is running
docker-compose logs  # Check for errors
```

**Slow queries:**

```sql
-- Check if statistics are up to date
ANALYZE product;

-- Check index usage
SELECT * FROM pg_stat_user_indexes WHERE schemaname = 'public';
```

**Reset and reload:**

```bash
docker-compose down -v
docker-compose up -d
sleep 5
# Re-run setup scripts
```

## Related Examples

* **02-semantic-vs-keyword/** - Adding text search to these filters
* **03-pgvector-deep-dive/** - Vector similarity with metadata filters

## Blog Post Reference

Read the full guide: [Fast Faceted Filtering in PostgreSQL](https://www.bbarroso.page/blog/postgres-faceted-filtering)

Topics covered:

* Index strategy for multiple filters
* JSONB vs typed columns for dynamic attributes
* Partitioning for large datasets
* Facet count optimization
* Performance monitoring
