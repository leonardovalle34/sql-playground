# SQL E-commerce Practice

A PostgreSQL database simulating an e-commerce store, with SQL exercises
from beginner to advanced. Built to practice SQL and help other developers do the same.

## Getting started

Requires Docker.

    docker compose up -d

The schema and sample data are loaded automatically on first start.

Connection details:

| Setting  | Value       |
|----------|-------------|
| Host     | `localhost` |
| Port     | `5432`      |
| Database | `ecommerce` |
| User     | `playground` |
| Password | `playground123` |

These credentials are for local study only. Use any client, such as DBeaver or psql.

To reset the database to its initial state:

    docker compose down -v
    docker compose up -d

## Tables

Available: `customers`, `customer_addresses`, `categories`, `products`, `orders`, `order_items`

Coming soon: `payments`, `shipments`, `suppliers`, `product_suppliers`,
`inventory`, `inventory_movements`, `reviews`

## Exercises

- Exercises: [`exercises/exercises.md`](exercises/exercises.md)

Try each exercise before checking the solution.

## Project structure

    .
    ├── docker-compose.yml
    ├── schema/01_schema.sql
    ├── data/02_seed.sql
    └── exercises/
        ├── exercises.md
