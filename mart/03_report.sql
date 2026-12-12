-- Вопрос 5. Как изменились извлекаемые запасы нефти B1 у ПО-001-03?
-- LAG объединяет версии по исходному идентификатору объекта.
SELECT o.object_name, o.object_key, o.valid_from, o.valid_to, o.is_current,
       o.composition, d.date_key, k.resource_code, k.category_code, k.unit, f.recoverable,
       reserves.reserve_change_pct(lag(f.recoverable) OVER w, f.recoverable) AS change_pct,
       o.composition = lag(o.composition) OVER w AS same_composition
FROM mart.fact_reserve f
JOIN mart.dim_calc_object o USING (object_key)
JOIN mart.dim_classification k USING (classification_key)
JOIN mart.dim_date d USING (date_key)
WHERE o.calc_object_id = 3 AND k.resource_code = 'OIL' AND k.category_code = 'B1'
WINDOW w AS (PARTITION BY o.calc_object_id, k.classification_key ORDER BY d.date_key)
ORDER BY d.date_key;
