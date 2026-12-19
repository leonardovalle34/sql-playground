# SQL E-commerce Practice

A PostgreSQL 17 database simulating an e-commerce store and ERP operations, managed with Flyway migrations and SQL exercises from beginner to advanced. Built to practice SQL, database modeling, and system design.

## Getting started

Requires Docker and Docker Compose.

1. Create a `.env` file in the project root:

```env
POSTGRES_DB=ecommerce
POSTGRES_USER=playground
POSTGRES_PASSWORD=<your_password>
```

2. Start PostgreSQL and run the Flyway migrations automatically:

```bash
docker compose up -d
```

The schema, ERP extensions, and sample data are applied automatically via Flyway on startup.

### Connection details

| Setting  | Value                        |
|----------|------------------------------|
| Host     | `localhost`                  |
| Port     | `5432`                       |
| Database | `ecommerce`                  |
| User     | `your_user`                 |
| Password | Your `POSTGRES_PASSWORD`     |

These credentials are for local study only. Connect using any SQL client, such as DBeaver or `psql`.

### Useful commands

Check migration logs:

```bash
docker logs flyway-migrator
```

Reset the database and re-run all migrations from scratch:

```bash
docker compose down -v
docker compose up -d
```

## Database schema

All **17 tables** are available out of the box (plus `flyway_schema_history` for migration tracking):

- **Customers & Auth:** `customers`, `customer_addresses`, `customer_credentials`
- **Catalog & Inventory:** `categories`, `products`, `product_images`, `stock_movements`
- **Orders & Payments:** `orders`, `order_items`, `order_status_history`, `payments`
- **Staff, RBAC & Auditing:** `staff_users`, `roles`, `permissions`, `staff_user_roles`, `role_permissions`, `audit_log`



## Project structure

```text
.
├── .env
├── .gitignore
├── docker-compose.yml
├── migrations/
│   ├── V1__initial_schema.sql
│   ├── V2__add_stock_and_erp_tables.sql
│   └── V3__seed_data.sql
└── exercises/
    └── exercises.md
```
