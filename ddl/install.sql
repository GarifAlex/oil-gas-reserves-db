-- Первая установка в отдельной учебной базе через psql.
-- Для существующей базы см. docs/setup.md и ddl/migrations/README.md.
\set ON_ERROR_STOP on

-- Загрузка витрины и ведомости заменяет данные. Не запускаем её поверх готовой базы.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname IN ('reserves', 'normalization', 'mart')) THEN
        RAISE EXCEPTION 'В базе % уже есть схемы проекта. Для проверки запустите tests/run.sql.', current_database();
    END IF;
END;
$$;

\echo 1/4 — Основная схема, справочники и оценки
\ir 01_schema.sql
\ir ../data/01_reference.sql
\ir ../data/02_generate.sql

\echo 2/4 — Демонстрация нормализации
\ir 02_normalization.sql

\echo 3/4 — Индексы, роль чтения и расчёт изменения запасов
BEGIN;
\ir ../queries/01_indexes.sql
COMMIT;
\ir 03_reader.sql
\ir ../queries/09_change_pct.sql

\echo 4/4 — Витрина
\ir ../mart/01_schema.sql
\ir ../mart/02_load.sql
\echo Установка завершена.
