-- Однократный переход с 06f52d5. Только для учебного набора.
-- Выполнять через psql. Все операции до COMMIT откатываются при ошибке.
-- После перехода обновите учебную ведомость по разделу «Сверка после миграции» в ddl/README.md.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE reserves.reserve_line, mart.fact_reserve IN ACCESS EXCLUSIVE MODE;
CREATE TEMP TABLE before_balances ON COMMIT DROP AS
SELECT l.*, CASE WHEN c.code = 'A' THEN round(
           min(l.recoverable) OVER (
               PARTITION BY l.field_id, l.calc_object_no, l.resource_type_id, l.category_id
           ) * 0.05 * (extract(year FROM l.as_of_date) - 2017), 3)
           ELSE 0 END AS produced
FROM reserves.reserve_line l JOIN reserves.reserve_category c USING (category_id);
DO $$
BEGIN
    IF (SELECT count(*) FROM before_balances) <> 6956 OR EXISTS (
        SELECT FROM before_balances WHERE extract(year FROM as_of_date) NOT BETWEEN 2018 AND 2025
    ) THEN RAISE EXCEPTION 'Ожидался учебный набор 2018–2025'; END IF;
END;
$$;

ALTER TABLE reserves.reserve_line RENAME COLUMN geological TO initial_geological;
ALTER TABLE reserves.reserve_line RENAME COLUMN recoverable TO initial_recoverable;
ALTER TABLE reserves.reserve_line ADD COLUMN cumulative_production numeric(20,3);
UPDATE reserves.reserve_line t SET cumulative_production = b.produced
FROM before_balances b WHERE t.reserve_line_id = b.reserve_line_id;
ALTER TABLE reserves.reserve_line
    ALTER COLUMN cumulative_production SET NOT NULL,
    ADD CHECK (cumulative_production <> 'NaN'::numeric
               AND cumulative_production BETWEEN 0 AND initial_recoverable);
COMMENT ON COLUMN reserves.reserve_line.cumulative_production IS 'Учебная накопленная добыча на дату оценки в единице сырья.';
CREATE OR REPLACE VIEW reserves.reserve_balance AS
SELECT l.*,
       (initial_geological - cumulative_production)::numeric(20,3) AS remaining_geological,
       (initial_recoverable - cumulative_production)::numeric(20,3) AS remaining_recoverable
FROM reserves.reserve_line l;
COMMENT ON VIEW reserves.reserve_balance IS 'Начальные запасы, добыча и остатки на дату оценки.';
COMMENT ON COLUMN reserves.reserve_balance.remaining_geological IS 'Остаточные геологические запасы после вычета добычи.';
COMMENT ON COLUMN reserves.reserve_balance.remaining_recoverable IS 'Остаточные извлекаемые запасы после вычета добычи.';

COMMENT ON SCHEMA reserves IS 'Учёт начальных запасов, накопленной добычи и остатков по месторождениям.';
GRANT SELECT ON reserves.reserve_balance TO oil_gas_reserves_reader;
ALTER TABLE mart.fact_reserve RENAME COLUMN geological TO initial_geological;
ALTER TABLE mart.fact_reserve RENAME COLUMN recoverable TO initial_recoverable;
ALTER TABLE mart.fact_reserve ADD COLUMN cumulative_production numeric(20,3);
UPDATE mart.fact_reserve t SET cumulative_production = b.produced
FROM before_balances b WHERE t.reserve_line_id = b.reserve_line_id;
ALTER TABLE mart.fact_reserve
    ALTER COLUMN cumulative_production SET NOT NULL,
    ADD COLUMN remaining_geological numeric(20,3)
        GENERATED ALWAYS AS (initial_geological - cumulative_production) STORED NOT NULL,
    ADD COLUMN remaining_recoverable numeric(20,3)
        GENERATED ALWAYS AS (initial_recoverable - cumulative_production) STORED NOT NULL,
    ADD CHECK (cumulative_production <> 'NaN'::numeric
               AND cumulative_production BETWEEN 0 AND initial_recoverable);
COMMENT ON COLUMN mart.fact_reserve.cumulative_production IS 'Учебная накопленная добыча на дату оценки в единице сырья.';
COMMENT ON COLUMN mart.fact_reserve.remaining_geological IS 'Остаточные геологические запасы после вычета добычи.';
COMMENT ON COLUMN mart.fact_reserve.remaining_recoverable IS 'Остаточные извлекаемые запасы после вычета добычи.';

DO $$
BEGIN
    IF EXISTS (
        SELECT FROM before_balances b FULL JOIN reserves.reserve_line l USING (reserve_line_id)
        WHERE (b.field_id,b.calc_object_no,b.resource_type_id,b.category_id,b.as_of_date,
               b.geological,b.recoverable,b.produced)
              IS DISTINCT FROM
              (l.field_id,l.calc_object_no,l.resource_type_id,l.category_id,l.as_of_date,
               l.initial_geological,l.initial_recoverable,l.cumulative_production)
    ) THEN RAISE EXCEPTION 'Изменены исходные оценки'; END IF;
END;
$$;
DO $$
BEGIN
    IF EXISTS (
        SELECT FROM mart.fact_reserve f FULL JOIN reserves.reserve_balance l USING (reserve_line_id)
        WHERE (f.date_key, f.initial_geological, f.initial_recoverable, f.cumulative_production,
               f.remaining_geological, f.remaining_recoverable)
              IS DISTINCT FROM
              (l.as_of_date, l.initial_geological, l.initial_recoverable, l.cumulative_production,
               l.remaining_geological, l.remaining_recoverable)
    ) THEN RAISE EXCEPTION 'Расхождение витрины и источника'; END IF;
END;
$$;
COMMENT ON COLUMN reserves.reserve_line.resource_type_id IS 'Вид сырья, определяющий единицу запасов и накопленной добычи.';
COMMENT ON SCHEMA mart IS 'Учебная витрина запасов и накопленной добычи по датам состояния.';
\ir constraint_names.sql
COMMIT;
