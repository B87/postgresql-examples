# PostgreSQL Search Series - Code Examples

Complete working examples for the [PostgreSQL Search blog series](https://www.bbarroso.page/blog/) by Bernat Barroso.

## 📚 Series Overview

A comprehensive three-part series on building production search systems with PostgreSQL, from basic filtering to advanced hybrid semantic search.

### Posts in the Series

1. **[Fast Faceted Filtering in PostgreSQL](https://www.bbarroso.page/blog/postgres-faceted-filtering)** ✅
   * Metadata-driven filtering (brand, price, specs)
   * Index strategies for multiple filters
   * JSONB dynamic attributes
   * Performance optimization
   * [📁 Examples](./01-faceted-filtering/)

2. **Semantic vs Keyword Search in PostgreSQL** ✅
   * Decision framework: lexical vs semantic vs hybrid
   * PostgreSQL Full-Text Search (FTS)
   * pgvector basics
   * Hybrid search with RRF
   * [📁 Examples](./02-semantic-vs-keyword/)

3. **[Semantic Search with pgvector](https://www.bbarroso.page/blog/pgvector-semantic-search)** ✅
   * pgvector deep dive
   * Embedding generation
   * HNSW vs IVFFlat indexes
   * RAG implementation
   * [📁 Examples](./03-pgvector-deep-dive/) (Coming soon)

## 🚀 Quick Start

Each example directory includes:

* Docker Compose setup for PostgreSQL
* Complete schema with indexes
* Sample data generation
* Query examples with explanations
* Performance benchmarks
* Monitoring queries

```bash
# Choose your example directory
cd 01-faceted-filtering/

# Start PostgreSQL
docker-compose up -d

# Run setup
psql postgresql://postgres:postgres@localhost:5432/faceted_demo -f 01-schema.sql
psql postgresql://postgres:postgres@localhost:5432/faceted_demo -f 02-sample-data.sql

# Try examples
./run-all.sh
```

## 📖 What You'll Learn

### Part 1: Faceted Filtering

* **Indexing strategies**: Single-column vs composite indexes
* **Bitmap scans**: How PostgreSQL combines multiple indexes
* **JSONB patterns**: Generated columns vs expression indexes
* **GIN indexes**: Token arrays for equality facets
* **Partitioning**: When and how to partition large catalogs
* **Facet counts**: Computing available filters efficiently

### Part 2: Search Strategy

* **Lexical search**: PostgreSQL FTS with `tsvector` and `tsquery`
* **Semantic search**: Vector similarity with cosine distance
* **Hybrid search**: Reciprocal Rank Fusion (RRF)
* **Decision framework**: Choosing the right approach
* **Quality metrics**: Measuring search effectiveness

### Part 3: pgvector Deep Dive

* **Embeddings**: OpenAI API vs local models
* **Index types**: HNSW vs IVFFlat performance tradeoffs
* **Parameter tuning**: Optimizing for speed vs accuracy
* **RAG systems**: Retrieval-Augmented Generation patterns
* **Chunking**: Strategies for long documents
* **Production**: Caching, batching, and monitoring

## 🎯 Use Cases Covered

* **E-commerce**: Product catalogs with filters + search
* **Documentation**: Knowledge bases with Q&A
* **Real estate**: Property search with location + amenities
* **Job boards**: Job listings with salary + skills
* **SaaS dashboards**: Records with complex filtering

## 🛠️ Prerequisites

* Docker & Docker Compose
* PostgreSQL 16+ (included in Docker setup)
* psql client (or any PostgreSQL client)
* Basic SQL knowledge

## 🔗 Related Resources

### Blog Posts

* [Fast Faceted Filtering in PostgreSQL](https://www.bbarroso.page/blog/postgres-faceted-filtering)
* [Semantic Search with pgvector](https://www.bbarroso.page/blog/pgvector-semantic-search)

### PostgreSQL Documentation

* [Indexes](https://www.postgresql.org/docs/current/indexes.html)
* [JSONB Functions](https://www.postgresql.org/docs/current/functions-json.html)
* [Full-Text Search](https://www.postgresql.org/docs/current/textsearch.html)

### Extensions

* [pgvector](https://github.com/pgvector/pgvector) - Vector similarity search

## 🤝 Contributing

This is a companion repository for the blog series. If you find issues or have suggestions:

1. Check existing examples
2. Try the query patterns yourself
3. Open an issue with details
4. Share your use case

## 📝 License

MIT License - See individual example directories for details.

***

**Note**: This repository is a work in progress. Examples for posts #2 and #3 will be added as those posts are published.
