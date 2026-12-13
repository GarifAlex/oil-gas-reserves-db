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
    INSERT INTO formation OVERRIDING SYSTEM VALUE VALUES (-1, -1, 'П1'), (-2, -2, 'П2');
    INSERT INTO reservoir OVERRIDING SYSTEM VALUE VALUES (-1, -1, 'З1'), (-2, -2, 'З2');
    INSERT INTO calc_object OVERRIDING SYSTEM VALUE VALUES (-1, -1, 'О1'), (-2, -1, 'О2');
    INSERT INTO calc_object_composition VALUES
        (-1, -1, -1, -1, '2023-01-01', '2024-01-01'),
        (-1, -1, -1, -1, '2024-01-01', '2025-01-01');
    INSERT INTO reserve_line OVERRIDING SYSTEM VALUE
    VALUES (-1, -1, -1, oil, cat, '2024-01-01', 400, 120, 25);

    BEGIN
        UPDATE field SET name = repeat('Я', 101) WHERE field_id = -1;
        RAISE EXCEPTION 'Принято имя длиннее 100 символов';
    EXCEPTION WHEN string_data_right_truncation THEN NULL;
    END;

    -- На втором месторождении есть объект с тем же номером. Чужие пласт и залежь запрещены.
    BEGIN
        INSERT INTO calc_object_composition VALUES (-1, -1, -1, -2, '2026-01-01', NULL);
        RAISE EXCEPTION 'Принят пласт другого месторождения';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_composition VALUES (-1, -1, -2, -1, '2026-01-01', NULL);
        RAISE EXCEPTION 'Принята залежь другого месторождения';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO field OVERRIDING SYSTEM VALUE VALUES (-3, '  ');
        RAISE EXCEPTION 'Принято пустое название';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_composition VALUES (-1, -1, -1, -3, '2024-01-01', NULL);
        RAISE EXCEPTION 'Принят отсутствующий пласт';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_composition VALUES (-1, -1, -1, -1, '2024-01-01', '2024-01-01');
        RAISE EXCEPTION 'Принят пустой период';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO calc_object_composition VALUES (-1, -1, -1, -1, '2024-06-01', NULL);
        RAISE EXCEPTION 'Принято пересечение периодов';
    EXCEPTION WHEN exclusion_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO reserve_line OVERRIDING SYSTEM VALUE
        VALUES (-2, -1, -1, oil, cat, '2024-01-01', 500, 140, 0);
        RAISE EXCEPTION 'Принят повтор оценки';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET initial_recoverable = 401 WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Извлекаемые запасы превысили геологические';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET initial_recoverable = -1 WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Приняты отрицательные запасы';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET initial_geological = 'NaN' WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Принято значение NaN';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET initial_geological = NULL WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Пропущено обязательное значение';
    EXCEPTION WHEN not_null_violation THEN NULL;
    END;
    BEGIN
        UPDATE resource_type SET unit = 'т' WHERE resource_type_id = oil;
        RAISE EXCEPTION 'Принята неверная единица нефти';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_category SET code = 'X' WHERE category_id = cat;
        RAISE EXCEPTION 'Принят неизвестный код категории';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        DELETE FROM calc_object WHERE calc_object_no = -1;
        RAISE EXCEPTION 'Удалён объект с зависимыми записями';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    IF EXISTS (
        SELECT 1 FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
        WHERE c.relnamespace = 'reserves'::regnamespace AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION 'В схеме reserves остались пользовательские триггеры';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM reserve_balance WHERE reserve_line_id = -1
                   AND remaining_geological = 375 AND remaining_recoverable = 95) THEN
        RAISE EXCEPTION 'Ошибка расчёта остатков';
    END IF;
    BEGIN
        UPDATE reserve_line SET cumulative_production = 121 WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Добыча больше начальных извлекаемых запасов';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_line SET cumulative_production = -1 WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Принята отрицательная добыча';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE reserve_balance SET remaining_recoverable = 0 WHERE reserve_line_id = -1;
        RAISE EXCEPTION 'Удалось записать остаток вручную';
    EXCEPTION WHEN feature_not_supported THEN NULL;
    END;
    UPDATE reserve_line SET cumulative_production = 120 WHERE reserve_line_id = -1;
    IF NOT EXISTS (SELECT 1 FROM reserve_balance WHERE reserve_line_id = -1
                   AND remaining_recoverable = 0 AND remaining_geological = 280) THEN
        RAISE EXCEPTION 'Ошибка при полном извлечении';
    END IF;
    UPDATE reserve_line SET initial_geological = 0, initial_recoverable = 0, cumulative_production = 0 WHERE reserve_line_id = -1;
END;
$$;

ROLLBACK;
