-- Процент выработанности: функция защищена от NULL и деления на ноль.
CREATE OR REPLACE FUNCTION reserves.depletion_percent(p_produced NUMERIC,p_initial NUMERIC)
RETURNS NUMERIC LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  IF p_produced IS NULL OR p_initial IS NULL OR p_initial <= 0 OR p_produced < 0 THEN
    RETURN NULL;
  END IF;
  RETURN ROUND(100*p_produced/p_initial,2);
END;
$$;

SELECT reserves.depletion_percent(12,40) AS expected_30;
SELECT reserves.depletion_percent(12,0) AS expected_null;
SELECT reserves.depletion_percent(NULL,40) AS expected_null;
SELECT reserves.depletion_percent(-1,40) AS expected_null;
