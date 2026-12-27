CREATE FUNCTION app.pick_line(
    p_bistamp varchar(25),
    p_user_id integer,
    p_delta numeric(14,4)
) RETURNS numeric(14,4)
LANGUAGE plpgsql AS $$
DECLARE
    v_ordered numeric(14,4);
    v_picked numeric(14,4);
    v_released numeric(14,4);
    v_closed boolean;
BEGIN
    SELECT b.qtt, o.fechada INTO v_ordered, v_closed
    FROM phc.bi b JOIN phc.bo o ON o.bostamp = b.bostamp
    WHERE b.bistamp = p_bistamp
    FOR UPDATE OF b;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order line not found'; END IF;
    IF v_closed THEN RAISE EXCEPTION 'Order is closed'; END IF;
    IF p_delta = 0 THEN RAISE EXCEPTION 'Quantity change must be nonzero'; END IF;
    IF NOT EXISTS (SELECT 1 FROM app.users WHERE id = p_user_id AND is_active) THEN
        RAISE EXCEPTION 'User not active';
    END IF;

    SELECT COALESCE(SUM(delta), 0) INTO v_picked
    FROM app.pick_events WHERE bistamp = p_bistamp;
    SELECT COALESCE(SUM(quantity), 0) INTO v_released
    FROM app.release_events WHERE bistamp = p_bistamp;

    IF v_picked > v_ordered OR v_picked < v_released THEN
        RAISE EXCEPTION 'Inconsistent line';
    END IF;
    IF v_picked + p_delta > v_ordered OR v_picked + p_delta < v_released THEN
        RAISE EXCEPTION 'Pick quantity outside allowed range';
    END IF;

    INSERT INTO app.pick_events (bistamp, user_id, delta)
    VALUES (p_bistamp, p_user_id, p_delta);
    INSERT INTO app.audit_log (user_id, action, entity_type, entity_id, details)
    VALUES (p_user_id, 'pick', 'order_line', p_bistamp,
            jsonb_build_object('delta', p_delta, 'picked', v_picked + p_delta));
    RETURN v_picked + p_delta;
END;
$$;

CREATE FUNCTION app.release_line(
    p_bistamp varchar(25),
    p_user_id integer,
    p_quantity numeric(14,4)
) RETURNS numeric(14,4)
LANGUAGE plpgsql AS $$
DECLARE
    v_ordered numeric(14,4);
    v_picked numeric(14,4);
    v_released numeric(14,4);
    v_closed boolean;
BEGIN
    SELECT b.qtt, o.fechada INTO v_ordered, v_closed
    FROM phc.bi b JOIN phc.bo o ON o.bostamp = b.bostamp
    WHERE b.bistamp = p_bistamp
    FOR UPDATE OF b;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order line not found'; END IF;
    IF v_closed THEN RAISE EXCEPTION 'Order is closed'; END IF;
    IF p_quantity <= 0 THEN RAISE EXCEPTION 'Quantity must be positive'; END IF;
    IF NOT EXISTS (SELECT 1 FROM app.users WHERE id = p_user_id AND is_active) THEN
        RAISE EXCEPTION 'User not active';
    END IF;

    SELECT COALESCE(SUM(delta), 0) INTO v_picked
    FROM app.pick_events WHERE bistamp = p_bistamp;
    SELECT COALESCE(SUM(quantity), 0) INTO v_released
    FROM app.release_events WHERE bistamp = p_bistamp;

    IF v_picked > v_ordered OR v_released + p_quantity > v_picked THEN
        RAISE EXCEPTION 'Release exceeds prepared quantity';
    END IF;

    INSERT INTO app.release_events (bistamp, user_id, quantity)
    VALUES (p_bistamp, p_user_id, p_quantity);
    INSERT INTO app.audit_log (user_id, action, entity_type, entity_id, details)
    VALUES (p_user_id, 'release', 'order_line', p_bistamp,
            jsonb_build_object('quantity', p_quantity, 'released', v_released + p_quantity));
    RETURN v_released + p_quantity;
END;
$$;

CREATE FUNCTION app.close_order(
    p_bostamp varchar(25),
    p_user_id integer,
    p_reason text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_closed boolean;
    v_pending boolean;
BEGIN
    SELECT fechada INTO v_closed FROM phc.bo
    WHERE bostamp = p_bostamp FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;
    IF v_closed THEN RAISE EXCEPTION 'Order already closed'; END IF;
    IF NOT EXISTS (SELECT 1 FROM app.users WHERE id = p_user_id AND is_active) THEN
        RAISE EXCEPTION 'User not active';
    END IF;

    PERFORM 1 FROM phc.bi WHERE bostamp = p_bostamp FOR UPDATE;
    SELECT COALESCE(BOOL_OR(remaining_to_pick > 0), false)
    INTO v_pending FROM app.v_order_lines WHERE bostamp = p_bostamp;
    IF v_pending AND NULLIF(btrim(COALESCE(p_reason, '')), '') IS NULL THEN
        RAISE EXCEPTION 'Reason is required when closing an incomplete order';
    END IF;


    -- In this demo, closing an order releases its unbilled customer reservations.
    UPDATE phc.sa s
    SET rescli = s.rescli - outstanding.quantity
    FROM (
        SELECT ref, armazem, SUM(GREATEST(qtt - qtt2, 0)) AS quantity
        FROM phc.bi WHERE bostamp = p_bostamp AND rescli
        GROUP BY ref, armazem
    ) outstanding
    WHERE s.ref = outstanding.ref AND s.armazem = outstanding.armazem;

    UPDATE phc.st s
    SET qttcli = s.qttcli - outstanding.quantity
    FROM (
        SELECT ref, SUM(GREATEST(qtt - qtt2, 0)) AS quantity
        FROM phc.bi WHERE bostamp = p_bostamp AND rescli
        GROUP BY ref
    ) outstanding
    WHERE s.ref = outstanding.ref;

    INSERT INTO app.order_closures (bostamp, user_id, reason)
    VALUES (p_bostamp, p_user_id, COALESCE(NULLIF(btrim(p_reason), ''), 'All items prepared'));
    UPDATE phc.bo SET fechada = true WHERE bostamp = p_bostamp;
    INSERT INTO app.audit_log (user_id, action, entity_type, entity_id, details)
    VALUES (p_user_id, 'close', 'order', p_bostamp,
            jsonb_build_object('had_pending', v_pending, 'reason', p_reason));
END;
$$;
