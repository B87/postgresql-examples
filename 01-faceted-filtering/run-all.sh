#!/bin/bash
# Run all faceted filtering examples in sequence

set -e  # Exit on error

DB_URL="postgresql://postgres:postgres@localhost:5432/faceted_demo"

echo "========================================="
echo "PostgreSQL Faceted Filtering Examples"
echo "========================================="
echo ""

# Check if PostgreSQL is running
echo "Checking PostgreSQL connection..."
if ! psql "$DB_URL" -c "SELECT 1" > /dev/null 2>&1; then
    echo "❌ Error: Cannot connect to PostgreSQL"
    echo "Make sure PostgreSQL is running:"
    echo "  docker compose up -d"
    exit 1
fi

echo "✅ PostgreSQL connection OK"
echo ""

# Ask if user wants to reset database
read -p "Reset database and reload data? (y/N): " -n 1 -r
echo ""
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "Resetting database..."
    psql "$DB_URL" -f 01-schema.sql
    psql "$DB_URL" -f 02-sample-data.sql
    echo ""
fi

# Menu for what to run
echo "What would you like to run?"
echo ""
echo "1) All examples (03-10)"
echo "2) Basic queries only (03)"
echo "3) Performance tests only (04)"
echo "4) JSONB patterns (05)"
echo "5) Facet counts (09)"
echo "6) Monitoring queries (10)"
echo "7) Custom selection"
echo ""
read -p "Enter choice (1-7): " -n 1 -r choice
echo ""
echo ""

case $choice in
    1)
        echo "Running all examples..."
        echo ""
        for i in {03..10}; do
            file=$(ls ${i}-*.sql 2>/dev/null | head -1)
            if [ -f "$file" ]; then
                echo "========================================="
                echo "Running: $file"
                echo "========================================="
                psql "$DB_URL" -f "$file"
                echo ""
                read -p "Press Enter to continue to next file..."
                echo ""
            fi
        done
        ;;
    2)
        psql "$DB_URL" -f 03-basic-queries.sql
        ;;
    3)
        psql "$DB_URL" -f 04-performance-tests.sql
        ;;
    4)
        psql "$DB_URL" -f 05-jsonb-patterns.sql
        ;;
    5)
        psql "$DB_URL" -f 09-facet-counts.sql
        ;;
    6)
        psql "$DB_URL" -f 10-monitoring.sql
        ;;
    7)
        echo "Available files:"
        ls [0-9][0-9]-*.sql
        echo ""
        read -p "Enter filename: " filename
        if [ -f "$filename" ]; then
            psql "$DB_URL" -f "$filename"
        else
            echo "File not found: $filename"
            exit 1
        fi
        ;;
    *)
        echo "Invalid choice"
        exit 1
        ;;
esac

echo ""
echo "========================================="
echo "✅ Done!"
echo "========================================="
echo ""
echo "To run queries manually:"
echo "  psql $DB_URL"
echo ""
echo "To stop PostgreSQL:"
echo "  docker compose down"
echo ""
