#!/bin/bash
# =============================================================================
# run-all.sh - Interactive runner for semantic vs keyword search examples
# =============================================================================

set -e

# Load environment variables from .env file if it exists
if [ -f ".env" ]; then
    echo "Loading environment variables from .env file..."
    set -a  # automatically export all variables
    source .env
    set +a  # turn off automatic export
    echo "✅ Environment variables loaded"
fi

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Database connection
DB_HOST=${DB_HOST:-localhost}
DB_PORT=${DB_PORT:-5433}
DB_NAME=${DB_NAME:-search_demo}
DB_USER=${DB_USER:-postgres}
DB_PASS=${DB_PASS:-postgres}

# Set PGPASSWORD to avoid password prompts
export PGPASSWORD="$DB_PASS"

PSQL="psql -h $DB_HOST -p $DB_PORT -U $DB_USER -d $DB_NAME"

echo -e "${BLUE}=================================${NC}"
echo -e "${BLUE}Semantic vs Keyword Search Examples${NC}"
echo -e "${BLUE}=================================${NC}"
echo ""

# Check if PostgreSQL is running
if ! $PSQL -c '\q' 2>/dev/null; then
    echo -e "${RED}❌ Cannot connect to PostgreSQL${NC}"
    echo -e "${YELLOW}Make sure Docker Compose is running:${NC}"
    echo -e "   docker compose up -d"
    exit 1
fi

echo -e "${GREEN}✅ Connected to PostgreSQL${NC}"
echo ""

# Function to run SQL file
run_sql_file() {
    local file=$1
    local description=$2

    echo -e "${BLUE}===${NC} $description ${BLUE}===${NC}"
    echo -e "${YELLOW}Running: $file${NC}"
    echo ""

    $PSQL -f "$file"

    echo ""
    echo -e "${GREEN}✅ Completed: $description${NC}"
    echo ""
}

# Function to prompt user
prompt_continue() {
    local message=$1
    echo -e "${YELLOW}$message${NC}"
    read -p "Press Enter to continue or Ctrl+C to exit..."
    echo ""
}

# Main menu
show_menu() {
    echo -e "${BLUE}=== Example Menu ===${NC}"
    echo "1. Setup schema and load data"
    echo "2. Generate embeddings (requires OpenAI API key or local model)"
    echo "3. Run full-text search (FTS) examples"
    echo "4. Run semantic vector search examples"
    echo "5. Run hybrid RRF search examples"
    echo "6. Run filtered search examples"
    echo "7. Run performance comparison"
    echo "8. Run quality metrics"
    echo "9. Run ALL examples (complete walkthrough)"
    echo "0. Exit"
    echo ""
}

# Setup schema and data
setup_database() {
    run_sql_file "01-schema.sql" "Creating schema with FTS and vector support"
    run_sql_file "02-sample-data.sql" "Loading sample product data"
    echo -e "${GREEN}✅ Database setup complete!${NC}"
    echo ""
}

# Generate embeddings
generate_embeddings() {
    echo -e "${BLUE}=== Generating Embeddings ===${NC}"
    echo ""
    echo -e "${YELLOW}Choose embedding generation method:${NC}"
    echo "1. OpenAI API (fast, high quality, costs ~$0.001)"
    echo "2. Skip (embeddings already generated)"
    echo ""
    read -p "Choice (1-2): " embed_choice

    case $embed_choice in
        1)
            if [ -z "$OPENAI_API_KEY" ]; then
                echo -e "${YELLOW}⚠️  OPENAI_API_KEY not set${NC}"
                echo "Please set your API key:"
                echo "  export OPENAI_API_KEY=sk-your-key-here"
                echo "Or add it to your .env file:"
                echo "  echo 'OPENAI_API_KEY=sk-your-key-here' >> .env"
                echo ""
                echo -e "${YELLOW}Current environment variables:${NC}"
                echo "OPENAI_API_KEY: ${OPENAI_API_KEY:-'not set'}"
                return 1
            fi
            echo ""
            echo -e "${YELLOW}Generating embeddings with OpenAI...${NC}"
            cd tools/generate-embeddings
            if [ ! -d "vendor" ] && [ ! -f "go.sum" ]; then
                echo "Installing Go dependencies..."
                go mod download
            fi
            # Set DATABASE_URL with SSL disabled for local development
            export DATABASE_URL="postgresql://$DB_USER:$DB_PASS@$DB_HOST:$DB_PORT/$DB_NAME?sslmode=disable"
            go run main.go
            cd ../..
            echo -e "${GREEN}✅ Embeddings generated!${NC}"
            ;;
        2)
            echo -e "${YELLOW}Skipping embedding generation${NC}"
            ;;
        *)
            echo -e "${RED}Invalid choice${NC}"
            return 1
            ;;
    esac
    echo ""
}

# Run all examples
run_all() {
    setup_database
    prompt_continue "Schema and data loaded. Ready to generate embeddings?"

    generate_embeddings
    prompt_continue "Embeddings ready. Starting search examples..."

    run_sql_file "03-fts-lexical.sql" "Full-Text Search (Lexical) Examples"
    prompt_continue "Completed FTS examples. Continue to semantic search?"

    run_sql_file "04-vector-semantic.sql" "Semantic Vector Search Examples"
    prompt_continue "Completed semantic examples. Continue to hybrid search?"

    run_sql_file "05-hybrid-rrf.sql" "Hybrid RRF Search Examples"
    prompt_continue "Completed hybrid examples. Continue to filtered search?"

    run_sql_file "06-filtered-search.sql" "Filtered Search Examples"
    prompt_continue "Completed filtered search. Continue to performance comparison?"

    run_sql_file "07-performance-comparison.sql" "Performance Comparison"
    prompt_continue "Completed performance tests. Continue to quality metrics?"

    run_sql_file "08-quality-metrics.sql" "Quality Metrics"

    echo ""
    echo -e "${GREEN}🎉 Completed all examples!${NC}"
    echo ""
}

# Main loop
while true; do
    show_menu
    read -p "Enter choice (0-9): " choice

    case $choice in
        1)
            setup_database
            ;;
        2)
            generate_embeddings
            ;;
        3)
            run_sql_file "03-fts-lexical.sql" "Full-Text Search (Lexical) Examples"
            ;;
        4)
            run_sql_file "04-vector-semantic.sql" "Semantic Vector Search Examples"
            ;;
        5)
            run_sql_file "05-hybrid-rrf.sql" "Hybrid RRF Search Examples"
            ;;
        6)
            run_sql_file "06-filtered-search.sql" "Filtered Search Examples"
            ;;
        7)
            run_sql_file "07-performance-comparison.sql" "Performance Comparison"
            ;;
        8)
            run_sql_file "08-quality-metrics.sql" "Quality Metrics"
            ;;
        9)
            run_all
            ;;
        0)
            echo -e "${BLUE}Goodbye!${NC}"
            exit 0
            ;;
        *)
            echo -e "${RED}Invalid choice. Please enter 0-9.${NC}"
            ;;
    esac

    echo ""
    prompt_continue "Ready for next action?"
done
