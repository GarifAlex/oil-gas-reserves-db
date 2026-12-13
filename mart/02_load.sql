-- Полная пересборка учебной витрины по согласованному снимку источника.
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL search_path = pg_catalog, mart;
TRUNCATE fact_reserve, dim_date, dim_classification, dim_calc_object RESTART IDENTITY;

-- Календарь включает дни без оценок и полные годы на границах набора.
WITH bounds AS (
    SELECT date_trunc('year', min(as_of_date)::timestamp) AS first_day,
           date_trunc('year', max(as_of_date)::timestamp) + interval '1 year - 1 day' AS last_day
    FROM reserves.reserve_line
)
INSERT INTO dim_date (date_key, calendar_year, quarter_number, month_number)
SELECT d::date, extract(year FROM d), extract(quarter FROM d), extract(month FROM d)
FROM bounds CROSS JOIN LATERAL generate_series(first_day, last_day, interval '1 day') AS days(d);

INSERT INTO dim_classification (resource_code, resource_name, unit, category_code, category_name)
SELECT r.code, r.name, r.unit, c.code, c.name
FROM reserves.resource_type r CROSS JOIN reserves.reserve_category c
ORDER BY r.code, c.code;

-- SCD-2. На каждой границе пересчитываем весь набор пар, включая пустые промежутки.
-- Если одна пара закрылась и тут же открылась с теми же ID, новой версии нет.
WITH boundaries AS (
    SELECT field_id, calc_object_no, valid_from AS start_date FROM reserves.calc_object_composition
    UNION
    SELECT field_id, calc_object_no, valid_to FROM reserves.calc_object_composition WHERE valid_to IS NOT NULL
), states AS (
    SELECT b.field_id, b.calc_object_no, b.start_date,
           ARRAY(
               SELECT ARRAY[c.reservoir_no, c.formation_no]
               FROM reserves.calc_object_composition c
               WHERE c.field_id = b.field_id AND c.calc_object_no = b.calc_object_no
                 AND daterange(c.valid_from, c.valid_to, '[)') @> b.start_date
               ORDER BY c.reservoir_no, c.formation_no
           ) AS pairs
    FROM boundaries b
), compared AS (
    SELECT field_id, calc_object_no, start_date, pairs,
           lag(pairs) OVER (PARTITION BY field_id, calc_object_no ORDER BY start_date) AS prior_pairs
    FROM states
), versions AS (
    SELECT field_id, calc_object_no, start_date, pairs,
           lead(start_date) OVER (PARTITION BY field_id, calc_object_no ORDER BY start_date) AS end_date
    FROM compared WHERE pairs IS DISTINCT FROM prior_pairs
)
INSERT INTO dim_calc_object (calc_object_no, object_name, field_id, field_name,
                             composition, valid_from, valid_to)
SELECT o.calc_object_no, o.name, f.field_id, f.name, v.pairs, v.start_date, v.end_date
FROM versions v
JOIN reserves.calc_object o USING (field_id, calc_object_no)
JOIN reserves.field f USING (field_id)
WHERE cardinality(v.pairs) > 0
ORDER BY o.field_id, o.calc_object_no, v.start_date;

-- При пропуске версии LEFT JOIN даст NULL, обязательный ключ остановит загрузку.
INSERT INTO fact_reserve (reserve_line_id, date_key, object_key, classification_key,
                          initial_geological, initial_recoverable, cumulative_production)
SELECT l.reserve_line_id, l.as_of_date, o.object_key, k.classification_key,
       l.initial_geological, l.initial_recoverable, l.cumulative_production
FROM reserves.reserve_line l
JOIN reserves.resource_type r USING (resource_type_id)
JOIN reserves.reserve_category c USING (category_id)
JOIN dim_classification k ON k.resource_code = r.code AND k.category_code = c.code
LEFT JOIN dim_calc_object o ON o.field_id = l.field_id AND o.calc_object_no = l.calc_object_no
    AND daterange(o.valid_from, o.valid_to, '[)') @> l.as_of_date
ORDER BY l.as_of_date, l.reserve_line_id;

DO $$
BEGIN
    IF (SELECT count(*) FROM fact_reserve) <> (SELECT count(*) FROM reserves.reserve_line) THEN
        RAISE EXCEPTION 'Число фактов расходится с числом исходных оценок';
    END IF;
END;
$$;
COMMIT;
