SELECT status, COUNT(*) AS total_orders
FROM app.v_orders
GROUP BY status
ORDER BY status;

SELECT obrano, nome, dataobra, status,
       ordered_quantity, picked_quantity, released_quantity, billed_quantity
FROM app.v_orders
ORDER BY obrano LIMIT 20;

SELECT bistamp, ref, design, ordered, picked, released, billed,
       remaining_to_pick, released_not_billed, available_for_line, inconsistent
FROM app.v_order_lines
ORDER BY bostamp, bistamp LIMIT 20;

SELECT s.ref, s.design, w.stock, w.rescli,
       w.stock - w.rescli AS available
FROM phc.st s JOIN phc.sa w ON w.ref = s.ref AND w.armazem = 1
ORDER BY available ASC LIMIT 20;

SELECT COUNT(*) AS customers FROM phc.cl;
SELECT COUNT(*) AS products FROM phc.st;
SELECT COUNT(*) AS orders FROM phc.bo;
SELECT COUNT(*) AS lines FROM phc.bi;
SELECT COUNT(*) AS invoices FROM phc.ft;
