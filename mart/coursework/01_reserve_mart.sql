-- Полная пересборка производной витрины. Рабочие таблицы coursework доступны только для чтения.
BEGIN;
CREATE SCHEMA IF NOT EXISTS coursework_mart;
COMMENT ON SCHEMA coursework_mart IS 'Мини-витрина остатков запасов и истории геологического состава объектов.';

CREATE TABLE IF NOT EXISTS coursework_mart.dim_date (
  report_date date PRIMARY KEY,
  report_year integer NOT NULL
);

CREATE TABLE IF NOT EXISTS coursework_mart.dim_commodity (
  commodity_id smallint PRIMARY KEY,
  code text NOT NULL UNIQUE,
  name text NOT NULL,
  unit_code text NOT NULL
);

CREATE TABLE IF NOT EXISTS coursework_mart.dim_counting_object (
  object_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  field_id bigint NOT NULL,
  object_no integer NOT NULL,
  field_code text NOT NULL,
  field_name text NOT NULL,
  object_code text NOT NULL,
  object_name text NOT NULL,
  geo_unit_numbers integer[] NOT NULL,
  valid_from date NOT NULL,
  valid_to date,
  UNIQUE (field_id, object_no, valid_from),
  CHECK (valid_to IS NULL OR valid_from < valid_to)
);

CREATE TABLE IF NOT EXISTS coursework_mart.fact_remaining_reserves (
  report_date date REFERENCES coursework_mart.dim_date,
  object_key bigint REFERENCES coursework_mart.dim_counting_object,
  commodity_id smallint REFERENCES coursework_mart.dim_commodity,
  source_version_no integer NOT NULL,
  remaining_quantity numeric(25,6) NOT NULL CHECK (remaining_quantity >= 0),
  PRIMARY KEY (report_date, object_key, commodity_id)
);
COMMENT ON TABLE coursework_mart.fact_remaining_reserves IS 'Одна строка на дату, подсчётный объект и вид сырья. Только последняя утверждённая версия; категории свернуты.';
COMMENT ON COLUMN coursework_mart.dim_counting_object.geo_unit_numbers IS 'Номера геологических единиц, активных в периоде версии измерения SCD-2.';

TRUNCATE coursework_mart.fact_remaining_reserves, coursework_mart.dim_date,
         coursework_mart.dim_commodity, coursework_mart.dim_counting_object RESTART IDENTITY;

INSERT INTO coursework_mart.dim_date (report_date, report_year)
SELECT DISTINCT as_of_date, extract(year FROM as_of_date)::integer
FROM coursework.assessment_version WHERE status = 'APPROVED';

INSERT INTO coursework_mart.dim_commodity (commodity_id, code, name, unit_code)
SELECT c.id, c.code, c.name, u.code
FROM coursework.commodity c JOIN coursework.unit u ON u.id = c.unit_id;

-- Переоцениваем состав на каждой границе и объединяем смежные одинаковые состояния.
WITH boundaries AS (
  SELECT field_id, object_no, '-infinity'::date AS boundary FROM coursework.counting_object
  UNION
  SELECT field_id, object_no, valid_from FROM coursework.counting_object_geo
  UNION
  SELECT field_id, object_no, valid_to FROM coursework.counting_object_geo WHERE valid_to IS NOT NULL
), composition AS (
  SELECT b.field_id, b.object_no, b.boundary,
         coalesce(array_agg(g.geo_unit_no ORDER BY g.geo_unit_no)
                  FILTER (WHERE g.geo_unit_no IS NOT NULL), ARRAY[]::integer[]) AS geo_units
  FROM boundaries b
  LEFT JOIN coursework.counting_object_geo g ON g.field_id = b.field_id
    AND g.object_no = b.object_no AND daterange(g.valid_from, g.valid_to, '[)') @> b.boundary
  GROUP BY b.field_id, b.object_no, b.boundary
), changes AS (
  SELECT *, lag(geo_units) OVER (PARTITION BY field_id, object_no ORDER BY boundary) AS previous_units
  FROM composition
), intervals AS (
  SELECT field_id, object_no, geo_units, boundary AS valid_from,
         lead(boundary) OVER (PARTITION BY field_id, object_no ORDER BY boundary) AS valid_to
  FROM changes
  WHERE previous_units IS DISTINCT FROM geo_units
)
INSERT INTO coursework_mart.dim_counting_object
  (field_id, object_no, field_code, field_name, object_code, object_name,
   geo_unit_numbers, valid_from, valid_to)
SELECT i.field_id, i.object_no, f.code, f.name, o.code, o.name, i.geo_units, i.valid_from, i.valid_to
FROM intervals i
JOIN coursework.counting_object o USING (field_id, object_no)
JOIN coursework.field f ON f.id = i.field_id
ORDER BY i.field_id, i.object_no, i.valid_from;

WITH latest AS (
  SELECT DISTINCT ON (as_of_date) id, as_of_date, version_no
  FROM coursework.assessment_version
  WHERE status = 'APPROVED'
  ORDER BY as_of_date, version_no DESC
)
INSERT INTO coursework_mart.fact_remaining_reserves
  (report_date, object_key, commodity_id, source_version_no, remaining_quantity)
SELECT v.as_of_date, o.object_key, s.commodity_id, v.version_no, sum(s.quantity)
FROM latest v
JOIN coursework.reserve_snapshot s ON s.version_id = v.id
JOIN coursework.reserve_metric m ON m.id = s.metric_id AND m.code = 'REC_REMAINING'
JOIN coursework_mart.dim_counting_object o ON o.field_id = s.field_id AND o.object_no = s.object_no
  AND v.as_of_date >= o.valid_from AND (o.valid_to IS NULL OR v.as_of_date < o.valid_to)
GROUP BY v.as_of_date, o.object_key, s.commodity_id, v.version_no;

COMMIT;

-- Демонстрация связки факта с исторической версией состава.
SELECT f.report_date, d.field_code, d.object_code, d.geo_unit_numbers,
       f.source_version_no, f.remaining_quantity, c.unit_code
FROM coursework_mart.fact_remaining_reserves f
JOIN coursework_mart.dim_counting_object d USING (object_key)
JOIN coursework_mart.dim_commodity c USING (commodity_id)
WHERE d.field_code = 'NORTH' AND d.object_code = 'N1' AND c.code = 'OIL'
ORDER BY f.report_date;
