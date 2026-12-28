-- V6: business functions and triggers for orders and stock.
-- Functions are all-or-nothing: any error undoes everything the function did.
-- Authorization (who may call what) belongs to the API, which checks the permission codes of
-- the staff user (see V7). The functions only receive the staff user id to record who did it.
--
-- Order life cycle:
--   place_order()      -> pending  (stock reserved, payment pending)
--   confirm_payment()  -> paid
--   advance_order()    -> shipped -> delivered
--   cancel_order()     -> cancelled (from pending or paid; gives the reserved stock back)

-- ---------- Helpers ----------

-- Remembers which staff user is acting, only until the end of the current transaction,
-- so triggers can record it without receiving it as an argument.
CREATE OR REPLACE FUNCTION set_actor(p_staff_user_id bigint) RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  PERFORM set_config('app.staff_user_id', coalesce(p_staff_user_id::text, ''), true);
END;
$$;

CREATE OR REPLACE FUNCTION current_actor() RETURNS bigint
LANGUAGE sql STABLE
AS $$
  SELECT nullif(current_setting('app.staff_user_id', true), '')::bigint;
$$;

-- Writes to the audit log, only when a staff user is acting.
CREATE OR REPLACE FUNCTION write_audit(
  p_staff_user_id bigint,
  p_action        varchar,
  p_entity        varchar,
  p_entity_id     bigint,
  p_details       jsonb DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  IF p_staff_user_id IS NOT NULL THEN
    INSERT INTO audit_log (staff_user_id, action, entity, entity_id, details)
    VALUES (p_staff_user_id, p_action, p_entity, p_entity_id, p_details);
  END IF;
END;
$$;

-- ---------- Triggers (only what must always happen, through any path) ----------

-- Orders that existed before this migration get a first history row.
INSERT INTO order_status_history (order_id, old_status, new_status, changed_at)
SELECT o.id, NULL, o.status, o.created_at
FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM order_status_history h WHERE h.order_id = o.id);

-- Every status change is recorded, with the staff user when there is one.
CREATE OR REPLACE FUNCTION trg_order_status_history() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO order_status_history (order_id, old_status, new_status, changed_by)
    VALUES (NEW.id, NULL, NEW.status, current_actor());
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO order_status_history (order_id, old_status, new_status, changed_by)
    VALUES (NEW.id, OLD.status, NEW.status, current_actor());
  END IF;
  RETURN NULL;
END;
$$;

CREATE TRIGGER order_status_history_trg
AFTER INSERT OR UPDATE OF status ON orders
FOR EACH ROW EXECUTE FUNCTION trg_order_status_history();

-- Delivered and cancelled orders are closed: nobody changes them, not even by a direct UPDATE.
CREATE OR REPLACE FUNCTION trg_protect_closed_orders() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF OLD.status IN ('delivered', 'cancelled') THEN
    RAISE EXCEPTION 'Order % is closed (%) and cannot be changed', OLD.id, OLD.status;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER protect_closed_orders_trg
BEFORE UPDATE ON orders
FOR EACH ROW EXECUTE FUNCTION trg_protect_closed_orders();

-- ---------- Orders ----------

-- Simulates the payment gateway confirming a pending payment.
CREATE OR REPLACE FUNCTION confirm_payment(p_order_id bigint) RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  v_status varchar;
BEGIN
  -- Locks the order, so a payment and a cancellation can never run at the same time.
  SELECT status INTO v_status FROM orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order % does not exist', p_order_id;
  END IF;
  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'Order % is % and cannot be paid', p_order_id, v_status;
  END IF;

  UPDATE payments SET status = 'paid', paid_at = now()
  WHERE order_id = p_order_id AND status = 'pending';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order % has no pending payment', p_order_id;
  END IF;

  UPDATE orders SET status = 'paid' WHERE id = p_order_id;
END;
$$;

-- Moves an order forward: paid -> shipped -> delivered. Returns the new status.
CREATE OR REPLACE FUNCTION advance_order(p_order_id bigint, p_staff_user_id bigint DEFAULT NULL)
RETURNS varchar
LANGUAGE plpgsql
AS $$
DECLARE
  v_status varchar;
  v_new    varchar;
BEGIN
  PERFORM set_actor(p_staff_user_id);

  SELECT status INTO v_status FROM orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order % does not exist', p_order_id;
  END IF;

  v_new := CASE v_status WHEN 'paid' THEN 'shipped' WHEN 'shipped' THEN 'delivered' END;
  IF v_new IS NULL THEN
    RAISE EXCEPTION 'Order % is % and cannot advance', p_order_id, v_status;
  END IF;

  UPDATE orders SET status = v_new WHERE id = p_order_id;
  PERFORM write_audit(p_staff_user_id, 'order.advance', 'order', p_order_id,
                      jsonb_build_object('from', v_status, 'to', v_new));
  RETURN v_new;
END;
$$;

-- Cancels a pending or paid order and gives back the stock that the purchase took.
CREATE OR REPLACE FUNCTION cancel_order(p_order_id bigint, p_staff_user_id bigint DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  v_status varchar;
  v_item   record;
BEGIN
  PERFORM set_actor(p_staff_user_id);

  SELECT status INTO v_status FROM orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order % does not exist', p_order_id;
  END IF;
  IF v_status NOT IN ('pending', 'paid') THEN
    RAISE EXCEPTION 'Order % is % and cannot be cancelled', p_order_id, v_status;
  END IF;

  -- Gives back exactly what the sale movements took (orders created before place_order existed
  -- have no sale movements, so they return nothing). Products in a fixed order, to avoid deadlocks.
  FOR v_item IN
    SELECT product_id, (-SUM(quantity))::int AS quantity
    FROM stock_movements
    WHERE order_id = p_order_id AND reason = 'sale'
    GROUP BY product_id
    HAVING -SUM(quantity) > 0
    ORDER BY product_id
  LOOP
    UPDATE products SET stock = stock + v_item.quantity WHERE id = v_item.product_id;

    INSERT INTO stock_movements (product_id, quantity, reason, order_id, staff_user_id)
    VALUES (v_item.product_id, v_item.quantity, 'cancellation', p_order_id, p_staff_user_id);
  END LOOP;

  UPDATE payments
  SET status = CASE status WHEN 'paid' THEN 'refunded' ELSE 'failed' END
  WHERE order_id = p_order_id AND status IN ('pending', 'paid');

  UPDATE orders SET status = 'cancelled' WHERE id = p_order_id;

  PERFORM write_audit(p_staff_user_id, 'order.cancel', 'order', p_order_id,
                      jsonb_build_object('previous_status', v_status));
END;
$$;

-- ---------- Products and stock (ERP) ----------

-- Creates a product. A starting stock is recorded as an 'initial' movement, so the stock
-- always matches the movement history.
CREATE OR REPLACE FUNCTION add_product(
  p_category_id   bigint,
  p_name          varchar,
  p_price         numeric,
  p_initial_stock int    DEFAULT 0,
  p_staff_user_id bigint DEFAULT NULL
) RETURNS bigint
LANGUAGE plpgsql
AS $$
DECLARE
  v_id bigint;
BEGIN
  IF p_initial_stock IS NULL OR p_initial_stock < 0 THEN
    RAISE EXCEPTION 'The initial stock cannot be negative';
  END IF;

  INSERT INTO products (category_id, name, price, stock)
  VALUES (p_category_id, p_name, p_price, p_initial_stock)
  RETURNING id INTO v_id;

  IF p_initial_stock > 0 THEN
    INSERT INTO stock_movements (product_id, quantity, reason, staff_user_id)
    VALUES (v_id, p_initial_stock, 'initial', p_staff_user_id);
  END IF;

  PERFORM write_audit(p_staff_user_id, 'product.create', 'product', v_id,
                      jsonb_build_object('name', p_name, 'price', p_price, 'initial_stock', p_initial_stock));
  RETURN v_id;
END;
$$;

-- Simulates a stock entry. Returns the new stock of the product.
CREATE OR REPLACE FUNCTION restock(p_product_id bigint, p_quantity int, p_staff_user_id bigint DEFAULT NULL)
RETURNS int
LANGUAGE plpgsql
AS $$
DECLARE
  v_stock int;
BEGIN
  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION 'The quantity must be positive';
  END IF;

  UPDATE products SET stock = stock + p_quantity
  WHERE id = p_product_id
  RETURNING stock INTO v_stock;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Product % does not exist', p_product_id;
  END IF;

  INSERT INTO stock_movements (product_id, quantity, reason, staff_user_id)
  VALUES (p_product_id, p_quantity, 'restock', p_staff_user_id);

  PERFORM write_audit(p_staff_user_id, 'stock.restock', 'product', p_product_id,
                      jsonb_build_object('quantity', p_quantity));
  RETURN v_stock;
END;
$$;