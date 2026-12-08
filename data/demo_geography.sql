-- Применяется после большого набора. Источники названий приведены в docs/coursework.md.
BEGIN;

CREATE TEMP TABLE named_fields (
  field_code text PRIMARY KEY,
  field_name text NOT NULL
) ON COMMIT DROP;

INSERT INTO named_fields (field_code, field_name) VALUES
  ('GEN-004', 'Самотлорское'),
  ('GEN-008', 'Приобское'),
  ('GEN-012', 'Фёдоровское'),
  ('GEN-024', 'Ванкорское'),
  ('GEN-028', 'Новопортовское');

CREATE TEMP TABLE named_layers (
  field_code text REFERENCES named_fields,
  geo_unit_no integer,
  layer_code text NOT NULL UNIQUE,
  layer_name text NOT NULL,
  PRIMARY KEY (field_code, geo_unit_no)
) ON COMMIT DROP;

INSERT INTO named_layers (field_code, geo_unit_no, layer_code, layer_name) VALUES
  ('GEN-004', 1, 'SAM-BV8', 'БВ8'),
  ('GEN-004', 2, 'SAM-YUV1', 'ЮВ1'),
  ('GEN-008', 1, 'PRI-AS10', 'АС10'),
  ('GEN-008', 2, 'PRI-AS12', 'АС12'),
  ('GEN-012', 1, 'FED-AS4', 'АС4'),
  ('GEN-012', 2, 'FED-BS10', 'БС10'),
  ('GEN-024', 1, 'VAN-YAK-I', 'Як-I'),
  ('GEN-024', 2, 'VAN-YAK-II', 'Як-II'),
  ('GEN-028', 1, 'NOV-NP7', 'НП7'),
  ('GEN-028', 2, 'NOV-NP8', 'НП8');

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM named_layers n
    LEFT JOIN coursework.field f ON f.code = n.field_code
    LEFT JOIN coursework.geo_unit g
      ON g.field_id = f.id AND g.geo_unit_no = n.geo_unit_no
    WHERE g.field_id IS NULL
  ) THEN
    RAISE EXCEPTION 'Сначала загрузите большой набор из data/large_dataset.sql';
  END IF;
END;
$$;

UPDATE coursework.field f
SET name = n.field_name
FROM named_fields n
WHERE f.code = n.field_code AND f.name IS DISTINCT FROM n.field_name;

INSERT INTO coursework.layer (code, name)
SELECT layer_code, layer_name FROM named_layers
ON CONFLICT (code) DO UPDATE SET name = EXCLUDED.name
WHERE coursework.layer.name IS DISTINCT FROM EXCLUDED.name;

-- Номера геологических единиц и ссылки на них остаются прежними.
UPDATE coursework.geo_unit g
SET layer_id = l.id
FROM named_layers n
JOIN coursework.field f ON f.code = n.field_code
JOIN coursework.layer l ON l.code = n.layer_code
WHERE g.field_id = f.id AND g.geo_unit_no = n.geo_unit_no
  AND g.layer_id IS DISTINCT FROM l.id;

DO $$
BEGIN
  IF to_regclass('coursework_mart.dim_counting_object') IS NOT NULL THEN
    UPDATE coursework_mart.dim_counting_object d
    SET field_name = n.field_name
    FROM named_fields n
    WHERE d.field_code = n.field_code AND d.field_name IS DISTINCT FROM n.field_name;
  END IF;
END;
$$;

COMMIT;
