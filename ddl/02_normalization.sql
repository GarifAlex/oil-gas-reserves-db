-- Пункт 4. Выполнить после data/02_generate.sql.
-- Перезапуск обновляет только демонстрационные копии. В reserves данные не меняются.
BEGIN;
SET LOCAL lock_timeout = '5s';
CREATE SCHEMA IF NOT EXISTS normalization;
COMMENT ON SCHEMA normalization IS 'Пункт 4. Учебная ведомость запасов от повторяющихся групп до 3НФ.';
SET LOCAL search_path = pg_catalog, normalization, pg_temp;

-- Для короткого примера на защите оставляем у УЧ-003 ровно четыре позиции.
-- Для остальных учебных месторождений берём все оценки за две даты.
CREATE TEMP TABLE selected_lines ON COMMIT DROP AS
-- Отдельная учебная ведомость использует собственную сквозную нумерацию.
SELECT dense_rank() OVER (ORDER BY o.field_id, o.calc_object_no)::integer AS calc_object_id,
       o.name AS object_name, f.field_id, f.name AS field_name,
       r.resource_type_id, r.name AS resource_name, r.unit, k.category_id,
       k.code AS category_code, l.as_of_date,
       l.initial_geological AS geological, l.initial_recoverable AS recoverable
FROM reserves.reserve_line l
JOIN reserves.calc_object o USING (field_id, calc_object_no)
JOIN reserves.field f USING (field_id)
JOIN reserves.resource_type r USING (resource_type_id)
JOIN reserves.reserve_category k USING (category_id)
WHERE f.name LIKE 'УЧ-%' AND l.as_of_date IN (DATE '2024-12-31', DATE '2025-12-31')
  AND (f.name <> 'УЧ-003 Северо-Лесное'
       OR (o.name, r.code, k.code, l.as_of_date) IN (
           ('ПО-003-01', 'OIL', 'C1', DATE '2024-12-31'),
           ('ПО-003-01', 'OIL', 'C2', DATE '2024-12-31'),
           ('ПО-003-02', 'GAS', 'C1', DATE '2024-12-31'),
           ('ПО-003-01', 'OIL', 'C1', DATE '2025-12-31')
       ));

DO $$
BEGIN
    IF (SELECT count(DISTINCT field_id) < 80
               OR count(*) FILTER (WHERE field_name = 'УЧ-003 Северо-Лесное') <> 4
        FROM selected_lines) THEN
        RAISE EXCEPTION 'Проверьте загрузку учебных данных из data/02_generate.sql';
    END IF;
END;
$$;

-- Только для normalization добавляем 20 условных месторождений с одним
-- объектом и двумя оценками нефти C1. Их ID лежат за пределами исходного набора.
WITH bounds AS (
    SELECT (SELECT max(field_id) FROM reserves.field) AS last_field,
           (SELECT max(calc_object_id) FROM selected_lines) AS last_object
), additional AS (
    SELECT last_object + n AS object_id, last_field + n AS field_id,
           lpad(n::text, 2, '0') AS suffix, make_date(y, 12, 31) AS as_of_date,
           (250 + 8 * n * n) * (1 + (y - 2024) * (n % 9 - 4) / 100.0) AS amount,
           0.21 + (n % 12) / 100.0 AS recovery
    FROM bounds CROSS JOIN generate_series(1, 20) AS g(n)
    CROSS JOIN generate_series(2024, 2025) AS d(y)
)
INSERT INTO selected_lines
SELECT a.object_id, 'ДЕМО-Объект-' || a.suffix, a.field_id, 'ДЕМО-Месторождение-' || a.suffix,
       r.resource_type_id, r.name, r.unit, k.category_id, k.code,
       a.as_of_date, round(a.amount, 3), round(a.amount * a.recovery, 3)
FROM additional a
JOIN reserves.resource_type r ON r.code = 'OIL'
JOIN reserves.reserve_category k ON k.code = 'C1';

-- 0НФ. В одной ячейке находится список позиций по объекту на дату.
CREATE TABLE IF NOT EXISTS normalization.demo_01_reserves_0nf (
    calc_object_id integer,
    object_name varchar(100) NOT NULL,
    field_id integer NOT NULL,
    field_name varchar(100) NOT NULL,
    as_of_date date,
    estimates jsonb NOT NULL CHECK (jsonb_typeof(estimates) = 'array'),
    PRIMARY KEY (calc_object_id, as_of_date)
);
COMMENT ON COLUMN demo_01_reserves_0nf.estimates IS 'Повторяющаяся группа оценок сырья и категорий.';

-- 1НФ. Оценка занимает одну строку. Названия и единица ещё повторяются.
CREATE TABLE IF NOT EXISTS normalization.demo_02_reserves_1nf (
    calc_object_id integer,
    object_name varchar(100) NOT NULL,
    field_id integer NOT NULL,
    field_name varchar(100) NOT NULL,
    resource_type_id integer,
    resource_name varchar(100) NOT NULL,
    unit varchar(10) NOT NULL,
    category_id integer,
    category_code varchar(2) NOT NULL,
    as_of_date date,
    geological numeric(20,3) NOT NULL,
    recoverable numeric(20,3) NOT NULL,
    PRIMARY KEY (calc_object_id, resource_type_id, category_id, as_of_date)
);

-- 2НФ и 3НФ используют общие справочники сырья и категорий из reserves.
CREATE TABLE IF NOT EXISTS normalization.demo_03_objects_2nf (
    calc_object_id integer PRIMARY KEY,
    object_name varchar(100) NOT NULL,
    field_id integer NOT NULL,
    field_name varchar(100) NOT NULL
);
CREATE TABLE IF NOT EXISTS normalization.demo_04_reserves_2nf (
    calc_object_id integer REFERENCES demo_03_objects_2nf,
    resource_type_id integer REFERENCES reserves.resource_type,
    category_id integer REFERENCES reserves.reserve_category,
    as_of_date date,
    geological numeric(20,3) NOT NULL,
    recoverable numeric(20,3) NOT NULL,
    PRIMARY KEY (calc_object_id, resource_type_id, category_id, as_of_date)
);

-- 3НФ. Месторождение вынесено из объекта. У оценки сохранён уникальный бизнес-ключ.
CREATE TABLE IF NOT EXISTS normalization.demo_05_field_3nf (
    field_id integer PRIMARY KEY,
    name varchar(100) NOT NULL
);
CREATE TABLE IF NOT EXISTS normalization.demo_06_calc_object_3nf (
    calc_object_id integer PRIMARY KEY,
    field_id integer NOT NULL REFERENCES demo_05_field_3nf,
    name varchar(100) NOT NULL
);
CREATE TABLE IF NOT EXISTS normalization.demo_07_reserve_line_3nf (
    reserve_line_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    calc_object_id integer NOT NULL REFERENCES demo_06_calc_object_3nf,
    resource_type_id integer NOT NULL REFERENCES reserves.resource_type,
    category_id integer NOT NULL REFERENCES reserves.reserve_category,
    as_of_date date NOT NULL,
    geological numeric(20,3) NOT NULL,
    recoverable numeric(20,3) NOT NULL,
    UNIQUE (calc_object_id, resource_type_id, category_id, as_of_date),
    CHECK (geological <> 'NaN'::numeric AND recoverable >= 0 AND recoverable <= geological)
);

-- Обновление снимка атомарно. Другие таблицы схемы не затрагиваются.
TRUNCATE normalization.demo_01_reserves_0nf, normalization.demo_02_reserves_1nf,
         normalization.demo_03_objects_2nf, normalization.demo_04_reserves_2nf,
         normalization.demo_05_field_3nf, normalization.demo_06_calc_object_3nf,
         normalization.demo_07_reserve_line_3nf RESTART IDENTITY;

-- Переход с первой версии демонстрации. CREATE TABLE IF NOT EXISTS
-- не меняет ранее созданные внешние ключи. Переносим их до заполнения.
DO $$
BEGIN
    IF to_regclass('normalization.ref_resource_type') IS NOT NULL
       OR to_regclass('normalization.ref_reserve_category') IS NOT NULL THEN
        ALTER TABLE normalization.demo_04_reserves_2nf
            DROP CONSTRAINT demo_04_reserves_2nf_resource_type_id_fkey,
            DROP CONSTRAINT demo_04_reserves_2nf_category_id_fkey,
            ADD FOREIGN KEY (resource_type_id) REFERENCES reserves.resource_type,
            ADD FOREIGN KEY (category_id) REFERENCES reserves.reserve_category;
        ALTER TABLE normalization.demo_07_reserve_line_3nf
            DROP CONSTRAINT demo_07_reserve_line_3nf_resource_type_id_fkey,
            DROP CONSTRAINT demo_07_reserve_line_3nf_category_id_fkey,
            ADD FOREIGN KEY (resource_type_id) REFERENCES reserves.resource_type,
            ADD FOREIGN KEY (category_id) REFERENCES reserves.reserve_category;
    END IF;
END;
$$;

-- 0НФ. Собираем оценки объекта за одну дату в массив.
INSERT INTO demo_01_reserves_0nf
SELECT calc_object_id, object_name, field_id, field_name, as_of_date,
       jsonb_agg(jsonb_build_object(
           'resource_type_id', resource_type_id, 'resource_name', resource_name,
           'unit', unit, 'category_id', category_id, 'category_code', category_code,
           'geological', geological, 'recoverable', recoverable
       ) ORDER BY resource_type_id, category_code)
FROM selected_lines
GROUP BY calc_object_id, object_name, field_id, field_name, as_of_date
ORDER BY (field_name = 'УЧ-003 Северо-Лесное') DESC, as_of_date, calc_object_id;

-- 1НФ. Разворачиваем массив в строки. Типы полей берём из целевой таблицы.
INSERT INTO demo_02_reserves_1nf
SELECT s.calc_object_id, s.object_name, s.field_id, s.field_name,
       e.resource_type_id, e.resource_name, e.unit, e.category_id, e.category_code,
       s.as_of_date, e.geological, e.recoverable
FROM demo_01_reserves_0nf s
CROSS JOIN jsonb_populate_recordset(NULL::demo_02_reserves_1nf, s.estimates) AS e;

-- 2НФ. Отделяем описание объекта от оценок.
INSERT INTO demo_03_objects_2nf
SELECT DISTINCT calc_object_id, object_name, field_id, field_name FROM demo_02_reserves_1nf;
INSERT INTO demo_04_reserves_2nf
SELECT calc_object_id, resource_type_id, category_id, as_of_date, geological, recoverable
FROM demo_02_reserves_1nf;

-- 3НФ. Переносим название месторождения в отдельную таблицу.
INSERT INTO demo_05_field_3nf
SELECT DISTINCT field_id, field_name FROM demo_03_objects_2nf;
INSERT INTO demo_06_calc_object_3nf
SELECT calc_object_id, field_id, object_name FROM demo_03_objects_2nf;
INSERT INTO demo_07_reserve_line_3nf
    (calc_object_id, resource_type_id, category_id, as_of_date, geological, recoverable)
SELECT calc_object_id, resource_type_id, category_id, as_of_date, geological, recoverable
FROM demo_04_reserves_2nf
JOIN demo_03_objects_2nf USING (calc_object_id)
ORDER BY (field_name = 'УЧ-003 Северо-Лесное') DESC,
         as_of_date, calc_object_id, resource_type_id, category_id;

-- Восстановление по таблицам 3НФ и двум справочникам основной модели.
CREATE OR REPLACE VIEW normalization.sheet_from_3nf AS
SELECT o.calc_object_id, o.name AS object_name, f.field_id, f.name AS field_name,
       r.resource_type_id, r.name AS resource_name, r.unit, k.category_id,
       k.code AS category_code, l.as_of_date, l.geological, l.recoverable
FROM demo_07_reserve_line_3nf l
JOIN demo_06_calc_object_3nf o USING (calc_object_id)
JOIN demo_05_field_3nf f USING (field_id)
JOIN reserves.resource_type r USING (resource_type_id)
JOIN reserves.reserve_category k USING (category_id);

-- Представление и внешние ключи больше не зависят от прежних копий.
-- Без CASCADE: посторонние зависимости остановят обновление всей транзакции.
DROP TABLE IF EXISTS normalization.ref_resource_type, normalization.ref_reserve_category;

-- EXCEPT ALL сравнивает значения и кратность строк в обоих направлениях.
CREATE OR REPLACE VIEW normalization.check_result AS
SELECT (SELECT count(*) FROM demo_02_reserves_1nf) AS original_rows,
       (SELECT count(*) FROM sheet_from_3nf) AS restored_rows,
       (SELECT count(*) FROM (TABLE demo_02_reserves_1nf EXCEPT ALL TABLE sheet_from_3nf) a) AS missing_rows,
       (SELECT count(*) FROM (TABLE sheet_from_3nf EXCEPT ALL TABLE demo_02_reserves_1nf) b) AS extra_rows;

DO $$
BEGIN
    IF least((SELECT count(*) FROM demo_01_reserves_0nf),
             (SELECT count(*) FROM demo_02_reserves_1nf),
             (SELECT count(*) FROM demo_03_objects_2nf),
             (SELECT count(*) FROM demo_04_reserves_2nf),
             (SELECT count(*) FROM demo_05_field_3nf),
             (SELECT count(*) FROM demo_06_calc_object_3nf),
             (SELECT count(*) FROM demo_07_reserve_line_3nf)) < 100 THEN
        RAISE EXCEPTION 'В каждой из семи таблиц должно быть не менее 100 строк';
    END IF;
    IF EXISTS (TABLE selected_lines EXCEPT ALL TABLE demo_02_reserves_1nf)
       OR EXISTS (TABLE demo_02_reserves_1nf EXCEPT ALL TABLE selected_lines)
       OR EXISTS (SELECT 1 FROM check_result WHERE missing_rows + extra_rows <> 0) THEN
        RAISE EXCEPTION 'Не удалось восстановить исходные оценки без потерь';
    END IF;
END;
$$;
COMMIT;
