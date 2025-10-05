#!/bin/bash
set -e

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- Enable required extensions
    CREATE EXTENSION IF NOT EXISTS vector;
    CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
    CREATE EXTENSION IF NOT EXISTS pg_trgm;

    -- Create schema for examples
    CREATE SCHEMA IF NOT EXISTS search;

    -- Grant permissions
    GRANT ALL PRIVILEGES ON SCHEMA search TO $POSTGRES_USER;
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA search TO $POSTGRES_USER;
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA search TO $POSTGRES_USER;

    -- Set default text search configuration to English
    ALTER DATABASE $POSTGRES_DB SET default_text_search_config = 'pg_catalog.english';

    NOTIFY "PostgreSQL initialized with pgvector, pg_stat_statements, and pg_trgm extensions";
EOSQL

echo "Database initialization complete!"
