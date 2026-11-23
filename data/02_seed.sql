INSERT INTO customers (first_name, last_name, email) VALUES
('Maria',   'Silva',    'maria.silva@email.com'),
('João',    'Santos',   'joao.santos@email.com'),
('Ana',     'Oliveira', 'ana.oliveira@email.com'),
('Carlos',  'Souza',    'carlos.souza@email.com'),
('Beatriz', 'Lima',     'beatriz.lima@email.com');

INSERT INTO customer_addresses (customer_id, city, country) VALUES
(1, 'Joinville',     'Brasil'),
(1, 'Curitiba',      'Brasil'),
(2, 'São Paulo',     'Brasil'),
(3, 'Florianópolis', 'Brasil'),
(4, 'Lisboa',        'Portugal');

INSERT INTO categories (name) VALUES
('Eletrônicos'),
('Livros'),
('Casa');

INSERT INTO categories (parent_category_id, name) VALUES
(1, 'Celulares'),
(1, 'Notebooks'),
(2, 'Programação'),
(2, 'Ficção');

INSERT INTO products (category_id, name, price) VALUES
(4, 'Smartphone X',          2499.90),
(4, 'Smartphone Lite',       1299.00),
(5, 'Notebook Pro 15',       6999.00),
(5, 'Notebook Básico',       2999.00),
(6, 'SQL na Prática',          89.90),
(6, 'Python para Iniciantes',  74.50),
(7, 'O Último Reino',          49.90);

INSERT INTO orders (customer_id, status, total_amount, created_at) VALUES
(1, 'delivered', 2589.80, '2026-09-10 14:30'),
(1, 'paid',        74.50, '2026-11-01 09:15'),
(2, 'shipped',   6999.00, '2026-11-15 18:00'),
(3, 'cancelled', 1299.00, '2026-10-20 11:45'),
(3, 'delivered',  139.80, '2026-11-18 20:10');

INSERT INTO order_items (order_id, product_id, quantity, unit_price) VALUES
(1, 1, 1, 2499.90),
(1, 5, 1,   89.90),
(2, 6, 1,   74.50),
(3, 3, 1, 6999.00),
(4, 2, 1, 1299.00),
(5, 5, 1,   89.90),
(5, 7, 1,   49.90);