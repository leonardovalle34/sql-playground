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
```

A random password is easy to generate:

```bash
openssl rand -hex 24
```

2. Start the services (PostgreSQL, Flyway, Redis); Flyway applies the migrations automatically:

```bash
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

> **Security:** `.env` is git-ignored and must never be committed. Only `.env.example` (with placeholder values) belongs in the repository.

### Useful commands

Check the migration logs:

```bash
docker logs flyway-migrator
```

Reset the database and re-run all migrations from scratch (**this deletes all data**):

```bash
docker compose down -v
docker compose up -d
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

Rules of thumb:

- **Never edit a migration that has already been applied.** Flyway stores a checksum and will refuse to run. Add a new version (`V4`, `V5`, ...) instead.
- The seed uses a fixed random seed, so every rebuild produces the same data.

## Data architecture

PostgreSQL is the source of truth. The other stores are planned, one per step:

| Data | Store | Model |
|------|-------|-------|
| Catalog, customers, orders, payments, stock, staff and permissions | PostgreSQL | ACID |
| Shopping cart and sessions | Redis (implemented) | BASE (key-value with TTL) |
| Product reviews and likes | MongoDB | BASE (documents) |
| Product clicks and views | Cassandra | BASE (wide-column) |
| Product images | Blob storage (fake-gcs-server locally) | Object store |

Services outside PostgreSQL keep `customer_id` and `product_id` as plain references, so the API must validate them.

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

## Roadmap

- [x] **1. PostgreSQL schema:** 17 tables, Flyway migrations, reproducible seed
- [ ] **2. ACID in practice:** last-unit race condition, atomic order placement, rollback on failure
- [ ] **3. Indexes:** load test with many orders, `EXPLAIN ANALYZE` before and after
- [ ] **4. Images:** blob storage, with `product_images` pointing to real files
- [x] **5. Redis:** cart with expiration and persistence (session keys are defined, the API will use them)
- [ ] **6. MongoDB:** reviews and likes
- [ ] **7. Cassandra:** product clicks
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
└── migrations/
    ├── V1__initial_schema.sql
    ├── V2__add_stock_and_erp_tables.sql
    └── V3__seed_data.sql
```