CREATE VIEW app.v_order_lines AS
WITH picked AS (
    SELECT bistamp, SUM(delta) AS quantity
    FROM app.pick_events GROUP BY bistamp
), released AS (
    SELECT bistamp, SUM(quantity) AS quantity
    FROM app.release_events GROUP BY bistamp
), billed AS (
    SELECT bistamp, SUM(qtt) AS quantity
    FROM phc.fi GROUP BY bistamp
), line_data AS (
    SELECT b.bistamp, b.bostamp, b.ref, b.design, b.qtt AS ordered,
           COALESCE(p.quantity, 0)::numeric(14,4) AS picked,
           COALESCE(r.quantity, 0)::numeric(14,4) AS released,
           COALESCE(f.quantity, 0)::numeric(14,4) AS billed,
           b.epu AS unit_price, lp.price_origin,
           b.armazem, COALESCE(s.stock, 0)::numeric(14,4) AS warehouse_stock,
           COALESCE(s.rescli, 0)::numeric(14,4) AS warehouse_reserved,
           CASE WHEN NOT o.fechada AND NOT o2.anulado AND b.rescli
                THEN GREATEST(0, b.qtt - COALESCE(f.quantity, 0))
                ELSE 0 END AS own_reservation
    FROM phc.bi b
    JOIN phc.bo o ON o.bostamp = b.bostamp
    JOIN phc.bo2 o2 ON o2.bostamp = b.bostamp
    LEFT JOIN picked p ON p.bistamp = b.bistamp
    LEFT JOIN released r ON r.bistamp = b.bistamp
    LEFT JOIN billed f ON f.bistamp = b.bistamp
    LEFT JOIN app.line_prices lp ON lp.bistamp = b.bistamp
    LEFT JOIN phc.sa s ON s.ref = b.ref AND s.armazem = b.armazem
)
SELECT *,
       ordered - picked AS remaining_to_pick,
       picked - released AS remaining_to_release,
       released - billed AS released_not_billed,
       GREATEST(0, warehouse_stock - warehouse_reserved + own_reservation) AS available_for_line,
       (picked > ordered OR released > picked OR billed > released OR picked < 0) AS inconsistent
FROM line_data;

CREATE VIEW app.v_orders AS
SELECT o.bostamp, o.ndos, o.boano, o.obrano, o.no, o.nome, o.dataobra,
       o.etotaldeb, o.etotal, o.fechada,
       SUM(l.ordered) AS ordered_quantity,
       SUM(l.picked) AS picked_quantity,
       SUM(l.released) AS released_quantity,
       SUM(l.billed) AS billed_quantity,
       BOOL_OR(l.inconsistent) AS has_inconsistency,
       BOOL_OR(l.billed > 0) AND NOT BOOL_AND(l.billed >= l.ordered) AS partially_billed,
       CASE
           WHEN o.fechada OR BOOL_AND(l.billed >= l.ordered) THEN 'Completed/Invoiced'
           WHEN BOOL_AND(l.picked >= l.ordered) THEN 'Fully prepared'
           WHEN BOOL_OR(l.picked > 0) THEN 'Partially prepared'
           ELSE 'Open'
       END AS status
FROM phc.bo o
JOIN app.v_order_lines l ON l.bostamp = o.bostamp
JOIN phc.bo2 o2 ON o2.bostamp = o.bostamp AND NOT o2.anulado
GROUP BY o.bostamp, o.ndos, o.boano, o.obrano, o.no, o.nome,
         o.dataobra, o.etotaldeb, o.etotal, o.fechada;
