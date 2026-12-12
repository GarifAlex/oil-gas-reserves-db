-- Пункт 4. Выполнить после data/02_generate.sql.
-- Перезапуск обновляет только демонстрационные копии. В reserves данные не меняются.
BEGIN;
CREATE SCHEMA IF NOT EXISTS normalization;
COMMENT ON SCHEMA normalization IS 'Пункт 4. Учебная ведомость запасов от повторяющихся групп до 3НФ.';
SET LOCAL search_path = pg_catalog, normalization, pg_temp;

-- Выборка по обозначениям из генератора не зависит от значений последовательностей.
CREATE TEMP TABLE selected_lines ON COMMIT DROP AS
WITH sample(object_name, resource_code, category_code, as_of_date) AS (
    VALUES ('ПО-003-01', 'OIL', 'C1', DATE '2024-12-31'),
           ('ПО-003-01', 'OIL', 'C2', DATE '2024-12-31'),
           ('ПО-003-02', 'GAS', 'C1', DATE '2024-12-31'),
           ('ПО-003-01', 'OIL', 'C1', DATE '2025-12-31')
)
SELECT o.calc_object_id, o.name AS object_name, f.field_id, f.name AS field_name,
       r.resource_type_id, r.name AS resource_name, r.unit, k.category_id,
       k.code AS category_code, l.as_of_date, l.geological, l.recoverable
FROM sample s
JOIN reserves.calc_object o ON o.name = s.object_name
JOIN reserves.field f ON f.field_id = o.field_id
JOIN reserves.resource_type r ON r.code = s.resource_code
JOIN reserves.reserve_category k ON k.code = s.category_code
JOIN reserves.reserve_line l ON l.calc_object_id = o.calc_object_id
    AND l.resource_type_id = r.resource_type_id AND l.category_id = k.category_id
    AND l.as_of_date = s.as_of_date
WHERE f.name = 'УЧ-003 Северо-Лесное';

ALTER TABLE selected_lines ADD UNIQUE (object_name, resource_type_id, category_id, as_of_date);
DO $$
BEGIN
    IF (SELECT count(*) FROM selected_lines) <> 4 THEN
        RAISE EXCEPTION 'Для показа нужны четыре оценки из data/02_generate.sql. Проверьте исходные данные.';
    END IF;
END;
$$;

-- 0НФ. В одной ячейке находится список позиций по объекту на дату.
CREATE TABLE IF NOT EXISTS normalization.demo_01_reserves_0nf (
    calc_object_id integer NOT NULL,
    object_name text NOT NULL,
    field_id integer NOT NULL,
    field_name text NOT NULL,
    as_of_date date NOT NULL,
    estimates jsonb NOT NULL CHECK (jsonb_typeof(estimates) = 'array'),
    PRIMARY KEY (calc_object_id, as_of_date)
);
COMMENT ON COLUMN demo_01_reserves_0nf.estimates IS 'Повторяющаяся группа оценок сырья и категорий.';

-- 1НФ. Оценка занимает одну строку. Названия и единица ещё повторяются.
CREATE TABLE IF NOT EXISTS normalization.demo_02_reserves_1nf (
    calc_object_id integer NOT NULL,
    object_name text NOT NULL,
    field_id integer NOT NULL,
    field_name text NOT NULL,
    resource_type_id integer NOT NULL,
    resource_name text NOT NULL,
    unit text NOT NULL,
    category_id integer NOT NULL,
    category_code text NOT NULL,
    as_of_date date NOT NULL,
    geological numeric(20,3) NOT NULL,
    recoverable numeric(20,3) NOT NULL,
    PRIMARY KEY (calc_object_id, resource_type_id, category_id, as_of_date)
);

-- 2НФ. Справочники нужны и на следующем этапе, поэтому создаются один раз.
CREATE TABLE IF NOT EXISTS normalization.ref_resource_type (
    resource_type_id integer PRIMARY KEY,
    name text NOT NULL,
    unit text NOT NULL
);
CREATE TABLE IF NOT EXISTS normalization.ref_reserve_category (
    category_id integer PRIMARY KEY,
    code text NOT NULL UNIQUE
);
CREATE TABLE IF NOT EXISTS normalization.demo_03_objects_2nf (
    calc_object_id integer PRIMARY KEY,
    object_name text NOT NULL,
    field_id integer NOT NULL,
    field_name text NOT NULL
);
CREATE TABLE IF NOT EXISTS normalization.demo_04_reserves_2nf (
    calc_object_id integer REFERENCES demo_03_objects_2nf,
    resource_type_id integer REFERENCES ref_resource_type,
    category_id integer REFERENCES ref_reserve_category,
    as_of_date date NOT NULL,
    geological numeric(20,3) NOT NULL,
    recoverable numeric(20,3) NOT NULL,
    PRIMARY KEY (calc_object_id, resource_type_id, category_id, as_of_date)
);

-- 3НФ. Месторождение вынесено из объекта. У оценки сохранён уникальный бизнес-ключ.
CREATE TABLE IF NOT EXISTS normalization.demo_05_field_3nf (
    field_id integer PRIMARY KEY,
    name text NOT NULL
);
CREATE TABLE IF NOT EXISTS normalization.demo_06_calc_object_3nf (
    calc_object_id integer PRIMARY KEY,
    field_id integer NOT NULL REFERENCES demo_05_field_3nf,
    name text NOT NULL
);
CREATE TABLE IF NOT EXISTS normalization.demo_07_reserve_line_3nf (
    reserve_line_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    calc_object_id integer NOT NULL REFERENCES demo_06_calc_object_3nf,
    resource_type_id integer NOT NULL REFERENCES ref_resource_type,
    category_id integer NOT NULL REFERENCES ref_reserve_category,
    as_of_date date NOT NULL,
    geological numeric(20,3) NOT NULL,
    recoverable numeric(20,3) NOT NULL,
    UNIQUE (calc_object_id, resource_type_id, category_id, as_of_date),
    CHECK (geological <> 'NaN'::numeric AND recoverable >= 0 AND recoverable <= geological)
);

-- Обновление снимка атомарно. Другие таблицы схемы не затрагиваются.
TRUNCATE normalization.demo_01_reserves_0nf, normalization.demo_02_reserves_1nf,
         normalization.ref_resource_type, normalization.ref_reserve_category,
         normalization.demo_03_objects_2nf, normalization.demo_04_reserves_2nf,
         normalization.demo_05_field_3nf, normalization.demo_06_calc_object_3nf,
         normalization.demo_07_reserve_line_3nf RESTART IDENTITY;

INSERT INTO demo_01_reserves_0nf
SELECT calc_object_id, object_name, field_id, field_name, as_of_date,
       jsonb_agg(jsonb_build_object(
           'resource_type_id', resource_type_id, 'resource_name', resource_name,
           'unit', unit, 'category_id', category_id, 'category_code', category_code,
           'geological', geological, 'recoverable', recoverable
       ) ORDER BY resource_type_id, category_code)
FROM selected_lines
GROUP BY calc_object_id, object_name, field_id, field_name, as_of_date
ORDER BY as_of_date, calc_object_id;

INSERT INTO demo_02_reserves_1nf
SELECT s.calc_object_id, s.object_name, s.field_id, s.field_name,
       e.resource_type_id, e.resource_name, e.unit, e.category_id, e.category_code,
       s.as_of_date, e.geological, e.recoverable
FROM demo_01_reserves_0nf s
CROSS JOIN LATERAL jsonb_to_recordset(s.estimates) AS e(
    resource_type_id integer, resource_name text, unit text, category_id integer,
    category_code text, geological numeric(20,3), recoverable numeric(20,3)
);

INSERT INTO ref_resource_type
SELECT DISTINCT resource_type_id, resource_name, unit FROM demo_02_reserves_1nf;
INSERT INTO ref_reserve_category
SELECT DISTINCT category_id, category_code FROM demo_02_reserves_1nf;
INSERT INTO demo_03_objects_2nf
SELECT DISTINCT calc_object_id, object_name, field_id, field_name FROM demo_02_reserves_1nf;
INSERT INTO demo_04_reserves_2nf
SELECT calc_object_id, resource_type_id, category_id, as_of_date, geological, recoverable
FROM demo_02_reserves_1nf;

INSERT INTO demo_05_field_3nf
SELECT DISTINCT field_id, field_name FROM demo_03_objects_2nf;
INSERT INTO demo_06_calc_object_3nf
SELECT calc_object_id, field_id, object_name FROM demo_03_objects_2nf;
INSERT INTO demo_07_reserve_line_3nf
    (calc_object_id, resource_type_id, category_id, as_of_date, geological, recoverable)
SELECT calc_object_id, resource_type_id, category_id, as_of_date, geological, recoverable
FROM demo_04_reserves_2nf
ORDER BY as_of_date, calc_object_id, resource_type_id, category_id;

-- Восстановление исходных полей без обращения к reserves.
CREATE OR REPLACE VIEW normalization.sheet_from_3nf AS
SELECT o.calc_object_id, o.name AS object_name, f.field_id, f.name AS field_name,
       r.resource_type_id, r.name AS resource_name, r.unit, k.category_id,
       k.code AS category_code, l.as_of_date, l.geological, l.recoverable
FROM demo_07_reserve_line_3nf l
JOIN demo_06_calc_object_3nf o USING (calc_object_id)
JOIN demo_05_field_3nf f USING (field_id)
JOIN ref_resource_type r USING (resource_type_id)
JOIN ref_reserve_category k USING (category_id);

-- EXCEPT ALL сравнивает значения и кратность строк в обоих направлениях.
CREATE OR REPLACE VIEW normalization.check_result AS
SELECT (SELECT count(*) FROM demo_02_reserves_1nf) AS original_rows,
       (SELECT count(*) FROM sheet_from_3nf) AS restored_rows,
       (SELECT count(*) FROM (TABLE demo_02_reserves_1nf EXCEPT ALL TABLE sheet_from_3nf) a) AS missing_rows,
       (SELECT count(*) FROM (TABLE sheet_from_3nf EXCEPT ALL TABLE demo_02_reserves_1nf) b) AS extra_rows;

DO $$
BEGIN
    IF (SELECT count(*) FROM demo_01_reserves_0nf) <> 3
       OR EXISTS (TABLE selected_lines EXCEPT ALL TABLE demo_02_reserves_1nf)
       OR EXISTS (SELECT 1 FROM check_result WHERE original_rows <> 4 OR missing_rows + extra_rows <> 0) THEN
        RAISE EXCEPTION 'Не удалось восстановить исходные оценки без потерь';
    END IF;
END;
$$;
COMMIT;
