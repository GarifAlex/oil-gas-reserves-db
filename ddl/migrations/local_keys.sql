-- Однократный переход с 0510104. Перед запуском сделайте резервную копию.
-- Определения и проверки зафиксированы на момент перехода, чтобы изменения
-- текущей схемы не меняли поведение исторической миграции.
-- После перехода обновите учебную ведомость по разделу «Сверка после миграции» в ddl/README.md.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL lock_timeout = '5s';
LOCK TABLE reserves.field, reserves.calc_object, reserves.formation, reserves.reservoir,
    reserves.calc_object_reservoir, reserves.reserve_line, reserves.resource_type,
    reserves.reserve_category IN ACCESS EXCLUSIVE MODE;
CREATE SCHEMA previous_keys;
ALTER TABLE reserves.calc_object_reservoir SET SCHEMA previous_keys;
ALTER TABLE reserves.reserve_line SET SCHEMA previous_keys;
ALTER TABLE reserves.calc_object SET SCHEMA previous_keys;
ALTER TABLE reserves.reservoir SET SCHEMA previous_keys;
ALTER TABLE reserves.formation SET SCHEMA previous_keys;
DROP TABLE mart.fact_reserve;
ALTER TABLE mart.dim_calc_object SET SCHEMA previous_keys;

-- Снимок ddl/01_schema.sql для транзакции миграции.
-- Пункт 5. Схема оценок запасов и истории состава подсчётных объектов.


CREATE SCHEMA IF NOT EXISTS reserves;
COMMENT ON SCHEMA reserves IS 'Учёт начальных запасов, накопленной добычи и остатков по месторождениям.';
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
SET LOCAL search_path = pg_catalog, public;

CREATE TABLE IF NOT EXISTS reserves.field (
    field_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL CHECK (name ~ '[^[:space:]]')
);

-- Локальный номер имеет смысл только в пределах месторождения.
CREATE TABLE IF NOT EXISTS reserves.formation (
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    formation_no integer NOT NULL,
    name text NOT NULL CHECK (name ~ '[^[:space:]]'),
    PRIMARY KEY (field_id, formation_no)
);

CREATE TABLE IF NOT EXISTS reserves.reservoir (
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    reservoir_no integer NOT NULL,
    name text NOT NULL CHECK (name ~ '[^[:space:]]'),
    PRIMARY KEY (field_id, reservoir_no)
);

CREATE TABLE IF NOT EXISTS reserves.calc_object (
    field_id integer NOT NULL REFERENCES reserves.field (field_id),
    calc_object_no integer NOT NULL,
    name text NOT NULL CHECK (name ~ '[^[:space:]]'),
    PRIMARY KEY (field_id, calc_object_no)
);

CREATE TABLE IF NOT EXISTS reserves.calc_object_composition (
    field_id integer NOT NULL,
    calc_object_no integer NOT NULL,
    reservoir_no integer NOT NULL,
    formation_no integer NOT NULL,
    valid_from date NOT NULL,
    valid_to date,
    PRIMARY KEY (field_id, calc_object_no, reservoir_no, formation_no, valid_from),
    FOREIGN KEY (field_id, calc_object_no) REFERENCES reserves.calc_object,
    FOREIGN KEY (field_id, reservoir_no) REFERENCES reserves.reservoir,
    FOREIGN KEY (field_id, formation_no) REFERENCES reserves.formation,
    CONSTRAINT composition_period_valid CHECK (
        isfinite(valid_from) AND
        (valid_to IS NULL OR (isfinite(valid_to) AND valid_to > valid_from))
    ),
    -- Смежные периоды разрешены. Открытый конец задаётся значением NULL.
    CONSTRAINT composition_no_overlap EXCLUDE USING gist (
        field_id WITH =, calc_object_no WITH =, reservoir_no WITH =, formation_no WITH =,
        daterange(valid_from, valid_to, '[)') WITH &&
    )
);

CREATE TABLE IF NOT EXISTS reserves.resource_type (
    resource_type_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE,
    name text NOT NULL CHECK (name ~ '[^[:space:]]'),
    unit text NOT NULL,
    CONSTRAINT resource_type_unit CHECK (
        (code IN ('OIL', 'COND') AND unit = 'тыс. т') OR
        (code = 'GAS' AND unit = 'млн м³')
    )
);

CREATE TABLE IF NOT EXISTS reserves.reserve_category (
    category_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE CHECK (code IN ('A', 'B1', 'B2', 'C1', 'C2')),
    name text NOT NULL CHECK (name ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS reserves.reserve_line (
    reserve_line_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    field_id integer NOT NULL,
    calc_object_no integer NOT NULL,
    resource_type_id integer NOT NULL REFERENCES reserves.resource_type (resource_type_id),
    category_id integer NOT NULL REFERENCES reserves.reserve_category (category_id),
    as_of_date date NOT NULL CHECK (isfinite(as_of_date)),
    initial_geological numeric(20,3) NOT NULL,
    initial_recoverable numeric(20,3) NOT NULL,
    cumulative_production numeric(20,3) NOT NULL,
    CHECK (cumulative_production <> 'NaN'::numeric
           AND cumulative_production BETWEEN 0 AND initial_recoverable),
    FOREIGN KEY (field_id, calc_object_no) REFERENCES reserves.calc_object,
    CONSTRAINT reserve_line_grain UNIQUE (
        field_id, calc_object_no, resource_type_id, category_id, as_of_date
    ),
    CONSTRAINT reserve_line_amounts CHECK (
        initial_geological <> 'NaN'::numeric AND initial_recoverable <> 'NaN'::numeric
        AND initial_geological >= 0 AND initial_recoverable >= 0 AND initial_recoverable <= initial_geological
    )
);

COMMENT ON TABLE reserves.field IS 'Месторождения углеводородов.';
COMMENT ON COLUMN reserves.field.field_id IS 'Идентификатор месторождения.';
COMMENT ON COLUMN reserves.field.name IS 'Наименование месторождения.';

COMMENT ON TABLE reserves.formation IS 'Пласты, участвующие в составе подсчётных объектов.';
COMMENT ON COLUMN reserves.formation.field_id IS 'Месторождение, в котором действуют локальные номера.';
COMMENT ON COLUMN reserves.formation.formation_no IS 'Номер пласта внутри месторождения.';
COMMENT ON COLUMN reserves.formation.name IS 'Наименование или обозначение пласта.';

COMMENT ON TABLE reserves.reservoir IS 'Залежи углеводородов по месторождениям.';
COMMENT ON COLUMN reserves.reservoir.reservoir_no IS 'Номер залежи внутри месторождения.';
COMMENT ON COLUMN reserves.reservoir.field_id IS 'Месторождение, к которому относится залежь.';
COMMENT ON COLUMN reserves.reservoir.name IS 'Наименование залежи.';

COMMENT ON TABLE reserves.calc_object IS 'Подсчётные объекты, по которым ведётся учёт запасов.';
COMMENT ON COLUMN reserves.calc_object.calc_object_no IS 'Номер подсчётного объекта внутри месторождения.';
COMMENT ON COLUMN reserves.calc_object.field_id IS 'Месторождение подсчётного объекта.';
COMMENT ON COLUMN reserves.calc_object.name IS 'Наименование подсчётного объекта.';

COMMENT ON TABLE reserves.calc_object_composition IS 'История участия пар «залежь — пласт» в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_composition.field_id IS 'Месторождение, в котором действуют локальные номера.';
COMMENT ON COLUMN reserves.calc_object_composition.calc_object_no IS 'Объект, в состав которого включена пара.';
COMMENT ON COLUMN reserves.calc_object_composition.reservoir_no IS 'Залежь в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_composition.formation_no IS 'Пласт, с которым связана залежь в данном объекте.';
COMMENT ON COLUMN reserves.calc_object_composition.valid_from IS 'Первый день действия пары в составе объекта.';
COMMENT ON COLUMN reserves.calc_object_composition.valid_to IS 'Первый день вне периода. NULL означает открытый конец.';

COMMENT ON TABLE reserves.resource_type IS 'Виды углеводородного сырья и единицы учёта запасов.';
COMMENT ON COLUMN reserves.resource_type.resource_type_id IS 'Идентификатор вида сырья.';
COMMENT ON COLUMN reserves.resource_type.code IS 'Код вида сырья OIL, GAS или COND.';
COMMENT ON COLUMN reserves.resource_type.name IS 'Наименование вида сырья.';
COMMENT ON COLUMN reserves.resource_type.unit IS 'Тысячи тонн для нефти и конденсата, миллионы кубических метров для газа.';

COMMENT ON TABLE reserves.reserve_category IS 'Категории запасов, принятые в учебной модели.';
COMMENT ON COLUMN reserves.reserve_category.category_id IS 'Идентификатор категории запасов.';
COMMENT ON COLUMN reserves.reserve_category.code IS 'Код категории A, B1, B2, C1 или C2 латинскими буквами.';
COMMENT ON COLUMN reserves.reserve_category.name IS 'Наименование категории запасов.';

COMMENT ON TABLE reserves.reserve_line IS 'Одна оценка по объекту, виду сырья, категории и дате состояния.';
COMMENT ON COLUMN reserves.reserve_line.field_id IS 'Месторождение, в котором действуют локальные номера.';
COMMENT ON COLUMN reserves.reserve_line.reserve_line_id IS 'Идентификатор оценки запасов.';
COMMENT ON COLUMN reserves.reserve_line.calc_object_no IS 'Объект в целом, без распределения запасов по пластам.';
COMMENT ON COLUMN reserves.reserve_line.resource_type_id IS 'Вид сырья, определяющий единицу запасов и накопленной добычи.';
COMMENT ON COLUMN reserves.reserve_line.category_id IS 'Категория запасов в данной оценке.';
COMMENT ON COLUMN reserves.reserve_line.as_of_date IS 'Дата, на которую приведена оценка запасов.';
COMMENT ON COLUMN reserves.reserve_line.initial_geological IS 'Первоначальные геологические запасы в единице вида сырья.';
COMMENT ON COLUMN reserves.reserve_line.initial_recoverable IS 'Первоначальные извлекаемые запасы в той же единице.';

COMMENT ON COLUMN reserves.reserve_line.cumulative_production IS 'Учебная накопленная добыча на дату оценки в единице сырья.';
CREATE OR REPLACE VIEW reserves.reserve_balance AS
SELECT l.*,
       (initial_geological - cumulative_production)::numeric(20,3) AS remaining_geological,
       (initial_recoverable - cumulative_production)::numeric(20,3) AS remaining_recoverable
FROM reserves.reserve_line l;
COMMENT ON VIEW reserves.reserve_balance IS 'Начальные запасы, добыча и остатки на дату оценки.';
COMMENT ON COLUMN reserves.reserve_balance.remaining_geological IS 'Остаточные геологические запасы после вычета добычи.';
COMMENT ON COLUMN reserves.reserve_balance.remaining_recoverable IS 'Остаточные извлекаемые запасы после вычета добычи.';

SET LOCAL search_path = pg_catalog, reserves, pg_temp;
CREATE TEMP TABLE objects ON COMMIT DROP AS
SELECT *, row_number() OVER (PARTITION BY field_id ORDER BY name COLLATE "C", calc_object_id)::integer AS calc_object_no
FROM previous_keys.calc_object;
CREATE TEMP TABLE pools ON COMMIT DROP AS
SELECT *, row_number() OVER (PARTITION BY field_id ORDER BY name COLLATE "C", reservoir_id)::integer AS reservoir_no
FROM previous_keys.reservoir;
INSERT INTO calc_object SELECT field_id, calc_object_no, name FROM objects;
INSERT INTO reservoir SELECT field_id, reservoir_no, name FROM pools;
INSERT INTO formation
SELECT DISTINCT o.field_id, f.formation_id, f.name
FROM previous_keys.calc_object_reservoir c
JOIN objects o USING (calc_object_id)
JOIN previous_keys.formation f USING (formation_id);
INSERT INTO calc_object_composition
SELECT o.field_id, o.calc_object_no, r.reservoir_no, c.formation_id, c.valid_from, c.valid_to
FROM previous_keys.calc_object_reservoir c
JOIN objects o USING (calc_object_id)
JOIN pools r USING (field_id, reservoir_id);
INSERT INTO reserve_line (reserve_line_id, field_id, calc_object_no, resource_type_id, category_id,
                          as_of_date, initial_geological, initial_recoverable, cumulative_production) OVERRIDING SYSTEM VALUE
SELECT l.reserve_line_id, o.field_id, o.calc_object_no, l.resource_type_id, l.category_id,
       l.as_of_date, l.geological, l.recoverable,
       CASE WHEN c.code = 'A' THEN round(
           min(l.recoverable) OVER (
               PARTITION BY o.field_id, o.calc_object_no, l.resource_type_id, l.category_id
           ) * 0.05 * (extract(year FROM l.as_of_date) - 2017), 3)
           ELSE 0 END
FROM previous_keys.reserve_line l JOIN objects o USING (calc_object_id)
JOIN reserve_category c USING (category_id)
ORDER BY l.as_of_date, l.reserve_line_id;
SELECT setval(pg_get_serial_sequence('reserves.reserve_line','reserve_line_id'),
              greatest(max(reserve_line_id), (SELECT last_value FROM previous_keys.reserve_line_reserve_line_id_seq)))
FROM reserve_line;

-- Восстанавливаем старые ключи и сравниваем каждую запись в обе стороны.
DO $$
BEGIN
    IF EXISTS (SELECT formation_id FROM previous_keys.formation EXCEPT SELECT formation_no FROM formation)
    OR EXISTS (
        WITH restored AS (
            SELECT o.calc_object_id, r.reservoir_id, c.formation_no, c.valid_from, c.valid_to
            FROM calc_object_composition c JOIN objects o USING (field_id, calc_object_no)
            JOIN pools r USING (field_id, reservoir_no)
        )
        (TABLE previous_keys.calc_object_reservoir EXCEPT ALL TABLE restored)
        UNION ALL (TABLE restored EXCEPT ALL TABLE previous_keys.calc_object_reservoir)
    ) OR EXISTS (
        WITH restored AS (
            SELECT l.reserve_line_id, o.calc_object_id, l.resource_type_id, l.category_id,
                   l.as_of_date, l.initial_geological, l.initial_recoverable
            FROM reserve_line l JOIN objects o USING (field_id, calc_object_no)
        )
        (TABLE previous_keys.reserve_line EXCEPT ALL TABLE restored)
        UNION ALL (TABLE restored EXCEPT ALL TABLE previous_keys.reserve_line)
    ) THEN RAISE EXCEPTION 'Потеря или изменение данных при переходе'; END IF;
END;
$$;
RESET search_path;
GRANT SELECT ON ALL TABLES IN SCHEMA reserves TO oil_gas_reserves_reader;

-- Снимок queries/01_indexes.sql для транзакции миграции.
-- Пункт 7. Установка после загрузки данных. Повторный запуск сохраняет индексы.

-- Поиск объекта по имени перед проверкой состава. Поле field_id уже ведущее в PK.
CREATE INDEX IF NOT EXISTS calc_object_name_idx
    ON reserves.calc_object USING btree (name);

-- Вопрос 2. В выборке заранее известны сырьё, категория и дата.
-- Уникальный ключ reserve_line_grain начинается с объекта, который ещё не выбран.
CREATE INDEX IF NOT EXISTS reserve_line_type_category_date_idx
    ON reserves.reserve_line USING btree (resource_type_id, category_id, as_of_date);

-- Вопрос 1. Генератор записывает оценки по возрастанию даты.
-- На небольшой таблице берём по две страницы на диапазон BRIN.
CREATE INDEX IF NOT EXISTS reserve_line_date_brin_idx
    ON reserves.reserve_line USING brin (as_of_date) WITH (pages_per_range = 2);


-- Снимок mart/01_schema.sql для транзакции миграции.
-- Пункт 10. История состава задаётся периодами источника. btree_gist установлен в пункте 5.

CREATE SCHEMA IF NOT EXISTS mart;
COMMENT ON SCHEMA mart IS 'Учебная витрина запасов и накопленной добычи по датам состояния.';

CREATE TABLE IF NOT EXISTS mart.dim_date (
    date_key date PRIMARY KEY,
    calendar_year integer NOT NULL,
    quarter_number integer NOT NULL CHECK (quarter_number BETWEEN 1 AND 4),
    month_number integer NOT NULL CHECK (month_number BETWEEN 1 AND 12)
);

CREATE TABLE IF NOT EXISTS mart.dim_classification (
    classification_key integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    resource_code text NOT NULL,
    resource_name text NOT NULL,
    unit text NOT NULL,
    category_code text NOT NULL,
    category_name text NOT NULL,
    UNIQUE (resource_code, category_code)
);

CREATE TABLE IF NOT EXISTS mart.dim_calc_object (
    object_key integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    calc_object_no integer NOT NULL,
    object_name text NOT NULL,
    field_id integer NOT NULL,
    field_name text NOT NULL,
    composition integer[][] NOT NULL CHECK (cardinality(composition) > 0),
    valid_from date NOT NULL,
    valid_to date,
    is_current boolean GENERATED ALWAYS AS (valid_to IS NULL) STORED,
    CHECK (valid_to IS NULL OR valid_from < valid_to),
    EXCLUDE USING gist (field_id WITH =, calc_object_no WITH =, daterange(valid_from, valid_to, '[)') WITH &&)
);
COMMENT ON COLUMN mart.dim_calc_object.object_key IS 'Суррогатный ключ версии объекта в пределах загрузки.';
COMMENT ON COLUMN mart.dim_calc_object.composition IS 'Упорядоченные пары идентификаторов залежи и пласта.';
COMMENT ON COLUMN mart.dim_calc_object.is_current IS 'Версия с открытым концом периода.';

CREATE TABLE IF NOT EXISTS mart.fact_reserve (
    reserve_line_id integer PRIMARY KEY,
    date_key date NOT NULL REFERENCES mart.dim_date,
    object_key integer NOT NULL REFERENCES mart.dim_calc_object,
    classification_key integer NOT NULL REFERENCES mart.dim_classification,
    initial_geological numeric(20,3) NOT NULL,
    initial_recoverable numeric(20,3) NOT NULL,
    cumulative_production numeric(20,3) NOT NULL,
    remaining_geological numeric(20,3)
        GENERATED ALWAYS AS (initial_geological - cumulative_production) STORED NOT NULL,
    remaining_recoverable numeric(20,3)
        GENERATED ALWAYS AS (initial_recoverable - cumulative_production) STORED NOT NULL,
    CHECK (cumulative_production <> 'NaN'::numeric
           AND cumulative_production BETWEEN 0 AND initial_recoverable),
    CHECK (initial_geological <> 'NaN'::numeric AND initial_recoverable BETWEEN 0 AND initial_geological),
    UNIQUE (object_key, classification_key, date_key)
);
COMMENT ON TABLE mart.fact_reserve IS 'Одна оценка объекта для вида сырья, категории и даты. По времени не суммируется.';

GRANT USAGE ON SCHEMA mart TO oil_gas_reserves_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA mart TO oil_gas_reserves_reader;
COMMENT ON COLUMN mart.fact_reserve.cumulative_production IS 'Учебная накопленная добыча на дату оценки в единице сырья.';
COMMENT ON COLUMN mart.fact_reserve.remaining_geological IS 'Остаточные геологические запасы после вычета добычи.';
COMMENT ON COLUMN mart.fact_reserve.remaining_recoverable IS 'Остаточные извлекаемые запасы после вычета добычи.';


-- Снимок mart/02_load.sql для транзакции миграции.
-- Полная пересборка учебной витрины по согласованному снимку источника.

SET LOCAL search_path = pg_catalog, mart;
TRUNCATE fact_reserve, dim_date, dim_classification, dim_calc_object RESTART IDENTITY;

-- Календарь включает дни без оценок и полные годы на границах набора.
WITH bounds AS (
    SELECT date_trunc('year', min(as_of_date)::timestamp) AS first_day,
           date_trunc('year', max(as_of_date)::timestamp) + interval '1 year - 1 day' AS last_day
    FROM reserves.reserve_line
)
INSERT INTO dim_date (date_key, calendar_year, quarter_number, month_number)
SELECT d::date, extract(year FROM d), extract(quarter FROM d), extract(month FROM d)
FROM bounds CROSS JOIN LATERAL generate_series(first_day, last_day, interval '1 day') AS days(d);

INSERT INTO dim_classification (resource_code, resource_name, unit, category_code, category_name)
SELECT r.code, r.name, r.unit, c.code, c.name
FROM reserves.resource_type r CROSS JOIN reserves.reserve_category c
ORDER BY r.code, c.code;

-- SCD-2. На каждой границе пересчитываем весь набор пар, включая пустые промежутки.
-- Если одна пара закрылась и тут же открылась с теми же ID, новой версии нет.
WITH boundaries AS (
    SELECT field_id, calc_object_no, valid_from AS start_date FROM reserves.calc_object_composition
    UNION
    SELECT field_id, calc_object_no, valid_to FROM reserves.calc_object_composition WHERE valid_to IS NOT NULL
), states AS (
    SELECT b.field_id, b.calc_object_no, b.start_date,
           ARRAY(
               SELECT ARRAY[c.reservoir_no, c.formation_no]
               FROM reserves.calc_object_composition c
               WHERE c.field_id = b.field_id AND c.calc_object_no = b.calc_object_no
                 AND daterange(c.valid_from, c.valid_to, '[)') @> b.start_date
               ORDER BY c.reservoir_no, c.formation_no
           ) AS pairs
    FROM boundaries b
), compared AS (
    SELECT field_id, calc_object_no, start_date, pairs,
           lag(pairs) OVER (PARTITION BY field_id, calc_object_no ORDER BY start_date) AS prior_pairs
    FROM states
), versions AS (
    SELECT field_id, calc_object_no, start_date, pairs,
           lead(start_date) OVER (PARTITION BY field_id, calc_object_no ORDER BY start_date) AS end_date
    FROM compared WHERE pairs IS DISTINCT FROM prior_pairs
)
INSERT INTO dim_calc_object (calc_object_no, object_name, field_id, field_name,
                             composition, valid_from, valid_to)
SELECT o.calc_object_no, o.name, f.field_id, f.name, v.pairs, v.start_date, v.end_date
FROM versions v
JOIN reserves.calc_object o USING (field_id, calc_object_no)
JOIN reserves.field f USING (field_id)
WHERE cardinality(v.pairs) > 0
ORDER BY o.field_id, o.calc_object_no, v.start_date;

-- При пропуске версии LEFT JOIN даст NULL, обязательный ключ остановит загрузку.
INSERT INTO fact_reserve (reserve_line_id, date_key, object_key, classification_key,
                          initial_geological, initial_recoverable, cumulative_production)
SELECT l.reserve_line_id, l.as_of_date, o.object_key, k.classification_key,
       l.initial_geological, l.initial_recoverable, l.cumulative_production
FROM reserves.reserve_line l
JOIN reserves.resource_type r USING (resource_type_id)
JOIN reserves.reserve_category c USING (category_id)
JOIN dim_classification k ON k.resource_code = r.code AND k.category_code = c.code
LEFT JOIN dim_calc_object o ON o.field_id = l.field_id AND o.calc_object_no = l.calc_object_no
    AND daterange(o.valid_from, o.valid_to, '[)') @> l.as_of_date
ORDER BY l.as_of_date, l.reserve_line_id;

DO $$
BEGIN
    IF (SELECT count(*) FROM fact_reserve) <> (SELECT count(*) FROM reserves.reserve_line) THEN
        RAISE EXCEPTION 'Число фактов расходится с числом исходных оценок';
    END IF;
END;
$$;


-- Снимок tests/02_data.sql для транзакции миграции.
-- Контрольный набор пункта 6. Ожидаемые числа относятся к чистой установке.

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


-- Снимок tests/07_mart.sql для транзакции миграции.
-- Проверка витрины на учебном наборе без изменения данных.

DO $$
BEGIN
    IF (SELECT count(*) FROM mart.dim_date) <> 2922
       OR (SELECT count(*) FROM mart.dim_classification) <> 15
       OR (SELECT count(*) FROM mart.dim_calc_object) <> 612
       OR (SELECT count(*) FROM mart.dim_calc_object WHERE is_current) <> 501
       OR (SELECT count(DISTINCT (field_id, calc_object_no)) FROM mart.dim_calc_object) <> 501
       OR (SELECT count(*) FROM mart.fact_reserve) <> 6956 THEN
        RAISE EXCEPTION 'Размеры витрины отличаются от контрольного набора';
    END IF;

    -- Полное соединение выявляет как лишние факты, так и потерянные оценки.
    IF EXISTS (
        WITH restored AS (
            SELECT x.reserve_line_id, x.date_key, x.initial_geological, x.initial_recoverable,
                   x.cumulative_production, x.remaining_geological, x.remaining_recoverable,
                   o.calc_object_no, o.field_id, o.valid_from, o.valid_to, o.composition,
                   k.resource_code, k.unit, k.category_code
            FROM mart.fact_reserve x
            JOIN mart.dim_calc_object o USING (object_key)
            JOIN mart.dim_classification k USING (classification_key)
        ), source_data AS (
            SELECT l.reserve_line_id, l.as_of_date, l.initial_geological, l.initial_recoverable,
                   l.cumulative_production, l.remaining_geological, l.remaining_recoverable,
                   l.calc_object_no, o.field_id, r.code AS resource_code, r.unit,
                   c.code AS category_code
            FROM reserves.reserve_balance l
            JOIN reserves.calc_object o USING (field_id, calc_object_no)
            JOIN reserves.resource_type r USING (resource_type_id)
            JOIN reserves.reserve_category c USING (category_id)
        )
        SELECT 1 FROM source_data s FULL JOIN restored t USING (reserve_line_id)
        WHERE (s.as_of_date, s.initial_geological, s.initial_recoverable,
                   s.cumulative_production, s.remaining_geological, s.remaining_recoverable, s.calc_object_no, s.field_id,
               s.resource_code, s.unit, s.category_code)
              IS DISTINCT FROM
              (t.date_key, t.initial_geological, t.initial_recoverable,
                   t.cumulative_production, t.remaining_geological, t.remaining_recoverable, t.calc_object_no, t.field_id,
               t.resource_code, t.unit, t.category_code)
           OR t.date_key < t.valid_from OR t.date_key >= t.valid_to
           OR t.composition IS DISTINCT FROM ARRAY(
                SELECT ARRAY[c.reservoir_no, c.formation_no]
                FROM reserves.calc_object_composition c
                WHERE c.field_id = s.field_id AND c.calc_object_no = s.calc_object_no AND c.valid_from <= s.as_of_date
                  AND (c.valid_to IS NULL OR c.valid_to > s.as_of_date)
                ORDER BY c.reservoir_no, c.formation_no
           )
    ) THEN
        RAISE EXCEPTION 'Расхождение оценки или состава на дату состояния';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM mart.dim_calc_object a
        JOIN mart.dim_calc_object b ON b.field_id = a.field_id AND b.calc_object_no = a.calc_object_no
            AND b.valid_from = a.valid_to
        WHERE a.object_name = 'ПО-001-03' AND a.valid_to = DATE '2023-01-01'
          AND a.object_key <> b.object_key AND NOT a.is_current AND b.is_current
          AND a.composition <> b.composition
          AND cardinality(a.composition) = cardinality(b.composition)
    ) THEN
        RAISE EXCEPTION 'Не выявлена замена пласта ПО-001-03';
    END IF;
    RAISE NOTICE 'Все 6 956 оценок, периоды и состав на даты оценок совпадают с источником';
END;
$$;

DROP TABLE previous_keys.dim_calc_object,
    previous_keys.calc_object_reservoir, previous_keys.reserve_line,
    previous_keys.calc_object, previous_keys.reservoir, previous_keys.formation;
DROP SCHEMA previous_keys;
COMMIT;
