-- Проверка витрины на учебном наборе без изменения данных.
BEGIN READ ONLY;
DO $$
BEGIN
    IF (SELECT count(*) FROM mart.dim_date) <> 2922
       OR (SELECT count(*) FROM mart.dim_classification) <> 15
       OR (SELECT count(*) FROM mart.dim_calc_object) <> 612
       OR (SELECT count(*) FROM mart.dim_calc_object WHERE is_current) <> 501
       OR (SELECT count(DISTINCT (field_id, calc_object_no)) FROM mart.dim_calc_object) <> 501
       OR (SELECT count(*) FROM mart.fact_reserve) <> 6956 THEN
        RAISE EXCEPTION 'Размеры витрины отличаются от контрольного набора';
    END IF;

    -- Полное соединение выявляет как лишние факты, так и потерянные оценки.
    IF EXISTS (
        WITH restored AS (
            SELECT x.reserve_line_id, x.date_key, x.initial_geological, x.initial_recoverable,
                   x.cumulative_production, x.remaining_geological, x.remaining_recoverable,
                   o.calc_object_no, o.field_id, o.valid_from, o.valid_to, o.composition,
                   k.resource_code, k.unit, k.category_code
            FROM mart.fact_reserve x
            JOIN mart.dim_calc_object o USING (object_key)
            JOIN mart.dim_classification k USING (classification_key)
        ), source_data AS (
            SELECT l.reserve_line_id, l.as_of_date, l.initial_geological, l.initial_recoverable,
                   l.cumulative_production, l.remaining_geological, l.remaining_recoverable,
                   l.calc_object_no, o.field_id, r.code AS resource_code, r.unit,
                   c.code AS category_code
            FROM reserves.reserve_balance l
            JOIN reserves.calc_object o USING (field_id, calc_object_no)
            JOIN reserves.resource_type r USING (resource_type_id)
            JOIN reserves.reserve_category c USING (category_id)
        )
        SELECT 1 FROM source_data s FULL JOIN restored t USING (reserve_line_id)
        WHERE (s.as_of_date, s.initial_geological, s.initial_recoverable,
                   s.cumulative_production, s.remaining_geological, s.remaining_recoverable, s.calc_object_no, s.field_id,
               s.resource_code, s.unit, s.category_code)
              IS DISTINCT FROM
              (t.date_key, t.initial_geological, t.initial_recoverable,
                   t.cumulative_production, t.remaining_geological, t.remaining_recoverable, t.calc_object_no, t.field_id,
               t.resource_code, t.unit, t.category_code)
           OR t.date_key < t.valid_from OR t.date_key >= t.valid_to
           OR t.composition IS DISTINCT FROM ARRAY(
                SELECT ARRAY[c.reservoir_no, c.formation_no]
                FROM reserves.calc_object_composition c
                WHERE c.field_id = s.field_id AND c.calc_object_no = s.calc_object_no AND c.valid_from <= s.as_of_date
                  AND (c.valid_to IS NULL OR c.valid_to > s.as_of_date)
                ORDER BY c.reservoir_no, c.formation_no
           )
    ) THEN
        RAISE EXCEPTION 'Расхождение оценки или состава на дату состояния';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM mart.dim_calc_object a
        JOIN mart.dim_calc_object b ON b.field_id = a.field_id AND b.calc_object_no = a.calc_object_no
            AND b.valid_from = a.valid_to
        WHERE a.object_name = 'ПО-001-03' AND a.valid_to = DATE '2023-01-01'
          AND a.object_key <> b.object_key AND NOT a.is_current AND b.is_current
          AND a.composition <> b.composition
          AND cardinality(a.composition) = cardinality(b.composition)
    ) THEN
        RAISE EXCEPTION 'Не выявлена замена пласта ПО-001-03';
    END IF;
    RAISE NOTICE 'Все 6 956 оценок, периоды и состав на даты оценок совпадают с источником';
END;
$$;
ROLLBACK;
