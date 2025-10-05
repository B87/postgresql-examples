-- Fast Faceted Filtering in PostgreSQL - Sample Data
-- Generates 100K+ products with realistic distributions

\echo 'Generating sample data...'

-- Insert brands
INSERT INTO brand (name) VALUES
  ('Apple'),
  ('Dell'),
  ('HP'),
  ('Lenovo'),
  ('Asus'),
  ('Acer'),
  ('Microsoft'),
  ('Samsung'),
  ('LG'),
  ('Sony'),
  ('Toshiba'),
  ('MSI'),
  ('Razer'),
  ('Alienware'),
  ('Gigabyte'),
  ('Corsair'),
  ('Logitech'),
  ('SteelSeries'),
  ('HyperX'),
  ('Cooler Master');

\echo 'Inserted brands'

-- Insert product types
INSERT INTO product_type (name) VALUES
  ('Laptop'),
  ('Desktop'),
  ('Tablet'),
  ('Monitor'),
  ('Keyboard'),
  ('Mouse'),
  ('Headset'),
  ('Webcam'),
  ('Speaker'),
  ('Microphone');

\echo 'Inserted product types'

-- Generate 100,000 products with varied distributions
-- Using generate_series for efficient bulk insert
INSERT INTO product (
  brand_id,
  type_id,
  name,
  price_cents,
  weight_kg,
  in_stock,
  attrs,
  created_at
)
SELECT
  -- Brand: weighted distribution (some brands more common)
  (CASE
    WHEN random() < 0.15 THEN 1  -- Apple: 15%
    WHEN random() < 0.30 THEN 2  -- Dell: 15%
    WHEN random() < 0.45 THEN 3  -- HP: 15%
    ELSE (4 + random() * 16)::int  -- Others: 55% distributed across brands 4-19
  END),

  -- Product type: weighted distribution
  (CASE
    WHEN random() < 0.30 THEN 1  -- Laptop: 30%
    WHEN random() < 0.50 THEN 2  -- Desktop: 20%
    WHEN random() < 0.65 THEN 3  -- Tablet: 15%
    ELSE (4 + random() * 6)::int  -- Others: 35% distributed across types 4-9
  END),

  -- Product name
  'Product ' || i || ' - ' ||
  (CASE (random() * 5)::int
    WHEN 0 THEN 'Pro'
    WHEN 1 THEN 'Plus'
    WHEN 2 THEN 'Max'
    WHEN 3 THEN 'Elite'
    ELSE 'Standard'
  END),

  -- Price: log-normal distribution ($100 - $3000)
  (10000 + (random() * random() * 290000))::int,

  -- Weight: varies by product type
  (random() * 10 + 0.5)::numeric(10,2),

  -- In stock: 70% in stock
  random() < 0.70,

  -- JSONB attributes with varied presence
  jsonb_build_object(
    'color',
    (CASE (random() * 6)::int
      WHEN 0 THEN 'Black'
      WHEN 1 THEN 'Silver'
      WHEN 2 THEN 'White'
      WHEN 3 THEN 'Gray'
      WHEN 4 THEN 'Blue'
      ELSE 'Red'
    END),

    'storage_gb',
    (CASE (random() * 5)::int
      WHEN 0 THEN '256'
      WHEN 1 THEN '512'
      WHEN 2 THEN '1024'
      WHEN 3 THEN '2048'
      ELSE '128'
    END),

    'ram_gb',
    (CASE (random() * 5)::int
      WHEN 0 THEN '8'
      WHEN 1 THEN '16'
      WHEN 2 THEN '32'
      WHEN 3 THEN '64'
      ELSE '4'
    END),

    'warranty_years',
    (random() * 3 + 1)::int::text,

    'refurbished',
    (random() < 0.15)  -- 15% refurbished
  ),

  -- Created_at: distributed over last year
  now() - (random() * interval '365 days')

FROM generate_series(1, 100000) AS i;

\echo 'Inserted 100,000 products'

-- Update filters token array for GIN filtering pattern
UPDATE product
SET filters = ARRAY[
  'brand:' || brand_id::text,
  'type:' || type_id::text,
  'instock:' || in_stock::text,
  'color:' || (attrs->>'color')
];

\echo 'Generated filter tokens'

-- Update doc field with denormalized document for fast retrieval pattern
UPDATE product p
SET doc = jsonb_build_object(
  'id', p.id,
  'name', p.name,
  'brand', (SELECT jsonb_build_object('id', b.id, 'name', b.name) FROM brand b WHERE b.id = p.brand_id),
  'type', (SELECT jsonb_build_object('id', t.id, 'name', t.name) FROM product_type t WHERE t.id = p.type_id),
  'price', jsonb_build_object(
    'cents', p.price_cents,
    'dollars', round(p.price_cents / 100.0, 2),
    'formatted', '$' || round(p.price_cents / 100.0, 2)::text
  ),
  'specs', jsonb_build_object(
    'weight_kg', p.weight_kg,
    'color', p.attrs->>'color',
    'storage_gb', (p.attrs->>'storage_gb')::int,
    'ram_gb', (p.attrs->>'ram_gb')::int
  ),
  'availability', jsonb_build_object(
    'in_stock', p.in_stock,
    'status', CASE WHEN p.in_stock THEN 'available' ELSE 'out_of_stock' END
  )
);

\echo 'Generated denormalized documents'

-- Insert sample product_attribute data (EAV pattern)
-- Only for a subset of products to demonstrate the pattern
INSERT INTO product_attribute (product_id, attribute_key, num_value, text_value, bool_value)
SELECT
  p.id,
  attr.key,
  attr.num_value,
  attr.text_value,
  attr.bool_value
FROM product p
CROSS JOIN LATERAL (
  VALUES
    -- Width attribute (numeric)
    ('width_mm', (random() * 500 + 200)::numeric, NULL, NULL),
    -- Length attribute (numeric)
    ('length_mm', (random() * 700 + 300)::numeric, NULL, NULL),
    -- Display type (text)
    ('display_type', NULL,
      (CASE (random() * 3)::int
        WHEN 0 THEN 'LED'
        WHEN 1 THEN 'OLED'
        ELSE 'LCD'
      END),
      NULL
    ),
    -- Touch screen (boolean)
    ('touch_screen', NULL, NULL, random() < 0.3)
) AS attr(key, num_value, text_value, bool_value)
WHERE p.id <= 10000;  -- Only first 10K products for demo

\echo 'Inserted product attributes (EAV)'

-- Refresh materialized view for facet counts
REFRESH MATERIALIZED VIEW product_facet_counts;

\echo 'Refreshed facet counts view'

-- Update statistics for query planner
ANALYZE brand;
ANALYZE product_type;
ANALYZE product;
ANALYZE product_attribute;

\echo ''
\echo '========================================='
\echo 'Sample data generation complete!'
\echo '========================================='
\echo ''

-- Display summary statistics
\echo 'Database Statistics:'
SELECT
  'Brands' AS entity,
  count(*) AS count
FROM brand
UNION ALL
SELECT
  'Product Types',
  count(*)
FROM product_type
UNION ALL
SELECT
  'Products',
  count(*)
FROM product
UNION ALL
SELECT
  'Products In Stock',
  count(*)
FROM product
WHERE in_stock = true
UNION ALL
SELECT
  'Product Attributes (EAV)',
  count(*)
FROM product_attribute;

\echo ''
\echo 'Price Distribution:'
SELECT
  CASE
    WHEN price_cents < 10000 THEN '$0-100'
    WHEN price_cents < 25000 THEN '$100-250'
    WHEN price_cents < 50000 THEN '$250-500'
    WHEN price_cents < 100000 THEN '$500-1000'
    WHEN price_cents < 200000 THEN '$1000-2000'
    ELSE '$2000+'
  END AS price_range,
  count(*) AS products,
  round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS percentage
FROM product
GROUP BY
  CASE
    WHEN price_cents < 10000 THEN '$0-100'
    WHEN price_cents < 25000 THEN '$100-250'
    WHEN price_cents < 50000 THEN '$250-500'
    WHEN price_cents < 100000 THEN '$500-1000'
    WHEN price_cents < 200000 THEN '$1000-2000'
    ELSE '$2000+'
  END
ORDER BY min(price_cents);

\echo ''
\echo 'Top Brands by Product Count:'
SELECT
  b.name AS brand,
  count(p.id) AS products,
  round(100.0 * count(p.id) / sum(count(p.id)) OVER (), 1) AS percentage
FROM product p
JOIN brand b ON p.brand_id = b.id
GROUP BY b.id, b.name
ORDER BY products DESC
LIMIT 10;

\echo ''
\echo 'Products by Type:'
SELECT
  pt.name AS product_type,
  count(p.id) AS products,
  round(100.0 * count(p.id) / sum(count(p.id)) OVER (), 1) AS percentage
FROM product p
JOIN product_type pt ON p.type_id = pt.id
GROUP BY pt.id, pt.name
ORDER BY products DESC;

\echo ''
\echo 'Next step: Run 03-basic-queries.sql to test filtering patterns'
