-- Caso 1: Reportería de clientes
SELECT INITCAP(TRIM(c.pnombre || ' ' || c.appaterno || ' ' || c.apmaterno))
           AS "Nombre Cliente",
       TO_CHAR(c.numrun, 'FM9G999G999G990', 'NLS_NUMERIC_CHARACTERS = '',.''')
           || '-' || UPPER(c.dvrun) AS "RUT Cliente",
       TO_CHAR(c.fecha_inscripcion, 'FMMON-YYYY', 'NLS_DATE_LANGUAGE=SPANISH')
           AS "Fecha Inscripción",
       CASE
           WHEN c.cod_region IN (1, 2, 3, 4, 15) THEN 'Zona Norte'
           WHEN c.cod_region IN (5, 6, 7, 8, 13, 16) THEN 'Zona Centro'
           WHEN c.cod_region IN (9, 10, 11, 12, 14) THEN 'Zona Sur'
           ELSE 'Sin Clasificar'
       END AS "Zona cliente",
       tip.nombre_tipo_cliente AS "Tipo cliente",
       conteo.transacciones AS "Transacciones",
       TO_CHAR(tc.nro_tarjeta, 'TM9') AS "Número tarjeta",
       '$' || TO_CHAR(tc.cupo_compra, 'FM9G999G999G990',
                      'NLS_NUMERIC_CHARACTERS = '',.''') AS "Cupo compra",
       '$' || TO_CHAR(tc.cupo_disp_compra, 'FM9G999G999G990',
                      'NLS_NUMERIC_CHARACTERS = '',.''') AS "Cupo disponible",
       ROUND(tc.cupo_disp_compra * 100 / NULLIF(tc.cupo_compra, 0))
           AS "Disponibilidad %"
FROM (
    SELECT t.nro_tarjeta,
           COUNT(*) AS transacciones
    FROM transaccion_tarjeta_cliente t
    WHERE t.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
      AND t.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
    GROUP BY t.nro_tarjeta
    HAVING COUNT(*) >= &minimo_transacciones

    INTERSECT

    SELECT t.nro_tarjeta,
           COUNT(*) AS transacciones
    FROM transaccion_tarjeta_cliente t
    WHERE t.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
      AND t.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
    GROUP BY t.nro_tarjeta
    HAVING COUNT(CASE WHEN t.cod_tptran_tarjeta IN (102, 103) THEN 1 END) > 0
) conteo
JOIN tarjeta_cliente tc ON tc.nro_tarjeta = conteo.nro_tarjeta
JOIN cliente c ON c.numrun = tc.numrun
JOIN tipo_cliente tip ON tip.cod_tipo_cliente = c.cod_tipo_cliente
ORDER BY conteo.transacciones DESC,
         "Zona cliente" ASC,
         "Nombre Cliente" ASC;
         
         
-- Caso 2: Resumen de compras y avances
-- Borro el resumen anterior para evitar duplicados
DELETE FROM resumen_compra_avance_puntos;

INSERT INTO resumen_compra_avance_puntos (
    run_cliente,
    nombre_cliente,
    monto_compras_avances,
    categorizacion_cliente,
    puntos
)
SELECT TO_CHAR(base.numrun, 'FM900G000G000', 'NLS_NUMERIC_CHARACTERS = '',.''')
           || '-' || LOWER(base.dvrun) AS run_cliente,
       INITCAP(TRIM(base.pnombre
           || NVL2(base.snombre, ' ' || base.snombre, NULL)
           || ' ' || base.appaterno
           || NVL2(base.apmaterno, ' ' || base.apmaterno, NULL))) AS nombre_cliente,
       '$' || TO_CHAR(base.monto_acumulado, 'FM999G999G999G990',
                      'NLS_NUMERIC_CHARACTERS = '',.''') AS monto_compras_avances,
       CASE
           WHEN base.monto_acumulado < 100000 THEN 'SIN CATEGORIA'
           WHEN base.monto_acumulado <= 1000000 THEN 'BRONCE'
           WHEN base.monto_acumulado <= 4000000 THEN 'PLATA'
           WHEN base.monto_acumulado <= 8000000 THEN 'SILVER'
           WHEN base.monto_acumulado <= 15000000 THEN 'GOLD'
           ELSE 'PLATINUM'
       END AS categorizacion_cliente,
       0 AS puntos
FROM (
    SELECT c.numrun,
           c.dvrun,
           c.pnombre,
           c.snombre,
           c.appaterno,
           c.apmaterno,
           NVL(SUM(t.monto_total_transaccion), 0) AS monto_acumulado
    FROM cliente c
    JOIN tarjeta_cliente tc ON tc.numrun = c.numrun
    LEFT JOIN transaccion_tarjeta_cliente t
           ON t.nro_tarjeta = tc.nro_tarjeta
          AND t.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
          AND t.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
    WHERE c.fecha_inscripcion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -120)
      AND c.fecha_inscripcion < TRUNC(SYSDATE, 'YYYY')
    GROUP BY c.numrun, c.dvrun, c.pnombre, c.snombre, c.appaterno, c.apmaterno
) base;


-- Reviso que todos los clientes tengan 0 puntos al inicio
SELECT run_cliente,
       nombre_cliente,
       monto_compras_avances,
       categorizacion_cliente,
       puntos
FROM resumen_compra_avance_puntos
ORDER BY nombre_cliente;




-- Caso 3: Actualizacion de puntos
UPDATE resumen_compra_avance_puntos r
SET puntos = (
    SELECT ROUND(NVL(SUM(t.monto_total_transaccion), 0) * 250 / 10000)
    FROM tarjeta_cliente tc
    LEFT JOIN transaccion_tarjeta_cliente t
           ON t.nro_tarjeta = tc.nro_tarjeta
          AND t.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
          AND t.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
    WHERE tc.numrun = TO_NUMBER(
        REPLACE(SUBSTR(r.run_cliente, 1, INSTR(r.run_cliente, '-') - 1), '.', '')
    )
    GROUP BY tc.numrun
)
WHERE r.categorizacion_cliente <> 'SIN CATEGORIA'
  AND EXISTS (
      SELECT 1
      FROM tarjeta_cliente tc
      WHERE tc.numrun = TO_NUMBER(
          REPLACE(SUBSTR(r.run_cliente, 1, INSTR(r.run_cliente, '-') - 1), '.', '')
      )
        AND tc.cupo_compra >= 1000000
  );

-- Reviso como quedaron los puntos de cada cliente
SELECT run_cliente,
       nombre_cliente,
       monto_compras_avances,
       categorizacion_cliente,
       puntos
FROM resumen_compra_avance_puntos
ORDER BY nombre_cliente;


COMMIT;