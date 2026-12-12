-- Контрольный набор пункта 6. Ожидаемые числа относятся к чистой установке.
BEGIN READ ONLY;
SET LOCAL search_path = pg_catalog, reserves;

DO $$
DECLARE
    total bigint;
    changed bigint;
BEGIN
    SELECT count(*) INTO total FROM reserve_line;
    IF total < 1000 THEN
        RAISE EXCEPTION 'Пункт 6 требует минимум 1 000 оценок, найдено %', total;
    END IF;
    IF total <> 6956 OR (SELECT count(*) FROM field) <> 80
       OR (SELECT count(*) FROM formation) <> 24 OR (SELECT count(*) FROM reservoir) <> 551
       OR (SELECT count(*) FROM calc_object) <> 501
       OR (SELECT count(*) FROM calc_object_reservoir) <> 662 THEN
        RAISE EXCEPTION 'Число записей отличается от контрольного набора пункта 6';
    END IF;

    IF EXISTS (
        SELECT 1 FROM reserve_line
        WHERE geological <= 0 OR recoverable <= 0 OR recoverable > geological
           OR geological = 'NaN'::numeric OR recoverable = 'NaN'::numeric
    ) OR EXISTS (
        SELECT 1 FROM reserve_line
        GROUP BY calc_object_id, resource_type_id, category_id, as_of_date HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Повтор оценки или недопустимые величины в учебных данных';
    END IF;

    IF EXISTS (
        SELECT 1 FROM calc_object_reservoir c
        JOIN calc_object o USING (calc_object_id)
        JOIN reservoir r USING (reservoir_id)
        WHERE o.field_id <> r.field_id
    ) OR EXISTS (
        SELECT 1 FROM reserve_line l
        WHERE NOT EXISTS (
            SELECT 1 FROM calc_object_reservoir c
            WHERE c.calc_object_id = l.calc_object_id
              AND c.valid_from <= l.as_of_date AND (c.valid_to IS NULL OR c.valid_to > l.as_of_date)
        )
    ) THEN
        RAISE EXCEPTION 'Ошибочная привязка залежи или отсутствие состава на дату оценки';
    END IF;

    IF EXISTS (
        SELECT 1 FROM reserve_line l JOIN resource_type r USING (resource_type_id)
        WHERE r.code = 'COND' AND NOT EXISTS (
            SELECT 1 FROM reserve_line g JOIN resource_type t USING (resource_type_id)
            WHERE t.code = 'GAS' AND g.calc_object_id = l.calc_object_id
              AND g.as_of_date = l.as_of_date AND g.category_id = l.category_id
        )
    ) THEN
        RAISE EXCEPTION 'У конденсата отсутствует соответствующая оценка газа';
    END IF;

    IF (SELECT count(DISTINCT resource_type_id) FROM reserve_line) <> 3
       OR (SELECT count(DISTINCT category_id) FROM reserve_line) <> 5
       OR (SELECT count(DISTINCT as_of_date) FROM reserve_line) <> 8
       OR (SELECT count(DISTINCT calc_object_id) FROM reserve_line
           WHERE as_of_date = DATE '2025-12-31') <> 501 THEN
        RAISE EXCEPTION 'Неполный охват видов сырья, категорий, дат или объектов';
    END IF;

    IF EXISTS (
        SELECT 1 FROM reserve_line GROUP BY resource_type_id
        HAVING avg(geological) <= percentile_disc(0.5) WITHIN GROUP (ORDER BY geological)
    ) OR (SELECT count(DISTINCT n) FROM (
        SELECT count(DISTINCT as_of_date) AS n FROM reserve_line GROUP BY calc_object_id
    ) series) < 2 THEN
        RAISE EXCEPTION 'Не подтверждены асимметрия величин или различия в числе дат';
    END IF;

    -- Для сравнения со средним нужны разные значения внутри одного месторождения.
    IF NOT EXISTS (
        SELECT 1 FROM reserve_line l JOIN calc_object o USING (calc_object_id)
        JOIN resource_type r USING (resource_type_id)
        JOIN reserve_category k USING (category_id)
        WHERE as_of_date = DATE '2025-12-31' AND r.code = 'OIL' AND k.code = 'C1'
        GROUP BY o.field_id HAVING min(recoverable) < max(recoverable)
    ) THEN
        RAISE EXCEPTION 'Нет объектов для содержательного сравнения со средним';
    END IF;

    -- Сравнение самих пар выявляет замену пласта при прежнем числе пар.
    WITH composition AS (
        SELECT d.calc_object_id, d.as_of_date,
               array_agg(ARRAY[c.reservoir_id, c.formation_id]
                         ORDER BY c.reservoir_id, c.formation_id) AS pairs
        FROM (SELECT DISTINCT calc_object_id, as_of_date FROM reserve_line
              WHERE as_of_date IN (DATE '2022-12-31', DATE '2023-12-31')) d
        JOIN calc_object_reservoir c ON c.calc_object_id = d.calc_object_id
             AND daterange(c.valid_from, c.valid_to, '[)') @> d.as_of_date
        GROUP BY d.calc_object_id, d.as_of_date
    )
    SELECT count(*) INTO changed
    FROM composition a JOIN composition b USING (calc_object_id)
    WHERE a.as_of_date < b.as_of_date AND a.pairs <> b.pairs;

    IF changed <> 111 THEN
        RAISE EXCEPTION 'Ожидалось 111 объектов с изменением состава, получено %', changed;
    END IF;
    RAISE NOTICE 'Оценок: %. Объектов с изменившимся составом: %. Проверки пройдены.', total, changed;
END;
$$;

SELECT r.code, r.unit, count(*) AS estimates,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY l.geological) AS median_geological,
       round(avg(l.geological), 3) AS mean_geological
FROM reserve_line l JOIN resource_type r USING (resource_type_id)
GROUP BY r.code, r.unit ORDER BY r.code;

SELECT c.code, count(*) AS estimates
FROM reserve_line l JOIN reserve_category c USING (category_id)
GROUP BY c.code ORDER BY c.code;
COMMIT;
