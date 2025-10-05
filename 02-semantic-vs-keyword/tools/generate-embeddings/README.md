# Generate Embeddings Tool

Simple CLI tool to generate vector embeddings for products using OpenAI's API.

## Prerequisites

- Go 1.21+
- OpenAI API key
- PostgreSQL database with products loaded

## Setup

1. **Get OpenAI API key** from https://platform.openai.com/api-keys

2. **Copy environment template:**
   ```bash
   cp ../../.env.example ../../.env
   ```

3. **Add your API key to `.env`:**
   ```bash
   OPENAI_API_KEY=sk-your-actual-key-here
   ```

4. **Install dependencies:**
   ```bash
   go mod download
   ```

## Usage

### Basic usage (from tools/generate-embeddings directory):

```bash
source ../../.env
go run main.go
```

### Or build and run:

```bash
go build -o generate-embeddings
source ../../.env
./generate-embeddings
```

## How It Works

1. Queries PostgreSQL for products without embeddings
2. Combines product name + description into text
3. Sends batches of 100 products to OpenAI API
4. Generates 1536-dimensional embeddings using `text-embedding-3-small`
5. Saves embeddings back to PostgreSQL

## Configuration

Environment variables (see `../../.env.example`):

- `OPENAI_API_KEY` - Your OpenAI API key (required)
- `DATABASE_URL` - PostgreSQL connection string (default: localhost:5433)
- `EMBEDDING_MODEL` - OpenAI model to use (default: text-embedding-3-small)

## Cost Estimation

Using `text-embedding-3-small`:
- **Cost:** ~$0.02 per 1M tokens
- **Example:** 100 products × 500 words avg = ~50K tokens = **$0.001** (less than 1 cent)

## Performance

- Processes ~100 products/second (limited by OpenAI API)
- Batches of 100 for efficiency
- Automatic retry logic for transient failures
- Rate limiting to respect API limits

## Troubleshooting

### Error: "OPENAI_API_KEY environment variable is required"
Make sure you've sourced the .env file: `source ../../.env`

### Error: "connection refused"
Ensure PostgreSQL is running: `docker compose up -d` from parent directory

### Rate limit errors
The tool includes automatic retries and rate limiting. If you hit limits, wait a minute and run again.

## Alternative: Local Models

For cost-free embeddings, consider local models:
- **sentence-transformers** (Python, Hugging Face)
- **ONNX Runtime** (Go, local inference)
- **Ollama** (Local LLM with embedding support)

Example with sentence-transformers (Python):
```python
from sentence_transformers import SentenceTransformer
model = SentenceTransformer('all-MiniLM-L6-v2')
embeddings = model.encode(["Product description..."])
```

Trade-offs:
- ✅ Free (no API costs)
- ✅ Privacy (data stays local)
- ❌ Slightly lower quality than OpenAI
- ❌ Requires GPU for best performance
