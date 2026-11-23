
-- Caso 1: contadores y vendedores que trabajan como dependientes.
-- Su año de inscripción debe superar el promedio redondeado de todos los clientes.

SELECT TO_CHAR(c.numrun,
               'FM99G999G999',
               'NLS_NUMERIC_CHARACTERS='',.''')
       || '-' || c.dvrun AS "RUT Cliente",
       INITCAP(TRIM(c.pnombre) || ' ' ||
               TRIM(c.appaterno)) AS "Nombre Cliente",
       UPPER(po.nombre_prof_ofic) AS "Profesión Cliente",
       TO_CHAR(c.fecha_inscripcion,
               'DD-MM-YYYY') AS "Fecha de Inscripción",
       c.direccion AS "Dirección Cliente"
FROM CLIENTE c
JOIN PROFESION_OFICIO po
    ON c.cod_prof_ofic = po.cod_prof_ofic
JOIN TIPO_CLIENTE tc
    ON c.cod_tipo_cliente = tc.cod_tipo_cliente
WHERE UPPER(tc.nombre_tipo_cliente) = 'TRABAJADORES DEPENDIENTES'
  AND UPPER(po.nombre_prof_ofic) IN ('CONTADOR', 'VENDEDOR')
  AND EXTRACT(YEAR FROM c.fecha_inscripcion) >
      (
          SELECT ROUND(AVG(EXTRACT(YEAR FROM c2.fecha_inscripcion)))
          FROM CLIENTE c2
      )
ORDER BY c.numrun ASC;
 
       
-- Caso 2: clientes con cupo disponible igual o mayor al máximo del año pasado.
-- El resultado se guarda en CLIENTES_CUPOS_COMPRA.
CREATE TABLE CLIENTES_CUPOS_COMPRA AS
SELECT TO_CHAR(c.numrun, 'FM9999999990')
       || '-' || UPPER(c.dvrun) AS RUT_CLIENTE,

       -- Se resta un año si el cliente todavía no cumple años.
       EXTRACT(YEAR FROM SYSDATE)
       - EXTRACT(YEAR FROM c.fecha_nacimiento)
       - CASE
             WHEN TO_CHAR(SYSDATE, 'MMDD') <
                  TO_CHAR(c.fecha_nacimiento, 'MMDD')
             THEN 1
             ELSE 0
         END AS EDAD,

       TO_CHAR(t.cupo_disp_compra,
               'FM$9G999G999G990',
               'NLS_NUMERIC_CHARACTERS='',.''')
           AS CUPO_DISPONIBLE_COMPRA,

       UPPER(tc.nombre_tipo_cliente) AS TIPO_CLIENTE
FROM CLIENTE c
JOIN TARJETA_CLIENTE t
    ON c.numrun = t.numrun
JOIN TIPO_CLIENTE tc
    ON c.cod_tipo_cliente = tc.cod_tipo_cliente
WHERE t.cupo_disp_compra >=
      (
          SELECT MAX(t2.cupo_disp_compra)
          FROM TARJETA_CLIENTE t2
          WHERE EXTRACT(YEAR FROM t2.fecha_solic_tarjeta) =
                EXTRACT(YEAR FROM SYSDATE) - 1
      )
ORDER BY EDAD ASC; 

-- Revisar los datos que quedaron guardados.
SELECT RUT_CLIENTE,
       EDAD,
       CUPO_DISPONIBLE_COMPRA,
       TIPO_CLIENTE
FROM CLIENTES_CUPOS_COMPRA
ORDER BY EDAD ASC;