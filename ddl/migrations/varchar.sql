-- Переход с text на varchar(n) после установки всех трёх схем проекта.
-- Выполнять от владельца. Сторонние зависимости остановят транзакцию.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = pg_catalog, normalization;

LOCK TABLE
    reserves.field,
    reserves.formation,
    reserves.reservoir,
    reserves.calc_object,
    reserves.resource_type,
    reserves.reserve_category,
    normalization.demo_01_reserves_0nf,
    normalization.demo_02_reserves_1nf,
    normalization.demo_03_objects_2nf,
    normalization.demo_05_field_3nf,
    normalization.demo_06_calc_object_3nf,
    mart.dim_classification,
    mart.dim_calc_object
IN ACCESS EXCLUSIVE MODE;

-- Отклоняем и строки с лишними пробелами в конце, которые иначе могли бы
-- сократиться при приведении типа. Не используем обрезку или явный ::varchar(n).
DO $$
BEGIN
    IF EXISTS (SELECT FROM reserves.field WHERE char_length(name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в reserves.field';
    END IF;
    IF EXISTS (SELECT FROM reserves.formation WHERE char_length(name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в reserves.formation';
    END IF;
    IF EXISTS (SELECT FROM reserves.reservoir WHERE char_length(name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в reserves.reservoir';
    END IF;
    IF EXISTS (SELECT FROM reserves.calc_object WHERE char_length(name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в reserves.calc_object';
    END IF;
    IF EXISTS (SELECT FROM reserves.resource_type WHERE char_length(code) > 4 OR char_length(name) > 100 OR char_length(unit) > 10) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в reserves.resource_type';
    END IF;
    IF EXISTS (SELECT FROM reserves.reserve_category WHERE char_length(code) > 2 OR char_length(name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в reserves.reserve_category';
    END IF;
    IF EXISTS (SELECT FROM normalization.demo_01_reserves_0nf WHERE char_length(object_name) > 100 OR char_length(field_name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в normalization.demo_01_reserves_0nf';
    END IF;
    IF EXISTS (SELECT FROM normalization.demo_02_reserves_1nf WHERE char_length(object_name) > 100 OR char_length(field_name) > 100 OR char_length(resource_name) > 100 OR char_length(unit) > 10 OR char_length(category_code) > 2) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в normalization.demo_02_reserves_1nf';
    END IF;
    IF EXISTS (SELECT FROM normalization.demo_03_objects_2nf WHERE char_length(object_name) > 100 OR char_length(field_name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в normalization.demo_03_objects_2nf';
    END IF;
    IF EXISTS (SELECT FROM normalization.demo_05_field_3nf WHERE char_length(name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в normalization.demo_05_field_3nf';
    END IF;
    IF EXISTS (SELECT FROM normalization.demo_06_calc_object_3nf WHERE char_length(name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в normalization.demo_06_calc_object_3nf';
    END IF;
    IF EXISTS (SELECT FROM mart.dim_classification WHERE char_length(resource_code) > 4 OR char_length(resource_name) > 100 OR char_length(unit) > 10 OR char_length(category_code) > 2 OR char_length(category_name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в mart.dim_classification';
    END IF;
    IF EXISTS (SELECT FROM mart.dim_calc_object WHERE char_length(object_name) > 100 OR char_length(field_name) > 100) THEN
        RAISE EXCEPTION 'Длина строки превышает лимит в mart.dim_calc_object';
    END IF;
END;
$$;

-- У этих двух представлений меняются типы столбцов или их зависимостей.
DROP VIEW normalization.check_result;
DROP VIEW normalization.sheet_from_3nf;

ALTER TABLE reserves.field
    ALTER COLUMN name TYPE varchar(100);
ALTER TABLE reserves.formation
    ALTER COLUMN name TYPE varchar(100);
ALTER TABLE reserves.reservoir
    ALTER COLUMN name TYPE varchar(100);
ALTER TABLE reserves.calc_object
    ALTER COLUMN name TYPE varchar(100);
ALTER TABLE reserves.resource_type
    ALTER COLUMN code TYPE varchar(4),
    ALTER COLUMN name TYPE varchar(100),
    ALTER COLUMN unit TYPE varchar(10);
ALTER TABLE reserves.reserve_category
    ALTER COLUMN code TYPE varchar(2),
    ALTER COLUMN name TYPE varchar(100);
ALTER TABLE normalization.demo_01_reserves_0nf
    ALTER COLUMN object_name TYPE varchar(100),
    ALTER COLUMN field_name TYPE varchar(100);
ALTER TABLE normalization.demo_02_reserves_1nf
    ALTER COLUMN object_name TYPE varchar(100),
    ALTER COLUMN field_name TYPE varchar(100),
    ALTER COLUMN resource_name TYPE varchar(100),
    ALTER COLUMN unit TYPE varchar(10),
    ALTER COLUMN category_code TYPE varchar(2);
ALTER TABLE normalization.demo_03_objects_2nf
    ALTER COLUMN object_name TYPE varchar(100),
    ALTER COLUMN field_name TYPE varchar(100);
ALTER TABLE normalization.demo_05_field_3nf
    ALTER COLUMN name TYPE varchar(100);
ALTER TABLE normalization.demo_06_calc_object_3nf
    ALTER COLUMN name TYPE varchar(100);
ALTER TABLE mart.dim_classification
    ALTER COLUMN resource_code TYPE varchar(4),
    ALTER COLUMN resource_name TYPE varchar(100),
    ALTER COLUMN unit TYPE varchar(10),
    ALTER COLUMN category_code TYPE varchar(2),
    ALTER COLUMN category_name TYPE varchar(100);
ALTER TABLE mart.dim_calc_object
    ALTER COLUMN object_name TYPE varchar(100),
    ALTER COLUMN field_name TYPE varchar(100);

-- Пересоздаём списки допустимых кодов с теми же типами констант,
-- что и при установке с нуля. Обе проверки применяются ко всем строкам.
ALTER TABLE reserves.reserve_category
    DROP CONSTRAINT reserve_category_code_check,
    ADD CONSTRAINT reserve_category_code_check CHECK (code IN ('A', 'B1', 'B2', 'C1', 'C2'));
ALTER TABLE reserves.resource_type
    DROP CONSTRAINT resource_type_unit,
    ADD CONSTRAINT resource_type_unit CHECK (
        (code IN ('OIL', 'COND') AND unit = 'тыс. т') OR
        (code = 'GAS' AND unit = 'млн м³')
    );

CREATE OR REPLACE VIEW normalization.sheet_from_3nf AS
SELECT o.calc_object_id, o.name AS object_name, f.field_id, f.name AS field_name,
       r.resource_type_id, r.name AS resource_name, r.unit, k.category_id,
       k.code AS category_code, l.as_of_date, l.geological, l.recoverable
FROM demo_07_reserve_line_3nf l
JOIN demo_06_calc_object_3nf o USING (calc_object_id)
JOIN demo_05_field_3nf f USING (field_id)
JOIN reserves.resource_type r USING (resource_type_id)
JOIN reserves.reserve_category k USING (category_id);

CREATE OR REPLACE VIEW normalization.check_result AS
SELECT (SELECT count(*) FROM demo_02_reserves_1nf) AS original_rows,
       (SELECT count(*) FROM sheet_from_3nf) AS restored_rows,
       (SELECT count(*) FROM (TABLE demo_02_reserves_1nf EXCEPT ALL TABLE sheet_from_3nf) a) AS missing_rows,
       (SELECT count(*) FROM (TABLE sheet_from_3nf EXCEPT ALL TABLE demo_02_reserves_1nf) b) AS extra_rows;

GRANT SELECT ON normalization.sheet_from_3nf, normalization.check_result TO oil_gas_reserves_reader;
COMMIT;
