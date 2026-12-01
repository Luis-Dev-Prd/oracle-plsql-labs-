CREATE OR REPLACE VIEW vw_emision_recibos_lab AS
WITH
/* =====================================================
   CTE 1: OFICINAS ELEGIBLES
   Seleccionar una oficina operativa por identificador.
   ===================================================== */
oficinas_elegibles AS (
    SELECT
        oficina_id,
        codigo_oficina,
        nombre_oficina
    FROM (
        SELECT
            o.oficina_id,
            o.codigo_oficina,
            o.nombre_oficina,
            ROW_NUMBER() OVER (
                PARTITION BY o.oficina_id
                ORDER BY
                    CASE WHEN o.es_principal = 1
                         THEN 0 ELSE 1 END,
                    o.vigencia_desde DESC,
                    o.registro_id
            ) AS rn
        FROM oficinas_lab o
        WHERE o.estado_oficina = 'ACTIVA'
          AND o.codigo_oficina IS NOT NULL
          AND o.vigencia_desde <= TRUNC(SYSDATE)
          AND (
                o.vigencia_hasta IS NULL
                OR o.vigencia_hasta > TRUNC(SYSDATE)
              )
    )
    WHERE rn = 1
),

/* =====================================================
   CTE 2: CONTEXTO DE POLIZAS
   Determinar polizas habilitadas para emitir recibos.
   ===================================================== */
contexto_polizas AS (
    SELECT
        p.poliza_id,
        p.numero_poliza,
        p.tipo_seguro,
        p.estado_poliza,
        p.vigencia_desde,
        p.vigencia_hasta,
        o.codigo_oficina,
        o.nombre_oficina,
        COALESCE(
            m.poliza_id,
            p.poliza_id
        ) AS poliza_maestra_id,
        COALESCE(
            m.numero_poliza,
            p.numero_poliza
        ) AS numero_poliza_maestra
    FROM polizas_lab p
    INNER JOIN cat_estados_poliza_lab e
        ON e.codigo_estado = p.estado_poliza
    INNER JOIN oficinas_elegibles o
        ON o.oficina_id = p.oficina_id
    LEFT JOIN polizas_vinculos_lab v
        ON v.poliza_id = p.poliza_id
    LEFT JOIN polizas_lab m
        ON m.poliza_id = v.poliza_maestra_id
    WHERE e.permite_emision = 1
      AND p.vigencia_hasta > p.vigencia_desde
),

/* =====================================================
   CTE 3: DOCUMENTOS CONCILIADOS
   Validar documentos, transacciones, moneda y vigencia.
   ===================================================== */
documentos_conciliados AS (
    SELECT
        p.poliza_id,
        o.obligacion_id,
        d.doc_id,
        t.endoso_id,
        d.moneda,
        d.fecha_emision,
        d.fecha_vencimiento,
        d.periodo_desde,
        d.periodo_hasta,
        COUNT(t.transaccion_id) AS cantidad_transacciones,
        SUM(t.importe) AS importe_total,
        SUM(t.saldo_pendiente) AS saldo_pendiente
    FROM contexto_polizas p
    INNER JOIN obligaciones_lab o
        ON o.poliza_id = p.poliza_id
    INNER JOIN transacciones_lab t
        ON t.obligacion_id = o.obligacion_id
    INNER JOIN documentos_lab d
        ON d.doc_id = t.doc_id
    WHERE o.estado = 'ACTIVA'
      AND t.estado = 'ACTIVA'
      AND d.estado = 'ACTIVO'
      AND d.clase_documento = 'EMISION'
      AND d.periodo_hasta > d.periodo_desde
      AND d.periodo_desde >= p.vigencia_desde
      AND d.periodo_hasta <= p.vigencia_hasta
      AND d.periodo_desde >= o.fecha_desde
      AND d.periodo_hasta <= o.fecha_hasta
    GROUP BY
        p.poliza_id,
        o.obligacion_id,
        d.doc_id,
        t.endoso_id,
        d.moneda,
        d.fecha_emision,
        d.fecha_vencimiento,
        d.periodo_desde,
        d.periodo_hasta,
        d.importe,
        o.moneda
    HAVING SUM(t.importe) = d.importe
       AND SUM(t.importe) > 0
       AND COUNT(
            CASE
                WHEN t.moneda = d.moneda
                 AND o.moneda = d.moneda
                THEN 1
            END
       ) = COUNT(*)
),

/* =====================================================
   CTE 4: COMISIONES POR DOCUMENTO
   Calcular importes comerciales y de coordinacion.
   ===================================================== */
comisiones_documento AS (
    SELECT
        c.poliza_id,
        c.endoso_id,
        cp.doc_id,
        cp.moneda,

        SUM(
            CASE
                WHEN c.tipo_comision = 'COMERCIALIZACION'
                 AND a.tipo_agente = 'PRODUCTOR'
                THEN cp.importe_comision
                ELSE 0
            END
        ) AS comision_agente,

        SUM(
            CASE
                WHEN c.tipo_comision = 'COORDINACION'
                 AND a.tipo_agente = 'COORDINADOR'
                 AND EXISTS (
                     SELECT 1
                     FROM comisiones_lab cc
                     INNER JOIN agentes_lab aa
                         ON aa.agente_id = cc.agente_id
                     INNER JOIN comisiones_parcialidades_lab cd
                         ON cd.comision_id = cc.comision_id
                     WHERE cc.poliza_id = c.poliza_id
                       AND cc.endoso_id = c.endoso_id
                       AND cc.tipo_comision = 'COMERCIALIZACION'
                       AND aa.tipo_agente = 'PRODUCTOR'
                       AND aa.estado_agente = 'ACTIVO'
                       AND aa.agente_superior_id = a.agente_id
                       AND cd.doc_id = cp.doc_id
                       AND cd.moneda = cp.moneda
                 )
                THEN cp.importe_comision
                ELSE 0
            END
        ) AS comision_promotor

    FROM comisiones_lab c
    INNER JOIN comisiones_parcialidades_lab cp
        ON cp.comision_id = c.comision_id
    INNER JOIN agentes_lab a
        ON a.agente_id = c.agente_id
    INNER JOIN cat_tipos_comision_lab tc
        ON tc.codigo_tipo = c.tipo_comision
    WHERE a.estado_agente = 'ACTIVO'
      AND tc.estado = 'ACTIVO'
    GROUP BY
        c.poliza_id,
        c.endoso_id,
        cp.doc_id,
        cp.moneda
),

/* =====================================================
   CTE 5: BASE DE EMISION
   Integrar contexto, documentos y comisiones.
   ===================================================== */
base_emision AS (
    SELECT
        p.codigo_oficina,
        p.nombre_oficina,
        p.poliza_id,
        p.numero_poliza,
        p.poliza_maestra_id,
        p.numero_poliza_maestra,
        p.tipo_seguro,
        d.obligacion_id,
        d.doc_id,
        d.endoso_id,
        d.moneda,
        d.importe_total,
        d.saldo_pendiente,
        NVL(c.comision_agente, 0) AS comision_agente,
        NVL(c.comision_promotor, 0) AS comision_promotor,
        d.periodo_desde,
        d.periodo_hasta,
        d.fecha_emision,
        d.fecha_vencimiento,
        d.cantidad_transacciones
    FROM contexto_polizas p
    INNER JOIN documentos_conciliados d
        ON d.poliza_id = p.poliza_id
    LEFT JOIN comisiones_documento c
        ON c.poliza_id = d.poliza_id
       AND c.endoso_id = d.endoso_id
       AND c.doc_id = d.doc_id
       AND c.moneda = d.moneda
),

/* =====================================================
   CTE 6: RECIBOS NUMERADOS
   Determinar la secuencia de parcialidades.
   ===================================================== */
recibos_numerados AS (
    SELECT
        b.*,
        ROW_NUMBER() OVER (
            PARTITION BY
                codigo_oficina,
                poliza_id,
                obligacion_id,
                endoso_id,
                moneda
            ORDER BY periodo_desde, doc_id
        ) AS numero_parcialidad,

        COUNT(*) OVER (
            PARTITION BY
                codigo_oficina,
                poliza_id,
                obligacion_id,
                endoso_id,
                moneda
        ) AS total_parcialidades

    FROM base_emision b
)

SELECT
    r.*,
    TO_CHAR(numero_parcialidad)
        || '/' ||
    TO_CHAR(total_parcialidades) AS parcialidad
FROM recibos_numerados r;