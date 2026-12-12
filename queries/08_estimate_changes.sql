-- 5. Как изменились геологические и извлекаемые запасы объекта по сырью
-- и категории с предыдущей оценки? Совпадал ли состав на обе даты?
-- LAG обращается к предыдущей имеющейся оценке даже при пропуске года.
WITH history AS (
    SELECT l.calc_object_id, l.resource_type_id, l.category_id, l.as_of_date,
           l.geological, l.recoverable,
           -- Порядок пар фиксирован. Замена пласта меняет набор даже при равном числе пар.
           ARRAY(
               SELECT ARRAY[c.reservoir_id, c.formation_id]
               FROM reserves.calc_object_reservoir c
               WHERE c.calc_object_id = l.calc_object_id
                 AND daterange(c.valid_from, c.valid_to, '[)') @> l.as_of_date
               ORDER BY c.reservoir_id, c.formation_id
           ) AS composition
    FROM reserves.reserve_line l
    WHERE l.calc_object_id = 3
)
SELECT o.calc_object_id, o.name AS object_name, r.code AS resource_code,
       c.code AS category_code, r.unit, lag(h.as_of_date) OVER w AS previous_date,
       h.as_of_date, h.geological, h.geological - lag(h.geological) OVER w AS geological_change,
       h.recoverable, h.recoverable - lag(h.recoverable) OVER w AS recoverable_change,
       reserves.reserve_change_pct(lag(h.recoverable) OVER w, h.recoverable) AS recoverable_change_pct,
       h.composition = lag(h.composition) OVER w AS same_composition
FROM history h
JOIN reserves.calc_object o USING (calc_object_id)
JOIN reserves.resource_type r USING (resource_type_id)
JOIN reserves.reserve_category c USING (category_id)
WINDOW w AS (
    PARTITION BY h.calc_object_id, h.resource_type_id, h.category_id ORDER BY h.as_of_date
)
ORDER BY r.code, c.code, h.as_of_date;
