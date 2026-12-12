-- Проверка пункта 5 после установки DDL и справочников.
-- Отрицательные тестовые ключи не расходуют значения последовательностей.
BEGIN;
SET LOCAL search_path = pg_catalog, reserves;

DO $$
DECLARE
    oil integer;
    cat integer;
BEGIN
    SELECT resource_type_id INTO STRICT oil FROM resource_type WHERE code = 'OIL';
    SELECT category_id INTO STRICT cat FROM reserve_category WHERE code = 'C1';

    INSERT INTO field OVERRIDING SYSTEM VALUE VALUES (-1, 'Поле 1'), (-2, 'Поле 2');
    INSERT INTO formation OVERRIDING SYSTEM VALUE VALUES (-1, 'П1'), (-2, 'П2');
    INSERT INTO reservoir OVERRIDING SYSTEM VALUE VALUES (-1, -1, 'З1'), (-2, -2, 'З2');
    INSERT INTO calc_object OVERRIDING SYSTEM VALUE VALUES (-1, -1, 'О1'), (-2, -1, 'О2');
    INSERT INTO calc_object_reservoir VALUES
        (-1, -1, -1, '2023-01-01', '2024-01-01'),
        (-1, -1, -1, '2024-01-01', '2025-01-01');
    INSERT INTO reserve_line OVERRIDING SYSTEM VALUE
    VALUES (-1, -1, oil, cat, '2024-01-01', 400, 120);

    BEGIN
        INSERT INTO field OVERRIDING SYSTEM VALUE VALUES (-3, '  ');
        RAISE EXCEPTION 'Принято пустое название';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_reservoir VALUES (-1, -2, -1, '2024-01-01', NULL);
        RAISE EXCEPTION 'Принята залежь другого месторождения';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_reservoir VALUES (-1, -1, -3, '2024-01-01', NULL);
        RAISE EXCEPTION 'Принят отсутствующий пласт';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_reservoir VALUES (-1, -1, -2, '2024-01-01', '2024-01-01');
        RAISE EXCEPTION 'Принят пустой период';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_reservoir VALUES (-1, -1, -1, '2024-06-01', NULL);
        RAISE EXCEPTION 'Принято пересечение периодов';
    EXCEPTION WHEN exclusion_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO reserve_line OVERRIDING SYSTEM VALUE
        VALUES (-2, -1, oil, cat, '2024-01-01', 500, 140);
        RAISE EXCEPTION 'Принят повтор оценки';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET as_of_date = '2025-01-01' WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Верхняя граница ошибочно включена в период';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET recoverable = 401 WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Извлекаемые запасы превысили геологические';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET recoverable = -1 WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Приняты отрицательные запасы';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET geological = 'NaN' WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Принято значение NaN';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET geological = NULL WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Пропущено обязательное значение';
    EXCEPTION WHEN not_null_violation THEN NULL;
    END;
    BEGIN
        UPDATE resource_type SET unit = 'т' WHERE resource_type_id = oil;
        RAISE EXCEPTION 'Изменена единица использованного вида сырья';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_category SET code = 'B1' WHERE category_id = cat;
        RAISE EXCEPTION 'Изменён код использованной категории';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reservoir SET field_id = -2 WHERE reservoir_id = -1;
        RAISE EXCEPTION 'Изменено месторождение связанной залежи';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE calc_object SET field_id = -2 WHERE calc_object_id = -1;
        RAISE EXCEPTION 'Изменено месторождение связанного объекта';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE calc_object_reservoir SET calc_object_id = -2 WHERE calc_object_id = -1;
        SET CONSTRAINTS composition_covers_lines IMMEDIATE;
        RAISE EXCEPTION 'Перенос состава оставил оценку без покрытия';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        DELETE FROM calc_object_reservoir WHERE calc_object_id = -1;
        SET CONSTRAINTS composition_covers_lines IMMEDIATE;
        RAISE EXCEPTION 'Удалён последний действующий элемент состава';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    -- При замене состава проверяется результат всей транзакции.
    DELETE FROM calc_object_reservoir WHERE calc_object_id = -1;
    INSERT INTO calc_object_reservoir VALUES (-1, -1, -2, '2024-01-01', NULL);
    SET CONSTRAINTS composition_covers_lines IMMEDIATE;
    UPDATE reserve_line SET geological = 0, recoverable = 0 WHERE reserve_line_id = -1;
END;
$$;

ROLLBACK;
