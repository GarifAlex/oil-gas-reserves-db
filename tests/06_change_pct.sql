-- Ожидаемые результаты показаны рядом с фактическими для демонстрации в DBeaver.
SELECT p AS previous_value, c AS current_value, expected_pct,
       reserves.reserve_change_pct(p, c) AS actual_pct
FROM (VALUES (2709.028, 2547.419, -5.97), (100, 125, 25), (100, 100, 0),
             (100, 0, -100), (NULL, 125, NULL), (100, NULL, NULL),
             (0, 100, NULL), (0, 0, NULL)) AS examples(p, c, expected_pct);

DO $$
DECLARE
    bad numeric;
BEGIN
    IF reserves.reserve_change_pct(2709.028, 2547.419) IS DISTINCT FROM -5.97
       OR reserves.reserve_change_pct(100, 125) IS DISTINCT FROM 25
       OR reserves.reserve_change_pct(100, 100) IS DISTINCT FROM 0
       OR reserves.reserve_change_pct(100, 0) IS DISTINCT FROM -100
       OR reserves.reserve_change_pct(NULL, 125) IS NOT NULL
       OR reserves.reserve_change_pct(100, NULL) IS NOT NULL
       OR reserves.reserve_change_pct(0, 100) IS NOT NULL
       OR reserves.reserve_change_pct(0, 0) IS NOT NULL THEN
        RAISE EXCEPTION 'Ошибка расчёта изменения запасов';
    END IF;
    FOREACH bad IN ARRAY ARRAY[-1::numeric, 'NaN', 'Infinity', '-Infinity'] LOOP
        BEGIN
            PERFORM reserves.reserve_change_pct(10, bad);
            RAISE EXCEPTION 'Принято недопустимое значение %', bad;
        EXCEPTION WHEN invalid_parameter_value THEN NULL;
        END;
    END LOOP;
END;
$$;
