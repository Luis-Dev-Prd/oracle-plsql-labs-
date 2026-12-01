SELECT codigo_oficina, poliza_id, poliza_maestra_id, obligacion_id, doc_id, parcialidad, moneda, importe_total, comision_agente, comision_promotor, cantidad_transacciones
FROM vw_emision_recibos_lab
ORDER BY poliza_id, numero_parcialidad;

SELECT codigo_oficina, poliza_id, obligacion_id, doc_id, endoso_id, moneda, COUNT(*) AS cantidad
FROM vw_emision_recibos_lab
GROUP BY codigo_oficina, poliza_id, obligacion_id, doc_id, endoso_id, moneda
HAVING COUNT(*) > 1;
