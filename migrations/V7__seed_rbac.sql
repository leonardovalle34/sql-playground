-- V7: roles and permissions for the ERP (RBAC).
-- A staff user gets roles, and roles carry permissions. The API checks the permission code
-- before calling a function from V5 and V6; the front end only hides buttons.
-- No staff user is created here: the API creates them, with a hashed password.

INSERT INTO roles (name, description) VALUES
  ('admin',         'Full access, including users and audit log'),
  ('stock_manager', 'Manages products and stock'),
  ('sales',         'Handles orders and payments'),
  ('support',       'Reads orders and customers, and cancels orders');

INSERT INTO permissions (code, description) VALUES
  ('product.create',  'Create products'),
  ('product.update',  'Edit products'),
  ('stock.view',      'See stock levels and movements'),
  ('stock.restock',   'Register stock entries'),
  ('order.view',      'See orders'),
  ('order.advance',   'Ship and deliver orders'),
  ('order.cancel',    'Cancel orders'),
  ('payment.confirm', 'Confirm payments'),
  ('customer.view',   'See customers'),
  ('user.manage',     'Manage staff users and roles'),
  ('audit.view',      'See the audit log');

-- Admin gets every permission.
INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM roles r CROSS JOIN permissions p
WHERE r.name = 'admin';

-- The other roles, listed by name.
INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM (VALUES
  ('stock_manager', 'product.create'),
  ('stock_manager', 'product.update'),
  ('stock_manager', 'stock.view'),
  ('stock_manager', 'stock.restock'),
  ('sales',         'order.view'),
  ('sales',         'order.advance'),
  ('sales',         'order.cancel'),
  ('sales',         'payment.confirm'),
  ('sales',         'customer.view'),
  ('sales',         'stock.view'),
  ('support',       'order.view'),
  ('support',       'order.cancel'),
  ('support',       'customer.view')
) AS m(role_name, permission_code)
JOIN roles r ON r.name = m.role_name
JOIN permissions p ON p.code = m.permission_code;