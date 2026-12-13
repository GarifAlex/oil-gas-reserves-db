-- 2. У каких объектов извлекаемые запасы выбранного сырья и категории выше
-- среднего по своему месторождению на указанную дату?
-- Коррелированный подзапрос вычисляет среднее по той же выборке, включая сам объект.
WITH estimates AS (
    SELECT o.field_id, o.calc_object_no, o.name AS object_name, l.as_of_date,
           r.code AS resource_code, c.code AS category_code, r.unit, l.initial_recoverable
    FROM reserves.reserve_line l
    JOIN reserves.calc_object o USING (field_id, calc_object_no)
    JOIN reserves.resource_type r USING (resource_type_id)
    JOIN reserves.reserve_category c USING (category_id)
    WHERE l.as_of_date = DATE '2025-12-31'
      AND r.code = 'OIL' AND c.code = 'C1'
)
SELECT e.as_of_date, f.field_id, f.name AS field_name, e.calc_object_no, e.object_name,
       e.resource_code, e.category_code, e.unit, e.initial_recoverable, a.field_average
FROM estimates e
JOIN reserves.field f USING (field_id)
CROSS JOIN LATERAL (
    SELECT avg(other.initial_recoverable) AS field_average
    FROM estimates other
    WHERE other.field_id = e.field_id
) a
WHERE e.initial_recoverable > a.field_average
ORDER BY f.field_id, e.initial_recoverable DESC, e.calc_object_no;
