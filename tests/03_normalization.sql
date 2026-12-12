-- Показать в DBeaver целиком через «Выполнить SQL-скрипт» после ddl/02_normalization.sql.
-- Изменения каждой демонстрации отменяются. Основная схема reserves не используется.
BEGIN;
SET LOCAL search_path = pg_catalog, normalization;

-- 1. Вставка. Для регистрации нового объекта в общей ведомости не хватает оценки.
SAVEPOINT before_insert;
DO $$
BEGIN
    BEGIN
        INSERT INTO demo_02_reserves_1nf (calc_object_id, object_name, field_id, field_name)
        SELECT -1, 'Новый объект', field_id, name FROM demo_05_field_3nf;
        RAISE EXCEPTION 'В 1НФ неожиданно удалось добавить объект без оценки';
    EXCEPTION WHEN not_null_violation THEN
        RAISE NOTICE '1НФ. Вставка отклонена, обязательные поля оценки не заполнены.';
    END;

    INSERT INTO demo_06_calc_object_3nf (calc_object_id, field_id, name)
    SELECT -1, field_id, 'Новый объект' FROM demo_05_field_3nf;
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
    IF (SELECT count(DISTINCT field_name) FROM demo_02_reserves_1nf) <> 2
       OR (SELECT count(*) FROM sheet_from_3nf WHERE field_name = 'Исправленное название') <> 4 THEN
        RAISE EXCEPTION 'Не удалось воспроизвести аномалию обновления';
    END IF;
END;
$$;
SELECT 'Названий одного месторождения' AS example,
       (SELECT count(DISTINCT field_name) FROM demo_02_reserves_1nf) AS names_1nf,
       (SELECT count(DISTINCT field_name) FROM sheet_from_3nf) AS names_3nf;
ROLLBACK TO before_update;

-- 3. Удаление. В выборке объект ПО-003-02 представлен одной оценкой газа.
SAVEPOINT before_delete;
DELETE FROM demo_02_reserves_1nf WHERE object_name = 'ПО-003-02';
DELETE FROM demo_07_reserve_line_3nf
WHERE calc_object_id IN (SELECT calc_object_id FROM demo_06_calc_object_3nf WHERE name = 'ПО-003-02');
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM demo_02_reserves_1nf WHERE object_name = 'ПО-003-02' OR resource_name = 'Газ')
       OR (SELECT count(*) FROM demo_07_reserve_line_3nf) <> 3
       OR NOT EXISTS (SELECT 1 FROM demo_06_calc_object_3nf WHERE name = 'ПО-003-02')
       OR NOT EXISTS (SELECT 1 FROM ref_resource_type WHERE name = 'Газ' AND unit = 'млн м³') THEN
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
    IF NOT EXISTS (SELECT 1 FROM check_result WHERE original_rows = 4 AND restored_rows = 4
                   AND missing_rows = 0 AND extra_rows = 0)
       OR (SELECT count(*) FROM demo_06_calc_object_3nf) <> 2 THEN
        RAISE EXCEPTION 'Исходная ведомость не восстановлена';
    END IF;
END;
$$;
TABLE check_result;
ROLLBACK;
