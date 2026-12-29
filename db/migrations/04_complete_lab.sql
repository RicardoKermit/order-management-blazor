BEGIN;

CREATE OR REPLACE FUNCTION app.get_price(
    p_customer_no integer, p_estab integer, p_ref varchar
) RETURNS TABLE(unit_price numeric, price_origin text)
LANGUAGE sql STABLE AS $$
    SELECT CASE WHEN sp.price IS NOT NULL THEN NULLIF(sp.price, 0)
                ELSE NULLIF(s.epv1, 0) END,
           CASE WHEN sp.price > 0 THEN 'Special'
                WHEN sp.price IS NOT NULL THEN 'Manual'
                WHEN s.epv1 > 0 THEN 'Table' ELSE 'Manual' END
    FROM phc.st s
    CROSS JOIN phc.cl c
    LEFT JOIN app.special_prices sp ON sp.client_no = c.no AND sp.ref = s.ref
    WHERE c.no = p_customer_no AND c.estab = p_estab
      AND s.ref = p_ref AND NOT s.bloqueado;
$$;

CREATE OR REPLACE FUNCTION app.create_order(
    p_customer_no integer,
    p_estab integer,
    p_order_date date,
    p_user_id integer,
    p_lines jsonb
) RETURNS varchar
LANGUAGE plpgsql AS $$
DECLARE
    v_customer phc.cl%ROWTYPE;
    v_dossier phc.ts%ROWTYPE;
    v_product phc.st%ROWTYPE;
    v_line record;
    v_price numeric;
    v_origin text;
    v_net numeric;
    v_gross numeric;
    v_total_net numeric := 0;
    v_total_gross numeric := 0;
    v_year integer;
    v_number integer;
    v_stamp varchar(25);
    v_line_stamp varchar(25);
BEGIN
    IF p_order_date IS NULL THEN RAISE EXCEPTION 'Order date is required'; END IF;
    IF NOT EXISTS (SELECT 1 FROM app.users WHERE id = p_user_id AND is_active) THEN
        RAISE EXCEPTION 'User not active';
    END IF;
    IF p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array' THEN
        RAISE EXCEPTION 'Order lines are required';
    END IF;
    IF jsonb_array_length(p_lines) NOT BETWEEN 1 AND 200 THEN
        RAISE EXCEPTION 'Order must contain between 1 and 200 lines';
    END IF;
    IF EXISTS (
        SELECT 1 FROM jsonb_to_recordset(p_lines) AS l(ref text)
        GROUP BY l.ref HAVING COUNT(*) > 1 OR l.ref IS NULL
    ) THEN RAISE EXCEPTION 'Duplicate or missing product reference'; END IF;

    SELECT * INTO v_customer FROM phc.cl
    WHERE no = p_customer_no AND estab = p_estab;
    IF NOT FOUND THEN RAISE EXCEPTION 'Customer not found'; END IF;

    -- Serialize document numbering within this lab dossier.
    SELECT * INTO v_dossier FROM phc.ts WHERE ndos = 1 FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order dossier not found'; END IF;

    v_year := EXTRACT(YEAR FROM p_order_date)::integer;
    SELECT COALESCE(MAX(obrano), 0) + 1 INTO v_number
    FROM phc.bo WHERE ndos = v_dossier.ndos AND boano = v_year;

    -- Stock locks use the same order as order closure.
    PERFORM 1 FROM phc.sa s
    WHERE s.armazem = 1 AND EXISTS (
        SELECT 1 FROM jsonb_to_recordset(p_lines) AS l(ref text) WHERE l.ref = s.ref
    ) ORDER BY s.ref FOR UPDATE;
    PERFORM 1 FROM phc.st s
    WHERE EXISTS (
        SELECT 1 FROM jsonb_to_recordset(p_lines) AS l(ref text) WHERE l.ref = s.ref
    ) ORDER BY s.ref FOR UPDATE;

    v_stamp := 'BO' || left(replace(gen_random_uuid()::text, '-', ''), 23);
    INSERT INTO phc.bo (bostamp, ndos, nmdos, boano, obrano, no, estab, nome,
                        dataobra, etotaldeb, etotal, fechada)
    VALUES (v_stamp, v_dossier.ndos, v_dossier.nmdos, v_year, v_number,
            v_customer.no, v_customer.estab, v_customer.nome, p_order_date, 0, 0, false);
    INSERT INTO phc.bo2 (bostamp) VALUES (v_stamp);
    INSERT INTO phc.bo3 (bostamp) VALUES (v_stamp);

    FOR v_line IN
        SELECT * FROM jsonb_to_recordset(p_lines) AS l(
            ref text, quantity numeric, manual_price numeric,
            expected_price numeric, expected_origin text)
    LOOP
        SELECT * INTO v_product FROM phc.st WHERE ref = v_line.ref AND NOT bloqueado;
        IF NOT FOUND THEN RAISE EXCEPTION 'Product not found or blocked: %', v_line.ref; END IF;
        IF v_line.quantity IS NULL OR v_line.quantity <= 0
            OR v_line.quantity <> round(v_line.quantity, 3)
            OR v_line.quantity > 9999999999.999 THEN
            RAISE EXCEPTION 'Invalid quantity: %', v_line.ref;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM phc.sa WHERE ref = v_line.ref AND armazem = 1) THEN
            RAISE EXCEPTION 'Warehouse record not found: %', v_line.ref;
        END IF;
        IF v_product.tabiva <> 1 THEN
            RAISE EXCEPTION 'Unsupported VAT code: %', v_line.ref;
        END IF;

        IF v_line.manual_price IS NOT NULL THEN
            v_price := v_line.manual_price;
            v_origin := 'Manual';
        ELSE
            SELECT unit_price, price_origin INTO v_price, v_origin
            FROM app.get_price(p_customer_no, p_estab, v_line.ref::varchar);
        END IF;
        IF v_price IS NULL OR v_price <= 0 OR v_price <> round(v_price, 6)
            OR v_price > 9999999999999.999999 THEN
            RAISE EXCEPTION 'Valid price required: %', v_line.ref;
        END IF;
        IF v_line.expected_price IS DISTINCT FROM v_price
            OR v_line.expected_origin IS DISTINCT FROM v_origin THEN
            RAISE EXCEPTION 'Price changed: %', v_line.ref;
        END IF;

        v_net := round(v_line.quantity * v_price, 6);
        v_gross := round(v_net * 1.23, 6);
        v_total_net := v_total_net + v_net;
        v_total_gross := v_total_gross + v_gross;

        v_line_stamp := 'BI' || left(replace(gen_random_uuid()::text, '-', ''), 23);
        INSERT INTO phc.bi (bistamp, bostamp, ref, design, qtt, qtt2, epu, ettdeb,
                            tabiva, iva, armazem, rescli)
        VALUES (v_line_stamp, v_stamp, v_product.ref, v_product.design,
                v_line.quantity, 0, v_price, v_net, v_product.tabiva, 23, 1, v_dossier.rescli);
        INSERT INTO phc.bi2 (bistamp) VALUES (v_line_stamp);
        INSERT INTO app.line_prices (bistamp, price_origin) VALUES (v_line_stamp, v_origin);

        IF v_dossier.rescli THEN
            UPDATE phc.sa SET rescli = rescli + v_line.quantity
            WHERE ref = v_line.ref AND armazem = 1;
            UPDATE phc.st SET qttcli = qttcli + v_line.quantity
            WHERE ref = v_line.ref;
        END IF;
    END LOOP;

    UPDATE phc.bo SET etotaldeb = v_total_net, etotal = v_total_gross
    WHERE bostamp = v_stamp;

    INSERT INTO app.audit_log (user_id, action, entity_type, entity_id, details)
    VALUES (p_user_id, 'create', 'order', v_stamp,
            jsonb_build_object('number', v_number, 'year', v_year,
                'customer_no', p_customer_no, 'estab', p_estab,
                'lines', jsonb_array_length(p_lines),
                'net', v_total_net, 'gross', v_total_gross));
    RETURN v_stamp;
END;
$$;

-- Every write on an existing order obtains the header lock before its line lock.
CREATE OR REPLACE FUNCTION app.pick_line(
    p_bistamp varchar(25), p_user_id integer, p_delta numeric(14,4)
) RETURNS numeric(14,4)
LANGUAGE plpgsql AS $$
DECLARE
    v_bostamp varchar(25);
    v_ordered numeric;
    v_picked numeric;
    v_released numeric;
    v_billed numeric;
    v_closed boolean;
BEGIN
    SELECT bostamp INTO v_bostamp FROM phc.bi WHERE bistamp = p_bistamp;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order line not found'; END IF;
    SELECT o.fechada INTO v_closed FROM phc.bo o JOIN phc.bo2 o2 ON o2.bostamp = o.bostamp
    WHERE o.bostamp = v_bostamp AND NOT o2.anulado FOR UPDATE OF o;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order is cancelled or missing'; END IF;
    IF v_closed THEN RAISE EXCEPTION 'Order is closed'; END IF;
    SELECT qtt INTO v_ordered FROM phc.bi
    WHERE bistamp = p_bistamp AND bostamp = v_bostamp FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order line not found'; END IF;
    IF p_delta IS NULL OR p_delta = 0 OR p_delta <> round(p_delta, 4) THEN
        RAISE EXCEPTION 'Quantity change must be nonzero';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM app.users WHERE id = p_user_id AND is_active) THEN
        RAISE EXCEPTION 'User not active';
    END IF;
    SELECT COALESCE(SUM(delta), 0) INTO v_picked FROM app.pick_events WHERE bistamp = p_bistamp;
    SELECT COALESCE(SUM(quantity), 0) INTO v_released FROM app.release_events WHERE bistamp = p_bistamp;
    SELECT COALESCE(SUM(qtt), 0) INTO v_billed FROM phc.fi WHERE bistamp = p_bistamp;
    IF v_picked > v_ordered OR v_picked < v_released OR v_billed > v_released OR v_picked < 0 THEN
        RAISE EXCEPTION 'Inconsistent line';
    END IF;
    IF v_picked + p_delta > v_ordered OR v_picked + p_delta < v_released THEN
        RAISE EXCEPTION 'Pick quantity outside allowed range';
    END IF;
    INSERT INTO app.pick_events (bistamp, user_id, delta) VALUES (p_bistamp, p_user_id, p_delta);
    INSERT INTO app.audit_log (user_id, action, entity_type, entity_id, details)
    VALUES (p_user_id, 'pick', 'order_line', p_bistamp,
            jsonb_build_object('delta', p_delta, 'picked', v_picked + p_delta));
    RETURN v_picked + p_delta;
END;
$$;

CREATE OR REPLACE FUNCTION app.release_line(
    p_bistamp varchar(25), p_user_id integer, p_quantity numeric(14,4)
) RETURNS numeric(14,4)
LANGUAGE plpgsql AS $$
DECLARE
    v_bostamp varchar(25);
    v_ordered numeric;
    v_picked numeric;
    v_released numeric;
    v_billed numeric;
    v_closed boolean;
BEGIN
    SELECT bostamp INTO v_bostamp FROM phc.bi WHERE bistamp = p_bistamp;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order line not found'; END IF;
    SELECT o.fechada INTO v_closed FROM phc.bo o JOIN phc.bo2 o2 ON o2.bostamp = o.bostamp
    WHERE o.bostamp = v_bostamp AND NOT o2.anulado FOR UPDATE OF o;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order is cancelled or missing'; END IF;
    IF v_closed THEN RAISE EXCEPTION 'Order is closed'; END IF;
    SELECT qtt INTO v_ordered FROM phc.bi
    WHERE bistamp = p_bistamp AND bostamp = v_bostamp FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order line not found'; END IF;
    IF p_quantity IS NULL OR p_quantity <= 0 OR p_quantity <> round(p_quantity, 4) THEN
        RAISE EXCEPTION 'Quantity must be positive';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM app.users WHERE id = p_user_id AND is_active) THEN
        RAISE EXCEPTION 'User not active';
    END IF;
    SELECT COALESCE(SUM(delta), 0) INTO v_picked FROM app.pick_events WHERE bistamp = p_bistamp;
    SELECT COALESCE(SUM(quantity), 0) INTO v_released FROM app.release_events WHERE bistamp = p_bistamp;
    SELECT COALESCE(SUM(qtt), 0) INTO v_billed FROM phc.fi WHERE bistamp = p_bistamp;
    IF v_picked > v_ordered OR v_picked < v_released OR v_billed > v_released OR v_picked < 0 THEN
        RAISE EXCEPTION 'Inconsistent line';
    END IF;
    IF v_released + p_quantity > v_picked THEN
        RAISE EXCEPTION 'Release exceeds prepared quantity';
    END IF;
    INSERT INTO app.release_events (bistamp, user_id, quantity) VALUES (p_bistamp, p_user_id, p_quantity);
    INSERT INTO app.audit_log (user_id, action, entity_type, entity_id, details)
    VALUES (p_user_id, 'release', 'order_line', p_bistamp,
            jsonb_build_object('quantity', p_quantity, 'released', v_released + p_quantity));
    RETURN v_released + p_quantity;
END;
$$;

CREATE OR REPLACE FUNCTION app.release_order(
    p_bostamp varchar, p_user_id integer, p_lines jsonb
) RETURNS numeric
LANGUAGE plpgsql AS $$
DECLARE
    v_closed boolean;
    v_line record;
    v_total numeric := 0;
BEGIN
    SELECT o.fechada INTO v_closed FROM phc.bo o JOIN phc.bo2 o2 ON o2.bostamp = o.bostamp
    WHERE o.bostamp = p_bostamp AND NOT o2.anulado FOR UPDATE OF o;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;
    IF v_closed THEN RAISE EXCEPTION 'Order is closed'; END IF;
    IF p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array' THEN
        RAISE EXCEPTION 'Invalid release selection';
    END IF;
    IF jsonb_array_length(p_lines) = 0 OR EXISTS (
        SELECT 1 FROM jsonb_to_recordset(p_lines) AS l(stamp text)
        GROUP BY stamp HAVING COUNT(*) > 1 OR stamp IS NULL
    ) THEN RAISE EXCEPTION 'Invalid release selection'; END IF;

    IF EXISTS (SELECT 1 FROM app.v_order_lines WHERE bostamp = p_bostamp AND inconsistent) THEN
        RAISE EXCEPTION 'Inconsistent line';
    END IF;
    FOR v_line IN
        SELECT stamp, quantity FROM jsonb_to_recordset(p_lines) AS l(stamp text, quantity numeric)
        ORDER BY stamp
    LOOP
        IF v_line.quantity IS NULL OR v_line.quantity <= 0
            OR v_line.quantity <> round(v_line.quantity, 4)
            OR NOT EXISTS (SELECT 1 FROM app.v_order_lines
                WHERE bistamp = v_line.stamp AND bostamp = p_bostamp
                  AND remaining_to_release = v_line.quantity AND NOT inconsistent) THEN
            RAISE EXCEPTION 'Release selection changed';
        END IF;
        PERFORM app.release_line(v_line.stamp::varchar, p_user_id, v_line.quantity);
        v_total := v_total + v_line.quantity;
    END LOOP;
    RETURN v_total;
END;
$$;

CREATE OR REPLACE FUNCTION app.close_order(
    p_bostamp varchar(25), p_user_id integer, p_reason text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_closed boolean;
    v_pending boolean;
BEGIN
    SELECT o.fechada INTO v_closed FROM phc.bo o JOIN phc.bo2 o2 ON o2.bostamp = o.bostamp
    WHERE o.bostamp = p_bostamp AND NOT o2.anulado FOR UPDATE OF o;
    IF NOT FOUND THEN RAISE EXCEPTION 'Order not found'; END IF;
    IF v_closed THEN RAISE EXCEPTION 'Order already closed'; END IF;
    IF NOT EXISTS (SELECT 1 FROM app.users WHERE id = p_user_id AND is_active) THEN
        RAISE EXCEPTION 'User not active';
    END IF;
    PERFORM 1 FROM phc.bi WHERE bostamp = p_bostamp ORDER BY bistamp FOR UPDATE;
    IF EXISTS (SELECT 1 FROM app.v_order_lines WHERE bostamp = p_bostamp AND inconsistent) THEN
        RAISE EXCEPTION 'Inconsistent line';
    END IF;
    SELECT COALESCE(BOOL_OR(remaining_to_pick > 0), false) INTO v_pending
    FROM app.v_order_lines WHERE bostamp = p_bostamp;
    IF v_pending AND NULLIF(btrim(COALESCE(p_reason, '')), '') IS NULL THEN
        RAISE EXCEPTION 'Reason is required when closing an incomplete order';
    END IF;

    PERFORM 1 FROM phc.sa s
    WHERE EXISTS (SELECT 1 FROM phc.bi b WHERE b.bostamp = p_bostamp AND b.rescli
                  AND b.ref = s.ref AND b.armazem = s.armazem)
    ORDER BY s.ref, s.armazem FOR UPDATE;
    PERFORM 1 FROM phc.st s
    WHERE EXISTS (SELECT 1 FROM phc.bi b WHERE b.bostamp = p_bostamp AND b.rescli AND b.ref = s.ref)
    ORDER BY s.ref FOR UPDATE;

    UPDATE phc.sa s SET rescli = s.rescli - outstanding.quantity
    FROM (SELECT ref, armazem, SUM(GREATEST(qtt - qtt2, 0)) AS quantity
          FROM phc.bi WHERE bostamp = p_bostamp AND rescli GROUP BY ref, armazem) outstanding
    WHERE s.ref = outstanding.ref AND s.armazem = outstanding.armazem;

    UPDATE phc.st s SET qttcli = s.qttcli - outstanding.quantity
    FROM (SELECT ref, SUM(GREATEST(qtt - qtt2, 0)) AS quantity
          FROM phc.bi WHERE bostamp = p_bostamp AND rescli GROUP BY ref) outstanding
    WHERE s.ref = outstanding.ref;

    INSERT INTO app.order_closures (bostamp, user_id, reason)
    VALUES (p_bostamp, p_user_id, COALESCE(NULLIF(btrim(p_reason), ''), 'All items prepared'));
    UPDATE phc.bo SET fechada = true WHERE bostamp = p_bostamp;
    INSERT INTO app.audit_log (user_id, action, entity_type, entity_id, details)
    VALUES (p_user_id, 'close', 'order', p_bostamp,
            jsonb_build_object('had_pending', v_pending, 'reason', p_reason));
END;
$$;

COMMIT;
