-- Пункт 6. Условные данные для анализа запасов и накопленной добычи.
-- Порядок запуска: ddl/01_schema.sql, data/01_reference.sql, затем этот файл.
BEGIN;
SET LOCAL search_path = pg_catalog, reserves, pg_temp;

-- Имена в основной модели не являются ключами. На время сопоставления
-- учебных обозначений с ID исключаем конкурентную загрузку и переименование.
LOCK TABLE field, formation, reservoir, calc_object, calc_object_composition,
           resource_type, reserve_category, reserve_line
    IN SHARE ROW EXCLUSIVE MODE;

DO $$
BEGIN
    IF (SELECT count(*) FROM resource_type) <> 3 OR (SELECT count(*) FROM reserve_category) <> 5 THEN
        RAISE EXCEPTION 'Сначала заполните справочники из data/01_reference.sql';
    END IF;
END;
$$;

-- Фиксированный префикс и ключ признака дают число в интервале (0, 1).
-- В отличие от последовательных вызовов random(), порядок обхода строк не влияет на результат.
CREATE OR REPLACE FUNCTION pg_temp.draw6(k text) RETURNS numeric
LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT (('x' || left(md5('reserves-06|' || k), 8))::bit(32)::bigint + 0.5) / 4294967296;
$$;

-- 80 месторождений. Первые четыре крупные, следующие 12 средние, остальные небольшие.
CREATE TEMP TABLE seed_field ON COMMIT DROP AS
SELECT f,
       'УЧ-' || lpad(f::text, 3, '0') || ' ' ||
       (ARRAY['Северо-', 'Южно-', 'Восточно-', 'Западно-', 'Ново-', 'Верхне-', 'Нижне-', 'Средне-'])[(f-1)/10+1] ||
       (ARRAY['Озёрное', 'Речное', 'Лесное', 'Луговое', 'Ключевое',
              'Берёзовое', 'Таёжное', 'Сосновое', 'Кедровое', 'Степное'])[(f-1)%10+1] AS field_name,
       CASE WHEN f <= 4 THEN 32 WHEN f <= 16 THEN 12
            ELSE 2 + floor(4 * pg_temp.draw6('count/' || f))::integer END AS object_count,
       CASE WHEN f <= 4 THEN 5.0 WHEN f <= 16 THEN 2.0 ELSE 0.7 END AS scale_factor,
       (f = 1 OR f % 5 = 0) AS developed,
       f % 5 IN (2, 4) OR f % 10 = 0 AS gas_field
FROM generate_series(1, 80) AS g(f);

INSERT INTO field (name)
SELECT field_name FROM seed_field s
WHERE NOT EXISTS (SELECT 1 FROM field WHERE name = s.field_name)
ORDER BY f;

-- Условные обозначения пластов общие для нескольких месторождений.
CREATE TEMP TABLE seed_formation ON COMMIT DROP AS
SELECT p, 'УП-' || lpad(p::text, 2, '0') AS formation_name
FROM generate_series(1, 24) AS g(p);

-- Размер и свойства привязаны к объекту. На каждую дату они уточняются
-- относительно одной базы, поэтому два пересчёта связаны между собой.
CREATE TEMP TABLE seed_object ON COMMIT DROP AS
WITH numbered AS (
    SELECT s.*, f0.field_id, n,
           lpad(s.f::text, 3, '0') || '-' || lpad(n::text, 2, '0') AS tag
    FROM seed_field s
    JOIN field f0 ON f0.name = s.field_name
    CROSS JOIN LATERAL generate_series(1, s.object_count) AS o(n)
), factors AS (
    SELECT a.*,
           pg_temp.draw6('phase/' || tag) AS phase,
           pg_temp.draw6('class/' || tag) AS class_draw,
           pg_temp.draw6('history/' || tag) AS history_draw,
           -- Преобразование Бокса — Мюллера даёт нормальную величину z.
           -- Ниже экспонента от z задаёт асимметричное распределение запасов.
           sqrt(-2 * ln(pg_temp.draw6('size1/' || tag))) *
           cos(2 * pi() * pg_temp.draw6('size2/' || tag)) AS z
    FROM numbered a
)
SELECT field_id, n, tag, 'ПО-' || tag AS object_name, 'З-' || tag AS reservoir_name,
       1 + (f * 7 + n - 1) % 24 AS p,
       CASE WHEN history_draw < 0.10 THEN 'add'
            WHEN history_draw < 0.17 THEN 'replace'
            WHEN history_draw < 0.23 THEN 'remove'
            WHEN history_draw < 0.36 THEN 'group'
            ELSE 'single' END AS history,
       CASE WHEN gas_field THEN CASE WHEN phase < 0.70 THEN 'gas_cond' ELSE 'gas' END
            ELSE CASE WHEN phase < 0.55 THEN 'oil_gas' ELSE 'oil' END END AS profile,
       CASE WHEN developed AND class_draw < 0.35 THEN 'A'
            WHEN developed THEN 'B1' ELSE 'C1' END AS main_code,
       CASE WHEN developed THEN 'B2' ELSE 'C2' END AS other_code,
       CASE WHEN pg_temp.draw6('split/' || tag) < 0.75
            THEN 0.12 + 0.33 * pg_temp.draw6('share/' || tag) ELSE 0 END AS other_share,
       2018 + floor(6 * pg_temp.draw6('start/' || tag))::integer AS first_year,
       round((CASE WHEN gas_field THEN 2300 ELSE 1500 END) *
             scale_factor * exp(0.98 * z)::numeric, 3) AS base_amount,
       0.19 + 0.24 * pg_temp.draw6('oil/' || tag) AS oil_recovery,
       0.69 + 0.21 * pg_temp.draw6('gas/' || tag) AS gas_recovery,
       0.39 + 0.24 * pg_temp.draw6('cond/' || tag) AS cond_recovery,
       0.04 + 0.12 * pg_temp.draw6('ratio/' || tag) AS gas_ratio,
       0.03 + 0.11 * pg_temp.draw6('yield/' || tag) AS cond_ratio
FROM factors;
ALTER TABLE seed_object ADD PRIMARY KEY (tag);

-- У части объектов две самостоятельные залежи. У остальных одна залежь
-- может быть связана с разными пластами в один период или последовательно.
WITH names AS (
    SELECT field_id, reservoir_name AS name FROM seed_object
    UNION ALL
    SELECT field_id, reservoir_name || '-доп' FROM seed_object WHERE history = 'group'
)
INSERT INTO reservoir (field_id, reservoir_no, name)
SELECT s.field_id, s.num, s.name
FROM (SELECT names.*, row_number() OVER (PARTITION BY field_id ORDER BY name COLLATE "C") AS num
      FROM names) s
WHERE NOT EXISTS (SELECT 1 FROM reservoir r WHERE r.field_id = s.field_id AND r.name = s.name)
ORDER BY s.name COLLATE "C";

INSERT INTO calc_object (field_id, calc_object_no, name)
SELECT s.field_id, s.n, s.object_name FROM seed_object s
WHERE NOT EXISTS (SELECT 1 FROM calc_object o WHERE o.field_id = s.field_id AND o.name = s.object_name)
ORDER BY s.tag;

-- Проверяем однозначность соответствия учебных обозначений фактическим ID.
CREATE TEMP TABLE seed_map ON COMMIT DROP AS
SELECT s.*, o.calc_object_no, r.reservoir_no, r2.reservoir_no AS extra_id,
       s.p AS formation_no, 1 + s.p % 24 AS next_id
FROM seed_object s
JOIN calc_object o ON o.field_id = s.field_id AND o.name = s.object_name
JOIN reservoir r ON r.field_id = s.field_id AND r.name = s.reservoir_name
LEFT JOIN reservoir r2 ON r2.field_id = s.field_id AND r2.name = s.reservoir_name || '-доп';
ALTER TABLE seed_map ADD PRIMARY KEY (tag);

CREATE TEMP TABLE seed_composition ON COMMIT DROP AS
SELECT m.field_id, m.calc_object_no, v.rid AS reservoir_no, v.pid AS formation_no,
       v.start_date AS valid_from, v.end_date AS valid_to
FROM seed_map m
CROSS JOIN LATERAL (VALUES
    (m.reservoir_no, m.formation_no, DATE '2018-01-01',
     CASE WHEN m.history = 'replace' THEN DATE '2023-01-01' END, true),
    (m.reservoir_no, m.next_id, DATE '2018-01-01', DATE '2023-01-01', m.history = 'remove'),
    (m.reservoir_no, m.next_id, DATE '2023-01-01', NULL::date, m.history IN ('add', 'replace')),
    (m.extra_id, m.next_id, DATE '2018-01-01', NULL::date, m.history = 'group')
) v(rid, pid, start_date, end_date, enabled)
WHERE v.enabled;

-- Только пласты, реально участвующие в истории данного месторождения.
INSERT INTO formation (field_id, formation_no, name)
SELECT DISTINCT c.field_id, c.formation_no, p.formation_name
FROM seed_composition c JOIN seed_formation p ON p.p = c.formation_no
ON CONFLICT (field_id, formation_no) DO NOTHING;

INSERT INTO calc_object_composition (field_id, calc_object_no, reservoir_no, formation_no, valid_from, valid_to)
SELECT field_id, calc_object_no, reservoir_no, formation_no, valid_from, valid_to
FROM seed_composition
ON CONFLICT (field_id, calc_object_no, reservoir_no, formation_no, valid_from) DO NOTHING;

-- Если существующий состав редактировали вручную, не подменяем его учебным.
DO $$
BEGIN
    IF EXISTS (
        SELECT c.field_id, c.calc_object_no, c.reservoir_no, c.formation_no, c.valid_from, c.valid_to
        FROM calc_object_composition c JOIN seed_map m USING (field_id, calc_object_no)
        EXCEPT
        SELECT field_id, calc_object_no, reservoir_no, formation_no, valid_from, valid_to
        FROM seed_composition
    ) THEN
        RAISE EXCEPTION 'Существующий состав отличается от учебного набора. Загрузка отменена';
    END IF;
END;
$$;

-- Не у всех объектов есть оценка каждый год. За 2025 год представлены все.
-- Для смены состава нужны даты по обе стороны границы 01.01.2023.
CREATE TEMP TABLE seed_initial ON COMMIT DROP AS
WITH years AS (
    SELECT m.*, y, make_date(y, 12, 31) AS as_of_date,
           m.tag || '/' || y AS year_key
    FROM seed_map m
    CROSS JOIN LATERAL generate_series(
        CASE WHEN m.history IN ('add','remove','replace') THEN least(m.first_year, 2022)
             ELSE m.first_year END, 2025
    ) AS d(y)
    WHERE y IN (2024, 2025) OR y = m.first_year
       OR (m.history IN ('add','remove','replace') AND y IN (2022, 2023))
       OR pg_temp.draw6('visit/' || m.tag || '/' || y) < 0.72
), revisions AS (
    SELECT t.*,
           base_amount * (0.95 + 0.10 * pg_temp.draw6('revision/' || year_key)) *
           CASE WHEN y >= 2023 AND history = 'add' THEN 1.18
                WHEN y >= 2023 AND history = 'remove' THEN 0.84 ELSE 1 END AS amount,
           other_share * (0.93 + 0.14 * pg_temp.draw6('mix/' || year_key)) AS share
    FROM years t
), estimates AS (
    SELECT s.field_id, s.calc_object_no, s.as_of_date, v.code, k.category,
           round(s.amount * v.ratio * k.weight, 3) AS initial_geological, v.recovery
    FROM revisions s
    -- Для нефтяного объекта возможен попутный газ, для газового — конденсат.
    CROSS JOIN LATERAL (VALUES
        ('OIL', 1, s.oil_recovery, s.profile IN ('oil', 'oil_gas')),
        ('GAS', s.gas_ratio, s.oil_recovery * 0.90, s.profile = 'oil_gas'),
        ('GAS', 1, s.gas_recovery, s.profile IN ('gas', 'gas_cond')),
        ('COND', s.cond_ratio, s.cond_recovery, s.profile = 'gas_cond')
    ) v(code, ratio, recovery, enabled)
    -- Сумма весов равна единице. Категории делят общий объём, а не дублируют его.
    CROSS JOIN LATERAL (VALUES
        (s.main_code, 1 - s.share), (s.other_code, s.share)
    ) k(category, weight)
    WHERE v.enabled AND k.weight > 0
)
SELECT e.field_id, e.calc_object_no, r.resource_type_id, c.category_id, e.as_of_date,
       e.initial_geological, round(e.initial_geological * e.recovery, 3) AS initial_recoverable
FROM estimates e
JOIN resource_type r ON r.code = e.code
JOIN reserve_category c ON c.code = e.category;

-- Условный сценарий 2018–2025. Для A берём 5% минимального НИЗ ряда
-- за каждый год с 2018-го. Для прочих категорий добыча в примере равна нулю.
CREATE TEMP TABLE seed_line ON COMMIT DROP AS
SELECT s.*,
       CASE WHEN c.code = 'A' THEN round(
           min(s.initial_recoverable) OVER (
               PARTITION BY s.field_id, s.calc_object_no, s.resource_type_id, s.category_id
           ) * 0.05 * (extract(year FROM s.as_of_date) - 2017), 3)
           ELSE 0 END AS cumulative_production
FROM seed_initial s JOIN reserve_category c USING (category_id);

-- Загрузка по бизнес-ключу без перезаписи существующих оценок.
INSERT INTO reserve_line (field_id, calc_object_no, resource_type_id, category_id, as_of_date,
                          initial_geological, initial_recoverable, cumulative_production)
SELECT s.field_id, s.calc_object_no, s.resource_type_id, s.category_id, s.as_of_date,
       s.initial_geological, s.initial_recoverable, s.cumulative_production
FROM seed_line s
WHERE NOT EXISTS (
    SELECT 1 FROM reserve_line l
    WHERE (l.field_id, l.calc_object_no, l.resource_type_id, l.category_id, l.as_of_date) =
          (s.field_id, s.calc_object_no, s.resource_type_id, s.category_id, s.as_of_date)
)
ORDER BY s.as_of_date, s.field_id, s.calc_object_no, s.resource_type_id, s.category_id;

DO $$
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

    IF (SELECT count(*) FROM seed_line) < 1000 THEN
        RAISE EXCEPTION 'Генератор подготовил меньше 1 000 оценок';
    END IF;
    IF EXISTS (
        SELECT 1 FROM seed_line s JOIN reserve_line l
            USING (field_id, calc_object_no, resource_type_id, category_id, as_of_date)
        WHERE (s.initial_geological, s.initial_recoverable, s.cumulative_production) IS DISTINCT FROM (l.initial_geological, l.initial_recoverable, l.cumulative_production)
    ) THEN
        RAISE EXCEPTION 'Существующие оценки отличаются от учебного набора. Загрузка отменена';
    END IF;
END;
$$;

DROP FUNCTION pg_temp.draw6(text);
COMMIT;
