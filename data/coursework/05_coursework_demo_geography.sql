-- Обновление малого учебного набора на уже установленной базе.
-- Идентификаторы выпусков, факты запасов и интервалы состава не меняются.
BEGIN;

UPDATE coursework.field f
SET name = names.name
FROM (VALUES ('NORTH', 'Ромашкинское'), ('EAST', 'Уренгойское')) AS names(code, name)
WHERE f.code = names.code AND f.name IS DISTINCT FROM names.name;

UPDATE coursework.reservoir r
SET name = names.name
FROM (VALUES ('NORTH-R1', 'Учебная нефтяная залежь Ромашкинского месторождения'),
             ('EAST-R1', 'Учебная газоконденсатная залежь Уренгойского месторождения')) AS names(code, name)
WHERE r.code = names.code AND r.name IS DISTINCT FROM names.name;

INSERT INTO coursework.layer (code, name)
VALUES ('L1', 'Д1 — пашийский горизонт'),
       ('L2', 'Д0 — кыновский горизонт'),
       ('L3', 'Д2 — муллинский горизонт'),
       ('L4', 'Ач3 — ачимовский пласт')
ON CONFLICT (code) DO UPDATE SET name = EXCLUDED.name
WHERE coursework.layer.name IS DISTINCT FROM EXCLUDED.name;

-- В прежнем наборе оба месторождения ссылались на L1. Для Уренгойского
-- используется свой пласт. Ссылки на геологическую единицу сохраняются.
UPDATE coursework.geo_unit g
SET layer_id = new_layer.id
FROM coursework.field f, coursework.layer old_layer, coursework.layer new_layer
WHERE f.code = 'EAST' AND g.field_id = f.id AND g.geo_unit_no = 1
  AND old_layer.code = 'L1' AND g.layer_id = old_layer.id AND new_layer.code = 'L4';

UPDATE coursework.counting_object o
SET name = names.name
FROM coursework.field f
JOIN (VALUES ('NORTH', 'N1', 'Учебный объект N1'),
             ('NORTH', 'N2', 'Учебный объект N2'),
             ('EAST', 'E1', 'Учебный объект E1')) AS names(field_code, object_code, name)
  ON names.field_code = f.code
WHERE o.field_id = f.id AND o.code = names.object_code AND o.name IS DISTINCT FROM names.name;

DO $$
BEGIN
  IF to_regclass('source.reserve_report_raw') IS NOT NULL THEN
    UPDATE source.reserve_report_raw raw
    SET field_name = f.name, object_name = o.name
    FROM coursework.field f
    JOIN coursework.counting_object o ON o.field_id = f.id
    WHERE raw.file_name = 'учебная_ведомость_2025_v2'
      AND f.code IN ('NORTH', 'EAST')
      AND raw.field_code = f.code AND raw.object_code = o.code
      AND (raw.field_name, raw.object_name) IS DISTINCT FROM (f.name, o.name);
  END IF;

  IF to_regclass('coursework_mart.dim_counting_object') IS NOT NULL THEN
    UPDATE coursework_mart.dim_counting_object d
    SET field_name = f.name, object_name = o.name
    FROM coursework.field f
    JOIN coursework.counting_object o ON o.field_id = f.id
    WHERE f.code IN ('NORTH', 'EAST')
      AND (d.field_id, d.object_no) = (o.field_id, o.object_no)
      AND (d.field_name, d.object_name) IS DISTINCT FROM (f.name, o.name);
  END IF;
END;
$$;

COMMIT;
