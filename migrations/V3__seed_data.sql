-- V3: seed data for the e-commerce (fixed random seed, so every rebuild gives the same data).
-- Prerequisite: V1 (base tables) and V2 (stock column, stock_movements and ERP tables).

SELECT setseed(0.42);

-- 1. Generate 100 random customers (IDs 1 to 100)
INSERT INTO customers (first_name, last_name, email, created_at)
SELECT
  (ARRAY['Lucas','Mariana','Pedro','Camila','Rafael','Juliana','Bruno','Fernanda','Gabriel','Larissa'])[1 + floor(random() * 10)::int],
  (ARRAY['Pereira','Costa','Rodrigues','Almeida','Nascimento','Carvalho','Araújo','Ribeiro','Ferreira','Gomes'])[1 + floor(random() * 10)::int],
  'cliente' || g || '@email.com',
  now() - (random() * interval '180 days')
FROM generate_series(1, 100) AS g;

-- 2. Generate one random address for each customer
INSERT INTO customer_addresses (customer_id, city, country)
SELECT
  c.id,
  (ARRAY['Joinville','São Paulo','Curitiba','Florianópolis','Belo Horizonte','Porto Alegre','Rio de Janeiro','Brasília','Recife','Campinas'])[1 + floor(random() * 10)::int],
  'Brasil'
FROM customers c;

-- 3. Insert root and child categories
INSERT INTO categories (name) VALUES
  ('Eletrônicos'),   -- id 1
  ('Livros'),        -- id 2
  ('Casa');          -- id 3

INSERT INTO categories (parent_category_id, name) VALUES
  (1, 'Celulares'),    -- id 4
  (1, 'Notebooks'),    -- id 5
  (2, 'Programação'),  -- id 6
  (2, 'Ficção');       -- id 7

-- 4. Insert products with initial stock levels
INSERT INTO products (category_id, name, price, stock) VALUES
  (4, 'Smartphone X',           2499.90,  25),
  (4, 'Smartphone Lite',        1299.00,  40),
  (5, 'Notebook Pro 15',        6999.00,  10),
  (5, 'Notebook Básico',        2999.00,  15),
  (6, 'SQL na Prática',           89.90, 100),
  (6, 'Python para Iniciantes',   74.50,  80),
  (7, 'O Último Reino',           49.90,  50),
  (3, 'Cafeteira Elétrica',      249.00,   1);   -- single unit, used for the last-unit race test

-- 5. Record initial stock movements (so products.stock matches the movement history)
INSERT INTO stock_movements (product_id, quantity, reason)
SELECT id, stock, 'initial' FROM products WHERE stock > 0;

-- 6. Generate 200 random orders distributed across the 100 customers
INSERT INTO orders (customer_id, status, total_amount, created_at)
SELECT
  1 + floor(random() * 100)::int,
  (ARRAY['pending', 'paid', 'shipped', 'delivered', 'cancelled'])[1 + floor(random() * 5)::int],
  0.00,
  now() - (random() * interval '120 days')
FROM generate_series(1, 200) AS g;

-- 7. Generate one random order item per order (the correlation with o forces a new draw for each order)
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
  o.id,
  p.id,
  1 + floor(random() * 3)::int,
  p.price
FROM orders o
CROSS JOIN LATERAL (
  SELECT id, price
  FROM products
  WHERE o.id IS NOT NULL
  ORDER BY random()
  LIMIT 1
) p;

-- 8. Set each order's total_amount to the exact sum of its items
UPDATE orders o
SET total_amount = (
  SELECT COALESCE(SUM(quantity * unit_price), 0)
  FROM order_items oi
  WHERE oi.order_id = o.id
);

-- 9. Generate one payment per order, matching its status and total amount
INSERT INTO payments (order_id, payment_method, status, amount, paid_at, created_at)
SELECT
  o.id,
  (ARRAY['credit_card', 'debit_card', 'pix', 'boleto'])[1 + floor(random() * 4)::int],
  CASE
    WHEN o.status IN ('paid', 'shipped', 'delivered') THEN 'paid'
    WHEN o.status = 'cancelled' THEN 'refunded'
    ELSE 'pending'
  END,
  o.total_amount,
  CASE
    WHEN o.status IN ('paid', 'shipped', 'delivered') THEN o.created_at + interval '3 minutes'
    ELSE NULL
  END,
  o.created_at + interval '1 minute'
FROM orders o;