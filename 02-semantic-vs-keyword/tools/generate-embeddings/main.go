package main

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"os"
	"time"

	_ "github.com/lib/pq"
	"github.com/pgvector/pgvector-go"
	"github.com/sashabaranov/go-openai"
)

const (
	batchSize  = 100
	maxRetries = 3
)

type Product struct {
	ID          int64
	Name        string
	Description string
}

func main() {
	// Load environment variables
	apiKey := os.Getenv("OPENAI_API_KEY")
	if apiKey == "" {
		log.Fatal("OPENAI_API_KEY environment variable is required")
	}

	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		dbURL = "postgresql://postgres:postgres@localhost:5433/search_demo?sslmode=disable"
	}

	embeddingModel := os.Getenv("EMBEDDING_MODEL")
	if embeddingModel == "" {
		embeddingModel = string(openai.SmallEmbedding3)
	}

	// Connect to database
	db, err := sql.Open("postgres", dbURL)
	if err != nil {
		log.Fatalf("Failed to connect to database: %v", err)
	}
	defer db.Close()

	// Test connection
	if err := db.Ping(); err != nil {
		log.Fatalf("Failed to ping database: %v", err)
	}

	// Initialize OpenAI client
	client := openai.NewClient(apiKey)

	// Get products without embeddings
	products, err := getProductsWithoutEmbeddings(db)
	if err != nil {
		log.Fatalf("Failed to get products: %v", err)
	}

	if len(products) == 0 {
		log.Println("All products already have embeddings!")
		return
	}

	log.Printf("Found %d products without embeddings\n", len(products))
	log.Printf("Using model: %s\n", embeddingModel)

	// Process in batches
	total := len(products)
	for i := 0; i < total; i += batchSize {
		end := i + batchSize
		if end > total {
			end = total
		}

		batch := products[i:end]
		log.Printf("Processing batch %d-%d of %d...", i+1, end, total)

		if err := processBatch(client, db, batch, embeddingModel); err != nil {
			log.Printf("Error processing batch: %v", err)
			// Continue with next batch
		}

		// Rate limiting: OpenAI has rate limits
		if end < total {
			time.Sleep(1 * time.Second)
		}
	}

	log.Println("✅ Embedding generation complete!")
}

func getProductsWithoutEmbeddings(db *sql.DB) ([]Product, error) {
	query := `
		SELECT id, name, description
		FROM products
		WHERE embedding IS NULL
		ORDER BY id
	`

	rows, err := db.Query(query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var products []Product
	for rows.Next() {
		var p Product
		if err := rows.Scan(&p.ID, &p.Name, &p.Description); err != nil {
			return nil, err
		}
		products = append(products, p)
	}

	return products, rows.Err()
}

func processBatch(client *openai.Client, db *sql.DB, products []Product, model string) error {
	// Prepare input texts
	var inputs []string
	for _, p := range products {
		// Combine name and description for embedding
		text := fmt.Sprintf("%s. %s", p.Name, p.Description)
		inputs = append(inputs, text)
	}

	// Generate embeddings with retry logic
	var resp openai.EmbeddingResponse
	var err error
	for attempt := 1; attempt <= maxRetries; attempt++ {
		resp, err = client.CreateEmbeddings(
			context.Background(),
			openai.EmbeddingRequest{
				Input: inputs,
				Model: openai.EmbeddingModel(model),
			},
		)

		if err == nil {
			break
		}

		if attempt < maxRetries {
			log.Printf("Attempt %d failed: %v. Retrying...", attempt, err)
			time.Sleep(time.Duration(attempt) * 2 * time.Second)
		}
	}

	if err != nil {
		return fmt.Errorf("failed after %d attempts: %w", maxRetries, err)
	}

	// Update database
	tx, err := db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()

	stmt, err := tx.Prepare(`
		UPDATE products
		SET embedding = $1, updated_at = NOW()
		WHERE id = $2
	`)
	if err != nil {
		return err
	}
	defer stmt.Close()

	for i, p := range products {
		if i >= len(resp.Data) {
			return fmt.Errorf("response has fewer embeddings than expected")
		}

		embedding := pgvector.NewVector(resp.Data[i].Embedding)
		if _, err := stmt.Exec(embedding, p.ID); err != nil {
			return fmt.Errorf("failed to update product %d: %w", p.ID, err)
		}
	}

	if err := tx.Commit(); err != nil {
		return err
	}

	log.Printf("  ✓ Saved %d embeddings", len(products))
	return nil
}
