-- Контроль количества записей
SELECT COUNT(*) AS fields FROM reserves.field;
SELECT COUNT(*) AS reservoirs FROM reserves.reservoir;
SELECT COUNT(*) AS assessments FROM reserves.reserve_assessment;
SELECT COUNT(*) AS volumes FROM reserves.reserve_volume;
SELECT COUNT(*) AS production_rows FROM reserves.production_record;
SELECT COUNT(*) AS dim_field_rows FROM mart.dim_field;
SELECT COUNT(*) AS fact_rows FROM mart.fact_reserve_snapshot;

-- Ожидается 3456 production_record, 576 reserve_volume.
-- Проверка нарушения балансных ограничений (0 записей)
SELECT reserve_volume_id FROM reserves.reserve_volume
WHERE recoverable_remaining > recoverable_initial
   OR recoverable_initial > geological_initial
   OR recoverable_remaining < 0;

-- История оператора: для первого поля две строки в dim_field
SELECT field_id, COUNT(*) AS historical_versions
FROM mart.dim_field GROUP BY field_id ORDER BY field_id;
