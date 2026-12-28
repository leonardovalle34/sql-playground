-- V5: place_order(), the atomic purchase.
-- Creates the order, its items and a pending payment, reserves the stock and records the
-- stock movements, all in one transaction. If any product is inactive or has no stock,
-- the whole purchase is undone: nothing is left half-done.
--
-- p_items is a JSON array, for example:
--   [{"product_id": 1, "quantity": 2}, {"product_id": 5, "quantity": 1}]
-- Returns the id of the new order.
--
-- The order and its payment start as 'pending'. Confirming the payment (and later
-- cancelling an unpaid order, which gives the stock back) will be separate functions.

CREATE OR REPLACE FUNCTION place_order(
  p_customer_id    bigint,
  p_items          jsonb,
  p_payment_method varchar
) RETURNS bigint
LANGUAGE plpgsql
AS $$
DECLARE
  v_order_id bigint;
  v_item     record;
  v_price    numeric(10,2);
  v_total    numeric(10,2) := 0;
BEGIN
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'The order needs at least one item';
  END IF;

  INSERT INTO orders (customer_id, status, total_amount)
  VALUES (p_customer_id, 'pending', 0)
  RETURNING id INTO v_order_id;

  -- Repeated products are summed, and the rows are processed in product order, so two
  -- orders that share products always lock them in the same order (no deadlock).
  FOR v_item IN
    SELECT (e->>'product_id')::bigint AS product_id,
           SUM((e->>'quantity')::int)::int AS quantity
    FROM jsonb_array_elements(p_items) AS e
    GROUP BY 1
    ORDER BY 1
  LOOP
    IF v_item.product_id IS NULL OR v_item.quantity IS NULL OR v_item.quantity <= 0 THEN
      RAISE EXCEPTION 'Invalid item: product_id and a positive quantity are required';
    END IF;

    -- Conditional update: locks the product row and takes the stock only if there is enough.
    -- A second buyer waits for the lock and then re-checks the stock, so the last unit
    -- can never be sold twice.
    UPDATE products
    SET stock = stock - v_item.quantity
    WHERE id = v_item.product_id
      AND active
      AND stock >= v_item.quantity
    RETURNING price INTO v_price;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Product % is inactive, does not exist or has insufficient stock', v_item.product_id;
    END IF;

    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
    VALUES (v_order_id, v_item.product_id, v_item.quantity, v_price);

    INSERT INTO stock_movements (product_id, quantity, reason, order_id)
    VALUES (v_item.product_id, -v_item.quantity, 'sale', v_order_id);

    v_total := v_total + v_price * v_item.quantity;
  END LOOP;

  UPDATE orders SET total_amount = v_total WHERE id = v_order_id;

  INSERT INTO payments (order_id, payment_method, status, amount)
  VALUES (v_order_id, p_payment_method, 'pending', v_total);

  RETURN v_order_id;
END;
$$;