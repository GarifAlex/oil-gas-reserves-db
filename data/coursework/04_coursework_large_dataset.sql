-- Синтетическая выгрузка и загрузка выпусков. После малого набора и DDL проверки полноты.
BEGIN;

CREATE TEMP TABLE generated_fields ON COMMIT DROP AS
SELECT n AS field_no, 'GEN-' || lpad(n::text, 3, '0') AS field_code,
       2 + n % 4 AS object_count
FROM generate_series(1, 72) AS g(n);

INSERT INTO coursework.field (code, name)
SELECT field_code, 'Учебное месторождение ' || field_no FROM generated_fields
ON CONFLICT (code) DO NOTHING;

INSERT INTO coursework.reservoir (code, name)
SELECT field_code || '-R', 'Учебная залежь ' || field_no FROM generated_fields
ON CONFLICT (code) DO NOTHING;

INSERT INTO coursework.layer (code, name)
SELECT 'GEN-L' || n, 'Учебный пласт ' || n FROM generate_series(1, 6) AS g(n)
ON CONFLICT (code) DO NOTHING;

INSERT INTO coursework.geo_unit (field_id, geo_unit_no, reservoir_id, layer_id)
SELECT f.id, g.n, r.id, l.id
FROM generated_fields gf
JOIN coursework.field f ON f.code = gf.field_code
JOIN coursework.reservoir r ON r.code = gf.field_code || '-R'
CROSS JOIN LATERAL generate_series(1, gf.object_count) AS g(n)
JOIN coursework.layer l ON l.code = 'GEN-L' || g.n
UNION ALL
SELECT f.id, 6, r.id, l.id
FROM generated_fields gf
JOIN coursework.field f ON f.code = gf.field_code
JOIN coursework.reservoir r ON r.code = gf.field_code || '-R'
JOIN coursework.layer l ON l.code = 'GEN-L6'
WHERE gf.field_no % 5 = 0
ON CONFLICT (field_id, geo_unit_no) DO NOTHING;

INSERT INTO coursework.counting_object (field_id, object_no, code, name)
SELECT f.id, g.n, 'OBJ-' || g.n, 'Подсчётный объект ' || g.n
FROM generated_fields gf
JOIN coursework.field f ON f.code = gf.field_code
CROSS JOIN LATERAL generate_series(1, gf.object_count) AS g(n)
ON CONFLICT (field_id, object_no) DO NOTHING;

INSERT INTO coursework.counting_object_geo (field_id, object_no, geo_unit_no, valid_from)
SELECT f.id, o.object_no, o.object_no, DATE '2010-01-01'
FROM generated_fields gf
JOIN coursework.field f ON f.code = gf.field_code
JOIN coursework.counting_object o ON o.field_id = f.id
WHERE o.object_no <= gf.object_count
UNION ALL
SELECT f.id, 1, 6, DATE '2019-01-01'
FROM generated_fields gf
JOIN coursework.field f ON f.code = gf.field_code
WHERE gf.field_no % 5 = 0
ON CONFLICT (field_id, object_no, geo_unit_no, valid_from) DO NOTHING;

CREATE TEMP TABLE generated_releases ON COMMIT DROP AS
SELECT y AS report_year, make_date(y, 12, 31) AS as_of_date, v.version_no,
       'Синтетический выпуск GEN-' || y || '/' || v.version_no AS document_ref
FROM generate_series(2014, 2023) AS years(y)
CROSS JOIN LATERAL generate_series(1, CASE WHEN y = 2022 THEN 2 ELSE 1 END) AS v(version_no);

INSERT INTO coursework.assessment_version (as_of_date, version_no, document_ref, approved_on, ptd_ref)
SELECT as_of_date, version_no, document_ref, make_date(report_year + 1, 2, version_no),
       'Учебная ПТД GEN/' || version_no
FROM generated_releases ORDER BY as_of_date, version_no
ON CONFLICT (as_of_date, version_no) DO NOTHING;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM generated_releases g
    JOIN coursework.assessment_version v USING (as_of_date, version_no)
    WHERE v.document_ref IS DISTINCT FROM g.document_ref
  ) THEN
    RAISE EXCEPTION 'Отчётная дата и номер уже заняты выпуском другого источника';
  END IF;
END;
$$;

-- План поставки определяет состав до генерации количеств.
CREATE TEMP TABLE generated_plan ON COMMIT DROP AS
SELECT v.id AS version_id, v.as_of_date, v.version_no, v.status, release.report_year,
       gf.field_no, f.id AS field_id, gf.field_code, o.object_no, o.code AS object_code,
       c.id AS commodity_id, c.code AS commodity_code, cat.id AS category_id,
       cat.code AS category_code, k.category_order
FROM generated_fields gf
JOIN coursework.field f ON f.code = gf.field_code
JOIN coursework.counting_object o ON o.field_id = f.id AND o.object_no <= gf.object_count
CROSS JOIN generated_releases release
JOIN coursework.assessment_version v USING (as_of_date, version_no)
JOIN coursework.commodity c
  ON c.code = 'OIL'
  OR (c.code = 'GAS' AND (gf.field_no + o.object_no) % 4 < 2)
  OR (c.code = 'COND' AND (gf.field_no + o.object_no) % 8 = 0)
CROSS JOIN (VALUES ('C1', 1), ('A', 2), ('B1', 3), ('B2', 4), ('C2', 5))
  AS k(category_code, category_order)
JOIN coursework.reserve_category cat ON cat.code = k.category_code
WHERE k.category_order = 1 OR (gf.field_no + o.object_no * 3 + k.category_order) % 5 = 0;

INSERT INTO source.assessment_expected_position
  (version_id, field_id, object_no, commodity_id, category_id, metric_id)
SELECT p.version_id, p.field_id, p.object_no, p.commodity_id, p.category_id, m.id
FROM generated_plan p
CROSS JOIN coursework.reserve_metric m
WHERE p.status = 'DRAFT' AND m.code IN ('GEO_INITIAL', 'REC_INITIAL', 'REC_REMAINING')
AND NOT EXISTS (
  SELECT 1 FROM source.assessment_expected_position e
  WHERE (e.version_id, e.field_id, e.object_no, e.commodity_id, e.category_id, e.metric_id)
      = (p.version_id, p.field_id, p.object_no, p.commodity_id, p.category_id, m.id)
);

CREATE TABLE IF NOT EXISTS source.generated_reserve_raw (
  as_of_date date,
  version_no integer,
  field_code text,
  object_code text,
  commodity_code text,
  category_code text,
  input_unit text NOT NULL,
  geological numeric(22,6) NOT NULL,
  recoverable numeric(22,6) NOT NULL,
  remaining numeric(22,6) NOT NULL,
  PRIMARY KEY (as_of_date, version_no, field_code, object_code, commodity_code, category_code)
);
COMMENT ON TABLE source.generated_reserve_raw IS 'Синтетическая выгрузка. Три показателя в исходных единицах на позицию выпуска.';

WITH geological AS (
  SELECT p.*,
         CASE p.commodity_code WHEN 'OIL' THEN 'thousand_t'
           WHEN 'GAS' THEN 'thousand_m3' ELSE 't' END AS input_unit,
         round((100 + (p.field_no * p.object_no * 37 + p.category_order * 53) % 900)
            * CASE p.commodity_code WHEN 'GAS' THEN 90 WHEN 'COND' THEN 8 ELSE 1 END
            / p.category_order::numeric
            * (1 + (p.report_year - 2014) * 0.008 + (p.version_no - 1) * 0.021), 3) AS geological
  FROM generated_plan p
), recovered AS (
  SELECT g.*, round(g.geological * CASE g.commodity_code WHEN 'GAS' THEN 0.73
     WHEN 'COND' THEN 0.52 ELSE 0.32 END, 3) AS recoverable
  FROM geological g
)
INSERT INTO source.generated_reserve_raw
  (as_of_date, version_no, field_code, object_code, commodity_code, category_code,
   input_unit, geological, recoverable, remaining)
SELECT as_of_date, version_no, field_code, object_code, commodity_code, category_code,
       input_unit, geological, recoverable,
       CASE WHEN (field_no * 7 + object_no + category_order + report_year) % 61 = 0 THEN 0
            ELSE round(recoverable * (0.95 - (report_year - 2014) * 0.024 - (field_no % 7) * 0.026), 3)
       END
FROM recovered
ON CONFLICT (as_of_date, version_no, field_code, object_code, commodity_code, category_code) DO NOTHING;

-- Код единицы проверяется по справочнику. Тысячи тонн переводятся в тонны.
INSERT INTO coursework.reserve_snapshot
  (version_id, field_id, object_no, commodity_id, category_id, metric_id, quantity)
SELECT p.version_id, p.field_id, p.object_no, p.commodity_id, p.category_id, m.id,
       metric.quantity * conversion.multiplier
FROM generated_plan p
JOIN source.generated_reserve_raw r
  USING (as_of_date, version_no, field_code, object_code, commodity_code, category_code)
JOIN coursework.commodity c ON c.id = p.commodity_id
JOIN coursework.unit u ON u.id = c.unit_id
JOIN (VALUES ('thousand_t', 't', 1000), ('thousand_m3', 'thousand_m3', 1), ('t', 't', 1))
  AS conversion(input_unit, unit_code, multiplier)
  ON conversion.input_unit = r.input_unit AND conversion.unit_code = u.code
CROSS JOIN LATERAL (VALUES ('GEO_INITIAL', r.geological), ('REC_INITIAL', r.recoverable),
                          ('REC_REMAINING', r.remaining)) AS metric(code, quantity)
JOIN coursework.reserve_metric m ON m.code = metric.code
WHERE p.status = 'DRAFT'
AND NOT EXISTS (
  SELECT 1 FROM coursework.reserve_snapshot s
  WHERE (s.version_id, s.field_id, s.object_no, s.commodity_id, s.category_id, s.metric_id)
      = (p.version_id, p.field_id, p.object_no, p.commodity_id, p.category_id, m.id)
)
ORDER BY p.version_id, p.field_id, p.object_no, p.commodity_id, p.category_id, m.id;

UPDATE coursework.assessment_version v
SET status = 'APPROVED'
FROM generated_releases g
WHERE v.as_of_date = g.as_of_date AND v.version_no = g.version_no AND v.status = 'DRAFT';

COMMIT;

SELECT count(*) AS snapshot_rows FROM coursework.reserve_snapshot;
