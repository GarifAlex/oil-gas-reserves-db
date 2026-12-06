-- Выполняется до и после ddl/coursework/05_coursework_indexes.sql на одинаковом большом наборе.
-- Перед сравнением обновите статистику reserve_snapshot и assessment_version в учебной базе.
-- B-tree. Вся история одного месторождения.
EXPLAIN (ANALYZE, BUFFERS)
SELECT sum(s.quantity)
FROM coursework.reserve_snapshot s
WHERE s.field_id = (SELECT id FROM coursework.field WHERE code = 'GEN-016');

-- Частичный составной B-tree. Положительные остатки указанного сырья.
EXPLAIN (ANALYZE, BUFFERS)
SELECT sum(s.quantity)
FROM coursework.reserve_snapshot s
WHERE s.field_id = (SELECT id FROM coursework.field WHERE code = 'GEN-016')
  AND s.commodity_id = (SELECT id FROM coursework.commodity WHERE code = 'OIL')
  AND s.metric_id = (SELECT id FROM coursework.reserve_metric WHERE code = 'REC_REMAINING')
  AND s.quantity > 0;

-- BRIN. Сканирование соседних выпусков, загруженных в порядке version_id.
-- Здесь все продукты возвращаются отдельными группами.
EXPLAIN (ANALYZE, BUFFERS)
SELECT s.commodity_id, s.metric_id, sum(s.quantity)
FROM coursework.reserve_snapshot s
WHERE s.version_id BETWEEN
    (SELECT id FROM coursework.assessment_version WHERE as_of_date = DATE '2015-12-31' AND version_no = 1)
AND (SELECT id FROM coursework.assessment_version WHERE as_of_date = DATE '2016-12-31' AND version_no = 1)
GROUP BY s.commodity_id, s.metric_id;
