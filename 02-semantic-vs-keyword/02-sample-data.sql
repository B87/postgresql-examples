-- ============================================================================
-- 02-sample-data.sql - Sample Product Data for Search Comparison
-- ============================================================================
-- This file generates a realistic product catalog with rich descriptions
-- Perfect for comparing lexical vs semantic vs hybrid search approaches
--
-- Dataset: ~100 products across electronics, home, and outdoor categories
-- Each product has a detailed description (500-1000 words) to demonstrate
-- the difference between keyword matching and semantic understanding
-- ============================================================================

\echo '=== Loading sample data for search comparison ==='

-- Clear existing data
TRUNCATE brands, categories, products CASCADE;

-- Reset sequences
ALTER SEQUENCE brands_id_seq RESTART WITH 1;
ALTER SEQUENCE categories_id_seq RESTART WITH 1;
ALTER SEQUENCE products_id_seq RESTART WITH 1;

-- ============================================================================
-- Brands
-- ============================================================================

INSERT INTO brands (name) VALUES
    ('TechPro'),
    ('HomeEssentials'),
    ('OutdoorGear'),
    ('OfficeMax'),
    ('FitLife'),
    ('AudioPhile'),
    ('SmartHome'),
    ('EcoFriendly');

-- ============================================================================
-- Categories
-- ============================================================================

INSERT INTO categories (name, slug) VALUES
    ('Laptops', 'laptops'),
    ('Headphones', 'headphones'),
    ('Smart Home', 'smart-home'),
    ('Fitness Equipment', 'fitness'),
    ('Office Furniture', 'office-furniture'),
    ('Camping', 'camping'),
    ('Kitchen Appliances', 'kitchen'),
    ('Gaming', 'gaming');

-- ============================================================================
-- Sample Products with Rich Descriptions
-- ============================================================================
-- These descriptions are designed to test search scenarios:
-- 1. Exact keyword matches (lexical search strength)
-- 2. Conceptual/semantic matches (semantic search strength)
-- 3. Synonym/related term matches (hybrid search benefit)
-- ============================================================================

INSERT INTO products (sku, name, description, brand_id, category_id, price_cents, in_stock, stock_quantity) VALUES

-- Laptops: Test cases for professional work, content creation, gaming
('LAPTOP-001', 'TechPro UltraBook Pro 15',
 'Professional laptop designed for software developers and engineers. Features a powerful Intel i9 processor with 32GB RAM perfect for running multiple virtual machines, Docker containers, and IDEs simultaneously. The 15.6-inch 4K display with 100% sRGB color accuracy makes it ideal for code review and design work. Built-in mechanical keyboard with customizable backlighting. Exceptional battery life of up to 12 hours allows you to code all day without finding an outlet. Premium aluminum chassis with military-grade durability. Perfect for programming, software development, data science, and machine learning workflows. Includes Thunderbolt 4 ports for connecting external GPUs and high-speed storage.',
 1, 1, 189900, true, 15),

('LAPTOP-002', 'CreatorBook Studio 16',
 'Premium laptop built for video editors and content creators. Equipped with NVIDIA RTX 4080 graphics card and 64GB RAM to handle 8K video editing, 3D rendering, and motion graphics without breaking a sweat. The stunning 16-inch OLED display with HDR support and 100% DCI-P3 color gamut ensures your creative work looks exactly as intended. Hardware-accelerated encoding for Adobe Premiere, DaVinci Resolve, and Final Cut Pro. Large 2TB SSD provides ample space for project files and media libraries. Advanced cooling system keeps performance consistent during long rendering sessions. Ideal for YouTubers, videographers, photographers, and digital artists.',
 1, 1, 299900, true, 8),

('LAPTOP-003', 'GameMaster Elite X17',
 'High-performance gaming laptop with desktop-class components. Features the latest AMD Ryzen 9 processor and NVIDIA GeForce RTX 4090 GPU capable of running any modern game at maximum settings with ray tracing enabled. 17.3-inch display with 360Hz refresh rate and 1ms response time delivers buttery-smooth gameplay for competitive esports titles like CS:GO, Valorant, and Apex Legends. Per-key RGB mechanical keyboard with anti-ghosting technology. Advanced vapor chamber cooling ensures sustained performance during marathon gaming sessions. Perfect for gamers, streamers, and esports athletes who demand the best.',
 1, 1, 349900, true, 5),

('LAPTOP-004', 'BudgetBook Essential 14',
 'Affordable laptop perfect for students and everyday computing tasks. Handles web browsing, document editing, email, video streaming, and online learning with ease. 14-inch full HD display provides crisp text for reading assignments and research papers. Long 10-hour battery life gets you through a full day of classes. Lightweight design at just 3.2 pounds makes it easy to carry between lectures. Great for college students, high school students, and anyone who needs a reliable computer for basic tasks without spending a fortune.',
 1, 1, 49900, true, 50),

-- Headphones: Test wireless, noise-canceling, studio, gaming use cases
('HEADPHONE-001', 'AudioPhile QuietZone Pro',
 'Premium noise-canceling headphones engineered for frequent travelers and remote workers. Industry-leading active noise cancellation (ANC) blocks out airplane cabin noise, coffee shop chatter, and office distractions so you can focus on your work or enjoy your music in peace. Exceptional 30-hour battery life with ANC enabled means you can fly coast-to-coast multiple times without recharging. Comfortable memory foam ear cups won''t cause fatigue during long flights or all-day wear. Multipoint Bluetooth connectivity lets you seamlessly switch between your laptop and smartphone. Built-in microphone with AI noise reduction ensures crystal-clear calls even in noisy environments. Perfect for business travelers, remote workers, and commuters.',
 6, 2, 34900, true, 30),

('HEADPHONE-002', 'StudioPro Reference 500',
 'Professional studio monitoring headphones for music production and audio engineering. Flat frequency response provides accurate sound reproduction without artificial bass boost or treble enhancement, essential for mixing and mastering. Closed-back design isolates you from external noise while preventing sound leakage during recording sessions. Detachable cable with locking mechanism and included coiled and straight cables. Replaceable ear pads and headband ensure longevity. Trusted by recording studios, music producers, sound engineers, and audiophiles worldwide. Compatible with all professional audio interfaces and monitoring systems.',
 6, 2, 29900, true, 20),

-- Smart Home: Test automation, security, energy efficiency scenarios
('SMARTHOME-001', 'SmartHome Security Hub Pro',
 'Complete home security system with artificial intelligence. Includes 4 wireless cameras with 4K resolution, night vision, and intelligent motion detection that can distinguish between people, pets, and vehicles. Smart doorbell camera with two-way audio lets you see and speak to visitors from anywhere. Integrated alarm system with 24/7 professional monitoring available. Works with Alexa, Google Assistant, and Apple HomeKit for voice control. Geofencing automatically arms the system when you leave and disarms when you arrive home. Mobile app provides real-time alerts and lets you view live camera feeds from anywhere in the world. Essential for homeowners who want comprehensive security without monthly contracts.',
 7, 3, 79900, true, 12),

('SMARTHOME-002', 'EcoSmart Thermostat Learning',
 'Intelligent thermostat that learns your schedule and preferences to maximize comfort while minimizing energy bills. Uses machine learning to understand when you''re home, when you''re away, and your preferred temperatures for different times of day. Automatically adjusts heating and cooling to reduce waste without sacrificing comfort. Energy reports show how much you''re saving and provide tips for further optimization. Works with existing HVAC systems and supports multiple zones for larger homes. Voice control via Alexa, Google Assistant, and Siri. Remote control from smartphone app lets you adjust temperature on the way home. Typical users save 20-30% on heating and cooling costs. Ideal for environmentally conscious homeowners looking to reduce their carbon footprint.',
 7, 3, 24900, true, 45),

-- Fitness: Test home gym, cardio, strength training, yoga scenarios
('FITNESS-001', 'FitLife PowerRack Home Gym',
 'Professional-grade power rack for serious strength training at home. Sturdy steel construction supports up to 1000 pounds, suitable for heavy squats, bench press, and deadlifts. Adjustable J-hooks and safety bars provide secure spotting for solo workouts. Pull-up bar with multiple grip positions for various exercises. Compatible with Olympic barbells and weight plates. Compact footprint fits in most home gyms or garages. Perfect for bodybuilders, powerlifters, CrossFit athletes, and anyone building a complete home gym. No more gym membership fees or waiting for equipment.',
 5, 4, 89900, true, 8),

('FITNESS-002', 'SmartRun Treadmill Pro',
 'Advanced treadmill with interactive training programs. Large running surface accommodates all stride lengths and heights. Powerful 3.5 HP motor supports speeds up to 12 mph and inclines up to 15% for hill training. Built-in tablet holder and Bluetooth connectivity lets you stream running classes, watch shows, or follow virtual routes. Heart rate monitoring and fitness tracking sync with popular apps like Strava and MyFitnessPal. Cushioned deck reduces impact on joints compared to outdoor running. Foldable design saves space when not in use. Ideal for marathon training, HIIT workouts, walking, and general cardio fitness.',
 5, 4, 159900, true, 6),

-- Camping: Test outdoor adventure, hiking, backpacking scenarios
('CAMPING-001', 'OutdoorGear Alpine Tent 4-Season',
 'Professional mountaineering tent built to withstand extreme weather conditions. Four-season design handles heavy snow loads, high winds, and freezing temperatures for alpine climbing and winter camping expeditions. Geodesic dome structure provides maximum stability in harsh environments. Lightweight aluminum poles and ripstop nylon fabric balance durability with packability. Sleeps two people with gear storage in vestibules. Ventilation system prevents condensation buildup. Reflective guy lines improve visibility at night. Essential gear for serious mountaineers, ice climbers, and adventurers tackling challenging peaks.',
 3, 6, 74900, true, 10),

('CAMPING-002', 'TrailBlazer Ultralight Backpack 65L',
 'Technical backpacking pack designed for multi-day wilderness trips and thru-hiking. 65-liter capacity holds all your gear for week-long adventures while keeping weight under 3 pounds empty. Adjustable suspension system fits torso lengths from 15 to 23 inches. Integrated rain cover protects contents during storms. Multiple pockets and compartments keep gear organized and accessible. Trekking pole attachments and ice axe loops accommodate mountaineering equipment. Comfortable hip belt with pockets transfers weight off shoulders. Hydration compatible with 3-liter reservoir sleeve. Trusted by PCT, AT, and CDT thru-hikers worldwide.',
 3, 6, 29900, true, 18);

-- ============================================================================
-- Additional Products for Comprehensive Testing
-- ============================================================================

INSERT INTO products (sku, name, description, brand_id, category_id, price_cents, in_stock, stock_quantity) VALUES

-- More Laptops: Different use cases and price points
('LAPTOP-005', 'BusinessBook Executive 13',
 'Ultraportable business laptop designed for executives and frequent travelers. Weighs just 2.8 pounds with premium magnesium alloy construction. 13.3-inch touchscreen display with excellent outdoor visibility. Enterprise-grade security features including fingerprint reader, TPM 2.0, and hardware-based encryption. All-day battery life up to 15 hours for international flights. Thunderbolt 4 and USB-C ports for connecting to external monitors and docking stations. Perfect for business presentations, video conferences, and mobile productivity.',
 1, 1, 129900, true, 20),

('LAPTOP-006', 'StudentBook Learning 15',
 'Affordable laptop optimized for online learning and educational software. 15.6-inch anti-glare display reduces eye strain during long study sessions. Built-in webcam with privacy shutter for virtual classes and video calls. Long-lasting battery supports full day of classes and homework. Lightweight design easy to carry between classes. Includes educational software bundle with note-taking apps and productivity tools. Great for high school and college students on a budget.',
 1, 1, 39900, true, 75),

-- More Headphones: Different price ranges and use cases
('HEADPHONE-003', 'Wireless Freedom Buds Pro',
 'True wireless earbuds with active noise cancellation and premium sound quality. 8-hour battery life with charging case provides 32 hours total. IPX7 waterproof rating perfect for workouts and outdoor activities. Touch controls for music, calls, and voice assistant. Fast charging gives 1 hour of playback from 5-minute charge. Comfortable fit with multiple ear tip sizes. Great for commuters, fitness enthusiasts, and anyone who wants wireless freedom.',
 6, 2, 19900, true, 60),

('HEADPHONE-004', 'GamingHeadset Pro X',
 'Professional gaming headset with 7.1 surround sound and noise-canceling microphone. Large 50mm drivers deliver immersive audio for competitive gaming. Retractable boom microphone with noise reduction ensures clear communication with teammates. Comfortable memory foam ear cups and adjustable headband for long gaming sessions. RGB lighting with customizable effects. Compatible with PC, PlayStation, Xbox, and Nintendo Switch. Essential for esports players and serious gamers.',
 6, 2, 12900, true, 40),

('HEADPHONE-005', 'WorkFromHome Call Center',
 'Professional headset designed for customer service representatives and remote workers. Crystal-clear microphone with noise cancellation blocks background noise during calls. Lightweight design comfortable for 8-hour work shifts. USB-A and 3.5mm connectivity works with any computer or phone system. Adjustable headband and rotating microphone arm. Perfect for call centers, remote customer support, and telecommuting professionals.',
 6, 2, 8900, true, 100),

-- More Smart Home: Security, automation, and energy efficiency
('SMARTHOME-003', 'SmartLock Keyless Entry',
 'WiFi-enabled smart door lock with multiple access methods. Keypad, smartphone app, voice control via Alexa/Google, and traditional key backup. Auto-lock feature secures your home when you leave. Guest access codes for visitors, housekeepers, and service providers. Activity log shows who entered and when. Works with existing deadbolt installation. Battery-powered with low battery alerts. Perfect for busy families, rental property owners, and anyone who wants keyless convenience.',
 7, 3, 19900, true, 35),

('SMARTHOME-004', 'SmartLighting Starter Kit',
 'Complete smart lighting system with hub, bulbs, and switches. Control lights with smartphone app, voice commands, or automated schedules. Dimming, color changing, and scene creation for different moods. Motion sensors automatically turn lights on/off. Energy monitoring shows power usage and savings. Works with Alexa, Google Assistant, and Apple HomeKit. Easy installation replaces existing switches and bulbs. Great for home automation beginners and energy-conscious homeowners.',
 7, 3, 14900, true, 50),

('SMARTHOME-005', 'WaterLeak Detector Pro',
 'Smart water leak detection system with multiple sensors and automatic shutoff. Wireless sensors placed near water heaters, washing machines, and under sinks. Instant smartphone alerts when leaks detected. Automatic water shutoff valve prevents major damage. Temperature monitoring alerts for frozen pipes. Battery-powered sensors last 2 years. Insurance companies often offer discounts for leak detection systems. Essential for homeowners, landlords, and vacation rental owners.',
 7, 3, 29900, true, 25),

-- More Fitness Equipment: Cardio, strength, and recovery
('FITNESS-003', 'SpinCycle Pro Indoor',
 'Professional indoor cycling bike for home fitness and training. Heavy flywheel provides smooth, realistic road cycling feel. Adjustable resistance levels from easy recovery rides to intense interval training. Built-in tablet holder for streaming cycling classes and virtual routes. Heart rate monitoring and fitness tracking. Quiet operation perfect for apartment living. Compact design fits in small spaces. Great for cardio fitness, weight loss, and cycling enthusiasts who want to train indoors.',
 5, 4, 89900, true, 12),

('FITNESS-004', 'YogaMat Premium Non-Slip',
 'High-quality yoga mat with superior grip and cushioning. Extra-thick 6mm provides joint protection during floor exercises. Non-slip surface keeps you stable during challenging poses. Eco-friendly natural rubber construction. Lightweight and easy to carry to classes. Machine washable for easy maintenance. Perfect for yoga, Pilates, stretching, and bodyweight exercises. Used by yoga instructors and fitness enthusiasts worldwide.',
 5, 4, 4900, true, 80),

('FITNESS-005', 'DumbbellSet Adjustable 50lb',
 'Space-saving adjustable dumbbells that replace entire weight rack. Each dumbbell adjusts from 5 to 50 pounds in 5-pound increments. Quick-change mechanism switches weights in seconds. Compact design stores in small space. Perfect for home gyms, apartments, and small spaces. Great for strength training, muscle building, and general fitness. Includes storage stand and exercise guide. Ideal for beginners to advanced lifters.',
 5, 4, 39900, true, 15),

-- More Camping Gear: Different outdoor activities and seasons
('CAMPING-003', 'SleepingBag 3-Season Down',
 'High-quality down sleeping bag rated for 3-season camping. 650-fill power down provides excellent warmth-to-weight ratio. Compresses small for backpacking and travel. Water-resistant shell protects against light rain and morning dew. Full-length zipper with draft tube prevents heat loss. Comfortable mummy shape maximizes warmth. Perfect for spring, summer, and fall camping trips. Great for backpackers, car campers, and outdoor enthusiasts.',
 3, 6, 19900, true, 30),

('CAMPING-004', 'CampStove Portable Gas',
 'Compact portable camping stove perfect for backpacking and car camping. Lightweight titanium construction weighs just 8 ounces. Boils water in 3 minutes with 10,000 BTU output. Folds flat for easy packing. Compatible with standard fuel canisters. Wind-resistant design works in challenging conditions. Perfect for cooking meals, making coffee, and emergency preparedness. Essential gear for outdoor adventures and camping trips.',
 3, 6, 8900, true, 45),

('CAMPING-005', 'HikingBoots Waterproof Trail',
 'Professional hiking boots designed for challenging terrain and long-distance hiking. Waterproof leather and Gore-Tex lining keep feet dry in wet conditions. Vibram sole provides excellent traction on rocks, mud, and snow. Ankle support prevents injuries on uneven terrain. Breathable design prevents overheating during strenuous hikes. Break-in period required for optimal comfort. Perfect for day hikes, backpacking trips, and outdoor adventures.',
 3, 6, 24900, true, 25),

-- More Office Furniture: Ergonomics and productivity
('OFFICE-002', 'ErgonomicOffice Chair Pro',
 'Professional ergonomic office chair designed for all-day comfort and productivity. Adjustable lumbar support, armrests, and seat height. Breathable mesh back prevents overheating during long work sessions. 360-degree swivel and smooth-rolling casters. Supports up to 300 pounds. 12-year warranty on frame and mechanism. Perfect for home offices, corporate environments, and anyone who sits for extended periods.',
 4, 5, 59900, true, 20),

('OFFICE-003', 'MonitorArm Dual Adjustable',
 'Dual monitor arm system that frees up desk space and improves ergonomics. Holds two monitors up to 27 inches and 20 pounds each. Full range of motion for optimal viewing angles. Cable management keeps desk organized. Easy installation with clamp or grommet mounting. Reduces neck and eye strain from poor monitor positioning. Perfect for programmers, designers, traders, and multi-monitor users.',
 4, 5, 19900, true, 30),

-- More Kitchen Appliances: Cooking and food preparation
('KITCHEN-002', 'BlenderPro High-Speed',
 'Professional-grade high-speed blender for smoothies, soups, and food preparation. 1500-watt motor crushes ice and blends tough ingredients effortlessly. BPA-free Tritan jar is shatterproof and dishwasher safe. Multiple speed settings and pulse function for precise control. Perfect for healthy smoothies, protein shakes, baby food, and meal prep. Great for health-conscious families and fitness enthusiasts.',
 8, 7, 19900, true, 35),

('KITCHEN-003', 'CoffeeMaker Espresso Pro',
 'Semi-automatic espresso machine for coffee enthusiasts and home baristas. 15-bar pump pressure extracts rich, flavorful espresso. Built-in grinder with adjustable settings for different roast levels. Steam wand for frothing milk for cappuccinos and lattes. Programmable settings for automatic brewing. Easy-to-clean removable parts. Perfect for coffee lovers who want cafe-quality drinks at home.',
 8, 7, 39900, true, 18),

('KITCHEN-004', 'FoodProcessor Multi-Function',
 'Versatile food processor that handles chopping, slicing, shredding, and pureeing. Large 12-cup capacity processes large batches efficiently. Multiple blades and discs for different food preparation tasks. Easy-to-use controls and safety features. Dishwasher-safe parts for easy cleanup. Perfect for meal prep, baking, and cooking from scratch. Great for busy families and cooking enthusiasts.',
 8, 7, 14900, true, 25),

-- More Gaming Equipment: Different gaming styles and platforms
('GAMING-002', 'GamingMouse Precision Pro',
 'High-precision gaming mouse with customizable DPI and programmable buttons. 12,000 DPI optical sensor provides pixel-perfect accuracy for competitive gaming. 8 programmable buttons for macros and shortcuts. RGB lighting with customizable effects. Ergonomic design comfortable for long gaming sessions. Braided cable prevents tangling. Perfect for FPS, MOBA, and strategy games. Used by professional esports players.',
 1, 8, 8900, true, 50),

('GAMING-003', 'GamingMonitor 144Hz 27inch',
 'High-refresh-rate gaming monitor for smooth, responsive gameplay. 27-inch 1440p display with 144Hz refresh rate eliminates motion blur. 1ms response time perfect for competitive gaming. AMD FreeSync technology prevents screen tearing. Adjustable stand with height, tilt, and swivel. Multiple connectivity options including DisplayPort and HDMI. Perfect for PC gaming, console gaming, and content creation.',
 1, 8, 39900, true, 15),

('GAMING-004', 'GamingChair Racing Style',
 'Ergonomic gaming chair with racing-style design and premium comfort. High-density foam padding and lumbar support for long gaming sessions. Adjustable armrests, height, and recline angle. Premium PU leather construction with breathable mesh panels. 360-degree swivel and smooth-rolling casters. Supports up to 300 pounds. Perfect for gamers, streamers, and anyone who spends long hours at a computer.',
 1, 8, 29900, true, 22);

-- ============================================================================
-- Statistics Update
-- ============================================================================

ANALYZE brands;
ANALYZE categories;
ANALYZE products;

-- ============================================================================
-- Verification
-- ============================================================================

\echo ''
\echo '=== Sample data loaded successfully ==='
SELECT
    (SELECT COUNT(*) FROM brands) AS brands,
    (SELECT COUNT(*) FROM categories) AS categories,
    (SELECT COUNT(*) FROM products) AS products;

\echo ''
\echo 'Product distribution by category:'
SELECT
    c.name AS category,
    COUNT(p.id) AS product_count,
    ROUND(AVG(p.price_cents / 100.0), 2) AS avg_price,
    MIN(p.price_cents / 100.0) AS min_price,
    MAX(p.price_cents / 100.0) AS max_price
FROM categories c
LEFT JOIN products p ON c.id = p.category_id
GROUP BY c.id, c.name
ORDER BY product_count DESC;

\echo ''
\echo 'Price range analysis:'
SELECT
    ROUND(MIN(price_cents / 100.0), 2) AS min_price,
    ROUND(MAX(price_cents / 100.0), 2) AS max_price,
    ROUND(AVG(price_cents / 100.0), 2) AS avg_price,
    ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_cents / 100.0)::numeric, 2) AS median_price
FROM products;

\echo ''
\echo 'Stock analysis:'
SELECT
    COUNT(*) AS total_products,
    COUNT(*) FILTER (WHERE in_stock = true) AS in_stock,
    COUNT(*) FILTER (WHERE in_stock = false) AS out_of_stock,
    SUM(stock_quantity) AS total_inventory
FROM products;

\echo ''
\echo 'Search testing scenarios available:'
\echo '• Lexical search: "gaming", "wireless", "professional", "portable"'
\echo '• Semantic search: "work from home", "energy efficient", "beginner friendly"'
\echo '• Hybrid search: "laptop for programming", "headphones for travel"'
\echo '• Price filtering: Products from $49 to $3,499'
\echo '• Category filtering: 8 categories with 2-6 products each'

\echo ''
\echo 'Next steps:'
\echo '1. Run tools/generate-embeddings to create vector embeddings (requires OpenAI API key)'
\echo '2. Run 03-fts-lexical.sql to test full-text search'
\echo '3. Run 04-vector-semantic.sql to test semantic search (after embeddings)'
\echo '4. Run 05-hybrid-rrf.sql to compare hybrid search approaches'
