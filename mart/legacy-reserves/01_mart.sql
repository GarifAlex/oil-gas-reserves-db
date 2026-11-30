-- Учебная мини-витрина Кимбалла: факт + 3 измерения, dim_field с историей SCD-2.
-- Зерно: месторождение x продукт x дата утверждённой оценки.
CREATE SCHEMA IF NOT EXISTS mart;
COMMENT ON SCHEMA mart IS 'Учебная витрина запасов по данным ранней модели reserves.';

CREATE TABLE mart.dim_field (
  field_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  field_id BIGINT NOT NULL,
  field_name TEXT NOT NULL,
  region_name TEXT NOT NULL,
  operator_name TEXT NOT NULL,
  valid_from DATE NOT NULL,
  valid_to DATE,
  CHECK(valid_to IS NULL OR valid_to > valid_from),
  UNIQUE(field_id,valid_from)
);
CREATE TABLE mart.dim_hydrocarbon (
  hydrocarbon_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  hydrocarbon_type_id SMALLINT NOT NULL UNIQUE,
  code TEXT NOT NULL,
  unit_code TEXT NOT NULL
);
CREATE TABLE mart.dim_date (
  date_key DATE PRIMARY KEY,
  year_number INTEGER NOT NULL
);
CREATE TABLE mart.fact_reserve_snapshot (
  field_key BIGINT NOT NULL REFERENCES mart.dim_field(field_key),
  hydrocarbon_key BIGINT NOT NULL REFERENCES mart.dim_hydrocarbon(hydrocarbon_key),
  date_key DATE NOT NULL REFERENCES mart.dim_date(date_key),
  geological_initial NUMERIC(20,3) NOT NULL,
  recoverable_initial NUMERIC(20,3) NOT NULL,
  recoverable_remaining NUMERIC(20,3) NOT NULL,
  PRIMARY KEY(field_key,hydrocarbon_key,date_key)
);

-- SCD-2: изменение оператора создаёт новую запись измерения с новым surrogate key.
-- Предположение: история операторов не содержит пересечений периодов для одного поля.
INSERT INTO mart.dim_field(field_id,field_name,region_name,operator_name,valid_from,valid_to)
SELECT f.field_id,f.name,r.name,o.name,fo.valid_from,fo.valid_to
FROM reserves.field f
JOIN reserves.region r ON r.region_id=f.region_id
JOIN reserves.field_operator fo ON fo.field_id=f.field_id
JOIN reserves.organization o ON o.organization_id=fo.organization_id;

INSERT INTO mart.dim_hydrocarbon(hydrocarbon_type_id,code,unit_code)
SELECT hydrocarbon_type_id,code,unit_code FROM reserves.hydrocarbon_type;

INSERT INTO mart.dim_date(date_key,year_number)
SELECT DISTINCT as_of_date,EXTRACT(YEAR FROM as_of_date)::INTEGER
FROM reserves.reserve_assessment WHERE status='approved';

WITH latest AS (
 SELECT DISTINCT ON (reservoir_id,as_of_date) reserve_assessment_id,reservoir_id,as_of_date
 FROM reserves.reserve_assessment WHERE status='approved'
 ORDER BY reservoir_id,as_of_date,revision_no DESC
)
INSERT INTO mart.fact_reserve_snapshot(field_key,hydrocarbon_key,date_key,geological_initial,recoverable_initial,recoverable_remaining)
SELECT df.field_key,dh.hydrocarbon_key,l.as_of_date,
 SUM(v.geological_initial),SUM(v.recoverable_initial),SUM(v.recoverable_remaining)
FROM latest l
JOIN reserves.reservoir r ON r.reservoir_id=l.reservoir_id
JOIN mart.dim_field df ON df.field_id=r.field_id AND l.as_of_date>=df.valid_from
 AND (df.valid_to IS NULL OR l.as_of_date<df.valid_to)
JOIN reserves.reserve_volume v ON v.reserve_assessment_id=l.reserve_assessment_id
JOIN mart.dim_hydrocarbon dh ON dh.hydrocarbon_type_id=v.hydrocarbon_type_id
GROUP BY df.field_key,dh.hydrocarbon_key,l.as_of_date;

-- Проверка версий измерения:
SELECT field_id,operator_name,valid_from,valid_to,field_key
FROM mart.dim_field ORDER BY field_id,valid_from;

-- Ограничение учебной модели: здесь нет ETL инкрементальных обновлений и проверки
-- непересекающихся интервалов; их следует обсудить на консультации.
