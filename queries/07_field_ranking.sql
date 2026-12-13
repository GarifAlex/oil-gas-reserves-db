-- 4. Каков рейтинг месторождений по извлекаемым запасам выбранного сырья на дату?
-- SUM и оконная функция RANK. При равных итогах место одинаковое.
SELECT rank() OVER (ORDER BY sum(l.initial_recoverable) DESC) AS field_rank,
       l.as_of_date, f.field_id, f.name AS field_name, r.code AS resource_code,
       r.unit, sum(l.initial_recoverable) AS total_recoverable
FROM reserves.reserve_line l
JOIN reserves.calc_object o USING (field_id, calc_object_no)
JOIN reserves.field f USING (field_id)
JOIN reserves.resource_type r USING (resource_type_id)
WHERE l.as_of_date = DATE '2025-12-31' AND r.code = 'OIL'
GROUP BY l.as_of_date, f.field_id, f.name, r.code, r.unit
ORDER BY field_rank, f.field_id;
