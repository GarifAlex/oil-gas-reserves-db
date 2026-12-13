#!/usr/bin/env bash
# Однократный переход с версии 0510104. Аргумент — имя учебной БД.
# Перед запуском сохранить pg_dump -Fc. При ошибке psql закрывает транзакцию без COMMIT.
set -euo pipefail
cd "$(dirname "$0")/../.."
db=${1:?Укажите имя базы}
# Собираем единый файл до подключения. Внутренние транзакции заменяет одна общая.
file=$(mktemp)
trap 'rm -f "$file"' EXIT
include_sql() {
  sed -E '/^(BEGIN( ISOLATION LEVEL REPEATABLE READ| READ ONLY)?|COMMIT|ROLLBACK);$/d' "$1"
}
{
cat <<'SQL'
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
SQL
include_sql ddl/01_schema.sql
cat <<'SQL'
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
SQL
include_sql queries/01_indexes.sql
include_sql mart/01_schema.sql
include_sql mart/02_load.sql
include_sql tests/02_data.sql
include_sql tests/07_mart.sql
cat <<'SQL'
DROP TABLE previous_keys.dim_calc_object,
    previous_keys.calc_object_reservoir, previous_keys.reserve_line,
    previous_keys.calc_object, previous_keys.reservoir, previous_keys.formation;
DROP SCHEMA previous_keys;
COMMIT;
SQL
} > "$file"
psql -X -v ON_ERROR_STOP=1 -d "$db" -f "$file"
