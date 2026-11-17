    
-- Caso 1. Listado de Trabajadores
SELECT UPPER(TRIM(t.nombre) || ' ' || TRIM(t.appaterno) ||
             ' ' || TRIM(t.apmaterno)) AS "Nombre Completo Trabajador",
       TO_CHAR(t.numrut, 'FM9G999G999G990',
               'NLS_NUMERIC_CHARACTERS = '',.''')
           || '-' || UPPER(t.dvrut) AS "RUT Trabajador",
       UPPER(TRIM(tt.desc_categoria)) AS "Tipo Trabajador",
       UPPER(TRIM(c.nombre_ciudad)) AS "Ciudad Trabajador",
       TO_CHAR(ROUND(t.sueldo_base), '$9G999G990',
               'NLS_NUMERIC_CHARACTERS = '',.''') AS "Sueldo Base"
FROM trabajador t
LEFT JOIN tipo_trabajador tt
    ON tt.id_categoria = t.id_categoria_t
LEFT JOIN comuna_ciudad c
    ON c.id_ciudad = t.id_ciudad
WHERE t.sueldo_base BETWEEN 650000 AND 3000000
ORDER BY UPPER(TRIM(c.nombre_ciudad)) DESC NULLS LAST,
         t.sueldo_base ASC;
              
         
-- Caso 2. Listado de Cajeros
SELECT TO_CHAR(t.numrut, 'FM9G999G999G990',
               'NLS_NUMERIC_CHARACTERS = '',.''')
           || '-' || UPPER(t.dvrut) AS "RUT Trabajador",
       INITCAP(TRIM(t.nombre)) || ' ' || UPPER(TRIM(t.appaterno))
           AS "Nombre Trabajador",
       COUNT(tc.nro_ticket) AS "Total Tickets",
       TO_CHAR(ROUND(SUM(tc.monto_ticket)), '$999G999G999G999G990',
               'NLS_NUMERIC_CHARACTERS = '',.''') AS "Total Vendido",
       TO_CHAR(ROUND(NVL(SUM(ct.valor_comision), 0)), '$999G999G999G999G990',
               'NLS_NUMERIC_CHARACTERS = '',.''') AS "Comisión Total",
       UPPER(TRIM(tt.desc_categoria)) AS "Tipo Trabajador",
       UPPER(TRIM(c.nombre_ciudad)) AS "Ciudad Trabajador"
FROM trabajador t
JOIN tipo_trabajador tt
    ON tt.id_categoria = t.id_categoria_t
JOIN tickets_concierto tc
    ON tc.numrut_t = t.numrut
LEFT JOIN comisiones_ticket ct
    ON ct.nro_ticket = tc.nro_ticket
LEFT JOIN comuna_ciudad c
    ON c.id_ciudad = t.id_ciudad
WHERE UPPER(TRIM(tt.desc_categoria)) = 'CAJERO'
GROUP BY t.numrut, t.dvrut, t.nombre, t.appaterno,
         tt.desc_categoria, c.nombre_ciudad
HAVING SUM(tc.monto_ticket) > 50000
ORDER BY SUM(tc.monto_ticket) DESC, t.numrut ASC;


-- Caso 3. Listado de Bonificaciones
SELECT TO_CHAR(t.numrut, '9G999G999G990',
               'NLS_NUMERIC_CHARACTERS = '',.''') AS "RUT Trabajador",
       INITCAP(TRIM(t.nombre) || ' ' || TRIM(t.appaterno))
           AS "Trabajador Nombre",
       t.anio_ingreso AS "Año Ingreso",
       t.anios_antiguedad AS "Años Antigüedad",
       NVL(cf.total_cargas, 0) AS "Num. Cargas Familiares",
       LPAD(INITCAP(TRIM(i.nombre_isapre)),
            GREATEST(20, LENGTH(TRIM(i.nombre_isapre)))) AS "Nombre Isapre",
       TO_CHAR(ROUND(t.sueldo_base), '$9G999G990',
               'NLS_NUMERIC_CHARACTERS = '',.''') AS "Sueldo Base",
       CASE
           WHEN UPPER(TRIM(i.nombre_isapre)) = 'FONASA' THEN
               TO_CHAR(ROUND(t.sueldo_base * 0.01), '$9G999G990',
                       'NLS_NUMERIC_CHARACTERS = '',.''')
           ELSE LPAD('0', 11)
       END AS "Bono Fonasa",
       TO_CHAR(
           ROUND(t.sueldo_base *
                 CASE
                     WHEN t.anios_antiguedad <= 10 THEN 0.10
                     ELSE 0.15
                 END),
           '$9G999G990', 'NLS_NUMERIC_CHARACTERS = '',.'''
       ) AS "Bono Antigüedad",
       INITCAP(TRIM(a.nombre_afp)) AS "Nombre AFP",
       UPPER(TRIM(ec.desc_estcivil)) AS "Estado Civil"
FROM (
    SELECT numrut, nombre, appaterno, sueldo_base, cod_isapre, cod_afp,
           EXTRACT(YEAR FROM fecing) AS anio_ingreso,
           EXTRACT(YEAR FROM SYSDATE) - EXTRACT(YEAR FROM fecing)
               AS anios_antiguedad
    FROM trabajador
) t
JOIN isapre i
    ON i.cod_isapre = t.cod_isapre
JOIN afp a
    ON a.cod_afp = t.cod_afp
JOIN est_civil e
    ON e.numrut_t = t.numrut
JOIN estado_civil ec
    ON ec.id_estcivil = e.id_estcivil_est
LEFT JOIN (
    SELECT numrut_t, COUNT(*) AS total_cargas
    FROM asignacion_familiar
    GROUP BY numrut_t
) cf
    ON cf.numrut_t = t.numrut
WHERE e.fecter_estcivil IS NULL
   OR e.fecter_estcivil > SYSDATE
ORDER BY t.numrut ASC;