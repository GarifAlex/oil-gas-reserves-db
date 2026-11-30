-- Дополнительная нагрузочная генерация. Выполнить ПОСЛЕ data/legacy-reserves/01_seed.sql.
-- Рассчитано на одну БД для учебного проекта. Повторный запуск безопасен
-- для справочников/срезов/фактов благодаря UNIQUE и ON CONFLICT DO NOTHING.
-- Все данные полностью синтетические. Никаких реальных запасов месторождений.
-- Цель: ~240 000 помесячных записей добычи и ~24 000 строк оценок.
-- Время/объём зависит от оборудования. Сначала выполните на локальном PostgreSQL.

BEGIN;

-- Добавляем 242 новых месторождения (итого 250 с начальными 8).
INSERT INTO reserves.field (region_id, name, discovery_year)
SELECT r.region_id,
       'Учебное нагрузочное месторождение ' || gs.n,
       1950 + (gs.n % 65)
FROM generate_series(1,242) AS gs(n)
JOIN reserves.region AS r
  ON r.name = CASE
    WHEN gs.n % 3 = 0 THEN 'Республика Башкортостан'
    WHEN gs.n % 3 = 1 THEN 'Республика Татарстан'
    ELSE 'Ханты-Мансийский автономный округ — Югра'
  END
ON CONFLICT (region_id, name) DO NOTHING;

-- По 4 залежи у каждого добавленного месторождения (968 новых).
INSERT INTO reserves.reservoir (field_id, name)
SELECT f.field_id, 'Залежь ' || gs.n
FROM reserves.field AS f
CROSS JOIN generate_series(1,4) AS gs(n)
WHERE f.name LIKE 'Учебное нагрузочное месторождение %'
ON CONFLICT (field_id, name) DO NOTHING;

-- Один оператор для новых месторождений.
INSERT INTO reserves.field_operator (field_id, organization_id, valid_from)
SELECT f.field_id, o.organization_id, DATE '2010-01-01'
FROM reserves.field AS f
JOIN reserves.organization AS o ON o.name =
  CASE WHEN f.field_id % 2 = 0 THEN 'Учебная компания «Север»'
       ELSE 'Учебная компания «Восток»' END
WHERE f.name LIKE 'Учебное нагрузочное месторождение %'
ON CONFLICT DO NOTHING;

-- Оценки по всем новым залежам на конец каждого года 2020–2025.
INSERT INTO reserves.reserve_assessment
    (reservoir_id, source_document_id, as_of_date, status)
SELECT r.reservoir_id, d.source_document_id, d.document_date, 'approved'
FROM reserves.reservoir AS r
JOIN reserves.field AS f ON f.field_id = r.field_id
CROSS JOIN reserves.source_document AS d
WHERE f.name LIKE 'Учебное нагрузочное месторождение %'
  AND d.document_date BETWEEN DATE '2020-12-31' AND DATE '2025-12-31'
ON CONFLICT (reservoir_id, as_of_date, revision_no) DO NOTHING;

-- Для каждой оценки: OIL и GAS, категории A и C1.
-- Величины зависят от залежи/года/категории: колебания и постепенная выработка.
INSERT INTO reserves.reserve_volume
  (reserve_assessment_id, hydrocarbon_type_id, reserve_category_id,
   geological_initial, recoverable_initial, recoverable_remaining)
SELECT a.reserve_assessment_id, h.hydrocarbon_type_id, c.reserve_category_id,
       b.g_base,
       ROUND(b.g_base * CASE WHEN h.code = 'OIL' THEN 0.36 ELSE 0.60 END, 3),
       ROUND(b.g_base * CASE WHEN h.code = 'OIL' THEN 0.36 ELSE 0.60 END
              * GREATEST(0.70, 1 - 0.022 * (EXTRACT(YEAR FROM a.as_of_date)::integer - 2020)), 3)
FROM reserves.reserve_assessment AS a
JOIN reserves.reservoir AS r ON r.reservoir_id = a.reservoir_id
JOIN reserves.field AS f ON f.field_id = r.field_id
CROSS JOIN reserves.hydrocarbon_type AS h
CROSS JOIN reserves.reserve_category AS c
CROSS JOIN LATERAL (
  SELECT ROUND((450000 + (r.reservoir_id % 97) * 8500
            + (EXTRACT(YEAR FROM a.as_of_date)::integer - 2020) * 5500
            + (r.reservoir_id % 7) * 1100)
            * CASE WHEN c.code='C1' THEN 0.65 ELSE 0.35 END
            * CASE WHEN h.code='GAS' THEN 1.4 ELSE 1 END,3)::numeric AS g_base
) AS b
WHERE f.name LIKE 'Учебное нагрузочное месторождение %'
  AND h.code IN ('OIL', 'GAS')
  AND c.code IN ('A', 'C1')
ON CONFLICT (reserve_assessment_id, hydrocarbon_type_id, reserve_category_id)
DO NOTHING;

-- Ежемесячная добыча для ВСЕХ залежей за 2016–2025.
-- ~992 залежи * 2 продукта * 120 месяцев = 238080 строк.
-- Составной UNIQUE сохраняет по одной строке на месяц, залежь и продукт.
INSERT INTO reserves.production_record
  (reservoir_id, hydrocarbon_type_id, production_month, produced_quantity)
SELECT r.reservoir_id, h.hydrocarbon_type_id, months.production_month::date,
  ROUND((
    (350 + (r.reservoir_id % 31) * 28)
    * CASE WHEN h.code='GAS' THEN 1.75 ELSE 1.0 END
    * CASE WHEN EXTRACT(MONTH FROM months.production_month) IN (1,2,12)
           THEN 1.15 ELSE 1 END
    * (1 + (EXTRACT(YEAR FROM months.production_month)::integer - 2016) * 0.015)
  )::numeric, 3)
FROM reserves.reservoir AS r
CROSS JOIN reserves.hydrocarbon_type AS h
CROSS JOIN generate_series(DATE '2016-01-01',
                           DATE '2025-12-01',
                           INTERVAL '1 month') AS months(production_month)
WHERE h.code IN ('OIL', 'GAS')
ON CONFLICT (reservoir_id, hydrocarbon_type_id, production_month)
DO NOTHING;

COMMIT;

ANALYZE reserves.field;
ANALYZE reserves.reservoir;
ANALYZE reserves.reserve_assessment;
ANALYZE reserves.reserve_volume;
ANALYZE reserves.production_record;

SELECT 'field' AS table_name, COUNT(*) AS row_count FROM reserves.field
UNION ALL
SELECT 'reservoir', COUNT(*) FROM reserves.reservoir
UNION ALL
SELECT 'reserve_assessment', COUNT(*) FROM reserves.reserve_assessment
UNION ALL
SELECT 'reserve_volume', COUNT(*) FROM reserves.reserve_volume
UNION ALL
SELECT 'production_record', COUNT(*) FROM reserves.production_record;
