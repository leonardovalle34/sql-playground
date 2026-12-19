-- a2_schema.sql
-- Migração 002: cria as 10 tabelas novas do e-commerce/ERP.
-- Pré-requisito: as 7 tabelas base já existem (categories, products, customers,
-- customer_addresses, orders, order_items, payments) e products tem a coluna stock.
-- Roda tudo numa transação: se qualquer comando falhar, nada é criado.
-- Não rode duas vezes: na segunda, as tabelas já existem e o script aborta.

BEGIN;

alter table products
    add column if not exists stock integer not null default 0;

-- ========== ERP: funcionários e permissões (RBAC) ==========
CREATE TABLE staff_users (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name          varchar NOT NULL,
  email         varchar NOT NULL UNIQUE,
  password_hash varchar NOT NULL,
  active        boolean NOT NULL DEFAULT true,
  created_at    timestamp NOT NULL DEFAULT now()
);

CREATE TABLE roles (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name        varchar NOT NULL UNIQUE,
  description varchar
);

CREATE TABLE permissions (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code        varchar NOT NULL UNIQUE,
  description varchar
);

CREATE TABLE role_permissions (
  role_id       bigint NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
  permission_id bigint NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
  PRIMARY KEY (role_id, permission_id)
);

CREATE TABLE staff_user_roles (
  staff_user_id bigint NOT NULL REFERENCES staff_users(id) ON DELETE CASCADE,
  role_id       bigint NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
  PRIMARY KEY (staff_user_id, role_id)
);

-- ========== E-commerce: login dos clientes ==========
CREATE TABLE customer_credentials (
  customer_id   bigint PRIMARY KEY REFERENCES customers(id) ON DELETE CASCADE,
  password_hash varchar NOT NULL,
  updated_at    timestamp NOT NULL DEFAULT now()
);

-- ========== Estoque: histórico de movimentos ==========
CREATE TABLE stock_movements (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  product_id    bigint NOT NULL REFERENCES products(id),
  quantity      integer NOT NULL CHECK (quantity <> 0),  -- + entrada, - saída
  reason        varchar NOT NULL
                CHECK (reason IN ('initial','restock','sale','adjustment','cancellation')),
  order_id      bigint REFERENCES orders(id),
  staff_user_id bigint REFERENCES staff_users(id),
  created_at    timestamp NOT NULL DEFAULT now()
);
CREATE INDEX idx_stock_movements_product ON stock_movements(product_id);

-- Movimento inicial para o estoque que já existe
INSERT INTO stock_movements (product_id, quantity, reason)
SELECT id, stock, 'initial' FROM products WHERE stock > 0;

-- ========== Imagens (caminho no blob storage) ==========
CREATE TABLE product_images (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  product_id  bigint NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  object_path varchar NOT NULL,          -- ex.: products/notebook.jpg
  is_primary  boolean NOT NULL DEFAULT false,
  created_at  timestamp NOT NULL DEFAULT now()
);
CREATE INDEX idx_product_images_product ON product_images(product_id);

-- ========== Histórico de status e auditoria ==========
CREATE TABLE order_status_history (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id   bigint NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  old_status varchar,
  new_status varchar NOT NULL,
  changed_by bigint REFERENCES staff_users(id),
  changed_at timestamp NOT NULL DEFAULT now()
);
CREATE INDEX idx_order_status_history_order ON order_status_history(order_id);

CREATE TABLE audit_log (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  staff_user_id bigint REFERENCES staff_users(id),
  action        varchar NOT NULL,        -- ex.: stock.restock
  entity        varchar NOT NULL,        -- ex.: product
  entity_id     bigint,
  details       jsonb,
  created_at    timestamp NOT NULL DEFAULT now()
);

COMMIT;