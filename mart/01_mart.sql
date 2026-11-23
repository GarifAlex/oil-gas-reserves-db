-- Учебная витрина по схеме звезды: факт оценки остатков на дату + 3 измерения.
-- Срез формируется только по утверждённым оценкам.
CREATE SCHEMA IF NOT EXISTS mart;

CREATE TABLE mart.dim_field (
  field_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  field_id BIGINT NOT NULL UNIQUE,
  field_name TEXT NOT NULL,
  region_name TEXT NOT NULL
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

INSERT INTO mart.dim_field(field_id,field_name,region_name)
SELECT f.field_id,f.name,r.name FROM reserves.field f JOIN reserves.region r ON r.region_id=f.region_id;
INSERT INTO mart.dim_hydrocarbon(hydrocarbon_type_id,code,unit_code)
SELECT hydrocarbon_type_id,code,unit_code FROM reserves.hydrocarbon_type;
INSERT INTO mart.dim_date(date_key,year_number)
SELECT DISTINCT as_of_date,EXTRACT(YEAR FROM as_of_date)::INTEGER FROM reserves.reserve_assessment WHERE status='approved';

-- Для каждого года и залежи выбирается последняя утверждённая ревизия на эту дату.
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
JOIN mart.dim_field df ON df.field_id=r.field_id
JOIN reserves.reserve_volume v ON v.reserve_assessment_id=l.reserve_assessment_id
JOIN mart.dim_hydrocarbon dh ON dh.hydrocarbon_type_id=v.hydrocarbon_type_id
GROUP BY df.field_key,dh.hydrocarbon_key,l.as_of_date;

-- Историчность SCD-2 НЕ реализована в этой версии: альтернативный вариант витрины
-- без изменяющихся характеристик измерений; обсудить с преподавателем допустимость.
