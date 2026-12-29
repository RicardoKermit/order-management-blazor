BEGIN;

DO $$
DECLARE
    v_stamp varchar(25);
    v_line varchar(25);
    v_special numeric;
    v_table numeric;
    v_before numeric;
    v_total_before bigint;
    v_payload jsonb;
BEGIN
    SELECT unit_price INTO v_special FROM app.get_price(1, 0, 'DEMO-0002');
    SELECT unit_price INTO v_table FROM app.get_price(1, 0, 'DEMO-0001');
    IF v_special IS NULL OR v_table IS NULL THEN RAISE EXCEPTION 'Missing demo prices'; END IF;
    IF (SELECT price_origin FROM app.get_price(1, 0, 'DEMO-0002')) <> 'Special' THEN
        RAISE EXCEPTION 'Special price not applied';
    END IF;
    IF (SELECT price_origin FROM app.get_price(1, 0, 'DEMO-0001')) <> 'Table' THEN
        RAISE EXCEPTION 'Table price not applied';
    END IF;

    SELECT qttcli INTO v_before FROM phc.st WHERE ref = 'DEMO-0001';
    SELECT COUNT(*) INTO v_total_before FROM phc.bo;

    v_payload := jsonb_build_array(
        jsonb_build_object('ref','DEMO-0001','quantity',3,'expected_price',v_table,'expected_origin','Table'),
        jsonb_build_object('ref','DEMO-0002','quantity',1,'expected_price',v_special,'expected_origin','Special'),
        jsonb_build_object('ref','DEMO-0003','quantity',2,'manual_price',12.345678,
                           'expected_price',12.345678,'expected_origin','Manual'));

    v_stamp := app.create_order(1, 0, CURRENT_DATE, 1, v_payload);
    IF NOT EXISTS (SELECT 1 FROM phc.bo WHERE bostamp = v_stamp AND NOT fechada) THEN
        RAISE EXCEPTION 'Header missing';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM phc.bo2 WHERE bostamp = v_stamp)
       OR NOT EXISTS (SELECT 1 FROM phc.bo3 WHERE bostamp = v_stamp) THEN
        RAISE EXCEPTION 'Secondary headers missing';
    END IF;
    IF (SELECT COUNT(*) FROM phc.bi WHERE bostamp = v_stamp) <> 3
       OR (SELECT COUNT(*) FROM phc.bi2 x JOIN phc.bi b ON b.bistamp=x.bistamp WHERE b.bostamp=v_stamp) <> 3 THEN
        RAISE EXCEPTION 'Order lines missing';
    END IF;
    IF (SELECT COUNT(DISTINCT lp.price_origin) FROM app.line_prices lp
        JOIN phc.bi b ON b.bistamp=lp.bistamp WHERE b.bostamp=v_stamp) <> 3 THEN
        RAISE EXCEPTION 'Price origins missing';
    END IF;
    IF (SELECT etotaldeb FROM phc.bo WHERE bostamp=v_stamp)
        <> (SELECT SUM(ettdeb) FROM phc.bi WHERE bostamp=v_stamp) THEN
        RAISE EXCEPTION 'Net total mismatch';
    END IF;
    IF (SELECT etotal FROM phc.bo WHERE bostamp=v_stamp)
        <> (SELECT SUM(round(ettdeb * 1.23,6)) FROM phc.bi WHERE bostamp=v_stamp) THEN
        RAISE EXCEPTION 'Gross total mismatch';
    END IF;
    IF (SELECT qttcli FROM phc.st WHERE ref='DEMO-0001') <> v_before + 3 THEN
        RAISE EXCEPTION 'Global reservation not increased';
    END IF;

    SELECT bistamp INTO v_line FROM phc.bi WHERE bostamp=v_stamp AND ref='DEMO-0001';
    IF app.pick_line(v_line, 1, 2) <> 2 THEN RAISE EXCEPTION 'Pick failed'; END IF;
    IF app.pick_line(v_line, 1, -1) <> 1 THEN RAISE EXCEPTION 'Correction failed'; END IF;
    IF app.release_line(v_line, 1, 1) <> 1 THEN RAISE EXCEPTION 'Release failed'; END IF;

    BEGIN
        PERFORM app.pick_line(v_line, 1, -1);
        RAISE EXCEPTION 'Invalid correction accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Pick quantity outside allowed range' THEN RAISE; END IF;
    END;
    BEGIN
        PERFORM app.release_line(v_line, 1, 1);
        RAISE EXCEPTION 'Invalid release accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Release exceeds prepared quantity' THEN RAISE; END IF;
    END;

    BEGIN
        PERFORM app.create_order(1,0,CURRENT_DATE,1,jsonb_build_array(
            jsonb_build_object('ref','DEMO-0001','quantity',2,
                'expected_price',v_table + 1,'expected_origin','Table')));
        RAISE EXCEPTION 'Stale price accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Price changed:%' THEN RAISE; END IF;
    END;
    IF (SELECT COUNT(*) FROM phc.bo) <> v_total_before + 1 THEN
        RAISE EXCEPTION 'Partial order persisted';
    END IF;

    SELECT bistamp INTO v_line FROM phc.bi WHERE bostamp=v_stamp AND ref='DEMO-0003';
    PERFORM app.pick_line(v_line,1,2);
    BEGIN
        PERFORM app.release_order(v_stamp,1,jsonb_build_array(
            jsonb_build_object('stamp',v_line,'quantity',1)));
        RAISE EXCEPTION 'Stale release selection accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Release selection changed' THEN RAISE; END IF;
    END;
    IF app.release_order(v_stamp,1,jsonb_build_array(
        jsonb_build_object('stamp',v_line,'quantity',2))) <> 2 THEN
        RAISE EXCEPTION 'Bulk release failed';
    END IF;

    BEGIN
        PERFORM app.close_order(v_stamp,1,NULL);
        RAISE EXCEPTION 'Incomplete order closed without reason';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Reason is required when closing an incomplete order' THEN RAISE; END IF;
    END;
    PERFORM app.close_order(v_stamp,1,'Lab smoke test');
    IF NOT (SELECT fechada FROM phc.bo WHERE bostamp=v_stamp) THEN RAISE EXCEPTION 'Closure failed'; END IF;
    IF (SELECT qttcli FROM phc.st WHERE ref='DEMO-0001') <> v_before THEN RAISE EXCEPTION 'Reservation not returned'; END IF;
    IF NOT EXISTS (SELECT 1 FROM app.audit_log WHERE action='create' AND entity_id=v_stamp)
       OR NOT EXISTS (SELECT 1 FROM app.audit_log WHERE action='close' AND entity_id=v_stamp) THEN
        RAISE EXCEPTION 'Audit missing';
    END IF;
    BEGIN
        PERFORM app.pick_line(v_line, 1, 1);
        RAISE EXCEPTION 'Closed order accepted preparation';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Order is closed' THEN RAISE; END IF;
    END;

    IF EXISTS (
        SELECT 1 FROM phc.st s LEFT JOIN
        (SELECT ref, SUM(rescli) AS total FROM phc.sa GROUP BY ref) w ON w.ref=s.ref
        WHERE s.qttcli <> COALESCE(w.total,0)
    ) THEN RAISE EXCEPTION 'Global and warehouse reservations disagree'; END IF;
    RAISE NOTICE 'V2 smoke test passed; transaction will roll back.';
END;
$$;

ROLLBACK;
