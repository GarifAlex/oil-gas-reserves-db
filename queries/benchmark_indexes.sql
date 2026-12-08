-- Запускать через psql. Все индексы, копии и расширение, если оно новое,
-- создаются в одной транзакции и удаляются её откатом.
\echo === server ===
SHOW server_version;

BEGIN;
CREATE SCHEMA demo_idx;
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA demo_idx;
-- Если расширение уже есть, находим его фактическую схему для класса gin_trgm_ops.
SELECT quote_ident(n.nspname) AS trgm_schema
FROM pg_extension AS e
JOIN pg_namespace AS n ON n.oid = e.extnamespace
WHERE e.extname = 'pg_trgm'
\gset

-- Копируем строки в порядке исходных страниц. Из исходных индексов
-- воспроизводим только первичный ключ, чтобы получить исходный план.
CREATE TABLE demo_idx.reserve_snapshot AS
SELECT * FROM coursework.reserve_snapshot ORDER BY ctid;
ALTER TABLE demo_idx.reserve_snapshot
  ADD PRIMARY KEY (version_id, field_id, object_no, commodity_id, category_id, metric_id);
ANALYZE demo_idx.reserve_snapshot;

PREPARE field_history AS
SELECT sum(s.quantity)
FROM demo_idx.reserve_snapshot AS s
WHERE s.field_id = (SELECT id FROM coursework.field WHERE code = 'GEN-016');

\echo === field before ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE field_history;
CREATE INDEX coursework_snapshot_field_idx
  ON demo_idx.reserve_snapshot (field_id);
ANALYZE demo_idx.reserve_snapshot;
\echo === field after ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE field_history;
DROP INDEX demo_idx.coursework_snapshot_field_idx;

PREPARE positive_remaining AS
SELECT sum(s.quantity)
FROM demo_idx.reserve_snapshot AS s
WHERE s.field_id = (SELECT id FROM coursework.field WHERE code = 'GEN-016')
  AND s.commodity_id = (SELECT id FROM coursework.commodity WHERE code = 'OIL')
  AND s.metric_id = (SELECT id FROM coursework.reserve_metric WHERE code = 'REC_REMAINING')
  AND s.quantity > 0;

\echo === partial before ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE positive_remaining;
CREATE INDEX coursework_snapshot_positive_detail_idx
  ON demo_idx.reserve_snapshot (field_id, commodity_id, metric_id) INCLUDE (quantity)
  WHERE quantity > 0;
ANALYZE demo_idx.reserve_snapshot;
\echo === partial after ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE positive_remaining;
DROP INDEX demo_idx.coursework_snapshot_positive_detail_idx;

-- Исходная проверка BRIN. У копии рабочей таблицы сохраняется конкурирующий PK.
PREPARE small_range AS
SELECT s.commodity_id, s.metric_id, sum(s.quantity)
FROM demo_idx.reserve_snapshot AS s
WHERE s.version_id BETWEEN
    (SELECT id FROM coursework.assessment_version WHERE as_of_date = DATE '2015-12-31' AND version_no = 1)
AND (SELECT id FROM coursework.assessment_version WHERE as_of_date = DATE '2016-12-31' AND version_no = 1)
GROUP BY s.commodity_id, s.metric_id;

\echo === small brin before ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE small_range;
CREATE INDEX coursework_snapshot_release_brin
  ON demo_idx.reserve_snapshot USING brin (version_id) WITH (pages_per_range = 4);
ANALYZE demo_idx.reserve_snapshot;
\echo === small brin after ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE small_range;
\echo === small brin stats ===
SELECT correlation
FROM pg_stats
WHERE schemaname = 'demo_idx' AND tablename = 'reserve_snapshot' AND attname = 'version_id';

-- Имитируем поиск по названию в большом каталоге. Варианты участка
-- распределены равномерно, у каждого объекта свой номер.
CREATE TABLE demo_idx.object_catalog AS
SELECT id, format(
  '%s участок %s / подсчётный объект %s',
  (ARRAY['Северный', 'Южный', 'Западный', 'Восточный', 'Центральный', 'Прибрежный', 'Крайний', 'Глубинный'])[1 + id % 8],
  lpad((1 + (id / 8) % 48)::text, 3, '0'),
  id
) AS name
FROM generate_series(1, 240000) AS g(id);
ANALYZE demo_idx.object_catalog;

PREPARE search_name AS
SELECT count(*)
FROM demo_idx.object_catalog
WHERE name ILIKE '%Южный участок 017%';

\echo === gin before ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE search_name;
CREATE INDEX object_catalog_name_gin
  ON demo_idx.object_catalog USING gin (name :trgm_schema.gin_trgm_ops);
ANALYZE demo_idx.object_catalog;
\echo === gin after ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE search_name;
\echo === gin stats ===
SELECT count(*) AS total_rows FROM demo_idx.object_catalog;
EXECUTE search_name;

-- Повторяем рабочий набор 50 раз. Физический порядок по дате имитирует
-- последовательную загрузку выпусков. B-tree на дату здесь не создаём.
CREATE TABLE demo_idx.reserve_history AS
SELECT v.as_of_date, s.*, copies.copy_no
FROM coursework.reserve_snapshot AS s
JOIN coursework.assessment_version AS v ON v.id = s.version_id
CROSS JOIN generate_series(1, 50) AS copies(copy_no)
ORDER BY v.as_of_date;
ANALYZE demo_idx.reserve_history;

PREPARE history_range AS
SELECT sum(quantity)
FROM demo_idx.reserve_history
WHERE as_of_date >= DATE '2016-01-01'
  AND as_of_date < DATE '2017-01-01';

\echo === large brin before ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE history_range;
CREATE INDEX reserve_history_date_brin
  ON demo_idx.reserve_history USING brin (as_of_date) WITH (pages_per_range = 32);
ANALYZE demo_idx.reserve_history;
\echo === large brin after ===
EXPLAIN (ANALYZE, BUFFERS) EXECUTE history_range;
\echo === large brin stats ===
SELECT count(*) AS total_rows,
       count(*) FILTER (WHERE as_of_date >= DATE '2016-01-01'
                          AND as_of_date < DATE '2017-01-01') AS matching_rows
FROM demo_idx.reserve_history;
SELECT correlation
FROM pg_stats
WHERE schemaname = 'demo_idx' AND tablename = 'reserve_history' AND attname = 'as_of_date';

\echo === end ===
DEALLOCATE field_history;
DEALLOCATE positive_remaining;
DEALLOCATE small_range;
DEALLOCATE search_name;
DEALLOCATE history_range;
ROLLBACK;
