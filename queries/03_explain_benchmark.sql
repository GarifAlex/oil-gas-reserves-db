-- Запустить после создания схемы и данных.
-- Для честного сравнения сначала замерьте план до создания индекса,
-- затем после; здесь используется временное удаление индекса с ROLLBACK.
ANALYZE reserves.production_record;
ANALYZE reserves.reserve_assessment;

-- План с индексом (BRIN по месяцу добычи):
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(produced_quantity) FROM reserves.production_record
WHERE production_month >= DATE '2025-01-01'
  AND production_month < DATE '2026-01-01';

-- План без BRIN; изменения отменятся транзакцией:
BEGIN;
DROP INDEX reserves.idx_production_month_brin;
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(produced_quantity) FROM reserves.production_record
WHERE production_month >= DATE '2025-01-01'
  AND production_month < DATE '2026-01-01';
ROLLBACK;

-- Для B-tree и составного частичного индекса поступить аналогично.
-- Реальные значения времени и планов перенести в README после запуска.
-- На 3456 строках индекс не обязательно ускорит запрос: Seq Scan может быть дешевле.
