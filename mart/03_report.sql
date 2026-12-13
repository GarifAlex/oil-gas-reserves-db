-- Вопрос 5. Как изменились извлекаемые запасы нефти B1 у ПО-001-03?
-- LAG объединяет версии по исходному идентификатору объекта.
SELECT o.object_name, o.object_key, o.valid_from, o.valid_to, o.is_current,
       o.composition, d.date_key, k.resource_code, k.category_code, k.unit, f.initial_recoverable,
       f.initial_geological, f.cumulative_production, f.remaining_geological, f.remaining_recoverable,
       reserves.reserve_change_pct(lag(f.initial_recoverable) OVER w, f.initial_recoverable) AS change_pct,
       o.composition = lag(o.composition) OVER w AS same_composition
FROM mart.fact_reserve f
JOIN mart.dim_calc_object o USING (object_key)
JOIN mart.dim_classification k USING (classification_key)
JOIN mart.dim_date d USING (date_key)
WHERE o.field_id = 1 AND o.calc_object_no = 3 AND k.resource_code = 'OIL' AND k.category_code = 'B1'
WINDOW w AS (PARTITION BY o.field_id, o.calc_object_no, k.classification_key ORDER BY d.date_key)
ORDER BY d.date_key;
