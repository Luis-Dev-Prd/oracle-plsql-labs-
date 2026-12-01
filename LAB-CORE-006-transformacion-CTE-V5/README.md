# LAB-CORE-006 | Oracle SQL — Transformación e integración de datos

Laboratorio didáctico con datos ficticios: seis CTE para construir candidatos a emisión de recibos.

## Contenido
- `index.html`: demostración visual autónoma; abrir en Chrome. Intervalo inicial de 10 segundos por escena. Modo grabación sin controles; ESC para regresar.
- `sql/01_vista_emision.sql`: SQL mostrado en la demostración.
- `sql/02_validacion.sql`: consultas de verificación.
- `docs/publicacion_linkedin.txt`: texto aprobado.

## Dependencias
El SQL requiere el modelo LAB existente: oficinas_lab, polizas_lab, polizas_vinculos_lab, cat_estados_poliza_lab, obligaciones_lab, transacciones_lab, documentos_lab, comisiones_lab, comisiones_parcialidades_lab, agentes_lab y cat_tipos_comision_lab. Este paquete no instala dichas tablas ni sus datos. El HTML funciona de forma independiente y no se conecta a Oracle.

## Evidencia del escenario base
4 candidatos, 16 transacciones, 46.400 ARS, 200 ARS de comisión comercial y 30 ARS de coordinación; cero duplicados según la clave funcional. Resultados finales comprobados por ejecución en Oracle; resultados intermedios ilustrativos. Casos excepcionales y carga persistente fuera del alcance. El recorrido representa dependencias lógicas, no el plan físico de ejecución.
