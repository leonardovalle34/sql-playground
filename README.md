# SQL E-commerce Practice

A PostgreSQL 17 database simulating an e-commerce store and its ERP back office, managed with Flyway migrations. Built to practice SQL, database modeling, ACID transactions, and system design.

The long-term goal is a small **polyglot** system: PostgreSQL (ACID) as the source of truth, plus Redis, MongoDB, Cassandra, and a blob store for the data that fits a BASE model. See the [Roadmap](#roadmap).

## Getting started

Requires Docker and Docker Compose.

1. Create your `.env` file from the template and set a strong password:

```bash
cp .env.example .env
```

```env
POSTGRES_DB=ecommerce
POSTGRES_USER=your_user
POSTGRES_PASSWORD=<your_password>
REDIS_PASSWORD=<your_password>
MONGO_USER=your_user
MONGO_PASSWORD=<your_password>
MONGO_DB=ecommerce_reviews
```

A random password is easy to generate:

```bash
openssl rand -hex 24
```

2. Start the services (PostgreSQL, Flyway, Redis, blob storage, MongoDB, Cassandra); Flyway applies the migrations automatically. The first start takes about a minute, because Cassandra is slow to become healthy:

```bash
mkdir -p images/products   # create it first, otherwise Docker creates it owned by root
docker compose up -d
```

The schema, ERP extensions, and sample data are applied by Flyway on startup.

### Connection details

| Setting  | Value                         |
|----------|-------------------------------|
| Host     | `localhost`                   |
| Port     | `5432`                        |
| Database | Your `POSTGRES_DB`            |
| User     | Your `POSTGRES_USER`          |
| Password | Your `POSTGRES_PASSWORD`      |

Connect with any SQL client, such as DBeaver or `psql`. These credentials are for local study only.

Redis listens on `127.0.0.1:6379` (local machine only) and requires your `REDIS_PASSWORD`:

```bash
docker compose exec redis sh -c 'redis-cli -a "$REDIS_PASSWORD" --no-auth-warning'
```

MongoDB listens on `127.0.0.1:27017` (local machine only):

```bash
docker compose exec mongo sh -c 'mongosh -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin "$MONGO_INITDB_DATABASE"'
```

Cassandra listens on `127.0.0.1:9042` (local machine only), with no authentication in this local setup:

```bash
docker compose exec cassandra cqlsh
```

> **Security:** `.env` is git-ignored and must never be committed. Only `.env.example` (with placeholder values) belongs in the repository.

### Useful commands

Check the migration logs:

```bash
docker logs flyway-migrator
```

Stop everything and keep the data (the data lives in Docker volumes):

```bash
docker compose stop      # or: docker compose down
docker compose up -d     # start again
```

Reset everything and re-run all migrations and seeds from scratch (**`-v` deletes the PostgreSQL, Redis and MongoDB data**):

```bash
docker compose down -v
docker compose up -d
```

Reset only Cassandra (the keyspace is created only if it does not exist yet):

```bash
docker compose rm -sf cassandra cassandra-init
docker volume ls | grep cassandradata
docker volume rm <volume_name>
docker compose up -d
```

Reset only MongoDB (its init scripts run only when its volume is empty):

```bash
docker compose rm -sf mongo
docker volume ls | grep mongodata
docker volume rm <volume_name>
docker compose up -d mongo
```

## Database schema

All **17 tables** are created out of the box (plus `flyway_schema_history`, which Flyway uses to track migrations):

| Group | Tables |
|-------|--------|
| Customers & auth | `customers`, `customer_addresses`, `customer_credentials` |
| Catalog & inventory | `categories`, `products`, `product_images`, `stock_movements` |
| Orders & payments | `orders`, `order_items`, `order_status_history`, `payments` |
| Staff, RBAC & auditing | `staff_users`, `roles`, `permissions`, `staff_user_roles`, `role_permissions`, `audit_log` |

Design notes:

- `order_items.unit_price` and `payments.amount` store the value at the time of purchase, so later price changes do not rewrite history.
- `stock_movements` is an append-only ledger: `products.stock` should always equal the sum of its movements.
- `product_images` stores only the object path of each image, not the file itself (the files will live in a blob store).
- Staff access uses RBAC: users get roles, and roles carry permissions.

## Migrations

Flyway applies the files in `migrations/` in version order, each one inside a transaction, and only once.

| Version | What it does |
|---------|--------------|
| `V1__initial_schema.sql` | Base store tables: customers, addresses, categories, products, orders, order items, payments |
| `V2__add_stock_and_erp_tables.sql` | Adds `products.stock`, plus staff/RBAC tables, customer credentials, stock movements, product images, order status history, and the audit log |
| `V3__seed_data.sql` | Deterministic sample data: 100 customers, 8 products, 200 orders with items and payments, and initial stock movements |
| `V4__seed_product_images.sql` | Links each product to its image file in the blob storage (`product_images`) |
| `V5__place_order.sql` | `place_order()`: the atomic purchase |
| `V6__order_and_stock_functions.sql` | Order and stock functions (`confirm_payment`, `advance_order`, `cancel_order`, `add_product`, `restock`), helpers, and the triggers |
| `V7__seed_rbac.sql` | ERP roles and permissions |

Rules of thumb:

- **Never edit a migration that has already been applied.** Flyway stores a checksum and will refuse to run. Add a new version (`V8`, `V9`, ...) instead.
- The seed uses a fixed random seed, so every rebuild produces the same data.

## Business logic

The order and stock rules live in PostgreSQL, as functions, so that no path (API, SQL client or script) can break them. Each function is all-or-nothing: any error undoes everything it did. Authorization is the API's job: it checks the permission code of the staff user (see the roles below) before calling a function, and the functions only receive the staff user id to record who acted.

Order life cycle:

```text
place_order()      -> pending      stock reserved, payment pending
confirm_payment()  -> paid         simulates the payment gateway
advance_order()    -> shipped -> delivered
cancel_order()     -> cancelled    from pending or paid; gives the reserved stock back
```

| Function | Used by | What it does |
|----------|---------|--------------|
| `place_order(customer_id, items, payment_method)` | storefront | Creates the order, its items and a pending payment, takes the stock and records the `sale` movements. Returns the order id. `items` is a JSON array |
| `confirm_payment(order_id)` | payment gateway (simulated) | Marks the payment and the order as `paid` |
| `advance_order(order_id, staff_user_id)` | ERP | Moves the order from `paid` to `shipped`, and from `shipped` to `delivered` |
| `cancel_order(order_id, staff_user_id)` | storefront or ERP | Cancels a `pending` or `paid` order, gives the stock back and marks the payment as `failed` or `refunded` |
| `add_product(category_id, name, price, initial_stock, staff_user_id)` | ERP | Creates a product, with an `initial` stock movement when there is a starting stock |
| `restock(product_id, quantity, staff_user_id)` | ERP | Adds stock and records a `restock` movement. Returns the new stock |

Example:

```sql
SELECT place_order(1, '[{"product_id": 1, "quantity": 2}, {"product_id": 5, "quantity": 1}]'::jsonb, 'pix');
```

Design notes:

- Stock is taken with a conditional `UPDATE ... WHERE stock >= quantity`. It locks the product row, so a second buyer waits and then checks the stock again: the last unit is never sold twice.
- Products are processed in id order, so concurrent orders lock them in the same order (no deadlocks).
- Paying, shipping and cancelling lock the order row (`SELECT ... FOR UPDATE`), so paying and cancelling the same order at the same time cannot mix.
- Stock is reserved when the order is placed and given back on cancellation. `products.stock` always equals the sum of `stock_movements`.
- `cancel_order` gives back exactly what the `sale` movements took. The sample orders from the seed predate `place_order` and have no sale movements, so cancelling them returns nothing.
- They are functions, not procedures, on purpose: a function cannot commit by itself, so a failure always undoes the whole operation.

Triggers (only what must always happen, through any path):

- `order_status_history_trg` records every status change in `order_status_history`, with the staff user when there is one. The functions pass the user through a setting that lasts only until the end of the transaction (`app.staff_user_id`).
- `protect_closed_orders_trg` blocks any change to a `delivered` or `cancelled` order, even with a direct `UPDATE`.

ERP roles (RBAC), created by `V7`. Staff users are created by the API, with a hashed password:

| Role | Permissions |
|------|-------------|
| `admin` | all 11 |
| `stock_manager` | `product.create`, `product.update`, `stock.view`, `stock.restock` |
| `sales` | `order.view`, `order.advance`, `order.cancel`, `payment.confirm`, `customer.view`, `stock.view` |
| `support` | `order.view`, `order.cancel`, `customer.view` |

Check that the stock matches its history (it must return no rows):

```sql
SELECT p.id, p.stock, coalesce(sum(m.quantity), 0) AS from_history
FROM products p LEFT JOIN stock_movements m ON m.product_id = p.id
GROUP BY p.id, p.stock
HAVING p.stock <> coalesce(sum(m.quantity), 0);
```

## Data architecture

PostgreSQL is the source of truth. Each of the other stores holds the data that fits it best:

| Data | Store | Model |
|------|-------|-------|
| Catalog, customers, orders, payments, stock, staff and permissions | PostgreSQL | ACID |
| Shopping cart and sessions | Redis (implemented) | BASE (key-value with TTL) |
| Product reviews, likes and summary counters | MongoDB (implemented) | BASE (documents) |
| Product events (views, cart additions, likes) and daily counters | Cassandra (implemented) | BASE (wide-column) |
| Product images | Blob storage, fake-gcs-server locally (implemented) | Object store |

Services outside PostgreSQL keep `product_id` (and, later, `customer_id`) as plain references, so the API must validate them.

### Redis

Redis has no tables or migrations: a key is created the first time something writes to it. The key layout below is a **naming convention** that the API will follow.

| Key | Type | Expiration | Content |
|-----|------|------------|---------|
| `cart:{customer_id}` | hash | renewed on every change | one field per product (`product:{id}`), with the quantity |
| `session:{token}` | string or hash | fixed, set when the session is created | user id and user type (customer or staff) |

Configuration:

- Password-protected through `REDIS_PASSWORD`, and published on `127.0.0.1` only.
- AOF persistence (`--appendonly yes`), so carts and their expiration survive a restart.
- Data lives in the `redisdata` volume.

Quick check:

```text
HSET cart:1 product:3 2 product:5 1
EXPIRE cart:1 60
TTL cart:1
HINCRBY cart:1 product:3 1
HGETALL cart:1
```

The cart disappears on its own after the TTL, and one item can change without rewriting the whole cart.

### Blob storage

Images are files, so they live in an object store instead of the database. Locally, [fake-gcs-server](https://github.com/fsouza/fake-gcs-server) simulates Google Cloud Storage.

- The `images/` folder is mounted at `/data` in the `storage` container. Each folder inside it is a **bucket** and each file is an **object**: `images/products/smartphone-x.jpg` is the object `smartphone-x.jpg` in the bucket `products`.
- PostgreSQL keeps only the object name (`product_images.object_path`). The API builds the full URL, so moving to a real bucket later does not change the data.
- The storage loads the folder when it starts. After adding files, run `docker compose restart storage`.

URL pattern (local), for example:

```text
http://localhost:4443/storage/v1/b/products/o/smartphone-x.jpg?alt=media
```

The images are AI-generated illustrations of fictional products, with no real brands.

### MongoDB

Reviews and likes are open: any visitor can rate and like a product, with no login. A visitor is identified by a `visitor_id`, a random UUID that the API generates and keeps in a cookie. Clearing the cookie creates a new visitor, which is an accepted limit of anonymous interaction. No personal data (name, IP) is stored.

The `mongo-init/` scripts create the collections, validation rules and indexes (`01-init.js`) and load fictitious data (`02-seed.js`). They run only on the first start, with an empty volume.

| Collection | Content | Rule |
|------------|---------|------|
| `product_reviews` | `product_id`, `visitor_id`, `rating` (1 to 5), `comment`, `created_at` | one review per visitor per product (unique index) |
| `product_likes` | `product_id`, `visitor_id`, `created_at` | one like per visitor per product (unique index) |
| `product_stats` | one summary per product: `likes_count`, `reviews_count`, `rating_sum` (the `_id` is the PostgreSQL product id) | counters updated with `$inc` |

Design notes:

- Likes live in their own collection, so a popular product never produces a huge document.
- The average rating is `rating_sum / reviews_count`, calculated when read. Counters in `product_stats` avoid scanning reviews on every page view.
- The API should insert the like first and only increment `likes_count` if the insert succeeded. The unique index makes a repeated like fail, so it is never counted twice (idempotency).
- The seed has 232 reviews and 1,506 likes for products 1 to 8, and the counters match the documents.
- MongoDB does not check that `product_id` exists in PostgreSQL. The API validates it, and it joins product data (PostgreSQL) with reviews (MongoDB) when it builds a product page.

Quick check, inside `mongosh`:

```js
db.product_stats.aggregate([
  { $project: { likes_count: 1, reviews_count: 1,
                avg_rating: { $round: [{ $divide: ["$rating_sum", "$reviews_count"] }, 2] } } },
  { $sort: { _id: 1 } }
])
```

A repeated like fails with `E11000 duplicate key`, and a rating outside 1 to 5 fails with `Document failed validation`.

### Cassandra

Product events are write-heavy, append-only and ordered by time, which is where Cassandra fits best. Its tables are designed from the **queries**, not from the entities: one table per question, with no JOINs.

| Table | Question it answers | Primary key |
|-------|---------------------|-------------|
| `product_events` | What were the latest events of a product on a given day? | partition `(product_id, day)`, ordered by `event_time`, newest first |
| `product_daily_counts` | How many views, cart additions and likes did a product have each day? | partition `product_id`, ordered by `day`, newest first |

Design notes:

- The day is part of the partition key, so each partition stays small and bounded (time bucketing). Without it, one partition per product would grow forever.
- Events expire after 90 days (`default_time_to_live`), like a TTL in Redis.
- Counters are incremented with `UPDATE ... SET views = views + 1`. They are not idempotent: repeating the update counts twice, which is why the init script runs only once.
- Querying by a column outside the key, such as `visitor_id`, fails with an `ALLOW FILTERING` error on purpose. The Cassandra answer is another table partitioned by `visitor_id`, with each event written to both.
- Single node with replication factor 1. A real cluster would use `NetworkTopologyStrategy` with a replication factor of 3.
- No authentication, and the port is published on `127.0.0.1` only. The JVM heap is limited with `MAX_HEAP_SIZE: 1G` (do not set `HEAP_NEWSIZE` together with the default G1 collector, or Cassandra does not start).

The Cassandra image has no init-scripts folder, so a one-shot container (`cassandra-init`) runs `cassandra-init/init.sh` once Cassandra is healthy. It creates the `shop` keyspace and tables (`01-schema.cql`) and loads the seed generated by `02-seed.sh`: 3,240 events for products 1 to 8 over the last 30 days, with counters computed from the same numbers, so they match the events. If the keyspace already exists, it does nothing.

Quick check, inside `cqlsh`, one statement at a time (each ends with `;`):

```sql
USE shop;
SELECT * FROM product_events WHERE product_id = 1 AND day = currentDate() LIMIT 5;
SELECT * FROM product_daily_counts WHERE product_id = 1 LIMIT 7;
SELECT * FROM product_events WHERE visitor_id = 'visitor-00001';   -- fails by design
```

## Roadmap

- [x] **1. PostgreSQL schema:** 17 tables, Flyway migrations, reproducible seed
- [x] **2. ACID in practice:** atomic order placement, last-unit race condition, rollback on failure, order life cycle, triggers and ERP roles
- [ ] **3. Indexes:** load test with many orders, `EXPLAIN ANALYZE` before and after
- [x] **4. Images:** blob storage, with `product_images` pointing to real files
- [x] **5. Redis:** cart with expiration and persistence (session keys are defined, the API will use them)
- [x] **6. MongoDB:** anonymous reviews and likes, with summary counters
- [x] **7. Cassandra:** product events and daily counters
- [ ] **8. Integration:** one flow from product view to payment, with trade-offs documented
- [ ] **9. API, two front ends (ERP and storefront), and deployment**

## Project structure

```text
.
├── .env                 # local secrets (git-ignored)
├── .env.example         # template with placeholder values
├── .gitignore
├── docker-compose.yml
├── LICENSE
├── README.md
├── images/
│   └── products/        # product images served by the blob storage
├── mongo-init/
│   ├── 01-init.js       # collections, validation and indexes
│   └── 02-seed.js       # fictitious reviews, likes and counters
├── cassandra-init/
│   ├── 01-schema.cql    # keyspace and tables
│   ├── 02-seed.sh       # generates the fictitious events and counters
│   └── init.sh          # runs the schema and the seed once
└── migrations/
    ├── V1__initial_schema.sql
    ├── V2__add_stock_and_erp_tables.sql
    ├── V3__seed_data.sql
    ├── V4__seed_product_images.sql
    ├── V5__place_order.sql
    ├── V6__order_and_stock_functions.sql
    └── V7__seed_rbac.sql
```