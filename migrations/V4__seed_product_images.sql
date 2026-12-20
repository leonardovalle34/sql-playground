-- V4: links each product to its image in the blob storage (bucket "products").
-- object_path holds only the object name inside the bucket; the API builds the full URL
-- (storage host + bucket + object_path), so swapping the local simulator for a real
-- Cloud Storage bucket does not require changing this data.
-- Prerequisite: V3 (products) and the files in images/products/.

INSERT INTO product_images (product_id, object_path, is_primary)
SELECT p.id, v.object_path, true
FROM (VALUES
  ('Smartphone X',           'smartphone-x.jpg'),
  ('Smartphone Lite',        'smartphone-lite.jpg'),
  ('Notebook Pro 15',        'laptop-pro-15.jpg'),
  ('Notebook Básico',        'laptop-basic.jpg'),
  ('SQL na Prática',         'sql-in-practice.jpg'),
  ('Python para Iniciantes', 'python-for-beginners.jpg'),
  ('O Último Reino',         'the-last-kingdom.jpg'),
  ('Cafeteira Elétrica',     'electric-coffee-maker.jpg')
) AS v(product_name, object_path)
JOIN products p ON p.name = v.product_name;