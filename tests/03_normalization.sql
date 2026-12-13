-- Показать в DBeaver целиком через «Выполнить SQL-скрипт» после ddl/02_normalization.sql.
-- Изменения каждой демонстрации отменяются. Справочники reserves доступны только для чтения в этом примере.
BEGIN;
SET LOCAL search_path = pg_catalog, normalization;

-- Считаем строки, а не приблизительные оценки планировщика.
CREATE TEMP VIEW demo_sizes AS
SELECT 'demo_01_reserves_0nf' AS table_name, count(*) AS row_count FROM demo_01_reserves_0nf
UNION ALL SELECT 'demo_02_reserves_1nf', count(*) FROM demo_02_reserves_1nf
UNION ALL SELECT 'demo_03_objects_2nf', count(*) FROM demo_03_objects_2nf
UNION ALL SELECT 'demo_04_reserves_2nf', count(*) FROM demo_04_reserves_2nf
UNION ALL SELECT 'demo_05_field_3nf', count(*) FROM demo_05_field_3nf
UNION ALL SELECT 'demo_06_calc_object_3nf', count(*) FROM demo_06_calc_object_3nf
UNION ALL SELECT 'demo_07_reserve_line_3nf', count(*) FROM demo_07_reserve_line_3nf;

SELECT table_name, row_count FROM demo_sizes ORDER BY table_name;
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM demo_sizes WHERE row_count < 100)
       OR (SELECT count(*) FROM information_schema.tables
           WHERE table_schema = 'normalization' AND table_type = 'BASE TABLE') <> 7 THEN
        RAISE EXCEPTION 'Ожидалось семь таблиц минимум по 100 строк';
    END IF;
    -- Прежняя ведомость могла успешно восстанавливаться из собственной 3НФ,
    -- хотя сохраняла сквозные номера из старой схемы с пропусками.
    IF EXISTS (
        SELECT FROM (
            SELECT calc_object_id, row_number() OVER (ORDER BY calc_object_id) AS expected
            FROM demo_06_calc_object_3nf
        ) numbered WHERE calc_object_id <> expected
    ) THEN
        RAISE EXCEPTION 'Ведомость использует старую нумерацию. Обновите её через ddl/02_normalization.sql';
    END IF;
    IF (SELECT count(*) FROM pg_constraint
        WHERE connamespace = 'normalization'::regnamespace AND contype = 'f'
          AND confrelid IN ('reserves.resource_type'::regclass, 'reserves.reserve_category'::regclass)) <> 4 THEN
        RAISE EXCEPTION 'Проверьте ссылки 2НФ и 3НФ на общие справочники';
    END IF;
END;
$$;

-- 1. Вставка. Для регистрации нового объекта в общей ведомости не хватает оценки.
SAVEPOINT before_insert;
DO $$
BEGIN
    BEGIN
        INSERT INTO demo_02_reserves_1nf (calc_object_id, object_name, field_id, field_name)
        SELECT -1, 'Новый объект', field_id, name FROM demo_05_field_3nf WHERE name = 'УЧ-003 Северо-Лесное';
        RAISE EXCEPTION 'В 1НФ неожиданно удалось добавить объект без оценки';
    EXCEPTION WHEN not_null_violation THEN
        RAISE NOTICE '1НФ. Вставка отклонена, обязательные поля оценки не заполнены.';
    END;

    INSERT INTO demo_06_calc_object_3nf (calc_object_id, field_id, name)
    SELECT -1, field_id, 'Новый объект' FROM demo_05_field_3nf WHERE name = 'УЧ-003 Северо-Лесное';
    IF NOT EXISTS (SELECT 1 FROM demo_06_calc_object_3nf WHERE calc_object_id = -1) THEN
        RAISE EXCEPTION 'Объект не зарегистрирован в 3НФ';
    END IF;
END;
$$;
SELECT 'Вставка объекта без оценки' AS example,
       (SELECT count(*) FROM demo_02_reserves_1nf WHERE calc_object_id = -1) AS objects_1nf,
       (SELECT count(*) FROM demo_06_calc_object_3nf WHERE calc_object_id = -1) AS objects_3nf;
ROLLBACK TO before_insert;

-- 2. Обновление. Меняем одно название в каждой из двух моделей.
SAVEPOINT before_update;
UPDATE demo_02_reserves_1nf SET field_name = 'Исправленное название'
WHERE object_name = 'ПО-003-01' AND category_code = 'C1' AND as_of_date = DATE '2024-12-31';
UPDATE demo_05_field_3nf SET name = 'Исправленное название'
WHERE name = 'УЧ-003 Северо-Лесное';
DO $$
BEGIN
    IF (SELECT count(DISTINCT field_name) FROM demo_02_reserves_1nf
            WHERE object_name IN ('ПО-003-01', 'ПО-003-02')) <> 2
       OR (SELECT count(*) FROM sheet_from_3nf WHERE field_name = 'Исправленное название') <> 4 THEN
        RAISE EXCEPTION 'Не удалось воспроизвести аномалию обновления';
    END IF;
END;
$$;
SELECT 'Названий одного месторождения' AS example,
       (SELECT count(DISTINCT field_name) FROM demo_02_reserves_1nf
            WHERE object_name IN ('ПО-003-01', 'ПО-003-02')) AS names_1nf,
       (SELECT count(DISTINCT field_name) FROM sheet_from_3nf
            WHERE object_name IN ('ПО-003-01', 'ПО-003-02')) AS names_3nf;
ROLLBACK TO before_update;

-- 3. Удаление. В выборке объект ПО-003-02 представлен одной оценкой газа.
SAVEPOINT before_delete;
DELETE FROM demo_02_reserves_1nf WHERE object_name = 'ПО-003-02';
DELETE FROM demo_07_reserve_line_3nf
WHERE calc_object_id IN (SELECT calc_object_id FROM demo_06_calc_object_3nf WHERE name = 'ПО-003-02');
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM demo_02_reserves_1nf WHERE object_name = 'ПО-003-02')
       OR EXISTS (SELECT 1 FROM sheet_from_3nf WHERE object_name = 'ПО-003-02')
       OR (SELECT count(*) FROM sheet_from_3nf WHERE field_name = 'УЧ-003 Северо-Лесное') <> 3
       OR NOT EXISTS (SELECT 1 FROM demo_06_calc_object_3nf WHERE name = 'ПО-003-02')
       OR NOT EXISTS (SELECT 1 FROM reserves.resource_type WHERE code = 'GAS' AND unit = 'млн м³') THEN
        RAISE EXCEPTION 'Не удалось воспроизвести аномалию удаления';
    END IF;
END;
$$;
SELECT 'Объект после удаления оценки' AS example,
       (SELECT count(*) FROM demo_02_reserves_1nf WHERE object_name = 'ПО-003-02') AS objects_1nf,
       (SELECT count(*) FROM demo_06_calc_object_3nf WHERE name = 'ПО-003-02') AS objects_3nf;
ROLLBACK TO before_delete;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM check_result WHERE original_rows >= 100 AND restored_rows = original_rows
                   AND missing_rows = 0 AND extra_rows = 0)
       OR (SELECT count(*) FROM sheet_from_3nf WHERE field_name = 'УЧ-003 Северо-Лесное') <> 4
       OR EXISTS (SELECT 1 FROM demo_06_calc_object_3nf WHERE calc_object_id = -1) THEN
        RAISE EXCEPTION 'Исходная ведомость не восстановлена';
    END IF;
END;
$$;
TABLE check_result;
ROLLBACK;
