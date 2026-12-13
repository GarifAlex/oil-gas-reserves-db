#!/usr/bin/env bash
# Проверяем сами файлы запросов на наборе пункта 6. Аргументы передаются psql.
set -euo pipefail
cd "$(dirname "$0")/.."
{
    echo 'BEGIN;'
    for file in queries/0[4-8]_*.sql; do
        table=q_$(basename "$file" .sql)
        echo "CREATE TEMP TABLE $table AS"
        cat "$file"
    done
    cat <<'SQL'
DO $$
BEGIN
    IF (SELECT count(*) FROM q_04_field_totals) <> 157 OR EXISTS (
        SELECT resource_code, sum(total_recoverable) FROM q_04_field_totals GROUP BY resource_code
        EXCEPT
        SELECT r.code, sum(l.initial_recoverable)
        FROM reserves.reserve_line l JOIN reserves.resource_type r USING (resource_type_id)
        WHERE l.as_of_date = DATE '2025-12-31' GROUP BY r.code
    ) THEN
        RAISE EXCEPTION 'Итоги по сырью расходятся с исходными оценками';
    END IF;

    IF EXISTS (
        SELECT 1 FROM q_04_field_totals
        WHERE total_remaining_recoverable <> total_recoverable - total_production
    ) OR NOT EXISTS (SELECT 1 FROM q_04_field_totals WHERE total_production > 0) THEN
        RAISE EXCEPTION 'Итог по остаточным запасам расходится с балансом';
    END IF;

    -- Независимый расчёт среднего оконной функцией.
    IF (SELECT count(*) FROM q_05_above_average) <> 63 OR EXISTS (
        WITH oil AS (
            SELECT o.field_id, o.calc_object_no, l.initial_recoverable,
                   avg(l.initial_recoverable) OVER (PARTITION BY o.field_id) AS mean_value
            FROM reserves.reserve_line l
            JOIN reserves.calc_object o USING (field_id, calc_object_no)
            JOIN reserves.resource_type r USING (resource_type_id)
            JOIN reserves.reserve_category c USING (category_id)
            WHERE l.as_of_date = DATE '2025-12-31' AND r.code = 'OIL' AND c.code = 'C1'
        )
        SELECT field_id, calc_object_no, initial_recoverable, mean_value FROM oil WHERE initial_recoverable > mean_value
        EXCEPT ALL
        SELECT field_id, calc_object_no, initial_recoverable, field_average FROM q_05_above_average
    ) THEN
        RAISE EXCEPTION 'Ошибка сравнения со средним по месторождению';
    END IF;

    IF (SELECT count(*) FROM q_06_object_composition) <> 1 OR NOT EXISTS (
        SELECT 1 FROM q_06_object_composition
        WHERE reservoir_name = 'З-001-03' AND formation_name = 'УП-11'
    ) THEN
        RAISE EXCEPTION 'Ошибка состава ПО-001-03';
    END IF;

    IF (SELECT count(*) FROM q_07_field_ranking) <> 40 OR EXISTS (
        SELECT a.field_id, a.total_recoverable,
               1 + (SELECT count(*) FROM q_04_field_totals b
                    WHERE b.resource_code = 'OIL' AND b.total_recoverable > a.total_recoverable)
        FROM q_04_field_totals a WHERE a.resource_code = 'OIL'
        EXCEPT ALL
        SELECT field_id, total_recoverable, field_rank FROM q_07_field_ranking
    ) THEN
        RAISE EXCEPTION 'Рейтинг расходится с итогами по нефти';
    END IF;

    IF (SELECT count(*) FROM q_08_estimate_changes) <> 8 OR
       (SELECT count(*) FROM q_08_estimate_changes WHERE previous_date IS NULL
        AND geological_change IS NULL AND recoverable_change IS NULL AND same_composition IS NULL) <> 2
       OR NOT EXISTS (
           SELECT 1 FROM q_08_estimate_changes
           WHERE category_code = 'B1' AND previous_date = DATE '2022-12-31'
             AND as_of_date = DATE '2023-12-31' AND same_composition IS FALSE
             AND geological_change = -651.019 AND recoverable_change = -161.609
       ) THEN
        RAISE EXCEPTION 'Ошибка сравнения оценок или состава ПО-001-03';
    END IF;
END;
$$;
ROLLBACK;
SQL
} | psql -X -v ON_ERROR_STOP=1 "$@"
