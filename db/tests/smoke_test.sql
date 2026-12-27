BEGIN;

DO $$
DECLARE
    v_bistamp varchar(25);
    v_bostamp varchar(25);
    v_picked numeric;
    v_released numeric;
    v_count integer;
BEGIN
    SELECT COUNT(*) INTO v_count FROM phc.bo;
    IF v_count <> 60 THEN RAISE EXCEPTION 'Expected 60 orders, got %', v_count; END IF;

    SELECT COUNT(*) INTO v_count FROM phc.bi;
    IF v_count <> 180 THEN RAISE EXCEPTION 'Expected 180 order lines, got %', v_count; END IF;

    SELECT COUNT(*) INTO v_count FROM app.v_order_lines WHERE inconsistent;
    IF v_count <> 0 THEN RAISE EXCEPTION 'Demo contains inconsistent order lines'; END IF;

    IF EXISTS (
        SELECT 1 FROM phc.st s
        LEFT JOIN (SELECT ref, SUM(rescli) AS total FROM phc.sa GROUP BY ref) w ON w.ref = s.ref
        WHERE s.qttcli <> COALESCE(w.total, 0)
    ) THEN RAISE EXCEPTION 'Stock reservations disagree between ST and SA'; END IF;

    IF EXISTS (
        SELECT 1 FROM phc.bi b
        LEFT JOIN (SELECT bistamp, SUM(qtt) AS total FROM phc.fi GROUP BY bistamp) i
            ON i.bistamp = b.bistamp
        WHERE b.qtt2 <> COALESCE(i.total, 0)
    ) THEN RAISE EXCEPTION 'Billed quantities disagree between BI and FI'; END IF;

    SELECT b.bistamp INTO v_bistamp
    FROM app.v_order_lines b JOIN phc.bo o ON o.bostamp = b.bostamp
    WHERE NOT o.fechada AND b.picked = 0 AND b.ordered >= 1
    ORDER BY b.bistamp LIMIT 1;

    v_picked := app.pick_line(v_bistamp, 1, 1);
    IF v_picked <> 1 THEN RAISE EXCEPTION 'Picking failed'; END IF;

    v_released := app.release_line(v_bistamp, 2, 1);
    IF v_released <> 1 THEN RAISE EXCEPTION 'Release failed'; END IF;

    BEGIN
        PERFORM app.release_line(v_bistamp, 2, 999);
        RAISE EXCEPTION 'Excess release was accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Release exceeds prepared quantity' THEN
            RAISE;
        END IF;
    END;

    SELECT o.bostamp INTO v_bostamp
    FROM phc.bo o WHERE NOT o.fechada ORDER BY o.obrano LIMIT 1;
    BEGIN
        PERFORM app.close_order(v_bostamp, 1, NULL);
        RAISE EXCEPTION 'Closing with missing reason was accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Reason is required when closing an incomplete order' THEN
            RAISE;
        END IF;
    END;

    PERFORM app.close_order(v_bostamp, 1, 'Demo test closure');
    IF NOT (SELECT fechada FROM phc.bo WHERE bostamp = v_bostamp) THEN
        RAISE EXCEPTION 'Closing the order failed';
    END IF;

    RAISE NOTICE 'All smoke tests passed (transaction will be rolled back)';
END;
$$;

ROLLBACK;
