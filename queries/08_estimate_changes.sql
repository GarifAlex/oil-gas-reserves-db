-- 5. Как изменились геологические и извлекаемые запасы объекта по сырью
-- и категории с предыдущей оценки? Совпадал ли состав на обе даты?
-- LAG обращается к предыдущей имеющейся оценке даже при пропуске года.
WITH history AS (
    SELECT l.field_id, l.calc_object_no, l.resource_type_id, l.category_id, l.as_of_date,
           l.initial_geological, l.initial_recoverable, l.cumulative_production,
           l.remaining_geological, l.remaining_recoverable,
           -- Порядок пар фиксирован. Замена пласта меняет набор даже при равном числе пар.
           ARRAY(
               SELECT ARRAY[c.reservoir_no, c.formation_no]
               FROM reserves.calc_object_composition c
               WHERE c.field_id = l.field_id AND c.calc_object_no = l.calc_object_no
                 AND daterange(c.valid_from, c.valid_to, '[)') @> l.as_of_date
               ORDER BY c.reservoir_no, c.formation_no
           ) AS composition
    FROM reserves.reserve_balance l
    WHERE l.field_id = 1 AND l.calc_object_no = 3
)
SELECT o.field_id, o.calc_object_no, o.name AS object_name, r.code AS resource_code,
       c.code AS category_code, r.unit, lag(h.as_of_date) OVER w AS previous_date,
       h.as_of_date, h.initial_geological, h.initial_geological - lag(h.initial_geological) OVER w AS geological_change,
       h.initial_recoverable, h.initial_recoverable - lag(h.initial_recoverable) OVER w AS recoverable_change,
       reserves.reserve_change_pct(lag(h.initial_recoverable) OVER w, h.initial_recoverable) AS recoverable_change_pct,
       h.cumulative_production, h.remaining_geological, h.remaining_recoverable,
       h.remaining_recoverable - lag(h.remaining_recoverable) OVER w AS remaining_change,
       h.composition = lag(h.composition) OVER w AS same_composition
FROM history h
JOIN reserves.calc_object o USING (field_id, calc_object_no)
JOIN reserves.resource_type r USING (resource_type_id)
JOIN reserves.reserve_category c USING (category_id)
WINDOW w AS (
    PARTITION BY h.field_id, h.calc_object_no, h.resource_type_id, h.category_id ORDER BY h.as_of_date
)
ORDER BY r.code, c.code, h.as_of_date;
