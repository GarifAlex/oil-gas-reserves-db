-- 3. Какие залежи и пласты входят в состав выбранного объекта на заданную дату?
-- CTE отбирает действующие пары. Начало периода включается, конец исключается.
WITH active_pairs AS (
    SELECT c.field_id, c.calc_object_no, c.reservoir_no, c.formation_no, c.valid_from, c.valid_to,
           p.as_of_date
    FROM reserves.calc_object_composition c
    CROSS JOIN (VALUES (1, 3, DATE '2023-12-31')) AS p(field_no, object_no, as_of_date)
    WHERE c.field_id = p.field_no AND c.calc_object_no = p.object_no
      AND daterange(c.valid_from, c.valid_to, '[)') @> p.as_of_date
)
SELECT a.as_of_date, o.field_id, o.calc_object_no, o.name AS object_name,
       r.reservoir_no, r.name AS reservoir_name, f.formation_no, f.name AS formation_name,
       a.valid_from, a.valid_to
FROM active_pairs a
JOIN reserves.calc_object o USING (field_id, calc_object_no)
JOIN reserves.reservoir r USING (field_id, reservoir_no)
JOIN reserves.formation f USING (field_id, formation_no)
ORDER BY r.reservoir_no, f.formation_no;
