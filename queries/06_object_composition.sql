-- 3. Какие залежи и пласты входят в состав выбранного объекта на заданную дату?
-- CTE отбирает действующие пары. Начало периода включается, конец исключается.
WITH active_pairs AS (
    SELECT c.calc_object_id, c.reservoir_id, c.formation_id, c.valid_from, c.valid_to,
           p.as_of_date
    FROM reserves.calc_object_reservoir c
    CROSS JOIN (VALUES (3, DATE '2023-12-31')) AS p(object_id, as_of_date)
    WHERE c.calc_object_id = p.object_id
      AND daterange(c.valid_from, c.valid_to, '[)') @> p.as_of_date
)
SELECT a.as_of_date, o.calc_object_id, o.name AS object_name,
       r.reservoir_id, r.name AS reservoir_name, f.formation_id, f.name AS formation_name,
       a.valid_from, a.valid_to
FROM active_pairs a
JOIN reserves.calc_object o USING (calc_object_id)
JOIN reserves.reservoir r USING (reservoir_id)
JOIN reserves.formation f USING (formation_id)
ORDER BY r.reservoir_id, f.formation_id;
