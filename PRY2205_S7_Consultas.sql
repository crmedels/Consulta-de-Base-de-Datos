CREATE OR REPLACE SYNONYM syn_trabajador FOR trabajador;
CREATE OR REPLACE SYNONYM syn_bono_antiguedad FOR bono_antiguedad;
CREATE OR REPLACE SYNONYM syn_tickets_concierto FOR tickets_concierto;

INSERT INTO detalle_bonificaciones_trabajador (
    num,
    rut,
    nombre_trabajador,
    sueldo_base,
    num_ticket,
    direccion,
    sistema_salud,
    monto,
    bonif_x_ticket,
    simulacion_x_ticket,
    simulacion_antiguedad
)
SELECT
    seq_det_bonif.NEXTVAL,
    d.rut,
    d.nombre_trabajador,
    TO_CHAR(d.sueldo_base, 'FM$99G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.'''),
    d.num_ticket,
    d.direccion,
    d.sistema_salud,
    TO_CHAR(d.monto, 'FM$99G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.'''),
    TO_CHAR(d.bonif_x_ticket, 'FM$99G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.'''),
    TO_CHAR(d.sueldo_base + d.bonif_x_ticket, 'FM$99G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.'''),
    TO_CHAR(d.simulacion_antiguedad, 'FM$99G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.''')
FROM (
    SELECT
        TO_CHAR(t.numrut, 'FM9999999990') || '-' || UPPER(t.dvrut) AS rut,
        INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno)
            AS nombre_trabajador,
        t.sueldo_base,
        NVL(TO_CHAR(tc.nro_ticket, 'FM9999999990'), 'No hay info') AS num_ticket,
        INITCAP(t.direccion) AS direccion,
        i.nombre_isapre AS sistema_salud,
        NVL(tc.monto_ticket, 0) AS monto,
        ROUND(
            CASE
                WHEN tc.monto_ticket > 100000 THEN tc.monto_ticket * 0.07
                WHEN tc.monto_ticket > 50000 THEN tc.monto_ticket * 0.05
                ELSE 0
            END
        ) AS bonif_x_ticket,
        ROUND(t.sueldo_base * (1 + NVL(b.porcentaje, 0))) AS simulacion_antiguedad
    FROM syn_trabajador t
    JOIN isapre i
        ON i.cod_isapre = t.cod_isapre
    -- Así también aparecen los trabajadores que no vendieron tickets.
    LEFT JOIN syn_tickets_concierto tc
        ON tc.numrut_t = t.numrut
    -- Si sus años trabajados quedan fuera de los tramos, se mantiene el sueldo base.
    LEFT JOIN syn_bono_antiguedad b
        ON TRUNC(MONTHS_BETWEEN(TRUNC(SYSDATE), t.fecing) / 12)
           BETWEEN b.limite_inferior AND b.limite_superior
    WHERE i.porc_descto_isapre > 4
      AND TRUNC(MONTHS_BETWEEN(TRUNC(SYSDATE), t.fecnac) / 12) < 50
    ORDER BY monto DESC, nombre_trabajador ASC
) d;



SELECT *
FROM detalle_bonificaciones_trabajador
ORDER BY TO_NUMBER(REPLACE(REPLACE(monto, '$'), '.')) DESC,
         nombre_trabajador ASC;

COMMIT;


CREATE OR REPLACE SYNONYM syn_bono_escolar FOR bono_escolar;

CREATE OR REPLACE VIEW v_aumentos_estudios AS
SELECT
    TO_CHAR(t.numrut, 'FM9G999G999G990',
            'NLS_NUMERIC_CHARACTERS='',.''') || '-' || UPPER(t.dvrut)
        AS rut_trabajador,
    INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno)
        AS trabajador,
    b.descrip AS descrip,
    TO_CHAR(NVL(b.porc_bono, 0), 'FM0000000') AS pct_estudios,
    t.sueldo_base AS sueldo_actual,
    ROUND(t.sueldo_base * NVL(b.porc_bono, 0) / 100) AS aumento,
    TO_CHAR(
        ROUND(t.sueldo_base * (1 + NVL(b.porc_bono, 0) / 100)),
        'FM$99G999G999G990',
        'NLS_NUMERIC_CHARACTERS='',.'''
    ) AS sueldo_aumentado
FROM syn_trabajador t
JOIN syn_bono_escolar b
    ON b.id_escolar = t.id_escolaridad_t
LEFT JOIN tipo_trabajador tt
    ON tt.id_categoria = t.id_categoria_t
-- También entran quienes tienen una o dos cargas, aunque tengan otro cargo.
WHERE tt.desc_categoria = 'CAJERO'
   OR t.numrut IN (
       SELECT af.numrut_t
       FROM asignacion_familiar af
       GROUP BY af.numrut_t
       HAVING COUNT(*) BETWEEN 1 AND 2
   )
WITH READ ONLY;

SELECT *
FROM v_aumentos_estudios
ORDER BY TO_NUMBER(pct_estudios) ASC, trabajador ASC;


-- Primero reviso el plan con el apellido tal como esta guardado
EXPLAIN PLAN SET STATEMENT_ID = 'S7_APM_ANTES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY 3;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_APM_ANTES', 'TYPICAL'));

-- Ahora reviso que acceso usa Oracle cuando el filtro lleva UPPER.
EXPLAIN PLAN SET STATEMENT_ID = 'S7_UPPER_ANTES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY 3;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_UPPER_ANTES', 'TYPICAL'));


CREATE INDEX idx_trabajador_apm
ON trabajador (apmaterno);

CREATE INDEX idx_trabajador_apm_2
ON trabajador (UPPER(apmaterno));



EXPLAIN PLAN SET STATEMENT_ID = 'S7_APM_DESPUES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY 3;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_APM_DESPUES', 'TYPICAL'));

EXPLAIN PLAN SET STATEMENT_ID = 'S7_UPPER_DESPUES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY 3;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_UPPER_DESPUES', 'TYPICAL'));


ALTER SESSION SET optimizer_ignore_hints = FALSE;

-- Como salio lectura completa, pruebo con el índice del apellido materno
EXPLAIN PLAN SET STATEMENT_ID = 'S7_APM_CON_INDICE' FOR
SELECT /*+ INDEX(t idx_trabajador_apm) */
       t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY 3;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_APM_CON_INDICE', 'TYPICAL'));


-- Pruebo el indice que guarda el apellido en mayusculas
EXPLAIN PLAN SET STATEMENT_ID = 'S7_UPPER_CON_INDICE' FOR
SELECT /*+ INDEX(t idx_trabajador_apm_2) */
       t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY 3;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_UPPER_CON_INDICE', 'TYPICAL'));

-- Con los indices creados Oracle seguía leyendo toda la tabla
-- Al indicar que indice usar ambos planes mostraron INDEX RANGE SCAN
-- El costo total estimado siguio en 3 en las dos consultas