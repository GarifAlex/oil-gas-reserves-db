-- Сравнение в psql после установки 01_indexes.sql. Команда \ir ищет файлы
-- рядом с этим скриптом. Блокировки ограничиваем временем ожидания.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL lock_timeout = '3s';
SAVEPOINT with_indexes;
-- Убираем только три учебных индекса до отката к точке сохранения.
DROP INDEX reserves.calc_object_field_idx,
           reserves.reserve_line_type_category_date_idx,
           reserves.reserve_line_date_brin_idx;
\echo 'До создания индексов (A, B, C)'
\ir 02_explain.sql
ROLLBACK TO SAVEPOINT with_indexes;
\echo 'После создания индексов (A, B, C)'
\ir 02_explain.sql
ROLLBACK;
