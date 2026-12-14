-- Запуск через psql из корня проекта. Тест 04 читает файлы из queries/.
\set ON_ERROR_STOP on
\pset pager off

\echo 1/7 — Ключи и ограничения
\ir 01_schema.sql
\echo 2/7 — Состав объектов и объёмы запасов
\ir 02_data.sql
\echo 3/7 — Нормализация и три аномалии
\ir 03_normalization.sql
\echo 4/7 — Пять аналитических запросов
\ir 04_queries.sql
\echo 5/7 — Права роли чтения
\ir 05_reader.sql
\echo 6/7 — Изменение запасов в процентах
\ir 06_change_pct.sql
\echo 7/7 — Сверка витрины с источником
\ir 07_mart.sql

\echo Все 7 проверок пройдены.
