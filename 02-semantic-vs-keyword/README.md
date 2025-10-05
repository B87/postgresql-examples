# Semantic vs Keyword Search in PostgreSQL

Complete code examples for comparing **lexical (full-text search)**, **semantic (vector)**, and **hybrid** search approaches in PostgreSQL.

📖 **Blog post:** [Semantic vs Keyword Search](https://www.bbarroso.page/blog/semantic-vs-keyword-search)

## What You'll Learn

* **Full-Text Search (FTS):** Fast keyword matching with PostgreSQL's built-in capabilities
* **Semantic Search:** Understanding meaning and concepts using pgvector embeddings
* **Hybrid Search:** Combining both with Reciprocal Rank Fusion (RRF) for best results
* **When to use each approach** based on your use case
* **Quality metrics** to measure and compare search effectiveness

## Quick Start

### 1. Start PostgreSQL with pgvector

```bash
docker compose up -d
```

This starts PostgreSQL 18 with pgvector extension on port **5433**.

### 2. Load Schema and Data

```bash
psql -h localhost -p 5433 -U postgres -d search_demo -f 01-schema.sql
psql -h localhost -p 5433 -U postgres -d search_demo -f 02-sample-data.sql
```

Or use the interactive runner:

```bash
./run-all.sh
```

### 3. Generate Embeddings

**Option A: OpenAI API** (recommended, ~$0.001 cost for sample data)

```bash
# Set your API key
export OPENAI_API_KEY=sk-your-key-here

# Generate embeddings
cd tools/generate-embeddings
go run main.go
```

**Option B: Skip embeddings** and test FTS-only examples first

### 4. Run Examples

```bash
# Full-text search
psql -h localhost -p 5433 -U postgres -d search_demo -f 03-fts-lexical.sql

# Semantic search (requires embeddings)
psql -h localhost -p 5433 -U postgres -d search_demo -f 04-vector-semantic.sql

# Hybrid RRF (requires embeddings)
psql -h localhost -p 5433 -U postgres -d search_demo -f 05-hybrid-rrf.sql
```

Or run all interactively:

```bash
./run-all.sh  # Interactive menu
```

## File Structure

```
02-semantic-vs-keyword/
├── README.md                          # This file
├── docker-compose.yml                 # PostgreSQL 18 + pgvector
├── init-db.sh                         # Extension initialization
├── .env.example                       # Environment template
├── run-all.sh                         # Interactive example runner
│
├── 01-schema.sql                      # Schema with tsvector + vector columns
├── 02-sample-data.sql                 # ~15 products with rich descriptions
├── 03-fts-lexical.sql                 # Full-text search examples
├── 04-vector-semantic.sql             # Semantic vector search examples
├── 05-hybrid-rrf.sql                  # Reciprocal Rank Fusion (RRF)
├── 06-filtered-search.sql             # Combining search with filters
├── 07-performance-comparison.sql      # Benchmark FTS vs vector vs hybrid
├── 08-quality-metrics.sql             # Recall, precision, MRR, NDCG
│
└── tools/
    └── generate-embeddings/           # Go CLI for embedding generation
        ├── main.go
        ├── go.mod
        └── README.md
```

## Example Queries

### Full-Text Search (Lexical)

```sql
-- Simple keyword search
SELECT name, ts_rank(search_vector, query) AS rank
FROM products,
     plainto_tsquery('english', 'laptop programming') AS query
WHERE search_vector @@ query
ORDER BY rank DESC
LIMIT 10;
```

**Strengths:**

* ✅ Fast (GIN indexes)
* ✅ Exact keyword matching with stemming
* ✅ Boolean operators (AND, OR, NOT)

**Weaknesses:**

* ❌ No synonym understanding
* ❌ Cannot match concepts
* ❌ Requires "right" keywords

### Semantic Search (Vector)

```sql
-- Conceptual similarity search
WITH query_embedding AS (
    SELECT embedding FROM products WHERE sku = 'LAPTOP-001'
)
SELECT
    name,
    1 - (embedding <=> qe.embedding) AS similarity
FROM products p, query_embedding qe
WHERE p.embedding IS NOT NULL
ORDER BY p.embedding <=> qe.embedding
LIMIT 10;
```

**Strengths:**

* ✅ Understands meaning and concepts
* ✅ Automatic synonym handling
* ✅ Matches user intent

**Weaknesses:**

* ❌ Requires embedding generation (cost/compute)
* ❌ Less explainable
* ❌ May miss exact keyword matches

### Hybrid Search (RRF)

```sql
-- Combine FTS and semantic with Reciprocal Rank Fusion
SELECT * FROM hybrid_search_rrf(
    'laptop for software development',
    query_embedding_vector,
    k := 60,        -- RRF parameter
    max_results := 20
);
```

**Strengths:**

* ✅ Best of both worlds
* ✅ Better recall than either alone
* ✅ Robust score normalization

**Use when:**

* Diverse query types (exact + conceptual)
* Users might use different terminology
* Maximum recall is important

## Decision Guide

### Use **FTS** when:

* Exact keyword matching is critical (legal docs, code search)
* Users know precise terminology
* Low latency is essential
* No embedding generation possible

### Use **Semantic** when:

* Users describe what they want (product discovery)
* Synonym/concept matching needed
* Cross-language search
* Recommendation systems

### Use **Hybrid** when:

* Diverse user base (experts + novices)
* Both exact and fuzzy matching needed
* Maximum coverage required
* You have resources for embeddings

## Performance

On the sample dataset (15 products):

| Method  | Query Time | Index Type   | Strengths                    |
|---------|-----------|--------------|------------------------------|
| FTS     | ~2ms      | GIN          | Fast, exact keywords         |
| Vector  | ~15ms     | Sequential   | Conceptual matching          |
| Vector  | ~5ms      | HNSW         | Fast after index creation    |
| Hybrid  | ~20ms     | Both         | Best recall                  |

**Scaling recommendations:**

* **<10K products:** FTS or hybrid without HNSW index
* **10K-100K:** Add HNSW index for vector search
* **>100K:** Tune HNSW parameters (`m`, `ef_construction`)

## Creating HNSW Index

After loading >10K products:

```sql
CREATE INDEX products_embedding_idx
    ON products
    USING hnsw (embedding vector_cosine_ops)
    WITH (m = 16, ef_construction = 64);
```

Parameters:

* **m:** Max connections per layer (16 = good default)
* **ef\_construction:** Build quality (64-200, higher = better recall but slower)

## Quality Metrics

The examples include functions to measure:

* **Recall@K:** Coverage of relevant results in top K
* **Precision@K:** Accuracy of top K results
* **MRR:** Mean Reciprocal Rank (first relevant position)
* **NDCG:** Ranking quality with graded relevance
* **Zero-result rate:** Search robustness

See `08-quality-metrics.sql` for implementation.

## Cost Estimation

### OpenAI Embeddings

Using `text-embedding-3-small`:

* **Rate:** $0.02 per 1M tokens
* **Sample data (15 products):** ~$0.000003 (negligible)
* **1000 products:** ~$0.001
* **100K products:** ~$0.10

### Alternatives

**Free local models:**

* `sentence-transformers/all-MiniLM-L6-v2` (384-dim)
* `BAAI/bge-small-en-v1.5` (384-dim)
* `Ollama` with embedding support

Trade-offs:

* ✅ Free, private
* ❌ Slightly lower quality
* ❌ Requires GPU for speed

## Troubleshooting

### Connection refused

```bash
docker compose up -d
docker compose ps  # Check status
```

### No embeddings

```sql
SELECT COUNT(*) FROM products WHERE embedding IS NOT NULL;
```

If 0, run `tools/generate-embeddings`

### Slow vector search

Create HNSW index (see above) after loading data

### FTS not finding results

Check tsvector is populated:

```sql
SELECT COUNT(*) FROM products WHERE search_vector IS NOT NULL;
```

## Related Examples

* **[Post #1: Fast Faceted Filtering](/examples/01-faceted-filtering)** - Metadata filtering strategies
* **[Post #3: pgvector Deep Dive](/examples/03-pgvector-deep-dive)** - Advanced vector search & RAG

## Architecture

```
┌─────────────────────────────────────────────┐
│          User Query: "laptop for work"       │
└─────────────────────────────────────────────┘
                      │
        ┌─────────────┴─────────────┐
        │                           │
        ▼                           ▼
┌──────────────┐          ┌──────────────────┐
│  FTS Query   │          │ Vector Query     │
│              │          │                  │
│ ts_query()   │          │ Get embedding    │
│ GIN index    │          │ Cosine distance  │
│              │          │ HNSW/seq scan    │
└──────┬───────┘          └────────┬─────────┘
       │                           │
       │  Top 100 results          │  Top 100 results
       │                           │
       └─────────────┬─────────────┘
                     ▼
         ┌──────────────────────┐
         │ Reciprocal Rank      │
         │ Fusion (RRF)         │
         │                      │
         │ Combine by rank      │
         │ position, not score  │
         └──────────┬───────────┘
                    ▼
         ┌──────────────────────┐
         │  Final Results       │
         │  Sorted by RRF score │
         └──────────────────────┘
```

## Next Steps

1. **Try your own data:** Replace sample products with your catalog
2. **Tune RRF parameter k:** Test values 20-100 to find optimal balance
3. **Add filters:** Combine search with faceted filtering (see Post #1)
4. **Production setup:** Add connection pooling, caching, monitoring
5. **A/B test:** Compare methods with real user queries and click-through data

## Resources

* **PostgreSQL FTS Docs:** https://www.postgresql.org/docs/current/textsearch.html
* **pgvector GitHub:** https://github.com/pgvector/pgvector
* **OpenAI Embeddings:** https://platform.openai.com/docs/guides/embeddings
* **RRF Paper:** https://plg.uwaterloo.ca/~gvcormac/cormacksigir09-rrf.pdf

## Contributing

Found an issue or have a suggestion? Open an issue at:
https://github.com/B87/postgres-search-examples/issues
