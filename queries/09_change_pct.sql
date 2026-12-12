-- Пункт 9, вопрос 5. На сколько процентов изменилась оценка с предыдущей даты?
-- Оба аргумента относятся к одному объекту, сырью, категории и единице измерения.
CREATE OR REPLACE FUNCTION reserves.reserve_change_pct(previous_value numeric, current_value numeric)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE AS $$
BEGIN
    IF previous_value IS NULL OR current_value IS NULL THEN
        RETURN NULL;
    END IF;
    IF previous_value < 0 OR current_value < 0
       OR previous_value >= 'Infinity'::numeric OR current_value >= 'Infinity'::numeric THEN
        RAISE EXCEPTION 'Оценки запасов должны быть конечными и неотрицательными'
            USING ERRCODE = '22023';
    END IF;
    -- При нулевой базе процент не определён, в том числе для перехода 0 → 0.
    IF previous_value = 0 THEN
        RETURN NULL;
    END IF;
    RETURN round(100 * (current_value - previous_value) / previous_value, 2);
END;
$$;

COMMENT ON FUNCTION reserves.reserve_change_pct(numeric, numeric) IS
    'Изменение оценки в процентах. Сначала предыдущая оценка, затем текущая. NULL при пропуске или нулевой базе.';
