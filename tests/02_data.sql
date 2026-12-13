-- Контрольный набор пункта 6. Ожидаемые числа относятся к чистой установке.
BEGIN READ ONLY;
SET LOCAL search_path = pg_catalog, reserves;

DO $$
DECLARE
    total bigint;
    changed bigint;
BEGIN
    -- Минимальная кратность ЛМД для завершённого набора.
    IF EXISTS (
        SELECT 1 FROM field parent
        WHERE NOT EXISTS (SELECT 1 FROM calc_object child
                          WHERE child.field_id = parent.field_id)
    ) THEN
        RAISE EXCEPTION 'Неполная связь field → calc_object. Отсутствует подсчётный объект';
    END IF;
    IF EXISTS (
        SELECT 1 FROM field parent
        WHERE NOT EXISTS (SELECT 1 FROM formation child
                          WHERE child.field_id = parent.field_id)
    ) THEN
        RAISE EXCEPTION 'Неполная связь field → formation. Отсутствует пласт';
    END IF;
    IF EXISTS (
        SELECT 1 FROM field parent
        WHERE NOT EXISTS (SELECT 1 FROM reservoir child
                          WHERE child.field_id = parent.field_id)
    ) THEN
        RAISE EXCEPTION 'Неполная связь field → reservoir. Отсутствует залежь';
    END IF;
    IF EXISTS (
        SELECT 1 FROM calc_object parent
        WHERE NOT EXISTS (SELECT 1 FROM calc_object_composition child
                          WHERE child.field_id = parent.field_id AND child.calc_object_no = parent.calc_object_no)
    ) THEN
        RAISE EXCEPTION 'Неполная связь calc_object → calc_object_composition. Отсутствует элемент состава';
    END IF;
    IF EXISTS (
        SELECT 1 FROM calc_object parent
        WHERE NOT EXISTS (SELECT 1 FROM reserve_line child
                          WHERE child.field_id = parent.field_id AND child.calc_object_no = parent.calc_object_no)
    ) THEN
        RAISE EXCEPTION 'Неполная связь calc_object → reserve_line. Отсутствует оценка запасов';
    END IF;

    SELECT count(*) INTO total FROM reserve_line;
    IF total < 1000 THEN
        RAISE EXCEPTION 'Пункт 6 требует минимум 1 000 оценок, найдено %', total;
    END IF;
    IF EXISTS (
        SELECT 1 FROM (
            SELECT l.*, c.code, min(initial_recoverable) OVER (PARTITION BY field_id, calc_object_no, resource_type_id, category_id) AS minimum,
                   lag(cumulative_production) OVER (
                PARTITION BY field_id, calc_object_no, resource_type_id, category_id
                ORDER BY as_of_date
            ) AS prior_amount
            FROM reserve_balance l JOIN reserve_category c USING (category_id)
        ) h WHERE cumulative_production < prior_amount
           OR cumulative_production <> CASE WHEN code = 'A' THEN round(minimum * 0.05 * (extract(year FROM as_of_date) - 2017), 3) ELSE 0 END
           OR remaining_geological <> initial_geological - cumulative_production
           OR remaining_recoverable <> initial_recoverable - cumulative_production
    ) THEN RAISE EXCEPTION 'Ошибка учебной добычи или вычисления остатков'; END IF;
    IF total <> 6956 OR (SELECT count(*) FROM field) <> 80
       OR (SELECT count(*) FROM formation) <> 497 OR (SELECT count(*) FROM reservoir) <> 551
       OR (SELECT count(*) FROM calc_object) <> 501
       OR (SELECT count(*) FROM calc_object_composition) <> 662 THEN
        RAISE EXCEPTION 'Число записей отличается от контрольного набора пункта 6';
    END IF;

    IF EXISTS (
        SELECT 1 FROM reserve_line
        WHERE initial_geological <= 0 OR initial_recoverable <= 0 OR initial_recoverable > initial_geological
           OR initial_geological = 'NaN'::numeric OR initial_recoverable = 'NaN'::numeric
    ) OR EXISTS (
        SELECT 1 FROM reserve_line
        GROUP BY field_id, calc_object_no, resource_type_id, category_id, as_of_date HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Повтор оценки или недопустимые величины в учебных данных';
    END IF;

    IF EXISTS (
        SELECT 1 FROM reserve_line l
        WHERE NOT EXISTS (
            SELECT 1 FROM calc_object_composition c
            WHERE c.field_id = l.field_id AND c.calc_object_no = l.calc_object_no
              AND c.valid_from <= l.as_of_date AND (c.valid_to IS NULL OR c.valid_to > l.as_of_date)
        )
    ) THEN
        RAISE EXCEPTION 'Отсутствие состава на дату оценки';
    END IF;

    IF EXISTS (
        SELECT 1 FROM reserve_line l JOIN resource_type r USING (resource_type_id)
        WHERE r.code = 'COND' AND NOT EXISTS (
            SELECT 1 FROM reserve_line g JOIN resource_type t USING (resource_type_id)
            WHERE t.code = 'GAS' AND g.field_id = l.field_id AND g.calc_object_no = l.calc_object_no
              AND g.as_of_date = l.as_of_date AND g.category_id = l.category_id
        )
    ) THEN
        RAISE EXCEPTION 'У конденсата отсутствует соответствующая оценка газа';
    END IF;

    IF (SELECT count(DISTINCT resource_type_id) FROM reserve_line) <> 3
       OR (SELECT count(DISTINCT category_id) FROM reserve_line) <> 5
       OR (SELECT count(DISTINCT as_of_date) FROM reserve_line) <> 8
       OR (SELECT count(DISTINCT (field_id, calc_object_no)) FROM reserve_line
           WHERE as_of_date = DATE '2025-12-31') <> 501 THEN
        RAISE EXCEPTION 'Неполный охват видов сырья, категорий, дат или объектов';
    END IF;

    IF EXISTS (
        SELECT 1 FROM reserve_line GROUP BY resource_type_id
        HAVING avg(initial_geological) <= percentile_disc(0.5) WITHIN GROUP (ORDER BY initial_geological)
    ) OR (SELECT count(DISTINCT n) FROM (
        SELECT count(DISTINCT as_of_date) AS n FROM reserve_line GROUP BY field_id, calc_object_no
    ) series) < 2 THEN
        RAISE EXCEPTION 'Не подтверждены асимметрия величин или различия в числе дат';
    END IF;

    -- Для сравнения со средним нужны разные значения внутри одного месторождения.
    IF NOT EXISTS (
        SELECT 1 FROM reserve_line l JOIN calc_object o USING (field_id, calc_object_no)
        JOIN resource_type r USING (resource_type_id)
        JOIN reserve_category k USING (category_id)
        WHERE as_of_date = DATE '2025-12-31' AND r.code = 'OIL' AND k.code = 'C1'
        GROUP BY o.field_id HAVING min(initial_recoverable) < max(initial_recoverable)
    ) THEN
        RAISE EXCEPTION 'Нет объектов для содержательного сравнения со средним';
    END IF;

    -- Сравнение самих пар выявляет замену пласта при прежнем числе пар.
    WITH composition AS (
        SELECT d.field_id, d.calc_object_no, d.as_of_date,
               array_agg(ARRAY[c.reservoir_no, c.formation_no]
                         ORDER BY c.reservoir_no, c.formation_no) AS pairs
        FROM (SELECT DISTINCT field_id, calc_object_no, as_of_date FROM reserve_line
              WHERE as_of_date IN (DATE '2022-12-31', DATE '2023-12-31')) d
        JOIN calc_object_composition c ON c.field_id = d.field_id AND c.calc_object_no = d.calc_object_no
             AND daterange(c.valid_from, c.valid_to, '[)') @> d.as_of_date
        GROUP BY d.field_id, d.calc_object_no, d.as_of_date
    )
    SELECT count(*) INTO changed
    FROM composition a JOIN composition b USING (field_id, calc_object_no)
    WHERE a.as_of_date < b.as_of_date AND a.pairs <> b.pairs;

    IF changed <> 111 THEN
        RAISE EXCEPTION 'Ожидалось 111 объектов с изменением состава, получено %', changed;
    END IF;
    RAISE NOTICE 'Оценок: %. Объектов с изменившимся составом: %. Проверки пройдены.', total, changed;
END;
$$;

SELECT r.code, r.unit, count(*) AS estimates,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY l.initial_geological) AS median_geological,
       round(avg(l.initial_geological), 3) AS mean_geological
FROM reserve_line l JOIN resource_type r USING (resource_type_id)
GROUP BY r.code, r.unit ORDER BY r.code;

SELECT c.code, count(*) AS estimates
FROM reserve_line l JOIN reserve_category c USING (category_id)
GROUP BY c.code ORDER BY c.code;
COMMIT;
