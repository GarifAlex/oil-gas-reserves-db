-- 1. Каковы начальные и остаточные извлекаемые запасы по месторождениям и видам сырья на дату?
-- JOIN и SUM. Каждая оценка входит в итог один раз, независимо от числа пластов.
SELECT l.as_of_date, f.field_id, f.name AS field_name,
       r.code AS resource_code, r.unit, sum(l.initial_recoverable) AS total_recoverable,
       sum(l.cumulative_production) AS total_production,
       sum(l.remaining_recoverable) AS total_remaining_recoverable
FROM reserves.reserve_balance l
JOIN reserves.calc_object o USING (field_id, calc_object_no)
JOIN reserves.field f USING (field_id)
JOIN reserves.resource_type r USING (resource_type_id)
WHERE l.as_of_date = DATE '2025-12-31'
GROUP BY l.as_of_date, f.field_id, f.name, r.code, r.unit
ORDER BY f.field_id, r.code;
