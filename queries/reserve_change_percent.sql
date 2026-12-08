CREATE OR REPLACE FUNCTION coursework.reserve_change_percent(
  previous_quantity numeric,
  current_quantity numeric
) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
  IF previous_quantity <= 0 OR current_quantity < 0
    OR previous_quantity >= 'Infinity'::numeric OR current_quantity >= 'Infinity'::numeric
  THEN
    RETURN NULL;
  END IF;

  RETURN round((current_quantity - previous_quantity) * 100 / previous_quantity, 2);
END;
$$;

COMMENT ON FUNCTION coursework.reserve_change_percent(numeric, numeric) IS
  'Процент изменения сопоставимых неотрицательных запасов. При нулевой или отсутствующей базе возвращает NULL.';

SELECT previous_quantity, current_quantity,
       coursework.reserve_change_percent(previous_quantity, current_quantity) AS actual_pct,
       expected_pct
FROM (VALUES (11200::numeric, 11300::numeric, 0.89::numeric),
             (100, 0, -100),
             (0, 100, NULL),
             (NULL, 100, NULL),
             (100, NULL, NULL),
             (-100, 25, NULL),
             (100, 'NaN'::numeric, NULL)) AS example(previous_quantity, current_quantity, expected_pct);
