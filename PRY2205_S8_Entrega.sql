-- PRY2205  Semana 08  Control de acceso a bases de datos

-- Caso 1 ADMIN

CREATE USER PRY2205_USER1
    IDENTIFIED BY "CLAVE_USUARIO_1"
    DEFAULT TABLESPACE DATA
    TEMPORARY TABLESPACE TEMP
    QUOTA 50M ON DATA;

-- USER2 guarda el informe en una tabla del dueño, por eso su cuota es cero
CREATE USER PRY2205_USER2
    IDENTIFIED BY "CLAVE_USUARIO_2"
    DEFAULT TABLESPACE DATA
    TEMPORARY TABLESPACE TEMP
    QUOTA 0 ON DATA;

CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

GRANT CREATE SESSION TO PRY2205_USER1, PRY2205_USER2;
GRANT CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE,
      CREATE ROLE, CREATE SYNONYM, CREATE PUBLIC SYNONYM
TO PRY2205_ROL_D;

GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

-- Preparación de las tablas PRY2205_USER1
-- En un esquema nuevo cargar primero el archivo "CreaEsquemaPoblado"
-- Poner el ajuste de fecha al comienzo de esa carga para que se aplique


ALTER SESSION SET NLS_DATE_FORMAT = 'DD-MM-YYYY';

-- Caso 1 PRY2205_USER1
-- Continuar aqui despues de cargar las tablas del archivo "CreaEsquemaPoblado"

-- nombres que usara USER2 para armar el informe
CREATE PUBLIC SYNONYM S8_PRESTAMO FOR PRY2205_USER1.PRESTAMO;
CREATE PUBLIC SYNONYM S8_ALUMNO FOR PRY2205_USER1.ALUMNO;
CREATE PUBLIC SYNONYM S8_CARRERA FOR PRY2205_USER1.CARRERA;
CREATE PUBLIC SYNONYM S8_LIBRO FOR PRY2205_USER1.LIBRO;
CREATE PUBLIC SYNONYM S8_VALOR_MULTA FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;
CREATE PUBLIC SYNONYM S8_REBAJA_MULTA FOR PRY2205_USER1.REBAJA_MULTA;
CREATE PUBLIC SYNONYM S8_DETALLE FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;

-- sinonimos del resumen quedan en el esquema donde se crea la vista
CREATE SYNONYM S8_RES_DETALLE FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;
CREATE SYNONYM S8_RES_PRESTAMO FOR PRY2205_USER1.PRESTAMO;
CREATE SYNONYM S8_RES_ALUMNO FOR PRY2205_USER1.ALUMNO;
CREATE SYNONYM S8_RES_CARRERA FOR PRY2205_USER1.CARRERA;

-- rol de USER2 puede leer las tablas del informe y guardar el detalle
GRANT SELECT ON PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT ON ALUMNO TO PRY2205_ROL_P;
GRANT SELECT ON CARRERA TO PRY2205_ROL_P;
GRANT SELECT ON LIBRO TO PRY2205_ROL_P;
GRANT SELECT ON VALOR_MULTA_PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT ON REBAJA_MULTA TO PRY2205_ROL_P;
GRANT SELECT, INSERT ON DETALLE_PRESTAMO_MENSUAL TO PRY2205_ROL_P;

-- USER1 crea la secuencia y USER2 la usa al guardar el informe
CREATE SEQUENCE SEQ_DET_PRESTAMO_MENSUAL
    START WITH 1
    INCREMENT BY 1;

GRANT SELECT ON SEQ_DET_PRESTAMO_MENSUAL TO PRY2205_ROL_P;


-- Caso 2 PRY2205_USER2
-- Se usa la multa menor si coinciden dos tramos, 0 si no hay tramo y NULL si el libro sigue pendiente

INSERT INTO S8_DETALLE (
    correlativo, fecha_proceso, prestamoid, libro, ejemplarid,
    alumno, carrera, dias_atraso_devolucion, valor_multa
)
SELECT PRY2205_USER1.SEQ_DET_PRESTAMO_MENSUAL.NEXTVAL,
       datos.fecha_proceso,
       datos.prestamoid,
       datos.libro,
       datos.ejemplarid,
       datos.alumno,
       datos.carrera,
       datos.dias_atraso_devolucion,
       CASE
           WHEN datos.fecha_entrega IS NOT NULL THEN
               ROUND(
                   NVL((
                       SELECT MIN(tramo.valor_multa)
                       FROM S8_VALOR_MULTA tramo
                       WHERE datos.dias_atraso_devolucion
                             BETWEEN tramo.cant_dias_ini AND tramo.cant_dias_ter
                   ), 0) * (1 - NVL(datos.porc_rebaja_multa, 0) / 100)
               )
       END AS valor_multa
FROM (
    SELECT TO_CHAR(SYSDATE, 'MM/YYYY') AS fecha_proceso,
           p.prestamoid,
           l.nombre_libro AS libro,
           p.ejemplarid,
           TRIM(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno) AS alumno,
           c.descripcion AS carrera,
           p.fecha_entrega,
           GREATEST(
               NVL(TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino), 0), 0
           ) AS dias_atraso_devolucion,
           r.porc_rebaja_multa
    FROM S8_PRESTAMO p
    JOIN S8_LIBRO l ON l.libroid = p.libroid
    JOIN S8_ALUMNO a ON a.alumnoid = p.alumnoid
    JOIN S8_CARRERA c ON c.carreraid = a.carreraid
    LEFT JOIN S8_REBAJA_MULTA r ON r.carreraid = c.carreraid
    WHERE p.fecha_inicio >= ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -12)
      AND p.fecha_inicio <  ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -11)
) datos
-- Al ejecutar el informe de nuevo se omiten los prestamos ya guardados para ese período
WHERE NOT EXISTS (
    SELECT 1
    FROM S8_DETALLE guardado
    WHERE guardado.fecha_proceso = datos.fecha_proceso
      AND guardado.prestamoid = datos.prestamoid
);

COMMIT;

SELECT correlativo, fecha_proceso, prestamoid, libro, ejemplarid,
       alumno, carrera, dias_atraso_devolucion, valor_multa
FROM S8_DETALLE
WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
ORDER BY correlativo;

-- Caso 3.1  PRY2205_USER1
-- Cuenta por ID para que un alumno aparezca una sola vez en cada conteo

CREATE OR REPLACE VIEW VW_RESUMEN_PRESTAMO_MENSUAL AS
SELECT ROW_NUMBER() OVER (
           PARTITION BY d.fecha_proceso
           ORDER BY d.carrera, a.carreraid
       ) AS correlativo,
       d.fecha_proceso,
       d.carrera,
       matricula.total_alumnos_carrera,
       COUNT(DISTINCT p.alumnoid) AS total_alumnos_solicita_libro,
       COUNT(DISTINCT CASE
           WHEN p.fecha_entrega IS NOT NULL
                AND d.dias_atraso_devolucion = 0 THEN p.alumnoid
       END) AS total_devol_en_plazo,
       COUNT(DISTINCT CASE
           WHEN p.fecha_entrega IS NOT NULL
                AND d.dias_atraso_devolucion > 0 THEN p.alumnoid
       END) AS total_devol_fuera_plazo,
       NVL(SUM(d.valor_multa), 0) AS valor_total_multa
FROM S8_RES_DETALLE d
JOIN S8_RES_PRESTAMO p ON p.prestamoid = d.prestamoid
JOIN S8_RES_ALUMNO a ON a.alumnoid = p.alumnoid
JOIN (
    -- Cuenta a todos los alumnos de la carrera aunque no hayan pedido libros
    SELECT c.carreraid, COUNT(*) AS total_alumnos_carrera
    FROM S8_RES_CARRERA c
    JOIN S8_RES_ALUMNO a ON a.carreraid = c.carreraid
    GROUP BY c.carreraid
) matricula ON matricula.carreraid = a.carreraid
GROUP BY d.fecha_proceso, d.carrera, a.carreraid, matricula.total_alumnos_carrera
WITH READ ONLY;

SELECT *
FROM VW_RESUMEN_PRESTAMO_MENSUAL
WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
ORDER BY carrera;



-- Caso 3.2 PRY2205_USER1

-- Actualiza las estadisticas ahora que el detalle tiene datos
BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(
        ownname => USER,
        tabname => 'DETALLE_PRESTAMO_MENSUAL',
        cascade => TRUE
    );
END;
/

-- Guarda el plan antes de crear el indice
EXPLAIN PLAN SET STATEMENT_ID = 'S8_SIN_IDX' FOR
SELECT *
FROM VW_RESUMEN_PRESTAMO_MENSUAL
WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
ORDER BY carrera;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S8_SIN_IDX', 'TYPICAL'));

-- Filtra por periodo, el índice incluye los datos que lee del detalle
CREATE INDEX IDX_S8_DETALLE_PERIODO
ON DETALLE_PRESTAMO_MENSUAL (
    fecha_proceso,
    prestamoid,
    carrera,
    dias_atraso_devolucion,
    valor_multa
);


-- Saca el plan de la misma consulta con el indice creado
EXPLAIN PLAN SET STATEMENT_ID = 'S8_CON_IDX' FOR
SELECT *
FROM VW_RESUMEN_PRESTAMO_MENSUAL
WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
ORDER BY carrera;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S8_CON_IDX', 'TYPICAL'));

-- Compara el costo y la forma de acceder a la tabla de detalle
SELECT statement_id, id, operation, options, object_name, cost
FROM plan_table
WHERE statement_id IN ('S8_SIN_IDX', 'S8_CON_IDX')
  AND (id = 0 OR object_name IN (
      'DETALLE_PRESTAMO_MENSUAL',
      'PK_DET_PRESTAMO_MENSUAL',
      'IDX_S8_DETALLE_PERIODO'
  ))
ORDER BY statement_id, id;

-- En la prueba el costo estimado paso de 12 a 11.
-- El plan cambio de INDEX SKIP SCAN y acceso por ROWID a INDEX RANGE SCAN sobre IDX_S8_DETALLE_PERIODO.


